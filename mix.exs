defmodule JidoLab.MixProject do
  use Mix.Project

  @spike_sources ~w(spikes/jarvis/shared spikes/jido_work/shared spikes/jido_work_system/shared spikes/section9/shared)

  def project do
    [
      app: :jido_lab,
      version: "0.1.0",
      elixir: "~> 1.19",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      consolidate_protocols: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps(),
      compilers: [:phoenix_live_view] ++ Mix.compilers(),
      listeners: [Phoenix.CodeReloader]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {JidoLab.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  def cli do
    [
      preferred_envs: [precommit: :test]
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support" | @spike_sources]
  defp elixirc_paths(_), do: ["lib" | @spike_sources]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      {:phoenix, "~> 1.8.16"},
      {:phoenix_html, "~> 4.1"},
      {:phoenix_live_reload, "~> 1.2", only: :dev},
      {:phoenix_live_view, "~> 1.2.0"},
      {:lazy_html, ">= 0.1.0", only: :test},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:gettext, "~> 1.0"},
      {:jason, "~> 1.2"},
      {:dotenvy, "~> 1.2"},
      {:req_llm, "~> 1.31.0"},
      {:jido, path: "../jido_core/jido", override: true},
      {:jido_chat, path: "../jido_chat/jido_chat"},
      {:jido_connect,
       github: "agentjido/jido_connect",
       ref: "c8be6972a86cdaee66194b83a11f5e31689abc40",
       sparse: "apps/jido_connect"},
      {:ash_jido, github: "agentjido/ash_jido", ref: "ae6ebdfadad0676ce5047a6b8aa580cd66ad7012"},
      # Keep the Lab on the patched IDNA line through JSV.
      {:jsv, "~> 0.28.0", override: true},
      {:jido_workspace, path: "../jido_workspace/jido_workspace"},
      {:mdex, "~> 0.14.7"},
      {:ash, "~> 3.37"},
      {:lumis, "~> 0.10.2"},
      {:lumis_wasm_elixir, "~> 0.26.8"},
      {:bandit, "~> 1.5"}
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      setup: ["deps.get"],
      precommit: ["compile --warnings-as-errors", "deps.unlock --unused", "format", "test"]
    ]
  end
end
