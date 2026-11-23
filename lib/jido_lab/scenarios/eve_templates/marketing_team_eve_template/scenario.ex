defmodule Jido.Lab.EveTemplates.MarketingTeamEveTemplate do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "marketing-team-eve-template",
      summary:
        "The three drafts cite the same brand revision and use the current claim. The publishing fixtures record zero unapproved sends.",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/marketing-team-eve-template"
    }
  end
end
