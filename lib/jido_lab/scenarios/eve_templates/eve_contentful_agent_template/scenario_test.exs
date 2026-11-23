defmodule Jido.Lab.EveTemplates.EveContentfulAgentTemplateTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.EveTemplates.EveContentfulAgentTemplate

  @moduletag :lab_verification

  @request %{editor: "UEDITOR", entry: "release-note", version: 8}
  @published Map.put(@request, :title, "November maintenance release")

  test "only a current editor approval publishes the exact version once at the scheduled time" do
    assert {:ok,
            %{
              initial: %{version: 7, title: "November release"},
              current: %{
                version: 8,
                title: "November maintenance release",
                due: ~U[2026-11-23 13:00:00Z]
              },
              outcome: %{"editor" => "UEDITOR", "entry" => "release-note", "version" => 8},
              attempts: [@request],
              published: [@published]
            }} = EveContentfulAgentTemplate.exercise()
  end

  test "the CMS rejects an edit made after approval and publishes nothing" do
    assert {:ok, %{outcome: :version_conflict, attempts: [@request], published: []}} =
             EveContentfulAgentTemplate.exercise(:provider_race)
  end

  test "the workbench shows the reviewed version and the assigned editor" do
    assert [
             %{
               "Stale and unauthorized approvals" => "0 publication requests",
               "Scheduled release" => "2026-11-23T13:00:00Z",
               "Published entry" => "November maintenance release · revision 8 · editor UEDITOR",
               "Publication requests" => "1 after replay"
             }
           ] = run_default(EveContentfulAgentTemplate)
  end
end
