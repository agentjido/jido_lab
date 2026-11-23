defmodule Jido.Lab.Journeys.ResearchAndAnalysis.Articles do
  def search(%{mode: :valid, topic: topic}, articles) do
    cards =
      for article <- articles, article.topic == topic do
        %{"title" => article.title, "href" => "##{article.id}", "summary" => article.summary}
      end

    {:ok, %{cards: cards}}
  end

  def search(%{mode: :incomplete, topic: topic}, articles) do
    {:ok, %{cards: [first | rest]}} = search(%{mode: :valid, topic: topic}, articles)
    {:ok, %{cards: [Map.delete(first, "href") | rest]}}
  end
end
