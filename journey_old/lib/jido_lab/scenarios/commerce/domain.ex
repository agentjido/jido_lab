defmodule Jido.Lab.MarketplaceListing.Domain do
  use Ash.Domain, otp_app: :jido_lab

  alias Jido.Lab.MarketplaceListing.Listing

  resources do
    resource(Listing)
  end
end
