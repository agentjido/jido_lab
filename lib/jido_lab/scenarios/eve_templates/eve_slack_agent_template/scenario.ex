defmodule Jido.Lab.EveTemplates.EveSlackAgentTemplate do
  use Jido.Lab.Scenario

  alias Jido.Chat
  alias Jido.Lab.{Runtime, ScriptedReview}

  @thread "1700000000.000001"
  @mention "1700000000.000002"

  defmodule Responder do
    use Jido.Agent, name: "lab_slack_mention_responder"

    state do
      schema(Jido.Joi.object(%{replies: Jido.Joi.integer() |> Jido.Joi.default(0)}))
    end

    routes do
      route "jido.chat.message.received" do
        action input,
          schema:
            Jido.Joi.object(%{"room_id" => Jido.Joi.string(), "thread_id" => Jido.Joi.string()}),
          context: context do
          Jido.Lab.EveTemplates.EveSlackAgentTemplate.reply(
            context.agent_state,
            input,
            context.chat_client
          )
        end
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "eve-slack-agent-template",
      primary_agent: %{
        module: Jido.Lab.EveTemplates.EveSlackAgentTemplate.Responder,
        file: "scenario.ex",
        focus: "defmodule Responder do"
      },
      summary: "Admit one Slack mention and send one reply in its original thread.",
      packages: ~w(jido jido_chat),
      fixture: "Slack delivery and transport fixtures with scripted evidence review",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-slack-agent-template"
    }
  end

  @impl true
  def steps, do: [{"Deliver a mention twice and check both channels", &prove/1}]

  def exercise do
    key = Jido.Id.uuid7()
    {:ok, journal} = Agent.start_link(fn -> [] end, name: journal(key))

    try do
      Runtime.with_agent(
        Responder,
        fn agent ->
          client = client(key)
          addressed = payload("Ev1", "C1", @mention, "<@B1> is the service ready?")
          unrelated = payload("Ev2", "C2", "1700000000.000004", "is the service ready?")

          with {:ok, seen} <- receive_deliveries(agent, client, [addressed, addressed, unrelated]) do
            snapshot = Jido.AgentServer.snapshot(agent)

            {:ok,
             %{
               admitted: MapSet.size(seen),
               replies: snapshot.agent.state.replies,
               messages: Agent.get(journal, &Enum.reverse/1)
             }}
          end
        end
      )
    after
      Agent.stop(journal)
    end
  end

  defp receive_deliveries(agent, client, payloads) do
    Enum.reduce_while(payloads, {:ok, MapSet.new()}, fn raw, {:ok, seen} ->
      case receive_delivery(agent, client, raw, seen) do
        {:ok, next} -> {:cont, {:ok, next}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp receive_delivery(agent, client, raw, seen) do
    with {:ok, %{id: id, signals: [message]}} <- Chat.normalize(client, raw) do
      if message.data["mentioned"] and not MapSet.member?(seen, id) do
        case Jido.AgentServer.call(agent, message, context: %{chat_client: client}) do
          {:ok, %{status: :committed}} -> {:ok, MapSet.put(seen, id)}
          other -> {:error, {:slack_reply_failed, other}}
        end
      else
        {:ok, seen}
      end
    end
  end

  def reply(state, %{"room_id" => room, "thread_id" => thread}, client) do
    with {:ok, _} <-
           Chat.send_text(client, room, "The fixture service is ready.", thread_id: thread) do
      {:ok, %{state | replies: state.replies + 1}}
    end
  end

  def send_message(key, room, message, opts) do
    :ok =
      Agent.update(journal(key), &[%{room: room, thread: opts[:thread_ts], text: message} | &1])

    {:ok, %{"channel" => room, "ts" => "1700000000.000003", "text" => message, "user" => "B1"}}
  end

  defp client(key) do
    Chat.Client.new!(Chat.Slack.Adapter,
      id: "lab-slack-mention",
      credentials: %{bot_token: key},
      config: [bot_user_id: "B1"],
      transport: __MODULE__
    )
  end

  defp payload(event_id, room, message_id, text) do
    %{
      "type" => "event_callback",
      "event_id" => event_id,
      "event" => %{
        "type" => "message",
        "channel" => room,
        "ts" => message_id,
        "thread_ts" => @thread,
        "user" => "U1",
        "text" => text
      }
    }
  end

  defp journal(key), do: {:global, {__MODULE__, key}}

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that one addressed message reached the agent and that only its thread received a reply.",
             result,
             "One mention was admitted. One reply reached the original thread."
           ) do
      {:ok, state,
       [
         {"Admitted deliveries", Integer.to_string(result.admitted)},
         {"Slack replies", Jason.encode!(result.messages)},
         {"Scripted model review", review}
       ]}
    end
  end
end
