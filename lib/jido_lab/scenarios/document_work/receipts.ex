defmodule Jido.Lab.Journeys.DocumentWork.Receipts do
  alias Jido.AI.InferenceClient.Selection
  alias ReqLLM.{Context, Message.ContentPart, Response}

  @fields ~w(merchant date currency total_cents)
  @object_schema %{
    "type" => "object",
    "required" => @fields,
    "properties" => %{
      "merchant" => %{"type" => "string"},
      "date" => %{"type" => "string", "format" => "date"},
      "currency" => %{"type" => "string", "pattern" => "^[A-Z]{3}$"},
      "total_cents" => %{"type" => "integer", "minimum" => 0}
    }
  }

  def extract(%{image: image, mode: mode}, model) do
    client = Selection.client!(%{jido_ai_inference_client: model})
    prompt = "Read the merchant, date, currency, and total in cents from this receipt."
    context = Context.new([Context.user([ContentPart.text(prompt), ContentPart.image(image)])])

    with {:ok, response} <-
           client.generate_object("lab:receipt-reader", context, @object_schema, fixture: mode),
         {:ok, receipt} <- validate(Response.object(response)) do
      {:ok, %{receipt: receipt}}
    else
      {:error, reason} ->
        {:error, Jido.Error.execution_error("Invalid receipt response", reason: reason)}
    end
  end

  defp validate(receipt) do
    schema =
      Zoi.object(%{
        "merchant" => Zoi.string() |> Zoi.min(1),
        "date" => Zoi.string(),
        "currency" => Zoi.string() |> Zoi.regex(~r/\A[A-Z]{3}\z/),
        "total_cents" => Zoi.integer() |> Zoi.min(0)
      })

    with {:ok, data} <- Zoi.parse(schema, receipt),
         {:ok, _date} <- Date.from_iso8601(data["date"]) do
      {:ok, data}
    end
  end
end
