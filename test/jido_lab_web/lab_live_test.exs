defmodule JidoLabWeb.LabLiveTest do
  use JidoLabWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "finds a scenario, prepares custom inputs, and steps a real agent run", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")
    assert has_element?(view, ".catalog-sidebar a", "Agent integrations")
    assert length(Regex.scan(~r/class="result"/, render(view))) == length(JidoLab.Catalog.all())
    refute has_element?(view, ".pagination")
    view |> form("#scenario-search", q: "agent copy") |> render_change()
    assert_patch(view, "/?q=agent+copy")
    assert has_element?(view, "#result-count", "1 result")

    view
    |> element("a.result", "Generate a report with an agent")
    |> render_click()

    assert_patch(view, "/scenarios/agent-copy?q=agent+copy")

    assert has_element?(view, "#latest-evidence", "Start a run to see its output here.")
    assert has_element?(view, ".scenario-sidebar #run-config")
    view |> form("#run-config", config: %{input: "Custom report"}) |> render_submit()
    assert has_element?(view, ".status.running")
    assert has_element?(view, ".steps li[aria-current=step]", "Inspect the input file")

    view |> element("button[phx-value-id=cat]") |> render_click()
    assert has_element?(view, "#latest-evidence pre", "Custom report")

    view |> element("#source-preview button", "workspace.ex") |> render_click()
    assert has_element?(view, "#highlighted-source code", "defmodule JidoLab.Workspace")
    assert has_element?(view, "#latest-evidence pre", "Custom report")

    view |> element("button", "Run next step") |> render_click()
    assert has_element?(view, "#latest-evidence h3", "Inspect the input file")
    assert has_element?(view, ".previous-evidence .evidence-item summary", "cat /input.txt")

    view |> element("button", "Close source") |> render_click()
    refute has_element?(view, "#highlighted-source")
    assert has_element?(view, ".steps li[aria-current=step]", "Send the copy signal")

    for _ <- 1..2, do: view |> element("button", "Run next step") |> render_click()

    assert has_element?(view, ".status.passed", "Passed")
    assert has_element?(view, "pre", "Report bytes match the configured input.")
    assert has_element?(view, "pre", "Custom report")
  end

  test "validates input, allows a stop, and runs both branches of the read-only example", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, "/scenarios/read-only")

    view |> form("#run-config", config: %{command: "write"}) |> render_submit()
    view |> element("button", "Stop run") |> render_click()
    assert has_element?(view, ".status.stopped")

    invalid = render_submit(view, "start", %{"config" => %{"command" => "other"}})
    assert invalid =~ "Check the value for Command to attempt."

    for command <- ["touch", "write"] do
      view |> form("#run-config", config: %{command: command}) |> render_submit()
      for _ <- 1..3, do: view |> element("button", "Run next step") |> render_click()

      assert has_element?(view, ".status.passed")
      assert has_element?(view, "pre", "Policy denied execution.")
    end
  end

  test "compares a capture with an edited live file", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/scenarios/compare-capture")
    view |> form("#run-config", config: %{input: "Before", edit: "After"}) |> render_submit()
    for _ <- 1..3, do: view |> element("button", "Run next step") |> render_click()

    assert has_element?(view, ".status.passed")
    assert has_element?(view, "pre", "Before")
    assert has_element?(view, "pre", "After")
  end

  test "keeps chapter, group, search, and type when returning from a source preview", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, "/?kind=reference")
    view |> element(".catalog-sidebar a", "Marketplace") |> render_click()
    assert_patch(view, "/?chapter=Marketplace&kind=reference")

    view |> element(".catalog-groups a", "Ash resources") |> render_click()
    assert_patch(view, "/?chapter=Marketplace&group=Ash+resources&kind=reference")
    assert has_element?(view, ".catalog-groups a[aria-current=page]", "Ash resources")

    view
    |> form("#scenario-search", q: "original marketplace listing", kind: "reference")
    |> render_change()

    assert_patch(
      view,
      "/?chapter=Marketplace&group=Ash+resources&kind=reference&q=original+marketplace+listing"
    )

    view |> element("a.result", "Original Marketplace listing resource") |> render_click()
    assert has_element?(view, ".guide code", "~/Source/_ArchivedJido/jido_marketplace")
    refute has_element?(view, "#run-config")

    assert has_element?(view, "#highlighted-source code.language-elixir span")
    assert has_element?(view, "#highlighted-source code", "Ash.Resource")

    view |> element("a.back") |> render_click()

    assert_patch(
      view,
      "/?chapter=Marketplace&group=Ash+resources&kind=reference&q=original+marketplace+listing"
    )

    assert has_element?(view, "#result-count", "1 result")
  end

  test "runs examples across the V3 package chapters", %{conn: conn} do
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
      {"marketplace-counter", %{amount: "5"}, 2, "10"},
      {"marketplace-listing", %{title: "Lab camera", price: "5000"}, 3, "5000"},
      {"lab-request-reply", %{message: "Check the order"}, 3, "ID and message match."},
      {"old-jido-failed-turn", %{reason: "Missing details"}, 2,
       "The agent state and revision stayed the same."}
    ]

    for {id, config, steps, evidence} <- examples do
      {:ok, view, _html} = live(recycle(conn), "/scenarios/" <> id)
      view |> form("#run-config", config: config) |> render_submit()

      for _ <- 1..steps do
        assert has_element?(view, "button", "Run next step"), render(view)
        view |> element("button", "Run next step") |> render_click()
      end

      assert has_element?(view, ".status.passed"), render(view)
      assert has_element?(view, "pre", evidence)
    end
  end

  test "each archived example links to a distinct V3 entry" do
    entries = JidoLab.Catalog.all()
    ids = Enum.map(entries, & &1.id)
    assert Enum.uniq(ids) == ids

    for entry <- entries, entry.kind == :reference do
      assert successor = JidoLab.Catalog.fetch(entries, entry.successor)
      assert successor.kind in [:runnable, :planned]
      assert Enum.any?(successor.predecessors, &(&1.id == entry.id))
    end
  end

  test "filters planned entries and follows their archive links", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/?chapter=Workspace&kind=planned")
    assert has_element?(view, "#result-count", "3 results")

    view |> element("a.result", "Collect evidence from a sample repository") |> render_click()
    assert has_element?(view, "#planned-example", "Expected evidence")
    refute has_element?(view, "#run-config")
    refute has_element?(view, "#run-evidence")

    view |> element("#scenario-lineage a", "Repository investigation") |> render_click()
    assert has_element?(view, "#highlighted-source")
    view |> element("#scenario-lineage a", "Open the Jido V3 example") |> render_click()
    assert has_element?(view, "#planned-example")
  end

  test "filters interactive entries and updates an isolated Ash listing from chat and the table form",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/?chapter=AshJido")
    view |> form("#scenario-search", kind: "interactive") |> render_change()
    assert_patch(view, "/?chapter=AshJido&kind=interactive")
    assert has_element?(view, "#result-count", "1 result")

    view |> element("a.result", "Update an Ash listing through a Jido action") |> render_click()
    child = find_live_child(view, "interaction-marketplace-listing")
    assert has_element?(child, "#interactive-listing-row td", "$10.00")

    child |> form("#listing-chat", chat: %{text: "What is the current price?"}) |> render_submit()
    assert has_element?(child, "#listing-messages", "Vintage camera costs $10.00.")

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

  test "paginates larger catalogs within chapter and group sections" do
    entry = hd(JidoLab.Catalog.all())
    entries = for number <- 1..51, do: %{entry | id: "example-#{number}"}
    first = JidoLab.Catalog.page(entries, %{})
    second = JidoLab.Catalog.page(entries, %{"page" => "2"})

    assert first.pages == 2
    assert [{_, _, rows}] = first.sections
    assert length(rows) == 50
    assert [{_, _, [%{id: "example-51"}]}] = second.sections
  end

  test "serves the Phoenix and LiveView browser clients", %{conn: conn} do
    for asset <- ["phoenix.min.js", "phoenix_live_view.min.js"] do
      assert conn |> get("/vendor/" <> asset) |> response(200) |> byte_size() > 0
    end
  end
end
