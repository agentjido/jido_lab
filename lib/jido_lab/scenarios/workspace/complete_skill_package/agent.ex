defmodule Jido.Lab.CompleteSkillPackage.Agent do
  use Jido.Agent, name: "lab_skill_reader"

  alias Jido.AI.Skill
  alias JidoWork.SkillPackage, as: Package

  routes do
    signal_source("/lab/skill-package")

    route "lab.skill.load", as: :load do
      action %{name: name},
        schema: Jido.Joi.object(%{name: Jido.Joi.string()}),
        context: context do
        with {:ok, skill} <- Skill.load(context.roots, name),
             {:ok, resources} <- Package.resource_manifest(context.roots, name) do
          {:ok, %{skill: skill, resources: resources}}
        end
      end

      state(:unchanged)
      reply("lab.skill.loaded", from: output())
    end

    route "lab.skill.read_reference", as: :read_reference do
      action %{name: name, path: path},
        schema: Jido.Joi.object(%{name: Jido.Joi.string(), path: Jido.Joi.string()}),
        context: context do
        case Package.load_resource(context.roots, name, path) do
          {:ok, resource} -> {:ok, %{decision: :read, resource: resource}}
          {:error, :path_traversal_rejected} -> {:ok, %{decision: :outside_package}}
          error -> error
        end
      end

      state(:unchanged)
      reply("lab.skill.reference_checked", from: output())
    end
  end
end
