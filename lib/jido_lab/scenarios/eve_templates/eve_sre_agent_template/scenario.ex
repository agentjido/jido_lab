defmodule Jido.Lab.EveTemplates.EveSreAgentTemplate do
  use Jido.Lab.Scenario

  alias Jido.Lab.{Runtime, ScriptedReview}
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

  defmodule Agent do
    use Jido.Agent, name: "lab_incident_investigation", plugins: [Jido.Realm.Plugin]

    realms do
      realm(:incident, profile: :files)
    end

    routes do
      signal_source("/lab/incident-investigation")

      route "lab.incident_investigation.alert", as: :alert do
        action input,
          schema:
            Jido.Joi.object(%{
              alert: Jido.Joi.literal("latency.p95"),
              above_ms: Jido.Joi.number()
            }),
          context: context do
          Jido.Lab.EveTemplates.EveSreAgentTemplate.investigate(context, input)
        end

        state(:unchanged)
        reply("lab.incident_investigation.diagnosed", from: output())
      end
    end
  end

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
        module: Jido.Lab.EveTemplates.EveSreAgentTemplate.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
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

          Runtime.with_agent(Agent, &run(&1, journal, limit),
            plugin_runtime_options: [{Realm.Plugin, bindings: %{incident: binding}}]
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

  def investigate(context, %{alert: "latency.p95", above_ms: limit}) do
    with {:ok, deployments} <- read(context, "deployments.json"),
         {:ok, metrics} <- read(context, "metrics.json"),
         {:ok, events} <- read(context, "events.json"),
         %{"minute" => minute} = breach <- Enum.find(metrics, &(&1["p95"] > limit)),
         %{"component" => component} <- Enum.find(events, &(&1["minute"] == minute)),
         candidate when is_map(candidate) <-
           deployments
           |> Enum.filter(&(&1["component"] == component and &1["minute"] < minute))
           |> Enum.max_by(& &1["minute"], fn -> nil end) do
      earlier =
        Enum.filter(deployments, fn change ->
          Enum.any?(metrics, fn metric ->
            change["minute"] < metric["minute"] and metric["minute"] < candidate["minute"] and
              metric["p95"] <= limit
          end)
        end)

      causes =
        events
        |> Enum.group_by(& &1["cause"])
        |> Enum.sort_by(&elem(&1, 0))
        |> Enum.map(fn {cause, rows} ->
          first = Enum.min_by(rows, & &1["minute"])
          %{cause: cause, count: length(rows), first: first["id"]}
        end)

      {:ok, %{candidate: candidate, breach: breach, earlier: earlier, causes: causes}}
    else
      nil ->
        {:error, Jido.Error.execution_error("No matching latency breach and deployment")}

      {:error, reason} ->
        {:error, Jido.Error.execution_error("Cannot read incident evidence", reason: reason)}
    end
  end

  defp read(context, path) do
    with {:ok, %{content: data}} <- Realm.file(context, :incident, :read, path),
         do: Jason.decode(data)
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
