defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMPreserveConcurrentEditVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMPreserveConcurrentEdit, as: Scenario

  @tag :lab_verification
  test "preserve a concurrent edit" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    session = run.state.session
    on_exit(fn -> if Process.alive?(session), do: Run.stop(run) end)

    assert %{status: :passed, state: nil, history: history} = Run.complete(run)
    evidence = history |> Enum.reverse() |> Enum.flat_map(&elem(&1, 1)) |> Map.new()

    assert evidence["Input signal"] == "realm.file.edit_revision"
    assert evidence["Write result"] == "Stale revision"
    assert evidence["Competing edit"] == "Preserved"
    assert evidence["Requested fix"] == "Applied"
    refute Process.alive?(session)
  end
end
