defmodule Jido.Lab.ReadOnly.Agent do
  use Jido.Agent, name: "lab_read_only_workspace"

  alias Jido.Lab.Workspace
  alias Jido.Realm.Host.Error

  routes do
    signal_source("/lab/read-only")

    route "lab.workspace.command", as: :command do
      action %{command: command},
        schema: Jido.Joi.object(%{command: Jido.Joi.string()}),
        context: context do
        case Workspace.execute(context.workspace, command) do
          {:error, %Error{code: :policy_denied}} -> {:ok, %{decision: :denied}}
          result -> {:error, {:expected_policy_denial, result}}
        end
      end

      state(:unchanged)
      reply("lab.workspace.command_checked", from: output())
    end
  end
end
