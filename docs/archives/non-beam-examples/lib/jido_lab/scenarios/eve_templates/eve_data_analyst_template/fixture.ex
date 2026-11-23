defmodule Jido.Lab.EveTemplates.EveDataAnalystTemplate.Fixture do
  @moduledoc false

  @seed_path Path.join(__DIR__, "seed.sql")
  @external_resource @seed_path
  @seed File.read!(@seed_path)

  @series """
  SELECT to_char(months.start_date, 'YYYY-MM') AS period, sum(recurring.cents)::int AS cents
  FROM months JOIN recurring
    ON recurring.starts <= months.start_date
    AND (recurring.ends IS NULL OR recurring.ends > months.start_date)
  GROUP BY months.start_date
  ORDER BY months.start_date
  """

  @reference """
  SELECT left(months.start_date::text, 7) AS period,
    (
      SELECT coalesce(sum(amount), 0)::int FROM (
        SELECT cents AS amount FROM recurring WHERE starts <= months.start_date
        UNION ALL
        SELECT -cents FROM recurring WHERE ends <= months.start_date
      ) ledger
    ) AS cents
  FROM months
  ORDER BY months.start_date
  """

  @changes """
  SELECT account, sum(movement)::int AS cents FROM (
    SELECT account, cents AS movement FROM recurring WHERE starts = DATE '2026-06-01'
    UNION ALL
    SELECT account, -cents FROM recurring WHERE ends = DATE '2026-06-01'
  ) changes
  GROUP BY account
  ORDER BY account
  """

  def seed, do: @seed
  def queries, do: [series: @series, reference: @reference, changes: @changes]
end
