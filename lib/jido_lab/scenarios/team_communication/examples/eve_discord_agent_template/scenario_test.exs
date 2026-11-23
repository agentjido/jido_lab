defmodule Jido.Lab.EveTemplates.EveDiscordAgentTemplateTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.EveTemplates.EveDiscordAgentTemplate

  @moduletag :lab_verification

  test "ordinary messages and replay are silent and the mention produces one cited recap" do
    assert [
             %{
               "Discord route" => "/channels/222/messages",
               "Reply to" => mention,
               "Recap" => recap
             }
           ] = run_default(EveDiscordAgentTemplate)

    assert mention =~ ~r/\A[0-9]+\z/

    assert String.split(recap, "\n") == [
             "Decision: Ship on Tuesday [1001]",
             "Decision: Lee owns review [1002]",
             "Open: Who checks the handover? [1003]"
           ]
  end
end
