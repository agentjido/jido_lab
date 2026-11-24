defmodule Jido.Lab.Journeys.TeamCommunication.Evidence do
  @moduledoc "Indexes scoped provider evidence and checks its grant on each use."

  alias Jido.Connect
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.Lab.SQLite
  alias Jido.Lab.Journeys.TeamCommunication.{Domain, MemoryStore}
  alias Jido.Realm.Host

  def index(%{agent_state: state, realm: realm, source: source, signal: %{id: signal_id}}) do
    with {:ok, %{active: true}} <- grant(state),
         {:ok, issue} <- load(source),
         record = %{title: issue.title, url: issue.url},
         :ok <- Host.write(realm, path(state.room), Jason.encode!(record)),
         :ok <- MemoryStore.put(state.run, state.room, record, signal_id) do
      {:ok, record}
    else
      {:ok, %{active: false}} -> {:error, :evidence_grant_revoked}
      error -> error
    end
  end

  def read_copy(state, realm) do
    with {:ok, %{active: true}} <- grant(state),
         {:ok, bytes} <- Host.read(realm, path(state.room)),
         {:ok, record} <- Jason.decode(bytes) do
      {:ok, %{evidence: record}}
    else
      {:ok, %{active: false}} -> {:error, :evidence_grant_revoked}
      error -> error
    end
  end

  def answer(state, records) do
    with {:ok, %{active: active}} <- grant(state.agent_state) do
      inputs = if active, do: Enum.map(records, & &1.value), else: []
      {:ok, %{recall_count: length(records), inputs: inputs, text: compose(inputs)}}
    end
  end

  def path(room), do: "/evidence-" <> room <> ".json"

  defp grant(%{run: run, room: room}) do
    SQLite.in_run(run, fn ->
      with {:ok, %{result: grant}} <- Domain.Jido.GetGrant.run(%{id: room}, %{}),
           do: {:ok, grant}
    end)
  end

  defp load(source) do
    Transport.with_request_options(source.transport, fn ->
      with {:ok, %{issues: issues}} <-
             Connect.invoke(
               Connect.GitHub,
               "github.issue.list",
               %{repo: source.repo},
               source.options
             ) do
        case Enum.find(issues, &(&1.number == source.number)) do
          nil -> {:error, :source_issue_missing}
          issue -> {:ok, issue}
        end
      end
    end)
  end

  defp compose([]), do: "No current evidence is available."
  defp compose([record]), do: record.title <> " — " <> record.url
end
