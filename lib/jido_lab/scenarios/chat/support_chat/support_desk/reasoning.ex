defmodule Jido.Lab.SupportDesk.Reasoning.SkipRequest do
  use Jido.Action, name: "support_desk_skip_request", schema: Jido.Joi.map()

  @impl true
  def run(%{rejection: reason}, _context), do: {:ok, %{rejection: reason}}
end

defmodule Jido.Lab.SupportDesk.Reasoning.Initialize do
  alias Jido.AI.Reasoning.Actions.GuardInput
  alias Jido.AI.Reasoning.ReAct.Actions.Initialize, as: CoreInitialize

  use Jido.Action, name: "support_desk_initialize_react", schema: Jido.Joi.map()

  @impl true
  def run(%{turn: %{rejection: reason}}, _context),
    do: {:ok, %{done: true, decision: %{kind: :desk_rejected, reason: reason}}}

  def run(%{turn: turn}, context) do
    # The core guard also checks that the host can pause for required tool review.
    with {:ok, guard} <- GuardInput.run(%{turn: turn}, context) do
      CoreInitialize.run(%{turn: turn, guard: guard}, context)
    end
  end
end

defmodule Jido.Lab.SupportDesk.Reasoning.Advance do
  alias Jido.AI.Reasoning.ReAct.Actions.Advance, as: CoreAdvance

  use Jido.Action, name: "support_desk_advance_react", schema: Jido.Joi.map()

  @impl true
  def run(params, context) do
    # ReqLLM still consumes the provider stream. Do not publish its raw chunks.
    CoreAdvance.run(params, Map.delete(context, :jido_ai_dispatch))
  end
end

defmodule Jido.Lab.SupportDesk.Reasoning.ExpandNext do
  alias Jido.AI.Reasoning.ReAct.Actions.ExpandNext, as: CoreExpandNext
  alias Jido.AI.Reasoning.Result

  use Jido.Action, name: "support_desk_expand_react", schema: Jido.Joi.map()

  @impl true
  def run(%{kind: :desk_rejected, reason: reason}, context) do
    {:ok, %{state: Map.get(context, :agent_state, %{}), response: Result.blocked(reason, nil)}}
  end

  def run(decision, context), do: CoreExpandNext.run(decision, context)
end

defmodule Jido.Lab.SupportDesk.Reasoning do
  @moduledoc """
  The support desk's ReAct workflow. Admission runs before StartRequest can
  append a user message and before the ReAct loop can stream or call a tool.
  """

  alias Jido.AI.Reasoning.Actions.{GuardInput, StartRequest}
  alias Jido.AI.Reasoning.ReAct, as: CoreReAct
  alias Jido.AI.Reasoning.ReAct.Actions.FinishLoop
  alias Jido.Lab.SupportDesk.Reasoning.{Advance, ExpandNext, Initialize, SkipRequest}
  alias Jido.Lab.SupportDesk.{OutputGuard, Scope}
  alias Jido.Joi

  use Jido.Flow,
    id: "support-desk/reasoning",
    vsn: 1,
    name: "support_desk_reasoning",
    schema: CoreReAct.schema(),
    output_schema: CoreReAct.output_schema()

  flow do
    step("input_guard", action: GuardInput, params: %{turn: %{input: input(:input)}})

    step("scope_guard",
      action: Scope,
      params: %{input: input(:input), input_guard: result("input_guard")}
    )

    choice "start_request" do
      option("admitted",
        condition: result("scope_guard", :allowed) == true,
        action: StartRequest,
        params: %{
          flow: %{id: "support-desk/reasoning", vsn: 1},
          input: result("scope_guard", :input),
          instructions: input(:instructions),
          model: result("scope_guard", :model),
          fallback_models: [],
          options: result("scope_guard", :options),
          prompt_cache: input(:prompt_cache),
          output_schema: input(:output_schema),
          stream: input(:stream),
          review_tools: input(:review_tools),
          tool_policy: input(:tool_policy),
          context_window: input(:context),
          max_tool_rounds: input([:limits, :tool_rounds]),
          max_tool_calls: input([:limits, :tool_calls]),
          max_model_calls: input([:limits, :model_calls]),
          max_retries: input([:limits, :retries]),
          max_elapsed_ms: input([:limits, :elapsed_ms]),
          max_input_tokens: input([:limits, :input_tokens]),
          max_output_tokens: input([:limits, :output_tokens]),
          max_total_tokens: input([:limits, :total_tokens]),
          max_total_cost: input([:limits, :total_cost]),
          max_output_chars: input([:limits, :output_chars]),
          max_tool_output_bytes: input([:limits, :tool_output_bytes])
        }
      )

      otherwise(action: SkipRequest, params: %{rejection: result("scope_guard", :reason)})
    end

    step("initialize", action: Initialize, params: %{turn: result("start_request")})

    iterate "loop" do
      state(Joi.map(), initial: result("initialize"))
      action(Advance)
      params(%{state: state()})
      update(body_result())
      while(state(:done) == false)
      max_iterations(17)
    end

    step("output_guard",
      action: OutputGuard,
      params: %{state: result("loop", :state), admission: result("scope_guard")}
    )

    invoke("continuation",
      decision: FinishLoop,
      expander: ExpandNext,
      params: %{
        state: result("output_guard")
      }
    )

    output(result("continuation"))
  end
end
