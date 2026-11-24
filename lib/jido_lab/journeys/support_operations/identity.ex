defmodule Jido.Lab.Journeys.SupportOperations.Identity do
  @moduledoc "Maps a scoped Telegram identity to the support directory."

  @behaviour Jido.Chat.IdentityProvider
  @behaviour Jido.Chat.Authorizer

  @impl true
  def resolve(%{provider: "telegram", account_id: "support-main", external_id: id}, _)
      when id in ["42", "43"],
      do: {:ok, %{id: "main/" <> id, kind: :human, assurance: :verified}}

  def resolve(%{provider: "telegram", account_id: "support-other", external_id: "42"}, _),
    do: {:ok, %{id: "other/42", kind: :human, assurance: :verified}}

  def resolve(_source, _context), do: {:error, :unknown_support_identity}

  @impl true
  def authorize(%{id: "main/" <> _}, :message_receive, %{id: "42"}, _), do: :ok
  def authorize(%{id: "other/42"}, :message_receive, %{id: "43"}, _), do: :ok
  def authorize(_principal, _action, _resource, _context), do: {:error, :support_room_denied}
end
