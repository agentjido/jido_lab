defmodule Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.Checkout do
  alias Jido.Lab.ACPFixture
  alias Jido.Lab.Journeys.SoftwareDelivery.CodingRun
  alias Jido.Lab.EveTemplates.EveCodingAgentTemplate.Fixture, as: Repo
  alias Jido.Lab.EveTemplates.EveSoftwareFactoryTemplate.Fixture
  alias Jido.Realm.Host, as: Realm

  import ACPFixture, only: [git: 2]

  @branch "lab/factory-99"
  @expected "# Project\n\nSetup instructions added.\n"

  def branch, do: @branch
  def prepare(path), do: Repo.prepare(path)
  def status(path), do: Repo.git_state(path)

  def implement(root, executable, job, prompt) do
    path = Path.join(root, "assigned")

    with {:ok, _} <- git(path, ["switch", "--quiet", "-C", @branch, job.base]),
         :ok <- Fixture.record_run(job.id, prompt),
         {:ok, _} <- CodingRun.run_fixture_in(path, executable, prompt),
         {:ok, _} <- Repo.commit(path, "Factory candidate"),
         {:ok, %{head: candidate}} <- Repo.git_state(path),
         {:ok, patch} <- git(path, ["diff", job.base, candidate]),
         :ok <- save_patch(root, candidate, patch) do
      {:ok, candidate}
    end
  end

  def grade(root, job) do
    path = Path.join(root, "assigned")
    verification = Path.join(root, "verify-#{job.rounds}")

    with {:ok, _} <- git(root, ["clone", "--quiet", "--no-local", path, verification]),
         {:ok, _} <- git(verification, ["checkout", "--quiet", "--detach", job.candidate]),
         {:ok, %{head: candidate}} <- Repo.git_state(verification),
         true <- candidate == job.candidate,
         {:ok, patch} <- git(verification, ["diff", job.base, candidate]),
         :ok <- verify_patch(root, candidate, patch),
         {test_output, 0} <- Repo.check_readme(verification),
         {:ok, changes} <- git(verification, ["diff", "--name-only", job.base, candidate]),
         {:ok, readme} <- File.read(Path.join(verification, "README.md")) do
      accepted = changes == "README.md\n" and readme == @expected
      {:ok, %{candidate: candidate, accepted: accepted, tests: String.trim(test_output)}}
    else
      other -> {:error, {:candidate_grade_failed, other}}
    end
  end

  def current_head(root) do
    with {:ok, head} <- git(Path.join(root, "assigned"), ["rev-parse", @branch]),
         do: {:ok, String.trim(head)}
  end

  defp save_patch(root, commit, patch) do
    with_artifacts(root, &Realm.write(&1, "/#{commit}.patch", patch))
  end

  defp verify_patch(root, commit, patch) do
    case with_artifacts(root, &Realm.read(&1, "/#{commit}.patch")) do
      {:ok, ^patch} -> :ok
      other -> {:error, {:patch_body_mismatch, other}}
    end
  end

  defp with_artifacts(root, run) do
    path = Path.join(root, "artifacts")

    with :ok <- File.mkdir_p(path),
         {:ok, realm} <- Realm.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: path]) do
      try do
        run.(realm)
      after
        Realm.close(realm)
      end
    end
  end
end
