defmodule Jido.Lab.Journeys.Support.LookupToEscalation do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../telegram.ex",
      "../../cases/case_record.ex",
      "../../cases/github_fixture.ex"
    ]

  alias Jido.Lab.Journeys.Support.{CaseRecord, GitHubFixture, Telegram}
  alias Jido.Lab.Runtime
  alias Jido.Lab.SupportDesk.CustomerAgent, as: Agent
  alias Jido.Signal.Bus

  @case %{subject: "Printer replacement", owner_id: "northstar", status_text: "Awaiting delivery"}

  @impl true
  def definition do
    %{
      id: "support-lookup-to-escalation",
      primary_agent: %{module: Agent, file: "agent.ex"},
      summary: "Look up a case in Telegram and link a GitHub issue to the same case.",
      packages: ~w(jido jido_chat ash_jido jido_connect jido_connect_github),
      fixture: "One Ash case with Telegram and GitHub fixture transports"
    }
  end

  @impl true
  def steps, do: [{"Look up the case and link an issue", &prove/1}]

  defp prove(state) do
    with {:ok, result} <- GitHubFixture.observe(&exercise/2),
         [%{body: "Source case " <> id}] <- result.writes,
         true <- result.case_id == id do
      {:ok, state,
       [
         {"Lookup signal", result.lookup_signal},
         {"Telegram reply", result.reply},
         {"Escalation signal", result.escalation_signal},
         {"Case ID", id},
         {"Stored issue ID", Integer.to_string(result.issue_id)}
       ]}
    else
      other -> {:error, {:unexpected_support_flow, other}}
    end
  end

  defp exercise(bus, key) do
    with {:ok, record} <- Ash.create(CaseRecord, @case, authorize?: false) do
      try do
        Runtime.with_agent(Agent, &lookup_and_link(&1, record, bus, key))
      after
        Ash.destroy!(record, authorize?: false)
      end
    end
  end

  defp lookup_and_link(server, record, bus, key) do
    with {:ok, lookup, %{"chat_id" => "42", "text" => reply}} <-
           Telegram.lookup(%{server: server, record: record}, %{sender_id: 42, chat_id: 42}),
         {:ok, _eligible} <- Ash.update(record, %{}, action: :escalate, authorize?: false),
         {:ok, [%{signal: escalation}]} <- Bus.replay(bus, "lab.case.eligible"),
         {:ok, %{disposition: "created", issue_id: issue_id}} <-
           Runtime.call(server, escalation,
             context: %{github_options: GitHubFixture.credentials(key)}
           ),
         {:ok, %{issue_id: ^issue_id}} <- Ash.get(CaseRecord, record.id, authorize?: false) do
      {:ok,
       %{
         case_id: record.id,
         lookup_signal: lookup.type,
         escalation_signal: escalation.type,
         reply: reply,
         issue_id: issue_id
       }}
    else
      other -> {:error, {:unexpected_case_exchange, other}}
    end
  end
end
