defmodule Jido.Lab.EmailTriageTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.EmailTriage

  @moduletag :lab_verification

  test "labels the fixture inbox and counts the missed urgent message" do
    assert {{:ok, result}, writes} = EmailTriage.exercise("modify")

    assert writes == %{
             "m1" => "Label_urgent",
             "m2" => "Label_routine",
             "m3" => "Label_routine",
             "m4" => "Label_routine"
           }

    assert result == %{labels: writes, missed_count: 1, missed_ids: ["m2"]}
  end

  test "metadata-only connection cannot write any label" do
    assert {{:error, %Jido.Connect.Error.AuthError{reason: :missing_scopes}}, writes} =
             EmailTriage.exercise("metadata")

    assert writes == %{}
  end
end
