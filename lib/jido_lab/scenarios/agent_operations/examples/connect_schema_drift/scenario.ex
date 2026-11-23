defmodule Jido.Lab.ConnectSchemaDrift do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../tool_migration.ex"]

  alias Jido.Lab.TurnMemory.IncidentAgent

  alias Jido.Lab.{Runtime, ScriptedReview}
  alias __MODULE__.Fixture

  @order %{"reference" => "order-27", "cents" => 3999, "currency" => "USD"}

  @impl true
  def definition do
    %{
      id: "connect-schema-drift",
      primary_agent: %{
        module: IncidentAgent,
        file: "agent.ex",
        focus: ~s(route "lab.tool_migration.compare")
      },
      summary: "Stop a stale MCP tool plan and compare records from two API versions.",
      packages: ~w(jido jido_connect),
      fixture: "Two versioned MCP descriptors, isolated order records, and scripted model review",
      follow_up_to: "connect-catalog"
    }
  end

  @impl true
  def steps, do: [{"Reject the old plan and compare both stored records", &prove/1}]

  def exercise(mode \\ :matching) do
    Fixture.observe(mode, fn store, id ->
      Runtime.with_agent(IncidentAgent, fn agent ->
        signal = IncidentAgent.compare_signal!(@order)

        case Jido.AgentServer.call(agent, signal, context: %{store: store, connection_id: id}) do
          {:ok, %{status: :committed, reply: %{data: evidence}}} -> {:ok, evidence}
          {:ok, %{status: :failed, error: error}} -> {:error, error}
          {:error, _reason} = error -> error
        end
      end)
    end)
  end

  defp prove(state) do
    with {:ok, %{new_fields: fields, comparable: [row, row], match?: true} = evidence} <-
           exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the new required field, the schema rejection, and both stored records.",
             evidence,
             "Both records preserve the same order, amount, and currency."
           ) do
      {:ok, state,
       [
         {"New required field", Enum.join(fields, ", ")},
         {"Old approval after the API change", "Rejected before the tool call"},
         {"Comparable record", "#{row.reference} · #{row.cents} minor units · #{row.currency}"},
         {"Written records", "1 on v1 and 1 on v2"},
         {"Scripted model review", review}
       ]}
    else
      other -> {:error, {:unexpected_tool_migration_evidence, other}}
    end
  end
end
