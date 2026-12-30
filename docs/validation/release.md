# Verification record

## Reproducible offline run

Python 3.12, seed 42. Eight unit tests passed. The dbt project parsed with dbt-core 1.10.15 and dbt-snowflake 1.10.2. SQLGlot parsed 18 model files and four singular test files. The CI workflow defines these checks. Inspect the Actions run for remote status.

[Offline reconciliation](../../src/check_warehouse.py) uses DuckDB adapters for typed inputs and SQLGlot translation for the classifier, dimensions, fact, marts and singular checks. It compares all 120 month × playback market × genre totals against the [report generator](../../src/build_demo.py). The baseline has 25,228 completed plays and 6,841,651,290 ms of listening.

| Cumulative input | Received | Unique accepted | Rejected | Duplicate |
| --- | ---: | ---: | ---: | ---: |
| Baseline | 50,000 | 50,000 | 0 | 0 |
| Add 10 late events, 5 invalid rows and 1 duplicate | 50,016 | 50,010 | 5 | 1 |
| Replay the same fixtures under a new batch ID | 50,032 | 50,010 | 10 | 12 |

Each row balances. The second fixture load adds no accepted IDs. This is a full recomputation. Native Snowflake parsing, incremental MERGE, policy enforcement and scheduler behavior require separate live checks.

## Private Snowflake run

Use a private local dbt profile named `soundpulse` with an approved authenticator, a development role, a small warehouse, database `SOUNDPULSE_DB` and a **fresh writable sandbox schema**. Keep profiles outside Git. The source declarations read the existing RAW schema. Verify the RAW batch before building.

```bash
dbt debug --project-dir soundpulse_dbt
dbt build --project-dir soundpulse_dbt
```

The full build includes a baseline-only 50,000-event test. After fixtures, use `dbt run --project-dir soundpulse_dbt` followed by `dbt test --project-dir soundpulse_dbt --select assert_mart_totals`. Compare accepted IDs and rejection reasons separately. Do not reload a shared RAW environment just to meet a baseline count.

## Final platform counts in Snowflake

On December 30, 2026, the [final validation query](../../sql/15_final_validation.sql) returned the following counts in the existing Snowsight environment after the first fixture load.

| Check | Expected | Observed |
| --- | ---: | ---: |
| RAW playback rows | 50,016 | 50,016 |
| Accepted playback rows | 50,010 | 50,010 |
| Distinct accepted event IDs | 50,010 | 50,010 |
| Listener dimension rows | 2,000 | 2,000 |
| Artist dimension rows | 30 | 30 |
| Pending rows in the test CDC stream | 0 | 0 |

All six counts matched. Equal fact and distinct ID counts rule out duplicate and null event IDs in this snapshot. The six-row gap agrees with the fixture design. The counts alone cannot distinguish rejected rows from duplicate rows. The test stream is separate from the playback fact. This check covers the existing DBT_DEV objects and does not establish a fresh deployment of this branch.

## Worksheet review

The scripts are independent lab sections. Use an isolated account and inspect each section before running. Never execute the folder as one migration.

- Step 09 assumes a separate incremental fact from the live lab. The repository builds the full fact as a view. Compare both only after processing the same snapshot.
- Step 10 requires the classified events view. Its aggregation was translated to DuckDB and tested with five synthetic batches. Clean input was healthy, 6% rejection and 3% duplication produced warnings, 11% rejection was critical and a missing classification batch failed reconciliation.
- Steps 11 and 12 create roles and grant privileges. Review existing grants and future grants first. Negative checks and regional grants are commented out. Before enabling regional access, verify active masking on LISTENER_ID and row filtering on HOME_MARKET. Test each role separately with secondary roles disabled. The full mask is nine asterisks.
- Step 13 creates streams, tables, tasks and a monitoring view. Use an empty automation sandbox. The fixtures include an update and a delete. The account-level task grant and manual task runs are commented out. Check task history after each manual run. The audit compares IDs, listeners and playback durations.
- Step 14 includes seven-day query history, optional operator inspection and a 30-day metering report. Use a role authorized to inspect the relevant history.

## Recorded Snowsight observations

The following evidence comes from earlier interactive runs. [Step 08](../../sql/08_dbt_setup.sql) creates the dbt development schema. The original cleanup statements are preserved as comments. Steps 09–14 have been adapted from the Snowsight exports. The SQL in this branch has not been rerun against a fresh Snowflake account. [Read-only checks](../../sql/verify_snowsight.sql) assume those objects exist. Run each section separately under its intended role.

- The protected analyst view returned 120 groups totaling 2,000 listeners. The engineer's token map query was denied. A simulated Korean analyst saw 196 records after the access change was rolled back. Check each regional role with secondary roles off. Require the expected nonzero population, no foreign markets and no exposed identifiers.
- The CDC processing task reported success. One audit row showed six source and six target rows, with zero pending, duplicate or mismatched records. This covers the small CDC test dataset only.
- A query sample included a 6.198-second SELECT scanning 17.56 MiB with zero overload queue time. Some rows reported 41 scans against 36 partitions. Avoid interpreting that ratio as a pruning percentage. Review individual table scan operators before recommending clustering.

## Performance and credit review

### Observed warehouse usage

The December 30, 2026 Snowsight snapshot returned five dates for `SOUNDPULSE_WH` over a rolling 30-day window. Dates use the session time zone. The last date was still in progress.

| Date | Compute credits | Cloud services credits | Total credits |
| --- | ---: | ---: | ---: |
| 2026-12-12 | 0.1489 | 0.0016 | 0.1505 |
| 2026-12-13 | 0.4699 | 0.0132 | 0.4830 |
| 2026-12-14 | 0.3240 | 0.0264 | 0.3504 |
| 2026-12-29 | 1.0118 | 0.0332 | 1.0450 |
| 2026-12-30 | 0.4343 | 0.0047 | 0.4390 |

The displayed daily totals sum to **2.4679 metered credits** before billing adjustments. Each column was rounded independently to four decimals. This snapshot covers warehouse usage only. Account balance, billed cost and savings cannot be inferred from it.

```sql
SELECT DATE(start_time) AS usage_date, warehouse_name,
       ROUND(SUM(credits_used_compute), 4) AS compute_credits,
       ROUND(SUM(credits_used_cloud_services), 4) AS cloud_services_credits,
       ROUND(SUM(credits_used), 4) AS total_credits
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
WHERE warehouse_name = 'SOUNDPULSE_WH'
  AND start_time >= DATEADD(DAY, -30, CURRENT_TIMESTAMP())
GROUP BY 1, 2 ORDER BY 1 DESC;
```

### Repeatable weekly review

Run [14_performance_cost_review.sql](../../sql/14_performance_cost_review.sql) privately with access to account usage. It groups successful SELECTs by query family and reports warehouse credits separately for seven complete UTC days. Recent telemetry can lag. Empty output is inconclusive.

Prioritize cumulative elapsed time and compare p95, queue time and scanned bytes on equivalent workloads. For a candidate rewrite, keep inputs, cache policy and warehouse size fixed, alternate versions and verify identical outputs first. Compare repeated runs. No credit savings or dollar estimate has been measured.

References: [Snowflake query history](https://docs.snowflake.com/en/sql-reference/account-usage/query_history) and [warehouse metering](https://docs.snowflake.com/en/sql-reference/account-usage/warehouse_metering_history).
