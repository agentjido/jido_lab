defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMNamedRealmCheck do
  alias Jido.Lab.Journeys.CodingAgent.{Agent, PatchFixture, Workspace}
  alias Jido.Lab.Scenario.Step
  alias Jido.Realm.{Placement, Runner}

  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../run_check.ex",
      "../../fixtures/map_access.ex.txt",
      "../../fixtures/map_access_test.exs.txt"
    ],
    definition: %{
      id: "req-llm-named-realm-check",
      primary_agent: %{module: Agent, file: "agent.ex", focus: "coding.check.run"},
      summary: "Run a fixed regression check in Realm and reject a stale check reference.",
      packages: ~w(jido jido_realm),
      verification_note: "Requires Docker and a local Elixir image.",
      verification_tag: :stress,
      fixture: "Local Realm, staged Docker runner, and fixed ReqLLM acceptance suite"
    }

  @image "elixir:1.19-alpine"
  @assertion "assert MapAccess.get_raw(%{flag: false}, :flag, :fallback) === false"
  @check_options [timeout: 45_000]

  @impl true
  def setup(_inputs) do
    image = System.get_env("JIDO_LAB_REALM_CHECK_IMAGE", @image)
    root = Path.join(System.tmp_dir!(), "jido-lab-check-" <> Jido.Id.uuid7())
    files = %{PatchFixture.regression_path() => PatchFixture.regression_test()}

    runner =
      {Runner.Docker,
       staged: [
         image: image,
         binary: "/bin/sh",
         flags: [],
         files: [Workspace.target() | Map.keys(files)],
         probe: "elixir --erl '+S 2:2' --version",
         check_exits: %{1 => :setup_failed, 2 => :test_failed, 127 => :setup_failed}
       ]}

    session = [
      provider: {Placement, {:local, root}},
      runners: %{bash: runner},
      commands: %{
        regression: %{
          grant: :run,
          schema: Jido.Joi.object(%{}),
          exec: {:check, :bash, check_command()}
        }
      }
    ]

    with {:ok, workspace} <-
           Workspace.start(files: files, grants: [:read, :write, :run], session: session) do
      if :bash in workspace.capabilities do
        {:ok, workspace}
      else
        Workspace.close(workspace)
        {:error, {:realm_check_not_configured, image}}
      end
    end
  end

  @impl true
  def steps do
    check = {"coding.check.run", %{}}
    edit = "realm.file.edit_revision"

    [
      %Step{
        label: "Run the check on the broken source",
        signal: check,
        call_options: @check_options,
        observe: &verify_failure/2
      },
      %Step{
        label: "Weaken the candidate's test",
        signal: {edit, &weaken_test/1},
        observe: &verify_edit(&1, &2, weaken_test(&1))
      },
      %Step{
        label: "Run the same acceptance suite",
        signal: check,
        call_options: @check_options,
        observe: &verify_failure/2
      },
      %Step{
        label: "Fix the source",
        signal: {edit, &fix_source/1},
        observe: &verify_edit(&1, &2, fix_source(&1))
      },
      %Step{
        label: "Record the passing source reference",
        signal: check,
        call_options: @check_options,
        observe: &advance_source/2
      },
      %Step{
        label: "Reject the old source reference",
        signal: {"coding.check.run", &%{source_ref: &1.checked.source_ref}},
        call_options: @check_options,
        observe: &verify_stale/2
      },
      %Step{
        label: "Check the current source",
        signal: check,
        call_options: @check_options,
        observe: &verify_current/2
      }
    ]
  end

  @impl true
  defdelegate close(workspace), to: Workspace

  defp check_command do
    """
    set -eu
    cat > /tmp/lab_acceptance.exs <<'LAB_ACCEPTANCE'
    #{PatchFixture.regression_test()}
    LAB_ACCEPTANCE
    elixir --erl '+S 2:2' -r '#{Workspace.target()}' /tmp/lab_acceptance.exs
    """
  end

  defp weaken_test(workspace) do
    path = PatchFixture.regression_path()
    edit_input(workspace, path, &String.replace(&1, @assertion, "assert true", global: false))
  end

  defp fix_source(workspace),
    do: edit_input(workspace, Workspace.target(), &PatchFixture.apply_fix/1)

  defp edit_input(workspace, path, transform) do
    file = workspace.before[path]
    %{realm: :work, path: path, revision: file.revision, content: transform.(file.content)}
  end

  defp verify_edit(workspace, %{operation: :edit_revision, path: path}, %{
         path: path,
         revision: base,
         content: expected
       }) do
    with {:ok, %{content: ^expected, revision: revision}} <- Workspace.read(workspace, path),
         true <- revision != base do
      {:ok, workspace, [{"Edited file", path}, {"File revision", revision}]}
    else
      _ -> {:error, {:unexpected_edit, path}}
    end
  end

  defp verify_failure(workspace, %{status: :test_failed, exit_code: 2} = result),
    do: verify_check(workspace, result, "Regression checks: 2/3 passed")

  defp verify_failure(_workspace, result), do: {:error, {:expected_test_failure, result}}

  defp verify_check(
         workspace,
         %{id: id, source_ref: ref, inputs: inputs, output: output},
         expected
       )
       when is_binary(id) and is_binary(ref) do
    paths = [Workspace.target(), PatchFixture.regression_path()]

    with {:ok, observed} <- Workspace.observe(workspace),
         revisions = Map.new(paths, fn path -> {path, observed[path].revision} end),
         true <- inputs == revisions and String.contains?(output, expected) do
      {:ok, workspace,
       [
         {"Realm run", id},
         {"Checked source", ref},
         {"Checked file revision", inputs[Workspace.target()]},
         {"Check output", expected}
       ]}
    else
      _ -> {:error, :unexpected_check_evidence}
    end
  end

  defp verify_check(_workspace, result, _expected),
    do: {:error, {:missing_check_evidence, result}}

  defp advance_source(workspace, %{status: :succeeded, exit_code: 0} = result) do
    path = Workspace.target()

    with {:ok, workspace, evidence} <-
           verify_check(workspace, result, "Regression checks: 3/3 passed"),
         {:ok, file} <- Workspace.read(workspace, path),
         {:ok, _} <- Workspace.write(workspace, path, file.content <> "\n# Host edit\n"),
         {:ok, current} <- Workspace.read(workspace, path),
         true <- current.revision != file.revision do
      {:ok, Map.put(workspace, :checked, result),
       [{"Current file revision", current.revision} | evidence]}
    else
      {:error, _} = error -> error
      _ -> {:error, :could_not_advance_checked_source}
    end
  end

  defp advance_source(_workspace, result), do: {:error, {:expected_passing_check, result}}

  defp verify_stale(workspace, %{status: :stale_source}),
    do:
      {:ok, workspace,
       [{"Old reference", "Rejected"}, {"Stale source", workspace.checked.source_ref}]}

  defp verify_stale(_workspace, result), do: {:error, {:expected_stale_source, result}}

  defp verify_current(workspace, %{status: :succeeded, exit_code: 0, source_ref: ref} = result)
       when ref != workspace.checked.source_ref,
       do: verify_check(workspace, result, "Regression checks: 3/3 passed")

  defp verify_current(_workspace, result), do: {:error, {:expected_current_pass, result}}
end
