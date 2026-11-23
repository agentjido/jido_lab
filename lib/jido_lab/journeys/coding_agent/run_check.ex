defmodule Jido.Lab.Journeys.CodingAgent.RunCheck do
  @moduledoc "Runs a host-approved check with optional source and request identity."

  alias Jido.Joi
  alias Jido.Realm

  use Jido.Action,
    name: "run_named_check",
    schema:
      Joi.object(%{
        source_ref: Joi.string() |> Joi.optional(),
        request_id: Joi.string() |> Joi.optional(),
        mode: Joi.enum([:sync, :background]) |> Joi.optional()
      })

  @impl true
  def run(params, context) do
    options = params |> Map.take([:source_ref, :request_id, :mode]) |> Map.to_list()

    case Realm.exec(context, :work, {:command, :regression, %{}}, options) do
      {:error, reason} when reason in [:stale_source, :request_conflict] ->
        {:ok, %{status: reason}}

      result ->
        result
    end
  end
end
