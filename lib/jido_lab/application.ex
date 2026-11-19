defmodule JidoLab.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      JidoLabWeb.Telemetry,
      {Phoenix.PubSub, name: JidoLab.PubSub},
      {Jido, name: JidoLab.Runtime},
      JidoLab.TurnMemory.runtime_child(),
      JidoLab.Inference.Settings,
      JidoLab.SupportDesk.runtime_child(),
      {Task.Supervisor, name: JidoLab.FixtureTasks},
      # Start to serve requests, typically the last entry
      JidoLabWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: JidoLab.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    JidoLabWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
