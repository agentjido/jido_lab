defmodule Jido.Lab.TelegramFileIntake.Fixture do
  alias Jido.Chat.Client
  alias Jido.Chat.Telegram
  alias Jido.Lab.TelegramFileIntake.{Agent, Import}

  require Ash.Query

  def setup(bytes) do
    id = Jido.Id.uuid7()
    root = Path.join(System.tmp_dir!(), "lab-telegram-#{id}")

    client =
      Client.new!(Telegram.Adapter,
        id: id,
        credentials: %{token: "fixture"},
        transport: __MODULE__
      )

    with :ok <- File.mkdir(root), do: {:ok, %{client: client, root: root, bytes: bytes}}
  end

  def with_agent(fixture, fun) do
    Jido.Lab.Runtime.with_agent(Agent, fun,
      plugin_runtime_options: [{Jido.Realm.Plugin, bindings: %{intake: [root: fixture.root]}}]
    )
  end

  def deliver(pid, fixture, opts \\ []) do
    route(pid, fixture, update(Keyword.get(opts, :sender, 42)), opts)
  end

  def status(pid, fixture, id, opts \\ []) do
    raw =
      update(Keyword.get(opts, :sender, 42))
      |> Map.put("update_id", 702)
      |> update_in(["message"], fn message ->
        message
        |> Map.delete("document")
        |> Map.put("message_id", 18)
        |> Map.put("text", "status " <> id)
        |> put_in(["chat", "id"], Keyword.get(opts, :room, 123))
      end)

    route(pid, fixture, raw, opts)
  end

  defp route(pid, fixture, update, opts) do
    with {:ok, %{id: delivery_id, signals: [signal]}} <-
           Jido.Chat.normalize(fixture.client, update) do
      context = %{
        client: fixture.client,
        delivery_id: delivery_id,
        transport_options: [bytes: fixture.bytes, observer: opts[:observer]],
        after_write: Keyword.get(opts, :after_write, fn -> :ok end)
      }

      Jido.AgentServer.call(pid, signal, context: context)
    end
  end

  def imports(%{client: %{id: account}}) do
    Import |> Ash.Query.filter(account == ^account) |> Ash.read()
  end

  def close(fixture) do
    try do
      with {:ok, imports} <- imports(fixture) do
        Enum.reduce_while(imports, :ok, fn record, :ok ->
          case Ash.destroy(record) do
            :ok -> {:cont, :ok}
            {:error, _} = error -> {:halt, error}
          end
        end)
      end
    after
      File.rm_rf(fixture.root)
    end
  end

  def call(_token, method, payload, opts) do
    if observer = opts[:observer], do: send(observer, {:telegram, method, payload})

    case {method, payload} do
      {"getFile", %{"file_id" => "notes-1"}} ->
        {:ok, %{"file_id" => "notes-1", "file_path" => "documents/notes.txt"}}

      {"downloadFile", %{"file_path" => "documents/notes.txt"}} ->
        {:ok, Keyword.fetch!(opts, :bytes)}

      {"sendMessage", %{"chat_id" => "123", "text" => text}} ->
        {:ok, %{"message_id" => 900, "chat" => %{"id" => 123}, "text" => text}}
    end
  end

  defp update(sender) do
    %{
      "update_id" => 701,
      "message" => %{
        "message_id" => 17,
        "chat" => %{"id" => 123, "type" => "private"},
        "from" => %{"id" => sender, "first_name" => "Lab sender"},
        "document" => %{
          "file_id" => "notes-1",
          "file_name" => "notes.txt",
          "mime_type" => "text/plain"
        }
      }
    }
  end
end

defmodule Jido.Lab.TelegramFileIntake.Reviewer do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response}

  def review(evidence) do
    prompt =
      "Pass if one pending import became one completed import after restart, " <>
        "the stored bytes matched the digest, and both replays report the same receipt. " <>
        "Evidence: " <> Jason.encode!(evidence)

    with {:ok, response} <-
           generate_text("scripted-reviewer", Context.new([Context.user(prompt)]), []),
         {:ok, %{"verdict" => "pass", "summary" => summary}} <-
           Jason.decode(Response.text(response)) do
      {:ok, summary}
    end
  end

  @impl true
  def generate_text(model, context, _options) do
    response =
      Jason.encode!(%{verdict: "pass", summary: "One completed import and one retained receipt."})

    {:ok,
     %Response{
       id: "telegram-intake-review",
       model: model,
       context: context,
       finish_reason: :stop,
       message: Context.assistant(response)
     }}
  end

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_text do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
