defmodule Jido.Lab.Journeys.SoftwareDelivery.LostPublicationReply do
  alias Jido.{AgentServer, Chat, Loom}
  alias Jido.Lab.{ApprovalPanel, GitFixture, Runtime}
  alias Jido.Lab.Chat.Telegram.Fixture, as: Telegram

  alias Jido.Lab.Journeys.SoftwareDelivery.{
    Agent,
    Job,
    ProviderFixture,
    Storage,
    WorkerFixture
  }

  alias Jido.Lab.Scenario.Step

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../factory.ex",
      "../../candidate.ex",
      "../../../../approval_panel.ex",
      "../../playbook.ex",
      "../../storage.ex",
      "../../provider_fixture.ex"
    ],
    definition: %{
      id: "lost-publication-reply",
      primary_agent: %{module: Agent, file: "agent.ex"},
      summary: "Recover the checked draft across a restart when the provider reply is lost.",
      packages:
        ~w(jido ash_jido jido_chat jido_connect jido_harness jido_realm jidoka_ui jido_praxis),
      fixture: "Telegram and GitHub fixtures, local ACP worker, Git checkout, and SQLite",
      fields: [
        %{
          id: "failure",
          label: "First publication failure",
          default: "after-create",
          choices: ["after-create", "before-create"]
        }
      ],
      trace: true,
      inference: :fixture
    }

  @approved "factory.candidate.approve"
  @publish "factory.draft.publish"

  @impl true
  def setup(%{"failure" => failure}) do
    with {:ok, checkout, base} <- GitFixture.start(%{"README.md" => "# Project\n"}) do
      id = Jido.Id.uuid7()
      message_id = System.unique_integer([:positive, :monotonic])
      path = Path.join(checkout, ".git")
      database = Path.join(path, "factory.sqlite")

      state = %{
        id: id,
        checkout: checkout,
        database: database,
        message_id: message_id,
        failure: failure,
        agent: nil
      }

      with {:ok, worker} <- WorkerFixture.start(checkout),
           {:ok, _repo} <- Storage.start(id, database),
           {:ok, journal} <- ProviderFixture.start(message_id, failure),
           {:ok, agent} <- start_agent(id),
           chat = chat_client(agent),
           update =
             Telegram.update(message_id, 42, "Please add setup instructions.", type: "private"),
           {:ok, %{signals: [issue]}} <- Chat.normalize(chat, update) do
        services = %{
          checkout: checkout,
          base: base,
          worker: worker,
          github: ProviderFixture.github(journal, checkout),
          chat: chat,
          inference_client: __MODULE__.DraftFixture
        }

        {:ok,
         Map.merge(state, %{agent: agent, journal: journal, services: services, issue: issue})}
      else
        result ->
          close(state)
          {:error, {:factory_setup_failed, result}}
      end
    end
  end

  @impl true
  def steps do
    [
      {"Admit the issue from Telegram", &intake(&1, false)},
      %Step{
        label: "Prepare and check the candidate",
        signal:
          {"factory.candidate.prepare", %{instruction: "Add setup instructions to README.md"}},
        call_options: &service_options/1,
        observe: &prepared/2
      },
      %Step{
        label: "Approve the checked commit from the UI",
        signal: {@approved, & &1.approval},
        observe: &approved(&1, &2, false)
      },
      %Step{
        label: "Lose the first publication reply",
        signal: {@publish, %{}},
        call_options: &service_options/1,
        observe: fn _state, _reply -> {:error, :expected_publication_failure} end,
        observe_error: &publication_error/2
      },
      {"Restart the runner and reopen SQLite", &restart/1},
      {"Replay the original Telegram issue", &intake(&1, true)},
      %Step{
        label: "Replay the original UI approval",
        signal: {@approved, & &1.approval},
        observe: &approved(&1, &2, true)
      },
      %Step{
        label: "Recover and publish the checked draft",
        signal: {@publish, %{}},
        call_options: &service_options/1,
        observe: &recovered/2
      },
      %Step{
        label: "Replay publication",
        signal: {@publish, %{}},
        call_options: &service_options/1,
        observe: &published_once/2
      }
    ]
  end

  @impl true
  def close(state) do
    Runtime.stop_agent(state.id)

    if repo = GenServer.whereis(Storage.name(state.id)), do: Supervisor.stop(repo)

    case :global.whereis_name({ProviderFixture, state.message_id}) do
      :undefined -> :ok
      journal -> Elixir.Agent.stop(journal)
    end

    GitFixture.close(state.checkout)
    :ok
  end

  defp start_agent(id), do: Runtime.start_agent(Agent, id: id, state: %{job_id: id})

  defp chat_client(agent) do
    %{client: client} = Enum.find(Chat.Plugin.connections(agent), &(&1.name == :issues))
    client
  end

  defp service_options(state), do: [context: %{factory_services: state.services}, timeout: 25_000]

  defp intake(state, duplicate?) do
    with {:ok, %{id: id, run_id: run, duplicate: ^duplicate?}} <-
           Chat.Plugin.ingest(state.agent, :issues, state.issue) |> Runtime.reply(),
         {:ok, %{id: ^id, run_id: ^run}, 1} <- saved(state) do
      {:ok, Map.put(state, :run_id, run),
       [
         {"Input signal", state.issue.type},
         {"Job ID", id},
         {"Loom run", run},
         {"Duplicate delivery", duplicate?}
       ]}
    else
      result -> {:error, {:unexpected_intake, result}}
    end
  end

  defp prepared(state, %{
         candidate: commit,
         check_id: check,
         review_id: review,
         harness_run: worker,
         harness_completion: cursor,
         draft_title: title,
         draft_request: request
       }) do
    with {:ok,
          %{
            candidate: ^commit,
            check_id: ^check,
            review_id: ^review,
            harness_run: ^worker,
            draft_title: ^title,
            draft_request: ^request
          } = job, 1} <-
           saved(state),
         {:ok, ^commit} <- GitFixture.resolve(state.checkout, "candidate"),
         {:ok, %{status: :waiting}} <- loom_snapshot(state),
         %{agent_address: owner} <- AgentServer.snapshot(state.agent),
         {:ok, signal} <-
           ApprovalPanel.signal(owner, %{
             id: "factory-candidate",
             event: @approved,
             label: "Approve " <> commit,
             revision: 1,
             input: %{"job" => job.id, "commit" => commit}
           }) do
      {:ok,
       Map.merge(state, %{
         approval: signal,
         commit: commit,
         harness_run: worker,
         draft_title: title,
         draft_request: request
       }),
       [
         {"Candidate commit", commit},
         {"Harness run", worker},
         {"Harness completion cursor", cursor},
         {"Check ID", check},
         {"Review ID", review},
         {"Draft title", title},
         {"Draft model request", request},
         {"Loom status", "waiting for approval"}
       ]}
    else
      result -> {:error, {:unexpected_candidate, result}}
    end
  end

  defp approved(state, %{commit: commit, run_id: run, duplicate: duplicate}, duplicate)
       when commit == state.commit and run == state.run_id do
    with {:ok, %{approved_commit: ^commit}, 1} <- saved(state),
         {:ok, %{status: :succeeded, projected_state: %{accepted_commit: ^commit}} = loom} <-
           loom_snapshot(state),
         [%{type: :wait_resolved}] <- Enum.filter(loom.event_log, &(&1.type == :wait_resolved)) do
      {:ok, state,
       [{"Approved commit", commit}, {"Loom run", run}, {"Duplicate approval", duplicate}]}
    else
      result -> {:error, {:approval_not_committed_once, result}}
    end
  end

  defp publication_error(state, error) do
    expected = if state.failure == "after-create", do: 1, else: 0

    with %{creates: 1, reads: 1, drafts: drafts, replies: []} when length(drafts) == expected <-
           ProviderFixture.snapshot(state.journal),
         {:ok, %{draft: nil, chat_receipt: nil}, 1} <- saved(state) do
      {:ok, state, [{"Provider drafts", expected}, {"Saved draft", "No receipt"}]}
    else
      result -> {:error, {:expected_lost_reply, error, result}}
    end
  end

  defp restart(state) do
    %{agent_activation_id: old} = AgentServer.snapshot(state.agent)
    repo = GenServer.whereis(Storage.name(state.id))

    with :ok <- Runtime.stop_agent(state.agent),
         :ok <- Supervisor.stop(repo),
         {:ok, new_repo} when new_repo != repo <- Storage.start(state.id, state.database),
         {:ok, %{run_id: run, harness_run: harness}, 1}
         when run == state.run_id and harness == state.harness_run <- saved(state),
         {:ok, %{status: :succeeded}} <- loom_snapshot(state),
         {:ok, agent} <- start_agent(state.id) do
      %{agent_activation_id: new} = AgentServer.snapshot(agent)

      if new != old do
        services = %{state.services | chat: chat_client(agent)}

        {:ok, %{state | agent: agent, services: services},
         [
           {"Stopped activation", old},
           {"New activation", new},
           {"Restored Loom run", run},
           {"Restored Harness run", harness}
         ]}
      else
        Runtime.stop_agent(agent)
        {:error, :activation_did_not_change}
      end
    else
      result -> {:error, {:factory_restart_failed, result}}
    end
  end

  defp recovered(state, %{number: number, commit: commit, disposition: disposition})
       when commit == state.commit do
    verify_publication(state, number, disposition)
  end

  defp published_once(state, %{number: number, disposition: :already_published}) do
    verify_publication(state, number, :already_published)
  end

  defp verify_publication(state, number, disposition) do
    creates = if state.failure == "after-create", do: 1, else: 2
    expected = if state.failure == "after-create", do: :reconciled, else: :created
    reads = if state.failure == "after-create", do: 2, else: 3
    commit = state.commit
    title = state.draft_title
    request = state.draft_request

    with true <- disposition in [expected, :already_published],
         {:ok,
          %{
            draft: ^number,
            approved_commit: ^commit,
            chat_receipt: receipt,
            draft_title: ^title,
            draft_request: ^request
          } = job, 1}
         when is_binary(receipt) <- saved(state),
         %{
           creates: ^creates,
           reads: ^reads,
           drafts: [draft],
           replies: [reply],
           attempts: attempts
         } <-
           ProviderFixture.snapshot(state.journal),
         [_] <- Enum.uniq(attempts),
         %{
           "number" => ^number,
           "draft" => true,
           "title" => ^title,
           "body" => body,
           "head" => %{"sha" => ^commit},
           "base" => %{"ref" => "main"}
         } <- draft,
         true <- recorded?(job, commit, body),
         true <- same_conversation?(job, number, reply) do
      {:ok, state,
       [
         {"Job ID", job.id},
         {"Loom run", job.run_id},
         {"Draft head commit", commit},
         {"Draft title", title},
         {"Draft model request", request},
         {"Draft number", number},
         {"Draft disposition", Atom.to_string(disposition)},
         {"Create requests", creates},
         {"Draft count", 1},
         {"Chat replies", 1},
         {"Telegram message ID", receipt}
       ]}
    else
      result -> {:error, {:publication_evidence_mismatch, result}}
    end
  end

  defmodule DraftFixture do
    use Jido.Lab.Inference.Fixture

    def reply(%{content: [%{text: input}]}) do
      %{"candidate" => commit, "check_id" => check, "review_id" => review} = Jason.decode!(input)
      true = check == "readme-check:" <> commit and review == "readme-review:" <> commit
      {:object, %{"commit" => commit, "title" => "Document project setup"}}
    end
  end

  defp recorded?(job, commit, body) do
    Enum.all?(
      [
        "Factory job #{job.id}",
        "Approved #{commit}",
        "Check #{job.check_id}",
        "Review #{job.review_id}"
      ],
      &String.contains?(body, &1)
    )
  end

  defp same_conversation?(job, number, reply) do
    reply["chat_id"] == job.room_id and
      get_in(reply, ["reply_parameters", "message_id"]) == job.message_id and
      String.contains?(reply["text"], "Draft PR ##{number}")
  end

  defp saved(state) do
    Storage.in_run(state.id, fn ->
      with {:ok, job} <- Ash.get(Job, state.id),
           {:ok, count} <- Ash.count(Job) do
        {:ok, job, count}
      end
    end)
  end

  defp loom_snapshot(state) do
    Storage.in_run(state.id, fn -> Loom.Storage.get_snapshot(:run, state.run_id) end)
  end
end
