-- ============================================================================
-- Experiment 9: Railway Booking Table (>= 5,000 records), Single & Composite
--               Index Benchmarking, and EXPLAIN Execution Plan Comparison
-- Engine: PostgreSQL 16+
-- Database: dbms_lab
-- ============================================================================

DROP SCHEMA IF EXISTS exp9 CASCADE;
CREATE SCHEMA exp9;
SET search_path TO exp9;

CREATE TABLE railway_bookings (
    booking_id          SERIAL PRIMARY KEY,
    pnr_number          VARCHAR(12) NOT NULL UNIQUE,
    passenger_name      VARCHAR(100) NOT NULL,
    train_number        VARCHAR(10) NOT NULL,
    train_name          VARCHAR(80) NOT NULL,
    source_station      VARCHAR(10) NOT NULL,
    destination_station VARCHAR(10) NOT NULL,
    journey_date        DATE NOT NULL,
    travel_class        VARCHAR(10) NOT NULL,
    booking_status      VARCHAR(20) NOT NULL,
    fare                NUMERIC(8, 2) NOT NULL,
    booked_at           TIMESTAMP NOT NULL
);

-- Populate 20,000 railway booking records (exceeds 5,000 minimum)
INSERT INTO railway_bookings (
    pnr_number,
    passenger_name,
    train_number,
    train_name,
    source_station,
    destination_station,
    journey_date,
    travel_class,
    booking_status,
    fare,
    booked_at
)
SELECT
    'PNR' || LPAD(gs::TEXT, 9, '0'),
    'Passenger_' || gs,
    (ARRAY['12951', '12301', '12002', '12627', '12841', '12423', '22691', '12723', '12137', '12259',
           '12903', '12621', '12009', '12801', '12309', '12431', '12555', '12615', '12779', '12863'])[(gs % 20) + 1],
    (ARRAY['Rajdhani Express', 'Howrah Rajdhani', 'Shatabdi Express', 'Karnataka Express', 'Coromandel Express',
           'Dibrugarh Rajdhani', 'Bengaluru Rajdhani', 'Telangana Express', 'Punjab Mail', 'Sealdah Duronto',
           'Golden Temple Mail', 'Tamil Nadu Express', 'Mumbai Shatabdi', 'Purushottam Express', 'Rajendra Nagar Rajdhani',
           'Trivandrum Rajdhani', 'Gorakhdham Express', 'Grand Trunk Express', 'Goa Express', 'Howrah Mail'])[(gs % 20) + 1],
    (ARRAY['NDLS', 'BCT', 'HWH', 'SBC', 'MAS', 'PUNE', 'ADI', 'HYB', 'LKO', 'CNB'])[(gs % 10) + 1],
    (ARRAY['BCT', 'HWH', 'NDLS', 'MAS', 'SBC', 'HYB', 'PUNE', 'ADI', 'CNB', 'LKO'])[((gs * 3) % 10) + 1],
    DATE '2025-01-01' + (gs % 365),
    (ARRAY['1A', '2A', '3A', 'SL', 'CC'])[(gs % 5) + 1],
    (ARRAY['CONFIRMED', 'CONFIRMED', 'CONFIRMED', 'RAC', 'WAITLIST', 'CANCELLED'])[(gs % 6) + 1],
    ROUND((350 + (gs % 3500))::NUMERIC, 2),
    TIMESTAMP '2025-01-01 08:00:00' + ((gs % 20000) * INTERVAL '1 minute')
FROM generate_series(1, 20000) AS gs;

ANALYZE railway_bookings;

SELECT '--- Total Records Inserted ---' AS section;
SELECT COUNT(*) AS total_bookings FROM railway_bookings;

-- ============================================================================
-- PHASE 1: Execution Plans & Timings BEFORE Creating Secondary Indexes
-- ============================================================================
SELECT '--- BEFORE INDEXES: Q1 (Single-column equality on train_number) ---' AS section;
EXPLAIN ANALYZE
SELECT booking_id, pnr_number, passenger_name, journey_date, booking_status
FROM railway_bookings
WHERE train_number = '12951';

SELECT '--- BEFORE INDEXES: Q2 (Single-column range on journey_date) ---' AS section;
EXPLAIN ANALYZE
SELECT booking_id, pnr_number, train_number, source_station, destination_station, fare
FROM railway_bookings
WHERE journey_date BETWEEN DATE '2025-06-10' AND DATE '2025-06-15';

SELECT '--- BEFORE INDEXES: Q3 (Composite filter: route + journey_date) ---' AS section;
EXPLAIN ANALYZE
SELECT booking_id, pnr_number, train_number, travel_class, booking_status, fare
FROM railway_bookings
WHERE source_station = 'NDLS'
  AND destination_station = 'BCT'
  AND journey_date = DATE '2025-06-12';

SELECT '--- BEFORE INDEXES: Q4 (Composite filter + sort: status + journey_date) ---' AS section;
EXPLAIN ANALYZE
SELECT booking_id, pnr_number, train_number, journey_date, fare
FROM railway_bookings
WHERE booking_status = 'WAITLIST'
  AND journey_date >= DATE '2025-11-01'
ORDER BY journey_date
LIMIT 50;

-- ============================================================================
-- PHASE 2: Create Single-Column and Composite Indexes
-- ============================================================================
CREATE INDEX idx_rb_train_number
    ON railway_bookings (train_number);

CREATE INDEX idx_rb_journey_date
    ON railway_bookings (journey_date);

CREATE INDEX idx_rb_route_date
    ON railway_bookings (source_station, destination_station, journey_date);

CREATE INDEX idx_rb_status_date
    ON railway_bookings (booking_status, journey_date);

ANALYZE railway_bookings;

-- ============================================================================
-- PHASE 3: Execution Plans & Timings AFTER Creating Indexes
-- ============================================================================
SELECT '--- AFTER INDEXES: Q1 (Single-column equality on train_number) ---' AS section;
EXPLAIN ANALYZE
SELECT booking_id, pnr_number, passenger_name, journey_date, booking_status
FROM railway_bookings
WHERE train_number = '12951';

SELECT '--- AFTER INDEXES: Q2 (Single-column range on journey_date) ---' AS section;
EXPLAIN ANALYZE
SELECT booking_id, pnr_number, train_number, source_station, destination_station, fare
FROM railway_bookings
WHERE journey_date BETWEEN DATE '2025-06-10' AND DATE '2025-06-15';

SELECT '--- AFTER INDEXES: Q3 (Composite filter: route + journey_date) ---' AS section;
EXPLAIN ANALYZE
SELECT booking_id, pnr_number, train_number, travel_class, booking_status, fare
FROM railway_bookings
WHERE source_station = 'NDLS'
  AND destination_station = 'BCT'
  AND journey_date = DATE '2025-06-12';

SELECT '--- AFTER INDEXES: Q4 (Composite filter + sort: status + journey_date) ---' AS section;
EXPLAIN ANALYZE
SELECT booking_id, pnr_number, train_number, journey_date, fare
FROM railway_bookings
WHERE booking_status = 'WAITLIST'
  AND journey_date >= DATE '2025-11-01'
ORDER BY journey_date
LIMIT 50;
