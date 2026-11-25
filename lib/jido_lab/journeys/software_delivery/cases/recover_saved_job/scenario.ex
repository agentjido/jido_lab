defmodule Jido.Lab.Journeys.SoftwareDelivery.RecoverSavedJob do
  alias Jido.Lab.{GitFixture, Runtime}

  alias Jido.Lab.Journeys.SoftwareDelivery.{
    Agent,
    Candidate,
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
      "../../storage.ex",
      "../../worker_fixture.ex",
      "../../fixture_acp.exs",
      "../../provider_fixture.ex"
    ],
    definition: %{
      id: "recover-saved-coding-job",
      summary:
        "Restart after a Harness edit, reject a changed artifact, and publish the checked commit.",
      primary_agent: %{module: Agent, file: "agent.ex"},
      packages: ~w(jido jido_harness jido_realm ash_jido jido_connect),
      fixture: "Local ACP worker, scripted inference, Git checkout, SQLite, and GitHub fixture",
      fields: [],
      trace: true,
      inference: :fixture
    }

  @stage "factory.saved.stage"
  @accept "factory.saved.accept"
  @publish "factory.saved.publish"
  @before "# Project\n"
  @proposed @before <> "\nSetup instructions added.\n"

  @impl true
  def setup(_params) do
    with {:ok, checkout, base} <- GitFixture.start(%{"README.md" => @before}) do
      state = %{
        id: Jido.Id.uuid7(),
        base: base,
        checkout: checkout,
        database: Path.join([checkout, ".git", "factory.sqlite"])
      }

      start(state)
    end
  end

  defp start(state) do
    with {:ok, _} <- Storage.start(state.id, state.database),
         {:ok, journal} <- ProviderFixture.start(state.id, :success),
         {:ok, worker} <- WorkerFixture.start(state.checkout),
         {:ok, agent} <- start_agent(state) do
      services = %{
        base: state.base,
        checkout: state.checkout,
        github: ProviderFixture.github(journal, state.checkout),
        worker: worker,
        inference_client: __MODULE__.ReviewFixture
      }

      {:ok, Map.merge(state, %{agent: agent, journal: journal, services: services})}
    else
      error ->
        close(state)
        error
    end
  end

  defp start_agent(state),
    do: Runtime.start_agent(Agent, id: state.id, state: %{job_id: state.id})

  @impl true
  def close(state) do
    Runtime.stop_agent(state.id)
    if repo = GenServer.whereis(Storage.name(state.id)), do: Supervisor.stop(repo)

    if journal = GenServer.whereis({:global, {ProviderFixture, state.id}}),
      do: Elixir.Agent.stop(journal)

    GitFixture.close(state.checkout)
    :ok
  end

  @impl true
  def steps do
    [
      %Step{
        label: "Run the worker and save its proposed change",
        signal: {@stage, %{instruction: "Add setup instructions to README.md"}},
        call_options: &options/1,
        observe: &staged/2
      },
      {"Restart the agent and reopen the saved job", &restart/1},
      {"Change the staged artifact", &tamper/1},
      %Step{
        label: "Reject the changed proposal",
        signal: {@accept, &%{digest: &1.digest}},
        call_options: &options/1,
        observe: fn _, _ -> {:error, :changed_artifact_accepted} end,
        observe_error: &denied/2
      },
      {"Restore the original artifact", &restore/1},
      %Step{
        label: "Accept the saved change and verify its commit",
        signal: {@accept, &%{digest: &1.digest}},
        call_options: &options/1,
        observe: &accepted/2
      },
      %Step{
        label: "Publish the checked draft",
        signal: {@publish, %{}},
        call_options: &options/1,
        observe: &published(&1, &2, :created)
      },
      %Step{
        label: "Replay the publication request",
        signal: {@publish, %{}},
        call_options: &options/1,
        observe: &published(&1, &2, :already_published)
      }
    ]
  end

  defp options(state), do: [context: %{factory_services: state.services}, timeout: 25_000]

  defp staged(state, %{
         artifact: digest,
         base: base,
         harness_session: session,
         harness_edit_turn: edit,
         harness_review_turn: review
       })
       when is_binary(session) and is_binary(edit) and is_binary(review) and edit != review do
    with true <- base == state.base,
         {:ok, @proposed} <- File.read(artifact(state)),
         ^digest <- Candidate.digest(@proposed),
         :ok <- GitFixture.clean(state.checkout),
         {:ok, %{artifact: ^digest, candidate: nil} = job} <- record(state),
         %{harness_session: ^session, harness_edit_turn: ^edit, harness_review_turn: ^review} <-
           job do
      {:ok, Map.merge(state, %{digest: digest, session: session, review_turn: review}),
       [
         {"Harness session", session},
         {"Edit turn", edit},
         {"Review turn", review},
         {"Saved digest", digest},
         {"Candidate committed", false}
       ]}
    end
  end

  defp restart(state) do
    session = state.session
    review = state.review_turn
    digest = state.digest

    with :ok <- Runtime.stop_agent(state.agent),
         false <- Process.alive?(state.agent),
         :ok <- Supervisor.stop(GenServer.whereis(Storage.name(state.id))),
         {:ok, _} <- Storage.start(state.id, state.database),
         {:ok, agent} <- start_agent(state),
         {:ok, %{artifact: ^digest, candidate: nil} = job} <- record(state),
         %{harness_session: ^session, harness_review_turn: ^review} <- job do
      {:ok, %{state | agent: agent},
       [
         {"Recovered Harness session", session},
         {"Recovered review turn", review},
         {"Saved digest", digest}
       ]}
    end
  end

  defp tamper(state) do
    with :ok <- File.write(artifact(state), "Unapproved replacement\n") do
      {:ok, state, [{"Artifact matches saved digest", false}]}
    end
  end

  defp denied(state, %{details: %{reason: :saved_artifact_changed}}) do
    with {:ok, base} when base == state.base <- GitFixture.resolve(state.checkout, "candidate"),
         {:ok, %{candidate: nil, approved_commit: nil, draft: nil}} <- record(state),
         %{creates: 0} <- ProviderFixture.snapshot(state.journal) do
      {:ok, state, [{"Candidate changed", false}, {"Provider writes", 0}]}
    end
  end

  defp restore(state) do
    with :ok <- File.write(artifact(state), @proposed) do
      {:ok, state, [{"Restored digest", Candidate.digest(@proposed)}]}
    end
  end

  defp accepted(state, %{
         candidate: commit,
         check_id: check,
         review_id: review,
         recovery_review: %{session: session, turn: turn, digest: digest, request: request}
       }) do
    with true <- session != state.session and is_binary(turn) and is_binary(request),
         true <- digest == state.digest,
         {:error, :not_found} <- Jido.Harness.Session.info(session),
         {:ok, ^commit} <- GitFixture.resolve(state.checkout, "candidate"),
         {:ok, @proposed} <- GitFixture.read(state.checkout, commit, "README.md"),
         {:ok,
          %{candidate: ^commit, approved_commit: ^commit, check_id: ^check, review_id: ^review}} <-
           record(state) do
      {:ok, Map.put(state, :commit, commit),
       [
         {"Checked commit", commit},
         {"Check receipt", check},
         {"Review receipt", review},
         {"Recovery session", session},
         {"Recovery turn", turn},
         {"Reviewed digest", digest},
         {"Model request", request}
       ]}
    end
  end

  defp published(state, %{number: 73, commit: commit, disposition: disposition}, disposition) do
    with true <- commit == state.commit,
         {:ok, %{draft: 73, approved_commit: ^commit}} <- record(state),
         %{creates: 1, drafts: [%{"number" => 73, "head" => %{"sha" => ^commit}}]} <-
           ProviderFixture.snapshot(state.journal) do
      {:ok, state, [{"Published commit", commit}, {"Draft", 73}, {"Provider writes", 1}]}
    end
  end

  defp artifact(state), do: Path.join(state.checkout, Candidate.artifact_path())
  defp record(state), do: Storage.in_run(state.id, fn -> Ash.get(Job, state.id) end)

  defmodule ReviewFixture do
    use Jido.Lab.Inference.Fixture

    def reply(%{content: [%{text: input}]}) do
      %{"harness_session" => session, "harness_turn" => turn, "digest" => digest} =
        Jason.decode!(input)

      true = is_binary(session) and is_binary(turn)
      {:object, %{"digest" => digest}}
    end
  end
end
