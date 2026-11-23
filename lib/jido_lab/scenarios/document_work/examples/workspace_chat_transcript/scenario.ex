defmodule Jido.Lab.WorkspaceChatTranscript do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "workspace-chat-transcript",
      summary: "The transcript preserves order and records source item IDs."
    }
  end
end
