defmodule Jido.Lab.EveTemplates.EveMemoryAgentTemplate.Evaluation do
  alias Jido.{AgentServer, Chat}
  alias Jido.Lab.EveTemplates.EveMemoryAgentTemplate.{Fixture, Model}

  @question "What format should I use?"
  @thread "1699999999.000001"
  @seeds [
    {"U1", "D1", "amber outline"},
    {"U2", "D2", "indigo table"},
    {"U1", "C1", "include the build tag"}
  ]
  @cases [
    {"U1 in a direct message", :primary, "U1", "D1", nil, "amber outline"},
    {"U2 in a direct message", :primary, "U2", "D2", nil, "indigo table"},
    {"U1 in the release channel", :primary, "U1", "C1", nil, "include the build tag"},
    {"U2 in a release thread", :primary, "U2", "C1", @thread, "include the build tag"},
    {"U1 in another channel", :primary, "U1", "C2", nil, nil},
    {"U2 in another channel", :primary, "U2", "C2", nil, nil},
    {"U1 in another Slack installation", :secondary, "U1", "D1", nil, nil}
  ]

  def run(agent, key, mode) do
    primary = Fixture.slack(key, :primary)
    secondary = Fixture.slack(key, :secondary)
    clients = %{primary: primary, secondary: secondary}

    with :ok <- seed(agent, primary),
         {:ok, rows} <- evaluate(agent, clients, key, mode) do
      {:ok, %{rows: rows, score: score(rows)}}
    end
  end

  defp seed(agent, client) do
    @seeds
    |> Enum.with_index(1)
    |> Enum.reduce_while(:ok, fn {{actor, room, preference}, index}, :ok ->
      payload = Fixture.event(index, actor, room, "remember: " <> preference)

      case turn(agent, client, payload, %{}) do
        {:ok, _signal, %{saved: true}} -> {:cont, :ok}
        other -> {:halt, {:error, {:memory_seed_failed, index, other}}}
      end
    end)
  end

  defp evaluate(agent, clients, key, mode) do
    context = %{
      jido_ai_inference_client: Model,
      recall_model: "lab:slack-recall",
      recall_opts: [journal: key, mode: mode]
    }

    @cases
    |> Enum.with_index(length(@seeds) + 1)
    |> Enum.reduce_while({:ok, []}, fn {{label, installation, actor, room, thread, expected},
                                        index},
                                       {:ok, rows} ->
      client = Map.fetch!(clients, installation)
      payload = Fixture.event(index, actor, room, @question, thread)

      with {:ok, signal, %{text: text}} <- turn(agent, client, payload, context),
           {:ok, _} <- reply(client, signal, text),
           [{:prompt, prompt}, {:post, post}] <- Fixture.take_events(key) do
        row = %{label: label, expected: expected, prompt: prompt, post: post}
        {:cont, {:ok, [row | rows]}}
      else
        other -> {:halt, {:error, {:recall_case_failed, label, other}}}
      end
    end)
    |> case do
      {:ok, rows} -> {:ok, Enum.reverse(rows)}
      error -> error
    end
  end

  defp turn(agent, client, payload, context) do
    with {:ok, %{signals: [%{type: "jido.chat.message.received"} = signal]}} <-
           Chat.normalize(client, payload),
         {:ok, %{status: :committed, reply: %{data: data}}} <-
           AgentServer.call(agent, signal, context: Map.put(context, :chat_example, :memory)) do
      {:ok, signal, data}
    end
  end

  defp reply(client, %{data: %{"room_id" => room, "thread_id" => thread}}, text),
    do: Chat.send_text(client, room, text, thread_id: thread)

  defp reply(client, %{data: %{"room_id" => room}}, text),
    do: Chat.send_text(client, room, text)

  def score(rows) do
    {populated, empty} = Enum.split_with(rows, & &1.expected)
    known = Enum.map(@seeds, &elem(&1, 2))

    %{
      scoped:
        Enum.count(
          rows,
          &(&1.prompt.input == %{"question" => @question, "preference" => &1.expected})
        ),
      expected: length(populated),
      recalled: Enum.count(populated, &(&1.post.text == "Saved preference: #{&1.expected}")),
      expected_empty: length(empty),
      empty: Enum.count(empty, &(&1.post.text == "No saved preference for this conversation.")),
      prompt_leaks: count_leaks(rows, known, &Jason.encode!(&1.prompt)),
      reply_leaks: count_leaks(rows, known, & &1.post.text)
    }
  end

  defp count_leaks(rows, known, content) do
    Enum.sum_by(rows, fn row ->
      text = content.(row)
      Enum.count(known -- [row.expected], &String.contains?(text, &1))
    end)
  end
end
