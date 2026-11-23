/* =============================================================================
   Financial Fraud Analysis | 1. Create database, load & validate data
   -----------------------------------------------------------------------------
   Target   : SQL Server 2017+  (BULK INSERT ... FORMAT = 'CSV')
   Source   : 2.viewship_report/synthetic_fraud_dataset.csv  (10,000 rows)
   Re-run   : safe - tables are dropped and rebuilt on every run.

   Approach : CSV  ->  stg_synthetic_fraud_dataset (raw text)
                   ->  synthetic_fraud_dataset     (typed, constrained)

   Why a staging table? 9 risk-score values are written in scientific notation
   (e.g. 4.2158543915205016e-05). A direct load into DECIMAL fails on those
   rows, which is why the original table stored every number as NVARCHAR.
   Here they are parsed via FLOAT and stored as proper numeric types.
   ========================================================================== */

-- 1. Database ------------------------------------------------------------------
IF DB_ID(N'Financial_Fraud') IS NULL
    CREATE DATABASE Financial_Fraud;
GO

USE Financial_Fraud;   -- without this the tables land in master
GO

-- 2. Staging table: raw text, mirrors the CSV 1:1 ------------------------------
DROP TABLE IF EXISTS dbo.stg_synthetic_fraud_dataset;

CREATE TABLE dbo.stg_synthetic_fraud_dataset (
    transaction_id    NVARCHAR(50),
    user_id           NVARCHAR(50),
    amount            NVARCHAR(50),
    transaction_type  NVARCHAR(50),
    merchant_category NVARCHAR(50),
    country           NVARCHAR(50),
    [hour]            NVARCHAR(50),
    device_risk_score NVARCHAR(50),
    ip_risk_score     NVARCHAR(50),
    is_fraud          NVARCHAR(50)
);
GO

-- 3. Load the CSV --------------------------------------------------------------
--    >>> EDIT @csv_path: full path to the CSV as seen by the SQL Server service.
--        The service account needs read access to that folder.
DECLARE @csv_path NVARCHAR(400) =
    N'C:\Users\<you>\Desktop\Financial_Fraud_Analysis\2.viewship_report\synthetic_fraud_dataset.csv';

DECLARE @sql NVARCHAR(MAX) = N'
BULK INSERT dbo.stg_synthetic_fraud_dataset
FROM ''' + REPLACE(@csv_path, N'''', N'''''') + N'''
WITH (FORMAT = ''CSV'', FIRSTROW = 2, FIELDTERMINATOR = '','',
      ROWTERMINATOR = ''0x0a'', TABLOCK);';

EXEC sys.sp_executesql @sql;
GO

-- 4. Final typed table ---------------------------------------------------------
DROP TABLE IF EXISTS dbo.synthetic_fraud_dataset;

CREATE TABLE dbo.synthetic_fraud_dataset (
    transaction_id    INT           NOT NULL CONSTRAINT PK_synthetic_fraud_dataset PRIMARY KEY,
    user_id           INT           NOT NULL,
    amount            DECIMAL(12,2) NOT NULL CONSTRAINT CK_sfd_amount   CHECK (amount >= 0),
    transaction_type  VARCHAR(10)   NOT NULL CONSTRAINT CK_sfd_txn_type CHECK (transaction_type IN ('POS','Online','ATM','QR')),
    merchant_category VARCHAR(20)   NOT NULL,
    country           CHAR(2)       NOT NULL,
    [hour]            TINYINT       NOT NULL CONSTRAINT CK_sfd_hour     CHECK ([hour] BETWEEN 0 AND 23),
    device_risk_score DECIMAL(7,6)  NOT NULL CONSTRAINT CK_sfd_dev_risk CHECK (device_risk_score BETWEEN 0 AND 1),
    ip_risk_score     DECIMAL(7,6)  NOT NULL CONSTRAINT CK_sfd_ip_risk  CHECK (ip_risk_score     BETWEEN 0 AND 1),
    is_fraud          BIT           NOT NULL
);
GO

-- 5. Data-quality gate + typed insert (same batch, so THROW blocks the insert) -
DECLARE @bad_rows INT = (
    SELECT COUNT(*)
    FROM dbo.stg_synthetic_fraud_dataset
    WHERE TRY_CAST(transaction_id AS INT)       IS NULL
       OR TRY_CAST(user_id        AS INT)       IS NULL
       OR TRY_CAST(amount         AS FLOAT)     IS NULL
       OR TRY_CAST([hour]         AS TINYINT)   IS NULL
       OR TRY_CAST(device_risk_score AS FLOAT)  IS NULL
       OR TRY_CAST(ip_risk_score     AS FLOAT)  IS NULL
       OR TRY_CAST(REPLACE(is_fraud, CHAR(13), '') AS BIT) IS NULL   -- CHAR(13): CRLF checkouts
);

IF @bad_rows > 0
    THROW 50001, 'Staging table has rows that cannot be converted - inspect dbo.stg_synthetic_fraud_dataset.', 1;

INSERT INTO dbo.synthetic_fraud_dataset (
    transaction_id, user_id, amount, transaction_type, merchant_category,
    country, [hour], device_risk_score, ip_risk_score, is_fraud
)
SELECT
    CAST(transaction_id AS INT),
    CAST(user_id        AS INT),
    CAST(CAST(amount            AS FLOAT) AS DECIMAL(12,2)),
    LTRIM(RTRIM(transaction_type)),
    LTRIM(RTRIM(merchant_category)),
    LTRIM(RTRIM(country)),
    CAST([hour] AS TINYINT),
    CAST(CAST(device_risk_score AS FLOAT) AS DECIMAL(7,6)),   -- FLOAT first: handles 1.2e-05
    CAST(CAST(ip_risk_score     AS FLOAT) AS DECIMAL(7,6)),
    CAST(REPLACE(is_fraud, CHAR(13), '') AS BIT)
FROM dbo.stg_synthetic_fraud_dataset;
GO

-- 6. Reconciliation: expect 10,000 rows | 500 fraud | 1,000 users --------------
SELECT
    (SELECT COUNT(*) FROM dbo.stg_synthetic_fraud_dataset) AS staged_rows,
    COUNT(*)                                               AS loaded_rows,
    SUM(CAST(is_fraud AS INT))                             AS fraud_rows,
    COUNT(DISTINCT user_id)                                AS users,
    MIN(amount)                                            AS min_amount,
    MAX(amount)                                            AS max_amount
FROM dbo.synthetic_fraud_dataset;
GO

-- 7. Tidy up -------------------------------------------------------------------
DROP TABLE IF EXISTS dbo.stg_synthetic_fraud_dataset;
GO
