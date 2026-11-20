defmodule JidoLabWeb.WorkbenchLiveTest do
  use JidoLabWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  test "opens catalog examples and keeps run state while browsing source and filtering", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, "/workbench")

    assert has_element?(view, "#support-desk")
    assert has_element?(find_live_child(view, "interaction-support-desk"), "#support-residency")
    assert has_element?(view, "button[aria-pressed=true]", "Live")

    view |> element("button[phx-value-tab=checks]") |> render_click()
    assert has_element?(view, ".wb-interactive[hidden] #support-desk")
    assert has_element?(view, ".wb-run:not([hidden])", "These checks read the saved ticket")

    view |> form("#workbench-search", q: "calculator") |> render_change()
    assert_patch(view, "/workbench/support-desk?q=calculator")
    assert has_element?(view, ".wb-run:not([hidden])")

    view
    |> element(".wb-tree a", "Repair a calculator and verify it through Jido Shell")
    |> render_click()

    assert_patch(view, "/workbench/calculator-repair?q=calculator")
    assert has_element?(view, ".wb-interactive[hidden] #support-desk")

    view |> form("#run-config", config: %{fault: "subtraction"}) |> render_submit()
    view |> element("button[phx-click=step]") |> render_click()
    assert has_element?(view, "#latest-evidence", "left - right")

    view |> element("button[phx-value-tab=source]") |> render_click()
    view |> element("button[phx-value-file='commands.md']") |> render_click()
    assert has_element?(view, ".wb-source-expanded #highlighted-source", "Repair commands")

    view |> form("#workbench-search", q: "durable reply") |> render_change()
    assert_patch(view, "/workbench/calculator-repair?q=durable+reply")
    assert has_element?(view, ".wb-source-expanded #highlighted-source")

    view |> element("button[phx-value-tab=run]") |> render_click()
    for _ <- 1..2, do: view |> element("button[phx-click=step]") |> render_click()
    assert has_element?(view, "#wb-run-status", "Passed")
    assert has_element?(view, "#latest-evidence", "left + right")

    view |> element("button[phx-value-index='2']") |> render_click()
    assert has_element?(view, "#latest-evidence", "left - right")
  end

  test "shows an outline and opens a source archive directly", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/workbench/marketplace-sale")
    assert has_element?(view, ".wb-guide:not([hidden])", "Expected evidence")
    refute has_element?(view, "#run-config")

    {:ok, view, _html} = live(conn, "/workbench/archive-old-failure-outcome?kind=reference")
    assert has_element?(view, "button[aria-pressed=true]", "Source")
    assert has_element?(view, ".wb-source-expanded #highlighted-source")
    refute has_element?(view, "#run-config")
  end
end
