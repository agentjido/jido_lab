defmodule Jido.Lab.Web.Router do
  use Jido.Lab.Web, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {Jido.Lab.Web.Layouts, :workbench}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  scope "/", Jido.Lab.Web do
    pipe_through :browser

    live "/", LabLive, :journeys
    live "/scenarios/:id", LabLive, :scenario
    live "/workbench", LabLive, :workbench
    live "/workbench/:id", LabLive, :scenario
    live "/journeys", LabLive, :journeys
    live "/journeys/:journey", LabLive, :journey
    live "/journeys/:journey/:use_case", LabLive, :use_case
    live "/settings", SettingsLive, :index
  end
end
