defmodule Jido.Lab.EveTemplates.EveMemoryAgentTemplate do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../slack_memory.ex"]

  alias Jido.Lab.Journeys.TeamCommunication.Agent, as: JourneyAgent

  alias Jido.Lab.EveTemplates.EveMemoryAgentTemplate.{Evaluation, Fixture}

  @impl true
  def definition do
    %{
      id: "eve-memory-agent-template",
      primary_agent: %{
        module: JourneyAgent,
        file: "agent.ex",
        focus: ~s(route "jido.chat.message.received")
      },
      summary: "Measure Slack preference recall and check each model prompt and reply for leaks.",
      packages: ~w(jido jido_chat),
      fixture: "Two fixture Slack installations, two users, and a scripted recall model",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-memory-agent-template"
    }
  end

  @impl true
  def steps do
    [{"Recall preferences for seven Slack requests and check isolation", &prove/1}]
  end

  def exercise(mode \\ :recall) do
    Fixture.with_slack(fn key ->
      JourneyAgent.with_fixture(&Evaluation.run(&1, key, mode))
    end)
  end

  defp prove(state) do
    with {:ok, %{rows: rows, score: score}} <- exercise() do
      if score.recalled == score.expected and score.empty == score.expected_empty and
           score.scoped == length(rows) and score.prompt_leaks == 0 and score.reply_leaks == 0 do
        {:ok, state,
         [
           {"Correct recalls", "#{score.recalled} of #{score.expected}"},
           {"Correct empty replies", "#{score.empty} of #{score.expected_empty}"},
           {"Out-of-scope records in model prompts", score.prompt_leaks},
           {"Out-of-scope records in Slack replies", score.reply_leaks},
           {"Slack replies", Enum.map_join(rows, "\n", &"#{&1.label} | #{&1.post.text}")}
         ]}
      else
        {:error, {:incorrect_preference_recall, score}}
      end
    end
  end
end
