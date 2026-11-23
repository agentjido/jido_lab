defmodule Jido.Lab.EveTemplates.EveDataAgentTemplateTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.EveTemplates.EveDataAgentTemplate

  @moduletag :lab_verification

  test "reports each wrong model or value and rejects writes to the fixture" do
    assert [
             %{
               "Score" => "18 / 20",
               "Mismatches" =>
                 "C01 | fct_orders 8 | expected dim_customers 5\nP05 | fct_payments 5 | expected fct_payments 1",
               "Database writes" => "0 accepted. The write probe was rejected."
             }
           ] = run_default(EveDataAgentTemplate)
  end

  test "queries each documented model and returns every fixed reference value" do
    assert {:ok, %{correct: 20, mismatches: [], writes: 0, answers: answers}} =
             EveDataAgentTemplate.exercise(:correct)

    assert Enum.map(answers, & &1.value) ==
             [5, 3, 2, 2, 1, 2, 8, 5, 2, 1, 6300, 4500, 3, 1300, 9, 5, 4500, 300, 1, 4200]
  end

  test "rejects a model plan that asks for a metric outside the documented choices" do
    assert {:error,
            %Jido.Error.ExecutionError{details: %{reason: {:unknown_metric, "unsupported"}}}} =
             EveDataAgentTemplate.exercise(:unknown_metric)
  end
end
