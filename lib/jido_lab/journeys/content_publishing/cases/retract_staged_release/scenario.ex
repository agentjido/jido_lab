defmodule Jido.Lab.Journeys.ContentPublishing.RetractStagedRelease do
  alias Jido.{AgentServer, Loom}
  alias Jido.Lab.{ApprovalPanel, Runtime, SQLite}
  alias Jido.Lab.Journeys.ContentPublishing.{Agent, ProviderFixture, Publishing, Release}
  alias Jido.Lab.Scenario.Step
  alias Jido.Realm.Host

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../publishing.ex",
      "../../playbook.ex",
      "../../release.ex",
      "../../provider_fixture.ex",
      "../../../../approval_panel.ex"
    ],
    definition: %{
      id: "retract-staged-release",
      summary: "Recheck an approved source and recover its retraction after a lost Chat reply.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido ash_jido jido_praxis jido_realm jido_chat jido_connect jidoka_ui),
      fixture: "Fixture release feed and Telegram, local Realm, and SQLite",
      fields: [
        %{
          id: "source",
          label: "Source after approval",
          default: "revoke",
          choices: ["revoke", "retain"]
        }
      ],
      trace: true,
      inference: :fixture
    }

  @finalize "content.release.finalize"
  @approve "content.release.approve"
  @stage "content.release.stage"

  @impl true
  def setup(%{"source" => mode}) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-release-" <> id)
    database = Path.join(root, "release.sqlite")
    state = %{id: id, mode: mode, root: root, database: database}

    with :ok <- File.mkdir(root),
         {:ok, realm} <- Host.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: root]) do
      setup_services(Map.put(state, :realm, realm))
    else
      {:error, _} = error ->
        close(state)
        error
    end
  end

  defp setup_services(state) do
    with {:ok, _repo} <- Release.start(state.id, state.database),
         {:ok, journal} <- ProviderFixture.start(state.id),
         {:ok, agent} <- start_agent(state.id) do
      services = Map.put(ProviderFixture.bindings(state.id, journal), :realm, state.realm)
      {:ok, Map.merge(state, %{agent: agent, journal: journal, services: services})}
    else
      {:error, _} = error ->
        close(state)
        error
    end
  end

  defp start_agent(id), do: Runtime.start_agent(Agent, id: id, state: %{release_id: id})

  @impl true
  def close(state) do
    Runtime.stop_agent(state.id)
    if repo = GenServer.whereis(SQLite.name(state.id)), do: Supervisor.stop(repo)
    if journal = GenServer.whereis(ProviderFixture.name(state.id)), do: Elixir.Agent.stop(journal)
    if state[:realm], do: Host.close(state.realm)
    File.rm_rf(state.root)
    :ok
  end

  @impl true
  def steps do
    [
      %Step{
        label: "Stage the release manifest",
        signal: {@stage, %{}},
        call_options: &options/1,
        observe: &staged/2
      },
      %Step{
        label: "Replay the stage signal",
        signal: {@stage, %{}},
        call_options: &options/1,
        observe: &stage_replayed/2
      },
      %Step{
        label: "Approve the digest and send the first announcement",
        signal: {@approve, & &1.approval},
        call_options: &options/1,
        observe: &approved/2
      },
      %Step{
        label: "Reject a different release source",
        signal: {@finalize, %{}},
        call_options: &foreign_source_options/1,
        observe: fn _, _ -> {:error, :different_source_accepted} end,
        observe_error: &source_refused/2
      },
      {"Apply the source update", &update_source/1},
      %Step{
        label: "Reject changed destinations after approval",
        signal: {@finalize, %{}},
        call_options:
          &options(%{&1 | services: %{&1.services | first_room: "99", second_room: "100"}}),
        observe: fn _, _ -> {:error, :changed_destinations_accepted} end,
        observe_error: &destination_refused/2
      },
      %Step{
        label: "Check the source before the second announcement",
        signal: {@finalize, %{}},
        call_options: &options/1,
        observe: &published/2,
        observe_error: &lost_reply/2
      },
      {"Restart the release runner", &restart/1},
      %Step{
        label: "Recover and verify the publication",
        signal: {@finalize, %{}},
        call_options: &options/1,
        observe: &verified/2
      },
      %Step{
        label: "Replay the final publication signal",
        signal: {@finalize, %{}},
        call_options: &options/1,
        observe: &verified/2
      }
    ]
  end

  defp options(state),
    do: [
      context: %{
        release_services: state.services,
        jido_ai_inference_client: __MODULE__.DraftFixture
      }
    ]

  defp foreign_source_options(state) do
    options(put_in(state.services.source.repo, "other/releases"))
  end

  defp staged(state, %{run_id: run, digest: digest, source_digest: source, model_request: request}) do
    with {:ok, manifest} <- Host.read(state.realm, "/manifest.txt"),
         ^digest <- Publishing.digest(manifest),
         %{body: body} <- ProviderFixture.snapshot(state.journal),
         ^source <- Publishing.digest("Release #{state.services.source.tag}\n\n#{body}"),
         true <- digest != source and is_binary(request),
         {:ok,
          %{
            digest: ^digest,
            approved_digest: nil,
            run_id: ^run,
            source_digest: ^source,
            model_request: ^request
          }} <- saved(state),
         {:ok, %{status: :waiting, event_log: events}} <- snapshot(state, run),
         %{agent_address: owner} <- AgentServer.snapshot(state.agent),
         {:ok, approval} <-
           ApprovalPanel.signal(owner, %{
             id: "release-manifest",
             event: @approve,
             label: "Approve release manifest",
             revision: 1,
             input: %{"digest" => digest}
           }) do
      {:ok,
       Map.merge(state, %{run_id: run, digest: digest, approval: approval, stage_events: events}),
       [
         {"Manifest digest", digest},
         {"Source digest", source},
         {"Model request", request},
         {"Loom run", run}
       ]}
    else
      result -> {:error, {:release_not_staged, result}}
    end
  end

  defp stage_replayed(state, %{run_id: run, digest: digest})
       when run == state.run_id and digest == state.digest do
    with %{sources: ["lab/releases"], sends: []} <- ProviderFixture.snapshot(state.journal),
         {:ok, %{wait_points: [%{status: :open}], event_log: log}} <- snapshot(state, run),
         true <- log == state.stage_events do
      {:ok, state, [{"Original Loom run", run}, {"Source reads", 1}]}
    else
      result -> {:error, {:stage_replay_changed_state, result}}
    end
  end

  defp stage_replayed(_state, result), do: {:error, {:stage_replay_changed_run, result}}

  defp approved(state, %{first_message: message, second_message: nil, digest: digest})
       when digest == state.digest do
    with {:ok, %{first_message: ^message, approved_digest: ^digest}} <- saved(state),
         {:ok, %{status: :waiting, wait_points: waits}} <- snapshot(state, state.run_id),
         true <- Enum.any?(waits, &(&1.kind == :external_signal and &1.status == :open)),
         %{sends: [%{room: "42", id: ^message, text: text}], deletes: []} <-
           ProviderFixture.snapshot(state.journal),
         ^digest <- Publishing.digest(text) do
      {:ok, Map.put(state, :first, message),
       [{"Approved digest", digest}, {"First message", message}, {"Second announcements", 0}]}
    else
      result -> {:error, {:approval_did_not_stage_release, result}}
    end
  end

  defp update_source(%{mode: "revoke"} = state) do
    :ok = ProviderFixture.revoke(state.journal)
    {:ok, state, [{"Source", "Revoked"}]}
  end

  defp update_source(state), do: {:ok, state, [{"Source", "Valid"}]}

  defp source_refused(state, %{details: %{reason: :release_source_changed}}) do
    with %{sends: [%{room: "42"}], deletes: [], sources: ["lab/releases", "lab/releases"]} <-
           ProviderFixture.snapshot(state.journal),
         {:ok, %{status: :waiting}} <- snapshot(state, state.run_id) do
      {:ok, state, [{"Changed source", "Rejected"}, {"Provider sends", 1}]}
    end
  end

  defp source_refused(_state, error), do: {:error, error}

  defp destination_refused(state, %{details: %{reason: :release_destinations_changed}}) do
    with %{sends: [%{room: "42"}], deletes: []} <- ProviderFixture.snapshot(state.journal),
         {:ok, %{first_room: "42", second_room: "84"}} <- saved(state),
         {:ok, %{status: :waiting}} <- snapshot(state, state.run_id) do
      {:ok, state, [{"Provider sends", 1}, {"Provider delete calls", 0}]}
    end
  end

  defp published(%{mode: "retain"} = state, reply), do: verified(state, reply)
  defp published(_state, _reply), do: {:error, :expected_lost_deletion_reply}

  defp lost_reply(%{mode: "revoke", first: message} = state, error) do
    key = %{room: "42", id: message}

    with %{details: %{reason: :deletion_unconfirmed}} <- error,
         %{sends: [_], deletes: [^key], removed: [^key]} <-
           ProviderFixture.snapshot(state.journal),
         {:ok, %{deleted: false, second_message: nil}} <- saved(state) do
      {:ok, state,
       [{"First message", message}, {"Provider deletions", 1}, {"Saved receipt", "Pending"}]}
    else
      result -> {:error, {:unexpected_retraction_result, result}}
    end
  end

  defp lost_reply(_state, error), do: {:error, error}

  defp restart(state) do
    %{agent_activation_id: old} = AgentServer.snapshot(state.agent)
    repo = GenServer.whereis(SQLite.name(state.id))

    with :ok <- Runtime.stop_agent(state.agent),
         :ok <- Supervisor.stop(repo),
         {:ok, _repo} <- Release.start(state.id, state.database),
         {:ok, %{first_message: message}} when message == state.first <- saved(state),
         {:ok, agent} <- start_agent(state.id),
         %{agent_activation_id: new} when new != old <- AgentServer.snapshot(agent) do
      {:ok, %{state | agent: agent},
       [{"Restored original message", message}, {"New activation", new}]}
    else
      result -> {:error, {:release_restart_failed, result}}
    end
  end

  defp verified(%{mode: "revoke", first: first} = state, %{deleted: true, second_message: nil}) do
    key = %{room: "42", id: first}

    with %{sends: [_], deletes: [^key, ^key], removed: [^key]} <-
           ProviderFixture.snapshot(state.journal),
         {:ok, %{deleted: true, first_message: ^first, second_message: nil}} <- saved(state),
         {:ok, %{status: :cancelled, event_log: events}} <- snapshot(state, state.run_id),
         [%{type: :run_cancelled}] <- Enum.filter(events, &(&1.type == :run_cancelled)) do
      result(state, 0, 1)
    else
      observation -> {:error, {:unexpected_retraction, observation}}
    end
  end

  defp verified(%{mode: "retain", first: first} = state, %{deleted: false, second_message: second})
       when is_binary(second) do
    digest = state.digest

    with %{
           sends: [
             %{room: "42", id: ^first, text: manifest},
             %{room: "84", id: ^second, text: manifest}
           ],
           deletes: [],
           removed: []
         } <- ProviderFixture.snapshot(state.journal),
         {:ok, %{second_message: ^second, approved_digest: ^digest}} <- saved(state),
         {:ok, %{status: :succeeded, projected_state: %{published_digest: ^digest}}} <-
           snapshot(state, state.run_id) do
      result(state, 1, 0)
    else
      observation -> {:error, {:unexpected_publication, observation}}
    end
  end

  defp verified(_state, reply), do: {:error, {:unexpected_release_outcome, reply}}

  defp result(state, second, removed) do
    {:ok, state,
     [
       {"Manifest digest", state.digest},
       {"Loom run", state.run_id},
       {"Original message", state.first},
       {"First announcements", 1},
       {"Second announcements", second},
       {"Messages deleted", removed}
     ]}
  end

  defp saved(state), do: SQLite.in_run(state.id, fn -> Ash.get(Release, state.id) end)

  defmodule DraftFixture do
    use Jido.Lab.Inference.Fixture

    def reply(%{content: [%{text: input}]}) do
      %{"source" => source, "source_digest" => digest} = Jason.decode!(input)
      {:object, %{"source_digest" => digest, "announcement" => "Release notes\n\n" <> source}}
    end
  end

  defp snapshot(state, run),
    do: SQLite.in_run(state.id, fn -> Loom.Storage.get_snapshot(:run, run) end)
end
