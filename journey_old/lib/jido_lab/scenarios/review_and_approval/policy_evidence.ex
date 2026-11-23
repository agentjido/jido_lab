defmodule Jido.Lab.Journeys.ReviewAndApproval.PolicyEvidence do
  alias Jido.Realm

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
end
