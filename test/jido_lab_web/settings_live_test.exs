defmodule JidoLabWeb.SettingsLiveTest do
  use JidoLabWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias JidoLab.Inference.Settings

  test "saves one model for the Lab and validates hosted provider IDs", %{conn: conn} do
    original = Settings.current()
    on_exit(fn -> Settings.save(original) end)

    {:ok, settings, _html} = live(conn, "/settings")

    settings
    |> form("#model-settings", settings: %{mode: "hosted"})
    |> render_change()

    settings
    |> form("#model-settings", settings: %{mode: "hosted", model: "unknown:small"})
    |> render_submit()

    assert has_element?(settings, "#model-status", "provider:model format")
    assert Settings.current() == original

    settings
    |> form("#model-settings", settings: %{mode: "hosted", model: "openai:gpt-5-nano"})
    |> render_submit()

    assert has_element?(settings, "#active-model", "openai:gpt-5-nano")

    {:ok, listing, _html} = live(recycle(conn), "/scenarios/marketplace-listing")
    chat = find_live_child(listing, "interaction-marketplace-listing")
    assert has_element?(chat, ".listing-model", "openai:gpt-5-nano")

    chat
    |> form("#listing-chat", chat: %{text: "set price to $12.50"})
    |> render_submit()

    assert has_element?(chat, ".listing-price", "$12.50")

    settings
    |> form("#model-settings", settings: %{mode: "lmstudio"})
    |> render_change()

    settings
    |> form("#model-settings", settings: %{mode: "lmstudio", model: "qwen/qwen3.8-27b"})
    |> render_submit()

    assert Settings.current() == %{"mode" => "lmstudio", "model" => "qwen/qwen3.8-27b"}
    {:ok, reopened, _html} = live(recycle(conn), "/settings")
    assert has_element?(reopened, "#active-model", "LM Studio · qwen/qwen3.8-27b")
  end
end
