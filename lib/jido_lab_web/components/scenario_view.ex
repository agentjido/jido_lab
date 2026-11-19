defmodule JidoLabWeb.ScenarioView do
  @moduledoc "The shared page for run controls, evidence, and example source."

  use JidoLabWeb, :html

  alias JidoLab.{Catalog, Run}

  embed_templates "scenario_html/*"

  def show(assigns) do
    assigns = assign(assigns, :history, if(assigns.run, do: assigns.run.history, else: []))
    show_page(assigns)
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

  attr :values, :list, required: true

  defp evidence_values(assigns) do
    ~H"""
    <dl class="evidence-values">
      <div :for={{key, value} <- @values}>
        <dt>{key}</dt>
        <dd><pre tabindex="0">{value}</pre></dd>
      </div>
    </dl>
    """
  end
end
