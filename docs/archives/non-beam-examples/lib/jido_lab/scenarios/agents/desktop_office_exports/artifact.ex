defmodule Jido.Lab.DesktopOfficeExports.Artifact do
  import SweetXml

  @workbook ~c"xl/workbook.xml"
  @sheet ~c"xl/worksheets/sheet1.xml"
  @strings ~c"xl/sharedStrings.xml"
  @document ~c"word/document.xml"
  @relationships ~c"word/_rels/document.xml.rels"
  @hyperlink "http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink"

  @expected %{
    workbook: %{
      sheet: "Stock",
      headers: ["Item", "Count"],
      items: ["Paper", "Pens"],
      quantities: [7, 12],
      total_label: "Total",
      formula: "SUM(B2:B3)",
      total: 19
    },
    document: %{
      paragraphs: [
        %{style: "Heading1", text: "Quarterly handoff"},
        %{style: "Heading2", text: "Next steps"},
        %{style: "", text: "Read the policy"}
      ],
      link: "https://office.example.test/policy"
    }
  }

  def read(:workbook, archive) do
    with {:ok, entries} <- contents(archive, [@workbook, @sheet, @strings]),
         %{@workbook => workbook, @sheet => sheet, @strings => strings} <- entries do
      string_table = xpath(strings, ~x"//*[local-name()='si']/*[local-name()='t']/text()"sl)

      cells =
        sheet
        |> xpath(
          ~x"//*[local-name()='c']"l,
          cell: ~x"./@r"s,
          type: ~x"./@t"s,
          formula: ~x"./*[local-name()='f']/text()"s,
          value: ~x"./*[local-name()='v']/text()"s
        )
        |> Map.new(&{&1.cell, cell_value(&1, string_table)})

      {formula, total} = formula_value(cells["B4"])

      {:ok,
       %{
         sheet: xpath(workbook, ~x"//*[local-name()='sheet']/@name"s),
         headers: Enum.map(~w(A1 B1), &Map.get(cells, &1)),
         items: Enum.map(~w(A2 A3), &Map.get(cells, &1)),
         quantities: Enum.map(~w(B2 B3), &Map.get(cells, &1)),
         total_label: cells["A4"],
         formula: formula,
         total: total
       }}
    else
      _ -> {:error, :missing_workbook_parts}
    end
  end

  def read(:document, archive) do
    with {:ok, entries} <- contents(archive, [@document, @relationships]),
         %{@document => document, @relationships => relationships} <- entries do
      paragraphs =
        xpath(
          document,
          ~x"//*[local-name()='body']/*[local-name()='p']"l,
          style: ~x"./*[local-name()='pPr']/*[local-name()='pStyle']/@*[local-name()='val']"s,
          text: ~x".//*[local-name()='t']/text()"sl,
          links: ~x"./*[local-name()='hyperlink']/@*[local-name()='id']"sl
        )

      targets =
        xpath(
          relationships,
          ~x"//*[local-name()='Relationship'][@TargetMode='External']"l,
          id: ~x"./@Id"s,
          type: ~x"./@Type"s,
          url: ~x"./@Target"s
        )

      link =
        case Enum.map(paragraphs, & &1.links) do
          [[], [], [id]] -> Enum.find_value(targets, &matching_link(&1, id))
          _ -> nil
        end

      structure = Enum.map(paragraphs, &%{style: &1.style, text: Enum.join(&1.text)})
      {:ok, %{paragraphs: structure, link: link}}
    else
      _ -> {:error, :missing_document_parts}
    end
  end

  def check(mode, report) do
    mismatches =
      @expected
      |> Map.fetch!(mode)
      |> Enum.sort()
      |> Enum.reject(fn {field, expected} -> Map.get(report, field) === expected end)
      |> Enum.map(&elem(&1, 0))

    case mismatches do
      [] -> :ok
      fields -> {:error, {:export_mismatch, fields}}
    end
  end

  defp contents(archive, files) do
    with {:ok, entries} <- :zip.extract(archive, [:memory, {:file_list, files}]) do
      {:ok, Map.new(entries)}
    end
  end

  defp cell_value(%{type: "s", value: reference}, strings) do
    with {index, ""} when index >= 0 <- Integer.parse(reference), do: Enum.at(strings, index)
  end

  defp cell_value(%{type: type, value: raw, formula: formula}, _strings) when type in ["", "n"] do
    with {value, ""} <- Integer.parse(raw) do
      if formula == "", do: value, else: %{formula: formula, value: value}
    end
  end

  defp cell_value(_cell, _strings), do: nil

  defp formula_value(%{formula: formula, value: value}), do: {formula, value}
  defp formula_value(value), do: {nil, value}

  defp matching_link(%{id: id, type: @hyperlink, url: url}, id), do: url
  defp matching_link(_relationship, _id), do: nil
end
