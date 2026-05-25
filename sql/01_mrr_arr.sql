-- ============================================================================
-- 01_mrr_arr.sql  |  SaaS FP&A dashboard  |  engine: DuckDB
-- ----------------------------------------------------------------------------
-- Builds the foundation of the dashboard:
--   1) v_stg_subscriptions   -- cleaned subscription table (typed + flagged)
--   2) v_mrr_monthly         -- total MRR / ARR per month
--   3) v_mrr_monthly_by_plan -- MRR per month split by plan tier
--
-- DEFINITIONS / ASSUMPTIONS (state these in the interview):
--   * mrr_amount is ALREADY normalized monthly recurring revenue for every
--     subscription, regardless of billing_frequency (arr_amount = mrr_amount*12).
--     So ARR is simply MRR * 12; no annual->monthly conversion is needed.
--   * A subscription is "active in month M" if it overlaps the month:
--         start_date <= last day of M  AND  (end_date IS NULL OR end_date >= first day of M)
--     end_date IS NULL means the subscription is still active.
--   * "Paying" excludes trials (mrr_amount = 0, is_trial = TRUE).
--   * Total company MRR in a month = SUM of mrr_amount over all paying
--     subscriptions active that month. An account can hold several concurrent
--     subscriptions; each is treated as a distinct recurring revenue stream.
--   * The month spine runs 2023-01 .. 2024-12, derived from the data's
--     start_date range. Adjust the range() bounds if the data changes.
-- ============================================================================


-- 1) STAGING ----------------------------------------------------------------
CREATE OR REPLACE VIEW v_stg_subscriptions AS
SELECT
    subscription_id,
    account_id,
    plan_tier,
    billing_frequency,
    seats,
    CAST(start_date AS DATE)        AS start_date,
    CAST(end_date   AS DATE)        AS end_date,
    mrr_amount,
    arr_amount,
    is_trial,
    churn_flag,
    (end_date IS NULL)              AS is_active,   -- still live today
    (mrr_amount > 0)                AS is_paying    -- excludes trials
FROM ravenstack_subscriptions;


-- 2) TOTAL MRR / ARR BY MONTH -----------------------------------------------
CREATE OR REPLACE VIEW v_mrr_monthly AS
WITH spine AS (
    SELECT
        CAST(range AS DATE)                                            AS month_start,
        (CAST(range AS DATE) + INTERVAL 1 MONTH - INTERVAL 1 DAY)::DATE AS month_end
    FROM range(TIMESTAMP '2023-01-01', TIMESTAMP '2025-01-01', INTERVAL 1 MONTH)
)
SELECT
    s.month_start,
    COUNT(DISTINCT sub.subscription_id)  AS active_subscriptions,
    COUNT(DISTINCT sub.account_id)       AS active_accounts,
    SUM(sub.mrr_amount)                  AS mrr,
    SUM(sub.mrr_amount) * 12             AS arr
FROM spine s
LEFT JOIN v_stg_subscriptions sub
       ON sub.start_date <= s.month_end
      AND (sub.end_date IS NULL OR sub.end_date >= s.month_start)
      AND sub.is_paying
GROUP BY s.month_start
ORDER BY s.month_start;


-- 3) MRR BY MONTH, SPLIT BY PLAN TIER ---------------------------------------
--    (feeds a stacked-area chart in Tableau)
CREATE OR REPLACE VIEW v_mrr_monthly_by_plan AS
WITH spine AS (
    SELECT
        CAST(range AS DATE)                                            AS month_start,
        (CAST(range AS DATE) + INTERVAL 1 MONTH - INTERVAL 1 DAY)::DATE AS month_end
    FROM range(TIMESTAMP '2023-01-01', TIMESTAMP '2025-01-01', INTERVAL 1 MONTH)
)
SELECT
    s.month_start,
    sub.plan_tier,
    COUNT(DISTINCT sub.subscription_id)  AS active_subscriptions,
    SUM(sub.mrr_amount)                  AS mrr
FROM spine s
JOIN v_stg_subscriptions sub
       ON sub.start_date <= s.month_end
      AND (sub.end_date IS NULL OR sub.end_date >= s.month_start)
      AND sub.is_paying
GROUP BY s.month_start, sub.plan_tier
ORDER BY s.month_start, sub.plan_tier;


-- Quick checks (run these to eyeball results):
--   SELECT * FROM v_mrr_monthly ORDER BY month_start;
--   SELECT * FROM v_mrr_monthly_by_plan WHERE month_start = DATE '2024-12-01';