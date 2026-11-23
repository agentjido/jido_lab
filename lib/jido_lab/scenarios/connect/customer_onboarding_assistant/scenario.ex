defmodule Jido.Lab.CustomerOnboardingAssistant do
  use Jido.Lab.Scenario

  alias Jido.{Chat, Connect, UI}
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.CustomerOnboardingAssistant.{Fixture, Record, Review}

  @room "C1"
  @thread "1700000000.000001"

  defmodule Agent do
    use Jido.Agent, name: "lab_customer_onboarding"

    state do
      schema(Jido.Joi.object(%{record: Jido.Joi.string()}))
    end

    routes do
      signal_source("/lab/customer-onboarding")

      route "lab.onboarding.stage", as: :stage do
        action %{}, context: context do
          Jido.Lab.CustomerOnboardingAssistant.stage(context.agent_state, context.fixture)
        end

        state(:unchanged)
        reply("lab.onboarding.staged", from: output())
      end

      route "lab.onboarding.approve" do
        action %{"input" => approval},
          schema:
            Jido.Joi.object(%{"input" => Jido.Joi.object(%{"revision" => Jido.Joi.integer()})}),
          context: context do
          Jido.Lab.CustomerOnboardingAssistant.approve(
            context.agent_state,
            approval,
            context.fixture
          )
        end

        state(:unchanged)
        reply("lab.onboarding.approved", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "customer-onboarding-assistant",
      primary_agent: %{
        module: Jido.Lab.CustomerOnboardingAssistant.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary:
        "Draft a HubSpot order checklist in Docs and send the current approved handoff to Slack.",
      packages:
        ~w(jido ash_jido jido_chat jido_connect jido_connect_hubspot jido_connect_google_docs jido_ui),
      fixture: "HubSpot, Google Docs, and Slack fixtures with Ash ETS and scripted review"
    }
  end

  @impl true
  def steps, do: [{"Draft, reject a stale review, and send the fresh handoff", &prove/1}]

  def exercise do
    Fixture.observe(fn key ->
      with {:ok, record} <- Ash.create(Record) do
        try do
          Runtime.with_agent(Agent, &run(&1, key, record.id), state: %{record: record.id})
        after
          Ash.destroy(record)
        end
      end
    end)
  end

  def stage(state, key) do
    with {:ok, record} <- Ash.get(Record, state.record),
         {:ok, source} <- order(key),
         checklist = "Onboarding for order 301\n- Provision #{source["seats"]} seats\n",
         {:ok, draft} <- write_draft(key, checklist),
         {:ok, updated} <-
           Ash.update(
             record,
             %{source_revision: source["order_revision"], draft_id: draft, checklist: checklist},
             action: :stage
           ) do
      {:ok, Map.take(updated, [:revision, :source_revision, :draft_id, :checklist])}
    end
  end

  def approve(state, %{"revision" => revision}, key) do
    with {:ok, %{revision: ^revision, approved_revision: nil} = record} <-
           Ash.get(Record, state.record),
         {:ok, %{"order_revision" => source_revision}} <- order(key),
         true <- record.source_revision == source_revision,
         {:ok, _} <-
           Jido.Exec.run(Record.Jido.Approve, %{id: record.id, expected_revision: revision}, %{},
             max_attempts: 1
           ),
         {:ok, %{approved_revision: ^revision} = approved} <- Ash.get(Record, record.id),
         {:ok, _} <- send_handoff(key, approved) do
      {:ok, %{approved: approved.approved_revision}}
    else
      {:ok, %Record{}} -> {:error, :approval_unavailable}
      false -> {:error, :stale_order}
      {:error, _} = error -> error
    end
  end

  defp order(key) do
    with {:ok, %{deal: %{properties: properties}}} <-
           Connect.invoke(
             Connect.HubSpot,
             "hubspot.deals.deal.get",
             %{deal_id: "301", properties: ["order_revision", "seats"]},
             Fixture.options(key, :crm)
           ) do
      {:ok, properties}
    end
  end

  defp write_draft(key, checklist) do
    opts = Fixture.options(key, :docs)

    with {:ok, %{document: %{document_id: id}}} <-
           Connect.invoke(
             Connect.Google.Docs,
             "google.docs.document.create",
             %{title: "Onboarding for order 301"},
             opts
           ),
         input = %{
           document_id: id,
           requests: [%{"insert_text" => %{"location" => %{"index" => 1}, "text" => checklist}}]
         },
         {:ok, plan} <-
           Connect.prepare(Connect.Google.Docs, "google.docs.document.batch_update", input, opts),
         {:ok, _} <-
           Connect.commit(
             Connect.Google.Docs,
             plan,
             input,
             Keyword.merge(opts,
               execution_authorization: %{draft_id: id, plan_id: plan.id},
               authorization_validator: fn approval, prepared, _context ->
                 approval.plan_id == prepared.id and approval.draft_id == id
               end
             )
           ) do
      {:ok, id}
    end
  end

  defp send_handoff(key, approved) do
    Chat.send_text(
      Fixture.slack(key),
      @room,
      String.trim_trailing(approved.checklist) <>
        "\nReviewed Docs draft #{approved.draft_id} (#{approved.source_revision})",
      thread_id: @thread
    )
  end

  defp run(agent, key, id) do
    owner = Jido.AgentServer.snapshot(agent).agent_address

    with {:ok, initial} <- call(agent, Agent.stage_signal!(%{}), key),
         {:ok, first} <- Review.surface(initial, owner),
         :ok <- Fixture.revise_order(key),
         {:error, %{details: %{reason: :stale_order}}} <- click(agent, first, key),
         [] <- Fixture.posts(key),
         {:ok, %{approved_revision: nil}} <- Ash.get(Record, id),
         {:ok, refreshed} <- call(agent, Agent.stage_signal!(%{}), key),
         {:ok, second} <- Review.surface(refreshed, owner),
         {:error, %UI.Error{code: :stale_region}} <-
           UI.Interaction.route(Review.click(first), second),
         {:ok, %{approved: 2}} <- click(agent, second, key),
         {:error, %{details: %{reason: :approval_unavailable}}} <- click(agent, second, key),
         {:ok, stored} <- Ash.get(Record, id) do
      {:ok,
       %{initial: initial, refreshed: refreshed, approved_revision: stored.approved_revision}}
    else
      other -> {:error, {:unexpected_onboarding_flow, other}}
    end
  end

  defp click(agent, surface, key) do
    with {:ok, _owner, signal} <- UI.Interaction.route(Review.click(surface), surface),
         do: call(agent, signal, key)
  end

  defp call(agent, signal, key) do
    case Jido.AgentServer.call(agent, signal, context: %{fixture: key}) do
      {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
      {:ok, %{status: :failed, error: reason}} -> {:error, reason}
      {:error, _} = error -> error
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the stale order sends nothing and the single handoff matches the approved checklist.",
             result,
             "The current order's draft was approved and sent once."
           ) do
      {:ok, state,
       [
         {"Initial draft", result.initial.checklist},
         {"Approved draft", result.refreshed.checklist},
         {"Slack handoff", hd(result.posts).text},
         {"Scripted model review", review}
       ]}
    end
  end
end
