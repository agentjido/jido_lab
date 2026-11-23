defmodule Jido.Lab.DocumentationReaderTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.DocumentationReader

  @moduletag :lab_verification

  test "five model plans match the documented tools, arguments, and citations" do
    actual =
      Enum.map(DocumentationReader.questions(), fn question ->
        assert {:ok, %{plan: plan, mismatches: []}} = DocumentationReader.exercise(question)
        {plan["tool"], plan["arguments"], plan["source"]}
      end)

    api = "https://ratstack.sh/openapi.json"
    guide = "https://ratstack.sh/llms.txt"

    assert actual == [
             {"search", %{"query" => "cartridges", "limit" => 1}, api},
             {"read", %{"id" => "lore.context-and-requirements"}, api},
             {"backlinks", %{"slug" => "hateoas"}, guide},
             {"neighbors", %{"slug" => "durability", "depth" => 1}, guide},
             {"path", %{"from" => "cartridges", "to" => "hexagonal-architecture"}, guide}
           ]
  end

  test "the agent identifies each mismatch in a scripted response" do
    question = "Find the direct neighbors of durability."

    for {mode, field} <- [
          wrong_tool: "tool",
          wrong_arguments: "arguments",
          wrong_source: "source"
        ] do
      assert {:ok, %{mismatches: [^field]}} = DocumentationReader.exercise(question, mode)
    end
  end
end
