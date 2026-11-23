defmodule Jido.Lab.Journeys.ResearchAndAnalysis.Agent do
  use Jido.Agent, name: "lab_research_and_analysis", plugins: [Jido.Realm.Plugin]

  alias Jido.Lab.EveTemplates.EveLlmCouncilTemplate.{CallModel, Council}
  alias Jido.Lab.Journeys.ResearchAndAnalysis.{Articles, Documentation, Repository, SourceIndex}
  alias Jido.Lab.Runtime

  realms do
    realm(:repo, profile: :files)
  end

  routes do
    signal_source("/lab/research-and-analysis")

    route "lab.documentation_reader.ask", as: :ask do
      action input,
        schema: Jido.Joi.object(%{question: Jido.Joi.string(), mode: Jido.Joi.atom()}),
        context: context do
        Documentation.answer(input, context)
      end

      state(:unchanged)
      reply("lab.documentation_reader.answered", from: output())
    end

    route "lab.source_index.build", as: :build do
      action %{scope: scope},
        schema: Jido.Joi.object(%{scope: Jido.Joi.string()}),
        context: context do
        SourceIndex.build_index(context.workspace, scope)
      end

      state(:unchanged)
      reply("lab.source_index.built", from: output())
    end

    route "lab.repository_investigation.locate", as: :locate do
      action %{function: function},
        schema: Jido.Joi.object(%{function: Jido.Joi.string()}),
        context: context do
        Repository.locate(context, function)
      end

      state(:unchanged)
      reply("lab.repository_investigation.located", from: output())
    end

    route "lab.repository_investigation.release_notes", as: :release_notes do
      action %{}, context: context do
        with {:ok, %{content: diff}} <- Jido.Realm.file(context, :repo, :read, "changes.diff") do
          {:ok, %{notes: Repository.usage_changes(diff)}}
        end
      end

      state(:unchanged)
      reply("lab.repository_investigation.release_notes_written", from: output())
    end

    route "lab.repository_investigation.search", as: :search do
      action %{query: query},
        schema: Jido.Joi.object(%{query: Jido.Joi.string()}),
        context: context do
        Repository.search(context, query)
      end

      state(:unchanged)
      reply("lab.repository_investigation.search_results", from: output())
    end

    route "lab.article_search.find", as: :find do
      action input,
        schema:
          Jido.Joi.object(%{
            mode: Jido.Joi.enum([:valid, :incomplete]),
            topic: Jido.Joi.string()
          }),
        context: context do
        Articles.search(input, context.articles)
      end

      state(:unchanged)
      reply("lab.article_search.found", from: output())
    end

    route "lab.model_council.council", Council, as: :council do
      state(:unchanged)
      reply("lab.model_council.council.result", from: output())
    end

    route "lab.model_council.single", CallModel, as: :single, defaults: %{model: "lab:single"} do
      state(:unchanged)
      reply("lab.model_council.single.result", from: output())
    end
  end

  def with_fixture(run) do
    with {:ok, store} <- Jido.Realm.Memory.start_link([]) do
      try do
        Runtime.with_agent(__MODULE__, run,
          plugin_runtime_options: [
            {Jido.Realm.Plugin, bindings: %{repo: [backend: {Jido.Realm.Memory, store}]}}
          ]
        )
      after
        GenServer.stop(store)
      end
    end
  end
end
