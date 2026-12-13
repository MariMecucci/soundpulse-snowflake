-- Silver event processing, initial SQL prototype (not an incremental model yet).
-- Run after all ten reference checks pass. Stop at any error or failed check.
USE ROLE SYSADMIN;
USE WAREHOUSE SOUNDPULSE_WH;

-- 1. Extract nested JSON and safely type the source fields.
-- The generator contract uses UTC ISO timestamps with literal Z and whole seconds.
-- NTZ represents UTC wall-clock time here, independent of the session time zone.
CREATE OR REPLACE VIEW SOUNDPULSE_DB.SILVER.PARSED_EVENTS AS
SELECT
    NULLIF(TRIM(payload:event_id::STRING), '') AS event_id,
    NULLIF(TRIM(payload:listener_id::STRING), '') AS listener_id,
    NULLIF(TRIM(payload:track_id::STRING), '') AS track_id,
    CASE WHEN REGEXP_LIKE(payload:event_ts::STRING,
             '[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z')
         THEN TRY_TO_TIMESTAMP_NTZ(payload:event_ts::STRING,
             'YYYY-MM-DD"T"HH24:MI:SS"Z"')
    END AS event_ts_utc,
    CASE WHEN REGEXP_LIKE(payload:played_ms::STRING, '-?[0-9]+')
         THEN TRY_TO_NUMBER(payload:played_ms::STRING)
    END AS played_ms,
    UPPER(NULLIF(TRIM(payload:context.market_code::STRING), '')) AS market_code,
    NULLIF(TRIM(payload:context.device::STRING), '') AS device,
    batch_id, source_file, source_row_number, loaded_at, payload
FROM SOUNDPULSE_DB.RAW.LISTENING_EVENTS;

-- 2. Validate business rules and resolve the subscription as of UTC playback date.
-- One raw row is identified by (batch_id, source_file, source_row_number).
-- The reference quality gate is a prerequisite (unique track and listener keys).
CREATE OR REPLACE VIEW SOUNDPULSE_DB.SILVER.CLASSIFIED_EVENTS AS
WITH subscription_matches AS (
    SELECT e.batch_id, e.source_file, e.source_row_number,
           COUNT(s.listener_id) AS subscription_match_count,
           MAX(s.plan) AS subscription_plan
    FROM SOUNDPULSE_DB.SILVER.PARSED_EVENTS e
    LEFT JOIN SOUNDPULSE_DB.SILVER.STG_SUBSCRIPTIONS s
      ON e.listener_id = s.listener_id
     AND e.event_ts_utc::DATE >= s.valid_from
     AND (s.valid_to IS NULL OR e.event_ts_utc::DATE < s.valid_to)
    GROUP BY e.batch_id, e.source_file, e.source_row_number
),
checked AS (
    SELECT e.*, t.artist_id, t.release_id, t.genre, t.duration_ms,
           m.subscription_match_count,
           CASE WHEN m.subscription_match_count = 1 THEN m.subscription_plan END AS subscription_plan,
           CASE
               WHEN e.event_id IS NULL OR e.event_id = 'null' THEN 'MISSING_EVENT_ID'
               WHEN e.event_ts_utc IS NULL THEN 'INVALID_TIMESTAMP'
               WHEN t.track_id IS NULL THEN 'UNKNOWN_TRACK'
               WHEN l.listener_id IS NULL THEN 'UNKNOWN_LISTENER'
               WHEN e.played_ms IS NULL OR e.played_ms < 0 OR e.played_ms > t.duration_ms THEN 'INVALID_DURATION'
               WHEN e.market_code IS NULL OR e.market_code NOT IN ('BR','KR','US','GB','JP','FR','DE','MX','CA','AU') THEN 'INVALID_MARKET'
               WHEN e.device IS NULL OR e.device NOT IN ('mobile','desktop','tablet','smart_speaker') THEN 'INVALID_DEVICE'
               WHEN e.event_ts_utc::DATE < l.signup_date THEN 'BEFORE_SIGNUP'
               WHEN m.subscription_match_count = 0 THEN 'MISSING_SUBSCRIPTION'
               WHEN m.subscription_match_count > 1 THEN 'AMBIGUOUS_SUBSCRIPTION'
           END AS rejection_reason
    FROM SOUNDPULSE_DB.SILVER.PARSED_EVENTS e
    LEFT JOIN SOUNDPULSE_DB.SILVER.STG_TRACKS t ON e.track_id = t.track_id
    LEFT JOIN SOUNDPULSE_DB.SILVER.STG_LISTENERS l ON e.listener_id = l.listener_id
    JOIN subscription_matches m ON e.batch_id = m.batch_id
      AND e.source_file = m.source_file AND e.source_row_number = m.source_row_number
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (
        PARTITION BY event_id
        ORDER BY IFF(rejection_reason IS NULL, 0, 1),
                 loaded_at, batch_id, source_file, source_row_number
    ) AS event_rank
    FROM checked
)
SELECT *,
       CASE WHEN rejection_reason IS NOT NULL THEN 'REJECTED'
            WHEN event_rank > 1 THEN 'DUPLICATE'
            ELSE 'ACCEPTED' END AS event_status
FROM ranked;

-- 3. Accepted events retain lineage, temporal subscription, and metric flags.
CREATE OR REPLACE VIEW SOUNDPULSE_DB.SILVER.STG_LISTENING_EVENTS AS
SELECT event_id, listener_id, track_id, event_ts_utc,
       event_ts_utc::DATE AS date_day, played_ms, market_code, device,
       artist_id, release_id, genre, duration_ms, subscription_plan,
       played_ms >= 30000 AS is_qualified_stream,
       played_ms < 30000 AS is_early_skip,
       played_ms * 10 >= duration_ms * 9 AS is_completed,
       batch_id, source_file, source_row_number, loaded_at
FROM SOUNDPULSE_DB.SILVER.CLASSIFIED_EVENTS
WHERE event_status = 'ACCEPTED';

-- 4. Logical quarantine and duplicate evidence; no raw rows are deleted.
CREATE OR REPLACE VIEW SOUNDPULSE_DB.SILVER.REJECTED_EVENTS AS
SELECT * FROM SOUNDPULSE_DB.SILVER.CLASSIFIED_EVENTS
WHERE event_status = 'REJECTED';

CREATE OR REPLACE VIEW SOUNDPULSE_DB.SILVER.DUPLICATE_EVENTS AS
SELECT * FROM SOUNDPULSE_DB.SILVER.CLASSIFIED_EVENTS
WHERE event_status = 'DUPLICATE';

-- 5. Baseline quality gate. Run before loading any fixture.
-- Expect 50,000 accepted, no rejected or duplicate events, no fan-out.
WITH checks AS (
    SELECT 'RAW_ROWS' AS test_name, 50000 AS expected, COUNT(*) AS actual
    FROM SOUNDPULSE_DB.RAW.LISTENING_EVENTS
    UNION ALL SELECT 'RAW_LINEAGE_KEYS', 50000, COUNT(*) FROM (
        SELECT batch_id, source_file, source_row_number
        FROM SOUNDPULSE_DB.RAW.LISTENING_EVENTS GROUP BY 1,2,3
    )
    UNION ALL SELECT 'CLASSIFIED_ROWS', 50000, COUNT(*)
    FROM SOUNDPULSE_DB.SILVER.CLASSIFIED_EVENTS
    UNION ALL SELECT 'ACCEPTED_EVENTS', 50000, COUNT(*)
    FROM SOUNDPULSE_DB.SILVER.STG_LISTENING_EVENTS
    UNION ALL SELECT 'UNIQUE_ACCEPTED_IDS', 50000, COUNT(DISTINCT event_id)
    FROM SOUNDPULSE_DB.SILVER.STG_LISTENING_EVENTS
    UNION ALL SELECT 'REJECTED_EVENTS', 0, COUNT(*)
    FROM SOUNDPULSE_DB.SILVER.REJECTED_EVENTS
    UNION ALL SELECT 'DUPLICATE_EVENTS', 0, COUNT(*)
    FROM SOUNDPULSE_DB.SILVER.DUPLICATE_EVENTS
    UNION ALL SELECT 'SUBSCRIPTION_MATCH_VIOLATIONS', 0, COUNT(*)
    FROM SOUNDPULSE_DB.SILVER.CLASSIFIED_EVENTS
    WHERE subscription_match_count <> 1
    UNION ALL SELECT 'METRIC_FLAG_VIOLATIONS', 0, COUNT(*)
    FROM SOUNDPULSE_DB.SILVER.STG_LISTENING_EVENTS
    WHERE is_qualified_stream IS NULL OR is_early_skip IS NULL OR is_completed IS NULL
       OR is_qualified_stream = is_early_skip
)
SELECT *, IFF(expected = actual, 'PASS', 'FAIL') AS status
FROM checks ORDER BY test_name;

-- 6. Sample accepted records.
SELECT event_id, date_day, genre, market_code, subscription_plan,
       played_ms, is_qualified_stream, is_early_skip, is_completed
FROM SOUNDPULSE_DB.SILVER.STG_LISTENING_EVENTS
ORDER BY event_id LIMIT 10;

-- These views recompute over RAW; they are not materialized incremental processing.
-- Baseline checks do not prove handling of bad records, replay, or late arrivals.
-- Fixture ingestion, adversarial checks, and incremental implementation follow.
