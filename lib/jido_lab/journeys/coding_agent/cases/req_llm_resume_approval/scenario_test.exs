defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMResumeApprovalVerification do
  use ExUnit.Case, async: true

  alias Jido.{AgentServer, Persistence, Signal, Thread}
  alias Jido.Agent.Address
  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMResumeApproval, as: Scenario
  alias Jido.Realm.Plugin

  @runtime __MODULE__.DurableRuntime
  @namespace "lab/coding/tool-review"

  @tag :lab_verification
  test "a new agent process restores a pending patch and applies one approval" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    %{agent: original, checkpoint_root: checkpoint_root} = run.state

    assert %{status: :running, next: 2, state: %{agent: restored}} =
             run = run |> Run.step() |> Run.step()

    refute original == restored
    refute Process.alive?(original)
    assert Process.alive?(restored)
    assert File.dir?(checkpoint_root)
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    evidence = Map.new(Enum.flat_map(history, &elem(&1, 1)))
    assert evidence["Restored patch"] == evidence["Approved patch"]
    assert evidence["Stale writer revision"] == 1
    assert evidence["Rejected proposed checkpoint"] == 3
    assert evidence["Retained checkpoint"] == 2
    assert evidence["Duplicate approval"] == "Ignored"
    assert evidence["Stored decisions"] == 1
    assert evidence["Final revision"] == evidence["Applied revision"]
    refute Process.alive?(restored)
    refute File.exists?(checkpoint_root)
  end

  @tag :lab_verification
  @tag :tmp_dir
  test "only the matching ReAct approval resumes the saved turn and edits the approved revision",
       %{tmp_dir: root} do
    realm = Path.join(root, "realm")
    source = Path.join(realm, Workspace.target())
    before = Workspace.baseline_source()
    expected = PatchFixture.apply_fix(before)
    File.mkdir_p!(Path.dirname(source))
    File.write!(source, before)

    start_durable_runtime(root, realm)
    address = Address.new!(namespace: @namespace, id: "coding-tool-review")
    assert {:ok, ^address} = Jido.create_agent(@runtime, address, files_only_agent())
    assert {:ok, first} = Jido.activate_agent(@runtime, address)

    signal =
      Agent.request_signal!(%{input: PatchFixture.issue(), tool_policy: %{review: ["edit"]}})

    assert {:ok,
            %{status: :waiting, turn_id: turn, agent_activation_id: activation, waits: [wait]}} =
             AgentServer.call(first, signal, Workspace.inference_options(__MODULE__.ModelFixture))

    assert File.read!(source) == before
    stop_supervised!(@runtime)
    refute Process.alive?(first)

    start_durable_runtime(root, realm)
    assert {:ok, restored} = Jido.activate_agent(@runtime, address)
    assert {:ok, ^wait} = restored_wait(restored, 200)

    approved = Enum.find(wait.options, &(&1.name == "approved"))
    assert approved.match.request_id == signal.id

    wrong = decision(approved, %{approved.match | review_id: "other-review"})
    assert {:error, :wait_not_matched} = Jido.call(@runtime, address, wrong)
    assert File.read!(source) == before

    assert %{work_state: :waiting, active_turn_id: ^turn, waits: [^wait]} =
             AgentServer.status(restored)

    approval = decision(approved, approved.match)

    assert {:ok, %{status: :committed, agent_activation_id: new_activation} = result} =
             Jido.call(@runtime, address, approval, 30_000)

    refute new_activation == activation

    assert %{status: :completed, request_id: request, run_id: run, tool_attempts: attempts} =
             result.reply.data

    assert request == signal.id
    assert run == approved.match.run_id

    assert [%{status: :ok, input: %{"revision" => revision}}] =
             Enum.filter(attempts, &(&1.tool_name == "edit"))

    assert %{output: %{"revision" => ^revision}} = Enum.find(attempts, &(&1.tool_name == "read"))
    assert File.read!(source) == expected

    case Jido.call(@runtime, address, approval) do
      {:ok, ^result} -> :ok
      {:ok, %{status: :failed, error: %Jido.Error.ValidationError{code: :unmatched_input}}} -> :ok
      other -> flunk("Unexpected approval replay: #{inspect(other, limit: 12)}")
    end

    assert File.read!(source) == expected

    thread = AgentServer.snapshot(restored).agent.state.session.thread
    reviews = Thread.filter_by_kind(thread, :ai_review)
    assert Enum.map(reviews, & &1.payload["status"]) == ["requested", "approved"]
    assert Enum.all?(reviews, &(&1.refs[:request_id] == request))
    tool_attempts = Thread.filter_by_kind(thread, :ai_tool_attempt)

    assert [%{refs: %{request_id: ^request}}] =
             Enum.filter(tool_attempts, &(&1.payload["tool_name"] == "edit"))
  end

  defp start_durable_runtime(root, realm) do
    start_supervised!(
      {Jido,
       name: @runtime,
       namespace: @namespace,
       persistence: {Persistence.File, path: Path.join(root, "checkpoints")},
       agent_server: [
         turn_timeout: :infinity,
         plugin_runtime_options: [
           {Plugin, bindings: %{work: [root: realm, grants: [:read, :write]]}}
         ]
       ]},
      id: @runtime
    )
  end

  defp files_only_agent do
    definition = Jido.Agent.definition(Agent)

    update_in(definition.plugins, fn plugins ->
      Enum.map(plugins, fn
        %{provider: Plugin} = realm ->
          %{realm | data: %{realms: [%{name: :work, profile: :files}]}}

        plugin ->
          plugin
      end)
    end)
  end

  defp decision(option, match), do: Signal.new!(option.event, match, source: "/lab/tool-review")

  defp restored_wait(server, attempts) do
    case AgentServer.status(server) do
      %{work_state: :waiting, waits: [wait]} ->
        {:ok, wait}

      %{work_state: state} when attempts > 0 and state in [:starting, :running] ->
        Process.sleep(25)
        restored_wait(server, attempts - 1)

      other ->
        {:error, other}
    end
  end

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    @impl true
    def generate_text(model, context, options) do
      case List.last(context.messages) do
        %{role: :user} -> super(model, context, options)
        _ -> PatchFixture.generate_text(model, context, options)
      end
    end

    defp reply(%{role: :user}), do: {:tool, "read", %{path: Workspace.target()}}
  end
end
