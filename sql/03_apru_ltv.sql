-- ============================================================================
-- 03_arpu_ltv.sql  |  SaaS FP&A dashboard  |  engine: DuckDB
-- ----------------------------------------------------------------------------
-- DEPENDS ON 01_mrr_arr.sql and 02_churn.sql. Run those first.
--
-- Builds:
--   1) v_arpu_monthly  -- ARPU per account and per seat, by month
--   2) v_ltv_summary   -- single-row lifetime-value summary
--
-- DEFINITIONS / ASSUMPTIONS (state these in the interview):
--   * ARPU (per account) = MRR / active accounts.
--   * ARPU (per seat)    = MRR / total active seats. In this data per-seat ARPU
--     is ~constant (~$90), so account ARPU grows via SEAT EXPANSION, not price.
--   * LTV (simple model)        = ARPU / churn_rate  (= ARPU x avg lifetime).
--     Average customer lifetime (months) = 1 / monthly_logo_churn_rate.
--   * LTV (margin-adjusted)     = ARPU x gross_margin / churn_rate. LTV should
--     be measured on gross profit, not revenue. We have no cost data, so a
--     gross margin is ASSUMED (0.80, a typical SaaS figure) and flagged here.
--   * CAC IS NOT COMPUTABLE from this dataset (no marketing/sales spend), so
--     the LTV:CAC ratio cannot be derived. In a real environment CAC comes from
--     the marketing system. Benchmarks to know: healthy LTV:CAC >= 3:1, and CAC
--     payback < 12 months.
--   * avg_monthly_arpu averages across all months (early months are tiny, so it
--     sits well below the latest month). latest_monthly_arpu is also exposed;
--     which one feeds LTV is a judgment call -- documented, not hidden.
-- ============================================================================


-- 1) ARPU BY MONTH ----------------------------------------------------------
CREATE OR REPLACE VIEW v_arpu_monthly AS
WITH spine AS (
    SELECT
        CAST(range AS DATE)                                            AS month_start,
        (CAST(range AS DATE) + INTERVAL 1 MONTH - INTERVAL 1 DAY)::DATE AS month_end
    FROM range(TIMESTAMP '2023-01-01', TIMESTAMP '2025-01-01', INTERVAL 1 MONTH)
),
seats AS (   -- active paying seats per month (per-seat ARPU denominator)
    SELECT s.month_start, SUM(sub.seats) AS total_seats
    FROM spine s
    JOIN v_stg_subscriptions sub
      ON sub.start_date <= s.month_end
     AND (sub.end_date IS NULL OR sub.end_date >= s.month_start)
     AND sub.is_paying
    GROUP BY s.month_start
)
SELECT
    m.month_start,
    m.mrr,
    m.active_accounts,
    ROUND(m.mrr / NULLIF(m.active_accounts, 0), 2)  AS arpu,           -- per account
    ROUND(m.mrr / NULLIF(seats.total_seats, 0), 2)  AS arpu_per_seat   -- per seat
FROM v_mrr_monthly m
LEFT JOIN seats USING (month_start)
ORDER BY m.month_start;


-- 2) LTV SUMMARY (single row) -----------------------------------------------
CREATE OR REPLACE VIEW v_ltv_summary AS
WITH params AS (
    SELECT 0.80 AS assumed_gross_margin   -- <-- adjust if you prefer another margin
),
arpu_avg AS (
    SELECT AVG(arpu) AS avg_arpu
    FROM v_arpu_monthly
    WHERE arpu IS NOT NULL
),
arpu_latest AS (
    SELECT arpu FROM v_arpu_monthly ORDER BY month_start DESC LIMIT 1
),
churn_avg AS (
    SELECT AVG(logo_churn_rate) AS avg_monthly_churn
    FROM v_logo_churn_monthly
    WHERE logo_churn_rate IS NOT NULL
)
SELECT
    ROUND(a.avg_arpu, 2)                                              AS avg_monthly_arpu,
    l.arpu                                                           AS latest_monthly_arpu,
    ROUND(c.avg_monthly_churn, 4)                                    AS avg_monthly_logo_churn,
    ROUND(1 / NULLIF(c.avg_monthly_churn, 0), 1)                     AS implied_lifetime_months,
    ROUND(a.avg_arpu / NULLIF(c.avg_monthly_churn, 0), 2)            AS ltv_gross,
    p.assumed_gross_margin,
    ROUND(a.avg_arpu * p.assumed_gross_margin
          / NULLIF(c.avg_monthly_churn, 0), 2)                       AS ltv_margin_adjusted
FROM arpu_avg a, arpu_latest l, churn_avg c, params p;


-- Quick checks:
--   SELECT * FROM v_arpu_monthly ORDER BY month_start;
--   SELECT * FROM v_ltv_summary;