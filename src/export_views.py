"""
export_views.py  |  SaaS FP&A dashboard

Reads the metric VIEWS from the DuckDB database and writes each one to a CSV
in data/processed/ for Tableau to pick up.

This is usually the ONLY script you need to run after cloning the repo
(because data/saas.duckdb is committed and already contains all raw tables + views).

Two common paths:

A. Quick start (recommended for most people):
   Just run this script. It will create data/processed/ and export the CSVs
   that the Tableau workbook expects.

B. Full reproduction from original Kaggle data:
   1) src/download_data.py   -> raw CSVs into data/raw/
   2) src/load_data.py       -> load CSVs into (fresh) data/saas.duckdb
   3) sql/01..05 .sql        -> (re)create the views using a DuckDB client
   4) src/export_views.py    -> views -> data/processed/*.csv

NOTE: DuckDB is single-writer. This script opens the DB READ-ONLY so it won't
fight DBeaver for the file, but if DBeaver still holds a read-write lock you may
need to disconnect that connection in DBeaver before running this.
"""
from pathlib import Path
import duckdb

ROOT = Path(__file__).resolve().parents[1]
DB_PATH = ROOT / "data" / "saas.duckdb"
OUT_DIR = ROOT / "data" / "processed"

# view name  ->  output CSV filename (without extension)
VIEWS = {
    "v_stg_subscriptions":     "subscriptions_clean",   # cleaned fact table (optional detail)
    "v_mrr_monthly":           "mrr_monthly",
    "v_mrr_monthly_by_plan":   "mrr_monthly_by_plan",
    "v_logo_churn_monthly":    "logo_churn_monthly",
    "v_revenue_churn_monthly": "revenue_churn_monthly",
    "v_arpu_monthly":          "arpu_monthly",
    "v_ltv_summary":           "ltv_summary",
    "v_cohort_revenue":        "cohort_revenue",
    "v_mrr_movement":          "mrr_movement",
}


def main():
    if not DB_PATH.exists():
        raise FileNotFoundError(
            f"Database not found: {DB_PATH}\n"
            "Run src/load_data.py and create the SQL views first."
        )

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    con = duckdb.connect(str(DB_PATH), read_only=True)

    # which views actually exist in the DB right now
    existing = {
        row[0] for row in con.execute(
            "SELECT table_name FROM information_schema.tables WHERE table_type = 'VIEW'"
        ).fetchall()
    }

    exported, skipped = 0, 0
    for view, out_name in VIEWS.items():
        if view not in existing:
            print(f"  SKIP (not found): {view}  -- did you run all the SQL files?")
            skipped += 1
            continue

        out_path = OUT_DIR / f"{out_name}.csv"
        con.execute(
            f"COPY (SELECT * FROM {view}) TO '{out_path.as_posix()}' (HEADER, DELIMITER ',')"
        )
        n = con.execute(f"SELECT COUNT(*) FROM {view}").fetchone()[0]
        print(f"  exported {view:26} -> {out_path.name:28} ({n} rows)")
        exported += 1

    con.close()
    print(f"\nDone. {exported} file(s) written to {OUT_DIR}"
          + (f"  ({skipped} skipped)" if skipped else ""))


if __name__ == "__main__":
    main()