defmodule Jido.Lab.Journeys.SoftwareDelivery.WorkerFixture do
  @moduledoc "Prepares the local ACP executable used by the factory fixtures."

  @script Path.join(__DIR__, "fixture_acp.exs")
  @launcher "#!/bin/sh\nexec elixir --erl '+S 2:2 +B d' \"$0.exs\"\n"

  def start(checkout) do
    launcher = Path.join([checkout, ".git", "fixture-acp"])

    with :ok <- File.cp(@script, launcher <> ".exs"),
         :ok <- File.write(launcher, @launcher),
         :ok <- File.chmod(launcher, 0o700) do
      {:ok, {:opencode, %{acp_path: launcher, runtime_timeout_ms: 12_000}}}
    end
  end
end
