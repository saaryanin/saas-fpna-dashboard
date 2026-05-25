-- ============================================================================
-- 04_cohort_retention.sql  |  SaaS FP&A dashboard  |  engine: DuckDB
-- ----------------------------------------------------------------------------
-- DEPENDS ON 01_mrr_arr.sql (uses v_stg_subscriptions) + the raw accounts table.
--
-- Builds:
--   1) v_cohort_revenue  -- net revenue retention by signup cohort (dollar-based)
--
-- WHY DOLLAR-BASED, NOT LOGO RETENTION (important interview point):
--   A logo-retention cohort (% of accounts still active) is FLAT ~100% in this
--   data: no account ever drops to zero active subscriptions before the data
--   ends -- accounts only accumulate subscriptions. So the meaningful retention
--   story is REVENUE, not logo count. (The churn_events / churn_flag labels do
--   not correspond to accounts actually going inactive in the activity data --
--   another reason logo churn here is unreliable; see 02_churn.sql notes.)
--
-- DEFINITIONS / ASSUMPTIONS (state these in the interview):
--   * Cohort = the calendar month an account SIGNED UP (accounts.signup_date).
--   * months_since_signup = whole months between cohort month and the calendar
--     month being measured.
--   * cohort_mrr = total MRR from that cohort's accounts in that calendar month
--     (paying subscriptions active in the month; same active rule as 01).
--   * BASELINE handling: signup does not equal first paid month (only ~40% of
--     accounts pay in their signup month; the rest ramp in over later months).
--     So the baseline is each cohort's MRR at the EARLIEST offset where its MRR
--     is positive -- this avoids dividing by a $0 signup month.
--   * net_rev_retention_index = cohort_mrr / baseline_mrr.
--       1.0  = flat,  > 1.0 = net expansion,  < 1.0 = net contraction.
--   * MAGNITUDE CAVEAT: this synthetic data models expansion very aggressively
--     (each account spawns many subscriptions over time), so the index reaches
--     far above real-world NRR (~100-130% annually). The SHAPE is correct; the
--     magnitude is a data artifact.
--   * active_accounts is included so you can SEE logo count stay ~flat while
--     dollars expand -- the visual proof of why dollar retention is the story.
-- ============================================================================

CREATE OR REPLACE VIEW v_cohort_revenue AS
WITH spine AS (
    SELECT
        CAST(range AS DATE)                                            AS month_start,
        (CAST(range AS DATE) + INTERVAL 1 MONTH - INTERVAL 1 DAY)::DATE AS month_end
    FROM range(TIMESTAMP '2023-01-01', TIMESTAMP '2025-01-01', INTERVAL 1 MONTH)
),
acct_cohort AS (
    SELECT
        account_id,
        date_trunc('month', CAST(signup_date AS DATE))::DATE AS cohort_month
    FROM ravenstack_accounts
),
cohort_size AS (
    SELECT cohort_month, COUNT(*) AS cohort_size
    FROM acct_cohort
    GROUP BY 1
),
cohort_month_mrr AS (
    SELECT
        c.cohort_month,
        date_diff('month', c.cohort_month, s.month_start) AS months_since_signup,
        COUNT(DISTINCT sub.account_id)                    AS active_accounts,
        SUM(sub.mrr_amount)                               AS cohort_mrr
    FROM acct_cohort c
    JOIN spine s
      ON s.month_start >= c.cohort_month
    LEFT JOIN v_stg_subscriptions sub
      ON sub.account_id = c.account_id
     AND sub.start_date <= s.month_end
     AND (sub.end_date IS NULL OR sub.end_date >= s.month_start)
     AND sub.is_paying
    GROUP BY 1, 2
),
base AS (   -- each cohort's MRR at the earliest offset where MRR > 0
    SELECT cohort_month, cohort_mrr AS base_mrr
    FROM (
        SELECT
            cohort_month, cohort_mrr,
            ROW_NUMBER() OVER (
                PARTITION BY cohort_month
                ORDER BY CASE WHEN cohort_mrr > 0 THEN 0 ELSE 1 END, months_since_signup
            ) AS rn
        FROM cohort_month_mrr
    )
    WHERE rn = 1
)
SELECT
    m.cohort_month,
    m.months_since_signup,
    cs.cohort_size,
    m.active_accounts,
    m.cohort_mrr,
    ROUND(m.cohort_mrr * 1.0 / NULLIF(b.base_mrr, 0), 3) AS net_rev_retention_index
FROM cohort_month_mrr m
JOIN cohort_size cs USING (cohort_month)
JOIN base        b  USING (cohort_month)
ORDER BY m.cohort_month, m.months_since_signup;


-- Quick checks:
--   SELECT * FROM v_cohort_revenue ORDER BY cohort_month, months_since_signup;
--   -- pivot months_since_signup across columns in Tableau for the cohort heatmap