-- Fresh sandbox only. Run sections once and stop on error. Fixture DML is not replay-safe.
-- The RAW stream and the synthetic task graph have independent offsets.
-- The MERGE assumes immutable, unique event IDs and one net change per key.

-- =====================================================
-- SOUNDΡULSE DATA PLATFORM
-- 13 - AUTOMATION AND ORCHESTRATION
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

USE DATABASE SOUNDPULSE_DB;

-- 13.1 - SOURCE TABLE ASSESSMENT

DESCRIBE TABLE SOUNDPULSE_DB.RAW.LISTENING_EVENTS;

SHOW TABLES LIKE 'LISTENING_EVENTS'
IN SCHEMA SOUNDPULSE_DB.RAW

->> SELECT
    "name",
    "rows",
    "owner",
    "change_tracking",
    "retention_time"
FROM $1;

SHOW STREAMS IN DATABASE SOUNDPULSE_DB;

SHOW TASKS IN DATABASE SOUNDPULSE_DB;

-- =====================================================
-- 13.2 - CHANGE DATA CAPTURE
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

USE DATABASE SOUNDPULSE_DB;

CREATE STREAM IF NOT EXISTS
    SOUNDPULSE_DB.RAW.STRM_LISTENING_EVENTS

ON TABLE SOUNDPULSE_DB.RAW.LISTENING_EVENTS

APPEND_ONLY = FALSE

SHOW_INITIAL_ROWS = FALSE

COMMENT = 'CDC stream for incremental listening event processing';

SHOW STREAMS IN SCHEMA SOUNDPULSE_DB.RAW

->> SELECT
    "name",
    "table_name",
    "type",
    "mode",
    "stale",
    "stale_after"
FROM $1;

SELECT
    SYSTEM$STREAM_HAS_DATA(
        'SOUNDPULSE_DB.RAW.STRM_LISTENING_EVENTS'
    ) AS has_pending_changes;

    SELECT
    COUNT(*) AS pending_records
FROM SOUNDPULSE_DB.RAW.STRM_LISTENING_EVENTS;

SHOW TABLES LIKE 'LISTENING_EVENTS'
IN SCHEMA SOUNDPULSE_DB.RAW

->> SELECT
    "name",
    "rows",
    "owner",
    "change_tracking",
    "retention_time"
FROM $1;

-- =====================================================
-- 13.3 - CONTROLLED CDC SIMULATION
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

CREATE SCHEMA IF NOT EXISTS
    SOUNDPULSE_DB.AUTOMATION;

CREATE TRANSIENT TABLE
    SOUNDPULSE_DB.AUTOMATION.CDC_TEST_EVENTS
(
    event_id VARCHAR,
    listener_id VARCHAR,
    playback_seconds NUMBER,
    event_timestamp TIMESTAMP_NTZ
);

INSERT INTO SOUNDPULSE_DB.AUTOMATION.CDC_TEST_EVENTS
VALUES
    ('EVT001', 'LST001', 120, CURRENT_TIMESTAMP()),
    ('EVT002', 'LST002', 180, CURRENT_TIMESTAMP()),
    ('EVT003', 'LST003', 240, CURRENT_TIMESTAMP());

CREATE STREAM
    SOUNDPULSE_DB.AUTOMATION.STRM_CDC_TEST_EVENTS

ON TABLE SOUNDPULSE_DB.AUTOMATION.CDC_TEST_EVENTS

APPEND_ONLY = FALSE

SHOW_INITIAL_ROWS = FALSE;

INSERT INTO SOUNDPULSE_DB.AUTOMATION.CDC_TEST_EVENTS
VALUES
    ('EVT004', 'LST004', 300, CURRENT_TIMESTAMP());

UPDATE SOUNDPULSE_DB.AUTOMATION.CDC_TEST_EVENTS
SET playback_seconds = 200
WHERE event_id = 'EVT002';

DELETE FROM SOUNDPULSE_DB.AUTOMATION.CDC_TEST_EVENTS
WHERE event_id = 'EVT003';

SELECT
    event_id,
    listener_id,
    playback_seconds,
    METADATA$ACTION AS change_action,
    METADATA$ISUPDATE AS is_update,
    METADATA$ROW_ID AS row_identifier

FROM SOUNDPULSE_DB.AUTOMATION.STRM_CDC_TEST_EVENTS

ORDER BY
    event_id,
    change_action;

    SELECT
    SYSTEM$STREAM_HAS_DATA(
        'SOUNDPULSE_DB.AUTOMATION.STRM_CDC_TEST_EVENTS'
    ) AS has_pending_changes;

    -- =====================================================
-- 13.4 - INCREMENTAL PROCESSING WITH MERGE
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

CREATE TRANSIENT TABLE
    SOUNDPULSE_DB.AUTOMATION.CDC_TARGET_EVENTS
(
    event_id VARCHAR NOT NULL,
    listener_id VARCHAR,
    playback_seconds NUMBER,
    updated_at TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
);

INSERT INTO SOUNDPULSE_DB.AUTOMATION.CDC_TARGET_EVENTS
(
    event_id,
    listener_id,
    playback_seconds
)
VALUES
    ('EVT001', 'LST001', 120),
    ('EVT002', 'LST002', 180),
    ('EVT003', 'LST003', 240);

SELECT *
FROM SOUNDPULSE_DB.AUTOMATION.CDC_TARGET_EVENTS
ORDER BY event_id;

BEGIN TRANSACTION;

MERGE INTO
    SOUNDPULSE_DB.AUTOMATION.CDC_TARGET_EVENTS AS target

USING (

    SELECT
        event_id,
        listener_id,
        playback_seconds,
        METADATA$ACTION AS change_action,
        METADATA$ISUPDATE AS is_update

    FROM SOUNDPULSE_DB.AUTOMATION.STRM_CDC_TEST_EVENTS

    WHERE NOT (
        METADATA$ACTION = 'DELETE'
        AND METADATA$ISUPDATE = TRUE
    )

) AS source

ON target.event_id = source.event_id

WHEN MATCHED
    AND source.change_action = 'DELETE'
THEN DELETE

WHEN MATCHED
    AND source.change_action = 'INSERT'
THEN UPDATE SET
    target.listener_id = source.listener_id,
    target.playback_seconds = source.playback_seconds,
    target.updated_at = CURRENT_TIMESTAMP()

WHEN NOT MATCHED
    AND source.change_action = 'INSERT'
THEN INSERT (
    event_id,
    listener_id,
    playback_seconds,
    updated_at
)

VALUES (
    source.event_id,
    source.listener_id,
    source.playback_seconds,
    CURRENT_TIMESTAMP()
);

SELECT
    event_id,
    listener_id,
    playback_seconds,
    updated_at

FROM SOUNDPULSE_DB.AUTOMATION.CDC_TARGET_EVENTS

ORDER BY event_id;

COMMIT;

SELECT
    SYSTEM$STREAM_HAS_DATA(
        'SOUNDPULSE_DB.AUTOMATION.STRM_CDC_TEST_EVENTS'
    ) AS has_pending_changes;

SELECT COUNT(*) AS pending_records
FROM SOUNDPULSE_DB.AUTOMATION.STRM_CDC_TEST_EVENTS;

-- 13.5 - An administrator must first verify EXECUTE TASK for the owner.

-- USE ROLE SECURITYADMIN;

-- GRANT EXECUTE TASK ON ACCOUNT
-- TO ROLE SYSADMIN;

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

USE DATABASE SOUNDPULSE_DB;

USE SCHEMA AUTOMATION;

-- 13.5.1 - Incremental CDC processing task

CREATE TASK IF NOT EXISTS
    SOUNDPULSE_DB.AUTOMATION.TSK_PROCESS_CDC_EVENTS

    WAREHOUSE = SOUNDPULSE_WH

    USER_TASK_TIMEOUT_MS = 300000

    COMMENT = 'Incremental CDC processing for listening events'

    WHEN SYSTEM$STREAM_HAS_DATA(
        'SOUNDPULSE_DB.AUTOMATION.STRM_CDC_TEST_EVENTS'
    )

AS

MERGE INTO
    SOUNDPULSE_DB.AUTOMATION.CDC_TARGET_EVENTS AS target

USING (

    SELECT
        event_id,
        listener_id,
        playback_seconds,
        METADATA$ACTION AS change_action

    FROM SOUNDPULSE_DB.AUTOMATION.STRM_CDC_TEST_EVENTS

    WHERE NOT (
        METADATA$ACTION = 'DELETE'
        AND METADATA$ISUPDATE = TRUE
    )

) AS source

ON target.event_id = source.event_id

WHEN MATCHED
    AND source.change_action = 'DELETE'
THEN DELETE

WHEN MATCHED
    AND source.change_action = 'INSERT'
THEN UPDATE SET
    target.listener_id = source.listener_id,
    target.playback_seconds = source.playback_seconds,
    target.updated_at = CURRENT_TIMESTAMP()

WHEN NOT MATCHED
    AND source.change_action = 'INSERT'
THEN INSERT (
    event_id,
    listener_id,
    playback_seconds,
    updated_at
)

VALUES (
    source.event_id,
    source.listener_id,
    source.playback_seconds,
    CURRENT_TIMESTAMP()
);

SHOW TASKS IN SCHEMA SOUNDPULSE_DB.AUTOMATION

->> SELECT
    "name",
    "owner",
    "warehouse",
    "state",
    "condition",
    "schedule"
FROM $1;

INSERT INTO SOUNDPULSE_DB.AUTOMATION.CDC_TEST_EVENTS
VALUES
    ('EVT005', 'LST005', 150, CURRENT_TIMESTAMP()),
    ('EVT006', 'LST006', 210, CURRENT_TIMESTAMP());

    SELECT

    (SELECT COUNT(*)
     FROM SOUNDPULSE_DB.AUTOMATION.CDC_TEST_EVENTS)
        AS source_records,

    (SELECT COUNT(*)
     FROM SOUNDPULSE_DB.AUTOMATION.CDC_TARGET_EVENTS)
        AS target_records,

    (SELECT COUNT(*)
     FROM SOUNDPULSE_DB.AUTOMATION.STRM_CDC_TEST_EVENTS)
        AS pending_records;

-- Optional manual execution. Wait for success before continuing to 13.7.

-- EXECUTE TASK
-- SOUNDPULSE_DB.AUTOMATION.TSK_PROCESS_CDC_EVENTS;

SELECT
    name,
    state,
    scheduled_time,
    query_start_time,
    completed_time,
    error_message

FROM TABLE(
    SOUNDPULSE_DB.INFORMATION_SCHEMA.TASK_HISTORY(
        TASK_NAME => 'TSK_PROCESS_CDC_EVENTS',
        RESULT_LIMIT => 10
    )
)

ORDER BY scheduled_time DESC;

-- =====================================================
-- 13.7 - TASK GRAPH AND DATA QUALITY
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

CREATE TABLE IF NOT EXISTS
    SOUNDPULSE_DB.AUTOMATION.CDC_AUDIT_LOG
(
    audit_id VARCHAR DEFAULT UUID_STRING(),
    execution_time TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP(),
    source_records NUMBER,
    target_records NUMBER,
    pending_records NUMBER,
    duplicate_records NUMBER,
    mismatched_records NUMBER,
    validation_status VARCHAR
);

-- 13.7.1 - Automated data quality validation

CREATE TASK IF NOT EXISTS
    SOUNDPULSE_DB.AUTOMATION.TSK_VALIDATE_CDC_EVENTS

    WAREHOUSE = SOUNDPULSE_WH

    AFTER SOUNDPULSE_DB.AUTOMATION.TSK_PROCESS_CDC_EVENTS

AS

INSERT INTO SOUNDPULSE_DB.AUTOMATION.CDC_AUDIT_LOG
(
    source_records,
    target_records,
    pending_records,
    duplicate_records,
    mismatched_records,
    validation_status
)

WITH metrics AS (

    SELECT

        (SELECT COUNT(*)
         FROM SOUNDPULSE_DB.AUTOMATION.CDC_TEST_EVENTS)
            AS source_records,

        (SELECT COUNT(*)
         FROM SOUNDPULSE_DB.AUTOMATION.CDC_TARGET_EVENTS)
            AS target_records,

        (SELECT COUNT(*)
         FROM SOUNDPULSE_DB.AUTOMATION.STRM_CDC_TEST_EVENTS)
            AS pending_records,

        (SELECT COUNT(*) - COUNT(DISTINCT event_id)
         FROM SOUNDPULSE_DB.AUTOMATION.CDC_TARGET_EVENTS)
            AS duplicate_records,

        (SELECT COUNT(*)
         FROM SOUNDPULSE_DB.AUTOMATION.CDC_TEST_EVENTS s

         FULL OUTER JOIN
         SOUNDPULSE_DB.AUTOMATION.CDC_TARGET_EVENTS t
         ON s.event_id = t.event_id

         WHERE s.event_id IS NULL
            OR t.event_id IS NULL
            OR s.listener_id IS DISTINCT FROM t.listener_id
            OR s.playback_seconds IS DISTINCT FROM t.playback_seconds
        ) AS mismatched_records
)

SELECT
    source_records,
    target_records,
    pending_records,
    duplicate_records,
    mismatched_records,

    CASE
        WHEN source_records = target_records
         AND pending_records = 0
         AND duplicate_records = 0
         AND mismatched_records = 0
        THEN 'PASS'
        ELSE 'FAIL'
    END AS validation_status

FROM metrics;

-- Optional graph test. Keep the root suspended and execute it once manually.
-- Wait for both tasks to finish before inspecting the audit log.

-- ALTER TASK
--     SOUNDPULSE_DB.AUTOMATION.TSK_VALIDATE_CDC_EVENTS
-- RESUME;

-- INSERT INTO SOUNDPULSE_DB.AUTOMATION.CDC_TEST_EVENTS
-- VALUES
--     ('EVT007', 'LST007', 270, CURRENT_TIMESTAMP());

--     EXECUTE TASK
-- SOUNDPULSE_DB.AUTOMATION.TSK_PROCESS_CDC_EVENTS;

SELECT *
FROM SOUNDPULSE_DB.AUTOMATION.CDC_AUDIT_LOG
ORDER BY execution_time DESC;

-- =====================================================
-- 13.8 - TASK MONITORING AND FAILURE DETECTION
-- =====================================================

SELECT
    graph_run_group_id,
    name AS task_name,
    state,
    scheduled_time,
    query_start_time,
    completed_time,

    DATEDIFF(
        'millisecond',
        query_start_time,
        completed_time
    ) AS execution_time_ms,

    error_code,
    error_message

FROM TABLE(
    SOUNDPULSE_DB.INFORMATION_SCHEMA.TASK_HISTORY(
        RESULT_LIMIT => 100
    )
)

WHERE database_name = 'SOUNDPULSE_DB'
AND schema_name = 'AUTOMATION'

ORDER BY scheduled_time DESC;

CREATE OR REPLACE VIEW
SOUNDPULSE_DB.AUTOMATION.VW_CDC_MONITORING COPY GRANTS
AS

SELECT
    audit_id,
    execution_time,
    source_records,
    target_records,
    pending_records,
    duplicate_records,
    mismatched_records,

    source_records - target_records
        AS reconciliation_difference,

    validation_status,

    CASE
        WHEN validation_status = 'PASS'
            THEN 'HEALTHY'
        ELSE 'CRITICAL'
    END AS pipeline_health

FROM SOUNDPULSE_DB.AUTOMATION.CDC_AUDIT_LOG;

SELECT *
FROM SOUNDPULSE_DB.AUTOMATION.VW_CDC_MONITORING
ORDER BY execution_time DESC;

-- After testing, suspend the child if you enabled it for this lab.
-- ALTER TASK SOUNDPULSE_DB.AUTOMATION.TSK_VALIDATE_CDC_EVENTS SUSPEND;
