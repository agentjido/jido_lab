defmodule Jido.Lab.Journeys.DocumentWork.DocsFixture do
  @moduledoc "Changes a provider document independently of the agent and records conditional writes."

  alias Jido.Connect.{Connection, Context, CredentialLease, Error}
  alias Jido.Connect.Google.Docs.Document

  def start(id, lose_reply?) do
    document = %{document_id: "release", revision_id: "rev-1", text: "Draft release\n"}

    Agent.start_link(fn -> %{document: document, writes: [], lose_reply?: lose_reply?} end,
      name: name(id)
    )
  end

  def name(id), do: {:global, {__MODULE__, id}}
  def snapshot(id), do: Agent.get(name(id), & &1)

  def advance(id) do
    Agent.update(name(id), fn state ->
      %{state | document: %{state.document | revision_id: "rev-2", text: "Published title\n"}}
    end)
  end

  def options(id) do
    connection =
      Connection.new!(%{
        id: "lab-document-review",
        provider: :google,
        profile: :user,
        tenant_id: "lab",
        owner_type: :app_user,
        owner_id: "operator",
        status: :connected,
        scopes: [
          "https://www.googleapis.com/auth/documents",
          "https://www.googleapis.com/auth/documents.readonly"
        ]
      })

    context =
      Context.new!(%{
        tenant_id: "lab",
        actor: %{type: :user, id: "operator"},
        connection: connection
      })

    lease =
      CredentialLease.from_connection!(
        connection,
        %{access_token: id, google_docs_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 3600, :second)
      )

    [context: context, credential_lease: lease, binding_ref: "lab-docs-review"]
  end

  def get_document(%{document_id: document}, id) when document in ["release", "release-copy"] do
    %{revision_id: revision, text: text} = snapshot(id).document

    Document.new(%{
      document_id: document,
      revision_id: revision,
      body: %{
        "content" => [%{"paragraph" => %{"elements" => [%{"textRun" => %{"content" => text}}]}}]
      }
    })
  end

  def batch_update(
        %{
          document_id: "release",
          write_control: %{"requiredRevisionId" => revision},
          requests: [%{"insert_text" => %{"endOfSegmentLocation" => %{}, "text" => addition}}]
        },
        id
      ) do
    Agent.get_and_update(name(id), fn state ->
      case state.document do
        %{revision_id: ^revision} = previous ->
          text = String.replace_suffix(previous.text, "\n", addition <> "\n")
          document = %{previous | text: text, revision_id: "rev-3"}
          entry = %{revision: revision, accepted: true, addition: addition}
          result = %{replies: [%{}]}
          next = %{state | document: document, writes: [entry | state.writes], lose_reply?: false}

          if state.lose_reply? do
            {{:error,
              Error.provider("Docs write reply lost", reason: :write_reply_lost, status: 503)},
             next}
          else
            {{:ok, result}, next}
          end

        _ ->
          refusal =
            Error.provider("Document revision changed", reason: :revision_conflict, status: 409)

          {{:error, refusal},
           %{state | writes: [%{revision: revision, accepted: false} | state.writes]}}
      end
    end)
  end
end
