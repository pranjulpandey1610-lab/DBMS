-- ============================================================================
-- Experiment 8 (Part A): Banking Transactions (BEGIN, COMMIT, ROLLBACK, SAVEPOINT)
--                        and Partial Failure Simulation
-- Engine: PostgreSQL 16+
-- Database: dbms_lab
-- Note: Part B (Two-Session Isolation Levels & Concurrency Anomalies) is
--       implemented in experiments/code_ex8_concurrency.py using two concurrent
--       psql sessions against this schema.
-- ============================================================================

DROP SCHEMA IF EXISTS exp8 CASCADE;
CREATE SCHEMA exp8;
SET search_path TO exp8;

CREATE TABLE bank_accounts (
    account_id    INT PRIMARY KEY,
    holder_name   VARCHAR(100) NOT NULL,
    account_type  VARCHAR(30) NOT NULL,
    balance       NUMERIC(12, 2) NOT NULL CHECK (balance >= 0),
    status        VARCHAR(20) NOT NULL DEFAULT 'ACTIVE'
);

CREATE TABLE transaction_ledger (
    txn_id        SERIAL PRIMARY KEY,
    from_account  INT REFERENCES bank_accounts(account_id),
    to_account    INT REFERENCES bank_accounts(account_id),
    amount        NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
    txn_type      VARCHAR(30) NOT NULL,
    status        VARCHAR(20) NOT NULL,
    remarks       TEXT,
    created_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO bank_accounts (account_id, holder_name, account_type, balance, status) VALUES
(101, 'Aarav Sharma',  'Savings', 50000.00, 'ACTIVE'),
(102, 'Diya Patel',    'Savings', 30000.00, 'ACTIVE'),
(103, 'Vikram Nair',   'Current', 20000.00, 'ACTIVE'),
(104, 'Meera Iyer',    'Savings', 10000.00, 'ACTIVE');

SELECT '--- Initial Balances ---' AS section;
SELECT account_id, holder_name, balance, status FROM bank_accounts ORDER BY account_id;

-- ============================================================================
-- Transaction 1: Successful Fund Transfer (BEGIN ... COMMIT)
-- ============================================================================
BEGIN;
    UPDATE bank_accounts SET balance = balance - 5000.00 WHERE account_id = 101;
    UPDATE bank_accounts SET balance = balance + 5000.00 WHERE account_id = 102;
    INSERT INTO transaction_ledger (from_account, to_account, amount, txn_type, status, remarks)
    VALUES (101, 102, 5000.00, 'TRANSFER', 'COMMITTED', 'Rent payment');
COMMIT;

SELECT '--- After Txn 1 (COMMIT: 5000 from 101 -> 102) ---' AS section;
SELECT account_id, holder_name, balance FROM bank_accounts ORDER BY account_id;

-- ============================================================================
-- Transaction 2: Failed Fund Transfer (BEGIN ... ROLLBACK)
-- ============================================================================
-- Simulate an invalid/overdraft transfer that must be rolled back completely.
BEGIN;
    UPDATE bank_accounts SET balance = balance + 15000.00 WHERE account_id = 103;
    -- Suppose validation detects Meera (104) has only 10,000.00 (< 15,000.00)
    -- so the entire transaction is aborted with ROLLBACK.
ROLLBACK;

SELECT '--- After Txn 2 (ROLLBACK: balances unchanged) ---' AS section;
SELECT account_id, holder_name, balance FROM bank_accounts ORDER BY account_id;

-- ============================================================================
-- Transaction 3: Partial Failure & SAVEPOINT / ROLLBACK TO SAVEPOINT
-- ============================================================================
-- Step 1: Credit 2,000.00 bonus to Vikram (103) -> keep this!
-- SAVEPOINT sp_after_bonus
-- Step 2: Debit 3,000.00 fee from Diya (102) -> mistaken debit, roll back to savepoint!
-- Step 3: Debit 500.00 standard fee from Diya (102) and log both valid entries -> COMMIT!
BEGIN;
    UPDATE bank_accounts SET balance = balance + 2000.00 WHERE account_id = 103;
    INSERT INTO transaction_ledger (from_account, to_account, amount, txn_type, status, remarks)
    VALUES (NULL, 103, 2000.00, 'BONUS', 'COMMITTED', 'Quarterly bonus');

    SAVEPOINT sp_after_bonus;

    UPDATE bank_accounts SET balance = balance - 3000.00 WHERE account_id = 102;
    INSERT INTO transaction_ledger (from_account, to_account, amount, txn_type, status, remarks)
    VALUES (102, NULL, 3000.00, 'FEE', 'PENDING', 'Incorrect high fee');

    -- Partial rollback: undo only Step 2, preserving Step 1
    ROLLBACK TO SAVEPOINT sp_after_bonus;

    UPDATE bank_accounts SET balance = balance - 500.00 WHERE account_id = 102;
    INSERT INTO transaction_ledger (from_account, to_account, amount, txn_type, status, remarks)
    VALUES (102, NULL, 500.00, 'FEE', 'COMMITTED', 'Standard maintenance fee');
COMMIT;

SELECT '--- After Txn 3 (SAVEPOINT + Partial Rollback + COMMIT) ---' AS section;
SELECT account_id, holder_name, balance FROM bank_accounts ORDER BY account_id;

-- ============================================================================
-- Transaction 4: Simulated Constraint Failure Caught via Subtransaction
-- ============================================================================
-- Demonstrates automatic partial rollback when a CHECK constraint fails.
DO $$
BEGIN
    UPDATE exp8.bank_accounts SET balance = balance + 1000.00 WHERE account_id = 101;
    BEGIN
        -- This subtransaction (implicit SAVEPOINT) violates CHECK (balance >= 0)
        UPDATE exp8.bank_accounts SET balance = balance - 50000.00 WHERE account_id = 104;
    EXCEPTION WHEN check_violation THEN
        INSERT INTO exp8.transaction_ledger (from_account, to_account, amount, txn_type, status, remarks)
        VALUES (104, NULL, 50000.00, 'WITHDRAWAL', 'FAILED', 'Partial failure: insufficient balance');
    END;
END $$;

SELECT '--- After Txn 4 (Exception Subtransaction Partial Failure) ---' AS section;
SELECT account_id, holder_name, balance FROM bank_accounts ORDER BY account_id;

SELECT '--- Transaction Ledger ---' AS section;
SELECT txn_id, from_account, to_account, amount, txn_type, status, remarks
FROM transaction_ledger
ORDER BY txn_id;
