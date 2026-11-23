defmodule Jido.Lab.EmailTriage do
  use Jido.Lab.Scenario

  alias Jido.Connect
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.EmailTriage.Fixture

  @urgent "Label_urgent"
  @routine "Label_routine"

  defmodule Agent do
    use Jido.Agent, name: "lab_gmail_triage"

    routes do
      signal_source("/lab/email-triage")

      route "lab.email_triage.label", as: :label do
        action %{}, context: context do
          Jido.Lab.EmailTriage.triage(context.credentials)
        end

        state(:unchanged)
        reply("lab.email_triage.labelled", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "email-triage",
      primary_agent: %{
        module: Jido.Lab.EmailTriage.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "Label Gmail fixture messages and measure false negatives against an answer key.",
      packages: ~w(jido jido_connect jido_connect_gmail),
      fixture: "Four synthetic Gmail messages and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Label the fixture inbox and count missed urgent messages", &prove/1}]

  def exercise(scope) do
    Fixture.observe(scope, fn credentials ->
      Runtime.with_agent(Agent, fn server ->
        signal = Agent.label_signal!(%{})

        case Jido.AgentServer.call(server, signal, context: %{credentials: credentials}) do
          {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
          {:ok, %{status: :failed, error: reason}} -> {:error, reason}
          {:error, _} = error -> error
        end
      end)
    end)
  end

  def triage(credentials) do
    with {:ok, %{messages: messages}} <-
           invoke("messages.list", %{label_ids: ["INBOX"]}, credentials),
         {:ok, labels} <- label_messages(messages, credentials) do
      missed = Enum.reject(Fixture.urgent_ids(), &(labels[&1] == @urgent))
      {:ok, %{labels: labels, missed_ids: missed, missed_count: length(missed)}}
    end
  end

  defp label_messages(messages, credentials) do
    Enum.reduce_while(messages, {:ok, %{}}, fn %{message_id: id}, {:ok, labels} ->
      with {:ok, %{message: %{headers: headers}}} <-
             invoke("message.get", %{message_id: id, metadata_headers: ["Subject"]}, credentials),
           label = label(headers),
           {:ok, %{message: %{label_ids: applied}}} <-
             invoke(
               "message.labels.apply",
               %{message_id: id, add_label_ids: [label]},
               credentials
             ),
           true <- label in applied do
        {:cont, {:ok, Map.put(labels, id, label)}}
      else
        {:error, _} = error -> {:halt, error}
        false -> {:halt, {:error, :label_missing}}
      end
    end)
  end

  defp label(headers) do
    subject =
      Enum.find_value(headers, "", fn header -> if header.name == "Subject", do: header.value end)

    if String.starts_with?(subject, "URGENT:"), do: @urgent, else: @routine
  end

  defp invoke(action, input, credentials),
    do: Connect.invoke(Connect.Gmail, "google.gmail." <> action, input, credentials)

  defp prove(state) do
    with {{:ok, result}, committed} <- exercise("modify"),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that four labels were written and the urgent message without a prefix is counted.",
             %{result: result, committed: committed},
             "All four messages were labelled. The grader found one missed urgent message, m2."
           ) do
      {:ok, state,
       [
         {"Labels",
          Enum.map_join(Enum.sort(result.labels), "\n", fn {id, label} -> "#{id} | #{label}" end)},
         {"Missed urgent messages", Enum.join(result.missed_ids, ", ")},
         {"Scripted model review", review}
       ]}
    end
  end
end
