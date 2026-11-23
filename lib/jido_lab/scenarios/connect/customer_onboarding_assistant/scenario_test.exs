defmodule Jido.Lab.CustomerOnboardingAssistantTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.CustomerOnboardingAssistant

  @moduletag :lab_verification

  test "a changed CRM order requires fresh approval and sends only the current Docs draft" do
    assert {:ok, result} = CustomerOnboardingAssistant.exercise()
    assert result.initial.revision == 1
    assert result.initial.source_revision == "order-1"
    assert result.refreshed.revision == 2
    assert result.refreshed.source_revision == "order-2"
    assert result.approved_revision == 2

    assert result.drafts == %{
             "draft-1" => "Onboarding for order 301\n- Provision 10 seats\n",
             "draft-2" => "Onboarding for order 301\n- Provision 14 seats\n"
           }

    assert result.posts == [
             %{
               room: "C1",
               thread: "1700000000.000001",
               text: result.drafts["draft-2"] <> "Reviewed Docs draft draft-2 (order-2)"
             }
           ]
  end
end
