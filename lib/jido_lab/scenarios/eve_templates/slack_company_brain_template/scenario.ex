defmodule Jido.Lab.EveTemplates.SlackCompanyBrainTemplate do
  use Jido.Lab.Scenario

  alias Jido.{Chat, Connect, Realm}
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.{Fixture, NewsRadar}

  @due ~U[2026-11-23 13:00:00Z]
  @archive "release-2026-11-23.md"

  defmodule Brief do
    use Jido.Agent, name: "lab_scheduled_release_brief", plugins: [Jido.Realm.Plugin]

    state do
      schema(
        Jido.Joi.object(%{
          schedule: Jido.Joi.map() |> Jido.Joi.default(%{}),
          delivered: Jido.Joi.boolean() |> Jido.Joi.default(false)
        })
      )
    end

    realms do
      realm(:brief, profile: :files)
    end

    routes do
      signal_source("/lab/release-brief")

      route "jido.chat.message.received" do
        action input,
          schema:
            Jido.Joi.object(%{
              "room_id" => Jido.Joi.string(),
              "thread_id" => Jido.Joi.string() |> Jido.Joi.nullable(),
              "text" => Jido.Joi.string(),
              "sender" => Jido.Joi.object(%{"id" => Jido.Joi.string()})
            }),
          context: context do
          Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.schedule(
            context.agent_state,
            input
          )
        end
      end

      route "lab.release_brief.tick", as: :tick do
        action %{now: now},
          schema: Jido.Joi.object(%{now: Jido.Joi.struct(DateTime)}),
          context: context do
          Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.tick(context, now)
        end
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "slack-company-brain-template",
      primary_agent: %{
        module: Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.Brief,
        file: "scenario.ex",
        focus: "defmodule Brief do"
      },
      summary: "Deliver a cited release brief and catch up on news alerts after a clock jump.",
      packages:
        ~w(jido jido_chat jido_connect jido_connect_github jido_connect_google_docs jido_realm),
      fixture: "Test clock, fixture Slack, GitHub and Docs clients, and scripted evidence review",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/slack-company-brain-template"
    }
  end

  @impl true
  def steps do
    [
      {"Schedule the report, revoke one source, and replay the due event", &prove/1},
      {"Jump the news radar clock and check for missed and duplicate alerts", &NewsRadar.prove/1}
    ]
  end

  def schedule(%{schedule: empty} = state, %{
        "text" => "schedule the weekly release brief",
        "room_id" => room,
        "thread_id" => thread,
        "sender" => %{"id" => actor}
      })
      when map_size(empty) == 0 and is_binary(thread) do
    {:ok, %{state | schedule: %{room: room, thread: thread, actor: actor}}}
  end

  def schedule(state, _message), do: {:ok, state}

  def tick(context, now) do
    %{schedule: schedule, delivered: delivered} = state = context.agent_state

    if map_size(schedule) > 0 and not delivered and DateTime.compare(now, @due) != :lt do
      with {:ok, brief} <- compile_brief(context.fixture, schedule.actor),
           {:ok, _} <- Realm.file(context, :brief, :create, @archive, brief),
           {:ok, _} <-
             Chat.send_text(Fixture.slack(context.fixture), schedule.room, brief,
               thread_id: schedule.thread
             ) do
        {:ok, %{state | delivered: true}}
      end
    else
      {:ok, state}
    end
  end

  defp compile_brief(key, actor) do
    docs = Fixture.options(key, :docs, actor)

    with {:ok, %{issues: [issue]}} <-
           Connect.invoke(
             Connect.GitHub,
             "github.issue.list",
             %{repo: "example/lab", state: "open"},
             Fixture.options(key, :github, actor)
           ),
         {:ok, %{document: permitted}} <- doc("public-release", docs),
         {:error, %Connect.Error.ProviderError{status: 403}} <- doc("private-draft", docs) do
      {:ok,
       "Release date #{permitted.release_date} [Docs #{permitted.revision_id}]\n" <>
         "##{issue.number} #{issue.title} (#{issue.url})"}
    else
      other -> {:error, {:unexpected_release_sources, other}}
    end
  end

  defp doc(id, options) do
    Connect.invoke(Connect.Google.Docs, "google.docs.document.get", %{document_id: id}, options)
  end

  def exercise do
    Fixture.observe(fn key, root ->
      Runtime.with_agent(Brief, &run_brief(&1, key, root),
        plugin_runtime_options: [{Realm.Plugin, bindings: %{brief: [root: root]}}]
      )
    end)
  end

  defp run_brief(agent, key, root) do
    early = Brief.tick_signal!(%{now: DateTime.add(@due, -1, :second)})
    due = Brief.tick_signal!(%{now: @due})
    client = Fixture.slack(key)

    with :ok <- receive_request(agent, client, "U1", "C1", "1700000000.000001"),
         :ok <- call(agent, early, %{fixture: key}),
         [] <- Fixture.calls(key),
         {:ok, []} <- File.ls(root),
         :ok <- Fixture.revoke(key),
         :ok <- receive_request(agent, client, "U2", "C2", "1700000000.000015"),
         :ok <- call(agent, due, %{fixture: key}),
         :ok <- call(agent, due, %{fixture: key}),
         {:ok, paths} <- File.ls(root),
         {:ok, archive} <- File.read(Path.join(root, @archive)) do
      {:ok, %{paths: paths, archive: archive, calls: Fixture.calls(key)}}
    else
      other -> {:error, {:unexpected_brief_run, other}}
    end
  end

  defp receive_request(agent, client, actor, room, thread) do
    with {:ok, %{signals: [message]}} <-
           Chat.normalize(client, Fixture.request(actor, room, thread)),
         do: call(agent, message)
  end

  defp call(agent, signal, context \\ %{}) do
    case Jido.AgentServer.call(agent, signal, context: context) do
      {:ok, %{status: :committed}} -> :ok
      other -> {:error, other}
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the Slack and Realm copies match and cite only the authorized revision.",
             result,
             "One brief went to the original Slack thread. It cites the source still available at delivery."
           ) do
      {:ok, state,
       [
         {"Archived brief", result.archive},
         {"Recorded effects", Jason.encode!(result.calls)},
         {"Scripted model review", review}
       ]}
    end
  end
end
