defmodule Jido.Lab.SupportDesk do
  @moduledoc "Owns saved support tickets and their durable Jido agents."

  alias Jido.AgentServer.TurnResult
  alias Jido.AI.Thread.Projection
  alias Jido.Lab.SupportDesk.{Runtime, TicketControls}
  alias Jido.Lab.SupportDesk.CustomerAgent, as: Agent

  @customers [{"northstar", "Northstar Studio"}, {"alder", "Alder Works"}]
  @checking "support_desk.reply.checking"
  @idle_timeout 8_000

  def customers, do: @customers
  def idle_timeout, do: @idle_timeout
  def checking_signal, do: @checking

  def runtime_child do
    instance(Runtime, Application.get_env(:jido_lab, :support_desk_store), @idle_timeout)
  end

  def instance(name, store, idle_timeout) do
    # Load the modules that define saved turn and Session entries before a cold read.
    Enum.each(
      [
        Jido.Persistence.Record,
        Jido.Durable.Continuation,
        Projection,
        Jido.AI.Reasoning.Actions.RecordModelAttempt,
        Jido.AI.Reasoning.Actions.FinalizeTurn,
        Jido.AI.Reasoning.ReAct.Actions.RecordToolResults,
        TicketControls
      ],
      &Code.ensure_loaded!/1
    )

    persistence =
      if store,
        do: {Jido.Persistence.File, path: store},
        else: {Jido.Persistence.ETS, table: :jido_lab_support_desk}

    {Jido,
     name: name,
     namespace: Atom.to_string(name),
     persistence: persistence,
     activation: [idle_residency_timeout: idle_timeout],
     agent_server: [exec_opts: [timeout: 70_000, max_attempts: 1], turn_timeout: 75_000]}
  end

  def ticket(instance, customer) do
    case Jido.Persistence.load_agent_with_revision(instance, Agent, customer) do
      {:ok, %{state: %{session: session}}, revision} ->
        with {:ok, messages} <- session_messages(session) do
          {:ok,
           %{
             messages: exchanges(messages),
             status: TicketControls.status(session),
             revision: revision
           }}
        end

      {:error, :not_found} ->
        {:ok, %{messages: [], status: "Open", revision: nil}}

      error ->
        error
    end
  end

  defp session_messages(nil), do: {:ok, []}
  defp session_messages(session), do: Projection.messages(session)

  defp exchanges(messages) do
    {history, _pending} = Enum.reduce(messages, {[], nil}, &project_message/2)
    Enum.reverse(history)
  end

  defp project_message(%{role: :user, content: body}, {history, _pending}),
    do: {history, %{customer: text_content(body), tools: []}}

  defp project_message(%{role: :tool, name: name}, {history, pending}) when is_map(pending),
    do: {history, %{pending | tools: pending.tools ++ [name]}}

  defp project_message(%{role: :assistant, tool_calls: [], content: reply}, {history, pending})
       when is_map(pending) do
    text =
      if "escalate_to_human" in pending.tools,
        do: Jido.Lab.SupportDesk.Tools.EscalateToHuman.next_step(),
        else: text_content(reply)

    {[Map.put(pending, :desk, text) | history], nil}
  end

  defp project_message(_message, state), do: state

  @doc false
  def text_content(text) when is_binary(text), do: text

  def text_content(parts) when is_list(parts) do
    parts
    |> Enum.map_join(fn
      %{"type" => "text", "text" => text} -> text
      %{type: :text, text: text} -> text
      _part -> ""
    end)
  end

  def runtime(instance, customer) do
    case Jido.whereis_agent(instance, customer) do
      pid when is_pid(pid) -> %{status: "Active", pid: inspect(pid)}
      nil -> %{status: "Offline", pid: nil}
    end
  end

  def post(instance, customer, body, context \\ %{}) do
    with {:ok, _reply} <- post_reply(instance, customer, body, context), do: :ok
  end

  def post_reply(instance, customer, body, context) do
    with {:ok, body} <- validate_message(body),
         {:ok, address} <- Jido.agent_address(instance, customer),
         :ok <- ensure_ticket(instance, address),
         {:ok, _pid} <- Jido.activate_agent(instance, address),
         {:ok, signal} <-
           Agent.message_signal(body, Map.has_key?(context, :jido_ai_dispatch)),
         {:ok,
          %TurnResult{status: :committed, reply: %{data: %{status: :completed, output: reply}}}} <-
           Jido.call(instance, address, signal, timeout: 80_000, context: context) do
      {:ok, reply}
    else
      {:ok, %TurnResult{reply: %{data: %{status: :blocked, reason_code: reason}}}}
      when reason in [
             :blocked_input,
             :off_topic,
             :offline,
             :scope_unavailable,
             :invalid_message,
             :unsafe_output,
             :output_check_unavailable,
             :review_unavailable
           ] ->
        {:error, reason}

      {:ok, %TurnResult{reply: %{data: %{status: :blocked, reason_code: :input}}}} ->
        {:error, :blocked_input}

      {:ok, %TurnResult{}} ->
        {:error, :reply_unavailable}

      {:error, _reason} = error ->
        error
    end
  end

  def update_ticket(instance, customer, action) do
    with {:ok, address} <- Jido.agent_address(instance, customer),
         {:ok, signal} <- TicketControls.signal(action),
         {:ok, _pid} <- Jido.activate_agent(instance, address),
         {:ok, %TurnResult{status: :committed}} <-
           Jido.call(instance, address, signal, timeout: 55_000) do
      :ok
    else
      {:ok, %TurnResult{}} -> {:error, :ticket_update_failed}
      {:error, _reason} = error -> error
    end
  end

  def human_queue(instance) do
    Enum.reduce_while(@customers, {:ok, []}, fn {id, name}, {:ok, waiting} ->
      case ticket(instance, id) do
        {:ok, %{status: "Waiting for human"}} -> {:cont, {:ok, waiting ++ [{id, name}]}}
        {:ok, _ticket} -> {:cont, {:ok, waiting}}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end

  def report_checking(%{jido_ai_dispatch: dispatch} = context) do
    with {:ok, signal} <- Jido.Agent.build_signal(context, @checking, %{}) do
      Jido.Signal.Dispatch.dispatch(signal, dispatch)
    end
  end

  def report_checking(_context), do: :ok

  defp validate_message(body) when is_binary(body) and byte_size(body) <= 8_000 do
    body = String.trim(body)

    if body != "" and String.length(body) <= 1_000,
      do: {:ok, body},
      else: {:error, :invalid_message}
  end

  defp validate_message(_body), do: {:error, :invalid_message}

  defp ensure_ticket(instance, address) do
    case Jido.Persistence.load_agent_with_revision(instance, Agent, address.id) do
      {:ok, _agent, _revision} -> :ok
      {:error, :not_found} -> create_ticket(instance, address)
      error -> error
    end
  end

  defp create_ticket(instance, address) do
    case Jido.create_agent(instance, address, Agent) do
      {:ok, ^address} -> :ok
      {:error, :conflict} -> :ok
      error -> error
    end
  end
end
