defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMFixRegressionTestVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMFixRegressionTest, as: Scenario

  @tag :lab_verification
  test "fix a failing reqllm regression test" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    on_exit(fn -> if Process.alive?(session), do: Run.stop(run) end)

    assert %{status: :passed, state: nil, history: history} = Run.complete(run)
    evidence = history |> Enum.reverse() |> Enum.flat_map(&elem(&1, 1)) |> Map.new()

    assert evidence["Input signal"] == "jido.ai.request"
    assert evidence["Before ExUnit"] =~ "Regression checks: 2/3 passed"
    assert evidence["After ExUnit"] =~ "Regression checks: 3/3 passed"
    assert evidence["Before revision"] != evidence["Tested revision"]
    refute Process.alive?(session)
  end
end
