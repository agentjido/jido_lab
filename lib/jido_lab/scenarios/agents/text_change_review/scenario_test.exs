defmodule Jido.Lab.TextChangeReviewTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.TextChangeReview

  @moduletag :lab_verification

  test "finds each planted section change and checks the two translation variants" do
    assert [
             %{
               "Agreement changes" =>
                 "Changed 1 | Invoices due in 30 days. → Invoices due in 45 days.\nRemoved 2 | Send notice by mail.\nAdded 4 | Return unused stock."
             },
             %{
               "Corrected translation" => "Passed",
               "Translation findings" =>
                 "Missing term: centro de ayuda\nMissing placeholder: %{name}\nExtra placeholder: %{owner}"
             }
           ] = run_default(TextChangeReview)
  end
end
