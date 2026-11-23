defmodule Jido.Lab.TelegramFileIntakeTest do
  use ExUnit.Case, async: true

  @moduletag :lab_verification

  alias Jido.Lab.{Catalog, Run, Scenario}
  alias Jido.Lab.TelegramFileIntake.Fixture

  setup do
    bytes = "Counted 42 items. Café stock confirmed.\n"
    {:ok, fixture} = Fixture.setup(bytes)
    on_exit(fn -> Fixture.close(fixture) end)
    %{fixture: fixture, bytes: bytes}
  end

  test "restart after the file write completes the same import and replay reuses its receipt",
       %{fixture: fixture, bytes: bytes} do
    observer = self()

    assert {first_pid, monitor,
            {:ok, %{status: :failed, error: %{details: %{reason: :stopped_after_write}}}}} =
             Fixture.with_agent(fixture, fn pid ->
               monitor = Process.monitor(pid)

               result =
                 Fixture.deliver(pid, fixture,
                   observer: observer,
                   after_write: fn -> {:error, :stopped_after_write} end
                 )

               {pid, monitor, result}
             end)

    assert_receive {:DOWN, ^monitor, :process, ^first_pid, _reason}
    assert_receive {:telegram, "getFile", %{"file_id" => "notes-1"}}
    assert_receive {:telegram, "downloadFile", %{"file_path" => "documents/notes.txt"}}
    refute_received {:telegram, "sendMessage", _}

    assert {:ok, [%{id: id, completed: false, receipt_id: nil, path: path, digest: digest}]} =
             Fixture.imports(fixture)

    assert digest == Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
    assert File.ls!(fixture.root) == [path]
    assert File.read!(Path.join(fixture.root, path)) == bytes

    assert :ok =
             Fixture.with_agent(fixture, fn pid ->
               refute pid == first_pid

               for _ <- 1..2 do
                 assert {:ok,
                         %{status: :committed, reply: %{data: %{id: ^id, receipt_id: "900"}}}} =
                          Fixture.deliver(pid, fixture, observer: observer)
               end

               :ok
             end)

    assert_receive {:telegram, "sendMessage", %{"chat_id" => "123", "text" => "Imported " <> ^id}}
    refute_received {:telegram, _, _}

    assert {:ok, [%{id: ^id, path: ^path, digest: ^digest, completed: true, receipt_id: "900"}]} =
             Fixture.imports(fixture)

    assert File.ls!(fixture.root) == [path]
    assert File.read!(Path.join(fixture.root, path)) == bytes
  end

  test "Ash rejects an unauthorized sender before the agent downloads anything", %{
    fixture: fixture
  } do
    observer = self()

    assert {:ok, %{status: :failed, error: %{details: %{reason: :import_not_authorized}}}} =
             Fixture.with_agent(
               fixture,
               &Fixture.deliver(&1, fixture, sender: 55, observer: observer)
             )

    assert {:ok, []} = Fixture.imports(fixture)
    assert File.ls!(fixture.root) == []
    refute_received {:telegram, _, _}
  end

  test "recovery refuses to complete an import when its stored bytes changed", %{fixture: fixture} do
    observer = self()

    assert {:ok, %{status: :failed}} =
             Fixture.with_agent(fixture, fn pid ->
               Fixture.deliver(pid, fixture,
                 after_write: fn -> {:error, :stopped_after_write} end
               )
             end)

    assert {:ok, [%{id: id, path: path, completed: false}]} = Fixture.imports(fixture)
    File.write!(Path.join(fixture.root, path), "changed contents")

    assert {:ok, %{status: :failed, error: %{details: %{reason: :content_digest_mismatch}}}} =
             Fixture.with_agent(fixture, &Fixture.deliver(&1, fixture, observer: observer))

    assert {:ok, [%{id: ^id, completed: false, receipt_id: nil}]} = Fixture.imports(fixture)
    assert File.read!(Path.join(fixture.root, path)) == "changed contents"
    refute_received {:telegram, _, _}
  end

  test "the Lab runner completes the same proof and shows the scripted review" do
    entry = Catalog.fetch(Catalog.all(), "telegram-file-intake")
    assert {:ok, run} = Run.start(entry, Scenario.defaults(entry.fields))
    assert %{status: :passed, history: [{_, evidence} | _]} = Run.complete(run)
    assert {"Scripted model review", "One completed import and one retained receipt."} in evidence
  end

  test "only the original chat can get the status and evidence citation", %{
    fixture: fixture,
    bytes: bytes
  } do
    observer = self()

    assert {:ok, %{status: :committed, reply: %{data: %{id: id}}}} =
             Fixture.with_agent(fixture, &Fixture.deliver(&1, fixture))

    assert {:ok, [%{path: path}]} = Fixture.imports(fixture)
    summary = "Evidence import complete. #{String.trim(bytes)} (#{path})"

    assert {:ok, %{status: :committed, reply: %{data: %{completed: true, summary: ^summary}}}} =
             Fixture.with_agent(fixture, &Fixture.status(&1, fixture, id, observer: observer))

    assert_received {:telegram, "sendMessage", %{"chat_id" => "123", "text" => ^summary}}

    for options <- [[room: 124], [sender: 55]] do
      assert {:ok, %{status: :failed, error: %{details: %{reason: :case_not_available}}}} =
               Fixture.with_agent(
                 fixture,
                 &Fixture.status(&1, fixture, id, Keyword.put(options, :observer, observer))
               )
    end

    refute_received {:telegram, _, _}
  end
end
