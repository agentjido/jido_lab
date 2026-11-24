defmodule Jido.Lab.Journeys.SoftwareDelivery.Factory do
  @moduledoc "Keeps the checked commit, approval, and provider receipt together across activations."

  alias Jido.{Chat, Connect}
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.Lab.GitFixture
  alias Jido.Lab.Journeys.SoftwareDelivery.{Candidate, Job, Playbook, Storage}

  def intake(id, %{"item_id" => delivery, "room_id" => room, "message_id" => message}) do
    Storage.in_run(id, fn ->
      case Ash.get(Job, id, not_found_error?: false) do
        {:ok, nil} ->
          with {:ok, job} <-
                 Ash.create(Job, %{
                   id: id,
                   delivery_id: delivery,
                   room_id: room,
                   message_id: message,
                   run_id: Jido.Id.uuid7()
                 }) do
            {:ok, %{id: job.id, run_id: job.run_id, duplicate: false}}
          end

        {:ok, %{delivery_id: ^delivery, room_id: ^room, message_id: ^message} = job} ->
          {:ok, %{id: job.id, run_id: job.run_id, duplicate: true}}

        {:ok, _job} ->
          {:error, :job_already_has_issue}

        {:error, _} = error ->
          error
      end
    end)
  end

  def prepare(id, services, instruction) do
    Storage.in_run(id, fn ->
      with {:ok, %{candidate: nil} = job} <- Ash.get(Job, id),
           {:ok, result} <- Candidate.prepare(services, instruction),
           {:ok, _run} <- Playbook.start(job.run_id, result.candidate),
           {:ok, _job} <-
             Ash.update(job, Map.take(result, [:candidate, :check_id, :review_id]),
               action: :record_candidate
             ) do
        {:ok, result}
      else
        {:ok, %Job{}} -> {:error, :candidate_already_prepared}
        {:error, _} = error -> error
      end
    end)
  end

  def approve(id, %{"job" => id, "commit" => commit}) when is_binary(commit) do
    Storage.in_run(id, fn ->
      with {:ok, %{candidate: ^commit, check_id: check, review_id: review} = job}
           when is_binary(check) and is_binary(review) <- Ash.get(Job, id),
           {:ok, %{status: :succeeded} = run} <- Playbook.approve(job.run_id),
           %{accepted_commit: ^commit} <- Jido.Loom.snapshot(run).projected_state do
        record_approval(job, commit)
      else
        {:error, _} = error -> error
        _ -> {:error, :approval_does_not_match_checked_candidate}
      end
    end)
  end

  def approve(_id, _input), do: {:error, :invalid_approval}

  defp record_approval(%{approved_commit: commit} = job, commit) do
    {:ok, %{id: job.id, run_id: job.run_id, commit: commit, duplicate: true}}
  end

  defp record_approval(job, commit) do
    with {:ok, _job} <- Ash.update(job, %{approved_commit: commit}, action: :record_approval) do
      {:ok, %{id: job.id, run_id: job.run_id, commit: commit, duplicate: false}}
    end
  end

  def publish(id, services) do
    Storage.in_run(id, fn ->
      with {:ok, %{approved_commit: commit, candidate: commit} = job} when is_binary(commit) <-
             Ash.get(Job, id),
           {:ok, ^commit} <- GitFixture.resolve(services.checkout, "candidate") do
        publish_checked(job, services)
      else
        {:ok, %Job{}} -> {:error, :approval_required}
        {:ok, _head} -> {:error, :candidate_head_changed}
        {:error, _} = error -> error
      end
    end)
  end

  def stage_saved(id, delivery, services, instruction) do
    Storage.in_run(id, fn ->
      case Ash.get(Job, id, not_found_error?: false) do
        {:ok, nil} ->
          with {:ok, saved} <- Candidate.stage(services, instruction),
               {:ok, job} <-
                 Ash.create(Job, Map.merge(saved, %{id: id, delivery_id: delivery, run_id: id}),
                   action: :save_worker_result
                 ) do
            {:ok, Map.take(job, [:id, :artifact, :base, :harness_run])}
          end

        {:ok, %{delivery_id: ^delivery, artifact: artifact} = job} when is_binary(artifact) ->
          {:ok, Map.take(job, [:id, :artifact, :base, :harness_run])}

        {:ok, _job} ->
          {:error, :job_already_started}

        error ->
          error
      end
    end)
  end

  def accept_saved(id, digest, services) do
    Storage.in_run(id, fn ->
      with {:ok, %{artifact: ^digest, base: base} = job} <- Ash.get(Job, id),
           {:ok, result} <- Candidate.accept(services.checkout, base, digest),
           {:ok, _} <-
             Ash.update(job, Map.put(result, :approved_commit, result.candidate),
               action: :accept_worker_result
             ) do
        {:ok, result}
      else
        {:ok, _job} -> {:error, :saved_artifact_changed}
        error -> error
      end
    end)
  end

  def publish_saved(id, services) do
    Storage.in_run(id, fn ->
      with {:ok, %{artifact: artifact, candidate: commit, approved_commit: commit} = job}
           when is_binary(artifact) and is_binary(commit) <- Ash.get(Job, id),
           {:ok, ^commit} <- GitFixture.resolve(services.checkout, "candidate") do
        save_or_return_draft(job, services.github)
      else
        {:ok, %Job{}} -> {:error, :saved_candidate_not_accepted}
        {:ok, _head} -> {:error, :candidate_head_changed}
        error -> error
      end
    end)
  end

  defp save_or_return_draft(%{draft: number, candidate: commit}, _github)
       when is_integer(number),
       do: {:ok, %{number: number, commit: commit, disposition: :already_published}}

  defp save_or_return_draft(job, github) do
    with {:ok, pr, disposition} <- find_or_create(job, github),
         {:ok, _} <- Ash.update(job, %{draft: pr.number}, action: :record_draft) do
      {:ok, %{number: pr.number, commit: job.candidate, disposition: disposition}}
    end
  end

  defp publish_checked(%{draft: number, chat_receipt: receipt} = job, _services)
       when is_integer(number) and is_binary(receipt) do
    {:ok, %{number: number, commit: job.candidate, disposition: :already_published}}
  end

  defp publish_checked(job, services) do
    with {:ok, pr, disposition} <- find_or_create(job, services.github),
         {:ok, job} <- Ash.update(job, %{draft: pr.number}, action: :record_draft),
         {:ok, receipt} <-
           Chat.send_text(services.chat, job.room_id, "Draft PR ##{pr.number}: #{pr.url}",
             reply_to_id: job.message_id
           ),
         {:ok, _job} <-
           Ash.update(job, %{chat_receipt: receipt.id}, action: :record_chat_receipt) do
      {:ok, %{number: pr.number, commit: job.candidate, disposition: disposition}}
    end
  end

  defp find_or_create(job, github) do
    case find_draft(job, github) do
      {:ok, nil} -> create(job, github)
      {:ok, pr} -> {:ok, pr, :reconciled}
      {:error, _} = error -> error
    end
  end

  defp find_draft(job, %{repo: repo, head: head, owner: owner} = github) do
    query = %{repo: repo, state: "open", base: "main", head: owner <> ":" <> head}

    with {:ok, %{pull_requests: drafts}} <- invoke(github, "github.pull_request.list", query) do
      case drafts do
        [] -> {:ok, nil}
        [%{draft: true, head: %{sha: sha}} = pr] when sha == job.candidate -> {:ok, pr}
        _ -> {:error, :publication_head_conflict}
      end
    end
  end

  defp create(job, github) do
    input = %{
      repo: github.repo,
      head: github.head,
      base: "main",
      draft: true,
      title: "Add setup instructions",
      body:
        "Factory job #{job.id}\nApproved #{job.approved_commit}\nCheck #{job.check_id}\nReview #{job.review_id}"
    }

    with {:ok, %{number: number}} <- invoke(github, "github.pull_request.create", input),
         {:ok, %{number: ^number} = pr} <- find_draft(job, github) do
      {:ok, pr, :created}
    else
      {:ok, _pr} -> {:error, :publication_head_conflict}
      {:error, _} = error -> error
    end
  end

  defp invoke(github, action, params) do
    Transport.with_request_options(github.transport, fn ->
      Connect.invoke(Connect.GitHub, action, params, github.options)
    end)
  end
end
