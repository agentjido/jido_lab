alias Jido.Lab.CliMcpCapability.Operation
alias Jido.Lab.Runtime

Logger.configure(level: :warning)

result =
  case System.argv() do
    ["record-count", sku, count] ->
      {:ok, _apps} = Application.ensure_all_started(:jido)
      {:ok, runtime} = Jido.start_link(name: Runtime)

      try do
        Operation.run(System.fetch_env!("LAB_STOCK_DIR"), %{"sku" => sku, "count" => count})
      after
        Supervisor.stop(runtime)
      end

    _other ->
      %{"status" => "error", "code" => "invalid_arguments", "field" => "command"}
  end

IO.puts(Jason.encode!(result))
System.halt(if result["status"] == "ok", do: 0, else: 2)
