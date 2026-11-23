defmodule Jido.Lab.EveTemplates.SanityCopilotEveTemplate.Fixture do
  import Plug.Conn

  alias Jido.Connect.{Connection, Context, CredentialLease}

  @source_id "batch-export-release"
  @source_revision "2026-11-23T12:00:00Z"
  @draft_id "drafts.batch-exports"
  @query ~s(*[_id == "#{@draft_id}"][0])
  @query_path "/v2025-02-19/data/query/staging"
  @mutate_path "/v2025-02-19/data/mutate/staging"

  def source_id, do: @source_id

  def observe(run) do
    key = Jido.Id.uuid7()

    initial = %{
      draft: %{"_id" => @draft_id, "_rev" => "draft-7", "body" => "Batch exports are available."},
      published: %{"_id" => "batch-exports", "_rev" => "published-2", "body" => "Export data."},
      schema: %{version: "schema-3", required: ["title", "body"]},
      notion: %{
        id: @source_id,
        url: "https://notion.test/batch-export-release",
        last_edited_time: @source_revision,
        properties: %{"Limit" => %{"number" => 5000}}
      },
      reads: [],
      requests: []
    }

    {:ok, store} = Agent.start_link(fn -> initial end, name: name(key))

    try do
      run.(key)
    after
      Agent.stop(store)
    end
  end

  def snapshot(key) do
    Agent.get(
      name(key),
      &%{&1 | reads: Enum.reverse(&1.reads), requests: Enum.reverse(&1.requests)}
    )
  end

  def advance_draft(key) do
    Agent.update(name(key), fn state ->
      put_in(state.draft["_rev"], "draft-8")
    end)
  end

  def notion_options(key) do
    connection =
      Connection.new!(%{
        id: "lab-sanity-notion-source",
        provider: :notion,
        profile: :internal_token,
        tenant_id: "lab",
        owner_type: :app_user,
        owner_id: "lab-editor",
        status: :connected,
        scopes: ["read_content"]
      })

    context =
      Context.new!(%{
        tenant_id: "lab",
        actor: %{id: "lab-editor", type: :app_user},
        connection: connection
      })

    lease =
      CredentialLease.from_connection!(
        connection,
        %{api_key: key, notion_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def get_page(@source_id, key) do
    Agent.get_and_update(name(key), fn state ->
      {{:ok, state.notion}, %{state | reads: [:notion_source | state.reads]}}
    end)
  end

  def query_draft(key) do
    with {:ok, %{"result" => draft}} <-
           request(key, :get, @query_path, params: [query: @query, perspective: "raw"]) do
      {:ok, draft}
    end
  end

  def patch_draft(key, draft) do
    patch = %{
      id: draft.id,
      ifRevisionID: draft.revision,
      set: %{
        body: draft.body,
        source: %{url: draft.source, revision: draft.source_revision}
      }
    }

    request(key, :post, @mutate_path, json: %{mutations: [%{patch: patch}]})
  end

  def init(key), do: key

  def call(%Plug.Conn{method: "GET", request_path: @query_path} = conn, key) do
    conn = fetch_query_params(conn)

    case conn.query_params do
      %{"query" => @query, "perspective" => "raw"} ->
        draft =
          Agent.get_and_update(name(key), fn state ->
            {state.draft, %{state | reads: [:sanity_draft | state.reads]}}
          end)

        respond(conn, 200, %{"result" => draft})

      _ ->
        respond(conn, 400, %{"error" => "expected a query for the raw draft"})
    end
  end

  def call(%Plug.Conn{method: "POST", request_path: @mutate_path} = conn, key) do
    {:ok, json, conn} = read_body(conn)

    case Jason.decode!(json) do
      %{
        "mutations" => [
          %{"patch" => %{"id" => @draft_id, "ifRevisionID" => rev, "set" => fields} = patch}
        ]
      } ->
        status =
          Agent.get_and_update(name(key), fn state ->
            state = update_in(state.requests, &[%{operation: :patch, input: patch} | &1])

            if state.draft["_rev"] == rev do
              applied = state.draft |> Map.merge(fields) |> Map.put("_rev", "draft-9")
              {200, %{state | draft: applied}}
            else
              {409, state}
            end
          end)

        case status do
          200 ->
            respond(conn, 200, %{"results" => [%{"id" => @draft_id, "operation" => "update"}]})

          409 ->
            respond(conn, 409, %{"error" => "draft revision changed"})
        end

      payload ->
        record_unexpected(conn, key, payload)
    end
  end

  def call(conn, key), do: record_unexpected(conn, key, conn.request_path)

  defp request(key, method, path, options) do
    options =
      Keyword.merge(options,
        method: method,
        url: "https://sanity.test" <> path,
        auth: {:bearer, "sanity-fixture"},
        plug: {__MODULE__, key},
        retry: false
      )

    case Req.request(options) do
      {:ok, %{status: 200, body: body}} -> {:ok, body}
      {:ok, %{status: 409}} -> {:error, :revision_conflict}
      {:ok, %{status: status}} -> {:error, {:sanity_http, status}}
      {:error, reason} -> {:error, reason}
    end
  end

  defp record_unexpected(conn, key, input) do
    Agent.update(
      name(key),
      &update_in(&1.requests, fn calls ->
        [%{operation: :unexpected, input: input} | calls]
      end)
    )

    respond(conn, 400, %{"error" => "unexpected fixture request"})
  end

  defp respond(conn, status, body) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(body))
  end

  defp name(key), do: {:global, {__MODULE__, key}}
end
