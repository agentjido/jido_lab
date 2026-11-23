defmodule Jido.Lab.ReceiptReader.Model do
  @behaviour Jido.AI.InferenceClient

  alias ReqLLM.{Context, Response}

  @north "a2415e0d1c7e8e57d026ec05f5df6cad29290ec6a0e1e2d1f9ced45d5263ec47"
  @cedar "2b6228c831d397d4669d274fdfd41609d5428cd12252db58176301106e257c43"

  @impl true
  def generate_object(model, context, schema, opts) do
    with [%{role: :user, content: [_, %{type: :image, data: png, media_type: "image/png"}]}] <-
           Context.to_list(context),
         %{"required" => ["merchant", "date", "currency", "total_cents"]} <- schema,
         {:ok, data} <- receipt(Base.encode16(:crypto.hash(:sha256, png), case: :lower)) do
      object = if opts[:fixture] == :incomplete, do: Map.delete(data, "currency"), else: data

      {:ok,
       %Response{
         id: "lab-receipt-fixture",
         model: model,
         context: context,
         finish_reason: :stop,
         message: Context.assistant(Jason.encode!(object)),
         object: object
       }}
    else
      _ -> {:error, :unexpected_receipt_request}
    end
  end

  defp receipt(@north) do
    {:ok,
     %{
       "merchant" => "North Market",
       "date" => "2026-04-17",
       "currency" => "USD",
       "total_cents" => 2465
     }}
  end

  defp receipt(@cedar) do
    {:ok,
     %{
       "merchant" => "Cedar Cafe",
       "date" => "2026-05-08",
       "currency" => "CAD",
       "total_cents" => 1890
     }}
  end

  defp receipt(_), do: {:error, :unknown_fixture}

  for {name, arity} <- Jido.AI.InferenceClient.behaviour_info(:callbacks),
      name != :generate_object do
    @impl true
    def unquote(name)(unquote_splicing(Macro.generate_arguments(arity, __MODULE__))),
      do: {:error, :unsupported_fixture_operation}
  end
end
