defmodule Jido.Lab.Journeys.WorkSystems.ResumePlaybookApproval do
  alias Jido.{AgentServer, Loom}
  alias Jido.Lab.{ApprovalPanel, LoomStore, Runtime, SQLite}
  alias Jido.Lab.Journeys.WorkSystems.Agent
  alias Jido.Lab.Scenario.Step

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../approval.ex", "../../../../loom_store.ex"],
    definition: %{
      id: "resume-playbook-approval",
      summary: "Restart the agent before UI approval and complete the same stored Loom run once.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_praxis ash_jido jidoka_ui),
      fixture: "One SQLite-backed wait and a typed Jidoka UI interaction",
      fields: [],
      trace: true
    }

  @approve "stockroom.playbook.approve"

  @impl true
  def setup(_params) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-procedure-" <> id)
    state = %{id: id, root: root, database: Path.join(root, "loom.sqlite")}

    with :ok <- File.mkdir(root),
         {:ok, _} <- open_db(state),
         {:ok, agent} <- start_agent(state) do
      {:ok, Map.put(state, :agent, agent)}
    else
      error ->
        close(state)
        error
    end
  end

  @impl true
  def close(state) do
    Runtime.stop_agent(state.id)
    if repo = GenServer.whereis(SQLite.name(state.id)), do: Supervisor.stop(repo)
    File.rm_rf(state.root)
    :ok
  end

  @impl true
  def steps do
    [
      %Step{
        label: "Save the approval wait and open its UI",
        signal: {"stockroom.playbook.open", %{}},
        observe: &opened/2
      },
      {"Restart the agent and reopen the Loom store", &restart/1},
      %Step{
        label: "Replay the request to open the approval",
        signal: {"stockroom.playbook.open", %{}},
        observe: &reopened/2
      },
      %Step{
        label: "Submit the original UI approval",
        signal: {@approve, & &1.intent},
        observe: &released/2
      },
      %Step{
        label: "Replay the UI approval",
        signal: {@approve, & &1.intent},
        observe: &released/2
      }
    ]
  end

  defp opened(state, %{run: run, wait: wait}) do
    %{agent_address: owner} = AgentServer.snapshot(state.agent)

    with {:ok, %{source_type: :playbook, status: :waiting, step_history: []}} <- snapshot(state),
         {:ok, events} <- events(state),
         {:ok, intent} <-
           ApprovalPanel.signal(owner, %{
             id: "procedure-" <> run,
             revision: 1,
             label: "Release cycle-count procedure",
             event: @approve,
             input: %{"run" => run, "wait" => wait}
           }) do
      {:ok, Map.merge(state, %{run: run, wait: wait, intent: intent, events: events}),
       [{"Run", run}, {"Wait", wait}]}
    end
  end

  defp restart(state) do
    wait = state.wait

    with :ok <- Runtime.stop_agent(state.agent),
         false <- Process.alive?(state.agent),
         :ok <- Supervisor.stop(GenServer.whereis(SQLite.name(state.id))),
         {:ok, _} <- open_db(state),
         {:ok, agent} <- start_agent(state),
         {:ok, %{status: :waiting, wait_points: [%{id: ^wait, status: :open}], step_history: []}} <-
           snapshot(state) do
      {:ok, %{state | agent: agent}, [{"Restored run", state.run}, {"Restored wait", wait}]}
    end
  end

  defp reopened(%{run: run, wait: wait, events: events} = state, %{run: run, wait: wait}) do
    with {:ok, ^events} <- events(state) do
      {:ok, state, [{"Wait", wait}, {"New events", 0}]}
    end
  end

  defp released(state, %{run: run, wait: wait, procedure: "cycle-count"}) do
    with true <- run == state.run and wait == state.wait,
         {:ok,
          %{
            run_id: ^run,
            status: :succeeded,
            wait_points: [%{id: ^wait, status: :resolved}],
            step_history: [%{task_name: "release"}],
            projected_state: %{released: "cycle-count"}
          }} <- snapshot(state) do
      {:ok, state, [{"Run", run}, {"Procedure", "cycle-count"}, {"Completed approval steps", 1}]}
    end
  end

  defp open_db(state), do: SQLite.start(state.id, state.database, [LoomStore.table()])

  defp start_agent(state),
    do: Runtime.start_agent(Agent, id: state.id, state: %{stockroom: state.id})

  defp events(state),
    do: SQLite.in_run(state.id, fn -> Loom.Storage.list_run_events(state.id) end)

  defp snapshot(state),
    do: SQLite.in_run(state.id, fn -> Loom.Storage.get_snapshot(:run, state.id) end)
end
