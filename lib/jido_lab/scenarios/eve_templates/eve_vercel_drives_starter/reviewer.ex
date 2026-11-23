defmodule Jido.Lab.EveTemplates.EveVercelDrivesStarter.Reviewer do
  use Jido.Agent,
    name: "lab_shared_drive_snapshot_reviewer",
    plugins: [Jido.Realm.Plugin]

  alias Jido.Lab.EveTemplates.EveVercelDrivesStarter.Drive
  alias Jido.Realm

  state do
    schema(Jido.Joi.object(%{draft: Jido.Joi.map() |> Jido.Joi.default(%{})}))
  end

  realms do
    realm(:snapshot, profile: :files)
  end

  routes do
    signal_source("/lab/shared-drive")

    route "lab.shared_drive.stage", as: :stage do
      action %{},
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), draft: Jido.Joi.map()}) do
        __MODULE__.stage(context)
      end

      state(from: output(:state))
      reply("lab.shared_drive.draft", from: output(:draft))
    end

    route "lab.shared_drive.approve", as: :approve do
      action input,
        schema: Jido.Joi.object(%{id: Jido.Joi.string(), revision: Jido.Joi.string()}),
        context: context do
        __MODULE__.approve(context.agent_state.draft, input, context.drive)
      end

      state(:unchanged)
      reply("lab.shared_drive.approved", from: output())
    end

    route "lab.shared_drive.probe_snapshot", as: :probe do
      action %{}, context: context do
        __MODULE__.probe(context)
      end

      state(:unchanged)
      reply("lab.shared_drive.snapshot_access", from: output())
    end
  end

  def stage(context) do
    source = Drive.source()

    with {:ok, %{content: text, revision: revision}} <-
           Realm.file(context, :snapshot, :read_revision, source) do
      note = "# Rollout review\n\n#{text}\nSource #{source} @ #{revision}\n"
      id = :sha256 |> :crypto.hash(note) |> Base.url_encode64(padding: false)
      draft = %{id: id, revision: revision, note: note}
      {:ok, %{state: %{context.agent_state | draft: draft}, draft: draft}}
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
