defmodule Jido.Lab.Web.WorkbenchLiveTest do
  use Jido.Lab.Web.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Jido.Lab.Web.Workbench

  test "opens the journey index from the home and workbench routes", %{conn: conn} do
    for path <- ["/", "/journeys", "/workbench"] do
      {:ok, view, _html} = live(conn, path)
      assert has_element?(view, "#journey-index")
    end
  end

  test "shows the empty state when there are no journeys" do
    html = render_component(&Workbench.journey_index/1, journeys: [], filters: %{})
    assert html =~ "No journeys yet."
    refute html =~ "No scenarios match these filters."
  end

  test "filters the explorer to scenarios with live or scripted inference", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/workbench/req-llm-verified-patch")

    view |> form("#workbench-search", kind: "llm") |> render_change()

    assert_patch(view, "/workbench/req-llm-verified-patch?kind=llm")
    assert has_element?(view, "#workbench-search option[value=llm][selected]", "LLM scenarios")
    assert has_element?(view, "#journey-tree a", "ReqLLM verified patch")
    assert has_element?(view, "#journey-tree a", "Fix a failing ReqLLM regression test")
    refute has_element?(view, "#journey-tree a", "Preserve a concurrent edit")
  end

  test "the Workbench runs the ReqLLM patch through the memory Realm", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/workbench/req-llm-verified-patch")

    assert has_element?(view, ".wb-step-table code", "jido.ai.request")
    assert has_element?(view, "#wb-start-run[aria-describedby=wb-run-inference]")
    assert has_element?(view, "#wb-run-inference strong", "Scripted LLM responses")
    assert has_element?(view, "#wb-run-inference", "Set up a live model in Settings")

    refute has_element?(view, "#run-config select[name='config[inference]']")
    view |> form("#run-config") |> render_submit()

    assert has_element?(view, "#wb-run-status", "Completed")
    assert has_element?(view, "#latest-evidence", "jido.ai.request")
    assert has_element?(view, "#latest-evidence", "Before revision")
    assert has_element?(view, "#latest-evidence", "Expected change")
    assert has_element?(view, "#latest-evidence", "Observed revision")
    assert has_element?(view, "#latest-evidence", "Observed diff")
  end

  test "the Workbench shows and runs three ReqLLM signal steps", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/workbench/req-llm-inspect")

    assert has_element?(view, ".wb-step-table code", "realm.file.list")
    assert has_element?(view, ".wb-step-table code", "realm.file.search")
    assert has_element?(view, ".wb-step-table code", "realm.file.read_revision")

    view |> form("#run-config") |> render_submit()
    view |> element("#wb-next-step") |> render_click()
    assert has_element?(view, "#wb-run-status", "Running")
    assert has_element?(view, "#latest-evidence", "realm.file.list")

    view |> element("button[phx-click=run-all]") |> render_click()
    assert has_element?(view, "#wb-run-status", "Completed")
    assert has_element?(view, "#latest-evidence", "realm.file.read_revision")
    assert has_element?(view, "#latest-evidence", "lib/req_llm/map_access.ex")
    assert has_element?(view, "#latest-evidence", "Unchanged")
  end

  test "an unknown scenario opens the unavailable view", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/workbench/unknown")
    assert has_element?(view, "#missing-scenario-title", "Scenario unavailable")
  end

  test "the factory Workbench recovers a draft after a lost reply", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/workbench/lost-publication-reply")

    view
    |> form("#run-config")
    |> render_submit(%{"config" => %{"failure" => "after-create"}})

    view |> element("button[phx-click=run-all]") |> render_click()

    assert has_element?(view, "#wb-run-status", "Completed")
    assert has_element?(view, "#latest-evidence", "already_published")
    assert has_element?(view, "#latest-evidence", "Chat replies")
  end

  test "the issue-to-draft Workbench keeps the replies and calls under their own steps", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, "/workbench/req-llm-issue-to-draft")

    view |> form("#run-config") |> render_submit()
    view |> element("#wb-next-step") |> render_click()
    assert has_element?(view, "#wb-step-trace-1 summary", "Trace")
    assert has_element?(view, "#wb-step-trace-1 .wb-trace-actions", "read_issue_source")
    assert has_element?(view, "#wb-step-trace-1 .wb-trace-actions", "record_issue_patch")
    assert has_element?(view, "#wb-step-trace-1 .wb-trace-call", "Realm.read_revision")
    assert has_element?(view, "#wb-step-trace-1 .wb-trace-reply", "coding.issue.proposed")
    assert has_element?(view, "#wb-step-trace-1 .wb-trace-reply pre", "value -> value || default")
    refute has_element?(view, "#wb-step-trace-2")

    view |> element("button[phx-click=run-all]") |> render_click()
    assert has_element?(view, "#wb-run-status", "Completed")
    assert has_element?(view, "#wb-step-trace-3 .wb-trace-call", "Realm.exec")

    assert has_element?(
             view,
             "#wb-step-trace-3 .wb-trace-reply pre",
             "Regression checks: 2/3 passed"
           )

    assert has_element?(view, "#wb-step-trace-6 .wb-trace-call", "Realm.replace_text")

    assert has_element?(
             view,
             "#wb-step-trace-10 .wb-trace-reply pre",
             "Regression checks: 3/3 passed"
           )

    assert has_element?(view, "#wb-step-trace-13 .wb-trace-call", "github.pull_request.create")
    assert has_element?(view, "#wb-step-trace-13 .wb-trace-reply summary", "Published")
    refute has_element?(view, "#wb-step-trace-13 .wb-trace-inspect details[open]")
    refute has_element?(view, "#wb-step-trace-14 .wb-trace-call", "github.pull_request.create")
    assert has_element?(view, "#wb-step-trace-14 .wb-trace-reply pre", ":already_published")
    refute render(view) =~ "fixture-token"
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
    for path <- ["/journeys/unknown", "/journeys/unknown/unknown"] do
      {:ok, view, _html} = live(conn, path)
      assert has_element?(view, "#journey-title", "Journey or use case unavailable")
      view |> element("main a", "Browse journeys") |> render_click()
      assert_patch(view, "/journeys")
    end
  end

  test "serves the Phoenix and LiveView browser clients", %{conn: conn} do
    for asset <- ["phoenix.min.js", "phoenix_live_view.min.js"] do
      assert conn |> get("/vendor/" <> asset) |> response(200) |> byte_size() > 0
    end
  end
end
