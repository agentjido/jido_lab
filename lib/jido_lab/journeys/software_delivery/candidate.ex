defmodule Jido.Lab.Journeys.SoftwareDelivery.Candidate do
  @moduledoc "Runs a Harness worker in a local Realm and verifies its committed change."

  alias Jido.AI.Reasoning.ReAct
  alias Jido.Harness.{Run, Session}
  alias Jido.Lab.GitFixture
  alias Jido.Realm.Host

  @timeout 12_000

  def prepare(%{checkout: root, base: base, worker: worker}, instruction) do
    with :ok <- check_base(root, base),
         :ok <- GitFixture.clean(root) do
      in_realm(root, fn realm ->
        case prepare_commit(realm, root, base, worker, instruction) do
          {:ok, _} = ready -> ready
          {:error, _} = error -> restore_failed_edit(root, base, error)
        end
      end)
    end
  end

  defp prepare_commit(realm, root, base, worker, instruction) do
    with {:ok, before} <- Host.read(realm, "/README.md"),
         {:ok, completion} <- run_worker(worker, root, instruction),
         :ok <- check_base(root, base),
         {:ok, edited} when edited != before <- Host.read(realm, "/README.md"),
         :ok <- GitFixture.clean_except(root, "README.md"),
         :ok <- check_bytes(edited),
         {:ok, candidate} <-
           GitFixture.commit_path(root, "README.md", "Update project documentation") do
      {:ok,
       %{
         candidate: candidate,
         bytes: edited,
         harness_run: completion.run_id,
         harness_completion: completion.sequence
       }}
    else
      {:ok, _unchanged} -> {:error, :worker_left_readme_unchanged}
      {:error, _} = error -> error
    end
  end

  defp restore_failed_edit(root, base, {:error, reason} = error) do
    case check_base(root, base) do
      :ok ->
        case GitFixture.restore_path(root, base, "README.md") do
          :ok -> error
          {:error, restore_error} -> {:error, {:restore_failed, reason, restore_error}}
        end

      {:error, _} ->
        error
    end
  end

  @artifact "/.git/saved-readme.txt"

  def stage(%{checkout: root, base: base, worker: worker}, instruction) do
    with :ok <- check_base(root, base),
         :ok <- GitFixture.clean(root),
         {:ok, bytes} <- GitFixture.read(root, base, "README.md") do
      in_realm(root, fn realm ->
        with {:ok, ^bytes} <- Host.read(realm, "/README.md") do
          case save_artifact(realm, root, base, worker, instruction, bytes) do
            {:ok, _} = saved -> saved
            {:error, _} = error -> restore_failed_edit(root, base, error)
          end
        else
          {:ok, _} -> {:error, :working_readme_changed}
          error -> error
        end
      end)
    end
  end

  defp save_artifact(realm, root, base, worker, instruction, original) do
    with {:ok, session, edited} when edited != original <-
           run_edit_session(worker, root, base, realm, instruction),
         :ok <- check_base(root, base),
         :ok <- GitFixture.clean_except(root, "README.md"),
         :ok <- Host.write(realm, "/README.md", original),
         :ok <- Host.write(realm, @artifact, edited) do
      {:ok, Map.merge(session, %{artifact: digest(edited), base: base})}
    else
      {:ok, _, ^original} -> {:error, :worker_left_readme_unchanged}
      {:error, _} = error -> error
    end
  end

  def accept(%{checkout: root, worker: worker, inference_client: client}, base, expected, context) do
    in_realm(root, fn realm ->
      with {:ok, bytes} <- Host.read(realm, @artifact),
           ^expected <- digest(bytes),
           {:ok, head} <- GitFixture.checkout_head(root, "candidate"),
           {:ok, review_receipt} <- review_saved_artifact(worker, root, expected, client, context),
           {:ok, ^bytes} <- Host.read(realm, @artifact),
           {:ok, ^head} <- GitFixture.checkout_head(root, "candidate"),
           {:ok, commit} <- materialize(root, base, head, bytes),
           {:ok, check} <- check(root, commit, bytes),
           {:ok, review} <- review(root, base, commit) do
        {:ok,
         %{candidate: commit, check_id: check, review_id: review, recovery_review: review_receipt}}
      else
        {:error, _} = error -> error
        _ -> {:error, :saved_artifact_changed}
      end
    end)
  end

  defp review_saved_artifact(worker, root, digest, client, context) do
    in_worker_session(worker, root, fn session ->
      with {:ok, turn} <- Session.send_message(session, "Inspect the saved README artifact"),
           {:ok, %{status: :completed, session_id: ^session, turn_id: ^turn, events: events}} <-
             Session.await(session, turn, @timeout),
           [%{payload: %{"text" => ^digest}}] <-
             Enum.filter(events, &(&1.type == :output_text_delta)),
           {:ok, request} <- review_worker_result(session, turn, digest, client, context) do
        {:ok, %{session: session, turn: turn, digest: digest, request: request}}
      else
        {:error, _} = error -> error
        _ -> {:error, :saved_worker_review_mismatch}
      end
    end)
  end

  defp review_worker_result(session, turn, digest, client, context) do
    params = %{
      input: Jason.encode!(%{harness_session: session, harness_turn: turn, digest: digest}),
      instructions: "Review the Harness observation and return the exact inspected digest.",
      output_schema: %{
        "type" => "object",
        "properties" => %{"digest" => %{"type" => "string"}},
        "required" => ["digest"],
        "additionalProperties" => false
      },
      tool_policy: %{requirement: :disabled},
      limits: %{model_calls: 1, retries: 0}
    }

    context = Map.put(context, :jido_ai_inference_client, client)

    case Jido.Exec.run(ReAct, params, context) do
      {:ok, %{response: %{status: :completed, output: %{"digest" => ^digest}, request_id: id}}} ->
        {:ok, id}

      {:ok, _} ->
        {:error, :saved_model_review_mismatch}

      {:error, _} = error ->
        error
    end
  end

  defp check_base(root, base) do
    case GitFixture.checkout_head(root, "candidate") do
      {:ok, ^base} -> :ok
      {:ok, _} -> {:error, :checkout_base_changed}
      {:error, _} = error -> error
    end
  end

  defp materialize(root, base, base, bytes) do
    with :ok <- GitFixture.clean(root),
         :ok <- check_bytes(bytes) do
      GitFixture.commit(root, %{"README.md" => bytes}, "Accept saved documentation")
    end
  end

  defp materialize(root, base, head, bytes) do
    with {:ok, [^base]} <- GitFixture.parents(root, head),
         {:ok, ^bytes} <- GitFixture.read(root, head, "README.md") do
      {:ok, head}
    else
      {:ok, _} -> {:error, :candidate_head_changed}
      error -> error
    end
  end

  defp in_realm(root, work) do
    with {:ok, realm} <- Host.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: root]) do
      try do
        work.(realm)
      after
        Host.close(realm)
      end
    end
  end

  def artifact_path, do: @artifact
  def digest(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)

  defp run_worker({provider, options}, checkout, instruction) do
    options = Map.merge(options, %{cwd: checkout, prompt: instruction})

    with {:ok, run} <- Run.start(provider, options) do
      try do
        case Run.await(run, @timeout) do
          {:ok, %{status: :completed}} -> replay_completion(run)
          other -> {:error, {:harness_run_failed, other}}
        end
      after
        case Run.prune(run) do
          :ok ->
            :ok

          {:error, _} ->
            Run.cancel(run)
            Run.await(run, @timeout)
            Run.prune(run)
        end
      end
    end
  end

  defp run_edit_session(worker, checkout, base, realm, instruction) do
    in_worker_session(worker, checkout, fn session ->
      with {:ok, edit} <- session_turn(session, instruction),
           :ok <- check_base(checkout, base),
           :ok <- GitFixture.clean_except(checkout, "README.md"),
           {:ok, edited} <- Host.read(realm, "/README.md"),
           {:ok, review} <- session_turn(session, "Review the README.md change without editing"),
           :ok <- verify_reviewed_readme(realm, edited) do
        {:ok, %{harness_session: session, harness_edit_turn: edit, harness_review_turn: review},
         edited}
      end
    end)
  end

  defp in_worker_session({provider, options}, checkout, work) do
    {timeout, options} = Map.pop(options, :runtime_timeout_ms, @timeout)
    request = Map.merge(options, %{cwd: checkout, turn_runtime_timeout_ms: timeout})

    with {:ok, session} <- Session.start(provider, request, owner: self()) do
      try do
        with :ok <- await_session_ready(session, System.monotonic_time(:millisecond) + timeout) do
          work.(session)
        end
      after
        Session.close(session)
        Session.prune(session)
      end
    end
  end

  defp verify_reviewed_readme(realm, expected) do
    case Host.read(realm, "/README.md") do
      {:ok, ^expected} -> :ok
      {:ok, _} -> {:error, :review_changed_readme}
      error -> error
    end
  end

  defp await_session_ready(session, deadline) do
    case Session.info(session) do
      {:ok, %{state: :idle}} ->
        :ok

      {:ok, %{state: :starting}} ->
        if System.monotonic_time(:millisecond) < deadline do
          Process.sleep(10)
          await_session_ready(session, deadline)
        else
          {:error, :harness_session_start_timeout}
        end

      result ->
        {:error, {:harness_session_unavailable, result}}
    end
  end

  defp session_turn(session, prompt) do
    with {:ok, turn} <- Session.send_message(session, prompt),
         {:ok, %{status: :completed, session_id: ^session, turn_id: ^turn}} <-
           Session.await(session, turn, @timeout) do
      {:ok, turn}
    else
      result -> {:error, {:harness_session_turn_failed, result}}
    end
  end

  defp replay_completion(run) do
    with {:ok, %{output_cursor: last}} when last > 0 <- Run.info(run),
         {:ok, [%{run_id: ^run, sequence: ^last, type: :run_completed} = completion]} <-
           Run.replay(run, cursor: last - 1, limit: 1) do
      {:ok, completion}
    else
      reply -> {:error, {:harness_completion_not_recorded, reply}}
    end
  end

  def check(root, commit, realm_contents) do
    with {:ok, ^realm_contents} <- GitFixture.read(root, commit, "README.md"),
         :ok <- check_bytes(realm_contents) do
      {:ok, "readme-check:" <> commit}
    else
      _ -> {:error, :readme_check_failed}
    end
  end

  defp check_bytes(bytes) do
    if String.contains?(bytes, "\nSetup instructions added.\n"),
      do: :ok,
      else: {:error, :readme_check_failed}
  end

  def review(root, base, commit) do
    with {:ok, "README.md\n"} <- GitFixture.changed_paths(root, base, commit) do
      {:ok, "readme-review:" <> commit}
    else
      _ -> {:error, :review_rejected}
    end
  end
end
