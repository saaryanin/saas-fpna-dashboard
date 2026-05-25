-- ============================================================================
-- 02_churn.sql  |  SaaS FP&A dashboard  |  engine: DuckDB
-- ----------------------------------------------------------------------------
-- DEPENDS ON 01_mrr_arr.sql (uses v_stg_subscriptions and v_mrr_monthly).
-- Run 01 first.
--
-- Builds:
--   1) v_logo_churn_monthly     -- customer (account) churn + retention by month
--   2) v_revenue_churn_monthly  -- gross MRR churn + revenue retention by month
--
-- DEFINITIONS / ASSUMPTIONS (state these in the interview):
--   * LOGO CHURN is anchored on the churn_events table (its richest source:
--     has dates, reasons, reactivation flags). Reactivations (is_reactivation
--     = TRUE) are EXCLUDED from the churn count.
--       logo_churn_rate(M) = churned_accounts(M) / active_accounts(M-1)
--     Denominator = active accounts in the PRIOR month (from v_mrr_monthly).
--   * REVENUE (MRR) CHURN is anchored on subscriptions that ended in the month.
--     In this data end_date IS NOT NULL aligns 1:1 with churn_flag = TRUE, so
--     a non-null end_date is a reliable churn signal.
--       gross_rev_churn_rate(M) = churned_mrr(M) / starting_mrr(M-1)
--   * This is GROSS churn (lost only). Expansion/contraction -> 05_mrr_movement.
--   * KNOWN LIMITATION: the churn_events population (logo numerator) and the
--     active-subscription population (denominator) do not perfectly overlap in
--     this synthetic data, so monthly logo-churn rates read high. Documented,
--     not silently "corrected".
--   * First month has no prior period, so rates are NULL there (NULLIF guard
--     avoids divide-by-zero).
-- ============================================================================


-- 1) LOGO (CUSTOMER) CHURN ---------------------------------------------------
CREATE OR REPLACE VIEW v_logo_churn_monthly AS
WITH spine AS (
    SELECT CAST(range AS DATE) AS month_start
    FROM range(TIMESTAMP '2023-01-01', TIMESTAMP '2025-01-01', INTERVAL 1 MONTH)
),
churned AS (
    SELECT
        date_trunc('month', CAST(churn_date AS DATE))::DATE AS month_start,
        COUNT(DISTINCT account_id)                          AS churned_accounts
    FROM ravenstack_churn_events
    WHERE is_reactivation = FALSE
    GROUP BY 1
)
SELECT
    s.month_start,
    LAG(m.active_accounts) OVER (ORDER BY s.month_start)        AS active_accounts_start,
    COALESCE(c.churned_accounts, 0)                             AS churned_accounts,
    ROUND(COALESCE(c.churned_accounts, 0)
          / NULLIF(LAG(m.active_accounts) OVER (ORDER BY s.month_start), 0), 4)
                                                                AS logo_churn_rate,
    ROUND(1 - COALESCE(c.churned_accounts, 0)
          / NULLIF(LAG(m.active_accounts) OVER (ORDER BY s.month_start), 0), 4)
                                                                AS logo_retention_rate
FROM spine s
LEFT JOIN v_mrr_monthly m USING (month_start)
LEFT JOIN churned       c USING (month_start)
ORDER BY s.month_start;


-- 2) REVENUE (MRR) CHURN -----------------------------------------------------
CREATE OR REPLACE VIEW v_revenue_churn_monthly AS
WITH spine AS (
    SELECT CAST(range AS DATE) AS month_start
    FROM range(TIMESTAMP '2023-01-01', TIMESTAMP '2025-01-01', INTERVAL 1 MONTH)
),
lost AS (
    SELECT
        date_trunc('month', end_date)::DATE AS month_start,
        SUM(mrr_amount)                     AS churned_mrr
    FROM v_stg_subscriptions
    WHERE end_date IS NOT NULL AND is_paying
    GROUP BY 1
)
SELECT
    s.month_start,
    LAG(m.mrr) OVER (ORDER BY s.month_start)                    AS starting_mrr,
    COALESCE(l.churned_mrr, 0)                                  AS churned_mrr,
    ROUND(COALESCE(l.churned_mrr, 0)
          / NULLIF(LAG(m.mrr) OVER (ORDER BY s.month_start), 0), 4)
                                                                AS gross_rev_churn_rate,
    ROUND(1 - COALESCE(l.churned_mrr, 0)
          / NULLIF(LAG(m.mrr) OVER (ORDER BY s.month_start), 0), 4)
                                                                AS gross_rev_retention_rate
FROM spine s
LEFT JOIN v_mrr_monthly m USING (month_start)
LEFT JOIN lost          l USING (month_start)
ORDER BY s.month_start;


-- Quick checks:
--   SELECT * FROM v_logo_churn_monthly    ORDER BY month_start;
--   SELECT * FROM v_revenue_churn_monthly ORDER BY month_start;