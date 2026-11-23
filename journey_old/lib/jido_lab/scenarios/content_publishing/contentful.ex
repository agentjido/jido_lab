defmodule Jido.Lab.Journeys.ContentPublishing.Contentful do
  alias Jido.Connect
  alias Jido.Connect.PreparedAction
  alias Jido.Lab.EveTemplates.EveContentfulAgentTemplate.{Connector, Fixture}

  @publish "contentful.entry.publish"
  @editor Fixture.editor()

  def stage(context) do
    entry = Fixture.entry(context.store)
    input = %{entry: entry.id, version: entry.version}

    with {:ok, plan} <- Connect.prepare(Connector, @publish, input, context.connection_opts) do
      review = %{input: input, title: entry.title, due: entry.due, plan: Map.from_struct(plan)}
      state = %{context.agent_state | review: review, approval: %{}, published: false}
      result(state, %{id: plan.id, version: entry.version, title: entry.title, due: entry.due})
    end
  end

  def approve(context, %{"action_id" => "publish_entry", "value" => id, "actor_id" => @editor}) do
    state = context.agent_state
    current = Fixture.entry(context.store)

    case state.review do
      %{plan: %{id: ^id}, input: %{version: version}} when current.version == version ->
        approval = %{id: id, actor: @editor}
        result(%{state | approval: approval}, %{status: :approved})

      %{plan: %{id: ^id}} ->
        result(state, %{status: :stale_version})

      _other ->
        result(state, %{status: :stale_approval})
    end
  end

  def approve(context, _action), do: result(context.agent_state, %{status: :unauthorized})

  def tick(%{agent_state: %{published: true} = state}, _now),
    do: result(state, %{status: :replay})

  def tick(%{agent_state: %{approval: approval} = state}, _now) when map_size(approval) == 0,
    do: result(state, %{status: :pending_approval})

  def tick(context, now) do
    state = context.agent_state

    if DateTime.compare(now, state.review.due) == :lt do
      result(state, %{status: :before_due})
    else
      opts =
        Keyword.merge(context.connection_opts,
          execution_authorization: state.approval,
          authorization_validator: &authorized?/4
        )

      with {:ok, %{publication: publication}} <-
             Connect.commit(
               Connector,
               struct!(PreparedAction, state.review.plan),
               state.review.input,
               opts
             ) do
        result(%{state | published: true}, %{status: :published, publication: publication})
      end
    end
  end

  defp authorized?(approval, prepared, context, _details) do
    approval.id == prepared.id and approval.actor == context.actor.id
  end

  defp result(state, reply), do: {:ok, %{state: state, reply: reply}}
end
