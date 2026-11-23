defmodule Jido.Lab.ReceiptReaderTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.ReceiptReader

  @moduletag :lab_verification

  test "the scripted multimodal path matches all fields for both receipts" do
    assert [
             %{
               "North Market" => "2026-04-17 | USD | 2465 cents | 4/4",
               "Cedar Cafe" => "2026-05-08 | CAD | 1890 cents | 4/4",
               "Incomplete response" => "Rejected"
             }
           ] = run_default(ReceiptReader)
  end
end
