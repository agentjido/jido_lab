defmodule Jido.Lab.EveTemplates.EveAgentPythonTemplateTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.EveTemplates.EveAgentPythonTemplate

  @moduletag :lab_verification

  test "the first HTTP create commits before losing its response and the replay returns the same ID" do
    assert {:ok,
            %{
              response: %{
                output: "Created task-1: Renew the domain, due 2026-12-02.",
                tool_attempts: [
                  %{tool_name: "create_task", status: :ok},
                  %{tool_name: "list_tasks", status: :ok}
                ]
              },
              tasks: [
                %{"id" => "task-1", "title" => "Renew the domain", "due_date" => "2026-12-02"}
              ],
              attempts: [
                %{"key" => key, "task_id" => "task-1", "outcome" => "committed_response_dropped"},
                %{"key" => key, "task_id" => "task-1", "outcome" => "replayed"}
              ],
              key: key
            }} = EveAgentPythonTemplate.exercise()
  end

  test "the workbench shows the saved record and the agent's reply with the same ID" do
    assert [
             %{
               "Stored task" => "task-1 · Renew the domain · 2026-12-02",
               "Create attempts" =>
                 "2 with the same key. First response dropped. Retry returned task-1.",
               "Scripted agent reply" => "Created task-1: Renew the domain, due 2026-12-02."
             }
           ] = run_default(EveAgentPythonTemplate)
  end
end
