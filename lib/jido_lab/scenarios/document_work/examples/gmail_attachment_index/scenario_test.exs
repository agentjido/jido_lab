defmodule Jido.Lab.GmailAttachmentIndexTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.GmailAttachmentIndex

  @moduletag :lab_verification

  test "replayed Gmail pages leave two files and two exact manifest rows" do
    assert [%{"Attachment IDs" => "agenda, minutes", "Realm files including manifest" => "3"}] =
             run_default(GmailAttachmentIndex)

    assert {:ok, %{rows: [agenda, minutes], contents: contents, files: files}} =
             GmailAttachmentIndex.exercise()

    assert contents == %{"agenda" => "Review schedule\n", "minutes" => "Approved minutes\n"}
    assert files == Enum.sort(["manifest.json", agenda["path"], minutes["path"]])

    for row <- [agenda, minutes] do
      hash = :crypto.hash(:sha256, contents[row["attachment_id"]])
      assert row["sha256"] == Base.encode16(hash, case: :lower)
    end
  end

  test "replay rejects a changed attachment" do
    assert {:error, %{details: %{reason: :changed_attachment}}} =
             GmailAttachmentIndex.exercise(change_file: true)
  end
end
