defmodule Jido.Lab.CodingCliTaskRunner do
  use Jido.Lab.Scenario, sources: ["../shared/acp_fixture.ex", "../shared/fixture_acp.exs"]

  alias Jido.Harness.{Event, Run}
  alias Jido.Lab.{ACPFixture, Runtime, ScriptedReview}
  alias Jido.Realm.Host, as: Realm

  @timeout 5_000

  defmodule Agent do
    use Jido.Agent, name: "lab_coding_cli_task_runner"

    routes do
      signal_source("/lab/coding-cli")

      route "lab.coding_cli.start", as: :start do
        action %{prompt: prompt},
          schema: Jido.Joi.object(%{prompt: Jido.Joi.string()}),
          context: context do
          case Jido.Harness.Run.start(:opencode, Map.put(context.run_options, :prompt, prompt)) do
            {:ok, run_id} -> {:ok, %{run_id: run_id}}
            {:error, _} = error -> error
          end
        end

        state(:unchanged)
        reply("lab.coding_cli.started", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "coding-cli-task-runner",
      primary_agent: %{
        module: Jido.Lab.CodingCliTaskRunner.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "Run and cancel a detached coding task, then verify a patch in a file Realm.",
      packages: ~w(jido jido_harness jido_realm),
      fixture: "Local Elixir ACP executable and scripted evidence review"
    }
  end

  @impl true
  def steps do
    [
      {"Run the fixture and cancel a second task", &prove/1},
      {"Compare the patch with the Realm files", &prove_patch/1}
    ]
  end

  def exercise do
    ACPFixture.with_executable(fn root, executable ->
      edit = Path.join(root, "edit")
      wait = Path.join(root, "wait")

      with :ok <- seed_checkout(edit),
           :ok <- seed_checkout(wait),
           {:ok, completed} <- with_run(edit, executable, "edit", &completed/2),
           {:ok, cancelled} <- with_run(wait, executable, "wait", &cancelled/2) do
        {:ok, %{completed: completed, cancelled: cancelled}}
      end
    end)
  end

  def exercise_patch do
    ACPFixture.with_executable(fn root, executable ->
      checkout = Path.join(root, "edit")
      sibling = Path.join(root, "sibling")

      with :ok <- File.mkdir(checkout),
           :ok <- seed_checkout(sibling),
           {:ok, workspace} <-
             Realm.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: checkout]) do
        try do
          verify_patch(workspace, checkout, sibling, executable)
        after
          Realm.close(workspace)
        end
      end
    end)
  end

  @doc false
  def patch_in(checkout, executable) do
    with_run(checkout, executable, "patch", &completed/2)
  end

  @doc false
  def run_fixture_in(checkout, executable, prompt) do
    with_run(checkout, executable, prompt, fn run_id, _checkout ->
      case Run.await(run_id, @timeout) do
        {:ok, %{status: :completed} = result} -> {:ok, result}
        other -> {:error, {:fixture_run_did_not_complete, other}}
      end
    end)
  end

  defp verify_patch(workspace, checkout, sibling, executable) do
    original = "# Project\n"

    with :ok <- Realm.write(workspace, "/README.md", original),
         {:ok, before} <- file_digest(Path.join(sibling, "README.md")),
         {:ok, %{result: result}} <- patch_in(checkout, executable),
         {:ok, revised} <- Realm.read(workspace, "/README.md"),
         {:ok, ^before} <- file_digest(Path.join(sibling, "README.md")) do
      {:ok, %{patch: result.text, original: original, revised: revised, sibling_digest: before}}
    else
      other -> {:error, {:patch_verification_failed, other}}
    end
  end

  defp file_digest(file) do
    with {:ok, contents} <- File.read(file),
         do: {:ok, Base.encode16(:crypto.hash(:sha256, contents))}
  end

  defp seed_checkout(worktree) do
    with :ok <- File.mkdir(worktree) do
      File.write(Path.join(worktree, "README.md"), "# Project\n")
    end
  end

  defp with_run(worktree, executable, prompt, check) do
    signal = Agent.start_signal!(%{prompt: prompt})
    context = %{run_options: %{cwd: worktree, acp_path: executable, runtime_timeout_ms: @timeout}}

    with {:ok, %{status: :committed, reply: %{data: %{run_id: run_id}}}} <-
           Runtime.with_agent(Agent, &Jido.AgentServer.call(&1, signal, context: context)) do
      try do
        check.(run_id, worktree)
      after
        case Run.prune(run_id) do
          :ok ->
            :ok

          {:error, _reason} ->
            Run.cancel(run_id)
            Run.await(run_id, @timeout)
            Run.prune(run_id)
        end
      end
    else
      other -> {:error, {:could_not_start_fixture_run, other}}
    end
  end

  defp completed(run_id, worktree) do
    with {:ok, %{status: :completed} = result} <- Run.await(run_id, @timeout),
         {:ok, events} <- Run.replay(run_id),
         {:ok, contents} <- File.read(Path.join(worktree, "README.md")) do
      {:ok, %{result: result, events: events, contents: contents}}
    else
      other -> {:error, {:fixture_run_did_not_complete, other}}
    end
  end

  defp cancelled(run_id, worktree) do
    with {:ok, stream} <- Run.stream(run_id, poll_interval_ms: 20),
         %Event{payload: %{"text" => "Waiting for cancellation"}} = progress <-
           Enum.find(stream, &(&1.type == :output_text_delta)),
         {:ok, pid} <- File.read(Path.join(worktree, "provider.pid")),
         true <- os_process_alive?(pid),
         :ok <- Run.cancel(run_id),
         {:ok, %{status: :cancelled} = result} <- Run.await(run_id, @timeout),
         false <- wait_for_exit(pid, System.monotonic_time(:millisecond) + @timeout),
         {:ok, contents} <- File.read(Path.join(worktree, "README.md")) do
      {:ok, %{result: result, progress: progress, process_stopped: true, contents: contents}}
    else
      other -> {:error, {:fixture_run_did_not_cancel, other}}
    end
  end

  defp wait_for_exit(pid, deadline) do
    if os_process_alive?(pid) do
      if System.monotonic_time(:millisecond) < deadline do
        Process.sleep(20)
        wait_for_exit(pid, deadline)
      else
        true
      end
    else
      false
    end
  end

  defp os_process_alive?(pid) do
    {_, status} = System.cmd("/bin/kill", ["-0", pid], stderr_to_stdout: true)
    status == 0
  end

  defp prove(state) do
    with {:ok, %{completed: completed, cancelled: cancelled}} <- exercise(),
         evidence = %{
           result: completed.result.text,
           file: completed.contents,
           cancelled: cancelled.result.status,
           process_stopped: cancelled.process_stopped
         },
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the completed task names its changed file and cancellation stops the process.",
             evidence,
             "The edit names README.md. Cancellation stops the fixture process."
           ) do
      {:ok, state,
       [
         {"Completed run", completed.result.text},
         {"Changed file", completed.contents},
         {"Cancelled run", Atom.to_string(cancelled.result.status)},
         {"Provider process", "stopped"},
         {"Scripted model review", review}
       ]}
    end
  end

  defp prove_patch(state) do
    with {:ok, evidence} <- exercise_patch(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check whether the patch matches the revised README and the sibling file stayed intact.",
             evidence,
             "The returned patch matches the reviewed README."
           ) do
      {:ok, state,
       [
         {"Patch", evidence.patch},
         {"Realm README", evidence.revised},
         {"Sibling checksum", evidence.sibling_digest},
         {"Scripted model review", review}
       ]}
    end
  end
end
