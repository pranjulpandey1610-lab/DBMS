-- ============================================================================
-- Experiment 7: Normalization (UNF -> 1NF -> 2NF -> 3NF -> BCNF)
--               Lossless Join & Dependency Preservation Verification
-- Engine: PostgreSQL 16+
-- Database: dbms_lab
-- ============================================================================

DROP SCHEMA IF EXISTS exp7 CASCADE;
CREATE SCHEMA exp7;
SET search_path TO exp7;

-- ============================================================================
-- STEP 0: Denormalized Sales Table (UNF - Unnormalized Form)
-- ============================================================================
-- Notice repeating groups / multi-valued attributes stored as comma-separated
-- strings in product_ids, product_names, category_ids, category_names,
-- quantities, and unit_prices.

CREATE TABLE sales_unf (
    order_id          INT PRIMARY KEY,
    order_date        DATE NOT NULL,
    customer_id       INT NOT NULL,
    customer_name     VARCHAR(100) NOT NULL,
    customer_email    VARCHAR(120) NOT NULL,
    customer_city     VARCHAR(60) NOT NULL,
    customer_state    VARCHAR(60) NOT NULL,
    salesperson_id    INT NOT NULL,
    salesperson_name  VARCHAR(100) NOT NULL,
    product_ids       TEXT NOT NULL,
    product_names     TEXT NOT NULL,
    category_ids      TEXT NOT NULL,
    category_names    TEXT NOT NULL,
    quantities        TEXT NOT NULL,
    unit_prices       TEXT NOT NULL
);

INSERT INTO sales_unf VALUES
(1001, '2025-01-10', 101, 'Aarav Sharma',  'aarav@example.com',  'Mumbai',    'Maharashtra', 201, 'Riya Verma',   '1,2',   'Laptop Pro 14,Wireless Mouse',       '10,11', 'Computers,Accessories', '1,2', '75000.00,1200.00'),
(1002, '2025-01-11', 102, 'Diya Patel',    'diya@example.com',   'Ahmedabad', 'Gujarat',     202, 'Kabir Joshi',  '3',     '4K Monitor 27',                      '10',    'Computers',             '2',   '28000.00'),
(1003, '2025-01-12', 101, 'Aarav Sharma',  'aarav@example.com',  'Mumbai',    'Maharashtra', 203, 'Neha Kapoor',  '2,4',   'Wireless Mouse,Mechanical Keyboard', '11,11', 'Accessories,Accessories','1,1', '1200.00,4500.00'),
(1004, '2025-01-14', 103, 'Vikram Nair',   'vikram@example.com', 'Pune',      'Maharashtra', 201, 'Riya Verma',   '1,5',   'Laptop Pro 14,USB-C Hub',            '10,11', 'Computers,Accessories', '1,3', '75000.00,2500.00'),
(1005, '2025-01-15', 104, 'Meera Iyer',    'meera@example.com',  'Bengaluru', 'Karnataka',   204, 'Arjun Menon',  '3,4,5', '4K Monitor 27,Mechanical Keyboard,USB-C Hub', '10,11,11', 'Computers,Accessories,Accessories', '1,2,1', '28000.00,4500.00,2500.00');

SELECT '--- UNF: sales_unf ---' AS section;
SELECT order_id, order_date, customer_name, customer_city, salesperson_name, product_names, quantities
FROM sales_unf
ORDER BY order_id;

-- ============================================================================
-- STEP 1: First Normal Form (1NF)
-- ============================================================================
-- Eliminate repeating groups so every attribute holds an atomic value.
-- Primary Key of sales_1nf: (order_id, product_id)

CREATE TABLE sales_1nf (
    order_id          INT NOT NULL,
    product_id        INT NOT NULL,
    order_date        DATE NOT NULL,
    customer_id       INT NOT NULL,
    customer_name     VARCHAR(100) NOT NULL,
    customer_email    VARCHAR(120) NOT NULL,
    customer_city     VARCHAR(60) NOT NULL,
    customer_state    VARCHAR(60) NOT NULL,
    salesperson_id    INT NOT NULL,
    salesperson_name  VARCHAR(100) NOT NULL,
    product_name      VARCHAR(100) NOT NULL,
    category_id       INT NOT NULL,
    category_name     VARCHAR(60) NOT NULL,
    quantity          INT NOT NULL,
    unit_price        NUMERIC(10, 2) NOT NULL,
    PRIMARY KEY (order_id, product_id)
);

-- Transform UNF -> 1NF atomically using unnest()
INSERT INTO sales_1nf
SELECT
    u.order_id,
    p_id::INT,
    u.order_date,
    u.customer_id,
    u.customer_name,
    u.customer_email,
    u.customer_city,
    u.customer_state,
    u.salesperson_id,
    u.salesperson_name,
    p_name,
    c_id::INT,
    c_name,
    qty::INT,
    price::NUMERIC(10, 2)
FROM sales_unf AS u,
LATERAL unnest(
    string_to_array(u.product_ids, ','),
    string_to_array(u.product_names, ','),
    string_to_array(u.category_ids, ','),
    string_to_array(u.category_names, ','),
    string_to_array(u.quantities, ','),
    string_to_array(u.unit_prices, ',')
) AS t(p_id, p_name, c_id, c_name, qty, price);

SELECT '--- 1NF: sales_1nf ---' AS section;
SELECT order_id, product_id, customer_name, customer_city, salesperson_name, product_name, category_name, quantity, unit_price
FROM sales_1nf
ORDER BY order_id, product_id;

-- ============================================================================
-- Functional Dependencies (FDs) Identified on sales_1nf
-- ============================================================================
-- FD1: (order_id, product_id) -> quantity
-- FD2: order_id               -> order_date, customer_id, salesperson_id
-- FD3: customer_id            -> customer_name, customer_email, customer_city
-- FD4: customer_city          -> customer_state            (Transitive FD!)
-- FD5: product_id             -> product_name, category_id, unit_price
-- FD6: category_id            -> category_name             (Transitive FD!)
-- FD7: salesperson_id         -> salesperson_name

-- Verify all FDs hold on sales_1nf (0 violations expected for each)
SELECT '--- FD Verification on 1NF (0 = FD holds) ---' AS section;
SELECT 'FD2: order_id -> order_date, customer_id, salesperson_id' AS fd,
       COUNT(*) AS violations
FROM (
    SELECT order_id FROM sales_1nf
    GROUP BY order_id
    HAVING COUNT(DISTINCT (order_date, customer_id, salesperson_id)) > 1
) v
UNION ALL
SELECT 'FD3: customer_id -> customer_name, customer_email, customer_city', COUNT(*)
FROM (
    SELECT customer_id FROM sales_1nf
    GROUP BY customer_id
    HAVING COUNT(DISTINCT (customer_name, customer_email, customer_city)) > 1
) v
UNION ALL
SELECT 'FD4: customer_city -> customer_state', COUNT(*)
FROM (
    SELECT customer_city FROM sales_1nf
    GROUP BY customer_city
    HAVING COUNT(DISTINCT customer_state) > 1
) v
UNION ALL
SELECT 'FD5: product_id -> product_name, category_id, unit_price', COUNT(*)
FROM (
    SELECT product_id FROM sales_1nf
    GROUP BY product_id
    HAVING COUNT(DISTINCT (product_name, category_id, unit_price)) > 1
) v
UNION ALL
SELECT 'FD6: category_id -> category_name', COUNT(*)
FROM (
    SELECT category_id FROM sales_1nf
    GROUP BY category_id
    HAVING COUNT(DISTINCT category_name) > 1
) v
UNION ALL
SELECT 'FD7: salesperson_id -> salesperson_name', COUNT(*)
FROM (
    SELECT salesperson_id FROM sales_1nf
    GROUP BY salesperson_id
    HAVING COUNT(DISTINCT salesperson_name) > 1
) v;

-- ============================================================================
-- STEP 2: Second Normal Form (2NF)
-- ============================================================================
-- Remove partial dependencies on the composite key (order_id, product_id).
-- Decompose into:
--   orders_2nf(order_id PK, order_date, customer_id, customer_name,
--              customer_email, customer_city, customer_state,
--              salesperson_id, salesperson_name)
--   products_2nf(product_id PK, product_name, category_id, category_name, unit_price)
--   order_items_2nf(order_id, product_id, quantity, PK(order_id, product_id))

CREATE TABLE orders_2nf (
    order_id          INT PRIMARY KEY,
    order_date        DATE NOT NULL,
    customer_id       INT NOT NULL,
    customer_name     VARCHAR(100) NOT NULL,
    customer_email    VARCHAR(120) NOT NULL,
    customer_city     VARCHAR(60) NOT NULL,
    customer_state    VARCHAR(60) NOT NULL,
    salesperson_id    INT NOT NULL,
    salesperson_name  VARCHAR(100) NOT NULL
);

CREATE TABLE products_2nf (
    product_id        INT PRIMARY KEY,
    product_name      VARCHAR(100) NOT NULL,
    category_id       INT NOT NULL,
    category_name     VARCHAR(60) NOT NULL,
    unit_price        NUMERIC(10, 2) NOT NULL
);

CREATE TABLE order_items_2nf (
    order_id          INT NOT NULL REFERENCES orders_2nf(order_id),
    product_id        INT NOT NULL REFERENCES products_2nf(product_id),
    quantity          INT NOT NULL,
    PRIMARY KEY (order_id, product_id)
);

INSERT INTO orders_2nf
SELECT DISTINCT order_id, order_date, customer_id, customer_name, customer_email,
       customer_city, customer_state, salesperson_id, salesperson_name
FROM sales_1nf;

INSERT INTO products_2nf
SELECT DISTINCT product_id, product_name, category_id, category_name, unit_price
FROM sales_1nf;

INSERT INTO order_items_2nf
SELECT order_id, product_id, quantity
FROM sales_1nf;

SELECT '--- 2NF Row Counts ---' AS section;
SELECT 'orders_2nf' AS table_name, COUNT(*) AS row_count FROM orders_2nf
UNION ALL SELECT 'products_2nf', COUNT(*) FROM products_2nf
UNION ALL SELECT 'order_items_2nf', COUNT(*) FROM order_items_2nf;

-- ============================================================================
-- STEP 3: Third Normal Form (3NF)
-- ============================================================================
-- Remove transitive dependencies:
--   In orders_2nf:
--     order_id -> customer_id -> (customer_name, customer_email, customer_city) -> customer_state
--     order_id -> salesperson_id -> salesperson_name
--   In products_2nf:
--     product_id -> category_id -> category_name
--
-- Decompose into 3NF tables:
--   cities_3nf(customer_city PK, customer_state)
--   customers_3nf(customer_id PK, customer_name, customer_email, customer_city FK)
--   salespersons_3nf(salesperson_id PK, salesperson_name)
--   categories_3nf(category_id PK, category_name)
--   products_3nf(product_id PK, product_name, category_id FK, unit_price)
--   orders_3nf(order_id PK, order_date, customer_id FK, salesperson_id FK)
--   order_items_3nf(order_id FK, product_id FK, quantity, PK(order_id, product_id))

CREATE TABLE cities_3nf (
    customer_city   VARCHAR(60) PRIMARY KEY,
    customer_state  VARCHAR(60) NOT NULL
);

CREATE TABLE customers_3nf (
    customer_id     INT PRIMARY KEY,
    customer_name   VARCHAR(100) NOT NULL,
    customer_email  VARCHAR(120) NOT NULL UNIQUE,
    customer_city   VARCHAR(60) NOT NULL REFERENCES cities_3nf(customer_city)
);

CREATE TABLE salespersons_3nf (
    salesperson_id    INT PRIMARY KEY,
    salesperson_name  VARCHAR(100) NOT NULL
);

CREATE TABLE categories_3nf (
    category_id     INT PRIMARY KEY,
    category_name   VARCHAR(60) NOT NULL UNIQUE
);

CREATE TABLE products_3nf (
    product_id      INT PRIMARY KEY,
    product_name    VARCHAR(100) NOT NULL,
    category_id     INT NOT NULL REFERENCES categories_3nf(category_id),
    unit_price      NUMERIC(10, 2) NOT NULL
);

CREATE TABLE orders_3nf (
    order_id        INT PRIMARY KEY,
    order_date      DATE NOT NULL,
    customer_id     INT NOT NULL REFERENCES customers_3nf(customer_id),
    salesperson_id  INT NOT NULL REFERENCES salespersons_3nf(salesperson_id)
);

CREATE TABLE order_items_3nf (
    order_id        INT NOT NULL REFERENCES orders_3nf(order_id),
    product_id      INT NOT NULL REFERENCES products_3nf(product_id),
    quantity        INT NOT NULL CHECK (quantity > 0),
    PRIMARY KEY (order_id, product_id)
);

INSERT INTO cities_3nf SELECT DISTINCT customer_city, customer_state FROM orders_2nf;
INSERT INTO customers_3nf SELECT DISTINCT customer_id, customer_name, customer_email, customer_city FROM orders_2nf;
INSERT INTO salespersons_3nf SELECT DISTINCT salesperson_id, salesperson_name FROM orders_2nf;
INSERT INTO categories_3nf SELECT DISTINCT category_id, category_name FROM products_2nf;
INSERT INTO products_3nf SELECT product_id, product_name, category_id, unit_price FROM products_2nf;
INSERT INTO orders_3nf SELECT order_id, order_date, customer_id, salesperson_id FROM orders_2nf;
INSERT INTO order_items_3nf SELECT order_id, product_id, quantity FROM order_items_2nf;

SELECT '--- 3NF Row Counts ---' AS section;
SELECT 'cities_3nf' AS table_name, COUNT(*) AS row_count FROM cities_3nf
UNION ALL SELECT 'customers_3nf', COUNT(*) FROM customers_3nf
UNION ALL SELECT 'salespersons_3nf', COUNT(*) FROM salespersons_3nf
UNION ALL SELECT 'categories_3nf', COUNT(*) FROM categories_3nf
UNION ALL SELECT 'products_3nf', COUNT(*) FROM products_3nf
UNION ALL SELECT 'orders_3nf', COUNT(*) FROM orders_3nf
UNION ALL SELECT 'order_items_3nf', COUNT(*) FROM order_items_3nf;

-- ============================================================================
-- STEP 4: Boyce-Codd Normal Form (BCNF)
-- ============================================================================
-- All 7 tables in Step 3 already have only candidate keys as determinants,
-- so they satisfy BCNF.
-- To explicitly demonstrate the 3NF-vs-BCNF distinction, consider the regional
-- category assignment relation derived from business rules:
--   sales_territory_3nf(customer_city, category_id, salesperson_id)
-- Business rules:
--   1. (customer_city, category_id) -> salesperson_id  (1 salesperson per city+category)
--   2. salesperson_id -> category_id                   (each salesperson handles 1 category)
-- Candidate keys: (customer_city, category_id) and (customer_city, salesperson_id).
-- Every attribute is prime, so sales_territory_3nf is in 3NF.
-- However, salesperson_id -> category_id violates BCNF because salesperson_id
-- is NOT a superkey!
--
-- BCNF Decomposition:
--   salesperson_category_bcnf(salesperson_id PK, category_id FK)
--   city_salesperson_bcnf(customer_city FK, salesperson_id FK, PK(customer_city, salesperson_id))

CREATE TABLE sales_territory_3nf (
    customer_city   VARCHAR(60) NOT NULL REFERENCES cities_3nf(customer_city),
    category_id     INT NOT NULL REFERENCES categories_3nf(category_id),
    salesperson_id  INT NOT NULL REFERENCES salespersons_3nf(salesperson_id),
    PRIMARY KEY (customer_city, category_id)
);

INSERT INTO sales_territory_3nf VALUES
('Mumbai',    10, 201),
('Mumbai',    11, 203),
('Ahmedabad', 10, 202),
('Pune',      10, 201),
('Bengaluru', 11, 204);

CREATE TABLE salesperson_category_bcnf (
    salesperson_id  INT PRIMARY KEY REFERENCES salespersons_3nf(salesperson_id),
    category_id     INT NOT NULL REFERENCES categories_3nf(category_id)
);

CREATE TABLE city_salesperson_bcnf (
    customer_city   VARCHAR(60) NOT NULL REFERENCES cities_3nf(customer_city),
    salesperson_id  INT NOT NULL REFERENCES salesperson_category_bcnf(salesperson_id),
    PRIMARY KEY (customer_city, salesperson_id)
);

INSERT INTO salesperson_category_bcnf
SELECT DISTINCT salesperson_id, category_id FROM sales_territory_3nf;

INSERT INTO city_salesperson_bcnf
SELECT customer_city, salesperson_id FROM sales_territory_3nf;

-- ============================================================================
-- STEP 5: Verify Lossless Join (SQL Verification)
-- ============================================================================
-- A decomposition is lossless if joining the decomposed tables reconstructs
-- the exact original relation with 0 extra (spurious) rows and 0 missing rows.

SELECT '--- Lossless Join Verification: 3NF Sales Reconstruction ---' AS section;

WITH reconstructed_1nf AS (
    SELECT
        oi.order_id,
        oi.product_id,
        o.order_date,
        c.customer_id,
        c.customer_name,
        c.customer_email,
        ci.customer_city,
        ci.customer_state,
        sp.salesperson_id,
        sp.salesperson_name,
        p.product_name,
        cat.category_id,
        cat.category_name,
        oi.quantity,
        p.unit_price
    FROM order_items_3nf AS oi
    JOIN orders_3nf AS o          ON o.order_id = oi.order_id
    JOIN customers_3nf AS c       ON c.customer_id = o.customer_id
    JOIN cities_3nf AS ci         ON ci.customer_city = c.customer_city
    JOIN salespersons_3nf AS sp   ON sp.salesperson_id = o.salesperson_id
    JOIN products_3nf AS p        ON p.product_id = oi.product_id
    JOIN categories_3nf AS cat    ON cat.category_id = p.category_id
)
SELECT
    (SELECT COUNT(*) FROM sales_1nf) AS original_1nf_rows,
    (SELECT COUNT(*) FROM reconstructed_1nf) AS reconstructed_rows,
    (SELECT COUNT(*) FROM (SELECT * FROM sales_1nf EXCEPT SELECT * FROM reconstructed_1nf) diff1) AS missing_rows,
    (SELECT COUNT(*) FROM (SELECT * FROM reconstructed_1nf EXCEPT SELECT * FROM sales_1nf) diff2) AS spurious_rows;

SELECT '--- Lossless Join Verification: BCNF Territory Reconstruction ---' AS section;

WITH reconstructed_territory AS (
    SELECT cs.customer_city, sc.category_id, cs.salesperson_id
    FROM city_salesperson_bcnf AS cs
    JOIN salesperson_category_bcnf AS sc ON sc.salesperson_id = cs.salesperson_id
)
SELECT
    (SELECT COUNT(*) FROM sales_territory_3nf) AS original_territory_rows,
    (SELECT COUNT(*) FROM reconstructed_territory) AS reconstructed_rows,
    (SELECT COUNT(*) FROM (SELECT * FROM sales_territory_3nf EXCEPT SELECT * FROM reconstructed_territory) d1) AS missing_rows,
    (SELECT COUNT(*) FROM (SELECT * FROM reconstructed_territory EXCEPT SELECT * FROM sales_territory_3nf) d2) AS spurious_rows;

-- ============================================================================
-- STEP 6: Verify Dependency Preservation (SQL Verification)
-- ============================================================================
-- In 3NF, every functional dependency FD1..FD7 is preserved within a single
-- relation's PRIMARY KEY / UNIQUE constraint (no cross-table join needed).
-- We verify that each 3NF table enforces its FDs via primary key uniqueness.

SELECT '--- Dependency Preservation Verification (3NF) ---' AS section;
SELECT 'FD1 (order_id, product_id) -> quantity' AS fd, 'order_items_3nf (PK)' AS enforced_in,
       COUNT(*) AS violations FROM (SELECT order_id, product_id FROM order_items_3nf GROUP BY order_id, product_id HAVING COUNT(*) > 1) x
UNION ALL
SELECT 'FD2 order_id -> order_date, customer_id, salesperson_id', 'orders_3nf (PK)',
       COUNT(*) FROM (SELECT order_id FROM orders_3nf GROUP BY order_id HAVING COUNT(*) > 1) x
UNION ALL
SELECT 'FD3 customer_id -> customer_name, customer_email, customer_city', 'customers_3nf (PK)',
       COUNT(*) FROM (SELECT customer_id FROM customers_3nf GROUP BY customer_id HAVING COUNT(*) > 1) x
UNION ALL
SELECT 'FD4 customer_city -> customer_state', 'cities_3nf (PK)',
       COUNT(*) FROM (SELECT customer_city FROM cities_3nf GROUP BY customer_city HAVING COUNT(*) > 1) x
UNION ALL
SELECT 'FD5 product_id -> product_name, category_id, unit_price', 'products_3nf (PK)',
       COUNT(*) FROM (SELECT product_id FROM products_3nf GROUP BY product_id HAVING COUNT(*) > 1) x
UNION ALL
SELECT 'FD6 category_id -> category_name', 'categories_3nf (PK)',
       COUNT(*) FROM (SELECT category_id FROM categories_3nf GROUP BY category_id HAVING COUNT(*) > 1) x
UNION ALL
SELECT 'FD7 salesperson_id -> salesperson_name', 'salespersons_3nf (PK)',
       COUNT(*) FROM (SELECT salesperson_id FROM salespersons_3nf GROUP BY salesperson_id HAVING COUNT(*) > 1) x;
