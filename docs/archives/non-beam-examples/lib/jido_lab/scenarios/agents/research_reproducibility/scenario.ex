defmodule Jido.Lab.ResearchReproducibility do
  use Jido.Lab.Scenario, sources: ["render.mjs"]

  alias Jido.AI.InferenceClient.Selection
  alias Jido.Lab.Runtime
  alias Jido.Lab.ResearchReproducibility.{Model, Notebook, Passages}
  alias ReqLLM.{Context, Response}

  @questions %{
    "sample_size" => "How many tickets did the study observe?",
    "wait_reduction" => "How many minutes lower was the pilot mean?",
    "scope" => "What time window does the study cover?"
  }

  @claim_schema %{
    "type" => "array",
    "items" => %{
      "type" => "object",
      "required" => ~w(id value citations),
      "properties" => %{
        "id" => %{"type" => "string"},
        "value" => %{"type" => ["integer", "string"]},
        "citations" => %{"type" => "array", "items" => %{"type" => "string"}}
      }
    }
  }

  defmodule Researcher do
    use Jido.Agent, name: "lab_research_reproducibility"

    routes do
      signal_source("/lab/research")

      route "lab.research.brief", as: :brief do
        action %{}, context: context do
          Jido.Lab.ResearchReproducibility.answer_brief(context.signal.data.mode)
        end

        state(:unchanged)
        reply("lab.research.briefed", from: output())
      end

      route "lab.research.notebook", as: :notebook do
        action %{}, context: context do
          Jido.Lab.ResearchReproducibility.render_notebook(context.signal.data)
        end

        state(:unchanged)
        reply("lab.research.rendered", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "research-reproducibility",
      summary: "Check a cited brief and reproduce a figure from the saved analysis script.",
      packages: ~w(jido jido_realm),
      live_view: Jido.Lab.Web.ResearchNotebookLive,
      fixture: "Synthetic ticket observations, fixed passages, and scripted model responses"
    }
  end

  @impl true
  def steps do
    [
      {"Check the three claims and their citations", &prove_brief/1},
      {"Reproduce the SVG in a separate Realm", &prove_notebook/1}
    ]
  end

  def brief(mode \\ :reference), do: call(Researcher.brief_signal!(%{mode: mode}))

  def notebook(rows \\ Notebook.observations(), mode \\ :reference),
    do: call(Researcher.notebook_signal!(%{rows: rows, mode: mode}))

  def answer_brief(mode) do
    input = %{questions: @questions, passages: Passages.text()}

    with {:ok, %{"claims" => claims}} <- generate(input, "claims", @claim_schema, mode) do
      Passages.grade(claims)
    end
  end

  def render_notebook(%{rows: rows, mode: mode}) do
    prompt = "Generate a Node.js script that charts the mean wait in minutes for each workflow."
    input = %{instruction: prompt, observations: rows}

    with {:ok, %{"script" => script}} <- generate(input, "script", %{"type" => "string"}, mode),
         {:ok, figures} <- Notebook.reproduce(script, rows),
         {:ok, bars} <- Notebook.grade(figures, rows) do
      {:ok, Map.put(figures, :bars, bars)}
    end
  end

  defp generate(input, key, property, mode) do
    client = Selection.client!(%{jido_ai_inference_client: Model})
    context = Context.new([Context.user(Jason.encode!(input))])
    schema = %{"type" => "object", "required" => [key], "properties" => %{key => property}}

    with {:ok, response} <- client.generate_object("lab:research", context, schema, mode: mode) do
      {:ok, Response.object(response)}
    end
  end

  defp call(signal) do
    Runtime.with_agent(Researcher, fn agent ->
      case Jido.AgentServer.call(agent, signal, 20_000) do
        {:ok, %{status: :committed, reply: %{data: evidence}}} -> {:ok, evidence}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end)
  end

  defp prove_brief(state) do
    case brief() do
      {:ok, %{issues: [], supported: 3, claims: claims}} ->
        evidence =
          Enum.map(claims, fn %{"id" => id, "value" => value, "citations" => citations} ->
            {Map.fetch!(@questions, id), "#{value} | #{Enum.join(citations, ", ")}"}
          end)

        {:ok, state, evidence ++ [{"Supported claims", "3 of 3"}]}

      {:ok, report} ->
        {:error, {:unsupported_claims, report.issues}}

      {:error, _} = error ->
        error
    end
  end

  defp prove_notebook(state) do
    with {:ok, result} <- notebook() do
      bars = Enum.map_join(result.bars, "\n", &"#{&1.workflow} | #{&1.minutes} minutes")

      {:ok, state,
       [
         {"Mean waits", bars},
         {"Original figure SHA-256", result.figure_sha},
         {"Replayed figure SHA-256", result.replay_sha},
         {"Reproduction", "Both figures have the same bytes."}
       ]}
    end
  end
end
