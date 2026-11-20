defmodule JidoLabWeb.CalculatorRepairLiveTest do
  use JidoLabWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  test "shows the skill, checked edit, and Shell evidence for both faults", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/?chapter=Workspace&group=Jido+Work")

    view
    |> element("a.result", "Repair a calculator and verify it through Jido Shell")
    |> render_click()

    view |> element("#source-preview button", "commands.md") |> render_click()
    assert has_element?(view, "#highlighted-source code", "Repair commands")

    for {fault, original} <- [{"subtraction", "left - right"}, {"multiplication", "left * right"}] do
      view |> form("#run-config", config: %{fault: fault}) |> render_submit()

      view |> element("button[phx-value-id=cat]") |> render_click()
      assert has_element?(view, "#latest-evidence pre", original)

      next(view)
      assert has_element?(view, "#latest-evidence pre", original)

      next(view)

      assert has_element?(
               view,
               "#latest-evidence pre",
               "load_skill → load_skill_resource → read_file → edit_file → run_shell"
             )

      next(view)
      assert has_element?(view, "#wb-run-status.badge-success", "Passed")
      assert has_element?(view, "#latest-evidence pre", "cat /lib/calculator.ex")
      assert has_element?(view, "#latest-evidence pre", "left + right")
      refute has_element?(view, "#latest-evidence pre", original)
    end
  end

  defp next(view), do: view |> element("button", "Run next step") |> render_click()
end
