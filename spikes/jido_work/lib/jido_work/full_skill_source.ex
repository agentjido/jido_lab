defmodule JidoWork.FullSkillSource do
  @moduledoc """
  Extends the Jido v3 root skill loader with bounded resource loading.

  Root discovery and `SKILL.md` parsing stay owned by `Jido.AI.Skill`. This
  adapter adds the progressive-disclosure resource boundary that the complete
  Jido and Tutor skills need.
  """

  @behaviour Jido.AI.ToolSource

  alias Jido.AI.Skill
  alias JidoWork.{SkillPackage, Workspace}

  def source(roots) when is_list(roots),
    do: {__MODULE__, %{roots: Enum.map(roots, &Path.expand/1)}}

  def catalog(roots) do
    with {:ok, skills} <- Skill.discover(roots) do
      {:ok,
       Enum.map(skills, fn skill ->
         count =
           case SkillPackage.resource_manifest(roots, skill.name) do
             {:ok, resources} -> length(resources)
             _error -> 0
           end

         Map.put(skill, :resource_count, count)
       end)}
    end
  end

  @impl true
  def list_tools(config, context) do
    with {:ok, roots} <- roots(config),
         {:ok, native_tools} <- Skill.list_tools(%{roots: roots}, context) do
      tools =
        Enum.map(native_tools, fn tool ->
          Map.update!(tool, :description, fn description ->
            description <>
              "\nThe result also includes a resource manifest. Use load_skill_resource for referenced files."
          end)
        end)

      {:ok, tools ++ [resource_tool()]}
    end
  end

  @impl true
  def run_tool(%{name: "load_skill", arguments: arguments} = call, config, context) do
    with {:ok, roots} <- roots(config),
         {:ok, loaded} <- Skill.run_tool(call, %{roots: roots}, context),
         {:ok, resources} <- SkillPackage.resource_manifest(roots, loaded.name) do
      result =
        Map.merge(loaded, %{
          resource_root: "priv/skills/#{loaded.name}",
          resources: resources,
          resource_count: length(resources),
          resource_loading:
            "Call load_skill_resource with this skill name and a relative resource path."
        })

      :ok = Workspace.mark_skill_loaded(loaded.name)
      Workspace.record_event("load_skill", arguments, result)
      {:ok, result}
    end
  end

  def run_tool(%{name: "load_skill_resource", arguments: arguments}, config, _context) do
    with {:ok, roots} <- roots(config),
         {:ok, name} <- required_string(arguments, :name),
         {:ok, path} <- required_string(arguments, :path),
         {:ok, result} <- SkillPackage.load_resource(roots, name, path) do
      :ok = Workspace.mark_skill_resource_loaded(name, path)
      Workspace.record_event("load_skill_resource", arguments, result)
      {:ok, result}
    else
      {:error, reason} = error ->
        Workspace.record_event("load_skill_resource", arguments, error)
        {:error, %{type: :skill_resource_error, reason: reason}}
    end
  end

  def run_tool(%{name: name}, _config, _context), do: {:error, {:unknown_skill_tool, name}}
  def run_tool(_call, _config, _context), do: {:error, :invalid_skill_tool_call}

  defp resource_tool do
    %{
      name: "load_skill_resource",
      description: """
      Load one UTF-8 text file from an active skill package. Use the relative path from the
      resource manifest returned by load_skill. This tool rejects absolute paths, traversal,
      symlinks, non-text files, and files larger than #{SkillPackage.max_text_bytes()} bytes.
      """,
      parameter_schema: [
        name: [type: :string, required: true, doc: "Exact loaded skill name"],
        path: [type: :string, required: true, doc: "Relative resource path from the manifest"]
      ]
    }
  end

  defp roots(%{roots: roots}) when is_list(roots), do: {:ok, roots}
  defp roots(%{"roots" => roots}) when is_list(roots), do: {:ok, roots}
  defp roots(_config), do: {:error, :invalid_skill_roots}

  defp required_string(arguments, key) when is_map(arguments) do
    case Map.get(arguments, key, Map.get(arguments, Atom.to_string(key))) do
      value when is_binary(value) and value != "" -> {:ok, value}
      _other -> {:error, {:invalid_argument, key}}
    end
  end
end
