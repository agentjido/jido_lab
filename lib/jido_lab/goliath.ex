defmodule Jido.Lab.Goliath.RecordEvent do
  @moduledoc "Records the latest event and counts each signal type."

  use Jido.Action, name: "goliath_record_event", schema: Jido.Joi.map()

  @impl true
  def run(_params, %{agent_state: state, signal: signal}) do
    event_counts = Map.update(state.event_counts, signal.type, 1, &(&1 + 1))
    {:ok, %{state | event_counts: event_counts, last_event: signal.type}}
  end
end

defmodule Jido.Lab.Goliath do
  @moduledoc """
  A DSL-defined incident review Agent for Studio definition design.

  Use `definition_map/0` to inspect the root definition or `visual_map/0` to
  include the member Agents and routed Flows. Both functions read compiled
  definitions without starting the Agent or its integrations.
  """

  alias Jido.{Chat, Joi, Memory, Signal}
  alias Jido.Connect.{GitHub, Notion, Zendesk}
  alias Jido.Lab.Goliath.{AuditDesk, CollectSources, EvidenceWorker, Incident, Incidents}
  alias Jido.Lab.Goliath.{RecordEvent, Review}

  use Jido.Agent,
    id: "lab/goliath",
    name: "goliath",
    vsn: 1,
    description: "Coordinates incident intake, evidence collection, review, and audit.",
    metadata: %{purpose: :studio_fixture, workflow: "Incident review"},
    plugins: [
      Jido.Chat.Plugin,
      Jido.Connect.Plugin,
      Jido.Harness.Plugin,
      Jido.Realm.Plugin,
      Jido.Memory.Plugin,
      Jido.Plugin.Bus.DSL,
      Jido.Plugin.Timer.DSL
    ]

  state do
    schema(
      Joi.object(%{
        incident_id: Joi.string(),
        phase: Joi.enum([:intake, :evidence, :review, :closed]),
        severity: Joi.integer() |> Joi.min(0) |> Joi.max(5),
        evidence: Joi.list(Joi.map()),
        event_counts: Joi.map(),
        last_event: Joi.string() |> Joi.nullable()
      })
    )

    initial_state(%{
      incident_id: "INC-042",
      phase: :intake,
      severity: 3,
      evidence: [],
      event_counts: %{},
      last_event: nil
    })
  end

  chat do
    connection :incident_room do
      client(Chat.Telegram.Adapter,
        id: "goliath/incident-room",
        credentials: %{token: env("GOLIATH_TELEGRAM_TOKEN")}
      )

      rooms(["42", "43"])
      commands([Chat.SendMessage, Chat.EditMessage, Chat.AddReaction])
      source(Chat.Telegram.Source, emit: "jido.chat.message.*", options: [interval: 5_000])
    end

    connection :review_desk do
      client(Chat.Slack.Adapter,
        id: "goliath/review-desk",
        credentials: %{token: env("GOLIATH_SLACK_TOKEN")}
      )

      rooms(["C-GOLIATH-REVIEW", "C-GOLIATH-AUDIT"])
      commands([Chat.SendMessage, Chat.EditMessage, Chat.AddReaction])
    end
  end

  connect do
    binding :changes, GitHub do
      actions([GitHub.Actions.GetPullRequest, GitHub.Actions.ListPullRequestReviews])
      triggers(["github.pull_request.updated", "github.webhook.pull_request"])
    end

    binding :support, Zendesk do
      actions([Zendesk.Actions.GetTicket, Zendesk.Actions.ListTicketComments])
      triggers(["zendesk.ticket.changed", "zendesk.ticket.comment.changed"])
    end

    binding :documentation, Notion do
      actions([Notion.Actions.GetPage, Notion.Actions.ListBlockChildren])
    end
  end

  harness do
    provider(:codex)
    cwd(env("GOLIATH_REVIEW_WORKSPACE"))
    sandbox_mode(:read_only)
    turn_runtime_timeout_ms(120_000)
    turn_idle_timeout_ms(30_000)
    session_idle_timeout_ms(300_000)
    approval_timeout_ms(15_000)
    max_queued_turns(4)
    max_queued_bytes(32_768)
  end

  realms do
    realm(:evidence_archive, profile: :files)
    realm(:review_workspace, profile: :program)
    realm(:decision_archive, profile: :files)
  end

  memory Review do
    collection :decisions, max_entries: 32 do
      schema(
        Joi.object(%{incident_id: Joi.string(), outcome: Joi.string(), rationale: Joi.string()})
      )
    end

    collection :working_notes, max_entries: 64 do
      schema(Joi.object(%{incident_id: Joi.string(), source: Joi.string(), text: Joi.string()}))
    end

    external_collection :runbooks,
      store: {Memory.Store.ETS, %{name: :goliath_runbooks, scope: "review"}} do
      schema(
        Joi.object(%{
          repo: Joi.string(),
          title: Joi.string(),
          summary: Joi.string(),
          revision: Joi.string()
        })
      )
    end

    read(:prior_decisions,
      collection: :decisions,
      filters: [:incident_id],
      expose: [:outcome, :rationale],
      limit: 5
    )

    read(:related_runbooks,
      collection: :runbooks,
      filters: [:repo],
      expose: [:title, :summary, :revision],
      limit: 3
    )

    source(:incident_records, operations: [lookup: Incidents.Jido.GetIncident])
  end

  signal_bus do
    name(:goliath_audit)
  end

  schedules do
    schedule(:review_heartbeat, every: 60_000, signal: %{type: "goliath.review.heartbeat"})

    schedule(:daily_audit,
      cron: "0 9 * * 1-5",
      timezone: "Etc/UTC",
      signal: %{type: "goliath.audit.scheduled", data: %{kind: "daily"}}
    )
  end

  topology do
    agent :evidence_workers, EvidenceWorker do
      count(3)
      initial_state(%{desk: "evidence"})
    end

    agent(:audit, AuditDesk)

    connections do
      connect("goliath.evidence.collect", from: :root, to: bus(:goliath_audit))

      connect("goliath.evidence.collect",
        from: bus(:goliath_audit),
        to: :evidence_workers,
        delivery: :broadcast
      )

      connect("goliath.evidence.collected", from: :evidence_workers, to: :root)
      connect("goliath.evidence.collected", from: :evidence_workers, to: :audit)
      connect("goliath.audit.recorded", from: :audit, to: :root)
      connect("goliath.incident.opened", from: bus(:goliath_audit), to: :root)
      connect("goliath.incident.status_changed", from: bus(:goliath_audit), to: :root)
    end
  end

  routes do
    signal_source("/lab/goliath")

    route "goliath.incident.open", Incident.Jido.Open, as: :open_incident do
      state(:unchanged)
      reply("goliath.incident.open_receipt", from: output(:result))
    end

    route "goliath.incident.lookup", Incidents.Jido.GetIncident, as: :lookup_incident do
      state(:unchanged)
      reply("goliath.incident.found", from: output(:result))
    end

    route "goliath.incident.change_status", Incident.Jido.ChangeStatus do
      state(:unchanged)
    end

    route("goliath.incident.opened", RecordEvent)
    route("goliath.incident.status_changed", RecordEvent)

    route "goliath.evidence.collect",
      as: :collect_evidence,
      defaults: %{incident_id: "INC-042"} do
      action %{incident_id: id}, schema: Joi.object(%{incident_id: Joi.string()}) do
        signal =
          Signal.new!("goliath.evidence.collect", %{incident_id: id}, source: "/lab/goliath")

        {:ok, %{incident_id: id}, [emit(signal)]}
      end

      state(:unchanged)
      reply("goliath.evidence.queued", from: output())
    end

    route "goliath.evidence.collected" do
      action evidence,
        schema: Joi.object(%{incident_id: Joi.string(), desk: Joi.string()}),
        output_schema: Joi.object(%{next_state: Joi.map(), receipt: Joi.map()}),
        context: context do
        state = context.agent_state
        next_state = %{state | phase: :evidence, evidence: [evidence | state.evidence]}

        {:ok,
         %{
           next_state: next_state,
           receipt: %{incident_id: evidence.incident_id, count: length(next_state.evidence)}
         }}
      end

      state(from: output(:next_state))
      reply("goliath.evidence.recorded", from: output(:receipt))
    end

    route("goliath.audit.recorded", RecordEvent)
    route("goliath.audit.scheduled", RecordEvent)
    route("goliath.review.heartbeat", RecordEvent)

    route "goliath.review.requested", Review, as: :review do
      state(:unchanged)
      reply("goliath.review.completed", from: output())
    end

    route "goliath.memory.remember_decision", as: :remember_decision do
      action decision,
        schema:
          Joi.object(%{incident_id: Joi.string(), outcome: Joi.string(), rationale: Joi.string()}) do
        {:ok, %{}, [Memory.remember(:decisions, decision.incident_id, decision)]}
      end

      state(:unchanged)
    end

    route "goliath.memory.forget_note", as: :forget_note do
      action %{key: key}, schema: Joi.object(%{key: Joi.string()}) do
        {:ok, %{}, [Memory.forget(:working_notes, key)]}
      end

      state(:unchanged)
    end

    route "goliath.sources.collect", CollectSources, as: :collect_sources do
      state(:unchanged)
      reply("goliath.sources.collected", from: output())
    end

    route "github.pull_request.updated", GitHub.Actions.GetPullRequest do
      state(:unchanged)
    end

    route("github.webhook.pull_request", RecordEvent)

    route "goliath.sources.pull_request_reviews", GitHub.Actions.ListPullRequestReviews do
      state(:unchanged)
    end

    route "zendesk.ticket.changed", Zendesk.Actions.GetTicket do
      state(:unchanged)
    end

    route("zendesk.ticket.comment.changed", RecordEvent)

    route "goliath.sources.ticket_comments", Zendesk.Actions.ListTicketComments do
      state(:unchanged)
    end

    route "goliath.sources.runbook", Notion.Actions.GetPage do
      state(:unchanged)
    end

    route "goliath.sources.runbook_blocks", Notion.Actions.ListBlockChildren do
      state(:unchanged)
    end

    route "jido.chat.message.received" do
      transform %Signal{data: %{"text" => title, "item_id" => id}} do
        Signal.new("goliath.incident.open", %{id: id, title: title, severity: 1},
          source: "/lab/goliath/chat"
        )
      end
    end

    route("jido.chat.message.updated", RecordEvent)
    route("jido.chat.command.send_message", Chat.Plugin.Execute)
    route("jido.chat.command.edit_message", Chat.Plugin.Execute)
    route("jido.chat.command.add_reaction", Chat.Plugin.Execute)
    route("jido.chat.command.send_message.completed", RecordEvent)
    route("jido.chat.command.send_message.failed", RecordEvent)

    route("jido.harness.command.prompt", Jido.Harness.Plugin.Execute)
    route("jido.harness.command.interrupt", Jido.Harness.Plugin.Execute)
    route("jido.harness.command.respond_approval", Jido.Harness.Plugin.Execute)
    route("jido.harness.turn.*", RecordEvent)
    route("jido.harness.approval.requested", RecordEvent)
    route("jido.harness.error.command", RecordEvent)
  end

  @doc "Returns the compiled definition as a Map accepted by `Jido.Agent.define/1`."
  @spec definition_map() :: map()
  def definition_map, do: Map.from_struct(definition())

  @doc "Returns the compiled Agent and Flow definitions indexed by module for graph inspection."
  @spec visual_map() :: %{root: module(), agents: map(), flows: map()}
  def visual_map do
    agents = agent_maps(definition(), %{})

    flows =
      for {_module, agent} <- agents,
          %{handler: %{kind: :flow, target: target}} <- agent.routes,
          reduce: %{} do
        flows -> flow_maps(target, flows)
      end

    %{root: __MODULE__, agents: agents, flows: flows}
  end

  defp agent_maps(%{module: module, topology: topology} = definition, agents) do
    if Map.has_key?(agents, module) do
      agents
    else
      Enum.reduce(
        topology.agents,
        Map.put(agents, module, Map.from_struct(definition)),
        fn member, maps ->
          agent_maps(Jido.Agent.definition(member.definition), maps)
        end
      )
    end
  end

  defp flow_maps(module, flows) do
    if Map.has_key?(flows, module) do
      flows
    else
      flow = module.flow()

      for {_name, %{kind: :call, call: %{kind: :flow, target: target}}} <- flow.components,
          reduce: Map.put(flows, module, Map.from_struct(flow)) do
        maps -> flow_maps(target, maps)
      end
    end
  end
end
