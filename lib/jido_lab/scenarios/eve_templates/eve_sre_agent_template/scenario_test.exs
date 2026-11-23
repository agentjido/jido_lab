defmodule Jido.Lab.EveTemplates.EveSreAgentTemplateTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.EveTemplates.EveSreAgentTemplate

  @moduletag :lab_verification

  test "diagnoses the seeded deployment and cites the first event for each cause" do
    assert [
             %{
               "Diagnosis" => "pool-22: pool capacity reduced from 20 to 4 (deployments.json)",
               "First breach" => "450 ms at minute 9 (metrics.json)",
               "Excluded deployment" => "banner-21",
               "Log groups" => "pool exhaustion | 2 | evt-2\nworker restart | 1 | evt-3",
               "Operations" => "3 reads, 0 writes"
             }
           ] = run_default(EveSreAgentTemplate)
  end

  test "a false alert fails without inventing a diagnosis" do
    assert {:error, %{message: "No matching latency breach and deployment"}} =
             EveSreAgentTemplate.exercise(1_000)
  end
end
