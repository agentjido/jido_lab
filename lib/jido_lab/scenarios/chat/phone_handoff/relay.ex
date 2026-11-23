defmodule Jido.Lab.PhoneHandoff.Relay do
  alias Jido.AgentServer
  alias Jido.Lab.PhoneHandoff.Call

  def exchange(agent, json) do
    with {:ok, frame} when is_map(frame) <- Jason.decode(json),
         signal = Call.relay_frame_signal!(%{frame: frame}),
         {:ok, %{status: :committed, reply: %{data: data}}} <- AgentServer.call(agent, signal) do
      case data.frame do
        nil -> {:ok, nil}
        response -> Jason.encode(response)
      end
    else
      {:ok, %{status: :failed, error: error}} -> {:error, error}
      {:error, _reason} = error -> error
      _other -> {:error, :invalid_relay_frame}
    end
  end
end
