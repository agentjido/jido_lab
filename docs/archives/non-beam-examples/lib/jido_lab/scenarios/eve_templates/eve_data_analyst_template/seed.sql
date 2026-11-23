CREATE TABLE months (start_date DATE PRIMARY KEY);
INSERT INTO months
SELECT month::date
FROM generate_series(DATE '2025-01-01', DATE '2026-06-01', INTERVAL '1 month') AS month;

CREATE TABLE recurring (account TEXT, starts DATE, ends DATE, cents INTEGER);
INSERT INTO recurring VALUES
  ('Baseline', '2025-01-01', NULL, 100000),
  ('Legacy', '2025-01-01', '2026-06-01', 30000),
  ('Growth', '2025-07-01', NULL, 20000),
  ('Expansion', '2026-06-01', NULL, 50000);
