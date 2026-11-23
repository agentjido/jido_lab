defmodule Jido.Lab.DuplicateIssueFinder do
  alias Jido.Lab.SupportDesk.CustomerAgent, as: Agent

  use Jido.Lab.Scenario, sources: ["../../agent.ex"]

  alias Jido.Lab.{Runtime, ScriptedReview}

  @issues [
    {"E-101", "Blank rows in CSV export"},
    {"E-102", "Export rows include empty cells"},
    {"E-103", "CSV export missing headings"},
    {"E-104", "Export as PDF"},
    {"E-105", "Blank page on print"},
    {"E-106", "CSV upload fails"},
    {"A-201", "Password reset expires before use"},
    {"A-202", "New reset link expired"},
    {"A-203", "Password length validation"},
    {"A-204", "Profile link opens twice"},
    {"A-205", "Session expires after sign in"},
    {"A-206", "Password reset instructions are absent"}
  ]
  @workload [
    {"CSV export inserts blank rows", ~w(E-101 E-102)},
    {"Reset password link expires", ~w(A-201 A-202)}
  ]

  @impl true
  def definition do
    %{
      id: "duplicate-issue-finder",
      primary_agent: %{
        module: Jido.Lab.SupportDesk.CustomerAgent,
        file: "agent.ex",
        focus: ~s(route "lab.duplicate_issue_finder.search")
      },
      summary: "Rank a local issue corpus and check labeled duplicate recall at five.",
      packages: ~w(jido),
      fixture: "Synthetic issue titles with labeled duplicates and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Find known duplicates and measure recall", &prove/1}]

  def exercise(query), do: Runtime.with_agent(Agent, &search(&1, query))

  defp search(agent, query) do
    case Jido.AgentServer.call(agent, Agent.search_signal!(%{query: query}),
           context: %{issues: @issues}
         ) do
      {:ok, %{status: :committed, reply: %{data: %{matches: matches}}}} -> {:ok, matches}
      {:ok, %{status: :failed, error: reason}} -> {:error, reason}
      {:error, _} = error -> error
    end
  end

  defp check_workload(agent) do
    Enum.reduce_while(@workload, {:ok, []}, fn {query, expected}, {:ok, results} ->
      case search(agent, query) do
        {:ok, matches} ->
          ids = Enum.map(matches, & &1.id)
          found = Enum.count(expected, &(&1 in ids))
          result = %{query: query, matches: ids, recall: "#{found}/#{length(expected)}"}
          {:cont, {:ok, results ++ [result]}}

        {:error, _} = error ->
          {:halt, error}
      end
    end)
  end

  defp prove(state) do
    with {:ok, results} <- Runtime.with_agent(Agent, &check_workload/1),
         {:ok, review} <-
           ScriptedReview.run(
             "Check if the first five issue titles contain both labeled duplicates for each query.",
             results,
             "Both rankings contain all of their labeled duplicates."
           ) do
      evidence =
        Enum.map(results, fn result ->
          {result.query, "#{Enum.join(result.matches, ", ")} (recall #{result.recall})"}
        end)

      {:ok, state, evidence ++ [{"Scripted model review", review}]}
    end
  end
end
