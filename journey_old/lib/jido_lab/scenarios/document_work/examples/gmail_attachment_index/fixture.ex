defmodule Jido.Lab.GmailAttachmentIndex.Fixture do
  alias Jido.Connect.{Connection, Context, CredentialLease, Gmail}

  @scope "https://www.googleapis.com/auth/gmail.readonly"

  def pages do
    agenda = %{message_id: "m1", attachment_id: "agenda", media: "text/plain"}
    image = %{message_id: "m1", attachment_id: "image", media: "image/png"}
    minutes = %{message_id: "m2", attachment_id: "minutes", media: "text/plain"}
    [[agenda, image], [agenda, minutes]]
  end

  def credentials do
    connection =
      Connection.new!(%{
        id: "lab-gmail",
        provider: :google,
        profile: :user,
        tenant_id: "lab",
        owner_type: :app_user,
        owner_id: "operator",
        status: :connected,
        scopes: [@scope]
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
        %{access_token: "fixture", gmail_client: __MODULE__},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    [context: context, credential_lease: lease]
  end

  def get_attachment(%{message_id: "m1", attachment_id: "agenda"}, "fixture") do
    attachment("agenda", "Review schedule\n")
  end

  def get_attachment(%{message_id: "m2", attachment_id: "minutes"}, "fixture") do
    attachment("minutes", "Approved minutes\n")
  end

  def get_attachment(_input, "fixture"), do: {:error, :unplanned_attachment_request}

  defp attachment(id, bytes) do
    {:ok,
     Gmail.Attachment.new!(%{
       attachment_id: id,
       size: byte_size(bytes),
       data: Base.url_encode64(bytes, padding: false)
     })}
  end
end
