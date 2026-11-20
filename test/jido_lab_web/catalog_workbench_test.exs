defmodule JidoLabWeb.CatalogWorkbenchTest do
  use JidoLabWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias JidoLab.{Catalog, Run, Scenario}

  test "each catalog entry opens in the workbench and lists every declared source file", %{
    conn: conn
  } do
    for entry <- Catalog.all() do
      document = conn |> recycle() |> get("/scenarios/#{entry.id}") |> html_response(200)
      assert document =~ ~s(id="lab-workbench"), entry.id
      tree = LazyHTML.from_document(document)
      assert tree |> LazyHTML.query("h1") |> LazyHTML.text() == entry.title

      files =
        tree
        |> LazyHTML.query("#source-preview [phx-value-file]")
        |> LazyHTML.attribute("phx-value-file")

      assert files == Enum.map(entry.files, &elem(&1, 0)), entry.id

      if entry.kind == :runnable do
        assert has_text?(tree, "#wb-packages-title", "Packages in this example"), entry.id
      end
    end
  end

  test "each runnable entry passes with its default configuration" do
    for %{kind: :runnable} = entry <- Catalog.all() do
      assert {:ok, run} = Run.start(entry, Scenario.defaults(entry.fields))
      result = Run.complete(run)
      assert result.status == :passed, "#{entry.id}: #{inspect(result.history)}"
      assert result.state == nil
    end
  end

  test "keeps the live bridge and Ash records when switching examples", %{conn: conn} do
    {:ok, view, _} = live(conn, "/scenarios/discord-telegram-bridge")
    bridge = find_live_child(view, "interaction-discord-telegram-bridge")

    bridge |> element("button", "Start room") |> render_click()
    assert has_element?(bridge, "#bridge-state", "Running")
    assert has_element?(bridge, "#bridge-processes th", "Room agent"), render(bridge)

    bridge
    |> form("#bridge-chat-form", origin: "Telegram", text: "Test delivery")
    |> render_submit()

    assert has_element?(bridge, "#bridge-messages", "Received from Telegram: Test delivery")

    bridge |> element("button", "Run checks") |> render_click()
    assert has_element?(bridge, "#bridge-checks", "Suppress a repeated delivery")

    assert bridge
           |> render()
           |> LazyHTML.from_fragment()
           |> LazyHTML.query("#bridge-checks .badge-success")
           |> Enum.count() == 3

    bridge |> element("#bridge-checks button[phx-value-focus='MapSet.member?']") |> render_click()
    assert has_element?(view, ".wb-source-view .wb-code-focus", "MapSet.member?")
    assert has_element?(view, ".wb-interactive:not([hidden]) #bridge-checks")

    view |> element(".wb-tree a[href='/scenarios/marketplace-listing']") |> render_click()
    listing = find_live_child(view, "interaction-marketplace-listing")
    listing |> form("#listing-price", price: %{cents: "4850"}) |> render_submit()
    assert has_element?(listing, "#interactive-listing-row", "$48.50")
    assert has_element?(listing, "#listing-action-evidence pre", "4850")

    listing |> element("#listing-action-evidence button") |> render_click()
    assert has_element?(view, ".wb-source-view .wb-code-focus", "Jido.Exec.run")

    view |> element(".wb-tree a[href='/scenarios/discord-telegram-bridge']") |> render_click()
    assert find_live_child(view, "interaction-discord-telegram-bridge").pid == bridge.pid
    assert has_element?(bridge, "#bridge-state", "Running")
    assert has_element?(bridge, "#bridge-messages", "Test delivery")
    assert has_element?(view, ".wb-source-view .wb-code-focus", "MapSet.member?")

    bridge |> element("button", "Stop room") |> render_click()
    assert has_element?(bridge, "#bridge-state", "Stopped")
    refute has_element?(bridge, "#bridge-chat-form")

    view |> element(".wb-tree a[href='/scenarios/marketplace-listing']") |> render_click()
    assert find_live_child(view, "interaction-marketplace-listing").pid == listing.pid
    assert has_element?(listing, "#interactive-listing-row", "$48.50")
  end

  defp has_text?(tree, selector, text) do
    tree |> LazyHTML.query(selector) |> LazyHTML.text() == text
  end
end
