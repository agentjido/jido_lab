defmodule Jido.Lab.Journeys.SoftwareDelivery.Candidate do
  @moduledoc "Runs a Harness worker in a local Realm and verifies its committed change."

  alias Jido.Harness.Run
  alias Jido.Lab.GitFixture
  alias Jido.Realm.Host

  @timeout 12_000

  def prepare(%{checkout: root, base: base, worker: worker}, instruction) do
    with {:ok, ^base} <- GitFixture.resolve(root, "candidate"),
         {:ok, realm} <- Host.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: root]) do
      try do
        with {:ok, before} <- Host.read(realm, "/README.md"),
             {:ok, run_id} <- run_worker(worker, root, instruction),
             {:ok, edited} when edited != before <- Host.read(realm, "/README.md"),
             {:ok, candidate} <- GitFixture.commit(root, %{}, "Update project documentation"),
             {:ok, check} <- check(root, candidate, edited),
             {:ok, review} <- review(root, base, candidate) do
          {:ok, %{candidate: candidate, check_id: check, review_id: review, harness_run: run_id}}
        else
          {:ok, _unchanged} -> {:error, :worker_left_readme_unchanged}
          {:error, _} = error -> error
        end
      after
        Host.close(realm)
      end
    else
      {:ok, _head} -> {:error, :checkout_base_changed}
      {:error, _} = error -> error
    end
  end

  @artifact "/.git/saved-readme.txt"

  def stage(%{checkout: root, base: base, worker: worker}, instruction) do
    with {:ok, ^base} <- GitFixture.resolve(root, "candidate"),
         {:ok, bytes} <- GitFixture.read(root, base, "README.md") do
      in_realm(root, fn realm ->
        with {:ok, ^bytes} <- Host.read(realm, "/README.md") do
          try do
            with {:ok, worker_run} <- run_worker(worker, root, instruction),
                 {:ok, edited} when edited != bytes <- Host.read(realm, "/README.md"),
                 :ok <- Host.write(realm, @artifact, edited),
                 :ok <- Host.write(realm, "/README.md", bytes) do
              {:ok, %{artifact: digest(edited), base: base, harness_run: worker_run}}
            else
              {:ok, _} -> {:error, :worker_left_readme_unchanged}
              error -> error
            end
          after
            # Restore the base when the worker or the staging write fails partway.
            Host.write(realm, "/README.md", bytes)
          end
        else
          {:ok, _} -> {:error, :working_readme_changed}
          error -> error
        end
      end)
    else
      {:ok, _} -> {:error, :checkout_base_changed}
      error -> error
    end
  end

  def accept(root, base, expected) do
    in_realm(root, fn realm ->
      with {:ok, bytes} <- Host.read(realm, @artifact),
           ^expected <- digest(bytes),
           {:ok, head} <- GitFixture.resolve(root, "candidate"),
           {:ok, commit} <- materialize(root, base, head, bytes),
           {:ok, check} <- check(root, commit, bytes),
           {:ok, review} <- review(root, base, commit) do
        {:ok, %{candidate: commit, check_id: check, review_id: review}}
      else
        {:error, _} = error -> error
        _ -> {:error, :saved_artifact_changed}
      end
    end)
  end

  defp materialize(root, base, base, bytes) do
    with :ok <- GitFixture.clean(root),
         :ok <- check_bytes(bytes) do
      GitFixture.commit(root, %{"README.md" => bytes}, "Accept saved documentation")
    end
  end

  defp materialize(root, base, head, bytes) do
    with {:ok, ^base} <- GitFixture.resolve(root, head <> "^"),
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
          {:ok, %{status: :completed}} -> {:ok, run}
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

  defp check(root, commit, realm_contents) do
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

  defp review(root, base, commit) do
    with {:ok, "README.md\n"} <- GitFixture.changed_paths(root, base, commit) do
      {:ok, "readme-review:" <> commit}
    else
      _ -> {:error, :review_rejected}
    end
  end
end
