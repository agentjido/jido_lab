defmodule Jido.Lab.EveTemplates.EveLlmCouncilTemplateTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.EveTemplates.EveLlmCouncilTemplate

  @moduletag :lab_verification

  test "the answer key rejects a wrong council majority at the same budget as the single model" do
    assert {:ok, [kits, tank]} = EveLlmCouncilTemplate.exercise()

    assert %{
             id: :kits,
             budget: 1_000,
             reference: "42",
             members: ["42", "42", "42", "41"],
             council: %{answer: "42", cost: 1_000, correct?: true},
             single: %{answer: "42", cost: 1_000, correct?: true}
           } = kits

    assert %{
             id: :tank,
             budget: 1_000,
             reference: "55",
             members: ["65", "65", "65", "55"],
             council: %{answer: "65", cost: 1_000, correct?: false},
             single: %{answer: "55", cost: 1_000, correct?: true}
           } = tank

    for report <- [kits, tank], branch <- [:council, :single] do
      assert is_integer(report[branch].elapsed_us) and report[branch].elapsed_us > 0
    end
  end

  test "the agent fails the turn when a worker reports a cost above its share" do
    assert {:error, error} = EveLlmCouncilTemplate.exercise(900)
    assert inspect(error, limit: :infinity) =~ "Model exceeded its cost cap"
  end

  test "the workbench shows elapsed time, cost, and the independent grades" do
    assert [
             %{
               "Cost cap" => "1000 µUSD per question for each approach",
               "Parts in six kits" => kits,
               "Liters remaining" => tank,
               "Independent scores" => "Council 1/2 · Single 2/2"
             }
           ] = run_default(EveLlmCouncilTemplate)

    assert kits =~ ~r/Council 42 · correct · \d+ µs · 1000 µUSD/
    assert tank =~ ~r/Council 65 · incorrect · \d+ µs · 1000 µUSD/
    assert tank =~ ~r/Single model 55 · correct · \d+ µs · 1000 µUSD/
  end
end
