defmodule Jido.Lab.EveTemplates.PersonalAgentTemplate do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "personal-agent-template",
      summary:
        "The two linked channels use the same approved preference. The store contains one accepted record and the second user receives zero private records.",
      source_url: "https://github.com/vercel/eve/tree/main/apps/templates/personal-agent-template"
    }
  end
end
