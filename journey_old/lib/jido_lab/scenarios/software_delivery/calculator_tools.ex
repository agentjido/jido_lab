defmodule Jido.Lab.CalculatorRepair.CalculatorTools do
  @moduledoc "Tools for one skill-guided repair in the Lab's in-memory Workspace."

  @behaviour Jido.AI.ToolSource

  alias Jido.AI.Skill
  alias Jido.Shell.Agent, as: Shell
  alias Jido.VFS
  alias Jido.VFS.Adapter.InMemory

  @relative_path "lib/calculator.ex"
  @path "/" <> @relative_path
  @command "cat " <> @path
  @skill "jido"
  @reference "references/commands.md"
  @skill_marker ".lab/skill-loaded"
  @reference_marker ".lab/reference-loaded"
  @subtraction "left - right"
  @multiplication "left * right"
  @addition "left + right"

  def path, do: @path
  def command, do: @command
  def reference, do: @reference

  def broken_source("subtraction"), do: calculator(@subtraction)
  def broken_source("multiplication"), do: calculator(@multiplication)
  def repaired_source, do: calculator(@addition)

  def source(id, shell), do: {__MODULE__, %{id: id, shell: shell}}

  def read_with_shell(shell), do: Shell.run(shell, @command, timeout: 5_000)

  @impl true
  def list_tools(_config, context) do
    with {:ok, skill_tools} <- Skill.list_tools(%{roots: [skill_root()]}, context) do
      {:ok,
       skill_tools ++
         [
           tool("load_skill_resource", "Load the command reference for the jido skill", [
             :name,
             :path
           ]),
           tool("read_file", "Read the VFS calculator", [:path]),
           tool("edit_file", "Replace one checked expression in the VFS calculator", [
             :path,
             :old_text,
             :new_text
           ]),
           tool("run_shell", "Run cat on the VFS calculator through Jido Shell", [:command])
         ]}
    end
  end

  @impl true
  def run_tool(%{name: "load_skill"} = call, %{id: id}, context) do
    with {:ok, skill} <- Skill.run_tool(call, %{roots: [skill_root()]}, context),
         :ok <- VFS.write(filesystem(id), @skill_marker, @skill) do
      {:ok, skill}
    end
  end

  def run_tool(
        %{name: "load_skill_resource", arguments: %{name: @skill, path: @reference}},
        %{id: id},
        _context
      ) do
    fs = filesystem(id)

    with :ok <- require_marker(fs, @skill_marker, @skill, :load_skill_first),
         {:ok, text} <- File.read(Path.join([skill_root(), @skill, @reference])),
         :ok <- VFS.write(fs, @reference_marker, @reference) do
      {:ok, %{path: @reference, text: text}}
    end
  end

  def run_tool(%{name: "read_file", arguments: %{path: @path}}, %{id: id}, _context) do
    with {:ok, content} <- VFS.read(filesystem(id), @relative_path), do: {:ok, %{source: content}}
  end

  def run_tool(
        %{
          name: "edit_file",
          arguments: %{path: @path, old_text: old, new_text: @addition}
        },
        %{id: id},
        _context
      )
      when old in [@subtraction, @multiplication] do
    fs = filesystem(id)
    original = calculator(old)

    with :ok <- require_marker(fs, @reference_marker, @reference, :load_skill_reference_first),
         {:ok, ^original} <- VFS.read(fs, @relative_path),
         :ok <- VFS.write(fs, @relative_path, repaired_source()) do
      {:ok, %{path: @path, replaced: old, replacement: @addition}}
    else
      {:ok, _other_source} -> {:error, :calculator_source_does_not_match}
      {:error, _reason} = error -> error
    end
  end

  def run_tool(
        %{name: "run_shell", arguments: %{command: @command}},
        %{shell: shell},
        _context
      ) do
    with {:ok, output} <- read_with_shell(shell), do: {:ok, %{command: @command, output: output}}
  end

  def run_tool(_call, _config, _context), do: {:error, :unsupported_calculator_operation}

  defp filesystem(id), do: VFS.configure!(InMemory, name: id)
  defp skill_root, do: Application.app_dir(:jido_lab, "priv/jido_work/skills")

  defp require_marker(fs, path, expected, error) do
    case VFS.read(fs, path) do
      {:ok, ^expected} -> :ok
      _result -> {:error, error}
    end
  end

  defp tool(name, description, parameters) do
    %{
      name: name,
      description: description,
      parameter_schema: Enum.map(parameters, &{&1, [type: :string, required: true]})
    }
  end

  defp calculator(expression) do
    """
    defmodule VfsCalculator do
      def add(left, right), do: #{expression}
    end
    """
  end
end
