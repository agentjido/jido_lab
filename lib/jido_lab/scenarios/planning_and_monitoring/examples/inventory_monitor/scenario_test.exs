defmodule Jido.Lab.InventoryMonitorTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.InventoryMonitor

  @moduletag :lab_verification

  test "only downward crossings emit alerts, with no extra signal for replay or stale stock" do
    assert {:ok, result} = InventoryMonitor.exercise()

    assert result.alerts == [
             %{sku: "paper", quantity: 9, revision: 2},
             %{sku: "paper", quantity: 6, revision: 5}
           ]

    assert result.revision == 6
    assert result.quantities == %{"paper" => 5, "pens" => 1}
  end
end
