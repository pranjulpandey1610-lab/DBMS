# Output / Result Sheet — Experiment 8 (`output_ex8`)

Execution output from `psql -d dbms_lab -v ON_ERROR_STOP=1 -f experiments/code_ex8.sql` and `python3 experiments/code_ex8_concurrency.py` on PostgreSQL 16.15.

## Part A: Banking Transactions (`BEGIN`, `COMMIT`, `ROLLBACK`, `SAVEPOINT`)

### 1. Initial Account Balances
| account_id | holder_name | balance | status |
| ---: | --- | ---: | --- |
| 101 | Aarav Sharma | 50000.00 | ACTIVE |
| 102 | Diya Patel | 30000.00 | ACTIVE |
| 103 | Vikram Nair | 20000.00 | ACTIVE |
| 104 | Meera Iyer | 10000.00 | ACTIVE |

### 2. After Transaction 1 (`COMMIT`: 5,000.00 from 101 to 102)
| account_id | holder_name | balance |
| ---: | --- | ---: |
| 101 | Aarav Sharma | 45000.00 |
| 102 | Diya Patel | 35000.00 |
| 103 | Vikram Nair | 20000.00 |
| 104 | Meera Iyer | 10000.00 |

### 3. After Transaction 2 (`ROLLBACK`: aborted transfer, balances unchanged)
| account_id | holder_name | balance |
| ---: | --- | ---: |
| 101 | Aarav Sharma | 45000.00 |
| 102 | Diya Patel | 35000.00 |
| 103 | Vikram Nair | 20000.00 |
| 104 | Meera Iyer | 10000.00 |

### 4. After Transaction 3 (`SAVEPOINT` + `ROLLBACK TO SAVEPOINT` + `COMMIT`)
Bonus of 2,000.00 to account 103 kept; mistaken 3,000.00 fee on account 102 rolled back to `sp_after_bonus`; standard 500.00 fee committed.

| account_id | holder_name | balance |
| ---: | --- | ---: |
| 101 | Aarav Sharma | 45000.00 |
| 102 | Diya Patel | 34500.00 |
| 103 | Vikram Nair | 22000.00 |
| 104 | Meera Iyer | 10000.00 |

### 5. After Transaction 4 (Exception Subtransaction Partial Failure)
Account 101 credited +1,000.00; withdrawal of 50,000.00 from account 104 caught on `check_violation` (`balance >= 0`) and logged as `FAILED`.

| account_id | holder_name | balance |
| ---: | --- | ---: |
| 101 | Aarav Sharma | 46000.00 |
| 102 | Diya Patel | 34500.00 |
| 103 | Vikram Nair | 22000.00 |
| 104 | Meera Iyer | 10000.00 |

### 6. Transaction Ledger
| txn_id | from_account | to_account | amount | txn_type | status | remarks |
| ---: | ---: | ---: | ---: | --- | --- | --- |
| 1 | 101 | 102 | 5000.00 | TRANSFER | COMMITTED | Rent payment |
| 2 | | 103 | 2000.00 | BONUS | COMMITTED | Quarterly bonus |
| 4 | 102 | | 500.00 | FEE | COMMITTED | Standard maintenance fee |
| 5 | 104 | | 50000.00 | WITHDRAWAL | FAILED | Partial failure: insufficient balance |

---

## Part B: Two-Session Isolation Levels & Concurrency Anomalies

```text
========================================================================
1. Dirty Read Test (ISOLATION LEVEL READ UNCOMMITTED)
========================================================================
S1> BEGIN ISOLATION LEVEL READ UNCOMMITTED;
S1> UPDATE exp8.bank_accounts SET balance = balance - 10000 WHERE account_id = 101; (uncommitted)
S2> SELECT account_id, balance ... -> 101|45000.00  (Dirty read prevented; sees committed 45000.00)

========================================================================
2A. Non-Repeatable Read under READ COMMITTED
========================================================================
S1> First read (account 101): 45000.00
S2> Updated account 101 to 42000.00 and COMMITted.
S1> Second read (same txn):   42000.00  (Non-Repeatable Read occurred!)

========================================================================
2B. Non-Repeatable Read Prevented under REPEATABLE READ
========================================================================
S1> First read (account 101): 42000.00
S2> Updated account 101 to 45000.00 and COMMITted.
S1> Second read (same txn):   42000.00  (Snapshot preserved; Non-Repeatable Read prevented!)

========================================================================
3A. Phantom Read under READ COMMITTED
========================================================================
S1> First COUNT(balance >= 20000):  3
S2> Inserted account 105 (balance 25000.00) and COMMITted.
S1> Second COUNT(balance >= 20000): 4  (Phantom Read occurred!)

========================================================================
3B. Phantom Read Prevented under REPEATABLE READ
========================================================================
S1> First COUNT(balance >= 20000):  4
S2> Inserted account 106 (balance 28000.00) and COMMITted.
S1> Second COUNT(balance >= 20000): 4  (Phantom Read prevented!)

========================================================================
4A. Write Skew under REPEATABLE READ (Combined balance >= 50000 rule)
========================================================================
S1> Reads combined balance = 80000.00, withdraws 35000 from 101
S2> Reads combined balance = 80000.00, withdraws 35000 from 102
S1> COMMIT: OK | S2> COMMIT: OK
Final combined balance: 10000.00  (Invariant >= 50000 violated -> Write Skew!)

========================================================================
4B. Write Skew Prevented under SERIALIZABLE
========================================================================
S1> Reads combined balance = 80000.00, withdraws 35000 from 101
S2> Reads combined balance = 80000.00, withdraws 35000 from 102
S1> COMMIT: OK
S2> COMMIT: ERROR:  could not serialize access due to read/write dependencies among transactions
DETAIL:  Reason code: Canceled on identification as a pivot, during commit attempt.
HINT:  The transaction might succeed if retried.
Final combined balance: 45000.00  (Invariant >= 50000 preserved!)
```
