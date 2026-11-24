defmodule Jido.Lab.Journeys.DocumentWork.RecoverAttachmentTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.{Run, Runtime, SQLite}
  alias Jido.Lab.Journeys.DocumentWork.{Attachment, Import}
  alias Jido.Lab.Journeys.DocumentWork.RecoverAttachment, as: Scenario
  alias Jido.Realm.Host
  alias Jido.Signal

  @tag :lab_verification
  test "attachment replay after restart completes the saved file once" do
    assert {:ok, run} = Run.start(Map.put(Scenario.definition(), :module, Scenario), %{})
    result = Run.complete(run)
    assert result.status == :passed, inspect(result.history, limit: :infinity)
    assert result.state == nil

    evidence = Map.new(result.history, fn {label, values} -> {label, Map.new(values)} end)
    staged = evidence["Write the verified attachment to Realm"]
    replay = evidence["Replay completion with the same receipt"]
    assert staged["Completed imports"] == 0
    assert replay["Completed imports"] == 1
    assert replay["Files"] == 1
    assert replay["Downloads"] == 1
    assert replay["Original digest"] == staged["Original digest"]
  end

  @tag :lab_verification
  test "identical bytes in another Realm cannot complete the import" do
    entry = Map.put(Scenario.definition(), :module, Scenario)
    assert {:ok, run} = Run.start(entry, %{})
    assert {:ok, other} = Host.open()

    try do
      assert %{status: :running, next: 2, state: state} = run |> Run.step() |> Run.step()
      path = Attachment.path(state.import)
      assert {:ok, bytes} = Host.read(state.realm, path)
      assert :ok = Host.write(other, path, bytes)

      signal =
        Signal.new!("documents.attachment.complete", %{id: state.import},
          source: "/lab/documents"
        )

      assert {:error, %{details: %{reason: :attachment_realm_changed}}} =
               Runtime.call(state.agent, signal, context: %{intake: %{realm: other}})

      assert {:ok, %{completed: false}} =
               SQLite.in_run(state.id, fn -> Ash.get(Import, state.import) end)
    after
      Host.close(other)
      Run.stop(run)
    end
  end
end
