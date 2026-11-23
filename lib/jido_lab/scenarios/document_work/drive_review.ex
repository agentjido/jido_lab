defmodule Jido.Lab.Journeys.DocumentWork.DriveReview do
  alias Jido.Lab.EveTemplates.EveVercelDrivesStarter.Drive
  alias Jido.Realm

  def stage(context) do
    source = Drive.source()

    with {:ok, %{content: text, revision: revision}} <-
           Realm.file(context, :snapshot, :read_revision, source) do
      note = "# Rollout review\n\n#{text}\nSource #{source} @ #{revision}\n"
      id = :sha256 |> :crypto.hash(note) |> Base.url_encode64(padding: false)
      draft = %{id: id, revision: revision, note: note}
      {:ok, %{state: %{context.agent_state | drive_draft: draft}, draft: draft}}
    end
  end

  def approve(%{id: id, revision: revision} = draft, %{id: id, revision: revision}, drive) do
    with {:ok, status} <- Drive.publish(drive, draft), do: {:ok, %{status: status}}
  end

  def approve(_draft, _approval, _drive), do: {:ok, %{status: :review_mismatch}}

  def probe(context) do
    case Realm.file(context, :snapshot, :create, Drive.note(), "blocked draft") do
      {:error, :permission_denied} -> {:ok, %{status: :read_only}}
      other -> {:error, {:expected_read_only_snapshot, other}}
    end
  end
end
