-- 09 | Inspect the optional Snowsight incremental model. Skip if it is absent.
-- The repository dbt fact is a full view. Compare both after refreshing the same batch.

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT event_id) AS unique_events,
    COUNT(*) - COUNT(DISTINCT event_id) AS duplicate_or_null_ids,
    SUM(played_ms) AS total_listening_ms
FROM SOUNDPULSE_DB.DBT_DEV.FCT_PLAYBACK_INCREMENTAL;

SELECT
    query_id,
    query_type,
    execution_status,
    start_time
FROM TABLE(
    SOUNDPULSE_DB.INFORMATION_SCHEMA.QUERY_HISTORY_BY_WAREHOUSE(
        WAREHOUSE_NAME => 'SOUNDPULSE_WH',
        RESULT_LIMIT => 1000,
        INCLUDE_CLIENT_GENERATED_STATEMENT => TRUE
    )
)
WHERE query_type = 'MERGE'
  AND query_text ILIKE '%FCT_PLAYBACK_INCREMENTAL%'
ORDER BY start_time DESC
LIMIT 5;

SELECT
    query_id,
    query_type,
    execution_status,
    rows_inserted,
    rows_updated,
    rows_deleted,
    start_time
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE warehouse_name = 'SOUNDPULSE_WH'
  AND query_type = 'MERGE'
  AND query_text ILIKE '%FCT_PLAYBACK_INCREMENTAL%'
  AND start_time >= DATEADD(day, -1, CURRENT_TIMESTAMP())
ORDER BY start_time DESC
LIMIT 5;

-- Compare both directions. Check the unique ID count above for multiplicity.
WITH full_fact AS (
    SELECT event_id, played_ms FROM SOUNDPULSE_DB.DBT_DEV.FCT_PLAYBACK
), incremental_fact AS (
    SELECT event_id, played_ms FROM SOUNDPULSE_DB.DBT_DEV.FCT_PLAYBACK_INCREMENTAL
)
SELECT COUNT(*) AS missing_or_changed_rows
FROM full_fact f FULL OUTER JOIN incremental_fact i ON f.event_id = i.event_id
WHERE f.event_id IS NULL OR i.event_id IS NULL OR f.played_ms IS DISTINCT FROM i.played_ms;
