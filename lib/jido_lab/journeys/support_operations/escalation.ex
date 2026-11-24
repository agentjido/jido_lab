defmodule Jido.Lab.Journeys.SupportOperations.Escalation do
  @moduledoc "Authorizes the case before reading evidence or creating its issue."

  alias Jido.Connect
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.Lab.Journeys.SupportOperations.CaseRecord
  alias Jido.Lab.{SQLite, SQLite.Repo}
  alias Jido.Realm.Host

  def request(scope, actor) do
    scoped(scope, actor, fn record ->
      with {:ok, _} <- update(record, %{requested_by: actor.id}) do
        {:ok, %{id: record.id, revision: record.revision}}
      end
    end)
  end

  def evidence(scope, actor, realm) do
    scoped(scope, actor, fn record ->
      with {:ok, bytes} <- Host.read(realm, path(record.id, record.revision)),
           digest = digest(bytes),
           {:ok, _} <- update(record, %{evidence: digest}) do
        {:ok, %{revision: record.revision, digest: digest, bytes: bytes}}
      end
    end)
  end

  def approve(scope, actor, revision, digest, services) do
    id = actor.id

    scoped(scope, actor, fn record ->
      with %{revision: ^revision, evidence: ^digest, requested_by: ^id} <- record,
           {:ok, bytes} <- Host.read(services.realm, path(record.id, record.revision)),
           ^digest <- digest(bytes) do
        publish(record, services.github, %{digest: digest, evidence: bytes})
      else
        {:error, _} = error -> error
        _ -> {:error, :support_approval_changed}
      end
    end)
  end

  def publish_requested(%{case_id: id} = scope, id, actor, github) do
    actor_id = actor.id

    scoped(scope, actor, fn
      %{approval_required: false, requested_by: ^actor_id} = record ->
        publish(record, github, %{})

      _record ->
        {:error, :support_approval_required}
    end)
  end

  def publish_requested(_run, _id, _actor, _github), do: {:error, :support_case_not_visible}

  defp scoped(%{run: run, case_id: case_id}, actor, work) do
    SQLite.in_run(run, fn ->
      Repo.transaction(fn ->
        with {:ok, %{result: [%{id: id, owner: owner, revision: revision}]}} <-
               CaseRecord.Jido.Lookup.run(%{case_id: case_id}, %{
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

  defp publish(record, github, evidence) do
    repo = github.repo
    connection = github.options[:context].connection.id

    case record do
      %{issue: nil} ->
        create_issue(record, github, connection, evidence)

      %{issue_repo: ^repo, issue_connection: ^connection} ->
        {:ok, issue_receipt(record, true)}

      _ ->
        {:error, :support_issue_target_changed}
    end
  end

  defp create_issue(record, github, connection, evidence) do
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
         {:ok, linked} <-
           update(record, %{issue: issue, issue_repo: github.repo, issue_connection: connection}) do
      {:ok, issue_receipt(linked, false)}
    end
  end

  defp issue_receipt(record, replay) do
    %{
      id: record.id,
      issue: record.issue,
      repository: record.issue_repo,
      revision: record.revision,
      replay: replay
    }
  end

  defp update(record, attrs), do: Ash.update(record, attrs, authorize?: false)

  def path(id, revision), do: "/evidence-#{id}-#{revision}.txt"
  def digest(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
end
