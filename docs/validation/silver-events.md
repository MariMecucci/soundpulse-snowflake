# Silver baseline event processing — observed validation

Date: 2026-12-13. Evidence: repository owner's Snowsight result screenshots (not independent execution).
The sample query returned ten accepted, enriched playback events. The baseline gate in sql/06_silver_events.sql returned 9/9 PASS: ACCEPTED_EVENTS, CLASSIFIED_ROWS, RAW_LINEAGE_KEYS, RAW_ROWS and UNIQUE_ACCEPTED_IDS each 50,000; DUPLICATE_EVENTS, METRIC_FLAG_VIOLATIONS, REJECTED_EVENTS and SUBSCRIPTION_MATCH_VIOLATIONS each zero. Observed query duration 1.0 s, not a benchmark.

The baseline preserved all event IDs and exactly one subscription match per event. Invalid/duplicate/late fixtures were not loaded; incremental processing and dbt remain unverified. Gold is a conventional-view SQL prototype until its own tests are executed. External connector authentication remains pending.
