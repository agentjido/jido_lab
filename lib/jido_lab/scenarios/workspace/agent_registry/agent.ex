defmodule Jido.Lab.AgentRegistry.ReadGuide do
  use Jido.Action,
    name: "read_agent_guide",
    description: "Read the verified agent guide from the current sandbox.",
    schema: Jido.Joi.object(%{}),
    output_schema: Jido.Joi.object(%{guide: Jido.Joi.string()})

  alias Jido.Lab.AgentRegistry.Installer
  alias Jido.Realm.Host, as: Realm

  @impl true
  def run(_input, %{workspace: workspace}) do
    with {:ok, guide} <- Realm.read(workspace, Installer.guide_path()) do
      {:ok, %{guide: String.trim(guide)}}
    end
  end
end

defmodule Jido.Lab.AgentRegistry.WriteDraft do
  use Jido.Action,
    name: "write_draft",
    description: "Write a synthetic draft in the current sandbox.",
    schema: Jido.Joi.object(%{}),
    output_schema: Jido.Joi.object(%{draft: Jido.Joi.string()})

  alias Jido.Realm.Host, as: Realm

  @impl true
  def run(_input, %{workspace: workspace}) do
    with :ok <- Realm.write(workspace, "/draft.txt", "Unapproved draft.") do
      {:ok, %{draft: "/draft.txt"}}
    end
  end
end

defmodule Jido.Lab.AgentRegistry.Agent do
  use Jido.AI.Agent, name: "lab_registry_agent"

  alias Jido.Lab.AgentRegistry.{ReadGuide, WriteDraft}

  ai do
    reasoning Jido.AI.Reasoning.ReAct do
      limits do
        tool_calls(1)
        tool_rounds(1)
        model_calls(2)
        retries(0)
        elapsed_ms(15_000)
      end
    end

    tools do
      action(ReadGuide)
      action(WriteDraft)
    end
  end
end
