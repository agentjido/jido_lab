defmodule Jido.Lab.MixProject do
  use Mix.Project

  def project do
    [
      app: :jido_lab,
      version: "0.1.0",
      elixir: "~> 1.19",
      test_paths: ["test", "lib/jido_lab/journeys"],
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
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    core = sdk_checkout("jido", "../jido_core/jido")
    connect = sdk_checkout("jido_connect", "../jido_connect/jido_connect")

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
      {:jido, path: core, override: true},
      {:jido_chat, path: "../jido_chat/jido_chat"},
      {:jido_connect, path: Path.join(connect, "apps/jido_connect")},
      {:arbor_mcp, "== 2.0.0-rc.7"},
      {:jido_connect_github, path: Path.join(connect, "apps/jido_connect_github")},
      {:jido_connect_gmail, path: Path.join(connect, "apps/jido_connect_gmail")},
      {:jido_connect_google_calendar,
       path: Path.join(connect, "apps/jido_connect_google_calendar")},
      {:jido_connect_google_docs, path: Path.join(connect, "apps/jido_connect_google_docs")},
      {:jido_connect_hubspot, path: Path.join(connect, "apps/jido_connect_hubspot")},
      {:jido_connect_notion, path: Path.join(connect, "apps/jido_connect_notion")},
      {:jido_connect_zendesk, path: Path.join(connect, "apps/jido_connect_zendesk")},
      {:ash_jido, github: "agentjido/ash_jido", ref: "ae6ebdfadad0676ce5047a6b8aa580cd66ad7012"},
      # Keep the Lab on the patched IDNA line through JSV.
      {:jsv, "~> 0.28.0", override: true},
      {:jido_realm, path: "../jido_workspace/jido_realm"},
      {:jido_shell,
       github: "agentjido/jido_shell",
       ref: "1de8d0299d63acb2d1e85655d63310906b16f178",
       override: true},
      # Keep Shell and Realm on Realm's VFS revision.
      {:jido_vfs,
       github: "agentjido/jido_vfs",
       ref: "d8e473ca68c6e230f9aac2e63b9da47cc5382c0d",
       override: true},
      {:jido_memory, path: "../jido_memory/jido_memory"},
      {:jido_praxis, path: "../jido_workflow/jido_praxis"},
      {:jidoka_ui,
       github: "agentjido/jidoka_ui", ref: "9b683654ddd866cb4c8d575aed03ba65ae54b2c0"},
      {:jido_harness,
       github: "agentjido/jido_harness", ref: "d4414bb4cd622b071cb9c8763f2e5ecb2d51f461"},
      {:mdex, "~> 0.15.0"},
      {:sweet_xml, "~> 0.7.5"},
      {:ash, "~> 3.37"},
      {:ash_sqlite, "~> 0.3.1"},
      {:simple_sat, "~> 0.1 and >= 0.1.1"},
      {:lumis, "~> 0.10.2"},
      {:lumis_wasm_elixir, "~> 0.26.8"},
      {:bandit, "~> 1.5"}
    ]
  end

  defp sdk_checkout(name, sibling) do
    checkout = Path.join(".jido_lab/sdk", name)
    if File.regular?(Path.join(checkout, "mix.exs")), do: checkout, else: sibling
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
