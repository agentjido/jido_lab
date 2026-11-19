defmodule JidoLabWeb.Router do
  use JidoLabWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {JidoLabWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  scope "/", JidoLabWeb do
    pipe_through :browser

    live "/", LabLive, :catalog
    live "/settings", SettingsLive, :index
    live "/scenarios/:id", LabLive, :scenario
  end
end
