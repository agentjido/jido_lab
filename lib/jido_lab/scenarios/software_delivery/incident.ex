defmodule Jido.Lab.Journeys.SoftwareDelivery.Incident do
  alias Jido.Realm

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
end
