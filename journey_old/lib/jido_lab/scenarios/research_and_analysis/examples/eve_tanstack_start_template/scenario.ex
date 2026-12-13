defmodule Jido.Lab.EveTemplates.EveTanstackStartTemplate do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../articles.ex"]

  alias Jido.Lab.Journeys.ResearchAndAnalysis.Agent

  alias Jido.Lab.ScriptedReview
  alias Jido.Lab.EveTemplates.EveTanstackStartTemplate.Cards
  alias Jidoka.UI
  alias Jidoka.UI.Surface

  @articles [
    %{
      id: "realm",
      title: "Realm storage updates",
      topic: "release",
      summary: "Changes to file storage."
    },
    %{
      id: "chat",
      title: "Chat delivery updates",
      topic: "release",
      summary: "Changes to message delivery."
    },
    %{
      id: "ui",
      title: "UI component updates",
      topic: "release",
      summary: "Changes to the surface."
    },
    %{
      id: "start",
      title: "First project",
      topic: "guide",
      summary: "Create an agent and send a signal."
    }
  ]

  @impl true
  def definition do
    %{
      id: "eve-tanstack-start-template",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.article_search.find")
      },
      summary: "Render typed search cards with local destinations and reject a malformed card.",
      packages: ~w(jido jidoka_ui),
      fixture: "Local article index and scripted evidence review",
      live_view: Jido.Lab.Web.ArticleCardsLive,
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-tanstack-start-template"
    }
  end

  @impl true
  def steps, do: [{"Render three cards and reject an incomplete result", &prove/1}]

  def articles, do: Enum.filter(@articles, &(&1.topic == "release"))

  def exercise(mode) do
    Agent.with_fixture(fn agent ->
      signal = Agent.find_signal!(%{mode: mode, topic: "release"})

      with {:ok, %{status: :committed, reply: %{data: %{cards: cards}}}} <-
             Jido.AgentServer.call(agent, signal, context: %{articles: @articles}) do
        owner = Jido.AgentServer.snapshot(agent).agent_address
        make_surface(owner, cards)
      end
    end)
  end

  defp make_surface(owner, cards) do
    catalog = Cards.catalog()
    ids = Enum.map(Enum.with_index(cards, 1), fn {_, index} -> "result-#{index}" end)

    nodes =
      for {id, properties} <- Enum.zip(ids, cards), into: %{} do
        {id, %{component: "search_card", props: properties}}
      end
      |> Map.put("results", %{component: "stack", children: ids})

    with {:ok, view} <-
           UI.define(
             %{name: "article-results", catalog: catalog.id, root: "results", nodes: nodes},
             catalog: catalog
           ),
         {:ok, projection} <- UI.project(view, %{}),
         {:ok, region} <-
           UI.instantiate(projection, id: "results", owner: owner, revision: 1, catalog: catalog),
         {:ok, surface} <- Surface.compose("article-cards", region) do
      {:ok, surface, cards}
    end
  end

  defp prove(state) do
    with {:ok, _surface, cards} <- exercise(:valid),
         {:error, %UI.Error{}} <- exercise(:incomplete),
         {:ok, review} <-
           ScriptedReview.run(
             "Confirm three typed cards with article links. Check that validation rejects a missing link.",
             cards,
             "All three valid cards have the expected destinations."
           ) do
      results = Enum.map_join(cards, "\n", &"#{&1["title"]} → #{&1["href"]}")

      {:ok, state,
       [
         {"Search cards", results},
         {"Incomplete result", "A card needs a title and an article destination."},
         {"Scripted model review", review}
       ]}
    else
      other -> {:error, {:unexpected_article_card_result, other}}
    end
  end
end
