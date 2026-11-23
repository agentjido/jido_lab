defmodule Jido.Lab.Section9RolePolicy.Agent do
  use Jido.Agent, name: "lab_section9_evaluator"

  alias Section9.Proposal

  routes do
    signal_source("/lab/section9")

    route "lab.section9.evaluate_proposal", as: :evaluate do
      action %{proposal: proposal}, schema: Jido.Joi.object(%{proposal: Jido.Joi.map()}) do
        {:ok, %{validation: Proposal.validate(:evaluator, proposal)}}
      end

      state(:unchanged)
      reply("lab.section9.proposal_evaluated", from: output())
    end
  end
end
