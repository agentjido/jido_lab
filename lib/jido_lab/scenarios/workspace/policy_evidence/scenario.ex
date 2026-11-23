defmodule Jido.Lab.PolicyEvidence do
  use Jido.Lab.Scenario

  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Realm

  @policy File.read!(Path.join(__DIR__, "policy-pack.json"))
  @public_data_path Path.join(__DIR__, "public-data.json")
  @external_resource @public_data_path
  @public_data File.read!(@public_data_path)
  @draft [
    %{id: "D1", citation: "P-1", statement: "Keep support records for 30 days."},
    %{id: "D2", citation: "P-1", statement: "Keep support records for 90 days."},
    %{id: "D3", citation: "P-8", statement: "Delete backups upon request."}
  ]
  @questionnaire [
    %{id: "V1", citation: "P-2", statement: "Review access every 90 days."},
    %{id: "V2", citation: "P-2", statement: "Review access every 30 days."},
    %{id: "V3", citation: nil, statement: "Complete an external audit each year."}
  ]
  @support_replies [
    %{id: "S1", citation: "P-3", statement: "Encrypt archived support records."},
    %{id: "S2", citation: "P-2", statement: "Keep support records for 30 days."},
    %{id: "S3", citation: nil, statement: "Keep support records for 30 days."}
  ]
  @public_claims [
    %{id: "F1", place: "North Ward", year: 2025, metric: "population", value: 1_250},
    %{id: "F2", place: "North Ward", year: 2024, metric: "population", value: 1_250},
    %{id: "F3", place: "South Ward", year: 2025, metric: "population", value: 1_250}
  ]

  defmodule Agent do
    use Jido.Agent, name: "lab_policy_evidence", plugins: [Jido.Realm.Plugin]

    realms do
      realm(:policy, profile: :files)
    end

    routes do
      signal_source("/lab/policy-evidence")

      route "lab.policy_evidence.answer", as: :answer do
        action %{topics: topics},
          schema: Jido.Joi.object(%{topics: Jido.Joi.list(Jido.Joi.string())}),
          context: context do
          Jido.Lab.PolicyEvidence.answer(context, topics)
        end

        state(:unchanged)
        reply("lab.policy_evidence.answered", from: output())
      end

      route "lab.policy_evidence.audit", as: :audit do
        action %{claims: claims},
          schema:
            Jido.Joi.object(%{
              claims:
                Jido.Joi.list(
                  Jido.Joi.object(%{
                    id: Jido.Joi.string(),
                    citation: Jido.Joi.string() |> Jido.Joi.nullable(),
                    statement: Jido.Joi.string()
                  })
                )
            }),
          context: context do
          Jido.Lab.PolicyEvidence.audit(context, claims)
        end

        state(:unchanged)
        reply("lab.policy_evidence.audited", from: output())
      end

      route "lab.policy_evidence.fact_check", as: :fact_check do
        action %{claims: claims},
          schema:
            Jido.Joi.object(%{
              claims:
                Jido.Joi.list(
                  Jido.Joi.object(%{
                    id: Jido.Joi.string(),
                    place: Jido.Joi.string(),
                    year: Jido.Joi.integer(),
                    metric: Jido.Joi.string(),
                    value: Jido.Joi.number()
                  })
                )
            }),
          context: context do
          Jido.Lab.PolicyEvidence.fact_check(context, claims)
        end

        state(:unchanged)
        reply("lab.policy_evidence.fact_checked", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "policy-evidence",
      primary_agent: %{
        module: Jido.Lab.PolicyEvidence.Agent,
        file: "scenario.ex",
        focus: "defmodule Agent do"
      },
      summary: "Verify policy citations and public-data claims against read-only sources.",
      packages: ~w(jido jido_realm),
      fixture: "Local policy sections, claims, and scripted evidence review"
    }
  end

  @impl true
  def steps do
    [
      {"Answer questions and cite the policy", &prove_answers/1},
      {"Check the draft citations", &prove_audit(&1, @draft)},
      {"Check the vendor questionnaire", &prove_audit(&1, @questionnaire)},
      {"Grade the support replies and their citations", &prove_audit(&1, @support_replies)},
      {"Resolve population claims against the fixed data table", &prove_public_data/1}
    ]
  end

  def exercise(:answer, topics), do: call(Agent.answer_signal!(%{topics: topics}))
  def exercise(:audit, claims), do: call(Agent.audit_signal!(%{claims: claims}))
  def exercise(:fact_check, claims), do: call(Agent.fact_check_signal!(%{claims: claims}))

  def answer(context, topics) do
    with {:ok, policy} <- read_policy(context) do
      sections = Map.new(policy, &{&1["topic"], &1})

      case Enum.split_with(topics, &Map.has_key?(sections, &1)) do
        {known, []} ->
          {:ok, %{answers: Enum.map(known, &Map.fetch!(sections, &1))}}

        {_, missing} ->
          {:error, Jido.Error.execution_error("Policy topic unavailable", topics: missing)}
      end
    end
  end

  def audit(context, claims) do
    with {:ok, policy} <- read_policy(context) do
      sections = Map.new(policy, &{&1["section"], &1["answer"]})

      verdicts =
        Enum.map(claims, fn claim ->
          case Map.fetch(sections, claim.citation) do
            {:ok, statement} when statement == claim.statement ->
              %{id: claim.id, result: "Supported"}

            {:ok, _} ->
              %{id: claim.id, result: "Contradicts cited section"}

            :error ->
              %{id: claim.id, result: "No matching policy section"}
          end
        end)

      {:ok, %{verdicts: verdicts}}
    end
  end

  defp read_policy(context) do
    with {:ok, %{content: content}} <- Realm.file(context, :policy, :read, "policy-pack.json"),
         do: Jason.decode(content)
  end

  def fact_check(context, claims) do
    with {:ok, %{content: content}} <- Realm.file(context, :policy, :read, "public-data.json"),
         {:ok, %{"rows" => rows}} <- Jason.decode(content) do
      rows_by_key = Map.new(rows, &{{&1["place"], &1["year"], &1["metric"]}, &1})

      verdicts =
        Enum.map(claims, fn claim ->
          case Map.fetch(rows_by_key, {claim.place, claim.year, claim.metric}) do
            {:ok, %{"row" => row, "value" => value}} ->
              status = if claim.value == value, do: "Supported", else: "Contradicted"
              %{id: claim.id, result: status, citation: row, value: value}

            :error ->
              %{id: claim.id, result: "No matching row", citation: nil, value: nil}
          end
        end)

      {:ok, %{verdicts: verdicts}}
    end
  end

  defp call(signal) do
    with {:ok, store} <- Realm.Memory.start_link() do
      try do
        :ok = Realm.Memory.run(store, :create, "policy-pack.json", @policy)
        :ok = Realm.Memory.run(store, :create, "public-data.json", @public_data)
        binding = [backend: {Realm.Memory, store}, grants: [:read]]

        Runtime.with_agent(
          Agent,
          fn agent ->
            case Jido.AgentServer.call(agent, signal) do
              {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
              {:ok, %{status: :failed, error: reason}} -> {:error, reason}
              {:error, _} = error -> error
            end
          end,
          plugin_runtime_options: [{Realm.Plugin, bindings: %{policy: binding}}]
        )
      after
        Elixir.Agent.stop(store)
      end
    end
  end

  defp prove_answers(state) do
    with {:ok, %{answers: answers}} <- exercise(:answer, ["retention", "encryption"]),
         {:ok, review} <-
           ScriptedReview.run(
             "Check that both answers cite their matching policy sections.",
             answers,
             "The answers cite the retention and encryption sections."
           ) do
      list = Enum.map_join(answers, "\n", &"#{&1["section"]} | #{&1["answer"]}")
      {:ok, state, [{"Policy answers", list}, {"Scripted model review", review}]}
    end
  end

  defp prove_audit(state, claims) do
    with {:ok, %{verdicts: verdicts}} <- exercise(:audit, claims),
         {:ok, review} <-
           ScriptedReview.run(
             "Check which statements match the exact fixture sections and which lack support.",
             verdicts,
             "One statement matches a policy section. Two lack support."
           ) do
      list = Enum.map_join(verdicts, "\n", &"#{&1.id} | #{&1.result}")
      {:ok, state, [{"Claim audit", list}, {"Scripted model review", review}]}
    end
  end

  defp prove_public_data(state) do
    with {:ok, %{verdicts: verdicts}} <- exercise(:fact_check, @public_claims),
         {:ok, review} <-
           ScriptedReview.run(
             "Check each grade against its exact place, year, metric, and row citation.",
             verdicts,
             "The 2025 claim is supported, the 2024 value differs, and South Ward has no 2025 row."
           ) do
      report =
        Enum.map_join(verdicts, "\n", fn row ->
          "#{row.id} | #{row.result} | #{row.citation || "no citation"} | #{row.value || "no value"}"
        end)

      {:ok, state, [{"Public-data audit", report}, {"Scripted model review", review}]}
    end
  end
end
