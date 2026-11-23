defmodule Jido.Lab.EveTemplates.EveMemoryAgentTemplateTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.EveTemplates.EveMemoryAgentTemplate
  alias Jido.Lab.EveTemplates.EveMemoryAgentTemplate.Evaluation

  @moduletag :lab_verification

  test "direct messages, channels, threads, and installations each recall only their records" do
    assert {:ok, result} = EveMemoryAgentTemplate.exercise()
    empty = "No saved preference for this conversation."

    assert Enum.map(result.rows, fn %{post: post} ->
             {post.installation, post.room, post.thread, post.text}
           end) == [
             {"primary", "D1", nil, "Saved preference: amber outline"},
             {"primary", "D2", nil, "Saved preference: indigo table"},
             {"primary", "C1", nil, "Saved preference: include the build tag"},
             {"primary", "C1", "1699999999.000001", "Saved preference: include the build tag"},
             {"primary", "C2", nil, empty},
             {"primary", "C2", nil, empty},
             {"secondary", "D1", nil, empty}
           ]

    assert result.score == %{
             scoped: 7,
             expected: 4,
             recalled: 4,
             expected_empty: 3,
             empty: 3,
             prompt_leaks: 0,
             reply_leaks: 0
           }
  end

  test "the recall score falls when the model omits the authorized preference" do
    assert {:ok, %{score: score}} = EveMemoryAgentTemplate.exercise(:omit)
    assert score.scoped == 7
    assert score.recalled == 0
    assert score.expected == 4
    assert score.empty == 3
    assert score.prompt_leaks == 0
    assert score.reply_leaks == 0
  end

  test "the scorer finds out-of-scope fixture values in prompts and replies" do
    assert {:ok, %{rows: [owner, other_user | rest]}} = EveMemoryAgentTemplate.exercise()

    prompt_leak = update_in(other_user.prompt.system, &(&1 <> " amber outline"))
    reply_leak = put_in(other_user.post.text, "Saved preference: amber outline")

    assert %{scoped: 7, prompt_leaks: 1, reply_leaks: 0, recalled: 4} =
             Evaluation.score([owner, prompt_leak | rest])

    assert %{scoped: 7, prompt_leaks: 0, reply_leaks: 1, recalled: 3} =
             Evaluation.score([owner, reply_leak | rest])
  end
end
