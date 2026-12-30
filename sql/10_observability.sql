-- 10 | Build batch metrics after dbt. Use an authorized monitoring role for metering.

USE ROLE SYSADMIN;
USE WAREHOUSE SOUNDPULSE_WH;
USE DATABASE SOUNDPULSE_DB;
USE SCHEMA DBT_DEV;

CREATE OR REPLACE VIEW
SOUNDPULSE_DB.DBT_DEV.VW_BATCH_QUALITY COPY GRANTS AS

WITH raw_metrics AS (

    SELECT
        batch_id,
        COUNT(*) AS received_records,
        MIN(loaded_at) AS first_load,
        MAX(loaded_at) AS last_load

    FROM SOUNDPULSE_DB.RAW.LISTENING_EVENTS

    GROUP BY batch_id

),

quality_metrics AS (

    SELECT
        batch_id,

        SUM(IFF(
            event_status = 'ACCEPTED', 1, 0
        )) AS accepted_records,

        SUM(IFF(
            event_status = 'REJECTED', 1, 0
        )) AS rejected_records,

        SUM(IFF(
            event_status = 'DUPLICATE', 1, 0
        )) AS duplicate_records

    FROM SOUNDPULSE_DB.DBT_DEV.CLASSIFIED_EVENTS

    GROUP BY batch_id

),

metrics AS (

    SELECT
        r.batch_id,
        r.received_records,

        COALESCE(q.accepted_records, 0)
            AS accepted_records,

        COALESCE(q.rejected_records, 0)
            AS rejected_records,

        COALESCE(q.duplicate_records, 0)
            AS duplicate_records,

        r.first_load,
        r.last_load

    FROM raw_metrics r

    LEFT JOIN quality_metrics q
        ON r.batch_id = q.batch_id

),

rates AS (

    SELECT
        *,

        accepted_records * 100.0
            / NULLIF(received_records, 0)
            AS acceptance_rate,

        rejected_records * 100.0
            / NULLIF(received_records, 0)
            AS rejection_rate,

        duplicate_records * 100.0
            / NULLIF(received_records, 0)
            AS duplication_rate,

        CASE
            WHEN received_records =
                accepted_records
                + rejected_records
                + duplicate_records
            THEN 'PASS'
            ELSE 'FAIL'
        END AS reconciliation_status

    FROM metrics

)

SELECT
    batch_id,
    received_records,
    accepted_records,
    rejected_records,
    duplicate_records,

    ROUND(acceptance_rate, 2)
        AS acceptance_rate,

    ROUND(rejection_rate, 2)
        AS rejection_rate,

    ROUND(duplication_rate, 2)
        AS duplication_rate,

    reconciliation_status,

    CASE
        WHEN reconciliation_status = 'FAIL'
            THEN 'CRITICAL'

        WHEN rejection_rate > 10
            THEN 'CRITICAL'

        WHEN rejection_rate > 5
            THEN 'WARNING'

        WHEN duplication_rate > 2
            THEN 'WARNING'

        ELSE 'HEALTHY'
    END AS quality_status,

    first_load,
    last_load

FROM rates;

SELECT
    batch_id,
    received_records,
    accepted_records,
    rejected_records,
    duplicate_records,
    acceptance_rate,
    rejection_rate,
    duplication_rate,
    reconciliation_status,
    quality_status
FROM SOUNDPULSE_DB.DBT_DEV.VW_BATCH_QUALITY
ORDER BY batch_id;

SELECT
    query_id,
    query_type,
    execution_status,
    warehouse_name,

    ROUND(
        total_elapsed_time / 1000,
        2
    ) AS duration_seconds,

    ROUND(
        bytes_scanned / 1024 / 1024,
        2
    ) AS scanned_mb,

    rows_produced,
    error_code,
    start_time

FROM TABLE(
    SOUNDPULSE_DB.INFORMATION_SCHEMA.QUERY_HISTORY(
        END_TIME_RANGE_START =>
            DATEADD(hour, -24, CURRENT_TIMESTAMP()),
        RESULT_LIMIT => 10000,
        INCLUDE_CLIENT_GENERATED_STATEMENT => TRUE
    )
)

WHERE warehouse_name = 'SOUNDPULSE_WH'

ORDER BY start_time DESC

LIMIT 30;

SELECT
    query_id,
    query_type,
    execution_status,

    ROUND(
        total_elapsed_time / 1000,
        2
    ) AS duration_seconds,

    rows_inserted,
    start_time

FROM TABLE(
    SOUNDPULSE_DB.INFORMATION_SCHEMA.QUERY_HISTORY(
        END_TIME_RANGE_START =>
            DATEADD(hour, -24, CURRENT_TIMESTAMP()),
        RESULT_LIMIT => 10000,
        INCLUDE_CLIENT_GENERATED_STATEMENT => TRUE
    )
)

WHERE warehouse_name = 'SOUNDPULSE_WH' AND UPPER(query_type) = 'MERGE'

AND query_text ILIKE '%FCT_PLAYBACK_INCREMENTAL%'

ORDER BY start_time DESC;

SELECT
    warehouse_name,

    ROUND(
        SUM(credits_used),
        6
    ) AS total_credits,

    ROUND(
        SUM(credits_used_compute),
        6
    ) AS compute_credits,

    ROUND(
        SUM(credits_used_cloud_services),
        6
    ) AS cloud_services_credits,

    MIN(start_time) AS first_usage,

    MAX(end_time) AS last_usage

FROM TABLE(
    SOUNDPULSE_DB.INFORMATION_SCHEMA
    .WAREHOUSE_METERING_HISTORY(
        DATE_RANGE_START =>
            DATEADD(day, -30, CURRENT_DATE()),
        WAREHOUSE_NAME => 'SOUNDPULSE_WH'
    )
)

GROUP BY warehouse_name

ORDER BY total_credits DESC;

SELECT
    TO_DATE(start_time) AS usage_date,

    warehouse_name,

    ROUND(
        SUM(credits_used),
        6
    ) AS daily_credits,

    ROUND(
        SUM(credits_used_compute),
        6
    ) AS compute_credits,

    ROUND(
        SUM(credits_used_cloud_services),
        6
    ) AS cloud_services_credits

FROM TABLE(
    SOUNDPULSE_DB.INFORMATION_SCHEMA
    .WAREHOUSE_METERING_HISTORY(
        DATE_RANGE_START =>
            DATEADD(day, -30, CURRENT_DATE()),
        WAREHOUSE_NAME => 'SOUNDPULSE_WH'
    )
)

GROUP BY
    TO_DATE(start_time),
    warehouse_name

ORDER BY usage_date DESC;
