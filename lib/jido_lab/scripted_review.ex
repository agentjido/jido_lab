defmodule Jido.Lab.ScriptedReview do
  @moduledoc "A local model-response fixture for reviewing deterministic proof evidence."

  alias ReqLLM.{Context, Response}

  def run(rubric, evidence, summary) do
    prompt = rubric <> "\nEvidence: " <> Jason.encode!(evidence)

    response = %Response{
      id: "lab-scripted-review",
      model: "scripted-review",
      context: Context.new([Context.user(prompt)]),
      finish_reason: :stop,
      message: Context.assistant(Jason.encode!(%{verdict: "pass", summary: summary}))
    }

    with {:ok, %{"verdict" => "pass", "summary" => summary}} <-
           Jason.decode(Response.text(response)) do
      {:ok, summary}
    end
  end
end
