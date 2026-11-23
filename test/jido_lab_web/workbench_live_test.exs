defmodule Jido.Lab.Web.WorkbenchLiveTest do
  use Jido.Lab.Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Jido.Lab.Web.Workbench

  test "opens and verifies real scenarios through the support journey", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    view |> element("nav[aria-label='Lab navigation'] a", "Journeys") |> render_click()
    assert_patch(view, "/journeys")
    view |> element("#journey-index a", "Support operations") |> render_click()
    assert_patch(view, "/journeys/support")
    assert has_element?(view, "#journey-title", "Support operations")
    assert has_element?(view, "#journey-outcomes", "User outcomes")
    assert has_element?(view, ".wb-journey-levels [aria-current=page]", "Journey")
    assert has_element?(view, "#journey-page a", "Send an escalated case to engineering")

    view |> element("#journey-page a", "Answer a support question in Telegram") |> render_click()
    assert_patch(view, "/journeys/support/answer-in-telegram")
    assert has_element?(view, "#use-case-workflow", "Agent workflow")
    assert has_element?(view, ".wb-journey-levels [aria-current=page]", "Use case")
    assert has_element?(view, "#journey-page a", "Telegram FAQ bot")

    view |> element("#journey-page a", "Telegram case lookup") |> render_click()
    assert_patch(view, "/workbench/telegram-case-lookup")
    assert has_element?(view, ".wb-journey-levels [aria-current=page]", "Scenario")
    assert has_element?(view, "#journey-tree [aria-current=page]", "Telegram case lookup")
    assert has_element?(view, "#source-preview button[phx-value-file='scenario.ex']")
    refute has_element?(view, "#source-preview button[phx-value-file='README.md']")
    refute has_element?(view, "button[phx-value-tab=guide]")
    assert has_element?(view, ".wb-run:not([hidden]) .wb-guide", "Expected result")

    assert has_element?(
             view,
             "section[aria-label='Signal exchanges']",
             "jido.chat.message.received"
           )

    assert has_element?(view, "#wb-start-run", "Run scenario")
    view |> form("#run-config") |> render_submit()
    refute has_element?(view, "button[phx-click=run-all]")
    refute has_element?(view, "button[phx-click=step]")
    assert has_element?(view, "#wb-run-status", "Completed")
    assert has_element?(view, "#latest-evidence", "Printer replacement")
    assert has_element?(view, "#latest-evidence", "No case is available")
    assert has_element?(view, "#latest-evidence", "Owner expected reply")
    assert has_element?(view, "#latest-evidence", "Other account observed reply")
    assert has_element?(view, "#latest-evidence", "Owner signal payload")
    assert has_element?(view, "#latest-evidence", "jido.chat.message.received")

    view |> element("button[phx-value-tab=source]") |> render_click()

    assert has_element?(
             view,
             ~s(.wb-source-actions a[href^="vscode://file/"][href$="/telegram_case_lookup/agent.ex:1:1"]),
             "Open in VS Code"
           )

    view |> form("#workbench-source-picker", file: "fixture.ex") |> render_change()

    assert has_element?(
             view,
             ~s(.wb-source-actions a[href$="/telegram_faq_bot/fixture.ex:1:1"])
           )

    view |> element("button[phx-value-tab=verify]", "Test") |> render_click()
    refute has_element?(view, "#workbench-source-pane")
    view |> element("#verify-example", "Run tests") |> render_click()
    render_async(view, 30_000)
    assert has_element?(view, "#verification-status", "Passed")
    assert has_element?(view, "#verification-counts", "2 passed · 0 failed")
    assert has_element?(view, ".wb-test-results li", "the owner sees the case")
    assert has_element?(view, ".wb-test-results li", "the Telegram transport reply")

    assert has_element?(
             view,
             ".wb-test-output:not([open]) #verification-output",
             "Running ExUnit"
           )

    refute has_element?(view, "#verification-output", "JIDO_LAB_TEST_SUMMARY")

    view |> element("#wb-tab-source") |> render_click()
    assert has_element?(view, "#wb-source-title", "fixture.ex")
    view |> element("button[phx-click=toggle-source-pin]") |> render_click()
    view |> element("#wb-tab-run") |> render_click()
    assert has_element?(view, ".wb-with-source #wb-source-title", "fixture.ex")
    view |> element("button[phx-click=close-source]") |> render_click()
    refute has_element?(view, "#workbench-source-pane")
    view |> element("#wb-tab-source") |> render_click()
    assert has_element?(view, "#wb-source-title", "fixture.ex")
    view |> element("button[phx-click=close-source]") |> render_click()
    assert has_element?(view, "#wb-tab-run[aria-pressed=true]")
    view |> element("#latest-evidence button[phx-click=source]") |> render_click()
    assert has_element?(view, ".wb-with-source #wb-source-title", "agent.ex")
    view |> element("#wb-tab-verify") |> render_click()
    refute has_element?(view, "#workbench-source-pane")

    view |> element("#journey-tree a", "Telegram FAQ bot") |> render_click()
    assert_patch(view, "/workbench/telegram-faq-bot")
    assert has_element?(view, "#journey-tree [aria-current=page]", "Telegram FAQ bot")
    view |> element("button[phx-value-tab=verify]") |> render_click()
    assert has_element?(view, "#verification-status", "Ready to run")

    view
    |> element("nav[aria-label='Journey levels'] a", "Answer a support question in Telegram")
    |> render_click()

    view |> element("#journey-page a", "Telegram case lookup") |> render_click()
    assert_patch(view, "/workbench/telegram-case-lookup")
    assert has_element?(view, "#verification-status", "Passed")
    view |> element("button[phx-value-tab=run]") |> render_click()
    assert has_element?(view, "#latest-evidence", "Printer replacement")

    view |> element("nav[aria-label='Journey levels'] a", "Support operations") |> render_click()
    view |> element("#journey-page a", "Send an escalated case to engineering") |> render_click()
    assert_patch(view, "/journeys/support/escalate-to-engineering")

    view
    |> element("#journey-page a", "Open a GitHub issue from an Ash case")
    |> render_click()

    assert_patch(view, "/workbench/ash-case-issue")
    view |> form("#run-config") |> render_submit()
    assert has_element?(view, "#latest-evidence", "Fixture issue create attempts")
    assert has_element?(view, "#latest-evidence", "already linked")
  end

  test "collapses branches without changing the page and opens a linked scenario's ancestors", %{
    conn: conn
  } do
    root = "#journey-tree button[aria-label='Toggle Support operations']"
    answer = "#journey-tree button[aria-label='Toggle Answer a support question in Telegram']"

    engineering =
      "#journey-tree button[aria-label='Toggle Send an escalated case to engineering']"

    {:ok, view, _html} = live(conn, "/journeys")
    assert has_element?(view, root <> "[aria-expanded=false]")
    refute has_element?(view, answer)

    view |> element(root) |> render_click()
    assert has_element?(view, "#journeys-title", "Journeys")
    assert has_element?(view, answer <> "[aria-expanded=false]")
    view |> element(answer) |> render_click()
    assert has_element?(view, "#journey-tree a", "Telegram FAQ bot")
    assert has_element?(view, engineering <> "[aria-expanded=false]")

    view |> element("#journey-tree a", "Telegram FAQ bot") |> render_click()
    assert_patch(view, "/workbench/telegram-faq-bot")
    view |> element(root) |> render_click()
    refute has_element?(view, "#journey-tree a", "Telegram FAQ bot")
    assert has_element?(view, "main h1", "Telegram FAQ bot")
    view |> element(root) |> render_click()
    assert has_element?(view, answer <> "[aria-expanded=true]")
    assert has_element?(view, "#journey-tree a[aria-current=page]", "Telegram FAQ bot")

    {:ok, linked, _html} = live(recycle(conn), "/workbench/ash-case-issue")
    assert has_element?(linked, root <> "[aria-expanded=true]")
    assert has_element?(linked, engineering <> "[aria-expanded=true]")
    assert has_element?(linked, answer <> "[aria-expanded=false]")
  end

  test "only renders the open branch when many journeys share a use case ID" do
    use_case = %{id: "common", title: "Common use case", scenarios: []}

    journeys =
      for number <- 1..30 do
        %{id: "journey-#{number}", title: "Journey #{number}", use_cases: [use_case]}
      end

    active = List.last(journeys)

    tree =
      render_component(&Workbench.journey_explorer/1,
        journeys: journeys,
        journey: active,
        use_case: use_case,
        expanded_branches: %{{active.id, nil} => true, {active.id, use_case.id} => true},
        entry: nil,
        selected_file: nil,
        filters: %{}
      )
      |> LazyHTML.from_fragment()

    assert Enum.count(LazyHTML.query(tree, "#journey-tree > ul > li")) == 30
    assert Enum.count(LazyHTML.query(tree, "#journey-tree button[aria-expanded=true]")) == 2
    assert Enum.count(LazyHTML.query(tree, "#journey-tree a[aria-current=page]")) == 1

    assert LazyHTML.text(LazyHTML.query(tree, "#journey-tree a[aria-current=page]")) =~
             "Common use case"
  end

  test "recovers from an unknown journey or use case", %{conn: conn} do
    for path <- ["/journeys/unknown", "/journeys/support/unknown"] do
      {:ok, view, _html} = live(conn, path)
      assert has_element?(view, "#journey-title", "Journey or use case unavailable")
      view |> element("main a", "Browse journeys") |> render_click()
      assert_patch(view, "/journeys")
    end
  end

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
    assert_patch(view, "/workbench?q=calculator")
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
    view |> element("button[phx-click=run-all]") |> render_click()
    assert has_element?(view, "#wb-run-status", "Completed")
    assert has_element?(view, "#latest-evidence", "left + right")

    view |> element("button[phx-value-index='2']") |> render_click()
    assert has_element?(view, "#latest-evidence", "left - right")
  end

  test "shows an outline and opens a source archive directly", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/workbench/marketplace-sale")
    assert has_element?(view, ".wb-guide:not([hidden])", "Expected evidence")
    refute has_element?(view, "#run-config")
    refute has_element?(view, "button[phx-value-tab=verify]")

    {:ok, view, _html} = live(conn, "/workbench/archive-old-failure-outcome?kind=reference")
    assert has_element?(view, "button[aria-pressed=true]", "Source")
    assert has_element?(view, ".wb-source-expanded #highlighted-source")
    refute has_element?(view, ".wb-source-actions a")
    refute has_element?(view, "#run-config")
  end
end
