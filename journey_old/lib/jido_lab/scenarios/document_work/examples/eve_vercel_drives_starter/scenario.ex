defmodule Jido.Lab.EveTemplates.EveVercelDrivesStarter do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../drive_review.ex", "../../drive.ex"]

  alias Jido.Lab.Journeys.DocumentWork.Agent

  alias Jido.Lab.ScriptedReview
  alias Jido.Realm
  alias __MODULE__.Drive

  @initial "Rollout starts at 09:00 UTC."
  @updated "Rollout starts at 10:00 UTC."

  @impl true
  def definition do
    %{
      id: "eve-vercel-drives-starter",
      primary_agent: %{module: Agent, file: "agent.ex", focus: ~s(route "lab.shared_drive.stage")},
      summary:
        "Reject publication from a stale read-only Realm snapshot and save one newly approved note.",
      packages: ~w(jido jido_realm),
      fixture: "In-memory shared drive and read-only Realm snapshots with scripted review",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-vercel-drives-starter"
    }
  end

  @impl true
  def steps, do: [{"Reject the stale draft and publish the refreshed note", &prove/1}]

  def exercise do
    Drive.with_drive(@initial, fn drive ->
      with {:ok, first} <- with_reviewer(drive, &review_stale/3),
           {:ok, fresh} <-
             with_reviewer(drive, fn agent, snapshot, drive ->
               review_fresh(agent, snapshot, drive, first.draft)
             end),
           {:ok, note} <-
             Drive.with_snapshot(drive, &Realm.Memory.run(&1, :read, Drive.note(), nil)) do
        {:ok, %{first: first, fresh: fresh, drive: Drive.observe(drive), remounted_note: note}}
      end
    end)
  end

  defp with_reviewer(drive, run) do
    Drive.with_snapshot(drive, fn snapshot ->
      binding = [backend: {Realm.Memory, snapshot}, grants: [:read]]

      Agent.with_fixture(&run.(&1, snapshot, drive), %{snapshot: binding})
    end)
  end

  defp review_stale(agent, _snapshot, drive) do
    with {:ok, %{status: :read_only}} <- call(agent, Agent.probe_signal!(%{}), drive),
         {:ok, draft} <- call(agent, Agent.stage_drive_signal!(%{}), drive),
         :ok <- Drive.advance(drive, @updated),
         {:ok, ^draft} <- call(agent, Agent.stage_drive_signal!(%{}), drive),
         {:ok, %{status: :stale_source}} <- approve(agent, draft, drive),
         %{writes: []} = observed <- Drive.observe(drive) do
      {:ok,
       %{draft: draft, status: :stale_source, writes: observed.writes, files: observed.files}}
    else
      other -> {:error, {:unexpected_stale_snapshot_run, other}}
    end
  end

  defp review_fresh(agent, snapshot, drive, stale) do
    with {:ok, %{revision: revision} = draft} <-
           call(agent, Agent.stage_drive_signal!(%{}), drive),
         true <- revision != stale.revision,
         {:ok, %{status: :review_mismatch}} <- approve(agent, stale, drive),
         %{writes: []} <- Drive.observe(drive),
         {:ok, %{status: :saved}} <- approve(agent, draft, drive),
         {:ok, %{status: :replayed}} <- approve(agent, draft, drive),
         {:error, :not_found} <- Realm.Memory.run(snapshot, :read, Drive.note(), nil) do
      {:ok, %{draft: draft, stale_approval: :review_mismatch, replay: :replayed}}
    else
      other -> {:error, {:unexpected_fresh_snapshot_run, other}}
    end
  end

  defp approve(agent, draft, drive) do
    call(agent, Agent.approve_signal!(Map.take(draft, [:id, :revision])), drive)
  end

  defp call(agent, signal, drive) do
    case Jido.AgentServer.call(agent, signal, context: %{drive: drive}) do
      {:ok, %{status: :committed, reply: %{data: data}}} -> {:ok, data}
      {:ok, %{status: :failed, error: error}} -> {:error, error}
      {:error, _reason} = error -> error
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise(),
         %{first: first, fresh: %{draft: draft}, drive: %{writes: [{path, revision}]}} <- result,
         %{note: note, revision: ^revision} <- draft,
         %{remounted_note: ^note} <- result,
         {:ok, review} <-
           ScriptedReview.run(
             "Check that there are zero stale writes and one note citing the refreshed source revision.",
             %{stale_writes: first.writes, revision: revision, saved_note: note, path: path},
             "The stale draft made zero writes. A new snapshot sees the one approved note."
           ) do
      {:ok, state,
       [
         {"Stale draft", "Rejected · 0 writes"},
         {"Refreshed source", "#{Drive.source()} @ #{revision}"},
         {"Saved file", path},
         {"Saved note", note},
         {"Approval replay", "No additional writes"},
         {"Scripted model review", review}
       ]}
    else
      other -> {:error, {:unexpected_drive_snapshot_evidence, other}}
    end
  end
end
