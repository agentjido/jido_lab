defmodule Jido.Lab.Journeys.TeamCommunication.ReleaseBrief do
  alias Jido.{Chat, Connect, Realm}
  alias Jido.Lab.EveTemplates.SlackCompanyBrainTemplate.Fixture

  @due ~U[2026-11-23 13:00:00Z]
  @archive "release-2026-11-23.md"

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
end
