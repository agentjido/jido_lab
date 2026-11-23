defmodule Jido.Lab.EveTemplates.EveSlackAgentTemplateTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.EveTemplates.EveSlackAgentTemplate

  @moduletag :lab_verification

  test "only the original mention gets a reply, in its original thread" do
    assert {:ok,
            %{
              admitted: 1,
              replies: 1,
              messages: [
                %{room: "C1", thread: "1700000000.000001", text: "The fixture service is ready."}
              ]
            }} = EveSlackAgentTemplate.exercise()
  end
end
