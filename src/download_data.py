"""Download the SaaS subscription dataset from Kaggle into data/raw/.

This is the first step of the full "from scratch" pipeline.
Requires a Kaggle account + API token (kaggle.json).
Creates the data/raw/ folder automatically if missing.
"""
from pathlib import Path
from kaggle.api.kaggle_api_extended import KaggleApi

DATASET = "rivalytics/saas-subscription-and-churn-analytics-dataset"
RAW_DIR = Path(__file__).resolve().parents[1] / "data" / "raw"

def main():
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    api = KaggleApi()
    api.authenticate()
    api.dataset_download_files(DATASET, path=str(RAW_DIR), unzip=True)

    # Rename the dataset's own README so it doesn't clash with the project README
    kaggle_readme = RAW_DIR / "README.md"
    if kaggle_readme.exists():
        kaggle_readme.rename(RAW_DIR / "DATASET_README.md")
        print("Renamed Kaggle README -> DATASET_README.md")

    print(f"Done. Files in: {RAW_DIR}")

if __name__ == "__main__":
    main()