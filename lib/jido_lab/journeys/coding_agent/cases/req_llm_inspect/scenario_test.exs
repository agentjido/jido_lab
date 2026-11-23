defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMInspectTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Run
  alias Jido.Lab.Journeys.CodingAgent.{ReqLLMInspect, Workspace}
  alias Jido.Realm

  @moduletag :lab_verification

  test "each step sends a signal and checks its own observation" do
    run = start_run()
    path = Workspace.target()
    before = run.state.before[path]

    assert %{status: :running, history: [{_, listed}]} = run = Run.step(run)
    assert Map.new(listed)["Input signal"] == "realm.file.list"
    assert Map.new(listed)["Entries"] =~ "lib/req_llm.ex"

    assert %{status: :running, history: [{_, searched}, _]} = run = Run.step(run)
    assert Map.new(searched)["Input signal"] == "realm.file.search"
    assert Map.new(searched)["Match"] == path

    assert %{status: :passed, state: nil, history: [{_, read}, _, _]} = Run.step(run)
    values = Map.new(read)

    assert values["Input signal"] == "realm.file.read_revision"
    assert values["File"] == path
    assert values["Read revision"] == before.revision
    assert values["Source"] == before.content
    assert values["Fixture files"] == "Unchanged"
    refute Process.alive?(run.state.session)
  end

  test "an external change between steps fails the final observation and closes the Realm" do
    run = start_run() |> Run.step() |> Run.step()

    assert {:ok, _} = Realm.file(run.state.host, :work, :edit, "lib/req_llm.ex", "changed")

    assert %{status: :failed, state: nil, history: [{_, failure}, _, _]} = Run.step(run)
    assert Map.new(failure)["Error"] =~ "fixture_files"
    refute Process.alive?(run.state.session)
  end

  defp start_run do
    assert {:ok, run} = Run.start(%{module: ReqLLMInspect, fields: []}, %{})
    on_exit(fn -> if Process.alive?(run.state.session), do: Run.stop(run) end)
    run
  end
end
