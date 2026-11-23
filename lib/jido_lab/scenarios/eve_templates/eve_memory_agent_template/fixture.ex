defmodule Jido.Lab.EveTemplates.EveMemoryAgentTemplate.Fixture do
  alias Jido.Chat

  def with_slack(run) do
    key = Jido.Id.uuid7()
    {:ok, journal} = Agent.start_link(fn -> [] end, name: journal(key))

    try do
      run.(key)
    after
      Agent.stop(journal)
    end
  end

  def slack(key, installation) do
    Chat.Client.new!(Chat.Slack.Adapter,
      id: "lab-preferences-#{installation}",
      credentials: %{bot_token: "#{key}:#{installation}"},
      config: [bot_user_id: "B1"],
      transport: __MODULE__
    )
  end

  def event(index, actor, room, text, thread \\ nil) do
    stamp = "1700000000." <> String.pad_leading(Integer.to_string(index), 6, "0")

    message = %{
      "type" => "message",
      "channel" => room,
      "user" => actor,
      "ts" => stamp,
      "text" => text
    }

    message = if thread, do: Map.put(message, "thread_ts", thread), else: message
    %{"type" => "event_callback", "event_id" => "Ev#{index}", "event" => message}
  end

  def send_message(token, room, text, opts) do
    [key, installation] = String.split(token, ":", parts: 2)
    post = %{installation: installation, room: room, thread: opts[:thread_ts], text: text}
    :ok = record(key, {:post, post})
    {:ok, %{"channel" => room, "ts" => "1700000001.000001", "text" => text, "user" => "B1"}}
  end

  def record(key, event), do: Agent.update(journal(key), &[event | &1])

  def take_events(key), do: Agent.get_and_update(journal(key), &{Enum.reverse(&1), []})

  defp journal(key), do: {:global, {__MODULE__, key}}
end
