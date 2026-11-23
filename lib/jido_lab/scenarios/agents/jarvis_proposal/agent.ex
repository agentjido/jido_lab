defmodule Jido.Lab.JarvisProposal.Agent do
  use Jido.Agent, name: "lab_jarvis_proposal"

  alias Jarvis.Alice.CognitiveProposal

  routes do
    signal_source("/lab/jarvis-proposal")

    route "lab.jarvis.review_proposal", as: :review do
      action %{proposal: proposal}, schema: Jido.Joi.object(%{proposal: Jido.Joi.string()}) do
        {:ok, %{validation: CognitiveProposal.from_output(proposal)}}
      end

      state(:unchanged)
      reply("lab.jarvis.proposal_reviewed", from: output())
    end
  end
end
