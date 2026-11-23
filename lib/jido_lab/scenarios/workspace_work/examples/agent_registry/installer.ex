defmodule Jido.Lab.AgentRegistry.Installer do
  alias Jido.Realm.Host, as: Realm

  @manifest_path "/agent-manifest.json"
  @instructions_path "/agent-instructions.txt"
  @guide_path "/agent-guide.txt"

  @external_resource Path.join(__DIR__, @manifest_path)
  @external_resource Path.join(__DIR__, @instructions_path)
  @external_resource Path.join(__DIR__, @guide_path)
  @manifest File.read!(Path.join(__DIR__, @manifest_path))
  @files Map.new([@instructions_path, @guide_path], &{&1, File.read!(Path.join(__DIR__, &1))})

  def guide_path, do: @guide_path

  def fixture_files(:fixed), do: @files
  def fixture_files(:modified), do: Map.put(@files, @guide_path, "Modified guide.")

  def install(workspace, files) do
    %{"files" => expected} = Jason.decode!(@manifest)

    with :ok <- verify_files(files, expected),
         :ok <-
           Enum.reduce_while(files, :ok, fn {path, bytes}, :ok ->
             case Realm.write(workspace, path, bytes) do
               :ok -> {:cont, :ok}
               {:error, _reason} = error -> {:halt, error}
             end
           end) do
      Realm.write(workspace, @manifest_path, @manifest)
    end
  end

  def inspect_install(workspace) do
    with {:ok, @manifest} <- Realm.read(workspace, @manifest_path),
         manifest = Jason.decode!(@manifest),
         {:ok, files} <- read_files(workspace, Map.keys(manifest["files"])),
         :ok <- verify_files(files, manifest["files"]) do
      {:ok,
       %{
         files: Map.new(files, fn {path, bytes} -> {path, checksum(bytes)} end),
         instructions: Map.fetch!(files, @instructions_path),
         tools: manifest["tools"],
         version: manifest["version"]
       }}
    else
      {:ok, _other_manifest} -> {:error, :wrong_installed_manifest}
      {:error, _reason} = error -> error
    end
  end

  defp read_files(workspace, paths) do
    Enum.reduce_while(paths, {:ok, %{}}, fn path, {:ok, files} ->
      case Realm.read(workspace, path) do
        {:ok, bytes} -> {:cont, {:ok, Map.put(files, path, bytes)}}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end

  defp verify_files(files, expected) do
    if Enum.sort(Map.keys(files)) == Enum.sort(Map.keys(expected)) do
      Enum.reduce_while(expected, :ok, fn {path, digest}, :ok ->
        if checksum(Map.fetch!(files, path)) == digest,
          do: {:cont, :ok},
          else: {:halt, {:error, {:checksum_mismatch, path}}}
      end)
    else
      {:error, :unexpected_manifest_files}
    end
  end

  defp checksum(bytes), do: Base.encode16(:crypto.hash(:sha256, bytes), case: :lower)
end
