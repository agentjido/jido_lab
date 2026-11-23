defmodule Jido.Lab.EveTemplates.BellStack do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "bell-stack",
      summary:
        "The operator completes sign-in. The model trace contains zero credentials. The payment service records one charge for the approved cart.",
      source_url: "https://github.com/vercel/eve/tree/main/apps/templates/bell-stack"
    }
  end
end
