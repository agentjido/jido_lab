defmodule Jido.Lab.EveTemplates.SanityCopilotEveTemplateTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.EveTemplates.SanityCopilotEveTemplate, as: Scenario

  @moduletag :lab_verification

  @body "Batch exports support up to 5000 rows."
  @source "https://notion.test/batch-export-release"
  @source_revision "2026-11-23T12:00:00Z"

  test "the reviewed revision and citation reach one Sanity draft patch" do
    assert {:ok, %{outcome: :saved, review: review, before: before, after: after_run}} =
             Scenario.exercise()

    assert %{
             "draft" => %{
               "decision" => "approve",
               "revision" => "draft-7",
               "source_revision" => @source_revision
             },
             "schema" => "decline"
           } = review.verdict

    source = %{"url" => @source, "revision" => @source_revision}

    assert [
             %{
               operation: :patch,
               input: %{
                 "id" => "drafts.batch-exports",
                 "ifRevisionID" => "draft-7",
                 "set" => %{"body" => @body, "source" => ^source}
               }
             }
           ] = after_run.requests

    assert %{"body" => @body, "_rev" => "draft-9", "source" => ^source} = after_run.draft
    assert [:sanity_draft, :notion_source] = after_run.reads
    assert after_run.notion == before.notion
    assert after_run.published == before.published
    assert after_run.schema == before.schema
  end

  test "an unsupported claim sends zero mutation requests" do
    assert {:ok, %{outcome: :review_declined, review: review, before: before, after: after_run}} =
             Scenario.exercise(:unsupported_claim)

    assert %{"draft" => %{"decision" => "decline"}, "schema" => "decline"} = review.verdict
    assert after_run.draft == before.draft
    assert after_run.requests == []
  end

  test "a provider revision change rejects the exact reviewed patch" do
    assert {:ok, %{outcome: :revision_conflict, before: before, after: after_run}} =
             Scenario.exercise(:revision_conflict)

    assert [%{operation: :patch, input: %{"ifRevisionID" => "draft-7"}}] = after_run.requests
    assert after_run.draft == Map.put(before.draft, "_rev", "draft-8")
    assert after_run.schema == before.schema
  end

  test "the report displays the review and the effects" do
    assert [
             %{
               "Reviewed revision" => "draft-7",
               "Approved draft" => @body,
               "Notion evidence" => @source <> " @ " <> @source_revision,
               "Declined schema change" => "Remove the live article title field",
               "Sanity effects" => "1 draft update after replay · 0 schema deployments"
             }
           ] = run_default(Scenario)
  end
end
