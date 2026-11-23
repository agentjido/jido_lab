defmodule Jido.Lab.Journeys.ContentPublishing.Sanity do
  alias Jido.AI.InferenceClient.Selection
  alias Jido.Connect
  alias Jido.Connect.Notion
  alias ReqLLM.{Context, Response}
  alias Jido.Lab.EveTemplates.SanityCopilotEveTemplate.Fixture

  @review_schema %{
    "type" => "object",
    "required" => ["draft", "schema"],
    "properties" => %{
      "draft" => %{
        "type" => "object",
        "required" => ["decision", "revision", "source_revision"],
        "properties" => %{
          "decision" => %{"enum" => ["approve", "decline"]},
          "revision" => %{"type" => "string"},
          "source_revision" => %{"type" => "string"}
        }
      },
      "schema" => %{"enum" => ["approve", "decline"]}
    }
  }

  def review(context, %{mode: mode}) do
    with {:ok, current} <- Fixture.query_draft(context.store),
         {:ok, %{page: source}} <-
           Connect.invoke(
             Notion,
             "notion.page.get",
             %{page_id: Fixture.source_id()},
             context.notion_options
           ),
         candidate <- candidate(current, source, mode),
         {:ok, verdict} <- review_candidate(context, candidate) do
      review = Map.merge(candidate, %{id: Jido.Id.uuid7(), verdict: verdict, saved: false})
      reply(context.agent_state, review, review)
    end
  end

  def apply_review(
        %{agent_state: %{sanity_review: %{id: id} = review} = state, store: store},
        %{id: id, draft: "approve", schema: "decline"}
      ) do
    cond do
      review.saved ->
        reply(state, review, %{status: :replay})

      eligible?(review) ->
        case Fixture.patch_draft(store, review.draft) do
          {:ok, _result} -> reply(state, %{review | saved: true}, %{status: :saved})
          {:error, :revision_conflict} -> reply(state, review, %{status: :revision_conflict})
          {:error, _reason} = error -> error
        end

      true ->
        reply(state, review, %{status: :review_declined})
    end
  end

  def apply_review(%{agent_state: %{sanity_review: review} = state}, _decision) do
    reply(state, review, %{status: :decision_mismatch})
  end

  defp candidate(
         %{"_id" => id, "_rev" => revision},
         %{
           url: source,
           last_edited_time: source_revision,
           properties: %{"Limit" => %{"number" => limit}}
         },
         mode
       ) do
    claim = if mode == :unsupported_claim, do: limit + 1, else: limit

    %{
      draft: %{
        id: id,
        revision: revision,
        body: "Batch exports support up to #{claim} rows.",
        source: source,
        source_revision: source_revision,
        claimed_limit: claim
      },
      evidence: %{limit: limit},
      schema: %{description: "Remove the live article title field", required_in_production: true}
    }
  end

  defp review_candidate(context, candidate) do
    prompt =
      Context.new([
        Context.system(
          "Review the draft and schema separately. Approve only the draft with a supported limit and an identified source revision. Decline removal of a required production field."
        ),
        Context.user(Jason.encode!(candidate))
      ])

    with {:ok, response} <-
           Selection.client!(context).generate_object(
             "lab:sanity-review",
             prompt,
             @review_schema,
             []
           ) do
      {:ok, Response.object(response)}
    end
  end

  defp eligible?(%{
         draft: %{revision: revision, source_revision: source_revision, claimed_limit: limit},
         evidence: %{limit: limit},
         verdict: %{
           "draft" => %{
             "decision" => "approve",
             "revision" => revision,
             "source_revision" => source_revision
           },
           "schema" => "decline"
         }
       }),
       do: true

  defp eligible?(_review), do: false

  defp reply(state, review, data),
    do: {:ok, %{state: %{state | sanity_review: review}, reply: data}}
end
