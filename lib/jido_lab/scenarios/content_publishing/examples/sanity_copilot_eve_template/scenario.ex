defmodule Jido.Lab.EveTemplates.SanityCopilotEveTemplate do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../sanity.ex"]

  alias Jido.Lab.Runtime
  alias __MODULE__.{Fixture, Reviewer}
  alias Jido.Lab.Journeys.ContentPublishing.Agent

  @impl true
  def definition do
    %{
      id: "sanity-copilot-eve-template",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.sanity.review")
      },
      summary: "Review a Notion source and apply one revision-bound Sanity draft update.",
      packages: ~w(jido jido_ai jido_connect jido_connect_notion),
      fixture: "Notion client, Sanity HTTP fixture, and scripted independent reviewer",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/sanity-copilot-eve-template"
    }
  end

  @impl true
  def steps, do: [{"Review both changes and apply only the draft edit", &prove/1}]

  def exercise(mode \\ :approved) do
    Fixture.observe(fn store ->
      context = %{
        store: store,
        notion_options: Fixture.notion_options(store),
        jido_ai_inference_client: Reviewer
      }

      initial = Fixture.snapshot(store)

      Runtime.with_agent(Agent, fn agent ->
        with {:ok, review} <- call(agent, Agent.review_signal!(%{mode: mode}), context),
             %{requests: []} <- Fixture.snapshot(store),
             {:ok, outcome} <- decide(agent, review, context, mode) do
          {:ok,
           %{review: review, outcome: outcome, before: initial, after: Fixture.snapshot(store)}}
        else
          other -> {:error, {:unexpected_content_review, other}}
        end
      end)
    end)
  end

  defp decide(agent, %{id: id}, context, mode) do
    signal = Agent.apply_signal!(%{id: id, draft: "approve", schema: "decline"})

    if mode == :revision_conflict, do: Fixture.advance_draft(context.store)

    with {:ok, %{status: status}} <- call(agent, signal, context) do
      if status == :saved do
        with {:ok, %{status: :replay}} <- call(agent, signal, context), do: {:ok, status}
      else
        {:ok, status}
      end
    end
  end

  defp call(agent, signal, context) do
    case Jido.AgentServer.call(agent, signal, context: context) do
      {:ok, %{status: :committed, reply: %{data: data}}} -> {:ok, data}
      {:ok, %{status: :failed, error: error}} -> {:error, error}
      {:error, _reason} = error -> error
    end
  end

  defp prove(state) do
    with {:ok,
          %{
            outcome: :saved,
            review: %{draft: draft, schema: schema},
            before: %{notion: notion, published: published, schema: schema_version},
            after: %{
              notion: notion,
              published: published,
              schema: schema_version,
              requests: [%{operation: :patch}]
            }
          }} <- exercise() do
      {:ok, state,
       [
         {"Reviewed revision", draft.revision},
         {"Approved draft", draft.body},
         {"Notion evidence", "#{draft.source} @ #{draft.source_revision}"},
         {"Declined schema change", schema.description},
         {"Sanity effects", "1 draft update after replay · 0 schema deployments"},
         {"Source and published article", "Unchanged"}
       ]}
    else
      other -> {:error, {:unexpected_content_evidence, other}}
    end
  end
end
