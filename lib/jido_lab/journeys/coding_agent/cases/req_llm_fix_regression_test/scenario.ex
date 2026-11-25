defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMFixRegressionTest do
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Scenario.Step

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../file_tools.ex",
      "../../run_check.ex",
      "../../workspace.ex",
      "../../patch_fixture.ex",
      "../../fixtures/map_access.ex.txt",
      "../../fixtures/map_access_test.exs.txt"
    ],
    definition: %{
      id: "req-llm-fix-regression-test",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: "reasoning Jido.AI.Reasoning.ReAct"
      },
      summary: "Run a failing regression test, apply a patch, then test the observed revision.",
      packages: ~w(jido jido_realm jido_shell req_llm),
      inference: :lab_settings,
      fixture: "Memory Realm and a standalone ExUnit regression suite"
    }

  @impl true
  def setup(_inputs) do
    with {:ok, workspace} <-
           Workspace.start(
             files: %{PatchFixture.regression_path() => PatchFixture.regression_test()}
           ) do
      workspace
      |> Map.merge(Workspace.inference(PatchFixture))
      |> check_baseline()
    end
  end

  defp check_baseline(workspace) do
    before = workspace.before[Workspace.target()]

    case PatchFixture.test_lookup(before.content) do
      {:ok, %{status: 2, output: output} = result} ->
        if output =~ "Regression checks: 2/3 passed" and
             output =~ "preserves an explicit false for atom keys" do
          {:ok, Map.put(workspace, :baseline_test, result)}
        else
          fail_setup(workspace, {:unexpected_baseline, output})
        end

      result ->
        fail_setup(workspace, {:expected_baseline_failure, result})
    end
  end

  defp fail_setup(workspace, reason) do
    Workspace.close(workspace)
    {:error, reason}
  end

  @impl true
  def steps do
    issue = PatchFixture.issue()

    [
      %Step{
        label: "Fix the failing regression and rerun ExUnit",
        signal: {"jido.ai.request", &Agent.request_signal!(Map.put(&1.request, :input, issue))},
        call_options: & &1.call_options,
        observe: &check_fixed_revision/2
      }
    ]
  end

  @impl true
  defdelegate close(workspace), to: Workspace

  defp check_fixed_revision(workspace, %{status: :completed}) do
    path = Workspace.target()
    before = workspace.before[path]
    expected = PatchFixture.apply_fix(before.content)

    with {:ok, observed} <- Workspace.observe(workspace),
         %{content: ^expected, revision: revision} = patched <- observed[path],
         true <- revision != before.revision,
         true <- Map.delete(observed, path) == Map.delete(workspace.before, path),
         {:ok, %{status: 0, output: output}} <- PatchFixture.test_lookup(patched.content),
         true <- output =~ "Regression checks: 3/3 passed" do
      {:ok, workspace,
       [
         {"Inference", workspace.inference},
         {"Before revision", before.revision},
         {"Before ExUnit", workspace.baseline_test.output},
         {"Tested revision", revision},
         {"After ExUnit", output},
         {"Other fixture files", "Unchanged"}
       ]}
    else
      {:error, _} = error -> error
      observed -> {:error, {:expected_passing_fix, observed}}
    end
  end

  defp check_fixed_revision(_workspace, reply), do: {:error, {:unexpected_ai_reply, reply}}
end
