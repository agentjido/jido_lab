defmodule Jido.Lab.EveTemplates.SqlFixture do
  @moduledoc false

  def run(engine, seed, queries, write_probe) when engine in [:duckdb, :postgres] do
    request = %{
      engine: engine,
      seed: seed,
      queries: Enum.map(queries, fn {id, sql} -> %{id: id, sql: sql} end),
      write_probe: write_probe
    }

    if node = System.find_executable("node") do
      script = Application.app_dir(:jido_lab, "priv/lab_sql/run.mjs")

      case System.cmd(node, [script, Jason.encode!(request)], stderr_to_stdout: true) do
        {output, 0} -> Jason.decode(output)
        {output, _status} -> {:error, {:sql_fixture, String.trim(output)}}
      end
    else
      {:error, :node_required_for_sql_fixtures}
    end
  end
end
