defmodule Jido.Lab.WebChatHistory do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../history_room.ex"]

  alias Jido.Lab.Journeys.TeamCommunication.Agent, as: JourneyAgent

  alias Jido.Chat.{Message, Post}
  alias Jido.Chat.Runtime.Signal.Room, as: RoomSignals
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.WebChatHistory.ChatRuntime
  alias Jidoka.UI
  alias Jidoka.UI.{SurfaceCatalog, Renderer.Text, Surface}

  @actor "operator"
  @room_fact "jido.chat.room.message"

  @impl true
  def definition do
    %{
      id: "web-chat-history",
      primary_agent: %{
        module: JourneyAgent,
        file: "agent.ex",
        focus: ~s(route "lab.conversation.history")
      },
      summary: "Rebuild a Jidoka UI chat surface from managed room history after reconnect.",
      packages: ~w(jido jido_chat jidoka_ui),
      fixture: "Managed Chat room and in-memory history with scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Disconnect, post while away, and rebuild the surface", &prove/1}]

  def exercise do
    # The Chat facade uses fixed process names. Run one fixture at a time.
    :global.trans({__MODULE__, self()}, fn ->
      children = [
        {Jido.Chat.Runtime.Storage.Memory, name: Jido.Lab.WebChatHistory.Storage},
        {ChatRuntime, reconcile_interval: :infinity}
      ]

      with {:ok, supervisor} <- Supervisor.start_link(children, strategy: :one_for_one) do
        try do
          JourneyAgent.with_fixture(&run_rooms/1)
        after
          Supervisor.stop(supervisor)
        end
      end
    end)
  end

  defp run_rooms(agent) do
    with_room(fn address ->
      with {:ok, result} <- check_history(agent, address),
           {:ok, other} <- with_room(&check_second_viewer(agent, &1)) do
        {:ok, Map.put(result, :other_viewer, other)}
      end
    end)
  end

  defp with_room(run) do
    id = Jido.Id.uuid7()

    with {:ok, %{activation: {:ok, %{state: :running}}}} <-
           ChatRuntime.provision_room("web", %{id: id, kind: :group}),
         {:ok, address} <- Jido.agent_address(ChatRuntime.jido(), id) do
      try do
        run.(address)
      after
        ChatRuntime.deprovision_room(id)
      end
    end
  end

  defp check_second_viewer(agent, address) do
    actor = "other-account"

    with {:ok, _} <- call(address, RoomSignals.Join.new!(%{"member" => actor})),
         {:ok, [] = history} <- visible_history(agent, address, actor),
         {:ok, view} <- render(address, history) do
      {:ok, %{rendered: view, sequences: []}}
    end
  end

  defp check_history(agent, address) do
    with {:ok, _} <- call(address, RoomSignals.Join.new!(%{"member" => @actor})),
         {:ok, before} <-
           with_subscription(fn ->
             with {:ok, first_id} <- post(address, post_signal("One")),
                  :ok <- await_message(first_id),
                  {:ok, history} <- visible_history(agent, address, @actor) do
               render(address, history)
             end
           end),
         missed = post_signal("Two"),
         {:ok, id} <- post(address, missed),
         {:ok, ^id} <- post(address, missed),
         {:ok, history} <-
           with_subscription(fn ->
             with {:ok, third_id} <- post(address, post_signal("Three")),
                  :ok <- await_message(third_id) do
               visible_history(agent, address, @actor)
             end
           end),
         {:ok, reconnected} <- render(address, history),
         {:error, :room_access_denied} <- visible_history(agent, address, "other-account") do
      {:ok,
       %{before: before, reconnected: reconnected, sequences: Enum.map(history, & &1.sequence)}}
    else
      other -> {:error, {:chat_history_check_failed, other}}
    end
  end

  defp with_subscription(run) do
    with {:ok, subscription} <- ChatRuntime.subscribe_runtime(@room_fact) do
      try do
        run.()
      after
        ChatRuntime.unsubscribe_runtime(subscription)
      end
    end
  end

  defp await_message(id) do
    receive do
      {:signal, %Jido.Signal{id: ^id, type: @room_fact}} -> :ok
    after
      2_000 -> {:error, :expected_runtime_notification}
    end
  end

  defp visible_history(agent, address, actor) do
    signal = JourneyAgent.history_signal!(%{room: address.id})

    case Runtime.call(agent, signal, context: %{actor: actor}) do
      {:ok, %{records: records}} -> {:ok, records}
      {:error, %{details: %{reason: :room_access_denied}}} -> {:error, :room_access_denied}
      {:error, _} = error -> error
    end
  end

  defp post_signal(text) do
    post = Post.new(text)
    RoomSignals.Post.new!(%{"post" => Post.to_map(post), "mentions" => []})
  end

  defp post(address, signal) do
    with {:ok, %{data: %{"message" => %{id: id}}}} <- call(address, signal), do: {:ok, id}
  end

  defp call(address, signal) do
    case Jido.call(ChatRuntime.jido(), address, signal, context: %{actor: @actor}) do
      {:ok, %{status: :committed, reply: reply}} -> {:ok, reply}
      other -> {:error, {:room_turn_failed, other}}
    end
  end

  defp render(address, history) do
    entries =
      Enum.map(history, fn record ->
        message = Message.new(record.signal.data["message"])
        %{"label" => to_string(record.sequence), "value" => Message.fallback_text(message)}
      end)

    view =
      UI.define!(%{
        name: "web-chat-history",
        catalog: SurfaceCatalog.Basic.catalog().id,
        root: "messages",
        nodes: %{
          "messages" => %{component: "key_value", props: %{"entries" => UI.bind("/entries")}}
        }
      })

    with {:ok, projection} <- UI.project(view, %{"entries" => entries}),
         {:ok, region} <-
           UI.instantiate(projection,
             id: "history",
             owner: address,
             revision: List.last(history, %{sequence: 0}).sequence
           ),
         {:ok, surface} <- Surface.compose("web-chat", region) do
      Text.render(surface)
    end
  end

  defp prove(state) do
    with {:ok, evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the reconnected surface lists the three messages in order, once each.",
             evidence,
             "The reconnected surface includes all three messages in order."
           ) do
      {:ok, state,
       [
         {"Before disconnect", evidence.before},
         {"After reconnect", evidence.reconnected},
         {"Second viewer message count",
          Integer.to_string(length(evidence.other_viewer.sequences))},
         {"Scripted model review", review}
       ]}
    end
  end
end
