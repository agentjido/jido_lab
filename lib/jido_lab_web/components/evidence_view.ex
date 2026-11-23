defmodule Jido.Lab.Web.EvidenceView do
  @moduledoc "Reusable inspector blocks for guided and interactive examples."

  use Jido.Lab.Web, :html

  attr :title, :string, required: true
  attr :id, :string, default: nil
  attr :summary, :string, default: nil
  attr :values, :list, default: []
  attr :source, :map, default: nil

  slot :inner_block

  def block(assigns) do
    ~H"""
    <section class="wb-evidence-block" id={@id}>
      <div class="wb-evidence-heading">
        <h3>{@title}</h3>
        <button
          :if={@source}
          type="button"
          class="btn btn-ghost btn-xs wb-source-link"
          phx-click="source"
          phx-value-file={@source.file}
          phx-value-focus={@source[:focus]}
          aria-label={"View #{@source.file} beside the example"}
          title={@source.file}
        >
          {if @source[:focus], do: "View source", else: "Open file"}
        </button>
      </div>
      <p :if={@summary} class="wb-evidence-summary">{@summary}</p>
      <dl :if={@values != []} class="evidence-values">
        <div :for={{key, value} <- @values}>
          <dt>{key}</dt>
          <dd><pre tabindex="0">{value}</pre></dd>
        </div>
      </dl>
      {render_slot(@inner_block)}
    </section>
    """
  end
end
