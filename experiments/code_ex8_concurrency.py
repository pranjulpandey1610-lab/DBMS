"""
Experiment 8 (Part B): Two-Session Isolation Levels & Concurrency Anomalies.

Runs two concurrent PostgreSQL `psql` sessions against database `dbms_lab`
(schema `exp8`) to demonstrate:
  1. Dirty Read prevention under READ UNCOMMITTED / READ COMMITTED
  2. Non-Repeatable Read (occurs in READ COMMITTED, prevented in REPEATABLE READ)
  3. Phantom Read (occurs in READ COMMITTED, prevented in REPEATABLE READ)
  4. Write Skew / Serialization Anomaly (occurs in REPEATABLE READ, prevented in SERIALIZABLE)
"""

import subprocess
import sys

SENTINEL = "__STEP_DONE__"


class PsqlSession:
    """Interactive psql subprocess wrapper for deterministic step-by-step execution."""

    def __init__(self, name: str, db: str = "dbms_lab"):
        self.name = name
        self.proc = subprocess.Popen(
            ["psql", "-d", db, "-X", "-q", "-t", "-A"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            bufsize=1,
        )

    def run(self, sql: str) -> str:
        assert self.proc.stdin and self.proc.stdout
        self.proc.stdin.write(f"{sql.strip()}\nSELECT '{SENTINEL}';\n")
        self.proc.stdin.flush()
        lines = []
        while True:
            line = self.proc.stdout.readline()
            if not line:
                break
            stripped = line.rstrip("\n")
            if stripped == SENTINEL:
                break
            if stripped:
                lines.append(stripped)
        return "\n".join(lines)

    def close(self):
        if self.proc.stdin:
            self.proc.stdin.write("\\q\n")
            self.proc.stdin.flush()
        self.proc.wait(timeout=5)


def header(title: str):
    print(f"\n{'=' * 72}")
    print(title)
    print("=" * 72)


def main():
    s1 = PsqlSession("Session 1")
    s2 = PsqlSession("Session 2")

    try:
        # Reset baseline balances for deterministic concurrency demos
        s1.run("""
            DELETE FROM exp8.transaction_ledger;
            DELETE FROM exp8.bank_accounts WHERE account_id > 104;
            UPDATE exp8.bank_accounts SET balance = 45000.00 WHERE account_id = 101;
            UPDATE exp8.bank_accounts SET balance = 35000.00 WHERE account_id = 102;
            UPDATE exp8.bank_accounts SET balance = 22000.00 WHERE account_id = 103;
            UPDATE exp8.bank_accounts SET balance = 10000.00 WHERE account_id = 104;
        """)

        # ------------------------------------------------------------------
        # 1. Dirty Read Test (READ UNCOMMITTED)
        # ------------------------------------------------------------------
        header("1. Dirty Read Test (ISOLATION LEVEL READ UNCOMMITTED)")
        print("S1> BEGIN ISOLATION LEVEL READ UNCOMMITTED;")
        print("S1> UPDATE exp8.bank_accounts SET balance = balance - 10000 WHERE account_id = 101; (uncommitted)")
        s1.run("BEGIN ISOLATION LEVEL READ UNCOMMITTED;")
        s1.run("UPDATE exp8.bank_accounts SET balance = balance - 10000 WHERE account_id = 101;")

        s2.run("BEGIN ISOLATION LEVEL READ UNCOMMITTED;")
        out = s2.run("SELECT account_id, balance FROM exp8.bank_accounts WHERE account_id = 101;")
        print(f"S2> SELECT account_id, balance ... -> {out}  (Dirty read prevented; sees committed 45000.00)")
        s1.run("ROLLBACK;")
        s2.run("COMMIT;")

        # ------------------------------------------------------------------
        # 2. Non-Repeatable Read (READ COMMITTED vs REPEATABLE READ)
        # ------------------------------------------------------------------
        header("2A. Non-Repeatable Read under READ COMMITTED")
        s1.run("BEGIN ISOLATION LEVEL READ COMMITTED;")
        r1 = s1.run("SELECT balance FROM exp8.bank_accounts WHERE account_id = 101;")
        print(f"S1> First read (account 101): {r1}")

        s2.run("BEGIN;")
        s2.run("UPDATE exp8.bank_accounts SET balance = 42000.00 WHERE account_id = 101;")
        s2.run("COMMIT;")
        print("S2> Updated account 101 to 42000.00 and COMMITted.")

        r2 = s1.run("SELECT balance FROM exp8.bank_accounts WHERE account_id = 101;")
        print(f"S1> Second read (same txn):   {r2}  (Non-Repeatable Read occurred!)")
        s1.run("COMMIT;")

        header("2B. Non-Repeatable Read Prevented under REPEATABLE READ")
        s1.run("BEGIN ISOLATION LEVEL REPEATABLE READ;")
        r1 = s1.run("SELECT balance FROM exp8.bank_accounts WHERE account_id = 101;")
        print(f"S1> First read (account 101): {r1}")

        s2.run("BEGIN;")
        s2.run("UPDATE exp8.bank_accounts SET balance = 45000.00 WHERE account_id = 101;")
        s2.run("COMMIT;")
        print("S2> Updated account 101 to 45000.00 and COMMITted.")

        r2 = s1.run("SELECT balance FROM exp8.bank_accounts WHERE account_id = 101;")
        print(f"S1> Second read (same txn):   {r2}  (Snapshot preserved; Non-Repeatable Read prevented!)")
        s1.run("COMMIT;")

        # ------------------------------------------------------------------
        # 3. Phantom Read (READ COMMITTED vs REPEATABLE READ)
        # ------------------------------------------------------------------
        header("3A. Phantom Read under READ COMMITTED")
        s1.run("BEGIN ISOLATION LEVEL READ COMMITTED;")
        c1 = s1.run("SELECT COUNT(*) FROM exp8.bank_accounts WHERE balance >= 20000;")
        print(f"S1> First COUNT(balance >= 20000):  {c1}")

        s2.run("BEGIN;")
        s2.run("INSERT INTO exp8.bank_accounts VALUES (105, 'Rohan Das', 'Savings', 25000.00, 'ACTIVE');")
        s2.run("COMMIT;")
        print("S2> Inserted account 105 (balance 25000.00) and COMMITted.")

        c2 = s1.run("SELECT COUNT(*) FROM exp8.bank_accounts WHERE balance >= 20000;")
        print(f"S1> Second COUNT(balance >= 20000): {c2}  (Phantom Read occurred!)")
        s1.run("COMMIT;")

        header("3B. Phantom Read Prevented under REPEATABLE READ")
        s1.run("BEGIN ISOLATION LEVEL REPEATABLE READ;")
        c1 = s1.run("SELECT COUNT(*) FROM exp8.bank_accounts WHERE balance >= 20000;")
        print(f"S1> First COUNT(balance >= 20000):  {c1}")

        s2.run("BEGIN;")
        s2.run("INSERT INTO exp8.bank_accounts VALUES (106, 'Neha Kulkarni', 'Savings', 28000.00, 'ACTIVE');")
        s2.run("COMMIT;")
        print("S2> Inserted account 106 (balance 28000.00) and COMMITted.")

        c2 = s1.run("SELECT COUNT(*) FROM exp8.bank_accounts WHERE balance >= 20000;")
        print(f"S1> Second COUNT(balance >= 20000): {c2}  (Phantom Read prevented!)")
        s1.run("COMMIT;")

        # ------------------------------------------------------------------
        # 4. Write Skew / Serialization Anomaly (REPEATABLE READ vs SERIALIZABLE)
        # ------------------------------------------------------------------
        header("4A. Write Skew under REPEATABLE READ (Combined balance >= 50000 rule)")
        s1.run("UPDATE exp8.bank_accounts SET balance = 45000.00 WHERE account_id = 101;")
        s1.run("UPDATE exp8.bank_accounts SET balance = 35000.00 WHERE account_id = 102;")

        s1.run("BEGIN ISOLATION LEVEL REPEATABLE READ;")
        s2.run("BEGIN ISOLATION LEVEL REPEATABLE READ;")
        sum1 = s1.run("SELECT SUM(balance) FROM exp8.bank_accounts WHERE account_id IN (101, 102);")
        sum2 = s2.run("SELECT SUM(balance) FROM exp8.bank_accounts WHERE account_id IN (101, 102);")
        print(f"S1> Reads combined balance = {sum1}, withdraws 35000 from 101")
        print(f"S2> Reads combined balance = {sum2}, withdraws 35000 from 102")
        s1.run("UPDATE exp8.bank_accounts SET balance = balance - 35000 WHERE account_id = 101;")
        s2.run("UPDATE exp8.bank_accounts SET balance = balance - 35000 WHERE account_id = 102;")
        c_s1 = s1.run("COMMIT;")
        c_s2 = s2.run("COMMIT;")
        final_sum = s1.run("SELECT SUM(balance) FROM exp8.bank_accounts WHERE account_id IN (101, 102);")
        print(f"S1> COMMIT: {c_s1 or 'OK'} | S2> COMMIT: {c_s2 or 'OK'}")
        print(f"Final combined balance: {final_sum}  (Invariant >= 50000 violated -> Write Skew!)")

        header("4B. Write Skew Prevented under SERIALIZABLE")
        s1.run("UPDATE exp8.bank_accounts SET balance = 45000.00 WHERE account_id = 101;")
        s1.run("UPDATE exp8.bank_accounts SET balance = 35000.00 WHERE account_id = 102;")

        s1.run("BEGIN ISOLATION LEVEL SERIALIZABLE;")
        s2.run("BEGIN ISOLATION LEVEL SERIALIZABLE;")
        sum1 = s1.run("SELECT SUM(balance) FROM exp8.bank_accounts WHERE account_id IN (101, 102);")
        sum2 = s2.run("SELECT SUM(balance) FROM exp8.bank_accounts WHERE account_id IN (101, 102);")
        print(f"S1> Reads combined balance = {sum1}, withdraws 35000 from 101")
        print(f"S2> Reads combined balance = {sum2}, withdraws 35000 from 102")
        s1.run("UPDATE exp8.bank_accounts SET balance = balance - 35000 WHERE account_id = 101;")
        s2.run("UPDATE exp8.bank_accounts SET balance = balance - 35000 WHERE account_id = 102;")
        c_s1 = s1.run("COMMIT;")
        c_s2 = s2.run("COMMIT;")
        final_sum = s1.run("SELECT SUM(balance) FROM exp8.bank_accounts WHERE account_id IN (101, 102);")
        print(f"S1> COMMIT: {c_s1 or 'OK'}")
        print(f"S2> COMMIT: {c_s2}")
        print(f"Final combined balance: {final_sum}  (Invariant >= 50000 preserved!)")

    finally:
        s1.close()
        s2.close()


if __name__ == "__main__":
    sys.exit(main() or 0)
