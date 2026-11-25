defmodule Jido.Lab.Goliath.EvidenceWorker do
  @moduledoc "One of the workers that receives the evidence broadcast."

  alias Jido.{Joi, Signal}

  use Jido.Agent, name: "goliath_evidence_worker"

  state do
    schema(Joi.object(%{desk: Joi.string(), processed: Joi.integer() |> Joi.default(0)}))
  end

  routes do
    signal_source("/lab/goliath/evidence")

    route "goliath.evidence.collect", as: :collect do
      action %{incident_id: id},
        schema: Joi.object(%{incident_id: Joi.string()}),
        context: context do
        state = context.agent_state

        receipt =
          Signal.new!("goliath.evidence.collected", %{incident_id: id, desk: state.desk},
            source: "/lab/goliath/evidence"
          )

        {:ok, %{state | processed: state.processed + 1}, [emit(receipt)]}
      end
    end
  end
end

defmodule Jido.Lab.Goliath.AuditDesk do
  @moduledoc "Turns evidence receipts into audit signals for the root Agent."

  alias Jido.Signal

  use Jido.Agent, name: "goliath_audit_desk"

  routes do
    route "goliath.evidence.collected" do
      transform %Signal{data: evidence} do
        Signal.new("goliath.audit.recorded", evidence, source: "/lab/goliath/audit")
      end
    end
  end
end
