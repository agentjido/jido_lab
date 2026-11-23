defmodule Jido.Lab.CliMcpCapability.Operation do
  use Jido.Agent, name: "lab_record_stock_count"

  alias Jido.AgentServer
  alias Jido.Lab.Runtime

  @filename "stock-count.json"

  routes do
    signal_source("/lab/stock-count")

    route "lab.stock.record", as: :record do
      action args,
        schema: Jido.Joi.object(%{sku: Jido.Joi.string(), count: Jido.Joi.string()}),
        context: context do
        {:ok, persist(context.directory, args)}
      end

      state(:unchanged)
      reply("lab.stock.result", from: output())
    end
  end

  def filename, do: @filename

  def run(directory, %{"sku" => sku, "count" => count}) do
    Runtime.with_agent(__MODULE__, fn agent ->
      signal = record_signal!(%{sku: sku, count: count})

      case AgentServer.call(agent, signal, context: %{directory: directory}) do
        {:ok, %{status: :committed, reply: %{data: data}}} -> data
        _other -> error("agent_failed", "operation")
      end
    end)
  end

  defp persist(directory, %{sku: sku, count: count}) do
    with true <- Regex.match?(~r/\A[A-Z][A-Z0-9-]{0,23}\z/, sku),
         {value, ""} when value in 0..10_000 <- Integer.parse(count) do
      record = %{"sku" => sku, "count" => value}

      case write(directory, record) do
        :ok -> %{"status" => "ok", "record" => record}
        {:error, _reason} -> error("storage_failed", "operation")
      end
    else
      false -> error("invalid_sku", "sku")
      _other -> error("invalid_count", "count")
    end
  end

  defp write(directory, record) do
    path = Path.join(directory, ".stock-count-#{Jido.Id.uuid7()}")

    try do
      with :ok <- File.write(path, Jason.encode!(record), [:exclusive]) do
        File.rename(path, Path.join(directory, @filename))
      end
    after
      File.rm(path)
    end
  end

  defp error(code, field), do: %{"status" => "error", "code" => code, "field" => field}
end
