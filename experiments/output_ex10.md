# Output / Result Sheet — Experiment 10 (`output_ex10`)

Execution output from `psql -d dbms_lab -v ON_ERROR_STOP=1 -f experiments/code_ex10.sql` on PostgreSQL 16.15.

## 1. Dataset Summary
| table_name | row_count |
| --- | ---: |
| `customers_large` | 5,000 |
| `orders_large` | 50,000 |

## 2. Execution Time Comparison Summary

| Query | Optimization Technique | Time Before | Time After | Speedup |
| --- | --- | ---: | ---: | ---: |
| **Q1** | Sargable date range + `idx_orders_order_date` | 7.748 ms | 0.583 ms | ~13.3x |
| **Q2** | Expression index `idx_customers_lower_email` | 0.979 ms | 0.024 ms | ~40.8x |
| **Q3** | Pre-aggregated CTE + `idx_orders_cust_amount` | 8248.499 ms | 2.028 ms | ~4,067x |
| **Q4** | `NOT EXISTS` anti-join + `idx_orders_status_cust` | 4.021 ms | 2.233 ms | ~1.8x |
| **Q5** | Keyset pagination + covering index (`Index Only Scan`) | 7.291 ms | 0.050 ms | ~145.8x |

## 3. Detailed `EXPLAIN ANALYZE` Output

### Q1: Non-Sargable Date Function (`EXTRACT`) vs Sargable Range + Index

**Before:**
```text
 Aggregate  (cost=1390.01..1390.02 rows=1 width=40) (actual time=7.742..7.742 rows=1 loops=1)
   ->  Seq Scan on orders_large  (cost=0.00..1390.00 rows=1 width=5) (actual time=0.030..7.532 rows=4110 loops=1)
         Filter: ((EXTRACT(year FROM order_date) = '2025'::numeric) AND (EXTRACT(month FROM order_date) = '6'::numeric))
         Rows Removed by Filter: 45890
 Planning Time: 0.047 ms
 Execution Time: 7.748 ms
```

**After:**
```text
 Aggregate  (cost=529.86..529.87 rows=1 width=40) (actual time=0.571..0.571 rows=1 loops=1)
   ->  Bitmap Heap Scan on orders_large  (cost=58.16..509.44 rows=4085 width=5) (actual time=0.088..0.356 rows=4110 loops=1)
         Recheck Cond: ((order_date >= '2025-06-01'::date) AND (order_date < '2025-07-01'::date))
         Heap Blocks: exact=166
         ->  Bitmap Index Scan on idx_orders_order_date  (cost=0.00..57.14 rows=4085 width=0) (actual time=0.077..0.077 rows=4110 loops=1)
               Index Cond: ((order_date >= '2025-06-01'::date) AND (order_date < '2025-07-01'::date))
 Planning Time: 0.091 ms
 Execution Time: 0.583 ms
```

### Q2: Unindexed `LOWER(email)` vs Expression Index

**Before:**
```text
 Seq Scan on customers_large  (cost=0.00..129.00 rows=25 width=49) (actual time=0.490..0.974 rows=1 loops=1)
   Filter: (lower((email)::text) = 'customer2500@example.com'::text)
   Rows Removed by Filter: 4999
 Planning Time: 0.035 ms
 Execution Time: 0.979 ms
```

**After:**
```text
 Index Scan using idx_customers_lower_email on customers_large  (cost=0.28..8.30 rows=1 width=49) (actual time=0.020..0.020 rows=1 loops=1)
   Index Cond: (lower((email)::text) = 'customer2500@example.com'::text)
 Planning Time: 0.052 ms
 Execution Time: 0.024 ms
```

### Q3: Correlated Subquery vs Pre-Aggregated CTE + Composite Index

**Before:**
```text
 Seq Scan on orders_large o  (cost=0.00..50753015.00 rows=1656 width=13) (actual time=449.985..8248.077 rows=2325 loops=1)
   Filter: ((customer_id <= 500) AND (total_amount > (SubPlan 1)))
   Rows Removed by Filter: 47675
   SubPlan 1
     ->  Aggregate  (cost=1015.03..1015.04 rows=1 width=32) (actual time=1.649..1.649 rows=1 loops=5000)
           ->  Seq Scan on orders_large o2  (cost=0.00..1015.00 rows=10 width=5) (actual time=0.009..1.646 rows=10 loops=5000)
                 Filter: (customer_id = o.customer_id)
                 Rows Removed by Filter: 49990
 Planning Time: 0.056 ms
 Execution Time: 8248.499 ms
```

**After:**
```text
 Hash Join  (cost=795.57..1260.60 rows=1072 width=13) (actual time=1.189..1.960 rows=2325 loops=1)
   Hash Cond: (o.customer_id = orders_large.customer_id)
   Join Filter: (o.total_amount > (avg(orders_large.total_amount)))
   Rows Removed by Join Filter: 2675
   ->  Bitmap Heap Scan on orders_large o  (cost=118.86..570.88 rows=4961 width=13) (actual time=0.177..0.363 rows=5000 loops=1)
         Recheck Cond: (customer_id <= 500)
         Heap Blocks: exact=49
         ->  Bitmap Index Scan on idx_orders_cust_amount  (cost=0.00..117.62 rows=4961 width=0) (actual time=0.171..0.171 rows=5000 loops=1)
               Index Cond: (customer_id <= 500)
   ->  Hash  (cost=636.19..636.19 rows=3241 width=36) (actual time=0.964..0.965 rows=500 loops=1)
         Buckets: 4096  Batches: 1  Memory Usage: 53kB
         ->  HashAggregate  (cost=595.68..636.19 rows=3241 width=36) (actual time=0.843..0.935 rows=500 loops=1)
               Group Key: orders_large.customer_id
               Batches: 1  Memory Usage: 369kB
               ->  Bitmap Heap Scan on orders_large  (cost=118.86..570.88 rows=4961 width=9) (actual time=0.127..0.339 rows=5000 loops=1)
                     Recheck Cond: (customer_id <= 500)
                     Heap Blocks: exact=49
                     ->  Bitmap Index Scan on idx_orders_cust_amount  (cost=0.00..117.62 rows=4961 width=0) (actual time=0.124..0.124 rows=5000 loops=1)
                           Index Cond: (customer_id <= 500)
 Planning Time: 0.163 ms
 Execution Time: 2.028 ms
```

### Q4: `NOT IN` Subquery vs `NOT EXISTS` Anti-Join + Composite Index

**Before:**
```text
 Seq Scan on customers_large c  (cost=1036.02..1152.52 rows=2500 width=17) (actual time=3.405..3.956 rows=2500 loops=1)
   Filter: (NOT (hashed SubPlan 1))
   Rows Removed by Filter: 2500
   SubPlan 1
     ->  Seq Scan on orders_large o  (cost=0.00..1015.00 rows=8407 width=4) (actual time=0.002..2.768 rows=8333 loops=1)
           Filter: ((status)::text = 'CANCELLED'::text)
           Rows Removed by Filter: 41667
 Planning Time: 0.046 ms
 Execution Time: 4.021 ms
```

**After:**
```text
 Hash Anti Join  (cost=732.01..892.27 rows=1 width=17) (actual time=1.626..2.166 rows=2500 loops=1)
   Hash Cond: (c.customer_id = o.customer_id)
   ->  Seq Scan on customers_large c  (cost=0.00..104.00 rows=5000 width=17) (actual time=0.003..0.193 rows=5000 loops=1)
   ->  Hash  (cost=627.54..627.54 rows=8358 width=4) (actual time=1.617..1.617 rows=8333 loops=1)
         Buckets: 16384  Batches: 1  Memory Usage: 421kB
         ->  Bitmap Heap Scan on orders_large o  (cost=133.06..627.54 rows=8358 width=4) (actual time=0.258..1.237 rows=8333 loops=1)
               Recheck Cond: ((status)::text = 'CANCELLED'::text)
               Heap Blocks: exact=390
               ->  Bitmap Index Scan on idx_orders_status_cust  (cost=0.00..130.97 rows=8358 width=0) (actual time=0.231..0.231 rows=8333 loops=1)
                     Index Cond: ((status)::text = 'CANCELLED'::text)
 Planning Time: 0.127 ms
 Execution Time: 2.233 ms
```

### Q5: Deep `OFFSET 10000` + `SELECT *` vs Keyset Pagination + Covering Index

**Before:**
```text
 Limit  (cost=2811.19..2811.26 rows=25 width=32) (actual time=7.278..7.279 rows=25 loops=1)
   ->  Sort  (cost=2786.19..2848.16 rows=24787 width=32) (actual time=6.882..7.092 rows=10025 loops=1)
         Sort Key: order_date DESC, order_id DESC
         Sort Method: top-N heapsort  Memory: 1965kB
         ->  Seq Scan on orders_large  (cost=0.00..1015.00 rows=24787 width=32) (actual time=0.004..3.088 rows=25001 loops=1)
               Filter: ((status)::text = 'DELIVERED'::text)
               Rows Removed by Filter: 24999
 Planning Time: 0.050 ms
 Execution Time: 7.291 ms
```

**After:**
```text
 Limit  (cost=0.41..5.06 rows=25 width=26) (actual time=0.021..0.038 rows=25 loops=1)
   ->  Index Only Scan using idx_orders_status_date_id_cov on orders_large  (cost=0.41..1929.47 rows=10377 width=26) (actual time=0.020..0.036 rows=25 loops=1)
         Index Cond: ((status = 'DELIVERED'::text) AND (ROW(order_date, order_id) < ROW('2025-06-01'::date, 25000)))
         Heap Fetches: 25
 Planning Time: 0.059 ms
 Execution Time: 0.050 ms
```
