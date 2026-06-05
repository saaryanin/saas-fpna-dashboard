"""Load all raw CSVs into a DuckDB database file and print each table's schema.

This is step 2 of the full pipeline (after download_data.py).
Creates data/saas.duckdb (overwriting if it already exists).
"""
from pathlib import Path
import duckdb

ROOT = Path(__file__).resolve().parents[1]
RAW_DIR = ROOT / "data" / "raw"
DB_PATH = ROOT / "data" / "saas.duckdb"

def main():
    # Ensure the data/ directory exists (duckdb.connect will NOT create parent dirs)
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)

    csvs = sorted(RAW_DIR.glob("*.csv"))
    if not csvs:
        print(f"No CSVs found in {RAW_DIR}")
        print("Run src/download_data.py first to populate data/raw/ with the Kaggle dataset.")
        return

    con = duckdb.connect(str(DB_PATH))
    for csv in csvs:
        table = csv.stem.lower().replace(" ", "_").replace("-", "_")
        con.execute(
            f"CREATE OR REPLACE TABLE {table} AS "
            f"SELECT * FROM read_csv_auto('{csv.as_posix()}', header=true)"
        )
        print(f"\n=== {table} ({csv.name}) ===")
        for name, dtype, *_ in con.execute(f"DESCRIBE {table}").fetchall():
            print(f"  {name:30} {dtype}")
        n = con.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
        print(f"  -> {n} rows")
    con.close()
    print(f"\nDatabase written to: {DB_PATH}")

if __name__ == "__main__":
    main()