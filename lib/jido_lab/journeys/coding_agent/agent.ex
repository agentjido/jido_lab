defmodule Jido.Lab.Journeys.CodingAgent.Agent do
  @moduledoc "Explores and edits an Elixir repository in its work Realm."
  use Jido.Agent,
    name: "lab_coding_agent",
    plugins: [Jido.AI.Agent.Plugin, Jido.Realm.Plugin]

  import Jido.AI.Agent.Plugin, only: [ai: 1, reasoning: 2, tools: 1]

  alias Jido.Joi

  alias Jido.Lab.Journeys.CodingAgent.{
    CheckLifecycle,
    Delivery,
    FileTools,
    IssueIntake,
    PatchApproval,
    PatchSet,
    ReviewFeedback,
    RunCheck
  }

  state do
    schema(
      Joi.object(%{
        session: Jido.AI.Thread.Projection.schema(),
        patches: Joi.map() |> Joi.default(%{}),
        checks: Joi.map() |> Joi.default(%{}),
        deliveries: Joi.map() |> Joi.default(%{}),
        issues: Joi.map() |> Joi.default(%{}),
        issue_repository: Joi.string() |> Joi.optional()
      })
    )
  end

  realms do
    realm(:work, profile: :program)
  end

  routes do
    signal_source("/lab_coding_agent")

    route "coding.patch.propose", PatchApproval.Propose do
      state(from: output(:next_state))
      reply("coding.patch.proposed", from: output(:receipt))
    end

    route "coding.patch.approve", PatchApproval.Approve do
      state(from: output(:next_state))
      reply("coding.patch.decided", from: output(:receipt))
    end

    route "coding.patch.apply_set", PatchSet do
      state(:unchanged)
      reply("coding.patch.set_result", from: output())
    end

    route "coding.check.run", RunCheck do
      state(:unchanged)
      reply("coding.check.result", from: output())
    end

    route "coding.check.lifecycle", CheckLifecycle do
      state(from: output(:next_state))
      reply("coding.check.status", from: output(:receipt))
    end

    route "coding.review.comment", ReviewFeedback do
      state(:unchanged)
      reply("coding.review.comment_result", from: output())
    end

    route "coding.delivery", Delivery do
      state(from: output(:next_state))
      reply("coding.delivery.result", from: output(:receipt))
    end

    route "coding.issue.received", IssueIntake do
      state(from: output(:next_state))
      reply("coding.issue.proposed", from: output(:receipt))
    end
  end

  ai do
    reasoning Jido.AI.Reasoning.ReAct do
      instructions("""
      You inspect, review, or edit a small Elixir repository. Use the Realm tools for all file work.
      Use relative file paths.

      Use glob with pattern "**/*.ex" when you need to list source files.
      Call grep with the literal function name from the task, without arity or a path.
      Read the matching file using the exact path from the tool result.
      For questions and reviews, read relevant files and answer with source evidence.
      Edit only when the task requests an edit. Use the exact revision from read
      and the shortest unique fragment of the changed line for old_text. Omit
      leading spaces and newlines. After a successful edit, reply with a brief
      summary and stop using tools.
      """)

      limits do
        model_calls(12)
        tool_rounds(8)
        tool_calls(16)
        retries(0)
        elapsed_ms(220_000)
      end
    end

    tools do
      flow(FileTools.Glob)
      flow(FileTools.Grep)
      flow(FileTools.Read)
      flow(FileTools.Edit)
      action(PatchSet)
      action(RunCheck)
    end
  end
end
