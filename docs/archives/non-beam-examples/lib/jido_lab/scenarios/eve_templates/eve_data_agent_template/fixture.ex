defmodule Jido.Lab.EveTemplates.EveDataAgentTemplate.Fixture do
  @moduledoc false

  @cases [
    {"C01", "How many customers are there?", "dim_customers", "count(*)",
     "SELECT count(*) FROM raw.customers"},
    {"C02", "How many customers are active?", "dim_customers",
     "count(*) FILTER (WHERE is_active)", "SELECT count(*) FROM raw.customers WHERE active"},
    {"C03", "How many customers are in North?", "dim_customers",
     "count(*) FILTER (WHERE region = 'North')",
     "SELECT count(*) FROM raw.customers WHERE region = 'North'"},
    {"C04", "How many customers are in South?", "dim_customers",
     "count(*) FILTER (WHERE region = 'South')",
     "SELECT count(*) FROM raw.customers WHERE region = 'South'"},
    {"C05", "How many customers are in East?", "dim_customers",
     "count(*) FILTER (WHERE region = 'East')",
     "SELECT count(*) FROM raw.customers WHERE region = 'East'"},
    {"C06", "How many customers are inactive?", "dim_customers",
     "count(*) FILTER (WHERE NOT is_active)",
     "SELECT count(*) FROM raw.customers WHERE NOT active"},
    {"O01", "How many orders are there?", "fct_orders", "count(*)",
     "SELECT count(*) FROM raw.orders"},
    {"O02", "How many orders are paid?", "fct_orders", "count(*) FILTER (WHERE status = 'paid')",
     "SELECT count(*) FROM raw.orders WHERE status = 'paid'"},
    {"O03", "How many orders are cancelled?", "fct_orders",
     "count(*) FILTER (WHERE status = 'cancelled')",
     "SELECT count(*) FROM raw.orders WHERE status = 'cancelled'"},
    {"O04", "How many orders are pending?", "fct_orders",
     "count(*) FILTER (WHERE status = 'pending')",
     "SELECT count(*) FROM raw.orders WHERE status = 'pending'"},
    {"O05", "What is the total order value in cents across all statuses?", "fct_orders",
     "sum(order_cents)", "SELECT sum(cents) FROM raw.orders"},
    {"O06", "What is the total paid order value in cents?", "fct_orders",
     "sum(order_cents) FILTER (WHERE status = 'paid')",
     "SELECT sum(cents) FROM raw.orders WHERE status = 'paid'"},
    {"O07", "How many distinct customers have a paid order?", "fct_orders",
     "count(DISTINCT customer_id) FILTER (WHERE status = 'paid')",
     "SELECT count(*) FROM (SELECT customer_id FROM raw.orders WHERE status = 'paid' GROUP BY customer_id)"},
    {"O08", "What is the highest order value in cents?", "fct_orders", "max(order_cents)",
     "SELECT cents FROM raw.orders ORDER BY cents DESC LIMIT 1"},
    {"P01", "How many payment events are there?", "fct_payments", "count(*)",
     "SELECT count(*) FROM raw.payments"},
    {"P02", "How many payments were captured?", "fct_payments",
     "count(*) FILTER (WHERE status = 'captured')",
     "SELECT count(*) FROM raw.payments WHERE status = 'captured'"},
    {"P03", "How many cents were captured?", "fct_payments",
     "sum(payment_cents) FILTER (WHERE status = 'captured')",
     "SELECT sum(cents) FROM raw.payments WHERE status = 'captured'"},
    {"P04", "How many cents were refunded?", "fct_payments",
     "sum(payment_cents) FILTER (WHERE status = 'refund')",
     "SELECT sum(cents) FROM raw.payments WHERE status = 'refund'"},
    {"P05", "How many payments failed?", "fct_payments",
     "count(*) FILTER (WHERE status = 'failed')",
     "SELECT count(*) FROM raw.payments WHERE status = 'failed'"},
    {"P06", "How many net cents remained after refunds?", "fct_payments", "sum(net_cents)",
     "SELECT (SELECT sum(cents) FROM raw.payments WHERE status = 'captured') -
       (SELECT sum(cents) FROM raw.payments WHERE status = 'refund')"}
  ]

  @models ~w(dim_customers fct_orders fct_payments)
  @seed_path Path.join(__DIR__, "seed.sql")
  @docs_path Path.join(__DIR__, "models/schema.yml")
  @external_resource @seed_path
  @external_resource @docs_path
  @seed File.read!(@seed_path)
  @docs File.read!(@docs_path)
  @views (for model <- @models do
            path = Path.join(__DIR__, "models/#{model}.sql")
            Module.put_attribute(__MODULE__, :external_resource, path)
            "CREATE VIEW #{model} AS #{File.read!(path)};"
          end)
  @seed_sql Enum.join([@seed | @views], "\n")

  def seed, do: @seed_sql
  def documentation, do: @docs
  def questions, do: for({id, text, _, _, _} <- @cases, do: %{id: id, question: text})

  def metric_choices do
    for {id, question, model, _, _} <- @cases,
        do: %{metric: id, description: question, model: model}
  end

  def metric(id) do
    case List.keyfind(@cases, id, 0) do
      {^id, _, model, expression, _} ->
        {:ok,
         %{model: model, sql: "SELECT CAST(#{expression} AS INTEGER) AS value FROM #{model}"}}

      nil ->
        {:error, {:unknown_metric, id}}
    end
  end

  def references do
    for {id, _, model, _, query} <- @cases do
      %{
        id: id,
        model: model,
        sql: "SELECT CAST(q.column_value AS INTEGER) AS value FROM (#{query}) q(column_value)"
      }
    end
  end
end
