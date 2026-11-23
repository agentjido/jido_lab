defmodule Jido.Lab.ReceiptReader do
  use Jido.Lab.Scenario, sources: ["../../agent.ex", "../../receipts.ex"]

  alias Jido.Lab.Journeys.DocumentWork.Agent

  alias Jido.Lab.ReceiptReader.Model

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

  @impl true
  def definition do
    %{
      id: "receipt-reader",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.receipt_reader.extract")
      },
      summary: "Validate and score structured receipt fields from a scripted multimodal request.",
      packages: ~w(jido),
      fixture: "Two PNG receipts and a scripted Jido AI inference client"
    }
  end

  @impl true
  def steps, do: [{"Read two receipt images and score the fields", &prove/1}]

  def exercise(mode) do
    Agent.with_fixture(fn agent ->
      Enum.reduce_while(@fixtures, {:ok, []}, fn {image, expected}, {:ok, results} ->
        signal = Agent.extract_signal!(%{image: image, mode: mode})

        case Jido.AgentServer.call(agent, signal, context: %{model: Model}) do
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
