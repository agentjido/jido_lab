defmodule Jido.Lab.CompareCapture do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../../../workspace.ex"]

  alias Jido.Lab.Journeys.DocumentWork.Agent

  alias Jido.Realm.Host, as: Realm
  alias Jido.VFS
  alias Jido.Lab.Workspace, as: LabWorkspace
  alias Jido.Lab.Runtime

  @impl true
  def definition do
    %{
      id: "compare-capture",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.workspace.edit_input")
      },
      packages: ~w(jido jido_realm jido_vfs),
      summary: "Capture a workspace, edit its live file, then compare the two versions.",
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
    with {:ok, capture, _revision} <- Realm.capture(state.workspace) do
      {:ok, Map.put(state, :capture, capture), [{"Captured input", state.input}]}
    end
  end

  defp edit(state) do
    signal = Agent.edit_signal!(%{text: state.edit})

    with {:ok, %{text: text}} <-
           Agent.with_fixture(fn agent ->
             Runtime.call(agent, signal, context: %{workspace: state.workspace})
           end) do
      {:ok, state, [{"Input signal", signal.type}, {"Live input", text}]}
    end
  end

  defp compare(state) do
    with {:ok, original} <- VFS.read(state.capture, "input.txt"),
         {:ok, live} <- Realm.read(state.workspace, "/input.txt") do
      if original == state.input and live == state.edit do
        {:ok, state, [{"Captured input", original}, {"Live input", live}]}
      else
        {:error, {:unexpected_versions, original, live}}
      end
    end
  end
end
