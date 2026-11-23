defmodule Jido.Lab.DocumentationChecks do
  use Jido.Lab.Scenario

  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Realm

  @pages %{
    "index.md" =>
      "# Start\n[Guide](guide/start.md)\n[Setup](setup.md)\n[Home](https://example.invalid/)\n",
    "guide/start.md" => "# Guide\n[Start](../index.md)\n[API](api.md)\n[Help](../help.md)\n"
  }
  @html """
  <!doctype html>
  <html lang="en">
    <title>Contact</title>
    <main>
      <label for="email">Email</label><input type="email" id="email">
      <input type="tel" id="phone">
      <img id="separator" src="line.png" alt="">
      <img id="trend" src="trend.png">
    </main>
  </html>
  """

  defmodule Agent do
    use Jido.Agent, name: "lab_documentation_checks", plugins: [Jido.Realm.Plugin]

    alias Jido.Lab.DocumentationChecks.Checks

    realms do
      realm(:docs, profile: :files)
    end

    routes do
      signal_source("/lab/documentation-checks")

      route "lab.documentation_checks.links", as: :links do
        action %{pages: pages},
          schema: Jido.Joi.object(%{pages: Jido.Joi.list(Jido.Joi.string())}),
          context: context do
          Checks.links(context, pages)
        end

        state(:unchanged)
        reply("lab.documentation_checks.links_checked", from: output())
      end

      route "lab.documentation_checks.labels", as: :labels do
        action %{}, context: context do
          with {:ok, %{content: html}} <- Jido.Realm.file(context, :docs, :read, "contact.html") do
            Checks.labels(html)
          end
        end

        state(:unchanged)
        reply("lab.documentation_checks.labels_checked", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "documentation-checks",
      primary_agent: %{
        module: Jido.Lab.DocumentationChecks.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "Report broken relative links and missing labels in local documentation.",
      packages: ~w(jido jido_realm),
      fixture: "Markdown tree, HTML preview, and scripted evidence review"
    }
  end

  @impl true
  def steps do
    [
      {"Locate the broken local links", &prove_links/1},
      {"Locate the missing accessibility labels", &prove_labels/1}
    ]
  end

  def exercise_page(html) do
    with_files(%{"contact.html" => html}, &call(&1, Agent.labels_signal!(%{})))
  end

  defp with_files(files, run) do
    root = Path.join(System.tmp_dir!(), "lab-documentation-#{Jido.Id.uuid7()}")

    with :ok <- File.mkdir(root) do
      try do
        with :ok <- seed(root, files) do
          Runtime.with_agent(Agent, run,
            plugin_runtime_options: [{Realm.Plugin, bindings: %{docs: [root: root]}}]
          )
        end
      after
        File.rm_rf(root)
      end
    end
  end

  defp seed(root, files) do
    Enum.reduce_while(files, :ok, fn {name, content}, :ok ->
      path = Path.join(root, name)

      with :ok <- File.mkdir_p(Path.dirname(path)),
           :ok <- File.write(path, content) do
        {:cont, :ok}
      else
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp call(agent, signal) do
    case Jido.AgentServer.call(agent, signal) do
      {:ok, %{status: :committed, reply: %{data: %{issues: issues}}}} -> {:ok, issues}
      {:ok, %{status: :failed, error: reason}} -> {:error, reason}
      {:error, _} = error -> error
    end
  end

  defp prove_links(state) do
    signal = Agent.links_signal!(%{pages: ["index.md", "guide/start.md"]})

    with {:ok, broken} <- with_files(@pages, &call(&1, signal)),
         {:ok, review} <-
           ScriptedReview.run(
             "Check for three missing destinations and their source lines.",
             broken,
             "The report identifies all three missing files and their source lines."
           ) do
      list = Enum.map_join(broken, "\n", &"#{&1.source}:#{&1.line} → #{&1.destination}")
      {:ok, state, [{"Broken links", list}, {"Scripted model review", review}]}
    end
  end

  defp prove_labels(state) do
    with {:ok, missing} <- exercise_page(@html),
         {:ok, review} <-
           ScriptedReview.run(
             "Check which field lacks a label and which image lacks alternative text.",
             missing,
             "The report identifies the phone field and the trend image."
           ) do
      {:ok, state,
       [{"Missing labels", Enum.join(missing, "\n")}, {"Scripted model review", review}]}
    end
  end
end
