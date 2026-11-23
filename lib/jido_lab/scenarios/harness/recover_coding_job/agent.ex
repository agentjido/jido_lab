defmodule Jido.Lab.RecoverCodingJob.Agent do
  use Jido.Agent, name: "lab_recover_coding_job"

  alias Jido.Lab.RecoverCodingJob.Job

  routes do
    signal_source("/lab/coding-job")

    route "lab.coding_job.stage", as: :stage do
      action input,
        schema:
          Jido.Joi.object(%{
            id: Jido.Joi.string(),
            artifact: Jido.Joi.string(),
            artifact_digest: Jido.Joi.string()
          }) do
        Jido.Lab.RecoverCodingJob.Agent.persist(Job.Jido.Stage, input)
      end

      state(:unchanged)
      reply("lab.coding_job.staged", from: output())
    end

    route "lab.coding_job.accept", as: :accept do
      action input,
        schema:
          Jido.Joi.object(%{
            id: Jido.Joi.string(),
            reviewed_revision: Jido.Joi.string(),
            reviewed_digest: Jido.Joi.string()
          }) do
        Jido.Lab.RecoverCodingJob.Agent.persist(Job.Jido.Accept, input)
      end

      state(:unchanged)
      reply("lab.coding_job.accepted", from: output())
    end
  end

  def persist(action, params) do
    case Jido.Exec.run(action, params, %{}, max_attempts: 1) do
      {:ok, %{result: result}} ->
        {:ok, Map.take(result, [:status, :artifact, :artifact_digest])}

      {:error, reason} ->
        {:error, Jido.Error.execution_error("Job update rejected", reason: reason)}
    end
  end
end
