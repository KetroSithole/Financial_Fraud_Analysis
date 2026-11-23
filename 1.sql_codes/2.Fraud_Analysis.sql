/* =============================================================================
   Financial Fraud Analysis | 2. Exploratory fraud analysis
   -----------------------------------------------------------------------------
   Run after 1.Created_Db.sql. Every query is read-only except the view.
   ========================================================================== */

USE Financial_Fraud;
GO

/* -----------------------------------------------------------------------------
   0. Analysis view: one place for derived features, so every query below
      buckets the data the same way.
   -------------------------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_transactions AS
SELECT
    transaction_id,
    user_id,
    amount,
    transaction_type,
    merchant_category,
    country,
    [hour],
    device_risk_score,
    ip_risk_score,
    CAST(is_fraud AS INT) AS fraud_flag,

    CASE WHEN [hour] BETWEEN 0  AND 5  THEN '1. Night (00-05)'
         WHEN [hour] BETWEEN 6  AND 11 THEN '2. Morning (06-11)'
         WHEN [hour] BETWEEN 12 AND 17 THEN '3. Afternoon (12-17)'
         ELSE                               '4. Evening (18-23)'
    END AS time_of_day,

    CASE WHEN amount <=   25 THEN '1. 0-25'
         WHEN amount <=   50 THEN '2. 25-50'
         WHEN amount <=  100 THEN '3. 50-100'
         WHEN amount <=  200 THEN '4. 100-200'
         WHEN amount <=  300 THEN '5. 200-300'
         WHEN amount <= 1000 THEN '6. 300-1k'
         WHEN amount <= 5000 THEN '7. 1k-5k'
         ELSE                     '8. 5k+'
    END AS amount_band,

    CASE WHEN device_risk_score >= 0.70 OR ip_risk_score >= 0.70 THEN '3. High (>=0.70)'
         WHEN device_risk_score >= 0.30 OR ip_risk_score >= 0.30 THEN '2. Medium (0.30-0.70)'
         ELSE                                                         '1. Low (<0.30)'
    END AS risk_band
FROM dbo.synthetic_fraud_dataset;
GO

/* -----------------------------------------------------------------------------
   1. Headline KPIs
   -------------------------------------------------------------------------- */
SELECT
    COUNT(*)                                                         AS transactions,
    SUM(fraud_flag)                                                  AS fraud_transactions,
    CAST(100.0 * SUM(fraud_flag) / COUNT(*) AS DECIMAL(5,2))         AS fraud_rate_pct,
    SUM(amount)                                                      AS total_value,
    SUM(amount * fraud_flag)                                         AS fraud_value,
    CAST(100.0 * SUM(amount * fraud_flag) / SUM(amount) AS DECIMAL(5,2)) AS fraud_value_share_pct,
    CAST(AVG(CASE WHEN fraud_flag = 1 THEN amount END) AS DECIMAL(12,2)) AS avg_fraud_amount,
    CAST(AVG(CASE WHEN fraud_flag = 0 THEN amount END) AS DECIMAL(12,2)) AS avg_legit_amount,
    COUNT(DISTINCT user_id)                                          AS users,
    COUNT(DISTINCT CASE WHEN fraud_flag = 1 THEN user_id END)        AS users_with_fraud
FROM dbo.vw_transactions;

/* -----------------------------------------------------------------------------
   2. Fraud by time of day and by hour
   -------------------------------------------------------------------------- */
SELECT
    time_of_day,
    COUNT(*)                                                 AS transactions,
    SUM(fraud_flag)                                          AS fraud_transactions,
    CAST(100.0 * SUM(fraud_flag) / COUNT(*) AS DECIMAL(5,1)) AS fraud_rate_pct
FROM dbo.vw_transactions
GROUP BY time_of_day
ORDER BY time_of_day;

SELECT
    [hour],
    COUNT(*)                                                 AS transactions,
    SUM(fraud_flag)                                          AS fraud_transactions,
    CAST(100.0 * SUM(fraud_flag) / COUNT(*) AS DECIMAL(5,1)) AS fraud_rate_pct
FROM dbo.vw_transactions
GROUP BY [hour]
ORDER BY [hour];

/* -----------------------------------------------------------------------------
   3. Fraud by country
   -------------------------------------------------------------------------- */
SELECT
    country,
    COUNT(*)                                                 AS transactions,
    SUM(fraud_flag)                                          AS fraud_transactions,
    CAST(100.0 * SUM(fraud_flag) / COUNT(*) AS DECIMAL(5,1)) AS fraud_rate_pct,
    SUM(amount * fraud_flag)                                 AS fraud_value
FROM dbo.vw_transactions
GROUP BY country
ORDER BY fraud_rate_pct DESC;

/* -----------------------------------------------------------------------------
   4. Fraud by amount band
   -------------------------------------------------------------------------- */
SELECT
    amount_band,
    COUNT(*)                                                 AS transactions,
    SUM(fraud_flag)                                          AS fraud_transactions,
    CAST(100.0 * SUM(fraud_flag) / COUNT(*) AS DECIMAL(5,1)) AS fraud_rate_pct,
    SUM(amount * fraud_flag)                                 AS fraud_value
FROM dbo.vw_transactions
GROUP BY amount_band
ORDER BY amount_band;

/* -----------------------------------------------------------------------------
   5. Fraud by transaction type and merchant category
   -------------------------------------------------------------------------- */
SELECT
    transaction_type,
    COUNT(*)                                                 AS transactions,
    SUM(fraud_flag)                                          AS fraud_transactions,
    CAST(100.0 * SUM(fraud_flag) / COUNT(*) AS DECIMAL(5,1)) AS fraud_rate_pct
FROM dbo.vw_transactions
GROUP BY transaction_type
ORDER BY fraud_rate_pct DESC;

SELECT
    merchant_category,
    COUNT(*)                                                 AS transactions,
    SUM(fraud_flag)                                          AS fraud_transactions,
    CAST(100.0 * SUM(fraud_flag) / COUNT(*) AS DECIMAL(5,1)) AS fraud_rate_pct
FROM dbo.vw_transactions
GROUP BY merchant_category
ORDER BY fraud_rate_pct DESC;

/* -----------------------------------------------------------------------------
   6. Risk-score separation (target-leakage check)
      If the score ranges of the two classes do not overlap, the scores alone
      classify every transaction - flag this before any modelling.
   -------------------------------------------------------------------------- */
SELECT
    fraud_flag,
    COUNT(*)               AS transactions,
    MIN(device_risk_score) AS min_device_risk,
    MAX(device_risk_score) AS max_device_risk,
    MIN(ip_risk_score)     AS min_ip_risk,
    MAX(ip_risk_score)     AS max_ip_risk
FROM dbo.vw_transactions
GROUP BY fraud_flag;

SELECT
    risk_band,
    COUNT(*)                                                 AS transactions,
    SUM(fraud_flag)                                          AS fraud_transactions,
    CAST(100.0 * SUM(fraud_flag) / COUNT(*) AS DECIMAL(5,1)) AS fraud_rate_pct
FROM dbo.vw_transactions
GROUP BY risk_band
ORDER BY risk_band;

/* -----------------------------------------------------------------------------
   7. Repeat offenders: how concentrated is fraud across users?
   -------------------------------------------------------------------------- */
WITH per_user AS (
    SELECT user_id, SUM(fraud_flag) AS fraud_transactions
    FROM dbo.vw_transactions
    GROUP BY user_id
)
SELECT
    fraud_transactions AS fraud_txns_per_user,
    COUNT(*)           AS users
FROM per_user
GROUP BY fraud_transactions
ORDER BY fraud_transactions;

/* -----------------------------------------------------------------------------
   8. Rule-based baseline (no risk scores): precision & recall per rule
      precision = share of flagged transactions that are fraud
      recall    = share of all fraud that the rule catches
   -------------------------------------------------------------------------- */
WITH flags AS (
    SELECT
        fraud_flag,
        CASE WHEN [hour] BETWEEN 0 AND 5 THEN 1 ELSE 0 END AS r_night,
        CASE WHEN country = 'NG'         THEN 1 ELSE 0 END AS r_country,
        CASE WHEN amount > 300           THEN 1 ELSE 0 END AS r_high_amount,
        CASE WHEN amount <= 25           THEN 1 ELSE 0 END AS r_micro_amount
    FROM dbo.vw_transactions
),
rules AS (
    SELECT r.rule_name, r.flagged, f.fraud_flag
    FROM flags f
    CROSS APPLY (VALUES
        ('A. Night (00-05)',             r_night),
        ('B. Country = NG',              r_country),
        ('C. Amount > 300',              r_high_amount),
        ('D. Amount <= 25',              r_micro_amount),
        ('E. A or B or C',               CASE WHEN r_night + r_country + r_high_amount > 0 THEN 1 ELSE 0 END),
        ('F. A or B or C or D',          CASE WHEN r_night + r_country + r_high_amount + r_micro_amount > 0 THEN 1 ELSE 0 END)
    ) AS r(rule_name, flagged)
)
SELECT
    rule_name,
    SUM(flagged)                                                                  AS flagged_transactions,
    SUM(flagged * fraud_flag)                                                     AS fraud_caught,
    CAST(100.0 * SUM(flagged * fraud_flag) / NULLIF(SUM(flagged), 0) AS DECIMAL(5,1)) AS precision_pct,
    CAST(100.0 * SUM(flagged * fraud_flag) / SUM(fraud_flag)          AS DECIMAL(5,1)) AS recall_pct
FROM rules
GROUP BY rule_name
ORDER BY rule_name;
