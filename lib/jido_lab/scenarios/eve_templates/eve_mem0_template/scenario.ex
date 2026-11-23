defmodule Jido.Lab.EveTemplates.EveMem0Template do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "eve-mem0-template",
      summary:
        "The first user's result uses the corrected preference. The second user's result contains zero entries from the first user's memory.",
      source_url: "https://github.com/vercel/eve/tree/main/apps/templates/eve-mem0-template"
    }
  end
end
