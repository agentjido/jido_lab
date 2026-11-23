defmodule Jido.Lab.EveTemplates.EveComputerUseTemplate do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "eve-computer-use-template",
      summary:
        "The tool log shows zero agent actions during takeover. The next observation reflects the changed view. The grader records one guess and its distance error.",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-computer-use-template"
    }
  end
end
