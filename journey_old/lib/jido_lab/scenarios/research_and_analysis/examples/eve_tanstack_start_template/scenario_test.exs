defmodule Jido.Lab.EveTemplates.EveTanstackStartTemplateTest do
  use Jido.Lab.Web.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Jido.Lab.ScenarioCase
  alias Jido.Lab.EveTemplates.EveTanstackStartTemplate

  @moduletag :lab_verification

  test "the default run renders three typed results and reports malformed data" do
    assert [
             %{
               "Search cards" =>
                 "Realm storage updates → #realm\nChat delivery updates → #chat\nUI component updates → #ui",
               "Incomplete result" => "A card needs a title and an article destination."
             }
           ] = run_default(EveTanstackStartTemplate)
  end

  test "each rendered link points to a matching local preview", %{conn: conn} do
    {:ok, view, _} = live(conn, "/workbench/eve-tanstack-start-template")
    cards = find_live_child(view, "interaction-eve-tanstack-start-template")

    for {id, title} <- [
          {"realm", "Realm storage updates"},
          {"chat", "Chat delivery updates"},
          {"ui", "UI component updates"}
        ] do
      assert has_element?(cards, ~s([data-search-card] a[href="##{id}"]), "Read #{title}")
      assert has_element?(cards, "section##{id} h3", title)
    end

    cards |> element("button", "Try a missing destination") |> render_click()
    assert has_element?(cards, "[role=alert]", "A card needs a title and an article destination.")
    refute has_element?(cards, "[data-search-card]")
  end
end
