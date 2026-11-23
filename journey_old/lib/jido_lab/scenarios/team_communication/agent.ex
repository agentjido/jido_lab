defmodule Jido.Lab.Journeys.TeamCommunication.Agent do
  use Jido.Agent,
    name: "lab_team_communication",
    plugins: [Jido.Chat.Plugin, Jido.Realm.Plugin]

  alias Jido.Agent.Directive
  alias Jido.Chat
  alias Jido.Lab.Runtime
  alias Jido.Lab.EveTemplates.EveDiscordAgentTemplate.{Recap, Transport}
  alias Jido.Lab.EveTemplates.KodyEveTemplate.Maintainer
  alias Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.NewsRadar
  alias Jido.Lab.WebChatHistory.ChatRuntime

  alias Jido.Lab.Journeys.TeamCommunication.{
    IssueDigest,
    ReleaseBrief,
    SlackMemory,
    SlackMention,
    TelegramNotes
  }

  state do
    schema(
      Jido.Joi.object(%{
        chat_id: Jido.Joi.string() |> Jido.Joi.optional(),
        comments: Jido.Joi.map() |> Jido.Joi.default(%{}),
        delivered: Jido.Joi.boolean() |> Jido.Joi.default(false),
        deliveries: Jido.Joi.integer() |> Jido.Joi.default(0),
        due: Jido.Joi.any() |> Jido.Joi.optional(),
        last_window: Jido.Joi.any() |> Jido.Joi.optional(),
        memory: Jido.Joi.map() |> Jido.Joi.default(%{}),
        replied: Jido.Joi.map() |> Jido.Joi.default(%{}),
        replies: Jido.Joi.integer() |> Jido.Joi.default(0),
        schedule: Jido.Joi.map() |> Jido.Joi.default(%{}),
        seen: Jido.Joi.list(Jido.Joi.string()) |> Jido.Joi.default([]),
        threads: Jido.Joi.map() |> Jido.Joi.default(%{})
      })
    )
  end

  realms do
    realm(:notes, profile: :files)
    realm(:brief, profile: :files)
  end

  chat do
    connection :discord do
      client(Chat.Discord.Adapter,
        id: "lab-discord-recap",
        credentials: %{token: "fixture"},
        transport: Transport,
        config: [bot_id: "700"]
      )

      rooms(["111"])
      commands([Chat.SendMessage])
    end
  end

  routes do
    signal_source("/lab/team-communication")

    route "jido.chat.message.received" do
      action message, schema: Jido.Joi.map(), context: context do
        receive_message(message, context)
      end
    end

    route "lab.bridge.message", as: :message do
      action input,
        schema:
          Jido.Joi.object(%{
            origin: Jido.Joi.string(),
            text: Jido.Joi.string()
          }),
        output_schema: Jido.Joi.object(%{text: Jido.Joi.string()}) do
        {:ok, %{text: "Received from #{input.origin}: #{input.text}"}}
      end

      state(:unchanged)
      reply("lab.bridge.reply", from: output())
    end

    route("jido.chat.command.send_message", Jido.Chat.Plugin.Execute)

    route "jido.chat.command.send_message.completed" do
      action %{}, context: context do
        {:ok, Map.update!(context.agent_state, :deliveries, &(&1 + 1))}
      end
    end

    route "lab.release_brief.tick", as: :tick_brief do
      action %{now: now},
        schema: Jido.Joi.object(%{now: Jido.Joi.struct(DateTime)}),
        context: context do
        ReleaseBrief.tick(context, now)
      end
    end

    route "lab.news_radar.tick", as: :tick_radar do
      action input,
        schema:
          Jido.Joi.object(%{
            now: Jido.Joi.struct(DateTime),
            headlines:
              Jido.Joi.list(
                Jido.Joi.tuple({
                  Jido.Joi.struct(DateTime),
                  Jido.Joi.string(),
                  Jido.Joi.string() |> Jido.Joi.nullable()
                })
              )
          }),
        context: context,
        output_schema: Jido.Joi.object(%{reply: Jido.Joi.map(), state: Jido.Joi.map()}) do
        NewsRadar.advance(
          context.agent_state,
          input
        )
      end

      state(from: output(:state))
      reply("lab.news_radar.alerts", from: output(:reply))
    end

    route "lab.maintainer.tick", as: :tick_maintainer do
      action %{now: now},
        schema: Jido.Joi.object(%{now: Jido.Joi.struct(DateTime)}),
        context: context do
        Maintainer.tick(context.agent_state, now, context.fixture)
      end
    end

    route "lab.maintainer.issue_comment", as: :issue_comment do
      action input,
        schema:
          Jido.Joi.object(%{
            action: Jido.Joi.string(),
            comment_target: Jido.Joi.string(),
            repo: Jido.Joi.string(),
            issue_number: Jido.Joi.integer(),
            comment_id: Jido.Joi.integer(),
            sender: Jido.Joi.object(%{login: Jido.Joi.string()}),
            comment: Jido.Joi.object(%{body: Jido.Joi.string()})
          }),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        Maintainer.issue_comment(context.agent_state, input, context.fixture)
      end

      state(from: output(:state))
      reply("lab.maintainer.issue_comment.result", from: output(:reply))
    end

    route "lab.github_issue_digest.read", as: :read do
      action input,
        schema: Jido.Joi.object(%{repo: Jido.Joi.string(), state: Jido.Joi.string()}),
        context: context do
        IssueDigest.read(context.fixture, context.scopes, input)
      end

      state(:unchanged)
      reply("lab.github_issue_digest.read", from: output())
    end

    route "lab.conversation.history", as: :history do
      action %{room: room},
        schema: Jido.Joi.object(%{room: Jido.Joi.string()}),
        context: context do
        case ChatRuntime.get_room_membership(room, context.actor) do
          {:ok, %{status: :active}} ->
            with {:ok, records} <- ChatRuntime.list_room_history(room),
                 do: {:ok, %{records: records}}

          _ ->
            {:error,
             Jido.Error.execution_error("Room access denied", reason: :room_access_denied)}
        end
      end

      state(:unchanged)
      reply("lab.conversation.history_read", from: output())
    end
  end

  def with_fixture(run, opts \\ []) do
    {bindings, opts} = Keyword.pop(opts, :bindings, %{})
    Runtime.with_agent(__MODULE__, run, Keyword.merge(opts, realm_options(bindings)))
  end

  def realm_options(bindings \\ %{}) do
    disabled = [root: System.tmp_dir!(), grants: []]
    defaults = %{notes: disabled, brief: disabled}
    [plugin_runtime_options: [{Jido.Realm.Plugin, bindings: Map.merge(defaults, bindings)}]]
  end

  defp receive_message(message, %{chat: %{connection: :discord}} = context),
    do: Recap.run(message, context)

  defp receive_message(%{"text" => text}, %{chat_example: :delivery} = context)
       when is_binary(text),
       do: reply(context, "lab.chat.delivery_received", %{text: text}, context.agent_state)

  defp receive_message(message, %{chat_example: :notes} = context) do
    with {:ok, result} <- TelegramNotes.command(context, message),
         do: reply(context, "lab.telegram.notes.completed", result, context.agent_state)
  end

  defp receive_message(message, %{chat_example: :mention} = context),
    do: SlackMention.reply(context.agent_state, message, context.chat_client)

  defp receive_message(message, %{chat_example: :brief} = context),
    do: ReleaseBrief.schedule(context.agent_state, message)

  defp receive_message(message, %{chat_example: :memory} = context) do
    with {:ok, %{state: state, reply: result}} <- SlackMemory.receive_message(message, context),
         do: reply(context, "lab.slack.preference.result", result, state)
  end

  defp receive_message(_message, _context),
    do: {:error, Jido.Error.validation_error("Chat message has no configured destination")}

  defp reply(context, type, result, state) do
    with {:ok, signal} <- Jido.Agent.build_signal(context, type, result),
         do: {:ok, state, [Directive.reply(signal)]}
  end
end
