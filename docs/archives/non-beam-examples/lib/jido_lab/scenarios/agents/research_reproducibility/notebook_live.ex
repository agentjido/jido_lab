defmodule Jido.Lab.Web.ResearchNotebookLive do
  use Jido.Lab.Web, :live_view

  alias Jido.Lab.ResearchReproducibility

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, figure: nil, error: nil)}
  end

  @impl true
  def handle_event("reproduce-figure", _params, socket) do
    case ResearchReproducibility.notebook() do
      {:ok, result} ->
        {:noreply, assign(socket, figure: result.figure, error: nil)}

      {:error, _} ->
        {:noreply, assign(socket, figure: nil, error: "The figure did not pass verification.")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <section class="guide" id="research-notebook">
      <button type="button" phx-click="reproduce-figure">Reproduce figure</button>
      <p :if={@error} role="alert">{@error}</p>
      <figure :if={@figure}>
        <img
          src={"data:image/svg+xml;base64,#{Base.encode64(@figure)}"}
          alt="Mean ticket wait by workflow. Current, 18 minutes. Pilot, 12 minutes."
        />
        <figcaption>Original and replay match byte for byte.</figcaption>
      </figure>
    </section>
    """
  end
end
