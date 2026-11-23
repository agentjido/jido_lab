defmodule Jido.Lab.ConnectReviewWrite do
  use Jido.Lab.Scenario

  alias Jido.{Connect, Realm, UI}
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.ConnectReviewWrite.{Fixture, Review}

  @operation "google.docs.document.batch_update"
  @draft "draft.md"
  @diff "review.diff"
  @change "Record the release date.\n"

  defmodule Worker do
    use Jido.Agent, name: "lab_connect_review_write", plugins: [Jido.Realm.Plugin]

    state do
      schema(
        Jido.Joi.object(%{
          revision: Jido.Joi.string() |> Jido.Joi.default(""),
          draft: Jido.Joi.string() |> Jido.Joi.default(""),
          plan: Jido.Joi.map() |> Jido.Joi.default(%{})
        })
      )
    end

    realms do
      realm(:review, profile: :files)
    end

    routes do
      signal_source("/lab/docs-review")

      route "lab.docs_review.stage", as: :stage do
        action %{}, context: context do
          Jido.Lab.ConnectReviewWrite.stage(context)
        end
      end

      route "lab.docs_review.approve" do
        action %{"input" => approval},
          schema:
            Jido.Joi.object(%{
              "input" =>
                Jido.Joi.object(%{
                  "plan" => Jido.Joi.string(),
                  "revision" => Jido.Joi.string()
                })
            }),
          context: context do
          Jido.Lab.ConnectReviewWrite.approve(context.agent_state, approval, context.fixture)
        end

        state(:unchanged)
        reply("lab.docs_review.approved", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "connect-review-write",
      primary_agent: %{
        module: Jido.Lab.ConnectReviewWrite.Worker,
        file: "scenario.ex",
        focus: "defmodule Worker do"
      },
      summary: "Review a Google Docs revision in UI and reject stale or changed writes.",
      packages: ~w(jido jido_connect jido_connect_google_docs jido_realm jido_ui),
      fixture: "Google Docs revision and write journal, local Realm, and scripted review"
    }
  end

  @impl true
  def steps, do: [{"Review a stale draft and approve the refreshed revision", &prove/1}]

  def exercise do
    Fixture.observe(fn key, root ->
      Runtime.with_agent(Worker, &review(&1, key, root),
        plugin_runtime_options: [{Realm.Plugin, bindings: %{review: [root: root]}}]
      )
    end)
  end

  def stage(context) do
    opts = Fixture.options(context.fixture)

    with {:ok, %{document: document}} <-
           Connect.invoke(
             Connect.Google.Docs,
             "google.docs.document.get",
             %{document_id: "release"},
             opts
           ),
         {:ok, plan} <-
           Connect.prepare(
             Connect.Google.Docs,
             @operation,
             input(document.revision_id, @change),
             opts
           ),
         draft = document.text <> @change,
         {:ok, _} <- Realm.file(context, :review, :edit, @draft, draft),
         {:ok, _} <-
           Realm.file(context, :review, :edit, @diff, "#{document.revision_id}\n+ " <> @change) do
      {:ok,
       %{
         context.agent_state
         | revision: document.revision_id,
           draft: draft,
           plan: Map.from_struct(plan)
       }}
    end
  end

  def approve(
        %{plan: %{id: plan_id} = plan, revision: revision},
        %{"plan" => plan_id, "revision" => revision},
        key
      ) do
    commit(key, struct!(Connect.PreparedAction, plan), input(revision, @change))
  end

  def approve(_state, _approval, _key), do: {:error, :review_mismatch}

  defp input(revision, change) do
    %{
      document_id: "release",
      write_control: %{"requiredRevisionId" => revision},
      requests: [%{"insert_text" => %{"end_of_segment_location" => %{}, "text" => change}}]
    }
  end

  defp commit(key, plan, input) do
    opts =
      Keyword.merge(Fixture.options(key),
        execution_authorization: %{plan_id: plan.id},
        authorization_validator: fn approval, prepared, _context ->
          approval.plan_id == prepared.id
        end
      )

    Connect.commit(Connect.Google.Docs, plan, input, opts)
  end

  defp review(worker, key, root) do
    with {:ok, initial, snapshot} <- stage_review(worker, key),
         {:error,
          %Connect.Error.AuthError{
            reason: :prepared_action_stale,
            details: %{changed: :input_hash}
          }} <-
           commit(
             key,
             struct!(Connect.PreparedAction, snapshot.plan),
             input(snapshot.revision, "Changed text\n")
           ),
         :ok <- Fixture.advance(key),
         {:error, %Connect.Error.ProviderError{reason: :revision_conflict}} <-
           click(worker, initial, key),
         {:ok, fresh, _} <- stage_review(worker, key),
         {:error, %UI.Error{code: :stale_region}} <-
           UI.Interaction.route(Review.click(initial), fresh),
         {:ok, %{document: saved}} <- click(worker, fresh, key),
         {:ok, view} <- UI.Renderer.Text.render(fresh, catalog: Review.catalog()) do
      {:ok,
       %{
         initial_revision: snapshot.revision,
         saved: saved,
         draft: File.read!(Path.join(root, @draft)),
         diff: File.read!(Path.join(root, @diff)),
         view: view
       }}
    else
      other -> {:error, {:unexpected_review_flow, other}}
    end
  end

  defp stage_review(worker, key) do
    case Jido.AgentServer.call(worker, Worker.stage_signal!(%{}), context: %{fixture: key}) do
      {:ok, %{status: :committed}} ->
        snapshot = Jido.AgentServer.snapshot(worker)

        with {:ok, surface} <- Review.surface(snapshot),
             do: {:ok, surface, snapshot.agent.state}

      other ->
        {:error, other}
    end
  end

  defp click(worker, review, key) do
    with {:ok, _owner, signal} <- UI.Interaction.route(Review.click(review), review) do
      case Jido.AgentServer.call(worker, signal, context: %{fixture: key}) do
        {:ok, %{status: :committed, reply: %{data: output}}} -> {:ok, output}
        {:ok, %{status: :failed, error: reason}} -> {:error, reason}
        {:error, _} = error -> error
      end
    end
  end

  defp prove(state) do
    with {:ok, result} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the refreshed draft and diff against the accepted revision and the recorded writes.",
             result,
             "The first revision was stale. The only accepted write used the refreshed review."
           ) do
      {:ok, state,
       [
         {"Initial revision", result.initial_revision},
         {"Review surface", result.view},
         {"Realm diff", result.diff},
         {"Saved revision", result.saved.revision_id},
         {"Scripted model review", review}
       ]}
    end
  end
end
