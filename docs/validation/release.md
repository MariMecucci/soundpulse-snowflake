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

## Recorded Snowsight observations

The following evidence comes from earlier interactive runs. The original worksheets for steps 08–14 still need to be exported and reviewed. [Read-only checks](../../sql/verify_snowsight.sql) assume those objects exist. Run each section separately under its intended role.

- The protected analyst view returned 120 groups totaling 2,000 listeners. The engineer's token map query was denied. A simulated Korean analyst saw 196 records after the access change was rolled back. Check each regional role with secondary roles off. Require the expected nonzero population, no foreign markets and no exposed identifiers.
- The CDC processing task reported success. One audit row showed six source and six target rows, with zero pending, duplicate or mismatched records. This covers the small CDC test dataset only.
- A query sample included a 6.198-second SELECT scanning 17.56 MiB with zero overload queue time. Some rows reported 41 scans against 36 partitions. Avoid interpreting that ratio as a pruning percentage. Review individual table scan operators before recommending clustering.

## Performance and credit review

Run [14_performance_cost_review.sql](../../sql/14_performance_cost_review.sql) privately with access to account usage. It groups successful SELECTs by query family and reports warehouse credits separately for seven complete UTC days. Recent telemetry can lag. Empty output is inconclusive.

Prioritize cumulative elapsed time and compare p95, queue time and scanned bytes on equivalent workloads. For a candidate rewrite, keep inputs, cache policy and warehouse size fixed, alternate versions and verify identical outputs first. Compare repeated runs. No credit savings or dollar estimate has been measured.

References: [Snowflake query history](https://docs.snowflake.com/en/sql-reference/account-usage/query_history) and [warehouse metering](https://docs.snowflake.com/en/sql-reference/account-usage/warehouse_metering_history).
