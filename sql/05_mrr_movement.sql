-- ============================================================================
-- 05_mrr_movement.sql  |  SaaS FP&A dashboard  |  engine: DuckDB
-- ----------------------------------------------------------------------------
-- DEPENDS ON 01_mrr_arr.sql (uses v_stg_subscriptions). Run 01 first.
--
-- Builds:
--   1) v_mrr_movement  -- the MRR "bridge"/waterfall + monthly NRR and GRR
--
-- WHAT THIS DOES
--   For every account it compares MRR this month vs last month and sorts the
--   change into four buckets, then aggregates company-wide per month:
--     * new_mrr         : account had $0 last month, > $0 this month
--                         (brand-new or reactivated paying customers)
--     * expansion_mrr   : paying last month AND this month, and MRR went UP
--                         (the positive delta only)
--     * contraction_mrr : paying last month AND this month, and MRR went DOWN
--                         (the positive size of the drop)
--     * churned_mrr     : paying last month, $0 this month (lost the whole amount)
--
-- THE ACCOUNTING IDENTITY (verified to balance exactly):
--     ending_mrr = starting_mrr + new + expansion - contraction - churned
--
-- RETENTION METRICS (state these clearly in the interview):
--   * GRR (Gross Revenue Retention) = (starting - contraction - churned) / starting
--       Counts ONLY losses. Excludes new AND expansion. Cannot exceed 100%.
--       "Of the revenue we had, how much did we keep before any upsell?"
--   * NRR (Net Revenue Retention)   = (starting + expansion - contraction - churned) / starting
--       Includes expansion, still EXCLUDES new customers. CAN exceed 100%.
--       "Did our existing customer base grow or shrink on its own?"
--       NRR > 100% means existing customers more than replace what churns --
--       the most-watched health metric in SaaS.
--
-- NOTES / CAVEATS
--   * These are MONTHLY (period-over-period) figures -- the bridge is inherently
--     monthly. Companies usually HEADLINE an ANNUAL NRR (a customer base's MRR
--     now vs 12 months ago). To annualize here you'd compare month M to M-12.
--   * In this data churned_mrr is ~0 in later months (accounts never fully go
--     inactive -- see 02/04 notes), so GRR sits near 100% and NRR runs well
--     above it on expansion alone. Internally consistent with the cohort view.
--   * MAGNITUDE CAVEAT: synthetic expansion is aggressive, so monthly NRR reads
--     high (~110-150%). The decomposition and formulas are standard; the size
--     is a data artifact.
--   * First month has no prior period -> starting_mrr = 0 -> NRR/GRR are NULL.
-- ============================================================================

CREATE OR REPLACE VIEW v_mrr_movement AS
WITH spine AS (
    SELECT
        CAST(range AS DATE)                                            AS month_start,
        (CAST(range AS DATE) + INTERVAL 1 MONTH - INTERVAL 1 DAY)::DATE AS month_end
    FROM range(TIMESTAMP '2023-01-01', TIMESTAMP '2025-01-01', INTERVAL 1 MONTH)
),
accts AS (
    SELECT DISTINCT account_id FROM v_stg_subscriptions WHERE is_paying
),
acct_month AS (   -- MRR per account per month (0 when not active)
    SELECT
        a.account_id,
        s.month_start,
        COALESCE(SUM(sub.mrr_amount), 0) AS mrr
    FROM accts a
    CROSS JOIN spine s
    LEFT JOIN v_stg_subscriptions sub
      ON sub.account_id = a.account_id
     AND sub.start_date <= s.month_end
     AND (sub.end_date IS NULL OR sub.end_date >= s.month_start)
     AND sub.is_paying
    GROUP BY a.account_id, s.month_start
),
acct_delta AS (   -- attach prior month's MRR per account
    SELECT
        account_id, month_start, mrr,
        LAG(mrr) OVER (PARTITION BY account_id ORDER BY month_start) AS prev_mrr
    FROM acct_month
),
classified AS (
    SELECT
        month_start,
        SUM(COALESCE(prev_mrr, 0))                                                         AS starting_mrr,
        SUM(mrr)                                                                           AS ending_mrr,
        SUM(CASE WHEN COALESCE(prev_mrr,0)=0 AND mrr>0           THEN mrr           ELSE 0 END) AS new_mrr,
        SUM(CASE WHEN prev_mrr>0 AND mrr>prev_mrr                THEN mrr-prev_mrr  ELSE 0 END) AS expansion_mrr,
        SUM(CASE WHEN prev_mrr>0 AND mrr<prev_mrr AND mrr>0      THEN prev_mrr-mrr  ELSE 0 END) AS contraction_mrr,
        SUM(CASE WHEN prev_mrr>0 AND mrr=0                       THEN prev_mrr      ELSE 0 END) AS churned_mrr
    FROM acct_delta
    GROUP BY month_start
)
SELECT
    month_start,
    starting_mrr,
    new_mrr,
    expansion_mrr,
    contraction_mrr,
    churned_mrr,
    ending_mrr,
    ROUND((starting_mrr - contraction_mrr - churned_mrr)
          / NULLIF(starting_mrr, 0), 4)                                  AS grr,
    ROUND((starting_mrr + expansion_mrr - contraction_mrr - churned_mrr)
          / NULLIF(starting_mrr, 0), 4)                                  AS nrr
FROM classified
ORDER BY month_start;


-- Quick checks:
--   SELECT * FROM v_mrr_movement ORDER BY month_start;
--   -- identity should hold every month:
--   SELECT month_start,
--          ending_mrr,
--          starting_mrr + new_mrr + expansion_mrr - contraction_mrr - churned_mrr AS rebuilt
--   FROM v_mrr_movement;