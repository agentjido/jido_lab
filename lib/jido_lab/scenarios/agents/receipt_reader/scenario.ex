defmodule Jido.Lab.ReceiptReader do
  use Jido.Lab.Scenario

  alias Jido.AI.InferenceClient.Selection
  alias Jido.Lab.Runtime
  alias Jido.Lab.ReceiptReader.Model
  alias ReqLLM.{Context, Message.ContentPart, Response}

  @north Path.join(__DIR__, "north-market.png")
  @cedar Path.join(__DIR__, "cedar-cafe.png")
  @external_resource @north
  @external_resource @cedar

  @fixtures [
    {File.read!(@north),
     %{
       "merchant" => "North Market",
       "date" => "2026-04-17",
       "currency" => "USD",
       "total_cents" => 2465
     }},
    {File.read!(@cedar),
     %{
       "merchant" => "Cedar Cafe",
       "date" => "2026-05-08",
       "currency" => "CAD",
       "total_cents" => 1890
     }}
  ]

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

  defmodule Agent do
    use Jido.Agent, name: "lab_receipt_reader"

    routes do
      signal_source("/lab/receipt-reader")

      route "lab.receipt_reader.extract", as: :extract do
        action input,
          schema: Jido.Joi.object(%{image: Jido.Joi.string(), mode: Jido.Joi.atom()}) do
          Jido.Lab.ReceiptReader.extract(input)
        end

        state(:unchanged)
        reply("lab.receipt_reader.extracted", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "receipt-reader",
      primary_agent: %{
        module: Jido.Lab.ReceiptReader.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "Validate and score structured receipt fields from a scripted multimodal request.",
      packages: ~w(jido),
      fixture: "Two PNG receipts and a scripted Jido AI inference client"
    }
  end

  @impl true
  def steps, do: [{"Read two receipt images and score the fields", &prove/1}]

  def exercise(mode) do
    Runtime.with_agent(Agent, fn agent ->
      Enum.reduce_while(@fixtures, {:ok, []}, fn {image, expected}, {:ok, results} ->
        signal = Agent.extract_signal!(%{image: image, mode: mode})

        case Jido.AgentServer.call(agent, signal) do
          {:ok, %{status: :committed, reply: %{data: %{receipt: actual}}}} ->
            matches = Enum.count(expected, fn {field, value} -> actual[field] == value end)
            {:cont, {:ok, results ++ [{actual, matches}]}}

          {:ok, %{status: :failed, error: reason}} ->
            {:halt, {:error, reason}}

          {:error, _} = error ->
            {:halt, error}
        end
      end)
    end)
  end

  def extract(%{image: image, mode: mode}) do
    client = Selection.client!(%{jido_ai_inference_client: Model})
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

  defp prove(state) do
    with {:ok, scored} <- exercise(:valid),
         {:error, %{message: "Invalid receipt response"}} <- exercise(:incomplete) do
      evidence =
        for {receipt, matches} <- scored do
          {receipt["merchant"],
           "#{receipt["date"]} | #{receipt["currency"]} | #{receipt["total_cents"]} cents | #{matches}/4"}
        end

      {:ok, state, evidence ++ [{"Incomplete response", "Rejected"}]}
    else
      other -> {:error, {:unexpected_receipt_result, other}}
    end
  end
end
