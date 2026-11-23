defmodule Jido.Lab.ConnectCatalog.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "finds the tool and reads its matching descriptor" do
    assert [%{"Matching tools" => "mcp.tools.list"}, %{"Descriptor" => descriptor}] =
             run_default(Jido.Lab.ConnectCatalog)

    assert descriptor =~ "mcp:action:mcp.tools.list"
  end
end
