# Financial Fraud Analysis

SQL Server + Python analysis of **10,000 synthetic card transactions** to find out where fraud concentrates, which signals actually separate fraud from legitimate spend, and how far simple rules get before a model is needed.

> All figures below come from `1.sql_codes/2.Fraud_Analysis.sql`, run against the CSV loaded into SQL Server. The data is synthetic, so no real customer data is used.

---

## Headline numbers

| Metric | Value |
|---|---|
| Transactions | **10,000** across 1,000 users |
| Fraudulent transactions | **500** (5.0% of volume) |
| Fraud value | **828,789**, or **46.5%** of all value |
| Average ticket: fraud vs legit | **1,657.58** vs **100.28** (16.5x) |
| Users hit by fraud | **392** (39%), of which **90** had 2+ fraud transactions |

## Key findings

1. **Fraud is 5% of volume but nearly half of value.** Fraud tickets average 16x a legitimate one.
2. **Three simple rules catch 87.6% of fraud with zero false positives:** night-time (00:00-05:59), country = NG, amount > 300.
3. **Micro-payments (≤ 25) are a card-testing signal:** 16.2% fraud rate, 3x the average. They're too noisy to block, but they're a good trigger for step-up checks.
4. **Transaction type and merchant category tell you almost nothing.** Every segment sits within 0.6 pts of the 5% average.
5. **⚠ The risk scores leak the label.** `device_risk_score` and `ip_risk_score` separate the classes perfectly, so any model trained on them will score ~100% and be useless in production.

---

## Visuals

### 1. Time of day: night-time is 100% fraud

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/01_fraud_by_hour_dark.png">
  <img alt="Bar chart of fraud rate by hour: hours 00-05 are 100% fraud, all other hours are 2-4%" src="images/01_fraud_by_hour.png">
</picture>

- All 193 transactions between 00:00 and 05:59 are fraud. Hour 04 alone has 117.
- Daytime and evening fraud rate is a steady 2-4%, below the 5% average.

### 2. Amount: two fraud patterns, small tests and big cash-outs

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/02_fraud_by_amount_dark.png">
  <img alt="Bar chart of fraud rate by amount band: 0-25 at 16.2%, 25-300 near 0%, every band above 300 at 100%" src="images/02_fraud_by_amount.png">
</picture>

- Legitimate spend tops out at ~277. **Every one of the 349 transactions above 300 is fraud**, and they make up 99% of fraud value.
- The 0-25 band has a 16.2% fraud rate (134 of 828), which looks like card-testing before a large hit.

### 3. Country: NG is entirely fraudulent

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/03_fraud_by_country_dark.png">
  <img alt="Horizontal bar chart of fraud rate by country: NG 100%, US 4.7%, UK 4.3%, TR 3.9%, FR 3.7%, DE 3.6%" src="images/03_fraud_by_country.png">
</picture>

- NG has 100 transactions and all 100 are fraud. The other five markets sit at 3.6-4.7%.
- In real data, a 100% rate on a small segment would be a sampling red flag. Here it's a simulated pattern.

### 4. Risk scores: perfect separation (a data-quality warning)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/04_risk_score_separation_dark.png">
  <img alt="Scatter of device vs IP risk score: legitimate transactions all below 0.30, fraud all above 0.70, nothing in between" src="images/04_risk_score_separation.png">
</picture>

- Legitimate: both scores < 0.30. Fraud: both scores ≥ 0.70. **No transaction falls in between.**
- Real risk scores overlap. This pattern means the scores were generated *from* the label. **Exclude them when you benchmark models**, or every model will look perfect.

### 5. Transaction type and merchant category: weak signals

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/05_fraud_by_segment_dark.png">
  <img alt="Two bar charts: fraud rate by transaction type (4.5-5.5%) and by merchant category (4.5-5.5%), all close to the 5% average" src="images/05_fraud_by_segment.png">
</picture>

- ATM (5.5%) and Clothing (5.5%) are highest, POS and Food (4.5%) lowest. The spread is too narrow to act on alone.

---

## Rule-based baseline (risk scores excluded)

Before any model, check how far plain rules get. *Precision* is the share of flagged transactions that are fraud. *Recall* is the share of all fraud that gets caught.

| Rule | Flagged | Fraud caught | Precision | Recall |
|---|---:|---:|---:|---:|
| A. Night (00:00-05:59) | 193 | 193 | 100.0% | 38.6% |
| B. Country = NG | 100 | 100 | 100.0% | 20.0% |
| C. Amount > 300 | 349 | 349 | 100.0% | 69.8% |
| D. Amount ≤ 25 | 828 | 134 | 16.2% | 26.8% |
| **A or B or C** | **438** | **438** | **100.0%** | **87.6%** |
| A or B or C or D | 1,189 | 495 | 41.6% | 99.0% |

**Recommendation:**
- **Block** on A, B or C.
- **Send D to step-up authentication** (OTP or 3DS) rather than declining, because 84% of micro-payments are genuine.
- The 5 fraud cases left uncaught are only separable by the leaky risk scores.

## Analyst caveats

- **Synthetic data:** the patterns are cleaner than anything in production. Treat the thresholds as illustrations, not policy.
- **Claims the data can't back up:** the dataset description mentions *rapid multiple transactions* and *newly created accounts*, but there are no timestamp or account-age fields. Those patterns can't be verified or tested here.
- **Class imbalance:** fraud is 5% of rows. Use precision, recall or PR-AUC rather than accuracy, since a model that predicts "never fraud" is already 95% accurate.

---

## Data dictionary

| Column | Type (SQL) | Description |
|---|---|---|
| `transaction_id` | `INT` (PK) | Unique transaction identifier |
| `user_id` | `INT` | User performing the transaction (1,000 users) |
| `amount` | `DECIMAL(12,2)` | Transaction amount, local currency |
| `transaction_type` | `VARCHAR(10)` | POS, Online, ATM, QR |
| `merchant_category` | `VARCHAR(20)` | Clothing, Electronics, Food, Grocery, Travel |
| `country` | `CHAR(2)` | DE, FR, NG, TR, UK, US |
| `hour` | `TINYINT` | Hour of transaction, 0-23 |
| `device_risk_score` | `DECIMAL(7,6)` | Device risk indicator, 0-1 |
| `ip_risk_score` | `DECIMAL(7,6)` | IP risk indicator, 0-1 |
| `is_fraud` | `BIT` | 1 = fraud, 0 = legitimate |

## Project structure

```
Financial_Fraud_Analysis/
├── 1.sql_codes/
│   ├── 1.Created_Db.sql        # create DB, load CSV, type & validate
│   └── 2.Fraud_Analysis.sql    # analysis view + 8 EDA queries
├── 2.viewship_report/
│   └── synthetic_fraud_dataset.csv
├── scripts/
│   └── generate_charts.py      # builds the README charts (light + dark)
├── images/                     # generated charts
└── requirements.txt
```

## How to run

**SQL Server (2017+)**

1. Open `1.sql_codes/1.Created_Db.sql` and set `@csv_path` to the full path of the CSV. The SQL Server service account needs read access to that folder.
2. Run it. The last result set should show **10,000 rows, 500 fraud, 1,000 users**.
3. Run `1.sql_codes/2.Fraud_Analysis.sql`.

**Charts (Python 3.10+)**

```bash
pip install -r requirements.txt
python scripts/generate_charts.py
```
