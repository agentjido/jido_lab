defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMVerifiedPatchTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.{Evidence, Run}
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMVerifiedPatch, as: Scenario

  @tag :lab_verification
  test "the guided run verifies the change read back from Realm" do
    evidence = start_run() |> assert_patch() |> Map.new()

    assert evidence["Observed diff"] =~ "-      value -> value || default"
    assert evidence["Observed diff"] =~ "+      value -> value"
  end

  @tag :lab_verification
  test "the guided run fails when the signal produces no file change" do
    run = start_run()
    state = %{run.state | request: %{limits: %{model_calls: 1}}}

    assert %{status: :failed, state: nil, history: [{_, error}]} =
             Run.complete(%{run | state: state})

    assert values(error)["Error"] =~ "file_unchanged"
    refute Process.alive?(state.session)
  end

  @tag :live
  @tag timeout: 330_000
  test "the scenario verifies the patch made with the LM Studio model" do
    model = System.get_env("JIDO_LAB_CODING_MODEL", "lfm3-1.7b")
    base_url = System.get_env("LMSTUDIO_BASE_URL", "http://127.0.0.1:1234/v1")

    assert {:ok, state} =
             Scenario.setup_model(
               "lmstudio:" <> model,
               [base_url: base_url, reasoning_effort: :none],
               model
             )

    run = track_run(%Run{module: Scenario, state: state, status: :running})

    for {key, value} <- assert_patch(run), do: IO.puts("#{key}\n#{value}")
  end

  defp assert_patch(run) do
    assert %{state: nil, status: :passed, history: [{_, verification}]} = Run.complete(run)
    evidence = values(verification)

    assert evidence["Input signal"] == "jido.ai.request"
    assert evidence["Expected change"] =~ "value -> value"
    assert evidence["Observed diff"] =~ "value -> value"
    assert evidence["Before revision"] != evidence["Observed revision"]
    assert evidence["Other files"] == "Unchanged"
    refute Process.alive?(run.state.session)

    verification.values
  end

  defp start_run do
    assert {:ok, run} =
             Run.start(%{module: Scenario, fields: Scenario.definition().fields}, %{
               "inference" => "Offline fixture"
             })

    track_run(run)
  end

  defp track_run(%Run{state: %{session: session}} = run) do
    on_exit(fn -> if Process.alive?(session), do: Run.stop(run) end)
    run
  end

  defp values(evidence), do: Map.new(Evidence.normalize(evidence, nil).values)
end
