CREATE SCHEMA raw;
CREATE TABLE raw.customers (id INTEGER, region VARCHAR, active BOOLEAN);
INSERT INTO raw.customers VALUES
  (1, 'North', TRUE), (2, 'South', TRUE), (3, 'North', FALSE),
  (4, 'East', TRUE), (5, 'South', FALSE);

CREATE TABLE raw.orders (id INTEGER, customer_id INTEGER, status VARCHAR, cents INTEGER);
INSERT INTO raw.orders VALUES
  (101, 1, 'paid', 1200), (102, 2, 'paid', 800), (103, 1, 'cancelled', 500),
  (104, 3, 'paid', 700), (105, 4, 'pending', 900), (106, 2, 'paid', 1300),
  (107, 5, 'cancelled', 400), (108, 1, 'paid', 500);

CREATE TABLE raw.payments (id INTEGER, order_id INTEGER, status VARCHAR, cents INTEGER);
INSERT INTO raw.payments VALUES
  (201, 101, 'captured', 1200), (202, 102, 'captured', 800), (203, 103, 'void', 500),
  (204, 104, 'captured', 700), (205, 105, 'failed', 900), (206, 106, 'captured', 1300),
  (207, 106, 'refund', 200), (208, 108, 'captured', 500), (209, 108, 'refund', 100);
