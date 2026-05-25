"""Load all raw CSVs into a DuckDB database file and print each table's schema."""
from pathlib import Path
import duckdb

ROOT = Path(__file__).resolve().parents[1]
RAW_DIR = ROOT / "data" / "raw"
DB_PATH = ROOT / "data" / "saas.duckdb"

def main():
    csvs = sorted(RAW_DIR.glob("*.csv"))
    if not csvs:
        print(f"No CSVs found in {RAW_DIR}")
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