-- ============================================================================
-- Experiment 10: Query Optimization on >= 10,000 Rows
--                Five Slow Queries Analyzed with EXPLAIN ANALYZE, Optimized
--                via Indexing & Query Rewriting, and Benchmarked
-- Engine: PostgreSQL 16+
-- Database: dbms_lab
-- ============================================================================

DROP SCHEMA IF EXISTS exp10 CASCADE;
CREATE SCHEMA exp10;
SET search_path TO exp10;

CREATE TABLE customers_large (
    customer_id  SERIAL PRIMARY KEY,
    full_name    VARCHAR(100) NOT NULL,
    email        VARCHAR(120) NOT NULL,
    city         VARCHAR(50) NOT NULL,
    signup_date  DATE NOT NULL
);

CREATE TABLE orders_large (
    order_id        SERIAL PRIMARY KEY,
    customer_id     INT NOT NULL REFERENCES customers_large(customer_id),
    order_date      DATE NOT NULL,
    status          VARCHAR(20) NOT NULL,
    payment_method  VARCHAR(20) NOT NULL,
    total_amount    NUMERIC(10, 2) NOT NULL
);

-- Populate 5,000 customers and 50,000 orders (exceeds 10,000 rows minimum)
INSERT INTO customers_large (full_name, email, city, signup_date)
SELECT
    'Customer_' || gs,
    'Customer' || gs || '@example.com',
    (ARRAY['Mumbai', 'Delhi', 'Bengaluru', 'Hyderabad', 'Pune', 'Chennai', 'Kolkata', 'Ahmedabad'])[(gs % 8) + 1],
    DATE '2022-01-01' + (gs % 1000)
FROM generate_series(1, 5000) AS gs;

INSERT INTO orders_large (customer_id, order_date, status, payment_method, total_amount)
SELECT
    ((gs - 1) % 5000) + 1,
    DATE '2025-01-01' + (gs % 365),
    (ARRAY['DELIVERED', 'DELIVERED', 'DELIVERED', 'SHIPPED', 'PENDING', 'CANCELLED'])[(gs % 6) + 1],
    (ARRAY['UPI', 'CARD', 'NETBANKING', 'COD'])[(gs % 4) + 1],
    ROUND((250 + ((gs * 37) % 15000))::NUMERIC, 2)
FROM generate_series(1, 50000) AS gs;

ANALYZE customers_large;
ANALYZE orders_large;

SELECT '--- Dataset Row Counts ---' AS section;
SELECT 'customers_large' AS table_name, COUNT(*) AS row_count FROM customers_large
UNION ALL
SELECT 'orders_large', COUNT(*) FROM orders_large;

-- ============================================================================
-- SLOW QUERY 1: Non-Sargable Date Function in WHERE
-- ============================================================================
SELECT '--- BEFORE Q1 (Non-sargable EXTRACT on order_date) ---' AS section;
EXPLAIN ANALYZE
SELECT COUNT(*), SUM(total_amount)
FROM orders_large
WHERE EXTRACT(YEAR FROM order_date) = 2025
  AND EXTRACT(MONTH FROM order_date) = 6;

-- ============================================================================
-- SLOW QUERY 2: Function Call on Unindexed Text Column (LOWER(email))
-- ============================================================================
SELECT '--- BEFORE Q2 (Unindexed LOWER(email) lookup) ---' AS section;
EXPLAIN ANALYZE
SELECT customer_id, full_name, email, city
FROM customers_large
WHERE LOWER(email) = 'customer2500@example.com';

-- ============================================================================
-- SLOW QUERY 3: Correlated Subquery in WHERE
-- ============================================================================
SELECT '--- BEFORE Q3 (Correlated subquery per order row) ---' AS section;
EXPLAIN ANALYZE
SELECT o.order_id, o.customer_id, o.total_amount
FROM orders_large AS o
WHERE o.customer_id <= 500
  AND o.total_amount > (
      SELECT AVG(o2.total_amount)
      FROM orders_large AS o2
      WHERE o2.customer_id = o.customer_id
  );

-- ============================================================================
-- SLOW QUERY 4: NOT IN Subquery (forces hashed/materialized subplan)
-- ============================================================================
SELECT '--- BEFORE Q4 (NOT IN subquery without supporting index) ---' AS section;
EXPLAIN ANALYZE
SELECT c.customer_id, c.full_name
FROM customers_large AS c
WHERE c.customer_id NOT IN (
    SELECT o.customer_id
    FROM orders_large AS o
    WHERE o.status = 'CANCELLED'
);

-- ============================================================================
-- SLOW QUERY 5: Deep OFFSET Pagination + SELECT * + Unindexed Sort
-- ============================================================================
SELECT '--- BEFORE Q5 (Deep OFFSET 10000 + SELECT * + Sort) ---' AS section;
EXPLAIN ANALYZE
SELECT *
FROM orders_large
WHERE status = 'DELIVERED'
ORDER BY order_date DESC, order_id DESC
LIMIT 25 OFFSET 10000;

-- ============================================================================
-- OPTIMIZATION: Create Targeted Indexes
-- ============================================================================
CREATE INDEX idx_orders_order_date
    ON orders_large (order_date);

CREATE INDEX idx_customers_lower_email
    ON customers_large (LOWER(email));

CREATE INDEX idx_orders_cust_amount
    ON orders_large (customer_id, total_amount);

CREATE INDEX idx_orders_status_cust
    ON orders_large (status, customer_id);

CREATE INDEX idx_orders_status_date_id_cov
    ON orders_large (status, order_date DESC, order_id DESC)
    INCLUDE (customer_id, total_amount);

ANALYZE customers_large;
ANALYZE orders_large;

-- ============================================================================
-- OPTIMIZED QUERIES (Indexing + Query Rewriting)
-- ============================================================================

SELECT '--- AFTER Q1 (Sargable date range + idx_orders_order_date) ---' AS section;
EXPLAIN ANALYZE
SELECT COUNT(*), SUM(total_amount)
FROM orders_large
WHERE order_date >= DATE '2025-06-01'
  AND order_date < DATE '2025-07-01';

SELECT '--- AFTER Q2 (Expression index idx_customers_lower_email) ---' AS section;
EXPLAIN ANALYZE
SELECT customer_id, full_name, email, city
FROM customers_large
WHERE LOWER(email) = 'customer2500@example.com';

SELECT '--- AFTER Q3 (Pre-aggregated CTE + idx_orders_cust_amount) ---' AS section;
EXPLAIN ANALYZE
WITH cust_avg AS (
    SELECT customer_id, AVG(total_amount) AS avg_amount
    FROM orders_large
    WHERE customer_id <= 500
    GROUP BY customer_id
)
SELECT o.order_id, o.customer_id, o.total_amount
FROM orders_large AS o
JOIN cust_avg AS ca ON ca.customer_id = o.customer_id
WHERE o.customer_id <= 500
  AND o.total_amount > ca.avg_amount;

SELECT '--- AFTER Q4 (Rewritten with NOT EXISTS + idx_orders_status_cust) ---' AS section;
EXPLAIN ANALYZE
SELECT c.customer_id, c.full_name
FROM customers_large AS c
WHERE NOT EXISTS (
    SELECT 1
    FROM orders_large AS o
    WHERE o.customer_id = c.customer_id
      AND o.status = 'CANCELLED'
);

SELECT '--- AFTER Q5 (Keyset Pagination + Covering Index) ---' AS section;
EXPLAIN ANALYZE
SELECT order_id, customer_id, order_date, status, total_amount
FROM orders_large
WHERE status = 'DELIVERED'
  AND (order_date, order_id) < (DATE '2025-06-01', 25000)
ORDER BY order_date DESC, order_id DESC
LIMIT 25;
