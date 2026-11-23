defmodule Jido.Lab.ConnectSchemaDrift.Migrator do
  use Jido.Agent, name: "lab_connect_tool_migration"

  alias Jido.Connect
  alias Jido.Connect.{Error.ValidationError, MCP}
  alias Jido.Lab.ConnectSchemaDrift.Fixture

  routes do
    signal_source("/lab/tool-migration")

    route "lab.tool_migration.compare", as: :compare do
      action input,
        schema:
          Jido.Joi.object(%{
            "reference" => Jido.Joi.string(),
            "cents" => Jido.Joi.integer(),
            "currency" => Jido.Joi.string()
          }),
        context: context do
        __MODULE__.compare(context.store, context.connection_id, input)
      end

      state(:unchanged)
      reply("lab.tool_migration.compared", from: output())
    end
  end

  def compare(store, id, order) do
    old = Fixture.options(store, id, 1)
    current = Fixture.options(store, id, 2)

    try do
      run(store, order, old, current)
    after
      MCP.EndpointLeaseManager.force_stop(current[:context].connection)
    end
  end

  defp run(store, order, old, current) do
    with {:ok, first} <- discover(old),
         legacy = call_input(first, Map.drop(order, ["currency"])),
         {:ok, approved} <- prepare(legacy, old),
         {:ok, _first_call} <- commit(approved, legacy, old),
         {:ok, stale} <- prepare(legacy, old),
         :ok <- Fixture.advance(store),
         {:error, %ValidationError{reason: :mcp_tool_schema_changed, details: drift}} <-
           commit(stale, legacy, old),
         [before] <- Fixture.records(store),
         [%{version: 1}] <- Fixture.attempts(store),
         {:ok, second} <- discover(current),
         migrated = call_input(second, order),
         {:ok, reviewed} <- prepare(migrated, current),
         {:ok, _second_call} <- commit(reviewed, migrated, current),
         [^before, after_migration] = records <- Fixture.records(store) do
      first_record = normalize(before.data)
      second_record = normalize(after_migration.data)

      {:ok,
       %{
         new_fields: second.input_schema["required"] -- first.input_schema["required"],
         drift: drift,
         records: records,
         comparable: [first_record, second_record],
         match?: first_record == second_record,
         attempts: Fixture.attempts(store)
       }}
    else
      other -> {:error, {:unexpected_tool_migration, other}}
    end
  end

  defp discover(options) do
    with {:ok, %{tools: [tool]}} <-
           Connect.invoke(MCP, "mcp.tools.list", %{endpoint_id: Fixture.endpoint()}, options) do
      {:ok, tool}
    end
  end

  defp call_input(tool, arguments) do
    %{
      endpoint_id: Fixture.endpoint(),
      tool_name: tool.name,
      expected_schema_hash: tool.schema_hash,
      arguments: arguments
    }
  end

  defp prepare(input, options) do
    with {:ok, %{confirmation_required?: true} = plan} <-
           Connect.prepare(MCP, "mcp.tool.call", input, options) do
      {:ok, plan}
    end
  end

  defp commit(plan, input, options) do
    Connect.commit(
      MCP,
      plan,
      input,
      Keyword.merge(options,
        execution_authorization: %{plan_id: plan.id, approved_by: "lab-reviewer"},
        authorization_validator: &approved?/3
      )
    )
  end

  defp approved?(%{plan_id: id, approved_by: "lab-reviewer"}, %{id: id}, context),
    do: context.actor.id == "lab-migration"

  defp approved?(_evidence, _plan, _context), do: false

  defp normalize(%{"reference" => reference, "amount_cents" => cents, "currency" => currency}),
    do: %{reference: reference, cents: cents, currency: currency}

  defp normalize(%{
         "reference" => reference,
         "amount" => %{"minor" => cents, "currency" => currency}
       }),
       do: %{reference: reference, cents: cents, currency: currency}
end
