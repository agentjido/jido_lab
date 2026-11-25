defmodule Jido.Lab.Journeys.CodingAgent.RunCheck do
  @moduledoc "Runs a host-approved check with optional source and request identity."

  alias Jido.Joi
  alias Jido.Realm

  use Jido.Action,
    name: "run_named_check",
    description: "Run the host-approved regression check with the given source and request ID.",
    schema:
      Joi.object(%{
        name: Joi.string() |> Joi.optional(),
        revision: Joi.string() |> Joi.optional(),
        source_ref: Joi.string() |> Joi.optional(),
        request_id: Joi.string() |> Joi.optional(),
        mode: Joi.enum([sync: "sync", background: "background"], coerce: true) |> Joi.optional()
      })

  @impl true
  def run(%{name: name}, _context) when is_binary(name) and name != "regression",
    do: {:ok, %{status: :unknown_check}}

  def run(params, context) do
    options = params |> Map.take([:source_ref, :request_id, :mode]) |> Map.to_list()
    arguments = Map.take(params, [:revision])

    case Realm.exec(context, :work, {:command, :regression, arguments}, options) do
      {:ok, %{status: :failed, value: {:error, :stale_source}}} ->
        {:ok, %{status: :stale_source}}

      {:error, reason} when reason in [:stale_source, :request_conflict] ->
        {:ok, %{status: reason}}

      result ->
        result
    end
  end
end
