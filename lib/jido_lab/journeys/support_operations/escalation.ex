defmodule Jido.Lab.Journeys.SupportOperations.Escalation do
  @moduledoc "Authorizes the case before reading evidence or creating its issue."

  alias Jido.Connect
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.Lab.Journeys.SupportOperations.CaseRecord
  alias Jido.Lab.{SQLite, SQLite.Repo}
  alias Jido.Realm.Host

  @case_id "T-17"

  def request(run, actor) do
    scoped(run, actor, fn record ->
      with {:ok, _} <- update(record, %{requested_by: actor.id}) do
        {:ok, %{id: record.id, revision: record.revision}}
      end
    end)
  end

  def evidence(run, actor, realm) do
    scoped(run, actor, fn record ->
      with {:ok, bytes} <- Host.read(realm, path(record.revision)),
           digest = digest(bytes),
           {:ok, _} <- update(record, %{evidence: digest}) do
        {:ok, %{revision: record.revision, digest: digest, bytes: bytes}}
      end
    end)
  end

  def approve(run, actor, revision, digest, services) do
    id = actor.id

    scoped(run, actor, fn record ->
      with %{revision: ^revision, evidence: ^digest, requested_by: ^id} <- record,
           {:ok, bytes} <- Host.read(services.realm, path(record.revision)),
           ^digest <- digest(bytes) do
        publish(record, services.github, %{digest: digest, evidence: bytes})
      else
        {:error, _} = error -> error
        _ -> {:error, :support_approval_changed}
      end
    end)
  end

  def publish_requested(run, @case_id, actor, github) do
    actor_id = actor.id

    scoped(run, actor, fn
      %{approval_required: false, requested_by: ^actor_id} = record ->
        publish(record, github, %{})

      _record ->
        {:error, :support_approval_required}
    end)
  end

  def publish_requested(_run, _id, _actor, _github), do: {:error, :support_case_not_visible}

  defp scoped(run, actor, work) do
    SQLite.in_run(run, fn ->
      Repo.transaction(fn ->
        with {:ok, %{result: [%{id: id, owner: owner, revision: revision}]}} <-
               CaseRecord.Jido.Lookup.run(%{case_id: @case_id}, %{
                 ash: %{actor: actor, authorize?: true}
               }),
             {:ok, %{owner: ^owner, revision: ^revision} = record} <-
               Ash.get(CaseRecord, id, authorize?: false),
             {:ok, result} <- work.(record) do
          result
        else
          {:error, reason} -> Repo.rollback(reason)
          _ -> Repo.rollback(:support_case_not_visible)
        end
      end)
    end)
  end

  defp publish(%{issue: issue} = record, _github, _evidence) when is_integer(issue),
    do: {:ok, %{id: record.id, issue: issue, revision: record.revision, replay: true}}

  defp publish(record, github, evidence) do
    body = Map.merge(evidence, %{case: record.id, owner: record.owner, revision: record.revision})

    input = %{
      repo: github.repo,
      title: record.subject,
      body: Jason.encode!(body)
    }

    with {:ok, %{number: issue}} <-
           Transport.with_request_options(github.transport, fn ->
             Connect.invoke(Connect.GitHub, "github.issue.create", input, github.options)
           end),
         {:ok, _} <- update(record, %{issue: issue}) do
      {:ok, %{id: record.id, issue: issue, revision: record.revision, replay: false}}
    end
  end

  defp update(record, attrs), do: Ash.update(record, attrs, authorize?: false)

  def case_id, do: @case_id
  def path(revision), do: "/evidence-#{revision}.txt"
  def digest(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
end
