defmodule Jido.Lab.CatalogTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.{Catalog, Run, Scenario}

  test "each default offline Workbench case runs and closes with its catalog inputs" do
    entries =
      Enum.filter(Catalog.all(), fn entry ->
        entry.kind == :runnable and entry[:verification_tag] != :stress
      end)

    assert entries != []

    for entry <- entries do
      assert {:ok, run} = Run.start(entry, Scenario.defaults(entry.fields))
      result = Run.complete(run)
      Run.stop(result)

      assert %{status: :passed, state: nil} = result,
             "#{entry.id} did not finish: #{inspect(result.history, limit: :infinity)}"
    end
  end
end
