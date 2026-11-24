defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMRecoverCheckReply do
  alias Jido.{AgentServer, Realm, Signal}
  alias Jido.Lab.Runtime
  alias Jido.Lab.Journeys.CodingAgent.{Agent, Workspace}
  alias Jido.Lab.Scenario.Step
  alias Jido.Realm.Runner

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../run_check.ex", "../../workspace.ex"],
    definition: %{
      id: "req-llm-recover-check-reply",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "coding.check.run"},
      summary: "Drop a check reply and use its request ID to recover the single completed run.",
      packages: ~w(jido jido_realm),
      fixture: "Memory Realm, bounded Lua runner, and a counter stored in the Realm"
    }

  @script "checks/verify.lua"
  @count "checks/runs.txt"

  @impl true
  def setup(_inputs) do
    check = %{
      grant: :run,
      schema: Jido.Joi.object(%{}),
      exec: {:entrypoint, :lua, @script},
      options: [inputs: [Workspace.target(), @count]]
    }

    files = %{@script => check_script(), @count => "0"}
    session = [runners: %{lua: {Runner.Lua, []}}, commands: %{regression: check}]

    with {:ok, workspace} <-
           Workspace.start(files: files, grants: [:read, :write, :run], session: session) do
      {:ok, Map.put(workspace, :request_id, Jido.Id.uuid7())}
    end
  end

  @impl true
  def steps do
    check = {"coding.check.run", &%{request_id: &1.request_id}}

    [
      {"Run the check and drop the reply", &observe_first_run/1},
      {"Replace the agent without replacing its Realm", &restart_agent/1},
      %Step{label: "Recover the original reply", signal: check, observe: &verify_replay/2},
      %Step{
        label: "Reject a different request with the same ID",
        signal: {"coding.check.run", &%{request_id: &1.request_id, mode: :background}},
        observe: &verify_conflict/2
      }
    ]
  end

  @impl true
  defdelegate close(workspace), to: Workspace

  defp check_script do
    """
    local source = realm.read("#{Workspace.target()}")
    assert(string.find(source, "def get_raw", 1, true), "expected ReqLLM lookup")
    local runs = tonumber(realm.read("#{@count}"))
    realm.write("#{@count}", tostring(runs + 1))
    print("ReqLLM lookup found")
    """
  end

  defp observe_first_run(%{request_id: id} = workspace) do
    signal = Signal.new!("coding.check.run", %{request_id: id}, source: "/lab/scenario")

    with %AgentServer.Pending{} = handle <- AgentServer.submit(workspace.agent, signal),
         :ok <- AgentServer.abandon(handle),
         {:ok, %{id: ^id, status: :succeeded, output: "ReqLLM lookup found\n"} = result} <-
           await_result(workspace, 200),
         {:ok, %{content: "1"} = counter} <- Workspace.read(workspace, @count) do
      {:ok, Map.merge(workspace, %{result: result, counter: counter}),
       [
         {"Input signal", signal.type},
         {"Request ID", id},
         {"First reply", "Dropped"},
         {"Caller handle released", true},
         {"Check runs", counter.content}
       ]}
    else
      result -> {:error, {:expected_first_run, result}}
    end
  end

  defp await_result(_workspace, 0), do: {:error, :check_result_timeout}

  defp await_result(workspace, attempts) do
    case run_status(workspace) do
      {:error, :not_found} -> poll_result(workspace, attempts)
      {:ok, %{status: :running}} -> poll_result(workspace, attempts)
      result -> result
    end
  end

  defp poll_result(workspace, attempts) do
    Process.sleep(10)
    await_result(workspace, attempts - 1)
  end

  defp restart_agent(workspace) do
    previous = workspace.agent
    %{agent: %{id: id}} = AgentServer.snapshot(previous)

    with :ok <- Runtime.stop_agent(previous),
         false <- Process.alive?(previous),
         {:ok, replacement} <- Workspace.start_agent(workspace, Agent, id: id) do
      {:ok, %{workspace | agent: replacement}, [{"Agent activation replaced", true}]}
    else
      reason -> {:error, {:check_agent_restart_failed, reason}}
    end
  end

  defp verify_replay(%{result: result} = workspace, reply) when reply == result do
    verify_unchanged(workspace, [{"Recovered run", result.id}, {"Check runs", "1"}])
  end

  defp verify_replay(_workspace, reply), do: {:error, {:unexpected_replay, reply}}

  defp verify_conflict(workspace, %{status: :request_conflict}) do
    verify_unchanged(workspace, [{"Changed request", "Rejected"}, {"Check runs", "1"}])
  end

  defp verify_conflict(_workspace, reply), do: {:error, {:expected_request_conflict, reply}}

  defp verify_unchanged(%{result: result, counter: counter} = workspace, evidence) do
    with {:ok, ^result} <- run_status(workspace),
         {:ok, ^counter} <- Workspace.read(workspace, @count) do
      {:ok, workspace, evidence}
    else
      _ -> {:error, :check_ran_again}
    end
  end

  defp run_status(workspace), do: Realm.run_status(workspace.host, :work, workspace.request_id)
end
