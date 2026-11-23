defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMTraceLookupVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMTraceLookup, as: Scenario

  @tag :lab_verification
  test "trace reqllm key lookup" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    on_exit(fn -> if Process.alive?(session), do: Run.stop(run) end)

    assert %{status: :passed, state: nil, history: history} = Run.complete(run)
    evidence = history |> Enum.reverse() |> Enum.flat_map(&elem(&1, 1)) |> Map.new()

    assert evidence["Input signal"] == "jido.ai.request"
    assert evidence["Nil fallback"] =~ "string key or default"
    assert evidence["False fallback"] =~ "default"
    assert evidence["Fixture files"] == "Unchanged"
    refute Process.alive?(session)
  end
end
