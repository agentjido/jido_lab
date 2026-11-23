SELECT id AS payment_id, order_id, status, cents AS payment_cents,
  CASE
    WHEN status = 'captured' THEN cents
    WHEN status = 'refund' THEN -cents
    ELSE 0
  END AS net_cents
FROM raw.payments
