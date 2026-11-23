defmodule Jido.Lab.ConnectReviewWriteTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.ConnectReviewWrite

  @moduletag :lab_verification

  test "changed payload and stale approvals cannot write, then the refreshed review saves one revision" do
    assert {:ok, result} = ConnectReviewWrite.exercise()
    assert result.initial_revision == "rev-1"
    assert result.view =~ "Source revision: rev-2"
    assert result.view =~ "Approve document revision"
    assert result.draft == "Draft release\nOwner review\nRecord the release date.\n"
    assert result.diff == "rev-2\n+ Record the release date.\n"
    assert result.saved == %{document_id: "release", revision_id: "rev-3", text: result.draft}

    assert result.writes == [
             %{revision: "rev-1", accepted: false},
             %{revision: "rev-2", accepted: true}
           ]
  end
end
