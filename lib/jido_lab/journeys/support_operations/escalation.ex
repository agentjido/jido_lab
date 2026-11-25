defmodule Jido.Lab.Journeys.SupportOperations.Escalation do
  @moduledoc "Authorizes the case before reading evidence or creating its issue."

  alias Jido.Connect
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.Lab.Journeys.SupportOperations.CaseRecord
  alias Jido.Lab.{SQLite, SQLite.Repo}
  alias Jido.Realm.Host

  def from_chat(
        text,
        %{agent_state: %{inference_client: client, github_provider: provider}} = context
      )
      when not is_nil(client) and not is_nil(provider) do
    params = %{
      input: text,
      instructions: "Request escalation with the support tool and report its result.",
      tool_policy: %{requirement: :required},
      limits: %{model_calls: 2, tool_rounds: 1, tool_calls: 1, retries: 0}
    }

    context = Map.put(context, :jido_ai_inference_client, client)

    with {:ok, %{response: %{status: :completed, tool_attempts: [attempt]} = response}} <-
           Jido.Exec.run(ReAct, params, context) do
      {:ok,
       %{
         request_id: response.request_id,
         tool: Map.take(attempt, [:tool_call_id, :tool_name, :input, :status, :output, :error])
       }}
    else
      {:ok, %{response: %{status: status, reason_code: code}}} ->
        {:error, {:chat_escalation_inference_failed, status, code}}

      {:error, _} = error ->
        error
    end
  end

  def from_chat("Escalate this case", %{agent_state: scope, chat: %{principal: actor}}),
    do: request(scope, actor)

  def from_chat(_text, _context), do: {:error, :unsupported_support_request}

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

  def request_from_chat(%{case_id: id} = scope, id, actor, github) do
    scoped(scope, actor, fn record ->
      with {:ok, requested} <- update(record, %{requested_by: actor.id}) do
        if requested.approval_required do
          {:ok, %{id: id, revision: requested.revision, status: :approval_required}}
        else
          publish(requested, github, %{})
        end
      end
    end)
  end

  def request_from_chat(_scope, _id, _actor, _github), do: {:error, :support_case_not_visible}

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

defmodule Jido.Lab.Journeys.SupportOperations.Escalation.ChatTool do
  alias Jido.Joi
  alias Jido.Lab.Journeys.SupportOperations.Escalation

  use Jido.Action,
    name: "escalate_support_case",
    description:
      "Request escalation for the case authorized in Chat. Report if approval is required.",
    schema: Joi.object(%{case_id: Joi.string()})

  @impl true
  def run(%{case_id: id}, %{
        agent_state: %{run: run, github_provider: provider} = scope,
        chat: %{principal: %{assurance: :verified} = actor},
        signal: %{type: "jido.chat.message.received"}
      })
      when is_atom(provider) and not is_nil(provider) do
    Escalation.request_from_chat(scope, id, actor, provider.github(run))
  end

  def run(_params, _context), do: {:error, :support_chat_authorization_required}
end
