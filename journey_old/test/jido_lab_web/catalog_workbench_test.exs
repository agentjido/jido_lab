defmodule Jido.Lab.Web.CatalogWorkbenchTest do
  use Jido.Lab.Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Jido.Lab.{Catalog, Journeys, Run, Scenario}

  test "each catalog entry opens in the workbench and lists every declared source file", %{
    conn: conn
  } do
    entries = Catalog.all()
    journeys = Journeys.all(entries)

    for entry <- entries do
      {journey, use_case} = Journeys.for_scenario(journeys, entry.id)
      document = conn |> recycle() |> get("/scenarios/#{entry.id}") |> html_response(200)
      assert document =~ ~s(id="lab-workbench"), entry.id
      tree = LazyHTML.from_document(document)
      assert tree |> LazyHTML.query("h1") |> LazyHTML.text() == entry.title

      assert has_text?(
               tree,
               ".wb-journey-levels a[href='/journeys/#{journey.id}']",
               journey.title
             )

      assert has_text?(
               tree,
               ".wb-journey-levels a[href='/journeys/#{journey.id}/#{use_case.id}']",
               use_case.title
             )

      assert has_text?(tree, "#journey-tree a[aria-current=page] span", entry.title)

      files =
        tree
        |> LazyHTML.query("#source-preview [phx-value-file]")
        |> LazyHTML.attribute("phx-value-file")

      assert files == Enum.map(entry.files, &elem(&1, 0)), entry.id

      source_links =
        tree
        |> LazyHTML.query("#planned-example a, #example-source-template")
        |> LazyHTML.attribute("href")

      assert source_links == List.wrap(entry[:source_url]), entry.id

      if entry.kind == :runnable do
        assert has_text?(tree, "#wb-packages-title", "Packages in this example"), entry.id
      end
    end
  end

  test "places each catalog entry once across the journeys and keeps the Eve source links" do
    entries = Catalog.all()
    journeys = Journeys.all(entries)

    ids =
      for journey <- journeys,
          use_case <- journey.use_cases,
          scenario <- use_case.scenarios,
          do: scenario.entry.id

    assert Enum.sort(ids) == Enum.sort(Enum.map(entries, & &1.id))
    assert length(journeys) == length(Enum.uniq_by(journeys, & &1.id))

    for journey <- journeys do
      assert journey.use_cases != []
      assert length(journey.use_cases) == length(Enum.uniq_by(journey.use_cases, & &1.id))
      assert Enum.all?(journey.use_cases, &(&1.scenarios != []))
    end

    eve =
      Enum.filter(
        entries,
        &String.starts_with?(
          &1[:source_url] || "",
          "https://github.com/vercel/eve/tree/main/apps/templates/"
        )
      )

    assert length(eve) == 20
    assert Enum.all?(eve, &is_binary(&1.source_url))
  end

  test "each runnable journey uses one primary agent and source file" do
    journeys = Catalog.all() |> Journeys.all()

    modules =
      for journey <- journeys, journey.id != "source-archives" do
        entries =
          for use_case <- journey.use_cases,
              %{entry: %{kind: :runnable} = entry} <- use_case.scenarios,
              do: entry

        assert [first | _] = entries, journey.id
        module = first.primary_agent.module
        folder = String.replace(journey.id, "-", "_")
        agent_path = Path.expand("lib/jido_lab/scenarios/#{folder}/agent.ex")

        for entry <- entries do
          assert %{module: ^module, file: "agent.ex"} = entry.primary_agent, entry.id

          assert {"agent.ex", {:source, _source, ^agent_path}} =
                   List.keyfind(entry.files, "agent.ex", 0),
                 entry.id
        end

        module
      end

    assert Enum.uniq(modules) == modules
  end

  test "each scenario folder contributes one guide, source list, and test suite" do
    catalog = Catalog.all()
    journeys = Journeys.all(catalog)
    entries = Enum.reject(catalog, &(&1.kind == :reference))

    directories =
      "lib/jido_lab/scenarios/**/scenario.ex"
      |> Path.wildcard()
      |> Enum.map(&Path.dirname/1)
      |> Enum.sort()

    assert Enum.sort(Enum.map(entries, & &1.directory)) == directories

    for entry <- entries do
      {journey, _use_case} = Journeys.for_scenario(journeys, entry.id)
      folder = String.replace(journey.id, "-", "_")

      assert Path.split(entry.directory) == [
               "lib",
               "jido_lab",
               "scenarios",
               folder,
               "examples",
               Path.basename(entry.directory)
             ]

      assert List.keymember?(entry.files, "scenario.ex", 0)
      refute List.keymember?(entry.files, "README.md", 0)

      if entry.kind == :runnable do
        assert String.contains?(entry.guide, "## Expected result")
        assert Enum.all?(entry.tests, &File.regular?/1)
        assert %{module: agent, file: file} = entry[:primary_agent], entry.id
        assert Code.ensure_loaded?(agent), entry.id
        assert function_exported?(agent, :__jido_definition__, 1), entry.id
        assert {^file, {:source, source, _path}} = List.keyfind(entry.files, file, 0), entry.id

        if focus = entry.primary_agent[:focus] do
          assert String.contains?(source, focus), entry.id
        end
      else
        assert String.contains?(entry.guide, "## Expected evidence")
        refute function_exported?(entry.module, :setup, 1)
        refute function_exported?(entry.module, :steps, 0)
        assert entry.tests == []
      end

      for test_file <- entry.tests do
        assert List.keymember?(entry.files, Path.basename(test_file), 0)
      end
    end
  end

  @tag timeout: 200_000
  test "verifies only the selected example through ExUnit", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/workbench/marketplace-demand")
    view |> element("button[phx-value-tab=verify]") |> render_click()
    view |> element("#verify-example") |> render_click()
    render_async(view, 190_000)

    assert has_element?(view, "#verification-status", "Passed"), render(view)
    assert has_element?(view, "#verification-output", "lab_verification")
    refute has_element?(view, "#verification-running")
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

    view
    |> element("#journey-tree button[aria-label='Toggle Marketplace and shopping']")
    |> render_click()

    view
    |> element("#journey-tree button[aria-label='Toggle Manage a marketplace listing']")
    |> render_click()

    view |> element("#journey-tree a[href='/workbench/marketplace-listing']") |> render_click()
    listing = find_live_child(view, "interaction-marketplace-listing")
    listing |> form("#listing-price", price: %{cents: "4850"}) |> render_submit()
    assert has_element?(listing, "#interactive-listing-row", "$48.50")
    assert has_element?(listing, "#listing-action-evidence pre", "4850")

    listing |> element("#listing-action-evidence button") |> render_click()
    assert has_element?(view, ".wb-source-view .wb-code-focus", "Jido.Exec.run")

    view
    |> element("#journey-tree a[href='/workbench/discord-telegram-bridge']")
    |> render_click()

    assert find_live_child(view, "interaction-discord-telegram-bridge").pid == bridge.pid
    assert has_element?(bridge, "#bridge-state", "Running")
    assert has_element?(bridge, "#bridge-messages", "Test delivery")
    assert has_element?(view, ".wb-source-view .wb-code-focus", "MapSet.member?")

    bridge |> element("button", "Stop room") |> render_click()
    assert has_element?(bridge, "#bridge-state", "Stopped")
    refute has_element?(bridge, "#bridge-chat-form")

    view |> element("#journey-tree a[href='/workbench/marketplace-listing']") |> render_click()
    assert find_live_child(view, "interaction-marketplace-listing").pid == listing.pid
    assert has_element?(listing, "#interactive-listing-row", "$48.50")
  end

  defp has_text?(tree, selector, text) do
    tree |> LazyHTML.query(selector) |> LazyHTML.text() == text
  end
end
