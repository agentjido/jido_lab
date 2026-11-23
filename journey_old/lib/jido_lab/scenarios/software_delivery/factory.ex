defmodule Jido.Lab.Journeys.SoftwareDelivery.Factory do
  alias Jido.{Chat, Connect}
  alias Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.{Checkout, Fixture, Job}

  def decide(id, %{"id" => id, "base" => base, "decision" => decision}) do
    with {:ok, %{base: ^base, status: :pending} = job} <- Ash.get(Job, id) do
      case decision do
        "approve" ->
          with {:ok, %{result: %{status: :approved}}} <-
                 Jido.Exec.run(Job.Jido.Approve, %{id: id}, %{}, max_attempts: 1) do
            {:ok, %{status: :approved}}
          end

        "reject" ->
          with {:ok, job} <- Ash.update(job, %{}, action: :reject_plan),
               do: {:ok, %{status: job.status}}
      end
    end
  end

  def command(id, %{operation: :triage, base: base}, _context) do
    case Ash.get(Job, id, not_found_error?: false) do
      {:ok, nil} ->
        with {:ok, %{issues: [%{number: number}]}} <-
               Connect.invoke(
                 Connect.GitHub,
                 "github.issue.list",
                 %{repo: "example/lab", state: "open"},
                 Fixture.github(id)
               ),
             {:ok, _} <- Ash.create(Job, %{id: id, issue_id: number, base: base}, action: :issue) do
          {:ok, %{id: id, issue_id: number, duplicate: false}}
        end

      {:ok, %{issue_id: number}} ->
        {:ok, %{id: id, issue_id: number, duplicate: true}}

      {:error, _} = error ->
        error
    end
  end

  def command(id, %{operation: :stage, prompt: prompt}, %{worktree: root, executable: executable}) do
    with {:ok, %{status: status} = job} when status in [:approved, :revision_requested] <-
           Ash.get(Job, id),
         {:ok, candidate} <- Checkout.implement(root, executable, job, prompt),
         {:ok, _} <- Ash.update(job, %{candidate: candidate}, action: :stage) do
      {:ok, %{candidate: candidate}}
    else
      {:ok, %Job{}} -> {:error, :plan_required}
      {:error, _} = error -> error
    end
  end

  def command(id, %{operation: :review}, %{worktree: root}) do
    with {:ok, %{status: :staged} = job} <- Ash.get(Job, id),
         {:ok, verdict} <- Checkout.grade(root, job),
         action = if(verdict.accepted, do: :accept_patch, else: :reject_patch),
         {:ok, _} <- Ash.update(job, %{}, action: action) do
      {:ok, verdict}
    end
  end

  def command(id, %{operation: :publish}, %{worktree: root}) do
    case Ash.get(Job, id) do
      {:ok, %{status: :published, draft_pr: number}} -> {:ok, %{number: number, replay: true}}
      {:ok, %{status: :reviewed} = job} -> publish(root, job)
      {:ok, _job} -> {:error, :review_required}
      {:error, _} = error -> error
    end
  end

  defp publish(root, job) do
    with {:ok, head} <- Checkout.current_head(root),
         true <- head == job.reviewed and head == job.test_commit,
         {:ok, pr} <-
           Connect.invoke(
             Connect.GitHub,
             "github.pull_request.create",
             %{
               repo: "example/lab",
               head: Checkout.branch(),
               base: "main",
               title: "Add setup instructions",
               draft: true,
               body: """
               Approved plan: Add setup instructions for issue ##{job.issue_id}.
               Base commit: #{job.base}
               Reviewed commit: #{job.reviewed}
               Tested commit: #{job.test_commit}
               Setup instructions present.
               """
             },
             Fixture.github(job.id)
           ),
         {:ok, _} <- Ash.update(job, %{draft_pr: pr.number}, action: :publish),
         {:ok, _} <-
           Chat.send_text(
             Fixture.slack(job.id),
             "C1",
             "Draft PR ##{pr.number} for #{head} (#{pr.url})",
             thread_id: "1700000000.000001"
           ) do
      {:ok, %{number: pr.number, replay: false}}
    else
      false -> {:error, :reviewed_head_changed}
      {:error, _} = error -> error
    end
  end
end
