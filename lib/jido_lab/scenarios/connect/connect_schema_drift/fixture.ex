defmodule Jido.Lab.ConnectSchemaDrift.Fixture do
  @behaviour Jido.Connect.MCP.Client

  alias Jido.Connect.{Connection, Context, CredentialLease}

  @endpoint "lab-orders"
  @tool "store_order"
  @base_fields %{"reference" => %{"type" => "string"}, "cents" => %{"type" => "integer"}}

  def endpoint, do: @endpoint

  def observe(mode, run) do
    state = %{version: 1, v1_currency: v1_currency(mode), attempts: [], records: []}
    {:ok, store} = Agent.start_link(fn -> state end)

    try do
      run.(store, "lab-order-migration-" <> Jido.Id.uuid7())
    after
      Agent.stop(store)
    end
  end

  def advance(store), do: Agent.update(store, &%{&1 | version: 2})

  def records(store), do: Agent.get(store, &Enum.reverse(&1.records))
  def attempts(store), do: Agent.get(store, &Enum.reverse(&1.attempts))

  def options(store, id, version) do
    connection =
      Connection.new!(%{
        id: id,
        provider: :mcp,
        profile: :endpoint,
        tenant_id: "lab",
        owner_type: :tenant,
        owner_id: "lab",
        status: :connected,
        scopes: [
          "mcp:tools:list",
          "mcp:tools:call",
          "mcp:endpoint:#{@endpoint}",
          "mcp:tool:#{@tool}"
        ],
        metadata: %{mcp_endpoint_id: @endpoint, connection_revision: version}
      })

    context =
      Context.new!(%{
        tenant_id: "lab",
        actor: %{id: "lab-migration", type: :agent},
        connection: connection
      })

    lease =
      CredentialLease.from_connection!(
        connection,
        %{mcp_client_module: __MODULE__, mcp_client_ref: store},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second),
        metadata: %{credential_version: version}
      )

    [
      context: context,
      credential_lease: lease,
      policy: __MODULE__,
      binding_ref: "lab-orders-review"
    ]
  end

  def authorize(
        _operation,
        %{endpoint_id: @endpoint},
        %{actor: %{id: "lab-migration"}},
        _connection
      ),
      do: :ok

  @impl true
  def list_tools(store, _options) do
    tool = Agent.get(store, &%{"name" => @tool, "inputSchema" => schema(&1.version)})
    {:ok, %{"tools" => [tool]}}
  end

  @impl true
  def call_tool(store, @tool, arguments, _options) do
    Agent.get_and_update(store, fn state ->
      attempt = %{version: state.version, arguments: arguments}
      state = update_in(state.attempts, &[attempt | &1])

      case record(state, arguments) do
        {:ok, row} ->
          result = %{"content" => [%{"type" => "text", "text" => "Stored #{row["reference"]}"}]}

          {{:ok, result},
           %{state | records: [%{version: state.version, data: row} | state.records]}}

        {:error, reason} ->
          {{:error, reason}, state}
      end
    end)
  end

  defp schema(1) do
    %{"type" => "object", "required" => ["reference", "cents"], "properties" => @base_fields}
  end

  defp schema(2) do
    %{
      "type" => "object",
      "required" => ["reference", "cents", "currency"],
      "properties" => Map.put(@base_fields, "currency", %{"type" => "string"})
    }
  end

  defp record(%{version: 1, v1_currency: currency}, %{"reference" => reference, "cents" => cents}) do
    {:ok, %{"reference" => reference, "amount_cents" => cents, "currency" => currency}}
  end

  defp record(%{version: 2}, %{"reference" => reference, "cents" => cents, "currency" => currency}) do
    {:ok, %{"reference" => reference, "amount" => %{"minor" => cents, "currency" => currency}}}
  end

  defp record(_state, _arguments), do: {:error, :invalid_versioned_input}

  defp v1_currency(:matching), do: "USD"
  defp v1_currency(:different_default), do: "EUR"
end
