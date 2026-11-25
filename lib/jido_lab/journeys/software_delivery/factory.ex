defmodule Jido.Lab.Journeys.SoftwareDelivery.Factory do
  @moduledoc "Keeps the checked commit, approval, and provider receipt together across activations."

  alias Jido.{Chat, Connect, Signal}
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.Lab.GitFixture
  alias Jido.Lab.Journeys.SoftwareDelivery.{Candidate, Job, Playbook, Storage}
  alias Jido.Lab.SQLite.Repo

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

  def pending_job(id) do
    Storage.in_run(id, fn ->
      case Ash.get(Job, id) do
        {:ok, %{candidate: nil} = job} -> {:ok, Map.take(job, [:id, :run_id])}
        {:ok, %Job{}} -> {:error, :candidate_already_prepared}
        {:error, _} = error -> error
      end
    end)
  end

  def record_candidate(%{id: id, run_id: run_id}, result, context) do
    with {:ok, draft} <- prepare_draft(result, context) do
      save_candidate(id, run_id, Map.merge(result, draft))
    end
  end

  defp prepare_draft(candidate, context) do
    commit = candidate.candidate

    params = %{
      input: Jason.encode!(Map.take(candidate, [:candidate, :check_id, :review_id])),
      instructions: "Return the checked candidate commit and a short title for its draft PR.",
      output_schema: %{
        "type" => "object",
        "properties" => %{"commit" => %{"type" => "string"}, "title" => %{"type" => "string"}},
        "required" => ["commit", "title"],
        "additionalProperties" => false
      },
      tool_policy: %{requirement: :disabled},
      limits: %{model_calls: 1, retries: 0}
    }

    context =
      Map.put(context, :jido_ai_inference_client, context.factory_services.inference_client)

    case Jido.Exec.run(ReAct, params, context) do
      {:ok,
       %{
         response: %{
           status: :completed,
           output: %{"commit" => ^commit, "title" => title},
           request_id: request
         }
       }}
      when byte_size(title) in 1..100 ->
        {:ok, %{draft_title: title, draft_request: request}}

      {:ok, _} ->
        {:error, :draft_proposal_does_not_match_candidate}

      {:error, _} = error ->
        error
    end
  end

  defp save_candidate(id, run_id, result) do
    Storage.in_run(id, fn ->
      Repo.transact(fn ->
        with {:ok, %{candidate: nil, run_id: ^run_id} = job} <- Ash.get(Job, id),
             {:ok, _run} <- Playbook.start(run_id, result.candidate),
             {:ok, _job} <-
               Ash.update(
                 job,
                 Map.take(result, [
                   :candidate,
                   :check_id,
                   :review_id,
                   :harness_run,
                   :draft_title,
                   :draft_request
                 ]),
                 action: :record_candidate
               ) do
          {:ok, result}
        else
          {:ok, %Job{}} -> {:error, :candidate_already_prepared}
          {:error, _} = error -> error
        end
      end)
    end)
  end

  def approve(id, %{"job" => id, "commit" => commit}) when is_binary(commit) do
    Storage.in_run(id, fn ->
      Repo.transact(fn ->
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

  @saved_result [
    :id,
    :artifact,
    :base,
    :harness_session,
    :harness_edit_turn,
    :harness_review_turn
  ]

  def stage_saved(id, delivery, services, instruction) do
    Storage.in_run(id, fn ->
      case Ash.get(Job, id, not_found_error?: false) do
        {:ok, nil} ->
          with {:ok, saved} <- Candidate.stage(services, instruction),
               {:ok, job} <-
                 Ash.create(Job, Map.merge(saved, %{id: id, delivery_id: delivery, run_id: id}),
                   action: :save_worker_result
                 ) do
            {:ok, Map.take(job, @saved_result)}
          end

        {:ok, %{delivery_id: ^delivery, artifact: artifact} = job} when is_binary(artifact) ->
          {:ok, Map.take(job, @saved_result)}

        {:ok, _job} ->
          {:error, :job_already_started}

        error ->
          error
      end
    end)
  end

  def accept_saved(id, digest, services, context) do
    Storage.in_run(id, fn ->
      with {:ok, %{artifact: ^digest, base: base} = job} <- Ash.get(Job, id),
           {:ok, result} <- Candidate.accept(services, base, digest, context),
           {:ok, _} <-
             Ash.update(
               job,
               Map.put(Map.delete(result, :recovery_review), :approved_commit, result.candidate),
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
         {:ok, %Signal{data: %{"result" => %{"id" => message_id}}}} <-
           Chat.send_text(services.chat, job.room_id, "Draft PR ##{pr.number}: #{pr.url}",
             reply_to_id: job.message_id
           ),
         {:ok, _job} <-
           Ash.update(job, %{chat_receipt: message_id}, action: :record_chat_receipt) do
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
        [] ->
          {:ok, nil}

        [%{draft: true, title: title, head: %{sha: sha}} = pr]
        when sha == job.candidate and (title == job.draft_title or is_nil(job.draft_title)) ->
          {:ok, pr}

        _ ->
          {:error, :publication_head_conflict}
      end
    end
  end

  defp create(job, github) do
    input = %{
      repo: github.repo,
      head: github.head,
      base: "main",
      draft: true,
      title: job.draft_title || "Add setup instructions",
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
