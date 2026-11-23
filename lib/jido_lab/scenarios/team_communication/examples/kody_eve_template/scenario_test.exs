defmodule Jido.Lab.EveTemplates.KodyEveTemplateTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.EveTemplates.KodyEveTemplate

  @moduletag :lab_verification

  @repo "example/maintainer"
  @digest "#41 Repair the importer (https://github.test/example/maintainer/issues/41)\n" <>
            "#43 Clarify the runbook (https://github.test/example/maintainer/issues/43)"

  test "one digest and one reply leave the agent through the allowed boundaries after replay" do
    assert {:ok,
            [
              {:list, "digest", @repo, "open"},
              {:email, "maintainers@example.test", ~U[2026-11-23 09:00:00Z], @digest},
              {:role, @repo, "maintainer"},
              {:list, "maintainer", @repo, "open"},
              {:role, @repo, "maintainer"},
              {:comment, "maintainer", @repo, 41, @digest},
              {:role, @repo, "other"},
              {:role, @repo, "unavailable"}
            ]} = KodyEveTemplate.exercise()
  end

  test "the workbench displays the exact email and reply without leaking denied issue calls" do
    email = "maintainers@example.test at 2026-11-23T09:00:00Z\n" <> @digest
    reply = "maintainer on example/maintainer#41\n" <> @digest

    assert [
             %{
               "Email" => ^email,
               "Issue reply" => ^reply,
               "Denied issue calls" => "0",
               "Scripted model review" =>
                 "The digest and authorized reply cite #41 and #43. Both denied users made zero issue calls."
             }
           ] = run_default(KodyEveTemplate)
  end
end
