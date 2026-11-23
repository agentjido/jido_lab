defmodule Jido.Lab.BrowserFormAndVisualQATest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.BrowserFormAndVisualQA

  @moduletag :lab_verification

  test "the workbench submits one completed form, saves its receipt, and reports two changed regions" do
    assert [
             %{
               "Submitted requests" => "1",
               "Saved receipt" => "REQ-001 | Avery North | avery@example.test | urgent"
             },
             %{
               "Screenshot size" => "640 × 400",
               "Changed regions" => "summary, actions",
               "Pixel differences" => pixel_counts
             }
           ] = run_default(BrowserFormAndVisualQA)

    assert ["header | 0 pixels", "summary | " <> _, "actions | " <> _, "outside | 0 pixels"] =
             String.split(pixel_counts, "\n")
  end

  test "the browser stops a form with a missing email before sending a request" do
    assert {:ok,
            %{
              "requests" => [],
              "records" => [],
              "receipt" => nil,
              "saved_receipt" => nil,
              "validation_blocked" => true
            }} = BrowserFormAndVisualQA.form(:incomplete)
  end

  test "a clean screenshot pair finds no changes in any region" do
    assert {:ok,
            %{
              "before" => digest,
              "after" => digest,
              "regions" => [
                %{"name" => "header", "changed_pixels" => 0},
                %{"name" => "summary", "changed_pixels" => 0},
                %{"name" => "actions", "changed_pixels" => 0},
                %{"name" => "outside", "changed_pixels" => 0}
              ]
            }} = BrowserFormAndVisualQA.screenshots(false)

    assert byte_size(digest) == 64
  end
end
