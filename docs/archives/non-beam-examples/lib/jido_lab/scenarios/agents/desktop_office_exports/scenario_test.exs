defmodule Jido.Lab.DesktopOfficeExportsTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.DesktopOfficeExports
  alias Jido.Lab.DesktopOfficeExports.Artifact

  @moduletag :lab_verification

  test "the desktop workbook saved both cells, the formula, and its numerical result" do
    assert {:ok, %{file: "stock.xlsx", bytes: size, report: report}} =
             DesktopOfficeExports.export(:workbook)

    assert size > 0

    assert report == %{
             sheet: "Stock",
             headers: ["Item", "Count"],
             items: ["Paper", "Pens"],
             quantities: [7, 12],
             total_label: "Total",
             formula: "SUM(B2:B3)",
             total: 19
           }

    assert :ok = Artifact.check(:workbook, report)
  end

  test "the workbook grader catches a saved formula that omits Pens" do
    assert {:ok, %{report: report}} =
             DesktopOfficeExports.export(:workbook, %{formula: "=SUM(B2:B2)"})

    assert %{quantities: [7, 12], formula: "SUM(B2:B2)", total: 7} = report
    assert {:error, {:export_mismatch, [:formula, :total]}} = Artifact.check(:workbook, report)
  end

  test "the desktop document exported the heading styles and external link" do
    assert {:ok, %{file: "handoff.docx", bytes: size, report: report}} =
             DesktopOfficeExports.export(:document)

    assert size > 0

    assert report == %{
             paragraphs: [
               %{style: "Heading1", text: "Quarterly handoff"},
               %{style: "Heading2", text: "Next steps"},
               %{style: "", text: "Read the policy"}
             ],
             link: "https://office.example.test/policy"
           }

    assert :ok = Artifact.check(:document, report)
  end

  test "the document grader catches an unformatted section and a different hyperlink" do
    assert {:ok, %{report: report}} =
             DesktopOfficeExports.export(:document, %{
               section_style: "",
               link_url: "https://office.example.test/archive"
             })

    assert %{style: "", text: "Next steps"} in report.paragraphs
    assert report.link == "https://office.example.test/archive"
    assert {:error, {:export_mismatch, [:link, :paragraphs]}} = Artifact.check(:document, report)
  end
end
