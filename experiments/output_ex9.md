# Output / Result Sheet — Experiment 9 (`output_ex9`)

Execution output from `psql -d dbms_lab -v ON_ERROR_STOP=1 -f experiments/code_ex9.sql` on PostgreSQL 16.15.

## 1. Dataset Summary
- Table: `exp9.railway_bookings`
- Total records inserted: **20,000**

## 2. Execution Time Comparison Summary

| Query | Filter / Operation | Plan Before | Time Before | Plan After | Time After | Speedup |
| --- | --- | --- | ---: | --- | ---: | ---: |
| **Q1** | `train_number = '12951'` | Seq Scan | 0.953 ms | Bitmap Index Scan (`idx_rb_train_number`) | 0.467 ms | ~2.0x |
| **Q2** | `journey_date BETWEEN '2025-06-10' AND '2025-06-15'` | Seq Scan | 1.236 ms | Bitmap Index Scan (`idx_rb_journey_date`) | 0.082 ms | ~15.1x |
| **Q3** | `source_station = 'NDLS' AND destination_station = 'BCT' AND journey_date = '2025-06-12'` | Seq Scan | 1.322 ms | Index Scan (`idx_rb_route_date`) | 0.015 ms | ~88.1x |
| **Q4** | `booking_status = 'WAITLIST' AND journey_date >= '2025-11-01' ORDER BY journey_date LIMIT 50` | Seq Scan + Sort | 1.373 ms | Index Scan (`idx_rb_status_date`, no Sort) | 0.043 ms | ~31.9x |

## 3. Detailed `EXPLAIN ANALYZE` Output

### Q1: Single-Column Equality (`train_number = '12951'`)

**Before Index:**
```text
 Seq Scan on railway_bookings  (cost=0.00..565.00 rows=1000 width=44) (actual time=0.003..0.933 rows=1000 loops=1)
   Filter: ((train_number)::text = '12951'::text)
   Rows Removed by Filter: 19000
 Planning Time: 0.026 ms
 Execution Time: 0.953 ms
```

**After Single-Column Index (`idx_rb_train_number`):**
```text
 Bitmap Heap Scan on railway_bookings  (cost=12.04..339.54 rows=1000 width=44) (actual time=0.256..0.444 rows=1000 loops=1)
   Recheck Cond: ((train_number)::text = '12951'::text)
   Heap Blocks: exact=315
   ->  Bitmap Index Scan on idx_rb_train_number  (cost=0.00..11.79 rows=1000 width=0) (actual time=0.236..0.236 rows=1000 loops=1)
         Index Cond: ((train_number)::text = '12951'::text)
 Planning Time: 0.063 ms
 Execution Time: 0.467 ms
```

### Q2: Single-Column Range (`journey_date BETWEEN '2025-06-10' AND '2025-06-15'`)

**Before Index:**
```text
 Seq Scan on railway_bookings  (cost=0.00..615.00 rows=345 width=36) (actual time=0.012..1.226 rows=330 loops=1)
   Filter: ((journey_date >= '2025-06-10'::date) AND (journey_date <= '2025-06-15'::date))
   Rows Removed by Filter: 19670
 Planning Time: 0.042 ms
 Execution Time: 1.236 ms
```

**After Single-Column Index (`idx_rb_journey_date`):**
```text
 Bitmap Heap Scan on railway_bookings  (cost=7.82..342.11 rows=345 width=36) (actual time=0.021..0.070 rows=330 loops=1)
   Recheck Cond: ((journey_date >= '2025-06-10'::date) AND (journey_date <= '2025-06-15'::date))
   Heap Blocks: exact=58
   ->  Bitmap Index Scan on idx_rb_journey_date  (cost=0.00..7.74 rows=345 width=0) (actual time=0.016..0.016 rows=330 loops=1)
         Index Cond: ((journey_date >= '2025-06-10'::date) AND (journey_date <= '2025-06-15'::date))
 Planning Time: 0.057 ms
 Execution Time: 0.082 ms
```

### Q3: Composite Filter (`source_station`, `destination_station`, `journey_date`)

**Before Index:**
```text
 Seq Scan on railway_bookings  (cost=0.00..665.00 rows=1 width=39) (actual time=1.319..1.319 rows=0 loops=1)
   Filter: (((source_station)::text = 'NDLS'::text) AND ((destination_station)::text = 'BCT'::text) AND (journey_date = '2025-06-12'::date))
   Rows Removed by Filter: 20000
 Planning Time: 0.029 ms
 Execution Time: 1.322 ms
```

**After Composite Index (`idx_rb_route_date`):**
```text
 Index Scan using idx_rb_route_date on railway_bookings  (cost=0.29..8.31 rows=1 width=39) (actual time=0.012..0.012 rows=0 loops=1)
   Index Cond: (((source_station)::text = 'NDLS'::text) AND ((destination_station)::text = 'BCT'::text) AND (journey_date = '2025-06-12'::date))
 Planning Time: 0.038 ms
 Execution Time: 0.015 ms
```

### Q4: Composite Filter + Order By (`booking_status`, `journey_date`)

**Before Index:**
```text
 Limit  (cost=633.37..633.50 rows=50 width=32) (actual time=1.361..1.364 rows=50 loops=1)
   ->  Sort  (cost=633.37..634.75 rows=553 width=32) (actual time=1.360..1.361 rows=50 loops=1)
         Sort Key: journey_date
         Sort Method: top-N heapsort  Memory: 30kB
         ->  Seq Scan on railway_bookings  (cost=0.00..615.00 rows=553 width=32) (actual time=0.021..1.296 rows=549 loops=1)
               Filter: ((journey_date >= '2025-11-01'::date) AND ((booking_status)::text = 'WAITLIST'::text))
               Rows Removed by Filter: 19451
 Planning Time: 0.031 ms
 Execution Time: 1.373 ms
```

**After Composite Index (`idx_rb_status_date`):**
```text
 Limit  (cost=0.29..101.74 rows=50 width=32) (actual time=0.014..0.038 rows=50 loops=1)
   ->  Index Scan using idx_rb_status_date on railway_bookings  (cost=0.29..1122.37 rows=553 width=32) (actual time=0.014..0.035 rows=50 loops=1)
         Index Cond: (((booking_status)::text = 'WAITLIST'::text) AND (journey_date >= '2025-11-01'::date))
 Planning Time: 0.033 ms
 Execution Time: 0.043 ms
```
