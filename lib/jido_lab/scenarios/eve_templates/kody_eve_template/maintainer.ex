defmodule Jido.Lab.EveTemplates.KodyEveTemplate.Maintainer do
  use Jido.Agent, name: "lab_weekly_maintainer_digest"

  alias Jido.Connect
  alias Jido.Connect.GitHub
  alias Jido.Lab.EveTemplates.KodyEveTemplate.Fixture
  alias Jido.Plugin.Timer

  @repo "example/maintainer"

  state do
    schema(
      Jido.Joi.object(%{
        due: Jido.Joi.any(),
        comments: Jido.Joi.map() |> Jido.Joi.default(%{})
      })
    )
  end

  routes do
    signal_source("/lab/maintainer-digest")

    route "lab.maintainer.tick", as: :tick do
      action %{now: now},
        schema: Jido.Joi.object(%{now: Jido.Joi.struct(DateTime)}),
        context: context do
        __MODULE__.tick(context.agent_state, now, context.fixture)
      end
    end

    route "lab.maintainer.issue_comment", as: :issue_comment do
      action input,
        schema:
          Jido.Joi.object(%{
            action: Jido.Joi.string(),
            comment_target: Jido.Joi.string(),
            repo: Jido.Joi.string(),
            issue_number: Jido.Joi.integer(),
            comment_id: Jido.Joi.integer(),
            sender: Jido.Joi.object(%{login: Jido.Joi.string()}),
            comment: Jido.Joi.object(%{body: Jido.Joi.string()})
          }),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        __MODULE__.issue_comment(context.agent_state, input, context.fixture)
      end

      state(from: output(:state))
      reply("lab.maintainer.issue_comment.result", from: output(:reply))
    end
  end

  def next_due(after_time), do: Timer.next_occurrence("0 9 * * 1", "Etc/UTC", after_time)

  def tick(%{due: due} = state, now, fixture) do
    if DateTime.compare(now, due) == :lt do
      {:ok, state}
    else
      with {:ok, next} <- next_due(now),
           {:ok, issues} <- open_issues(fixture, "digest", @repo),
           :ok <- Fixture.send_digest(fixture, due, issue_text(issues)) do
        {:ok, %{state | due: next}}
      end
    end
  end

  def issue_comment(
        state,
        %{
          action: "created",
          comment_target: "issue",
          repo: @repo,
          issue_number: number,
          comment_id: id,
          sender: %{login: actor},
          comment: %{body: "@Kody Which issues are open?"}
        },
        fixture
      ) do
    if Map.has_key?(state.comments, id) do
      result(state, :replay)
    else
      with {:ok, issues} <- open_issues(fixture, actor, @repo),
           {:ok, %{id: reply_id}} <-
             Connect.invoke(
               GitHub,
               "github.issue_comment.create",
               %{repo: @repo, issue_number: number, body: issue_text(issues)},
               options(fixture, actor)
             ) do
        result(put_in(state.comments[id], reply_id), :replied)
      else
        {:error, %{reason: :policy_denied}} -> result(state, :denied)
        {:error, error} -> {:error, error}
      end
    end
  end

  def issue_comment(state, _comment, _fixture), do: result(state, :ignored)

  defp result(state, status), do: {:ok, %{state: state, reply: %{status: status}}}

  defp open_issues(fixture, actor, repo) do
    with {:ok, %{issues: issues}} <-
           Connect.invoke(
             GitHub,
             "github.issue.list",
             %{repo: repo, state: "open"},
             options(fixture, actor)
           ) do
      {:ok, issues}
    end
  end

  defp options(fixture, actor) do
    Keyword.put(Fixture.options(fixture, actor), :policy, fn operation,
                                                             %{repo: repo},
                                                             context,
                                                             _connection ->
      authorize(fixture, operation.id, repo, context.actor.id)
    end)
  end

  defp authorize(_fixture, "github.issue.list", @repo, "digest"), do: :allow

  defp authorize(fixture, _operation, repo, actor) do
    case Fixture.role(fixture, repo, actor) do
      {:ok, role} when role in [:write, :maintain, :admin] -> :allow
      {:ok, _role} -> {:deny, :insufficient_repository_role}
      {:error, _reason} -> {:deny, :role_lookup_failed}
    end
  end

  defp issue_text(issues),
    do: Enum.map_join(issues, "\n", &"##{&1.number} #{&1.title} (#{&1.url})")
end
