defmodule Jido.Lab.EveTemplates.EveSreAgentTemplate do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../incident.ex"]

  alias Jido.Lab.Journeys.SoftwareDelivery.Agent

  alias Jido.Lab.ScriptedReview
  alias Jido.Realm

  @files %{
    "deployments.json" => [
      %{id: "banner-21", minute: 2, component: "frontend", change: "banner text"},
      %{id: "pool-22", minute: 8, component: "pool", change: "pool capacity reduced from 20 to 4"}
    ],
    "metrics.json" => [%{minute: 5, p95: 90}, %{minute: 9, p95: 450}, %{minute: 10, p95: 520}],
    "events.json" => [
      %{id: "evt-4", minute: 10, component: "pool", cause: "pool exhaustion"},
      %{id: "evt-2", minute: 9, component: "pool", cause: "pool exhaustion"},
      %{id: "evt-3", minute: 10, component: "worker", cause: "worker restart"}
    ]
  }

  defmodule AuditBackend do
    @behaviour Realm.FileBackend

    @impl true
    def run({store, journal}, operation, path, input) do
      Elixir.Agent.update(journal, &[{operation, path} | &1])
      Realm.Memory.run(store, operation, path, input)
    end
  end

  @impl true
  def definition do
    %{
      id: "eve-sre-agent-template",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.incident_investigation.alert")
      },
      summary: "Investigate a seeded latency alert and check the read-only operation log.",
      packages: ~w(jido jido_realm),
      fixture: "Synthetic alert, metrics, deployments, and scripted evidence review",
      source_url: "https://github.com/vercel/eve/tree/main/apps/templates/eve-sre-agent-template"
    }
  end

  @impl true
  def steps, do: [{"Find the cause and cite the first log events", &prove/1}]

  def exercise(limit) do
    with {:ok, store} <- Realm.Memory.start_link() do
      try do
        {:ok, journal} = Elixir.Agent.start_link(fn -> [] end)

        try do
          for {name, rows} <- @files do
            :ok = Realm.Memory.run(store, :create, name, Jason.encode!(rows))
          end

          binding = [backend: {AuditBackend, {store, journal}}, grants: [:read]]

          Agent.with_fixture(&run(&1, journal, limit),
            bindings: %{incident: binding}
          )
        after
          Elixir.Agent.stop(journal)
        end
      after
        Elixir.Agent.stop(store)
      end
    end
  end

  defp run(agent, journal, limit) do
    alert = Agent.alert_signal!(%{alert: "latency.p95", above_ms: limit})

    case Jido.AgentServer.call(agent, alert) do
      {:ok, %{status: :committed, reply: %{data: result}}} ->
        {:ok, Map.put(result, :operations, Elixir.Agent.get(journal, &Enum.reverse/1))}

      {:ok, %{status: :failed, error: reason}} ->
        {:error, reason}

      {:error, _} = error ->
        error
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise(300),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the deployment against latency and the first matching log. Check for any write.",
             Map.update!(
               result,
               :operations,
               &Enum.map(&1, fn {operation, path} -> "#{operation} #{path}" end)
             ),
             "The first breach follows the pool change and the agent uses read-only evidence."
           ) do
      causes = Enum.map_join(result.causes, "\n", &"#{&1.cause} | #{&1.count} | #{&1.first}")
      earlier = Enum.map_join(result.earlier, ", ", & &1["id"])
      writes = Enum.count(result.operations, fn {operation, _} -> operation != :read end)

      {:ok, state,
       [
         {"Diagnosis",
          "#{result.candidate["id"]}: #{result.candidate["change"]} (deployments.json)"},
         {"First breach",
          "#{result.breach["p95"]} ms at minute #{result.breach["minute"]} (metrics.json)"},
         {"Excluded deployment", earlier},
         {"Log groups", causes},
         {"Operations", "#{length(result.operations) - writes} reads, #{writes} writes"},
         {"Scripted model review", review}
       ]}
    end
  end
end
