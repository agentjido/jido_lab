defmodule Jido.Lab.EmailTriage do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../email.ex"]

  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.Journeys.CustomerCoordination.Agent
  alias Jido.Lab.EmailTriage.Fixture

  @impl true
  def definition do
    %{
      id: "email-triage",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.email_triage.label")
      },
      summary: "Label Gmail fixture messages and measure false negatives against an answer key.",
      packages: ~w(jido jido_connect jido_connect_gmail),
      fixture: "Four synthetic Gmail messages and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Label the fixture inbox and count missed urgent messages", &prove/1}]

  def exercise(scope) do
    Fixture.observe(scope, fn credentials ->
      Runtime.with_agent(Agent, fn server ->
        signal = Agent.label_signal!(%{})

        case Jido.AgentServer.call(server, signal, context: %{credentials: credentials}) do
          {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
          {:ok, %{status: :failed, error: reason}} -> {:error, reason}
          {:error, _} = error -> error
        end
      end)
    end)
  end

  defp prove(state) do
    with {{:ok, result}, committed} <- exercise("modify"),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that four labels were written and the urgent message without a prefix is counted.",
             %{result: result, committed: committed},
             "All four messages were labelled. The grader found one missed urgent message, m2."
           ) do
      {:ok, state,
       [
         {"Labels",
          Enum.map_join(Enum.sort(result.labels), "\n", fn {id, label} -> "#{id} | #{label}" end)},
         {"Missed urgent messages", Enum.join(result.missed_ids, ", ")},
         {"Scripted model review", review}
       ]}
    end
  end
end
