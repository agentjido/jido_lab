defmodule Jido.Lab.CustomerOnboardingAssistant do
  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../onboarding.ex", "../../onboarding_record.ex"]

  alias Jidoka.UI
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.Journeys.CustomerCoordination.Agent
  alias Jido.Lab.CustomerOnboardingAssistant.{Fixture, Record, Review}

  @impl true
  def definition do
    %{
      id: "customer-onboarding-assistant",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.onboarding.stage")
      },
      summary:
        "Draft a HubSpot order checklist in Docs and send the current approved handoff to Slack.",
      packages:
        ~w(jido ash_jido jido_chat jido_connect jido_connect_hubspot jido_connect_google_docs jidoka_ui),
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
