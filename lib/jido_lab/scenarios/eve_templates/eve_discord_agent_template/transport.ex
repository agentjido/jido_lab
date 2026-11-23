defmodule Jido.Lab.EveTemplates.EveDiscordAgentTemplate.Transport do
  @behaviour Jido.Chat.Discord.Transport

  def observe(run) do
    # The shared chat connection is declared on the agent. Match the
    # calling process through a local transport observer for this run.
    :global.trans({__MODULE__, self()}, fn ->
      :yes = :global.register_name(__MODULE__, self())

      try do
        run.()
      after
        :global.unregister_name(__MODULE__)
      end
    end)
  end

  @impl true
  def call("fixture", :post, path, %{"content" => content} = payload, _opts) do
    send(:global.whereis_name(__MODULE__), {__MODULE__, path, payload})

    {:ok,
     %{
       "id" => "9090",
       "channel_id" => path |> String.split("/") |> Enum.at(2),
       "content" => content,
       "author" => %{"id" => "700", "bot" => true}
     }}
  end
end
