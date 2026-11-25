defmodule Jido.Lab.Goliath.ReviewPriority do
  @moduledoc "Labels the review queue selected by the incident severity."

  alias Jido.Joi

  use Jido.Action,
    name: "goliath_review_priority",
    schema: Joi.object(%{queue: Joi.enum(["urgent", "expedited", "standard"])}),
    output_schema: Joi.object(%{queue: Joi.string()})

  @impl true
  def run(params, _context), do: {:ok, params}
end

defmodule Jido.Lab.Goliath.CollectSources do
  @moduledoc "Fetches an incident's linked change and support ticket in parallel."

  alias Jido.Connect.{GitHub, Zendesk}
  alias Jido.Joi

  use Jido.Flow,
    name: "goliath_collect_sources",
    schema:
      Joi.object(%{repo: Joi.string(), pull_number: Joi.integer(), ticket_id: Joi.integer()})

  flow do
    parallel "provider_reads" do
      action("pull_request", GitHub.Actions.GetPullRequest,
        params: %{repo: input(:repo), pull_number: input(:pull_number)}
      )

      action("support_ticket", Zendesk.Actions.GetTicket, params: %{ticket_id: input(:ticket_id)})
    end

    output(%{
      pull_request: result("provider_reads", [0, :value]),
      ticket: result("provider_reads", [1, :value])
    })
  end
end

defmodule Jido.Lab.Goliath.Review do
  @moduledoc "Collects evidence and waits for an incident decision."

  alias Jido.Joi
  alias Jido.Lab.Goliath.{CollectSources, Incidents, ReviewPriority}
  alias Jido.Memory.Actions.RecallGranted

  use Jido.Flow,
    name: "goliath_review",
    schema:
      Joi.object(%{
        incident_id: Joi.string(),
        severity: Joi.integer(),
        repo: Joi.string(),
        pull_number: Joi.integer(),
        ticket_id: Joi.integer()
      }),
    output_schema: Joi.object(%{summary: Joi.map(), decision: Joi.string()})

  flow do
    step("load_incident", action: Incidents.Jido.GetIncident, params: %{id: input(:incident_id)})

    step("recall_decisions",
      action: RecallGranted,
      params: %{grant: :prior_decisions, where: %{incident_id: input(:incident_id)}}
    )

    step("recall_runbook",
      action: RecallGranted,
      params: %{grant: :related_runbooks, where: %{repo: input(:repo)}}
    )

    step("collect_sources",
      action: CollectSources,
      params: %{
        repo: input(:repo),
        pull_number: input(:pull_number),
        ticket_id: input(:ticket_id)
      }
    )

    choice "priority" do
      option("urgent",
        condition: input(:severity) >= 4,
        action: ReviewPriority,
        params: %{queue: "urgent"}
      )

      option("expedited",
        condition: input(:severity) >= 2,
        action: ReviewPriority,
        params: %{queue: "expedited"}
      )

      otherwise(action: ReviewPriority, params: %{queue: "standard"})
    end

    step "assemble_packet",
         [
           id <- input(:incident_id),
           incident <- result("load_incident", :result),
           decisions <- result("recall_decisions", :recall),
           runbook <- result("recall_runbook", :recall),
           sources <- result("collect_sources"),
           priority <- result("priority")
         ] do
      {:ok,
       %{
         incident_id: id,
         incident: incident,
         decisions: decisions,
         runbook: runbook,
         sources: sources,
         priority: priority
       }}
    end

    selection "decision" do
      await("approved",
        event: "goliath.review.approved",
        match: %{incident_id: result("assemble_packet", :incident_id)}
      )

      await("rejected",
        event: "goliath.review.rejected",
        match: %{incident_id: result("assemble_packet", :incident_id)}
      )

      timer("expired", after_ms: 900_000)
    end

    output(%{summary: result("assemble_packet"), decision: result("decision", :selected)})
  end
end
