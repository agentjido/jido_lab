defmodule Jido.Lab.Web.ArticleCardsLive do
  use Jido.Lab.Web, :live_view

  alias Jido.Lab.EveTemplates.EveTanstackStartTemplate, as: Search
  alias Jido.Lab.EveTemplates.EveTanstackStartTemplate.Cards

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:articles, Search.articles()) |> load(:valid)}
  end

  @impl true
  def handle_event("show-results", %{"fixture" => "valid"}, socket),
    do: {:noreply, load(socket, :valid)}

  def handle_event("show-results", %{"fixture" => "incomplete"}, socket),
    do: {:noreply, load(socket, :incomplete)}

  @impl true
  def render(assigns) do
    ~H"""
    <div id="article-search-fixture">
      <div class="flex gap-2">
        <button type="button" phx-click="show-results" phx-value-fixture="valid">Show search results</button>
        <button type="button" phx-click="show-results" phx-value-fixture="incomplete">
          Try a missing destination
        </button>
      </div>
      <p :if={@error} role="alert">{@error}</p>
      <Jidoka.UI.LiveView.surface :if={@surface} surface={@surface} components={Cards} />
      <section :for={article <- @articles} id={article.id} class="panel">
        <h3>{article.title}</h3>
        <p>{article.summary}</p>
      </section>
    </div>
    """
  end

  defp load(socket, mode) do
    case Search.exercise(mode) do
      {:ok, surface, _cards} ->
        assign(socket, surface: surface, error: nil)

      {:error, %Jidoka.UI.Error{}} ->
        assign(socket, surface: nil, error: "A card needs a title and an article destination.")

      _ ->
        assign(socket, surface: nil, error: "The article search failed.")
    end
  end
end
