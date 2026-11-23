defmodule Jido.Lab.EveTemplates.EveContentAgentTemplateTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.EveTemplates.EveContentAgentTemplate

  @moduletag :lab_verification

  @url "https://notion.test/release-source"
  @revision "2026-11-23T10:00:00Z"
  @body "Keep export links open for 48 hours."

  test "only the current writer's approval publishes the styled claim and source link" do
    assert {:ok,
            %{
              page: "published-1",
              initial: %{body: "Keep export links open for 24 hours."},
              current: %{body: @body, revision: @revision, url: @url},
              writes: [%{id: "published-1", actor: "UWRITER", input: input}]
            }} = EveContentAgentTemplate.exercise()

    assert %{
             parent: %{page_id: "approved-notes"},
             children: [
               %{
                 paragraph: %{
                   rich_text: [
                     %{text: %{content: @body <> " "}},
                     %{text: %{content: "Source " <> @revision, link: %{url: @url}}}
                   ]
                 }
               }
             ]
           } = input
  end

  test "the workbench shows the stale and saved text and the exact cited revision" do
    assert [
             %{
               "Style check" => "Rejected the draft with a banned word",
               "Stale draft" => "Keep export links open for 24 hours. · 0 writes",
               "Approved draft" => @body,
               "Notion citation" => @url <> " @ " <> @revision,
               "Saved page" => "published-1 · 1 write after replay"
             }
           ] = run_default(EveContentAgentTemplate)
  end
end
