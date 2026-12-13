defmodule Jido.Lab.EveTemplates.EveTanstackStartTemplate.Cards do
  use Phoenix.Component

  @behaviour Jidoka.UI.LiveView.ComponentSet

  alias Jidoka.UI.SurfaceCatalog
  alias Jidoka.UI.LiveView.Components.Basic

  @impl true
  def catalog do
    basic = Basic.catalog()

    card =
      Zoi.object(%{
        "title" => Zoi.string(),
        "href" => Zoi.string() |> Zoi.regex(~r/\A#[a-z]+\z/),
        "summary" => Zoi.string()
      })

    SurfaceCatalog.new!("lab.article-cards/v1", Map.put(basic.components, "search_card", card), %{})
  end

  @impl true
  def render(%{node: %{component: "search_card"}} = assigns) do
    ~H"""
    <article class="panel" data-search-card={@node.id}>
      <h3>{@node.props["title"]}</h3>
      <p>{@node.props["summary"]}</p>
      <a href={@node.props["href"]}>Read {@node.props["title"]}</a>
    </article>
    """
  end

  def render(assigns), do: Basic.render(assigns)
end
