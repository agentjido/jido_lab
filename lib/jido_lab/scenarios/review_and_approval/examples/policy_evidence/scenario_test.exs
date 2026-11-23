defmodule Jido.Lab.PolicyEvidenceTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.PolicyEvidence

  @moduletag :lab_verification

  test "answers from the policy pack and flags all the unsupported claims and replies" do
    assert [
             %{
               "Policy answers" =>
                 "P-1 | Keep support records for 30 days.\nP-3 | Encrypt archived support records."
             },
             %{
               "Claim audit" =>
                 "D1 | Supported\nD2 | Contradicts cited section\nD3 | No matching policy section"
             },
             %{
               "Claim audit" =>
                 "V1 | Supported\nV2 | Contradicts cited section\nV3 | No matching policy section"
             },
             %{
               "Claim audit" =>
                 "S1 | Supported\nS2 | Contradicts cited section\nS3 | No matching policy section"
             },
             %{
               "Public-data audit" =>
                 "F1 | Supported | EST-NORTH-2025 | 1250\nF2 | Contradicted | EST-NORTH-2024 | 1200\nF3 | No matching row | no citation | no value"
             }
           ] = run_default(PolicyEvidence)
  end

  test "an unsupported policy question returns the missing topic" do
    assert {:error, %{details: %{topics: ["data location"]}}} =
             PolicyEvidence.exercise(:answer, ["retention", "data location"])
  end

  test "a population row cannot support a claim about a different metric" do
    assert {:ok, %{verdicts: [%{result: "No matching row", citation: nil}]}} =
             PolicyEvidence.exercise(:fact_check, [
               %{id: "F4", place: "North Ward", year: 2025, metric: "households", value: 1_250}
             ])
  end
end
