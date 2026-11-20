defmodule JidoLab.Scenarios.CompareCapture do
  use JidoLab.Scenario, sources: ["../workspace.ex"]

  alias Jido.{VFS, Workspace}
  alias JidoLab.Workspace, as: LabWorkspace

  @impl true
  def definition do
    %{
      id: "compare-capture",
      packages: ~w(jido_workspace jido_vfs),
      chapter: "Workspace",
      group: "File state",
      title: "Compare a capture with a live file",
      description: "Capture a workspace, edit its live file, then compare the two versions.",
      guide: """
      Capture the Workspace before editing the live file. The last step reads
      both versions and checks that the capture still contains the original bytes.
      """,
      fields: [
        %{id: "input", label: "Original contents", default: "Original report"},
        %{id: "edit", label: "Revised contents", default: "Revised report"}
      ]
    }
  end

  @impl true
  def setup(%{"input" => input, "edit" => input}), do: {:error, "Enter two different versions."}

  def setup(%{"edit" => edit} = config) do
    with {:ok, state} <- LabWorkspace.setup(config), do: {:ok, Map.put(state, :edit, edit)}
  end

  @impl true
  defdelegate commands(), to: LabWorkspace

  @impl true
  defdelegate close(state), to: LabWorkspace

  @impl true
  def steps do
    [
      {"Capture the workspace", &capture/1},
      {"Edit the live file", &edit/1},
      {"Compare both versions", &compare/1}
    ]
  end

  defp capture(state) do
    with {:ok, capture, _revision} <- Workspace.capture(state.workspace) do
      {:ok, Map.put(state, :capture, capture), [{"Captured input", state.input}]}
    end
  end

  defp edit(state) do
    with :ok <- Workspace.write(state.workspace, "/input.txt", state.edit) do
      {:ok, state, [{"Live input", state.edit}]}
    end
  end

  defp compare(state) do
    with {:ok, original} <- VFS.read(state.capture, "input.txt"),
         {:ok, live} <- Workspace.read(state.workspace, "/input.txt") do
      if original == state.input and live == state.edit do
        {:ok, state, [{"Captured input", original}, {"Live input", live}]}
      else
        {:error, {:unexpected_versions, original, live}}
      end
    end
  end
end
