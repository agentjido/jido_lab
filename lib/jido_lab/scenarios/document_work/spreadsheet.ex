defmodule Jido.Lab.Journeys.DocumentWork.Spreadsheet do
  import SweetXml

  @worksheet ~c"xl/worksheets/sheet1.xml"
  @workbook_xml ~c"xl/workbook.xml"

  def answer(xlsx, requests) do
    with {:ok, entries} <-
           :zip.extract(xlsx, [:memory, {:file_list, [@workbook_xml, @worksheet]}]),
         %{@workbook_xml => workbook, @worksheet => sheet} <- Map.new(entries) do
      name = xpath(workbook, ~x"//*[local-name()='sheet']/@name"s)

      cells =
        sheet
        |> xpath(
          ~x"//*[local-name()='c'][@t='n']"l,
          ref: ~x"./@r"s,
          value: ~x"./*[local-name()='v']/text()"i
        )
        |> Map.new(&{"#{name}!#{&1.ref}", &1.value})

      case Enum.split_with(requests, &Map.has_key?(cells, &1)) do
        {valid, []} ->
          {:ok, %{answers: Enum.map(valid, &%{cell: &1, value: Map.fetch!(cells, &1)})}}

        {_, missing} ->
          {:error, Jido.Error.execution_error("Workbook cell unavailable", cells: missing)}
      end
    else
      other -> {:error, Jido.Error.execution_error("Workbook cannot be read", reason: other)}
    end
  end
end
