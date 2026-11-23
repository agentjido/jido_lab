defmodule Jido.Lab.DesktopOfficeExports do
  use Jido.Lab.Scenario,
    sources: [
      "../../../../../priv/lab_desktop/desktop_runner.mjs",
      "../../../../../priv/lab_desktop/office_editor.cjs",
      "../../../../../priv/lab_desktop/office_editor.html",
      "../../../../../priv/lab_desktop/office_editor.css",
      "../../../../../priv/lab_desktop/office_editor.js",
      "../../../../../priv/lab_desktop/office_preload.cjs"
    ]

  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.DesktopOfficeExports.Artifact

  @fields %{
    workbook: %{paper: 7, pens: 12, formula: "=SUM(B2:B3)"},
    document: %{
      title: "Quarterly handoff",
      title_style: "H1",
      section: "Next steps",
      section_style: "H2",
      link_text: "Read the policy",
      link_url: "https://office.example.test/policy"
    }
  }

  defmodule Worker do
    use Jido.Agent, name: "lab_desktop_office_exports"

    routes do
      signal_source("/lab/desktop-office")

      route "lab.desktop_office.export", as: :export do
        action %{}, context: context do
          Jido.Lab.DesktopOfficeExports.run_editor(context.signal.data)
        end

        state(:unchanged)
        reply("lab.desktop_office.exported", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "desktop-office-exports",
      summary: "Enter stock and format a handoff through a desktop app, then grade both exports.",
      packages: ~w(jido),
      fixture: "Local Electron editor, actual XLSX and DOCX files, and scripted model review"
    }
  end

  @impl true
  def steps do
    [
      {"Save a stock workbook and check its cells and total", &prove(&1, :workbook)},
      {"Export a handoff document and check its headings and link", &prove(&1, :document)}
    ]
  end

  def export(mode, changed_fields \\ %{}) do
    fields = Map.merge(Map.fetch!(@fields, mode), changed_fields)

    Runtime.with_agent(Worker, fn agent ->
      signal = Worker.export_signal!(%{mode: mode, fields: fields})

      case Jido.AgentServer.call(agent, signal, 25_000) do
        {:ok, %{status: :committed, reply: %{data: outcome}}} -> {:ok, outcome}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end)
  end

  def run_editor(%{mode: mode} = request) do
    if node = System.find_executable("node") do
      script = Application.app_dir(:jido_lab, "priv/lab_desktop/desktop_runner.mjs")

      case System.cmd(node, [script, Jason.encode!(request)], stderr_to_stdout: true) do
        {output, 0} -> inspect_export(mode, output)
        {output, _status} -> {:error, {:desktop_process, String.trim(output)}}
      end
    else
      {:error, :node_required_for_desktop_fixture}
    end
  end

  defp inspect_export(mode, output) do
    with {:ok, %{"filename" => filename, "archive" => base64}} <- Jason.decode(output),
         {:ok, archive} <- Base.decode64(base64),
         {:ok, report} <- Artifact.read(mode, archive) do
      {:ok, %{file: filename, bytes: byte_size(archive), report: report}}
    else
      _ -> {:error, :invalid_office_export}
    end
  end

  defp prove(state, mode) do
    with {:ok, outcome} <- export(mode),
         :ok <- Artifact.check(mode, outcome.report),
         {:ok, summary} <- review(mode, outcome) do
      {:ok, state,
       [
         {"Saved file", "#{outcome.file} | #{outcome.bytes} bytes"},
         {"Export contents", report(mode, outcome.report)},
         {"Scripted model review", summary}
       ]}
    end
  end

  defp review(:workbook, evidence) do
    ScriptedReview.run(
      "Check that Stock contains Paper and Pens with counts 7 and 12 and that the SUM is 19.",
      evidence,
      "Stock contains both quantities. The saved SUM uses both quantity cells and equals 19."
    )
  end

  defp review(:document, evidence) do
    ScriptedReview.run(
      "Check the heading levels and that the saved reference links to the policy URL.",
      evidence,
      "Quarterly handoff has Heading 1. Next steps has Heading 2. The reference links to the policy."
    )
  end

  defp report(:workbook, %{items: [first, second], quantities: [a, b], total: total} = sheet) do
    "#{sheet.sheet}\n#{first} | #{a}\n#{second} | #{b}\n#{sheet.formula} | #{total}"
  end

  defp report(:document, %{paragraphs: paragraphs, link: link}) do
    Enum.map_join(paragraphs, "\n", fn
      %{style: "", text: text} -> "#{text} | #{link}"
      %{style: style, text: text} -> "#{style} | #{text}"
    end)
  end
end
