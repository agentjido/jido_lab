defmodule Jido.Lab.Web.MigratedSpikesLiveTest do
  use Jido.Lab.Web.ConnCase, async: true

  import Phoenix.LiveViewTest

  @scenarios [
    {"jarvis-proposal", "cognitive_proposal.ex", "Jarvis.Alice.CognitiveProposal", "reply", 2,
     [
       {"complete", "Proposal accepted"},
       {"missing focus", "Proposal rejected. Focus is required."}
     ]},
    {"workspace-skill-package", "skill_package.ex", "JidoWork.SkillPackage", "skill", 3,
     [{"jido", "references/commands.md"}, {"tutor", "references/curriculum.md"}]},
    {"work-system-review", "missing_risk_section.ex", "MissingRiskSection", "decision", 3,
     [
       {"Request revision", "Revised note passed and was accepted."},
       {"End run", "Run ended before revision."}
     ]},
    {"section9-role-policy", "role_policy.ex", "Section9.RolePolicy", "action", 2,
     [
       {"Evaluate candidate", "Evaluator proposal accepted."},
       {"Submit candidate", "Evaluator submission refused."}
     ]}
  ]

  for {id, source, module, param, steps, cases} <- @scenarios do
    test "runs both settings and previews the shared source for #{id}", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/scenarios/#{unquote(id)}")

      view
      |> element(~s(#source-preview button[phx-value-file="#{unquote(source)}"]))
      |> render_click()

      assert has_element?(view, "#highlighted-source code", unquote(module))

      for {input, expected} <- unquote(Macro.escape(cases)) do
        view |> form("#run-config", config: %{unquote(param) => input}) |> render_submit()

        for _ <- 1..unquote(steps) do
          view |> element("button", "Run next step") |> render_click()
        end

        assert has_element?(view, "#wb-run-status.badge-success", "Completed")

        assert Enum.any?(0..(unquote(steps) - 1), fn index ->
                 view
                 |> element(".wb-history button[phx-value-index='#{index}']")
                 |> render_click()

                 has_element?(view, "#latest-evidence", expected)
               end)

        if unquote(id) == "workspace-skill-package" do
          view |> element(".wb-history button[phx-value-index='0']") |> render_click()
          assert has_element?(view, "#latest-evidence", "Path outside the skill package refused.")
        end
      end
    end
  end
end
