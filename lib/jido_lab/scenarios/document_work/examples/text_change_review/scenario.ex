defmodule Jido.Lab.TextChangeReview do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../text_review.ex"]

  alias Jido.Lab.Journeys.DocumentWork.Agent

  alias Jido.Lab.ScriptedReview

  @agreement %{
    before: %{
      "1" => "Invoices due in 30 days.",
      "2" => "Send notice by mail.",
      "3" => "Use local delivery."
    },
    revised: %{
      "1" => "Invoices due in 45 days.",
      "3" => "Use local delivery.",
      "4" => "Return unused stock."
    }
  }
  @translation %{
    source: "Open the help center for %{ticket}. Send an update to %{name}.",
    candidate: "Abra el centro de ayuda para %{ticket}. Envie una nota a %{name}.",
    glossary: %{"help center" => "centro de ayuda"}
  }
  @incorrect Map.put(
               @translation,
               :candidate,
               "Abra la oficina para %{ticket}. Envie una nota a %{owner}."
             )

  @impl true
  def definition do
    %{
      id: "text-change-review",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.text_change_review.agreement")
      },
      summary: "Compare agreement sections and check translation terms and placeholders.",
      packages: ~w(jido),
      fixture: "Synthetic agreement and translation fixtures with scripted evidence review"
    }
  end

  @impl true
  def steps do
    [
      {"Compare the agreement sections", &prove_agreement/1},
      {"Check terminology and placeholders", &prove_translation/1}
    ]
  end

  defp call(signal) do
    Agent.with_fixture(fn agent ->
      case Jido.AgentServer.call(agent, signal) do
        {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end)
  end

  defp prove_agreement(state) do
    with {:ok, %{changes: changes}} <- call(Agent.agreement_signal!(@agreement)),
         {:ok, review} <-
           ScriptedReview.run(
             "Check all three section edits and verify the unchanged section stays out.",
             changes,
             "The report has one added, one removed, and one modified section."
           ) do
      {:ok, state,
       [{"Agreement changes", Enum.join(changes, "\n")}, {"Scripted model review", review}]}
    end
  end

  defp prove_translation(state) do
    with {:ok, %{issues: []}} <- call(Agent.translation_signal!(@translation)),
         {:ok, %{issues: issues}} <- call(Agent.translation_signal!(@incorrect)),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the glossary phrase and both mismatched placeholders.",
             issues,
             "The checker flags the glossary and placeholder errors."
           ) do
      {:ok, state,
       [
         {"Corrected translation", "Passed"},
         {"Translation findings", Enum.join(issues, "\n")},
         {"Scripted model review", review}
       ]}
    else
      other -> {:error, {:unexpected_translation_check, other}}
    end
  end
end
