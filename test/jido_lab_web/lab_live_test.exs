defmodule Jido.Lab.Web.LabLiveTest do
  use Jido.Lab.Web.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "finds a scenario, prepares custom inputs, and steps a real agent run", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")
    assert has_element?(view, "#journeys-title", "Journeys")
    assert has_element?(view, "#journey-index a", "Workspace work")
    refute has_element?(view, "select[name=chapter]")
    view |> form("#workbench-search", q: "agent copy") |> render_change()
    assert_patch(view, "/?q=agent+copy")
    assert has_element?(view, "#result-count", "1")

    view
    |> element("#journey-index a.wb-journey-row", "Copy a workspace file with a Jido agent")
    |> render_click()

    assert_patch(view, "/workbench/agent-copy?q=agent+copy")

    assert has_element?(view, "#latest-evidence", "Start a run to see its output here.")
    assert has_element?(view, ".wb-run #run-config")
    view |> form("#run-config", config: %{input: "Custom report"}) |> render_submit()
    assert has_element?(view, "#wb-run-status.badge-info")
    assert has_element?(view, ".wb-step-table tr[aria-current=step]", "Inspect the input file")

    view |> element("button[phx-value-id=cat]") |> render_click()
    assert has_element?(view, "#latest-evidence pre", "Custom report")

    view |> element("#source-preview button", "workspace.ex") |> render_click()
    assert has_element?(view, "#highlighted-source code", "defmodule Jido.Lab.Workspace")
    assert has_element?(view, "#latest-evidence pre", "Custom report")

    view |> element("button", "Run next step") |> render_click()
    assert has_element?(view, "#latest-evidence h3", "Inspect the input file")
    assert has_element?(view, ".wb-history button", "cat /input.txt")

    view |> element("button", "Close source") |> render_click()
    refute has_element?(view, "#highlighted-source")
    assert has_element?(view, ".wb-step-table tr[aria-current=step]", "Send the copy signal")

    for _ <- 1..2, do: view |> element("button", "Run next step") |> render_click()

    assert has_element?(view, "#wb-run-status.badge-success", "Completed")
    assert has_element?(view, "pre", "Report bytes match the configured input.")
    assert has_element?(view, "pre", "Custom report")
  end

  test "validates input, allows a stop, and runs both branches of the read-only example", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, "/scenarios/read-only")

    view |> form("#run-config", config: %{command: "write"}) |> render_submit()
    view |> element("button", "Stop run") |> render_click()
    assert has_element?(view, "#wb-run-status", "Stopped")

    invalid = render_submit(view, "start", %{"config" => %{"command" => "other"}})
    assert invalid =~ "Check the value for Command to attempt."

    for command <- ["touch", "write"] do
      view |> form("#run-config", config: %{command: command}) |> render_submit()
      for _ <- 1..3, do: view |> element("button", "Run next step") |> render_click()

      assert has_element?(view, "#wb-run-status.badge-success")
      view |> element(".wb-history button", "Try the command") |> render_click()
      assert has_element?(view, "#latest-evidence pre", "Policy denied execution.")
    end
  end

  test "compares a capture with an edited live file", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/scenarios/compare-capture")
    view |> form("#run-config", config: %{input: "Before", edit: "After"}) |> render_submit()
    for _ <- 1..3, do: view |> element("button", "Run next step") |> render_click()

    assert has_element?(view, "#wb-run-status.badge-success")
    assert has_element?(view, "pre", "Before")
    assert has_element?(view, "pre", "After")
  end

  test "keeps search and type when returning from an archived source preview", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/?kind=reference")

    view
    |> form("#workbench-search", q: "original marketplace listing", kind: "reference")
    |> render_change()

    assert_patch(view, "/?kind=reference&q=original+marketplace+listing")
    assert has_element?(view, "#result-count", "1")

    view
    |> element("#journey-index a.wb-journey-row", "Original Marketplace listing resource")
    |> render_click()

    assert_patch(
      view,
      "/workbench/archive-marketplace-listing?kind=reference&q=original+marketplace+listing"
    )

    assert has_element?(view, ".guide code", "~/Source/_ArchivedJido/jido_marketplace")
    assert has_element?(view, ".wb-journey-levels a", "Source archives")
    refute has_element?(view, "#run-config")
    assert has_element?(view, "#highlighted-source code.language-elixir span")
    assert has_element?(view, "#highlighted-source code", "Ash.Resource")

    view |> element(".wb-nav a", "Journeys") |> render_click()
    assert_patch(view, "/journeys?kind=reference&q=original+marketplace+listing")
    assert has_element?(view, "#result-count", "1")

    view
    |> element("#journey-index a.wb-journey-row", "Original Marketplace listing resource")
    |> render_click()

    view |> form("#workbench-search", q: "") |> render_change()
    assert_patch(view, "/workbench/archive-marketplace-listing?kind=reference")
    view |> element(".wb-nav a", "Journeys") |> render_click()
    assert_patch(view, "/journeys?kind=reference")
    assert has_element?(view, "#result-count", "17")
  end

  test "runs examples across the V3 journeys", %{conn: conn} do
    examples = [
      {"chat-delivery", %{text: "Order 42"}, 2, "Chat rejected the delivery ID mismatch."},
      {"connect-catalog", %{tool: "mcp.tools.list"}, 2, "mcp.tools.list"},
      {"connect-catalog", %{tool: "mcp.tool.call"}, 2, "mcp.tool.call"},
      {"marketplace-demand", %{boost: "20"}, 3, "63"},
      {"lab-bus-swarm", %{count: "3"}, 2, "Subscriber 1, Subscriber 2, Subscriber 3"},
      {"workspace-source-index", %{scope: "all files"}, 3, "Project /project.ex"},
      {"workspace-source-index", %{scope: "listing only"}, 3, "Listing /listing.ex"},
      {"v3-review-risk", %{decision: "revise"}, 3, "None"},
      {"v3-review-risk", %{decision: "stop"}, 3, "Stopped with the risk section unresolved."},
      {"ash-folio", %{title: "Triage the order"}, 3, "Triage the order"},
      {"workspace-shared-board", %{observation: "Need photos"}, 3, "Reviewed: Need photos"},
      {"marketplace-demand", %{boost: "10"}, 3, "53"},
      {"marketplace-listing", %{title: "Lab camera", price: "5000"}, 3, "5000"},
      {"lab-request-reply", %{message: "Check the order"}, 3, "ID and message match."},
      {"old-jido-failed-turn", %{reason: "Missing details"}, 2,
       "The agent state and revision stayed the same."}
    ]

    for {id, config, steps, evidence} <- examples do
      {:ok, view, _html} = live(recycle(conn), "/scenarios/" <> id)

      if id == "marketplace-listing" do
        view |> element("button[phx-value-tab=checks]") |> render_click()
      end

      view |> form("#run-config", config: config) |> render_submit()

      for _ <- 1..steps do
        assert has_element?(view, "button", "Run next step"), render(view)
        view |> element("button", "Run next step") |> render_click()
      end

      assert has_element?(view, "#wb-run-status.badge-success"), render(view)
      assert has_element?(view, "#latest-evidence pre", evidence), render(view)
    end
  end

  test "each archived example links to a V3 entry" do
    entries = Jido.Lab.Catalog.all()
    ids = Enum.map(entries, & &1.id)
    assert Enum.uniq(ids) == ids

    for entry <- entries, entry.kind == :reference do
      assert successor = Jido.Lab.Catalog.fetch(entries, entry.successor)
      assert successor.kind in [:runnable, :planned]
      assert Enum.any?(successor.predecessors, &(&1.id == entry.id))
    end
  end

  test "finds a promoted outline as a runnable entry and preserves its related links", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, "/?q=transcript&kind=planned")
    assert has_element?(view, "#result-count", "1")

    assert has_element?(
             view,
             "#journey-index a.wb-journey-row",
             "Capture a chat transcript as an artifact"
           )

    refute has_element?(
             view,
             "#journey-index a.wb-journey-row",
             "Collect evidence from a sample repository"
           )

    view
    |> form("#workbench-search", q: "collect evidence from a sample repository", kind: "")
    |> render_change()

    assert has_element?(view, "#result-count", "1")

    view
    |> element("#journey-index a.wb-journey-row", "Collect evidence from a sample repository")
    |> render_click()

    assert has_element?(view, "h1", "Collect evidence from a sample repository")
    assert has_element?(view, "#run-config")
    refute has_element?(view, "#planned-example")

    view |> element("#scenario-lineage a", "Repository investigation") |> render_click()
    assert has_element?(view, "#highlighted-source")
    view |> element("#scenario-lineage a", "Open the Jido V3 example") |> render_click()
    view |> element("#scenario-lineage a", "Open the parent scenario") |> render_click()

    view
    |> element("#scenario-lineage a", "Collect evidence from a sample repository")
    |> render_click()

    assert has_element?(view, "#run-config")
  end

  test "opens the demand scenario from the retired counter URL", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/scenarios/marketplace-counter")
    assert has_element?(view, "h1", "Boost, cool, and decay a demand score")
    assert has_element?(view, "#scenario-lineage a", "Original Marketplace counter")
  end

  test "filters interactive entries and updates an isolated Ash listing from chat and the table form",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/?q=ash_jido")
    view |> form("#workbench-search", kind: "interactive") |> render_change()
    assert_patch(view, "/?kind=interactive&q=ash_jido")
    assert has_element?(view, "#result-count", "1")

    view
    |> element("#journey-index a.wb-journey-row", "Update an Ash listing through a Jido action")
    |> render_click()

    child = find_live_child(view, "interaction-marketplace-listing")
    assert has_element?(child, "#interactive-listing-row td", "$10.00")

    child |> form("#listing-chat", chat: %{text: "What is the current price?"}) |> render_submit()
    assert render_async(child) =~ "Vintage camera costs $10.00."

    child |> form("#listing-chat", chat: %{text: "Set price to $37.45."}) |> render_submit()
    assert has_element?(child, "#interactive-listing-row td", "$37.45")
    assert has_element?(child, "#listing-messages", "through AshJido")

    child |> form("#listing-chat", chat: %{text: "set price to 0"}) |> render_submit()
    assert has_element?(child, "#interactive-listing-row td", "$37.45")

    child |> form("#listing-price", price: %{cents: "5100"}) |> render_submit()
    assert has_element?(child, "#interactive-listing-row td", "$51.00")

    {:ok, other_view, _html} = live(recycle(conn), "/scenarios/marketplace-listing")
    other_child = find_live_child(other_view, "interaction-marketplace-listing")
    assert has_element?(other_child, "#interactive-listing-row td", "$10.00")
  end

  test "finds a scenario by package combination and shows an empty state", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/journeys?q=jido_connect+ash_jido")
    assert has_element?(view, "#journey-index h2", "Support operations")
    assert has_element?(view, "#journey-index h3", "Send an escalated case to engineering")

    assert has_element?(
             view,
             "#journey-index a.wb-journey-row",
             "Open a GitHub issue from an Ash case"
           )

    refute has_element?(view, "#journey-index a.wb-journey-row", "Telegram case lookup")

    view |> form("#workbench-search", q: "no-such-package") |> render_change()
    assert has_element?(view, "#journey-index", "No scenarios match these filters")
  end

  test "serves the Phoenix and LiveView browser clients", %{conn: conn} do
    for asset <- ["phoenix.min.js", "phoenix_live_view.min.js"] do
      assert conn |> get("/vendor/" <> asset) |> response(200) |> byte_size() > 0
    end
  end
end
