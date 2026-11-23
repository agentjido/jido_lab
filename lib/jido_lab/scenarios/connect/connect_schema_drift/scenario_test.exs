defmodule Jido.Lab.ConnectSchemaDriftTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.ConnectSchemaDrift

  @moduletag :lab_verification

  @reference "order-27"
  @amount 3999

  test "Connect blocks the stale plan and both versions store the same order" do
    assert {:ok,
            %{
              match?: true,
              new_fields: ["currency"],
              drift: %{expected_schema_hash: old, actual_schema_hash: current},
              records: [legacy, migrated],
              comparable: [result, result],
              attempts: [
                %{version: 1, arguments: arguments},
                %{version: 2, arguments: migrated_arguments}
              ]
            }} = ConnectSchemaDrift.exercise()

    refute old == current
    assert arguments == %{"reference" => @reference, "cents" => @amount}
    assert migrated_arguments == Map.put(arguments, "currency", "USD")

    assert legacy == %{
             version: 1,
             data: %{"reference" => @reference, "amount_cents" => @amount, "currency" => "USD"}
           }

    assert migrated == %{
             version: 2,
             data: %{
               "reference" => @reference,
               "amount" => %{"minor" => @amount, "currency" => "USD"}
             }
           }

    assert result == %{reference: @reference, cents: @amount, currency: "USD"}
  end

  test "the stored currency exposes a changed legacy default" do
    assert {:ok,
            %{
              match?: false,
              comparable: [
                %{reference: @reference, cents: @amount, currency: "EUR"},
                %{reference: @reference, cents: @amount, currency: "USD"}
              ],
              attempts: [%{version: 1}, %{version: 2}]
            }} = ConnectSchemaDrift.exercise(:different_default)
  end

  test "the workbench shows the new field, stale rejection, and compared record" do
    assert [
             %{
               "New required field" => "currency",
               "Old approval after the API change" => "Rejected before the tool call",
               "Comparable record" => "order-27 · 3999 minor units · USD",
               "Written records" => "1 on v1 and 1 on v2"
             }
           ] = run_default(ConnectSchemaDrift)
  end
end
