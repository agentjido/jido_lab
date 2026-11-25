defmodule Jido.Lab.Web.Workbench do
  @moduledoc "The journey explorer, scenario workspace, and inspector."

  use Jido.Lab.Web, :html

  alias Jido.Lab.{Catalog, Evidence, Inference, Run, SignalStep}
  alias Jido.Lab.Inference.Settings
  alias Jido.Lab.Scenario.Step
  alias Jido.Lab.Web.{EvidenceView, Preview}

  embed_templates "workbench/*"

  attr :selection, :map, required: true

  def inference_switch(assigns) do
    assigns =
      assign(assigns,
        live: Settings.enabled?(assigns.selection),
        configured: Settings.configured?(assigns.selection)
      )

    ~H"""
    <div id="inference-mode" class="wb-inference-mode" role="group" aria-label="Inference mode">
      <button
        type="button"
        class="btn btn-ghost btn-xs"
        aria-pressed={to_string(!@live)}
        phx-click="inference-mode"
        phx-value-mode="offline"
      >Offline</button>
      <button
        type="button"
        class="btn btn-ghost btn-xs"
        aria-pressed={to_string(@live)}
        title={if @configured, do: @selection["model"], else: "Save a model in Settings first"}
        phx-click="inference-mode"
        phx-value-mode="live"
      >Live LLM</button>
    </div>
    """
  end

  defp entry_path(id, filters), do: ~p"/workbench/#{id}?#{filters}"

  defp journey_path(journey, nil, filters), do: ~p"/journeys/#{journey.id}?#{filters}"

  defp journey_path(journey, use_case, filters),
    do: ~p"/journeys/#{journey.id}/#{use_case.id}?#{filters}"

  defp journey_levels(assigns) do
    ~H"""
    <nav class="wb-journey-levels" aria-label="Journey levels">
      <ol role="list">
        <li>
          <.journey_icon name={:journey} /><.link patch={~p"/journeys?#{@filters}"}>Journeys</.link>
        </li>
        <li :if={@use_case}>
          <.journey_icon name={:chevron} />
          <.link patch={journey_path(@journey, nil, @filters)}>{@journey.title}</.link>
        </li>
        <li :if={@current == :scenario}>
          <.journey_icon name={:chevron} />
          <.link patch={journey_path(@journey, @use_case, @filters)}>{@use_case.title}</.link>
        </li>
        <li aria-current="page">
          <.journey_icon name={:chevron} />
          {%{journey: "Journey", use_case: "Use case", scenario: "Scenario"}[@current]}
        </li>
      </ol>
    </nav>
    """
  end

  defp journey_branch_row(assigns) do
    ~H"""
    <div class="wb-journey-branch-row">
      <button
        type="button"
        aria-label={"Toggle #{@title}"}
        aria-expanded={to_string(@expanded)}
        aria-controls={@controls}
        phx-click="toggle-journey-branch"
        phx-value-journey={@journey_id}
        phx-value-use-case={@use_case_id}
      ><.journey_icon name={:chevron} /></button>
      <.link patch={@path} aria-current={if @current, do: "page"}>
        <.journey_icon name={@level} /><span>{@title}</span>
      </.link>
    </div>
    """
  end

  # Heroicons v2.2.0, 24px outline. See priv/static/assets/heroicons-LICENSE.txt.
  @journey_icons %{
    journey:
      "M9 6.75V15m6-6v8.25m.503 3.498 4.875-2.437c.381-.19.622-.58.622-1.006V4.82c0-.836-.88-1.38-1.628-1.006l-3.869 1.934c-.317.159-.69.159-1.006 0L9.503 3.252a1.125 1.125 0 0 0-1.006 0L3.622 5.689C3.24 5.88 3 6.27 3 6.695V19.18c0 .836.88 1.38 1.628 1.006l3.869-1.934c.317-.159.69-.159 1.006 0l4.994 2.497c.317.158.69.158 1.006 0Z",
    use_case:
      "M2.25 7.125C2.25 6.504 2.754 6 3.375 6h6c.621 0 1.125.504 1.125 1.125v3.75c0 .621-.504 1.125-1.125 1.125h-6a1.125 1.125 0 0 1-1.125-1.125v-3.75ZM14.25 8.625c0-.621.504-1.125 1.125-1.125h5.25c.621 0 1.125.504 1.125 1.125v8.25c0 .621-.504 1.125-1.125 1.125h-5.25a1.125 1.125 0 0 1-1.125-1.125v-8.25ZM3.75 16.125c0-.621.504-1.125 1.125-1.125h5.25c.621 0 1.125.504 1.125 1.125v2.25c0 .621-.504 1.125-1.125 1.125h-5.25a1.125 1.125 0 0 1-1.125-1.125v-2.25Z",
    scenario:
      "M5.25 5.653c0-.856.917-1.398 1.667-.986l11.54 6.347a1.125 1.125 0 0 1 0 1.972l-11.54 6.347c-.75.412-1.667-.13-1.667-.986V5.653Z",
    chevron: "m8.25 4.5 7.5 7.5-7.5 7.5"
  }

  defp journey_icon(assigns) do
    assigns = assign(assigns, :path, Map.fetch!(@journey_icons, assigns.name))

    ~H"""
    <svg
      class="wb-journey-icon"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.5"
      stroke-linecap="round"
      stroke-linejoin="round"
      aria-hidden="true"
      focusable="false"
    >
      <path d={@path} />
    </svg>
    """
  end

  defp journey_packages(journey, use_case) do
    if(use_case, do: [use_case], else: journey.use_cases)
    |> Enum.flat_map(& &1.scenarios)
    |> Enum.flat_map(&(&1.entry[:packages] || []))
    |> Enum.uniq()
  end

  def tabs(%{kind: :runnable, live_view: _view}),
    do: [
      {"run", "Live"},
      {"checks", "Guided checks"},
      {"guide", "Guide"},
      {"source", "Source"},
      {"verify", "Test"}
    ]

  def tabs(%{kind: :runnable}),
    do: [{"run", "Run"}, {"source", "Source"}, {"verify", "Test"}]

  def tabs(%{kind: :planned}), do: [{"guide", "Outline"}]
  def tabs(%{kind: :reference}), do: [{"source", "Source"}, {"guide", "Guide"}]

  def single_step?(entry), do: match?([_], entry.module.steps()) and entry.module.commands() == []

  defp run_inference(:lab_settings, selection) do
    cond do
      Settings.enabled?(selection) ->
        {"Live LLM", Inference.label(selection)}

      Settings.configured?(selection) ->
        {"Scripted LLM responses", "Switch to Live LLM in the header"}

      true ->
        {"Scripted LLM responses", "Set up a live model in Settings"}
    end
  end

  defp run_inference(:fixture, _selection), do: {"Scripted LLM responses only", nil}
  defp run_inference(nil, _selection), do: {"No LLM", nil}

  defp run_action(entry, run) do
    case {single_step?(entry), is_nil(run)} do
      {true, true} -> "Run scenario"
      {true, false} -> "Run again"
      {false, true} -> "Start run"
      {false, false} -> "Start new run"
    end
  end

  def run_status(nil), do: "Ready"
  def run_status(%Run{status: :passed}), do: "Completed"
  def run_status(run), do: run.status |> Atom.to_string() |> String.capitalize()

  def badge("Running"), do: "badge-info"
  def badge("Completed"), do: "badge-success"
  def badge("Passed"), do: "badge-success"
  def badge("Failed"), do: "badge-error"
  def badge(_status), do: "badge-ghost"

  defp step_rows(module, run) do
    for {step, index} <- Enum.with_index(module.steps()) do
      trace = if run, do: Map.get(run.traces, index)
      {Step.label(step), Step.signal_type(step), step_status(run, index), trace}
    end
  end

  defp trace_value(value),
    do: inspect(value, pretty: true, width: 76, limit: :infinity, printable_limit: :infinity)

  defp trace_time(microseconds) when microseconds < 1_000, do: "#{microseconds} µs"
  defp trace_time(microseconds), do: "#{Float.round(microseconds / 1_000, 1)} ms"

  defp trace_status(nil), do: nil

  defp trace_status(status) when is_atom(status) or is_binary(status),
    do: status |> to_string() |> String.replace("_", " ") |> String.capitalize()

  defp trace_reply_status(%{data: %{status: status}}), do: trace_status(status)
  defp trace_reply_status(_reply), do: nil

  defp trace_check_output(%{data: %{check: %{output: output}}}) when is_binary(output), do: output
  defp trace_check_output(_reply), do: nil

  defp signal_steps(module) do
    for {_label, %SignalStep{} = step} <- module.steps(), do: step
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
    block = Evidence.normalize(result, evidence_source(entry, result))

    if block.source && !List.keymember?(entry.files, block.source.file, 0),
      do: %{block | source: nil},
      else: block
  end

  defp evidence_source(%{primary_agent: agent} = entry, values) when is_list(values) do
    if List.keymember?(values, "Input signal", 0),
      do: Map.take(agent, [:file, :focus]),
      else: evidence_source(entry, nil)
  end

  defp evidence_source(%{files: [{name, _} | _]}, _result), do: %{file: name}
  defp evidence_source(_entry, _result), do: nil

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
      <p :if={@plan[:source_url]}>
        <a href={@plan.source_url}>View source template</a>
      </p>
      {Preview.markdown(@plan.guide)}
    </div>
    """
  end
end
