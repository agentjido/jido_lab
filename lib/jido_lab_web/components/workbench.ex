defmodule JidoLabWeb.Workbench do
  @moduledoc "The catalog explorer, scenario workspace, and inspector."

  use JidoLabWeb, :html

  alias JidoLab.{Catalog, Evidence, Run}
  alias JidoLabWeb.EvidenceView

  embed_templates "workbench/*"

  def entry_path(:workbench, nil, filters), do: ~p"/workbench?#{filters}"
  def entry_path(:workbench, id, filters), do: ~p"/workbench/#{id}?#{filters}"
  def entry_path(_route, nil, filters), do: ~p"/?#{filters}"
  def entry_path(_route, id, filters), do: ~p"/scenarios/#{id}?#{filters}"

  def tabs(%{kind: :runnable, live_view: _view}),
    do: [{"run", "Live"}, {"checks", "Guided checks"}, {"guide", "Guide"}, {"source", "Source"}]

  def tabs(%{kind: :runnable}), do: [{"run", "Run"}, {"guide", "Guide"}, {"source", "Source"}]
  def tabs(%{kind: :planned}), do: [{"guide", "Outline"}]
  def tabs(%{kind: :reference}), do: [{"source", "Source"}, {"guide", "Guide"}]

  def status(%{live_view: _view}), do: "status-info"
  def status(%{kind: :runnable}), do: "status-success"
  def status(%{kind: :planned}), do: "status-warning"
  def status(_entry), do: "status-neutral"

  def run_status(nil), do: "Ready"
  def run_status(run), do: run.status |> Atom.to_string() |> String.capitalize()

  def badge("Running"), do: "badge-info"
  def badge("Passed"), do: "badge-success"
  def badge("Failed"), do: "badge-error"
  def badge(_status), do: "badge-ghost"

  defp groups(page) do
    case List.keyfind(page.navigation, page.chapter, 0) do
      {_, _, groups} -> groups
      nil -> []
    end
  end

  defp step_rows(module, run) do
    for {{label, _operation}, index} <- Enum.with_index(module.steps()) do
      {label, step_status(run, index)}
    end
  end

  defp step_status(%Run{next: next, status: status}, index) do
    cond do
      index < next -> "Passed"
      index == next and status == :running -> "Ready"
      index == next and status == :failed -> "Failed"
      true -> "Pending"
    end
  end

  defp step_status(nil, _index), do: "Pending"

  defp evidence(entry, result) do
    fallback =
      case entry.files do
        [{name, _} | _] -> %{file: name}
        [] -> nil
      end

    block = Evidence.normalize(result, fallback)

    if block.source && !List.keymember?(entry.files, block.source.file, 0),
      do: %{block | source: nil},
      else: block
  end

  attr :pane, :string, required: true
  attr :label, :string, required: true
  attr :controls, :string, default: nil
  attr :orientation, :string, default: "vertical"

  defp pane_separator(assigns) do
    ~H"""
    <div
      class="wb-pane-separator"
      data-pane={@pane}
      role="separator"
      tabindex="0"
      aria-label={@label}
      aria-controls={@controls}
      aria-orientation={@orientation}
    >
    </div>
    """
  end

  defp plan_outline(assigns) do
    ~H"""
    <div class="guide">
      <h3>Input</h3>
      <p>{@plan.input}</p>
      <h3>Steps</h3>
      <ol>
        <li :for={step <- @plan.outline}>{step}</li>
      </ol>
      <h3>Expected evidence</h3>
      <p>{@plan.expected}</p>
    </div>
    """
  end
end
