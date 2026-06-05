# SaaS FP&A Dashboard

A personal project I built to sharpen my SQL and Tableau skills. I took a real-world SaaS subscription dataset from Kaggle, modeled the data in DuckDB using SQL views that mirror how FP&A teams track SaaS metrics (MRR, churn, ARPU, LTV, cohort retention, MRR movement), and connected Tableau to the exported CSVs to build the dashboards below.

## Dashboards

| Name | Link | Details |
|------|------|---------|
| ARPU: account value rising, per-seat price flat | [View](https://public.tableau.com/app/profile/saar.yanin/viz/saas-fpna-dashboard/ARPUaccountvaluerisingper-seatpriceflat?publish=yes) | Monthly ARPU trend showing overall account value growing despite flat per-seat pricing — expansion revenue driven by seat growth |
| Gross Revenue Churn (Monthly) | [View](https://public.tableau.com/app/profile/saar.yanin/viz/saas-fpna-dashboard/GrossRevenueChurnMonthly?publish=yes) | Monthly gross revenue churn rate — the share of MRR lost from cancelled or downgraded subscriptions each month |
| MRR by Plan Tier | [View](https://public.tableau.com/app/profile/saar.yanin/viz/saas-fpna-dashboard/MRRbyPlanTier?publish=yes) | Monthly recurring revenue split by plan tier (Starter, Pro, Enterprise), showing how the revenue mix shifts over time |

## Project structure

```
saas-fpna-dashboard/
├── data/
│   ├── raw/            # Kaggle CSVs — gitignored, created by download_data.py
│   ├── processed/      # Tableau-ready CSVs — gitignored, created by export_views.py
│   └── saas.duckdb     # DuckDB database — committed (contains all tables + views)
├── sql/
│   ├── 01_mrr_arr.sql
│   ├── 02_churn.sql
│   ├── 03_apru_ltv.sql
│   ├── 04_cohort_retention.sql
│   └── 05_mrr_movement.sql
├── src/
│   ├── download_data.py  # Step 1 — download dataset from Kaggle
│   ├── load_data.py      # Step 2 — load CSVs into DuckDB
│   └── export_views.py   # Step 3 — export SQL views to CSV
└── requirements.txt
```

## Prerequisites

- Python 3.9+
- A [Kaggle account](https://www.kaggle.com) with an API token (`kaggle.json`)
- A DuckDB client for running SQL files — [DuckDB CLI](https://duckdb.org/docs/installation) or [DBeaver](https://dbeaver.io)

## Setup

### 1. Clone the repo

```bash
git clone https://github.com/saaryanin/saas-fpna-dashboard.git
cd saas-fpna-dashboard
```

### 2. Create and activate a virtual environment

**Windows**
```powershell
python -m venv venv
venv\Scripts\activate
```

**macOS / Linux**
```bash
python -m venv venv
source venv/bin/activate
```

### 3. Install dependencies

```bash
pip install -r requirements.txt
```

### 4. Set up your Kaggle API token

1. Go to [kaggle.com](https://www.kaggle.com) → Account → API → **Create New Token**
2. Move the downloaded `kaggle.json` to your Kaggle config directory:
   - **Windows**: `C:\Users\<YourUser>\.kaggle\kaggle.json`
   - **macOS / Linux**: `~/.kaggle/kaggle.json` then `chmod 600 ~/.kaggle/kaggle.json`

### 5. Download the dataset

```bash
python src/download_data.py
```

Downloads the [RavenStack SaaS subscription & churn analytics](https://www.kaggle.com/datasets/rivalytics/saas-subscription-and-churn-analytics-dataset) dataset from Kaggle. Creates `data/raw/` automatically and places the CSVs there.

### 6. Load raw CSVs into DuckDB

```bash
python src/load_data.py
```

Reads every CSV in `data/raw/` and loads them as tables into `data/saas.duckdb`. Prints each table's schema and row count so you can verify the data loaded correctly.

### 7. Run the SQL views

Open `data/saas.duckdb` in your DuckDB client and run the SQL files in order. Each file builds on the views created by the previous one.

| File | What it builds |
|------|----------------|
| `sql/01_mrr_arr.sql` | Staging view, monthly MRR/ARR, MRR split by plan tier |
| `sql/02_churn.sql` | Logo churn rate, gross revenue churn rate |
| `sql/03_apru_ltv.sql` | ARPU per month, LTV summary |
| `sql/04_cohort_retention.sql` | Cohort revenue retention matrix |
| `sql/05_mrr_movement.sql` | MRR movement (new, expansion, contraction, churned) |

**DuckDB CLI — run all files in one go:**

```bash
duckdb data/saas.duckdb < sql/01_mrr_arr.sql
duckdb data/saas.duckdb < sql/02_churn.sql
duckdb data/saas.duckdb < sql/03_apru_ltv.sql
duckdb data/saas.duckdb < sql/04_cohort_retention.sql
duckdb data/saas.duckdb < sql/05_mrr_movement.sql
```

**DBeaver**: open the file in the SQL editor, make sure you are connected to `data/saas.duckdb`, and execute. Disconnect from the database in DBeaver before running the next step, as DuckDB only allows one read-write connection at a time.

### 8. Export views to CSV

```bash
python src/export_views.py
```

Reads the nine metric views from the database and writes them as CSVs to `data/processed/`. The directory is created automatically if it does not exist. These CSVs are what Tableau connects to.

---

## Quick start (skip steps 5–7)

`data/saas.duckdb` is committed to the repo and already contains all raw tables and SQL views. If you just want to regenerate the Tableau CSVs without re-downloading the Kaggle data, you can jump straight to step 8 after completing steps 1–3.

---

## Why the data folders are not in the repo

`data/raw/` and `data/processed/` are excluded by `.gitignore` — raw Kaggle files and generated CSVs do not belong in source control. The scripts create both directories automatically on first run, so there is nothing to set up manually.
