defmodule Jido.Lab.IndependentPatchAcceptance do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../verdict.ex",
      "../../harness/acp_fixture.ex",
      "../../harness/fixture_acp.exs",
      {"detached_run.ex", "../coding_cli_task_runner/scenario.ex"}
    ]

  alias Jido.Lab.Journeys.SoftwareDelivery.Agent

  alias Jido.Lab.{ACPFixture, ScriptedReview}
  alias Jido.Lab.Journeys.SoftwareDelivery.CodingRun
  alias Jido.Lab.IndependentPatchAcceptance.Verdict
  alias Jido.Realm.Host, as: Realm
  alias Jidoka.UI
  alias Jidoka.UI.{SurfaceCatalog.Basic, Renderer.Text, Surface}

  import ACPFixture, only: [git: 2]

  @formatter """
  defmodule ReportFormatter do
    def format_title(title), do: "Report: " <> title
  end
  """

  @candidate_test """
  Code.require_file("formatter.exs", __DIR__)
  unless ReportFormatter.format_title(" Q4 ") == "Report: Q4", do: exit({:shutdown, 1})
  """

  @acceptance [{" Q4 ", "Report: Q4\n"}, {"Inventory", "Report: Inventory\n"}]

  @impl true
  def definition do
    %{
      id: "independent-patch-acceptance",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.patch_acceptance.record")
      },
      summary: "Grade two exact Harness commits with fixed tests in a separate checkout.",
      packages: ~w(jido ash_jido jido_harness jido_realm jidoka_ui),
      fixture: "Local Git and Elixir ACP fixture with scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Check both commits and show their saved verdicts", &prove/1}]

  def exercise do
    ACPFixture.with_executable(fn root, executable ->
      source = Path.join(root, "candidate")
      verification = Path.join(root, "verification")

      with :ok <- File.mkdir(source),
           :ok <- seed(source),
           {:ok, _} <- git(source, ["init", "--quiet"]),
           {:ok, base} <- commit(source, "Seed"),
           {:ok, weak} <- candidate(source, executable, base, "formatter weaken", "Weaken test"),
           {:ok, fixed} <-
             candidate(source, executable, base, "formatter repair", "Fix formatter"),
           {:ok, _} <- git(root, ["clone", "--quiet", "--no-local", source, verification]),
           {:ok, rejected} <- grade(verification, weak),
           {:ok, accepted} <- grade(verification, fixed) do
        Agent.with_fixture(&record_and_render(&1, [rejected, accepted]))
      end
    end)
  end

  defp seed(source) do
    with {:ok, realm} <-
           Realm.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: source]) do
      try do
        with :ok <- Realm.write(realm, "/formatter.exs", @formatter) do
          Realm.write(realm, "/test_formatter.exs", @candidate_test)
        end
      after
        Realm.close(realm)
      end
    end
  end

  defp candidate(source, executable, base, prompt, message) do
    with {:ok, _} <- git(source, ["checkout", "--quiet", "--detach", base]),
         {:ok, _} <- CodingRun.run_fixture_in(source, executable, prompt),
         {:ok, sha} <- commit(source, message),
         {:ok, _} <- git(source, ["branch", String.replace(prompt, " ", "-"), sha]) do
      {:ok, sha}
    end
  end

  defp commit(source, message) do
    with {:ok, _} <- git(source, ["add", "formatter.exs", "test_formatter.exs"]),
         {:ok, _} <- git(source, ["commit", "--quiet", "-m", message]),
         {:ok, sha} <- git(source, ["rev-parse", "HEAD"]) do
      {:ok, String.trim(sha)}
    end
  end

  defp grade(verification, sha) do
    with {:ok, _} <- git(verification, ["checkout", "--quiet", "--detach", sha]),
         {:ok, head} <- git(verification, ["rev-parse", "HEAD"]),
         true <- String.trim(head) == sha,
         {_, 0} <- ACPFixture.elixir(verification, ["test_formatter.exs"]) do
      accepted =
        Enum.all?(@acceptance, fn {title, expected} ->
          args = [
            "-r",
            "formatter.exs",
            "-e",
            "IO.puts(ReportFormatter.format_title(hd(System.argv())))",
            "--",
            title
          ]

          ACPFixture.elixir(verification, args) ==
            {expected, 0}
        end)

      {:ok, %{commit_sha: sha, accepted: accepted}}
    else
      other -> {:error, {:fixture_grade_failed, sha, other}}
    end
  end

  defp record_and_render(agent, [rejected, accepted]) do
    with {:ok, first} <- record(agent, rejected) do
      try do
        render_second(agent, first, accepted)
      after
        Ash.destroy!(first)
      end
    end
  end

  defp render_second(agent, first, verdict) do
    with {:ok, second} <- record(agent, verdict) do
      try do
        owner = Jido.AgentServer.snapshot(agent).agent_address

        with {:ok, text} <- render(owner, [first, second]) do
          {:ok, %{rejected: first.commit_sha, accepted: second.commit_sha, text: text}}
        end
      after
        Ash.destroy!(second)
      end
    end
  end

  defp record(agent, verdict) do
    with {:ok, %{status: :committed, reply: %{data: %{id: id}}}} <-
           Jido.AgentServer.call(agent, Agent.record_signal!(verdict)) do
      Ash.get(Verdict, id)
    end
  end

  defp render(owner, records) do
    catalog = Basic.catalog()

    view =
      UI.define!(
        %{
          name: "patch-verdicts",
          catalog: catalog.id,
          root: "verdicts",
          nodes: %{
            "verdicts" => %{component: "key_value", props: %{"entries" => UI.bind("/entries")}}
          }
        },
        catalog: catalog
      )

    entries =
      Enum.map(records, fn record ->
        %{
          "label" => record.commit_sha,
          "value" => if(record.accepted, do: "Accepted", else: "Rejected")
        }
      end)

    with {:ok, projection} <- UI.project(view, %{"entries" => entries}),
         {:ok, region} <-
           UI.instantiate(projection, id: "verdicts", owner: owner, revision: 1, catalog: catalog),
         {:ok, surface} <- Surface.compose("patch-verdicts", region) do
      Text.render(surface, catalog: catalog)
    end
  end

  defp prove(state) do
    with {:ok, evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Verify the fixed acceptance suite rejected the weakened assertion and accepted the formatter fix.",
             evidence.text,
             "The fixed acceptance suite rejected the weakened test and accepted the formatter fix."
           ) do
      {:ok, state,
       [
         {"Weak commit", evidence.rejected},
         {"Corrected commit", evidence.accepted},
         {"Saved verdicts", evidence.text},
         {"Scripted model review", review}
       ]}
    end
  end
end
