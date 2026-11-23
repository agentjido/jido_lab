defmodule Jido.Lab.TelegramFileIntake do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../telegram_intake.ex",
      "../../status.ex",
      "../../import.ex",
      "../../../../runtime.ex"
    ]

  alias Jido.Lab.Journeys.DocumentWork.Agent

  alias __MODULE__.{Fixture, Reviewer}
  alias Jido.Lab.ScriptedReview
  alias Jido.Lab.Journeys.DocumentWork.TelegramIntake

  @impl true
  def definition do
    %{
      id: "telegram-file-intake",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "jido.chat.message.received")
      },
      packages: ~w(jido ash_jido jido_chat jido_realm),
      summary:
        "Replay a Telegram delivery after the agent stops between file storage and import completion.",
      fixture: "Local Realm, Ash ETS, Telegram transport fixture, and scripted model",
      fields: [%{id: "attachment", label: "Attachment contents", default: "Inventory checked.\n"}]
    }
  end

  @impl true
  def setup(%{"attachment" => bytes}), do: Fixture.setup(bytes)

  @impl true
  def steps do
    [
      {"Leave one pending import after the file write", &interrupt/1},
      {"Start a replacement agent and replay the update", &recover/1},
      {"Read the case status and check another chat", &verify_status/1},
      {"Replay again and review the evidence", &verify/1}
    ]
  end

  defp verify_status(%{import_id: import_id} = fixture) do
    with {:ok, %{status: :committed, reply: %{data: %{completed: true, summary: summary}}}} <-
           Fixture.with_agent(fixture, &Fixture.status(&1, fixture, import_id)),
         {:ok, %{status: :failed, error: %{details: %{reason: :case_not_available}}}} <-
           Fixture.with_agent(fixture, &Fixture.status(&1, fixture, import_id, room: 124)),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that the completed import summary cites the stored evidence and stays in the source chat.",
             %{summary: summary, other_chat: :denied},
             "The source chat receives the evidence citation."
           ) do
      {:ok, fixture,
       [{"Case status", summary}, {"Other chat", "Denied"}, {"Scripted model review", review}]}
    else
      other -> {:error, {:unexpected_case_status, other}}
    end
  end

  @impl true
  defdelegate close(fixture), to: Fixture

  defp interrupt(fixture) do
    result =
      Fixture.with_agent(fixture, fn pid ->
        Fixture.deliver(pid, fixture, after_write: fn -> {:error, :interrupted_after_write} end)
      end)

    with {:ok, %{status: :failed, error: %{details: %{reason: :interrupted_after_write}}}} <-
           result,
         {:ok, [%{completed: false, receipt_id: nil} = record]} <- Fixture.imports(fixture),
         :ok <- verify_file(fixture, record) do
      {:ok, Map.put(fixture, :import_id, record.id),
       [{"State", "Pending"}, {"Realm file", record.path}]}
    else
      result -> {:error, {:expected_interrupted_import, result}}
    end
  end

  defp recover(%{import_id: import_id} = fixture) do
    with {:ok, %{status: :committed, reply: %{data: %{id: ^import_id, receipt_id: "900"}}}} <-
           Fixture.with_agent(fixture, &Fixture.deliver(&1, fixture)),
         {:ok, [%{id: ^import_id, completed: true, receipt_id: "900"} = record]} <-
           Fixture.imports(fixture),
         :ok <- verify_file(fixture, record) do
      {:ok, fixture, [{"State", "Completed"}, {"Telegram receipt", record.receipt_id}]}
    else
      result -> {:error, {:expected_recovered_import, result}}
    end
  end

  defp verify(%{import_id: import_id} = fixture) do
    with {:ok, %{status: :committed, reply: %{data: %{id: ^import_id, receipt_id: "900"}}}} <-
           Fixture.with_agent(fixture, &Fixture.deliver(&1, fixture)),
         {:ok, [%{id: ^import_id, completed: true, receipt_id: "900"} = record]} <-
           Fixture.imports(fixture),
         :ok <- verify_file(fixture, record),
         {:ok, summary} <-
           Reviewer.review(%{
             imports: 1,
             files: 1,
             digest: record.digest,
             receipt: record.receipt_id
           }) do
      {:ok, fixture,
       [{"Import records", "1"}, {"Realm files", "1"}, {"Scripted model review", summary}]}
    else
      result -> {:error, {:expected_replayed_import, result}}
    end
  end

  defp verify_file(%{bytes: expected} = fixture, %{path: path, digest: digest}) do
    with {:ok, [^path]} <- File.ls(fixture.root),
         {:ok, ^expected} <- File.read(Path.join(fixture.root, path)),
         true <- digest == TelegramIntake.digest(expected) do
      :ok
    else
      _ -> {:error, :unexpected_realm_file}
    end
  end
end
