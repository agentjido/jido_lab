defmodule Jido.Lab.Journeys.CodingAgent.ReviewFeedback do
  @moduledoc "Admits a scoped change only for a comment on the current candidate commit."

  alias Jido.Joi
  alias Jido.Realm

  use Jido.Action,
    name: "apply_commit_review_feedback",
    schema:
      Joi.object(%{
        action: Joi.string(),
        repo: Joi.string(),
        pull_request_number: Joi.integer(),
        comment_id: Joi.integer(),
        comment:
          Joi.map(%{
            commit_id: Joi.string() |> Joi.min(1),
            path: Joi.string() |> Joi.min(1),
            body: Joi.string()
          })
      })

  @impl true
  def run(
        %{action: "created", repo: repo, pull_request_number: number, comment: comment} = input,
        %{review_candidate: %{repo: repo, pull_request_number: number} = candidate} = context
      ) do
    case comment do
      %{commit_id: commit} when commit != candidate.commit ->
        {:ok, %{status: :stale, comment_id: input.comment_id, commit: commit}}

      %{commit_id: commit, path: path, body: body}
      when path == candidate.path and body == candidate.feedback ->
        edit = {candidate.revision, candidate.old_text, candidate.new_text}

        with {:ok, %{revision: revision}} <- Realm.file(context, :work, :replace_text, path, edit) do
          {:ok,
           %{status: :applied, comment_id: input.comment_id, commit: commit, revision: revision}}
        end

      _comment ->
        {:error, :unexpected_review_feedback}
    end
  end

  def run(_input, _context), do: {:error, :unexpected_review_feedback}
end
