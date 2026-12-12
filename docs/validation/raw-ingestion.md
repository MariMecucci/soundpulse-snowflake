# RAW baseline ingestion — observed validation

Date: 2026-12-12. Evidence: repository owner's Snowsight result screenshots, not an independently executed session.

The six synthetic files were uploaded in the browser to RAW.INGESTION_STAGE/baseline/. JSONL and CSV loads were performed with COPY INTO using the monitored SOUNDPULSE_WH and SYSADMIN role. A sample of five JSON records was queried successfully.

The consolidated SQL report returned PASS for all seven checks: ARTISTS 30, LISTENERS 2,000, LISTENING_EVENTS 50,000, RELEASES 60, SUBSCRIPTIONS 2,400, TRACKS 300, UNIQUE_SOURCE_ROWS 50,000. The first six counts total 54,790 records; the seventh is not an additional source. A separate observed query returned 50,000 event IDs, 50,000 distinct IDs, and zero missing IDs.

The consolidated report took 633 ms in the observed session; this is not a benchmark. See [reconciliation script](../../sql/04b_raw_validation.sql).

Troubleshooting: password authentication from Codespaces failed (390100). The user was provisioned with Google login and no Snowflake password, and login name differed from internal user name. We switched to browser stage uploads without changing identity security. The external connector is not validated. A COPY INTO attempt before creating the target table failed; creating the tables first resolved the dependency issue.

Only the baseline has been loaded. Duplicate, invalid and late-event fixtures, Silver/Gold, dbt and external connector remain pending. No private identity details or credentials are recorded here.
