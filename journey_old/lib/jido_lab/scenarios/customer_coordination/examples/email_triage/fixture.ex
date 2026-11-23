defmodule Jido.Lab.EmailTriage.Fixture do
  alias Jido.Connect.{Connection, Context, CredentialLease}
  alias Jido.Connect.Gmail.Normalizer

  @inbox %{
    "m1" => "URGENT: customer cannot sign in",
    "m2" => "Please restore access before noon",
    "m3" => "Monthly report",
    "m4" => "Not urgent: update the welcome guide"
  }

  def urgent_ids, do: ["m1", "m2"]

  def observe(scope, run) do
    key = Jido.Id.uuid7()
    {:ok, tracker} = Agent.start_link(fn -> %{} end, name: name(key))

    try do
      result = run.(credentials(key, scope))
      {result, Agent.get(tracker, & &1)}
    after
      Agent.stop(tracker)
    end
  end

  defp credentials(key, scope) do
    connection =
      Connection.new!(%{
        id: "lab-triage",
        provider: :google,
        profile: :user,
        tenant_id: "lab",
        owner_type: :app_user,
        owner_id: "operator",
        status: :connected,
        scopes: ["https://www.googleapis.com/auth/gmail.#{scope}"]
      })

    context =
      Context.new!(%{
        tenant_id: "lab",
        actor: %{type: :user, id: "operator"},
        connection: connection
      })

    lease =
      CredentialLease.from_connection!(
        connection,
        %{access_token: key, gmail_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def list_messages(%{label_ids: ["INBOX"]}, _key) do
    {:ok, %{messages: Enum.map(Enum.sort(Map.keys(@inbox)), &%{message_id: &1})}}
  end

  def get_message(%{message_id: id, metadata_headers: ["Subject"]}, _key) do
    Normalizer.message(%{
      "id" => id,
      "payload" => %{"headers" => [%{"name" => "Subject", "value" => Map.fetch!(@inbox, id)}]}
    })
  end

  def apply_message_labels(%{message_id: id, add_label_ids: [label]}, key) do
    :ok = Agent.update(name(key), &Map.put(&1, id, label))
    Normalizer.message(%{"id" => id, "labelIds" => ["INBOX", label]})
  end

  defp name(key), do: {:global, {__MODULE__, key}}
end
