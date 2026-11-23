defmodule Jido.Lab.ConnectReviewWrite.Fixture do
  alias Jido.Connect.{Connection, Context, CredentialLease, Error}

  def observe(run) do
    key = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-docs-review-#{key}")
    document = %{document_id: "release", revision_id: "rev-1", text: "Draft release\n"}

    with :ok <- File.mkdir(root),
         {:ok, journal} <-
           Agent.start_link(
             fn -> %{options: credentials(key), document: document, writes: []} end,
             name: name(key)
           ) do
      try do
        :ok = File.write(Path.join(root, "draft.md"), "")
        :ok = File.write(Path.join(root, "review.diff"), "")

        with {:ok, result} <- run.(key, root) do
          {:ok, Map.put(result, :writes, Agent.get(journal, &Enum.reverse(&1.writes)))}
        end
      after
        Agent.stop(journal)
        File.rm_rf(root)
      end
    end
  end

  def options(key), do: Agent.get(name(key), & &1.options)

  def advance(key) do
    Agent.update(name(key), fn state ->
      %{
        state
        | document: %{
            state.document
            | text: state.document.text <> "Owner review\n",
              revision_id: "rev-2"
          }
      }
    end)
  end

  def get_document(%{document_id: "release"}, key), do: {:ok, Agent.get(name(key), & &1.document)}

  def batch_update(
        %{
          document_id: "release",
          write_control: %{"requiredRevisionId" => revision},
          requests: requests
        },
        key
      ) do
    [%{"insert_text" => %{"text" => addition}}] = requests

    Agent.get_and_update(name(key), fn state ->
      if revision == state.document.revision_id do
        document = %{state.document | text: state.document.text <> addition, revision_id: "rev-3"}
        result = {:ok, %{document: document, replies: []}}

        {result,
         %{
           state
           | document: document,
             writes: [%{revision: revision, accepted: true} | state.writes]
         }}
      else
        result =
          {:error,
           Error.provider("Fixture document revision changed",
             reason: :revision_conflict,
             status: 409
           )}

        {result, %{state | writes: [%{revision: revision, accepted: false} | state.writes]}}
      end
    end)
  end

  defp credentials(key) do
    connection =
      Connection.new!(%{
        id: "lab-docs",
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
        %{access_token: key, google_docs_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease, binding_ref: "lab-docs-review"]
  end

  defp name(key), do: {:global, {__MODULE__, key}}
end
