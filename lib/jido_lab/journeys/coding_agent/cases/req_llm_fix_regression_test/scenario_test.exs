defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMFixRegressionTestVerification do
  use ExUnit.Case, async: true

  alias Jido.Joi
  alias Jido.Lab.{Run, Runtime}
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMFixRegressionTest, as: Scenario
  alias Jido.Realm.{Host, Tree}
  alias Jido.Shell.ShellSessionServer
  alias __MODULE__.ModelFixture

  @tag :lab_verification
  test "fix a failing reqllm regression test" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    on_exit(fn -> if Process.alive?(session), do: Run.stop(run) end)

    assert %{status: :passed, state: nil, history: history} = Run.complete(run)
    evidence = history |> Enum.reverse() |> Enum.flat_map(&elem(&1, 1)) |> Map.new()

    assert evidence["Input signal"] == "jido.ai.request"
    assert evidence["Inference"] == "Offline fixture"
    assert evidence["Before ExUnit"] =~ "Regression checks: 2/3 passed"
    assert evidence["After ExUnit"] =~ "Regression checks: 3/3 passed"
    assert evidence["Before revision"] != evidence["Tested revision"]
    refute Process.alive?(session)
  end

  @tag :lab_verification
  test "runs only the approved model check on the exact edited revision" do
    assert {:ok, shell} = Host.open()

    try do
      assert {:ok, session} = Host.shell(shell)
      assert {:ok, :subscribed} = ShellSessionServer.subscribe(session, self())
      assert {:ok, workspace} = start_with_check(shell)

      try do
        verify_checked_patch(workspace, session)
      after
        Workspace.close(workspace)
      end
    after
      Host.close(shell)
    end
  end

  defp start_with_check(shell) do
    path = Workspace.target()

    check = %{
      schema: Joi.object(%{revision: Joi.string()}),
      grant: :run,
      read: [path],
      run: fn %{revision: revision}, read -> run_regression(read, path, revision, shell) end
    }

    Workspace.start(
      files: %{PatchFixture.regression_path() => PatchFixture.regression_test()},
      grants: [:read, :write, :run],
      session: [commands: %{regression: check}]
    )
  end

  defp run_regression(read, path, revision, shell) do
    with {:ok, %{content: bytes}} <- read.(path),
         true <- Tree.revision(bytes) == revision,
         :ok <- Host.write(shell, "/candidate.ex", bytes),
         {:ok, %{exit_status: 0, output: ^bytes}} <- Host.run(shell, "cat /candidate.ex"),
         {:ok, %{status: 0, output: output}} <- PatchFixture.test_lookup(bytes) do
      %{status: :passed, revision: revision, output: output}
    else
      false -> {:error, :stale_source}
      other -> {:error, {:regression_check_failed, other}}
    end
  end

  defp verify_checked_patch(workspace, session) do
    request = Agent.request_signal!(%{input: PatchFixture.issue()})
    path = Workspace.target()
    old_revision = workspace.before[path].revision

    assert {:ok, %{status: status, tool_attempts: attempts}} =
             Runtime.call(workspace.agent, request, Workspace.inference_options(ModelFixture))

    assert status == :completed, inspect(List.last(attempts), limit: 20)
    assert [unknown, stale, passed] = Enum.filter(attempts, &(&1.tool_name == "run_named_check"))
    assert unknown.output["status"] == "unknown_check"
    assert stale.output["status"] == "stale_source"
    assert stale.input["revision"] == old_revision
    assert %{input: %{"revision" => revision}, output: %{"value" => check}} = passed
    assert %{"status" => "passed", "revision" => ^revision, "output" => output} = check
    assert output =~ "Regression checks: 3/3 passed"
    refute revision == old_revision

    assert_receive {:jido_shell_session, ^session, {:command_started, "cat /candidate.ex"}}, 5_000
    assert_receive {:jido_shell_session, ^session, :command_done}, 5_000
    refute_received {:jido_shell_session, ^session, {:command_started, _}}

    assert {:ok, files} = Workspace.observe(workspace)
    assert %{revision: ^revision, content: bytes} = files[path]
    assert bytes == PatchFixture.apply_fix(workspace.before[path].content)
    assert Map.delete(files, path) == Map.delete(workspace.before, path)
  end

  defmodule ModelFixture do
    use Jido.Lab.Inference.Fixture

    @impl true
    def generate_text(model, context, options) do
      case List.last(context.messages) do
        %{name: name} when name in ["edit", "run_named_check"] ->
          Jido.Lab.Inference.Fixture.generate_text(model, context, &reply(&1, context.messages))

        _ ->
          PatchFixture.generate_text(model, context, options)
      end
    end

    defp reply(_message), do: {:error, :expected_check_context}

    defp reply(%{name: "edit", content: [%{text: text}]}, _messages) do
      %{"revision" => revision} = Jason.decode!(text)
      check("unknown", "another-check", revision)
    end

    defp reply(%{tool_call_id: "unknown", content: [%{text: text}]}, messages) do
      with %{"status" => "unknown_check"} <- Jason.decode!(text),
           %{"revision" => revision} <- tool_result(messages, "read") do
        check("stale", "regression", revision)
      else
        _ -> {:error, :expected_unknown_check}
      end
    end

    defp reply(%{tool_call_id: "stale", content: [%{text: text}]}, messages) do
      with %{"status" => "stale_source"} <- Jason.decode!(text),
           %{"revision" => revision} <- tool_result(messages, "edit") do
        check("current", "regression", revision)
      else
        _ -> {:error, :expected_stale_check}
      end
    end

    defp reply(%{tool_call_id: "current", content: [%{text: text}]}, _messages) do
      case Jason.decode!(text) do
        %{"value" => %{"status" => "passed"}} -> {:text, "The regression check passed."}
        _ -> {:error, :expected_passing_check}
      end
    end

    defp reply(message, _messages), do: reply(message)

    defp check(id, name, revision),
      do: {:tool, id, "run_named_check", %{name: name, revision: revision}}

    defp tool_result(messages, name) do
      %{content: [%{text: text}]} = Enum.find(messages, &(&1.role == :tool and &1.name == name))
      Jason.decode!(text)
    end
  end
end
