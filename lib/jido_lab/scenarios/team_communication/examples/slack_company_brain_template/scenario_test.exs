defmodule Jido.Lab.EveTemplates.SlackCompanyBrainTemplateTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.EveTemplates.SlackCompanyBrainTemplate

  @moduletag :lab_verification

  test "one posted and archived brief cites the allowed revision after revocation" do
    assert {:ok, result} = SlackCompanyBrainTemplate.exercise()
    assert result.paths == ["release-2026-11-23.md"]

    assert result.archive ==
             "Release date 2026-12-01 [Docs public-rev-3]\n#43 Prepare release (https://github.test/example/lab/issues/43)"

    assert result.calls == [
             %{operation: "GitHub issues", actor: "U1"},
             %{operation: "Docs read", actor: "U1", id: "public-release", granted: true},
             %{operation: "Docs read", actor: "U1", id: "private-draft", granted: false},
             %{
               operation: "Slack post",
               room: "C1",
               thread: "1700000000.000001",
               text: result.archive
             }
           ]
  end
end
