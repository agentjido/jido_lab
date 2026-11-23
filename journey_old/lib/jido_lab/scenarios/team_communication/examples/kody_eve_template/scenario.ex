defmodule Jido.Lab.EveTemplates.KodyEveTemplate do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../maintainer.ex"]

  alias Jido.Lab.Journeys.TeamCommunication.Agent, as: JourneyAgent

  alias Jido.Lab.ScriptedReview
  alias __MODULE__.{Fixture, Maintainer}

  @early ~U[2026-11-23 08:59:59Z]

  @impl true
  def definition do
    %{
      id: "kody-eve-template",
      primary_agent: %{
        module: JourneyAgent,
        file: "agent.ex",
        focus: ~s(route "lab.maintainer.tick")
      },
      summary:
        "Send one weekly issue digest and reply only to users with a role on that repository.",
      packages: ~w(jido jido_connect jido_connect_github),
      fixture: "Test clock, local mailbox, signed GitHub fixtures, and scripted evidence review",
      source_url: "https://github.com/vercel/eve/tree/main/apps/templates/kody-eve-template"
    }
  end

  @impl true
  def steps, do: [{"Send the digest and check who can get an issue reply", &prove/1}]

  def exercise do
    Fixture.observe(fn fixture ->
      with {:ok, due} <- Maintainer.next_due(@early) do
        JourneyAgent.with_fixture(&run(&1, fixture, due), state: %{due: due})
      end
    end)
  end

  defp run(agent, fixture, due) do
    tick = JourneyAgent.tick_maintainer_signal!(%{now: due})

    with {:ok, %{status: :committed}} <-
           Jido.AgentServer.call(agent, JourneyAgent.tick_maintainer_signal!(%{now: @early}),
             context: %{fixture: fixture}
           ),
         [] <- Fixture.events(fixture),
         {:ok, %{status: :committed}} <-
           Jido.AgentServer.call(agent, tick, context: %{fixture: fixture}),
         {:ok, %{status: :committed}} <-
           Jido.AgentServer.call(agent, tick, context: %{fixture: fixture}),
         {:ok, maintainer} <- Fixture.comment("maintainer", 61),
         {:ok, other} <- Fixture.comment("other", 62),
         {:ok, unavailable} <- Fixture.comment("unavailable", 63),
         {:ok, :replied} <- submit(agent, maintainer, fixture),
         {:ok, :replay} <- submit(agent, maintainer, fixture),
         {:ok, :denied} <- submit(agent, other, fixture),
         {:ok, :denied} <- submit(agent, unavailable, fixture) do
      {:ok, Fixture.events(fixture)}
    else
      other -> {:error, {:unexpected_maintainer_digest_run, other}}
    end
  end

  defp submit(agent, comment, fixture) do
    case Jido.AgentServer.call(agent, JourneyAgent.issue_comment_signal!(comment),
           context: %{fixture: fixture}
         ) do
      {:ok, %{status: :committed, reply: %{data: %{status: status}}}} -> {:ok, status}
      other -> {:error, other}
    end
  end

  defp prove(state) do
    with {:ok, events} <- exercise(),
         [{:email, recipient, due, digest}] <- Enum.filter(events, &match?({:email, _, _, _}, &1)),
         [{:comment, actor, repo, issue, body}] <-
           Enum.filter(events, &match?({:comment, _, _, _, _}, &1)),
         [] <- Enum.filter(events, &denied_provider_call?/1),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the Monday digest, exact issue reply, and zero calls for denied users.",
             %{
               digest: digest,
               sent_at: due,
               reply: %{actor: actor, repo: repo, issue: issue, body: body},
               denied_provider_calls: 0
             },
             "The digest and authorized reply cite #41 and #43. Both denied users made zero issue calls."
           ) do
      {:ok, state,
       [
         {"Email", "#{recipient} at #{DateTime.to_iso8601(due)}\n#{digest}"},
         {"Issue reply", "#{actor} on #{repo}##{issue}\n#{body}"},
         {"Denied issue calls", "0"},
         {"Scripted model review", review}
       ]}
    else
      other -> {:error, {:unexpected_maintainer_digest_evidence, other}}
    end
  end

  defp denied_provider_call?({:list, actor, _, _}), do: actor not in ["digest", "maintainer"]
  defp denied_provider_call?({:comment, actor, _, _, _}), do: actor != "maintainer"
  defp denied_provider_call?(_event), do: false
end
