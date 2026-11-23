defmodule Jido.Lab.Web.TurnMemoryLiveTest do
  use Jido.Lab.Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  test "compares the two histories and commits both replays", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/journeys/agent-operations/restore-turn-context")
    assert has_element?(view, "#journey-title", "Restore the context for a turn")

    view
    |> element("#journey-page a.wb-journey-row", "Compare full and filtered turn history")
    |> render_click()

    view |> form("#run-config", config: %{turns: "1"}) |> render_submit()

    next(view)
    assert has_element?(view, "#latest-evidence", "Committed prior turns")

    next(view)
    assert has_element?(view, "#latest-evidence", "11 in each history, with identical content")
    assert has_element?(view, "#latest-evidence", "22 entries")
    assert has_element?(view, "#latest-evidence", "12 entries")

    next(view)
    assert has_element?(view, "#wb-run-status.badge-success")
    assert has_element?(view, "#latest-evidence", "Both replays committed")
    assert has_element?(view, "#latest-evidence", "7 in each replay")
  end

  test "recovers and clears the result of a turn that outlives its caller", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/scenarios/turn-memory-recovery")
    view |> form("#run-config", config: %{request: "Lab incident"}) |> render_submit()

    next(view)
    assert has_element?(view, "#latest-evidence", "Exited before the model could finish")
    assert has_element?(view, "#latest-evidence", "0 → 1")
    assert has_element?(view, "#latest-evidence", "Unavailable with default submission")

    next(view)
    assert has_element?(view, "#wb-run-status.badge-success")
    assert has_element?(view, "#latest-evidence", "The upstream connection pool is at capacity.")

    assert has_element?(
             view,
             "#latest-evidence",
             "Admission blocked while the result was retained"
           )

    assert has_element?(view, "#latest-evidence", "Result cleared and admission reopened")
  end

  defp next(view), do: view |> element("button", "Run next step") |> render_click()
end
