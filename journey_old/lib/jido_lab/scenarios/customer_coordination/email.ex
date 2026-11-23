defmodule Jido.Lab.Journeys.CustomerCoordination.Email do
  alias Jido.Connect
  alias Jido.Lab.EmailTriage.Fixture

  @urgent "Label_urgent"
  @routine "Label_routine"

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
end
