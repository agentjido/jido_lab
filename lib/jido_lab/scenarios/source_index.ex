defmodule JidoLab.Scenarios.SourceIndex do
  use JidoLab.Scenario, sources: ["../workspace.ex"]

  alias Jido.Workspace
  alias JidoLab.Workspace, as: LabWorkspace

  @fixtures [
    {"/listing.ex", "defmodule Listing do\nend\n", :Listing},
    {"/project.ex", "defmodule Project do\nend\n", :Project}
  ]

  @impl true
  def definition do
    %{
      id: "workspace-source-index",
      packages: ~w(jido_workspace jido_vfs),
      chapter: "Workspace",
      group: "Local artifacts",
      title: "Index Elixir source in a workspace",
      description: "Read a small code corpus and save a module index as a workspace artifact.",
      fields: [
        %{
          id: "scope",
          label: "Include",
          default: "all files",
          choices: ["all files", "listing only"]
        }
      ]
    }
  end

  @impl true
  def setup(%{"scope" => scope}) do
    with {:ok, workspace} <- Workspace.open(policy: :full_access) do
      case Enum.reduce_while(@fixtures, :ok, fn {path, source, _}, :ok ->
             case Workspace.write(workspace, path, source) do
               :ok -> {:cont, :ok}
               error -> {:halt, error}
             end
           end) do
        :ok ->
          {:ok, %{workspace: workspace, scope: scope}}

        error ->
          Workspace.close(workspace)
          error
      end
    end
  end

  @impl true
  def steps do
    [
      {"List fixture source", &list/1},
      {"Build the module index", &index/1},
      {"Read back the index", &verify/1}
    ]
  end

  @impl true
  def commands, do: [{"list", "List files", &list/1}]

  @impl true
  defdelegate close(state), to: LabWorkspace

  defp list(state) do
    with {:ok, entries} <- Workspace.list(state.workspace) do
      {:ok, state, [{"Paths", Enum.map_join(entries, "\n", & &1.path)}]}
    end
  end

  defp index(state) do
    with {:ok, entries} <- Workspace.list(state.workspace),
         paths = for(%{kind: :file, path: path} <- entries, Path.extname(path) == ".ex", do: path),
         paths =
           if(state.scope == "listing only",
             do: Enum.filter(paths, &(&1 == "/listing.ex")),
             else: paths
           ),
         {:ok, rows} <- index_files(state.workspace, paths),
         content = Enum.join(rows, "\n"),
         :ok <- Workspace.write(state.workspace, "/module-index.txt", content) do
      {:ok, state, [{"Index rows", content}]}
    end
  end

  defp index_files(workspace, paths) do
    Enum.reduce_while(paths, {:ok, []}, fn path, {:ok, rows} ->
      with {:ok, source} <- Workspace.read(workspace, path),
           {:ok, {:defmodule, _, [{:__aliases__, _, parts}, _]}} <-
             Code.string_to_quoted(source, existing_atoms_only: true) do
        {:cont, {:ok, ["#{Enum.join(parts, ".")} #{path}" | rows]}}
      else
        result -> {:halt, {:error, {:cannot_index, path, result}}}
      end
    end)
    |> case do
      {:ok, rows} -> {:ok, Enum.reverse(rows)}
      error -> error
    end
  end

  defp verify(state) do
    fixtures = if state.scope == "listing only", do: Enum.take(@fixtures, 1), else: @fixtures
    expected = Enum.map_join(fixtures, "\n", fn {path, _, name} -> "#{name} #{path}" end)

    case Workspace.read(state.workspace, "/module-index.txt") do
      {:ok, ^expected} -> {:ok, state, [{"Module index", expected}]}
      result -> {:error, {:unexpected_index, result}}
    end
  end
end
