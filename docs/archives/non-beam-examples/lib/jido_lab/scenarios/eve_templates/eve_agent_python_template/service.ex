defmodule Jido.Lab.EveTemplates.EveAgentPythonTemplate.Service do
  @fixture Path.join(__DIR__, "task_service.py")

  def with_server(run) do
    case System.find_executable("python3") do
      nil -> {:error, :python3_missing}
      executable -> start(executable, run)
    end
  end

  def create(url, key, task) do
    case post(url, key, task) do
      {:error, %Req.TransportError{reason: :closed}} -> post(url, key, task)
      result -> result
    end
  end

  def list(url), do: request_result(Req.get(url <> "/tasks", retry: false))
  def journal(url), do: request_result(Req.get(url <> "/journal", retry: false))

  defp post(url, key, task) do
    request_result(
      Req.post(url <> "/tasks", headers: [{"idempotency-key", key}], json: task, retry: false)
    )
  end

  defp request_result({:ok, %Req.Response{status: 200, body: body}}), do: {:ok, body}
  defp request_result({:ok, %Req.Response{status: status}}), do: {:error, {:task_http, status}}
  defp request_result({:error, _reason} = error), do: error

  defp start(executable, run) do
    port =
      Port.open({:spawn_executable, executable}, [
        :binary,
        :exit_status,
        :use_stdio,
        :stderr_to_stdout,
        {:line, 4096},
        args: ["-I", "-u", @fixture]
      ])

    try do
      with {:ok, url} <- ready(port), do: run.(url)
    after
      if Port.info(port), do: Port.close(port)
    end
  end

  defp ready(port) do
    receive do
      {^port, {:data, {:eol, line}}} ->
        case Integer.parse(line) do
          {number, ""} when number in 1..65_535 -> {:ok, "http://127.0.0.1:#{number}"}
          _ -> {:error, {:task_service_start_failed, line}}
        end

      {^port, {:exit_status, status}} ->
        {:error, {:task_service_exited, status}}
    after
      5_000 -> {:error, :task_service_start_timed_out}
    end
  end
end
