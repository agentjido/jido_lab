defmodule Jido.Lab.AshCaseIssue do
  use Jido.Lab.Scenario

  alias Jido.Connect
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.AshCaseIssue.{Fixture, Record}
  alias Jido.Signal.Bus

  @eligible "lab.case.eligible"

  defmodule Worker do
    use Jido.Agent, name: "lab_ash_case_github_issue"

    routes do
      signal_source("/lab/case-issue")

      route "lab.case.eligible" do
        action input,
          schema:
            Jido.Joi.union([
              Jido.Joi.object(%{id: Jido.Joi.string()}),
              Jido.Joi.object(%{"id" => Jido.Joi.string()})
            ]),
          context: context do
          Jido.Lab.AshCaseIssue.process(input, context.fixture)
        end

        state(:unchanged)
        reply("lab.case.issue_linked", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "ash-case-issue",
      primary_agent: %{
        module: Jido.Lab.AshCaseIssue.Worker,
        file: "scenario.ex",
        focus: "defmodule Worker do"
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
             Ash.create(Record, %{title: "Export column is missing"}, action: :open) do
        try do
          check_case(record, bus, key)
        after
          Ash.destroy(record)
        end
      end
    end)
  end

  defp check_case(record, bus, key) do
    with {:ok, []} <- Bus.replay(bus, @eligible),
         {:ok, %{status: :eligible}} <- Ash.update(record, %{}, action: :escalate),
         {:ok, [%{signal: signal}]} <- Bus.replay(bus, @eligible),
         {:ok, original} <- dispatch(signal, key),
         {:ok, replay} <- dispatch(signal, key),
         {:ok, stored} <- Ash.get(Record, record.id) do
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
    Runtime.with_agent(Worker, fn worker ->
      case Jido.AgentServer.call(worker, signal, context: %{fixture: key}) do
        {:ok, %{status: :committed, reply: %{data: output}}} -> {:ok, output}
        other -> {:error, other}
      end
    end)
  end

  def process(data, key) do
    id = data[:id] || data["id"]

    case Ash.get(Record, id) do
      {:ok, %{status: :eligible, issue_id: nil} = record} ->
        open_issue(record, key)

      {:ok, %{status: :eligible, issue_id: number}} ->
        {:ok, %{disposition: "already linked", issue_id: number}}

      {:ok, _record} ->
        {:error, :case_ineligible}

      {:error, _} = error ->
        error
    end
  end

  defp open_issue(record, key) do
    input = %{repo: "example/lab", title: record.title, body: "Source case #{record.id}"}

    with {:ok, %{number: issue_id}} <-
           Connect.invoke(Connect.GitHub, "github.issue.create", input, Fixture.credentials(key)),
         {:ok, _} <- Ash.update(record, %{issue_id: issue_id}, action: :link) do
      {:ok, %{disposition: "created", issue_id: issue_id}}
    end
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
