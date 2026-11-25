defmodule Jido.Lab.Journeys.TeamCommunication.Evidence do
  @moduledoc "Indexes scoped provider evidence and checks its grant on each use."

  alias Jido.Connect
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.Lab.SQLite
  alias Jido.Lab.Journeys.TeamCommunication.{Domain, MemoryStore}
  alias Jido.Realm.Host

  @page_limit 5

  def index(%{agent_state: state, realm: realm, source: source, signal: %{id: signal_id}}) do
    with {:ok, %{active: true}} <- grant(state),
         {:ok, issue} <- load(source),
         {:ok, %{active: true}} <- grant(state),
         record = %{title: issue.title, url: issue.url},
         :ok <- Host.write(realm, path(state.room), Jason.encode!(record)),
         :ok <-
           MemoryStore.put(
             state.run,
             state.room,
             Map.put(record, :issue_number, issue.number),
             signal_id
           ) do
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

  def check_room(%{room: room} = state, room) do
    with {:ok, %{active: active}} <- grant(state), do: {:ok, %{active: active}}
  end

  def check_room(_state, _room), do: {:error, :wrong_conversation}

  def authorized_inputs(state, room, recall) do
    with {:ok, %{active: true}} <- check_room(state, room) do
      {:ok, Enum.map(recall.records, & &1.value)}
    else
      {:ok, %{active: false}} -> {:ok, []}
      {:error, _} = error -> error
    end
  end

  def delivery_answer(state, room, draft) do
    with {:ok, %{active: active}} <- check_room(state, room) do
      if active and draft.inputs != [] do
        {:ok, Map.put(draft, :recall_count, length(draft.inputs))}
      else
        {:ok, %{recall_count: 0, inputs: [], text: "No current evidence is available."}}
      end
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
    Transport.with_request_options(source.transport, fn -> load_page(source, 1) end)
  end

  defp load_page(source, page) do
    case Connect.invoke(
           Connect.GitHub,
           "github.issue.list",
           %{repo: source.repo, page: page},
           source.options
         ) do
      {:ok, %{issues: issues, page: %{number: ^page, complete: complete}}} ->
        case Enum.find(issues, &(&1.number == source.number)) do
          nil when complete -> {:error, :source_issue_missing}
          nil when page == @page_limit -> {:error, :evidence_page_limit}
          nil -> load_page(source, page + 1)
          issue -> {:ok, issue}
        end

      {:ok, _reply} ->
        {:error, :unexpected_issue_page}

      {:error, _reason} = error ->
        error
    end
  end
end
