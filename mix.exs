defmodule Jido.Lab.MixProject do
  use Mix.Project

  @spike_sources ~w(spikes/jarvis/shared spikes/jido_work/shared spikes/jido_work_system/shared spikes/section9/shared)

  def project do
    [
      app: :jido_lab,
      version: "0.1.0",
      elixir: "~> 1.19",
      test_paths: ["test", "lib/jido_lab/scenarios"],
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
      mod: {Jido.Lab.Application, []},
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
      {:lazy_html, ">= 0.1.0"},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:gettext, "~> 1.0"},
      {:jason, "~> 1.2"},
      {:dotenvy, "~> 1.2"},
      {:req, "~> 0.7"},
      {:req_llm, "~> 1.31.0"},
      {:jido, path: "../jido_core/jido", override: true},
      {:jido_chat, path: "../jido_chat/jido_chat"},
      {:jido_connect, path: "../jido_connect/jido_connect/apps/jido_connect"},
      {:arbor_mcp, "== 2.0.0-rc.7"},
      {:jido_connect_github, path: "../jido_connect/jido_connect/apps/jido_connect_github"},
      {:jido_connect_gmail, path: "../jido_connect/jido_connect/apps/jido_connect_gmail"},
      {:jido_connect_google_calendar,
       path: "../jido_connect/jido_connect/apps/jido_connect_google_calendar"},
      {:jido_connect_google_docs,
       path: "../jido_connect/jido_connect/apps/jido_connect_google_docs"},
      {:jido_connect_hubspot, path: "../jido_connect/jido_connect/apps/jido_connect_hubspot"},
      {:jido_connect_notion, path: "../jido_connect/jido_connect/apps/jido_connect_notion"},
      {:jido_connect_zendesk, path: "../jido_connect/jido_connect/apps/jido_connect_zendesk"},
      {:ash_jido, github: "agentjido/ash_jido", ref: "ae6ebdfadad0676ce5047a6b8aa580cd66ad7012"},
      # Keep the Lab on the patched IDNA line through JSV.
      {:jsv, "~> 0.28.0", override: true},
      {:jido_realm, path: "../jido_workspace/jido_realm"},
      {:jido_ui, github: "agentjido/jido_ui", ref: "6cce8e7f6c852e03366a8c7cd39dcdd346e3126b"},
      {:jido_harness,
       github: "agentjido/jido_harness", ref: "d4414bb4cd622b071cb9c8763f2e5ecb2d51f461"},
      {:mdex, "~> 0.14.7"},
      {:sweet_xml, "~> 0.7.5"},
      {:ash, "~> 3.37"},
      {:simple_sat, "~> 0.1 and >= 0.1.1"},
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
