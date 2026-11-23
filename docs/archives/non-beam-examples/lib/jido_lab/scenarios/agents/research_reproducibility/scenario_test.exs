defmodule Jido.Lab.ResearchReproducibilityTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.ResearchReproducibility, as: Research
  alias Jido.Lab.ResearchReproducibility.Notebook

  @moduletag :lab_verification

  test "the brief answers all three questions with the passages that support each claim" do
    assert {:ok, %{supported: 3, issues: [], claims: claims}} = Research.brief()

    assert claims == [
             %{"id" => "sample_size", "value" => 8, "citations" => ["P01"]},
             %{"id" => "wait_reduction", "value" => 6, "citations" => ["P02", "P03"]},
             %{"id" => "scope", "value" => "weekday mornings only", "citations" => ["P04"]}
           ]
  end

  test "the brief grader catches the wrong passage and the wrong value independently" do
    assert {:ok, %{supported: 2, issues: [%{claim: "wait_reduction", field: "citations"}]}} =
             Research.brief(:wrong_citation)

    assert {:ok, %{supported: 2, issues: [%{claim: "wait_reduction", field: "value"}]}} =
             Research.brief(:wrong_value)
  end

  test "the saved script reproduces the figure in a separate Realm" do
    assert {:ok, result} = Research.notebook()
    assert result.script == Notebook.script()
    assert Jason.decode!(result.data) == Notebook.observations()
    assert result.figure == result.replay_figure
    assert result.figure_sha == result.replay_sha
    assert result.figure_sha == Base.encode16(:crypto.hash(:sha256, result.figure), case: :lower)

    assert result.bars == [
             %{workflow: "Current", minutes: 18.0, width: 234.0},
             %{workflow: "Pilot", minutes: 12.0, width: 156.0}
           ]
  end

  test "changing the observations changes the rendered values while replay still matches" do
    [first | rest] = Notebook.observations()
    updated = [%{first | "minutes" => 22} | rest]

    assert {:ok, original} = Research.notebook()
    assert {:ok, result} = Research.notebook(updated)
    assert result.script == original.script
    assert result.figure != original.figure
    assert result.figure == result.replay_figure

    assert result.bars == [
             %{workflow: "Current", minutes: 20.0, width: 260.0},
             %{workflow: "Pilot", minutes: 12.0, width: 156.0}
           ]
  end

  test "the grader rejects a different replay and wrong bar geometry even if the labels still match" do
    assert {:ok, result} = Research.notebook()
    narrower = String.replace(result.figure, "h234v", "h233v", global: false)
    assert narrower != result.figure

    assert Notebook.grade(%{result | replay_figure: narrower}, Notebook.observations()) ==
             {:error, :figure_bytes_changed_on_replay}

    wrong_size = %{result | figure: narrower, replay_figure: narrower}

    assert {:error, {:wrong_figure_marks, [%{width: 233.0} | _], [%{width: 234.0} | _]}} =
             Notebook.grade(wrong_size, Notebook.observations())
  end

  test "an unexpected scripted response fails before execution" do
    assert {:error, _} = Research.notebook(Notebook.observations(), :unexpected_script)
    assert {:error, :unexpected_script} = Notebook.reproduce("// unexpected", [])
  end
end
