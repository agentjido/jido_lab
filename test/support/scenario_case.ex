defmodule Jido.Lab.ScenarioCase do
  @moduledoc false

  import ExUnit.Assertions
  alias Jido.Lab.{Evidence, Run, Scenario}

  def run_default(module) do
    fields = Map.get(module.definition(), :fields, [])
    assert {:ok, run} = Run.start(%{module: module, fields: fields}, Scenario.defaults(fields))
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history)
    assert result.state == nil

    for {_label, block} <- Enum.reverse(result.history) do
      Map.new(Evidence.normalize(block, nil).values)
    end
  end
end
