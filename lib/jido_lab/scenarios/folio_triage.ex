defmodule JidoLab.Scenarios.FolioTriage do
  use JidoLab.Scenario

  defmodule Project do
    use Ash.Resource, domain: JidoLab.Scenarios.FolioTriage.Domain, data_layer: Ash.DataLayer.Ets

    attributes do
      uuid_primary_key(:id)
      attribute(:title, :string, allow_nil?: false, public?: true)
    end

    actions do
      defaults([:read, :destroy, create: [:title]])
    end

    relationships do
      has_many(:items, JidoLab.Scenarios.FolioTriage.Item)
    end
  end

  defmodule Item do
    use Ash.Resource,
      domain: JidoLab.Scenarios.FolioTriage.Domain,
      data_layer: Ash.DataLayer.Ets,
      extensions: [AshJido]

    attributes do
      uuid_primary_key(:id)
      attribute(:title, :string, allow_nil?: false, public?: true)
    end

    relationships do
      belongs_to(:project, Project, public?: true)
    end

    actions do
      defaults([:read, :destroy, create: [:title]])

      update :triage do
        argument(:project_id, :uuid, allow_nil?: false)
        change(set_attribute(:project_id, arg(:project_id)))
      end
    end

    jido do
      action(:triage)
    end
  end

  defmodule Domain do
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      resource(Project)
      resource(Item)
    end
  end

  @impl true
  def definition do
    %{
      id: "ash-folio",
      packages: ~w(ash ash_jido jido),
      chapter: "AshJido",
      group: "Relationships",
      title: "Move a Folio inbox item into a project",
      description:
        "Use a generated AshJido action to assign an item, then read the Ash relationship.",
      fields: [%{id: "title", label: "Inbox item", default: "Review the spring catalog"}]
    }
  end

  @impl true
  def setup(%{"title" => title}) do
    with {:ok, project} <- Ash.create(Project, %{title: "Catalog refresh"}) do
      case Ash.create(Item, %{title: title}) do
        {:ok, item} ->
          {:ok, %{project: project, item: item}}

        {:error, _} = error ->
          Ash.destroy(project)
          error
      end
    end
  end

  @impl true
  def steps do
    [
      {"Check the inbox item", &check_inbox/1},
      {"Run the generated triage action", &triage/1},
      {"Verify the project relationship", &verify/1}
    ]
  end

  @impl true
  def commands, do: []

  @impl true
  def close(state) do
    item_result = Ash.destroy(state.item)
    project_result = Ash.destroy(state.project)
    with :ok <- item_result, do: project_result
  end

  defp check_inbox(state) do
    case Ash.get(Item, state.item.id) do
      {:ok, %{project_id: nil, title: title}} -> {:ok, state, [{"Unassigned item", title}]}
      result -> {:error, {:expected_unassigned_item, result}}
    end
  end

  defp triage(state) do
    project_id = state.project.id

    case Jido.Exec.run(Item.Jido.Triage, %{id: state.item.id, project_id: project_id}, %{},
           max_attempts: 1
         ) do
      {:ok, %{result: %{project_id: ^project_id}}} ->
        {:ok, state, [{"Assigned project", state.project.title}]}

      result ->
        {:error, {:unexpected_triage_result, result}}
    end
  end

  defp verify(state) do
    item_id = state.item.id

    case Ash.get(Project, state.project.id, load: [:items]) do
      {:ok, %{items: [%{id: ^item_id, title: title}]}} ->
        {:ok, state, [{"Project", state.project.title}, {"Project item", title}]}

      result ->
        {:error, {:unexpected_project_relationship, result}}
    end
  end
end
