defmodule Jido.Lab.EveTemplates.Openinstinct do
  use Jido.Lab.Scenario, status: :planned

  def definition do
    %{
      id: "openinstinct",
      summary:
        "The agent reports the current time, seat, and price. The rejected option creates zero bookings. The confirmed option creates one.",
      source_url: "https://github.com/vercel/eve/tree/main/apps/templates/openinstinct"
    }
  end
end
