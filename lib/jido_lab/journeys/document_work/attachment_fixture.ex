defmodule Jido.Lab.Journeys.DocumentWork.AttachmentFixture do
  @moduledoc "Supplies fixed Telegram file bytes and records provider reads."

  def start(id), do: Agent.start_link(fn -> [] end, name: name(id))
  def name(id), do: {:global, {__MODULE__, id}}
  def calls(id), do: Agent.get(name(id), &Enum.reverse/1)

  def call("fixture", "getFile", %{"file_id" => "notes-1"}, opts) do
    record(opts, :lookup)
    {:ok, %{"file_id" => "notes-1", "file_path" => "documents/notes.txt"}}
  end

  def call("fixture", "downloadFile", %{"file_path" => "documents/notes.txt"}, opts) do
    record(opts, :download)
    {:ok, Keyword.fetch!(opts, :bytes)}
  end

  defp record(opts, operation) do
    id = Keyword.fetch!(opts, :fixture)
    Agent.update(name(id), &[operation | &1])
  end
end
