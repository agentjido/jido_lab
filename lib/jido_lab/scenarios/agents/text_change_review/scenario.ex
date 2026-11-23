defmodule Jido.Lab.TextChangeReview do
  use Jido.Lab.Scenario

  alias Jido.Lab.{Runtime, ScriptedReview}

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

  defmodule Agent do
    use Jido.Agent, name: "lab_text_change_review"

    routes do
      signal_source("/lab/text-change-review")

      route "lab.text_change_review.agreement", as: :agreement do
        action input,
          schema:
            Jido.Joi.object(%{
              before: Jido.Joi.map(Jido.Joi.string(), Jido.Joi.string()),
              revised: Jido.Joi.map(Jido.Joi.string(), Jido.Joi.string())
            }) do
          Jido.Lab.TextChangeReview.compare(input)
        end

        state(:unchanged)
        reply("lab.text_change_review.compared", from: output())
      end

      route "lab.text_change_review.translation", as: :translation do
        action input,
          schema:
            Jido.Joi.object(%{
              source: Jido.Joi.string(),
              candidate: Jido.Joi.string(),
              glossary: Jido.Joi.map(Jido.Joi.string(), Jido.Joi.string())
            }) do
          Jido.Lab.TextChangeReview.check_translation(input)
        end

        state(:unchanged)
        reply("lab.text_change_review.translation_checked", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "text-change-review",
      primary_agent: %{
        module: Jido.Lab.TextChangeReview.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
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

  def compare(%{before: before, revised: revised}) do
    sections = Enum.sort(Enum.uniq(Map.keys(before) ++ Map.keys(revised)))

    changes =
      for id <- sections, before[id] != revised[id] do
        describe_change(id, before[id], revised[id])
      end

    {:ok, %{changes: changes}}
  end

  defp describe_change(id, nil, new), do: "Added #{id} | #{new}"
  defp describe_change(id, old, nil), do: "Removed #{id} | #{old}"
  defp describe_change(id, old, new), do: "Changed #{id} | #{old} → #{new}"

  def check_translation(%{source: source, candidate: candidate, glossary: glossary}) do
    expected = placeholders(source)
    actual = placeholders(candidate)

    missing_terms =
      for {from, to} <- Enum.sort(glossary),
          String.contains?(source, from),
          not String.contains?(candidate, to),
          do: "Missing term: #{to}"

    {:ok,
     %{
       issues:
         missing_terms ++
           Enum.map(expected -- actual, &"Missing placeholder: #{&1}") ++
           Enum.map(actual -- expected, &"Extra placeholder: #{&1}")
     }}
  end

  defp placeholders(text), do: Regex.scan(~r/%\{[a-z_]+\}/, text) |> List.flatten()

  defp call(signal) do
    Runtime.with_agent(Agent, fn agent ->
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
