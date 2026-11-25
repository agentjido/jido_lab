defmodule Jido.Lab.Journeys.TeamCommunication.WithdrawEvidence.ModelFixture do
  @moduledoc false

  use Jido.Lab.Inference.Fixture

  @event [:jido_lab, :withdraw_evidence, :model_request]

  @impl true
  def generate_text(model, context, options) do
    %{conversation_id: thread} = Keyword.fetch!(options, :telemetry)
    [run | _] = String.split(thread, "/", parts: 2)

    with {:ok, response} <- super(model, context, options) do
      :telemetry.execute(@event, %{}, %{
        run: run,
        messages: context.messages,
        text: ReqLLM.Response.text(response)
      })

      {:ok, response}
    end
  end

  def observe(run, mode, exercise) do
    handler = {__MODULE__, run}
    :ok = :telemetry.attach(handler, @event, &__MODULE__.capture/4, {run, mode, self()})

    try do
      exercise.()
    after
      :telemetry.detach(handler)
    end
  end

  @doc false
  def capture(_event, _measurements, %{run: run} = request, {run, mode, observer}) do
    case mode do
      :capture ->
        send(observer, {:evidence_model_request, request, nil})

      :hold ->
        ref = make_ref()
        send(observer, {:evidence_model_request, request, {self(), ref}})

        receive do
          {:release_evidence_answer, ^ref} -> :ok
        after
          2_000 -> send(observer, {:evidence_model_request, :hold_timed_out, nil})
        end
    end
  end

  def capture(_event, _measurements, _metadata, _observer), do: :ok

  defp reply(%{role: :user, content: [%{text: text}]}) do
    case Jason.decode(text) do
      {:ok, %{"evidence" => [%{"title" => title, "url" => url}]}} ->
        {:text, title <> " — " <> url}

      {:ok, %{"evidence" => []}} ->
        {:text, "No current evidence is available."}

      _ ->
        {:error, :unexpected_evidence_request}
    end
  end
end
