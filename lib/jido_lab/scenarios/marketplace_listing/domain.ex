defmodule JidoLab.Scenarios.MarketplaceListing.Domain do
  use Ash.Domain, otp_app: :jido_lab

  alias JidoLab.Scenarios.MarketplaceListing.Listing

  resources do
    resource(Listing)
  end
end
