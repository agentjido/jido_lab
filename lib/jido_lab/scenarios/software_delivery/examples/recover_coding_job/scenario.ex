defmodule Jido.Lab.RecoverCodingJob do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../recovery_job.ex",
      "../../harness/fixture_acp.exs",
      {"detached_run.ex", "../coding_cli_task_runner/scenario.ex"}
    ]

  alias Jido.Lab.Journeys.SoftwareDelivery.Agent

  alias Jido.Lab.{ACPFixture, ScriptedReview}
  alias Jido.Lab.Journeys.SoftwareDelivery.CodingRun
  alias Jido.Lab.RecoverCodingJob.Job
  alias Jido.Realm.Host, as: Realm

  @input "# Project\n"
  @artifact "/proposal.patch"
  @timeout 7_000

  @impl true
  def definition do
    %{
      id: "recover-coding-job",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.coding_job.stage")},
      summary: "Verify a staged Harness artifact after the host process stops.",
      packages: ~w(jido ash_jido jido_harness jido_realm),
      fixture: "Local Realm, Ash job record, ACP patch, and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Stop the host after staging and accept the verified artifact", &prove/1}]

  def exercise(opts \\ []) do
    ACPFixture.with_executable(fn root, executable ->
      checkout = Path.join(root, "checkout")

      with :ok <- File.mkdir(checkout),
           {:ok, job} <- Ash.create(Job, %{input_revision: digest(@input)}) do
        try do
          with :ok <- stage_then_stop(job.id, checkout, executable),
               :ok <- maybe_change_input(checkout, opts),
               {:ok, result} <- recover(job.id, checkout),
               {:ok, current} <- Ash.get(Job, job.id) do
            {:ok,
             %{
               result: result,
               status: current.status,
               artifact: current.artifact,
               revision: current.input_revision
             }}
          end
        after
          Ash.destroy(job)
        end
      end
    end)
  end

  defp stage_then_stop(id, checkout, executable) do
    observer = self()

    with {:ok, host} <-
           Task.Supervisor.start_child(Jido.Lab.FixtureTasks, fn ->
             with_realm(checkout, fn workspace ->
               result = stage(id, workspace, checkout, executable)
               send(observer, {:patch_staged, self(), result})
               if result == :ok, do: Process.sleep(:infinity)
               result
             end)
           end) do
      monitor = Process.monitor(host)

      try do
        receive do
          {:patch_staged, ^host, :ok} ->
            Process.exit(host, :kill)

            receive do
              {:DOWN, ^monitor, :process, ^host, :killed} -> :ok
            after
              @timeout -> {:error, :host_stop_timeout}
            end

          {:patch_staged, ^host, error} ->
            error

          {:DOWN, ^monitor, :process, ^host, reason} ->
            {:error, {:host_exited_before_staging, reason}}
        after
          @timeout -> {:error, :host_stage_timeout}
        end
      after
        if Process.alive?(host), do: Process.exit(host, :kill)
        Process.demonitor(monitor, [:flush])
      end
    end
  end

  defp stage(id, workspace, checkout, executable) do
    with :ok <- Realm.write(workspace, "/approved.md", @input),
         :ok <- Realm.write(workspace, "/README.md", @input),
         {:ok, %{result: %{text: patch}}} <- CodingRun.patch_in(checkout, executable),
         :ok <- Realm.write(workspace, @artifact, patch),
         signal =
           Agent.stage_signal!(%{id: id, artifact: @artifact, artifact_digest: digest(patch)}),
         {:ok, %{status: :committed, reply: %{data: %{status: :staged}}}} <- call(signal) do
      :ok
    else
      other -> {:error, {:could_not_stage_patch, other}}
    end
  end

  defp recover(id, checkout) do
    with_realm(checkout, fn workspace ->
      with {:ok, %{status: :staged} = job} <- Ash.get(Job, id),
           {:ok, approved_input} <- Realm.read(workspace, "/approved.md"),
           {:ok, patch} <- Realm.read(workspace, job.artifact) do
        review_artifact(job, digest(approved_input), digest(patch))
      end
    end)
  end

  defp review_artifact(job, revision, digest) do
    signal =
      Agent.accept_signal!(%{id: job.id, reviewed_revision: revision, reviewed_digest: digest})

    case call(signal) do
      {:ok, %{status: :committed, reply: %{data: %{status: :accepted}}}} ->
        with {:ok, %{status: :failed}} <- call(signal), do: {:ok, :accepted}

      {:ok, %{status: :failed}} ->
        {:ok, :rejected}

      {:error, _} = error ->
        error
    end
  end

  defp call(signal), do: Agent.with_fixture(&Jido.AgentServer.call(&1, signal))

  defp with_realm(checkout, run) do
    with {:ok, workspace} <-
           Realm.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: checkout]) do
      try do
        run.(workspace)
      after
        Realm.close(workspace)
      end
    end
  end

  defp maybe_change_input(checkout, opts) do
    if Keyword.get(opts, :change_input, false) do
      with_realm(checkout, &Realm.write(&1, "/approved.md", "Another input revision.\n"))
    else
      :ok
    end
  end

  defp digest(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)

  defp prove(state) do
    with {:ok, %{status: :accepted} = evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the replacement host accepted one artifact for the original approved revision.",
             evidence,
             "The replacement host accepted the staged artifact."
           ) do
      {:ok, state,
       [
         {"Job status", to_string(evidence.status)},
         {"Accepted artifact", evidence.artifact},
         {"Approved revision", evidence.revision},
         {"Scripted model review", review}
       ]}
    end
  end
end
