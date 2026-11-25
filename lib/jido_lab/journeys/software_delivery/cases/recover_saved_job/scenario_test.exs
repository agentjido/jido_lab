defmodule Jido.Lab.Journeys.SoftwareDelivery.RecoverSavedJobTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.{GitFixture, Run, Runtime}
  alias Jido.Lab.Journeys.SoftwareDelivery.{Candidate, Job, Storage}
  alias Jido.Lab.Journeys.SoftwareDelivery.RecoverSavedJob, as: Scenario
  alias Jido.Signal

  @tag :lab_verification
  test "the saved Harness result can publish only its checked commit" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    proposal = evidence["Run the worker and save its proposed change"]
    assert is_binary(proposal["Harness session"])
    assert is_binary(proposal["Edit turn"])
    assert is_binary(proposal["Review turn"])
    assert proposal["Edit turn"] != proposal["Review turn"]

    assert evidence["Restart the agent and reopen the saved job"]["Recovered review turn"] ==
             proposal["Review turn"]

    assert {:error, :not_found} = Jido.Harness.Session.info(proposal["Harness session"])
    assert evidence["Reject the changed proposal"]["Provider writes"] == 0
    recovered = evidence["Accept the saved change and verify its commit"]
    assert recovered["Recovery session"] != proposal["Harness session"]
    assert is_binary(recovered["Recovery turn"])
    assert is_binary(recovered["Model request"])
    assert recovered["Reviewed digest"] == proposal["Saved digest"]
    checked = recovered["Checked commit"]
    assert evidence["Replay the publication request"]["Published commit"] == checked
    assert evidence["Replay the publication request"]["Provider writes"] == 1
  end

  @tag :lab_verification
  test "out-of-scope worker changes prevent saving an artifact" do
    assert_stage_rejected(
      "Change README.md and an extra file",
      :checkout_has_local_changes,
      "# Project\n"
    )
  end

  @tag :lab_verification
  test "a worker that switches branches cannot save an artifact" do
    assert_stage_rejected(
      "Switch to main and edit README.md",
      :checkout_branch_changed,
      "# Project\n\nSetup instructions added.\n"
    )
  end

  @tag :lab_verification
  test "the review turn cannot change the edited README" do
    assert_stage_rejected(
      "Add setup instructions to README.md",
      :review_changed_readme,
      "# Project\n",
      prepare: fn state ->
        File.write!(Path.join([state.checkout, ".git", "fixture-edit-on-review"]), "")
      end
    )
  end

  @tag :lab_verification
  test "a merge with matching README bytes cannot satisfy acceptance recovery" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})

    try do
      assert %Run{status: :running, next: 1, state: state} = Run.step(run)

      bytes = File.read!(Path.join(state.checkout, Candidate.artifact_path()))

      assert {:ok, second_parent} =
               GitFixture.commit(state.checkout, %{"README.md" => bytes}, "Concurrent change")

      {output, 0} =
        System.cmd(
          "git",
          [
            "-c",
            "user.name=Lab Fixture",
            "-c",
            "user.email=fixture@example.invalid",
            "-c",
            "commit.gpgsign=false",
            "commit-tree",
            second_parent <> "^{tree}",
            "-p",
            state.base,
            "-p",
            second_parent,
            "-m",
            "Unexpected merge"
          ],
          cd: state.checkout
        )

      merge = String.trim(output)

      {"", 0} =
        System.cmd("git", ["update-ref", "refs/heads/candidate", merge, second_parent],
          cd: state.checkout
        )

      accept =
        Signal.new!("factory.saved.accept", %{digest: state.digest},
          source: "/lab/software-factory"
        )

      assert {:error, %{details: %{reason: :candidate_head_changed}}} =
               Runtime.call(state.agent, accept, context: %{factory_services: state.services})

      assert {:ok, %{candidate: nil}} =
               Storage.in_run(state.id, fn -> Ash.get(Job, state.id) end)
    after
      Run.stop(run)
    end
  end

  defp assert_stage_rejected(instruction, reason, expected_readme, opts \\ []) do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})

    try do
      state = run.state
      if prepare = opts[:prepare], do: prepare.(state)

      signal =
        Signal.new!(
          "factory.saved.stage",
          %{instruction: instruction},
          source: "/lab/software-factory"
        )

      assert {:error, %{details: %{reason: ^reason}}} =
               Runtime.call(state.agent, signal,
                 context: %{factory_services: state.services},
                 timeout: 25_000
               )

      assert GitFixture.resolve(state.checkout, "candidate") == {:ok, state.base}
      assert GitFixture.resolve(state.checkout, "main") == {:ok, state.base}
      assert File.read!(Path.join(state.checkout, "README.md")) == expected_readme
      refute File.exists?(Path.join(state.checkout, Candidate.artifact_path()))

      assert {:ok, nil} =
               Storage.in_run(state.id, fn -> Ash.get(Job, state.id, not_found_error?: false) end)
    after
      Run.stop(run)
    end
  end
end
