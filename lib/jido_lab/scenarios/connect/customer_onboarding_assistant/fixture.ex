defmodule Jido.Lab.CustomerOnboardingAssistant.Fixture do
  alias Jido.Chat
  alias Jido.Connect.{Connection, Context, CredentialLease}

  def observe(run) do
    key = Jido.Id.uuid7()

    {:ok, journal} =
      Agent.start_link(
        fn -> %{source_revision: "order-1", seats: "10", drafts: %{}, posts: []} end,
        name: name(key)
      )

    try do
      with {:ok, result} <- run.(key) do
        {:ok, Map.merge(result, Agent.get(journal, &Map.take(&1, [:drafts, :posts])))}
      end
    after
      Agent.stop(journal)
    end
  end

  def revise_order(key),
    do: Agent.update(name(key), &%{&1 | source_revision: "order-2", seats: "14"})

  def posts(key), do: Agent.get(name(key), & &1.posts)

  def options(key, :crm) do
    options(:hubspot, :private_app_token, :app_user, ["crm.objects.deals.read"], %{
      api_key: key,
      hubspot_client: __MODULE__
    })
  end

  def options(key, :docs) do
    options(:google, :user, :app_user, ["https://www.googleapis.com/auth/documents"], %{
      access_token: key,
      google_docs_client: __MODULE__
    })
  end

  defp options(provider, profile, owner_type, scopes, credentials) do
    connection =
      Connection.new!(%{
        id: "lab-onboarding-#{provider}",
        provider: provider,
        profile: profile,
        tenant_id: "lab",
        owner_type: owner_type,
        owner_id: "operator",
        status: :connected,
        scopes: scopes
      })

    context =
      Context.new!(%{
        tenant_id: "lab",
        actor: %{type: :user, id: "operator"},
        connection: connection
      })

    lease =
      CredentialLease.from_connection!(connection, credentials,
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def get_deal(%{deal_id: "301"}, key) do
    order = Agent.get(name(key), &Map.take(&1, [:source_revision, :seats]))

    {:ok,
     %{
       id: "301",
       properties: %{"order_revision" => order.source_revision, "seats" => order.seats}
     }}
  end

  def create_document(%{title: "Onboarding for order 301"}, key) do
    Agent.get_and_update(name(key), fn state ->
      id = "draft-#{map_size(state.drafts) + 1}"
      {{:ok, %{document_id: id}}, put_in(state.drafts[id], "")}
    end)
  end

  def batch_update(
        %{document_id: id, requests: [%{"insert_text" => %{"text" => checklist}}]},
        key
      ) do
    Agent.update(
      name(key),
      &update_in(&1.drafts, fn drafts -> Map.replace!(drafts, id, checklist) end)
    )

    {:ok, %{document: %{document_id: id}, replies: []}}
  end

  def slack(key) do
    Chat.Client.new!(Chat.Slack.Adapter,
      id: "lab-onboarding",
      credentials: %{bot_token: key},
      transport: __MODULE__
    )
  end

  def send_message(key, room, message, opts) do
    post = %{room: room, thread: opts[:thread_ts], text: message}
    :ok = Agent.update(name(key), &update_in(&1.posts, fn posts -> posts ++ [post] end))
    {:ok, %{"channel" => room, "ts" => "1700000000.000003", "text" => message, "user" => "B1"}}
  end

  defp name(key), do: {:global, {__MODULE__, key}}
end
