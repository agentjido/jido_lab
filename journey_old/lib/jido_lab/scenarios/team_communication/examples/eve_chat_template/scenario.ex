defmodule Jido.Lab.EveTemplates.EveChatTemplate do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "eve-chat-template",
      summary:
        "The first browser displays all three events in order, once each. The second user receives zero events from the first user's chat.",
      source_url: "https://github.com/vercel/eve/tree/main/apps/templates/eve-chat-template"
    }
  end
end
