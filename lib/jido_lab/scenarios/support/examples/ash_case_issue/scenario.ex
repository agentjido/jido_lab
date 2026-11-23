defmodule Jido.Lab.AshCaseIssue do
  alias Jido.Lab.SupportDesk.CustomerAgent, as: Agent

  use Jido.Lab.Scenario,
    sources: ["../../agent.ex", "../../cases/case_record.ex", "../../cases/github_fixture.ex"]

  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.Journeys.Support.GitHubFixture, as: Fixture
  alias Jido.Lab.Journeys.Support.CaseRecord
  alias Jido.Signal.Bus

  @eligible "lab.case.eligible"

  @impl true
  def definition do
    %{
      id: "ash-case-issue",
      primary_agent: %{
        module: Jido.Lab.SupportDesk.CustomerAgent,
        file: "agent.ex",
        focus: ~s(route "lab.case.eligible")
      },
      summary: "Open one GitHub issue from an eligible case, then replay its notification.",
      packages: ~w(jido ash_jido jido_connect jido_connect_github),
      fixture:
        "Ash case and notification bus, GitHub fixture client, and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Escalate a case and replay its notification", &prove/1}]

  def exercise do
    Fixture.observe(fn bus, key ->
      with {:ok, record} <-
             Ash.create(CaseRecord, %{subject: "Export column is missing", owner_id: "northstar"},
               authorize?: false
             ) do
        try do
          check_case(record, bus, key)
        after
          Ash.destroy(record, authorize?: false)
        end
      end
    end)
  end

  defp check_case(record, bus, key) do
    with {:ok, []} <- Bus.replay(bus, @eligible),
         {:ok, %{status: :eligible}} <-
           Ash.update(record, %{}, action: :escalate, authorize?: false),
         {:ok, [%{signal: signal}]} <- Bus.replay(bus, @eligible),
         {:ok, original} <- dispatch(signal, key),
         {:ok, replay} <- dispatch(signal, key),
         {:ok, stored} <- Ash.get(CaseRecord, record.id, authorize?: false) do
      {:ok,
       %{
         case_id: stored.id,
         notification: signal.type,
         original: original,
         replay: replay,
         saved_issue_id: stored.issue_id
       }}
    else
      other -> {:error, {:unexpected_case_flow, other}}
    end
  end

  defp dispatch(signal, key) do
    Runtime.with_agent(Agent, fn worker ->
      case Jido.AgentServer.call(worker, signal,
             context: %{github_options: Fixture.credentials(key)}
           ) do
        {:ok, %{status: :committed, reply: %{data: output}}} -> {:ok, output}
        other -> {:error, other}
      end
    end)
  end

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the case stored the fixture issue ID and replay created no second issue.",
             result,
             "The eligible case opened one issue. The new worker reused the saved issue ID."
           ) do
      {:ok, state,
       [
         {"Publication", result.notification},
         {"Stored issue ID", Integer.to_string(result.saved_issue_id)},
         {"Fixture issue create attempts", Integer.to_string(length(result.writes))},
         {"Replay", result.replay.disposition},
         {"Scripted model review", review}
       ]}
    end
  end
end
