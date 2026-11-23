defmodule Jido.Lab.IndependentPatchAcceptance.Agent do
  use Jido.Agent, name: "lab_independent_patch_acceptance"

  alias Jido.Lab.IndependentPatchAcceptance.Verdict

  routes do
    signal_source("/lab/patch-acceptance")

    route "lab.patch_acceptance.record", as: :record do
      action input,
        schema: Jido.Joi.object(%{commit_sha: Jido.Joi.string(), accepted: Jido.Joi.boolean()}) do
        case Jido.Exec.run(Verdict.Jido.Record, input, %{}, max_attempts: 1) do
          {:ok, %{result: record}} ->
            {:ok, %{id: record.id}}

          {:error, reason} ->
            {:error, Jido.Error.execution_error("Verdict write failed", reason: reason)}
        end
      end

      state(:unchanged)
      reply("lab.patch_acceptance.recorded", from: output())
    end
  end
end
