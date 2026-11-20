defmodule JidoWork.SkillPackage do
  @moduledoc "Lists and reads bounded text resources from an Agent Skill package."

  alias Jido.AI.Skill

  @max_resources 500
  @max_text_bytes 262_144

  def max_text_bytes, do: @max_text_bytes

  def load_resource(roots, name, path) do
    with {:ok, skill_dir} <- skill_directory(roots, name),
         {:ok, full_path} <- safe_resource_path(skill_dir, path),
         {:ok, stat} <- File.lstat(full_path),
         :ok <- regular_file(stat),
         :ok <- within_size(stat.size),
         {:ok, content} <- File.read(full_path),
         :ok <- valid_text(content) do
      {:ok, %{name: name, path: path, content: content, bytes: byte_size(content)}}
    end
  end

  def resource_manifest(roots, name) do
    with {:ok, skill_dir} <- skill_directory(roots, name) do
      resources =
        skill_dir
        |> Path.join("**/*")
        |> Path.wildcard()
        |> Enum.reduce([], fn path, entries ->
          case File.lstat(path) do
            {:ok, %File.Stat{type: :regular, size: size}} ->
              relative = Path.relative_to(path, skill_dir)

              if relative == "SKILL.md" do
                entries
              else
                [%{path: relative, bytes: size, type: resource_type(relative)} | entries]
              end

            _other ->
              entries
          end
        end)
        |> Enum.sort_by(& &1.path)

      if length(resources) <= @max_resources,
        do: {:ok, resources},
        else: {:error, {:too_many_resources, length(resources), @max_resources}}
    end
  end

  defp skill_directory(roots, name) do
    with {:ok, skills} <- Skill.discover(roots),
         true <- Enum.any?(skills, &(&1.name == name)) do
      case Enum.find_value(roots, fn root ->
             directory = Path.join(root, name)
             if File.regular?(Path.join(directory, "SKILL.md")), do: directory
           end) do
        nil -> {:error, {:unknown_skill, name}}
        directory -> {:ok, directory}
      end
    else
      false -> {:error, {:unknown_skill, name}}
      {:error, reason} -> {:error, reason}
    end
  end

  defp safe_resource_path(skill_dir, path) do
    parts = Path.split(path)

    cond do
      Path.type(path) != :relative ->
        {:error, :absolute_path_rejected}

      parts == [] or Enum.any?(parts, &(&1 in [".", "..", ""])) ->
        {:error, :path_traversal_rejected}

      true ->
        walk_regular_path(skill_dir, parts)
    end
  end

  defp walk_regular_path(root, parts) do
    Enum.reduce_while(parts, {:ok, root}, fn part, {:ok, current} ->
      next = Path.join(current, part)

      case File.lstat(next) do
        {:ok, %File.Stat{type: :symlink}} -> {:halt, {:error, :symlink_rejected}}
        {:ok, _stat} -> {:cont, {:ok, next}}
        {:error, reason} -> {:halt, {:error, {:resource_unavailable, reason}}}
      end
    end)
  end

  defp regular_file(%File.Stat{type: :regular}), do: :ok
  defp regular_file(_stat), do: {:error, :not_a_regular_file}

  defp within_size(size) when size <= @max_text_bytes, do: :ok
  defp within_size(size), do: {:error, {:resource_too_large, size, @max_text_bytes}}

  defp valid_text(content) do
    if String.valid?(content), do: :ok, else: {:error, :resource_is_not_utf8_text}
  end

  defp resource_type("references/" <> _rest), do: :reference
  defp resource_type("scripts/" <> _rest), do: :script
  defp resource_type("assets/" <> _rest), do: :asset
  defp resource_type(_path), do: :resource
end
