defmodule Jido.Lab.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      Jido.Lab.Web.Telemetry,
      {Phoenix.PubSub, name: Jido.Lab.PubSub},
      {Jido, name: Jido.Lab.Runtime, namespace: "jido-lab/runtime"},
      {Jido,
       name: Jido.Lab.Journeys.AgentOperations.Workers,
       namespace: "jido-lab/rollout-workers",
       persistence: {Jido.Persistence.ETS, table: :jido_lab_rollout_workers}},
      Jido.Lab.Inference.Settings,
      Jido.Lab.Journeys.TeamCommunication.MemoryStore,
      {Registry, keys: :unique, name: Jido.Lab.Journeys.WorkSystems.Cells},
      {Task.Supervisor, name: Jido.Lab.FixtureTasks},
      # Start to serve requests, typically the last entry
      Jido.Lab.Web.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Jido.Lab.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    Jido.Lab.Web.Endpoint.config_change(changed, removed)
    :ok
  end
end
