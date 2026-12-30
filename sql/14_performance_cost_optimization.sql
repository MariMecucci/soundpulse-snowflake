-- =====================================================
-- 14 - PERFORMANCE AND COST OPTIMIZATION
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

USE DATABASE SOUNDPULSE_DB;

SHOW WAREHOUSES LIKE 'SOUNDPULSE_WH'

->> SELECT
    "name",
    "state",
    "size",
    "auto_suspend",
    "auto_resume",
    "running",
    "queued",
    "resource_monitor"
FROM $1;

-- =====================================================
-- 14.1 - QUERY PERFORMANCE ASSESSMENT
-- =====================================================

-- Use an authorized role with access to the history views.

USE WAREHOUSE SOUNDPULSE_WH;

SELECT
    query_id,
    query_type,

    ROUND(total_elapsed_time / 1000, 3)
        AS duration_seconds,

    ROUND(bytes_scanned / 1024 / 1024, 2)
        AS scanned_mb,

    partitions_scanned,
    partitions_total,

    -- Repeated scans may produce a ratio above 100. Inspect individual scans.
    ROUND(
        100.0 * partitions_scanned
        / NULLIF(partitions_total, 0),
        2
    ) AS scan_ratio_pct,

    queued_overload_time AS queue_ms,

    rows_produced,
    execution_status

FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY

WHERE warehouse_name = 'SOUNDPULSE_WH'

AND start_time >= DATEADD(
    'DAY', -7, CURRENT_TIMESTAMP()
)

AND UPPER(execution_status) = 'SUCCESS'

AND query_type IN (
    'SELECT',
    'MERGE',
    'INSERT',
    'UPDATE'
)

ORDER BY total_elapsed_time DESC

LIMIT 15;

-- 14.2 - Warehouse Credit Consumption

SELECT
    TO_DATE(start_time) AS usage_date,
    warehouse_name,

    ROUND(SUM(credits_used_compute), 4)
        AS compute_credits,

    ROUND(SUM(credits_used_cloud_services), 4)
        AS cloud_services_credits,

    ROUND(SUM(credits_used), 4)
        AS total_credits

FROM TABLE(
    SNOWFLAKE.INFORMATION_SCHEMA.WAREHOUSE_METERING_HISTORY(
        DATE_RANGE_START => DATEADD(
            'DAY', -7, CURRENT_TIMESTAMP()
        ),
        WAREHOUSE_NAME => 'SOUNDPULSE_WH'
    )
)

GROUP BY 1, 2
ORDER BY usage_date DESC;

USE ROLE SYSADMIN;

-- =====================================================
-- 14.3 - QUERY BOTTLENECK INVESTIGATION
-- =====================================================

-- Use an authorized role with access to the history views.

USE WAREHOUSE SOUNDPULSE_WH;

SELECT
    query_id,

    ROUND(total_elapsed_time / 1000, 3)
        AS total_seconds,

    ROUND(compilation_time / 1000, 3)
        AS compilation_seconds,

    ROUND(execution_time / 1000, 3)
        AS execution_seconds,

    ROUND(queued_provisioning_time / 1000, 3)
        AS provisioning_seconds,

    partitions_scanned,
    partitions_total,

    ROUND(bytes_scanned / 1024 / 1024, 2)
        AS scanned_mb

FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY

WHERE warehouse_name = 'SOUNDPULSE_WH'
AND UPPER(execution_status) = 'SUCCESS'
AND query_type = 'SELECT'
AND start_time >= DATEADD('DAY', -7, CURRENT_TIMESTAMP())

ORDER BY total_elapsed_time DESC

LIMIT 10;

SET slow_query_id = (

    SELECT query_id

    FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY

    WHERE warehouse_name = 'SOUNDPULSE_WH'
    AND UPPER(execution_status) = 'SUCCESS'
    AND query_type = 'SELECT'
    AND partitions_total > 0
    AND partitions_scanned > partitions_total
    AND start_time >= DATEADD('DAY', -7, CURRENT_TIMESTAMP())

    ORDER BY total_elapsed_time DESC

    LIMIT 1
);

SELECT $slow_query_id AS candidate_query_id;

-- Optional. Only run if the candidate is populated and its profile is available.

-- SELECT
--     step_id, operator_id,
--     operator_type,

--     operator_attributes:table_name::VARCHAR
--         AS table_name,

--     operator_statistics:pruning:partitions_scanned::NUMBER
--         AS partitions_scanned,

--     operator_statistics:pruning:partitions_total::NUMBER
--         AS partitions_total,

--     operator_statistics:io:bytes_scanned::NUMBER
--         AS bytes_scanned

-- FROM TABLE(
--     GET_QUERY_OPERATOR_STATS($slow_query_id)
-- )

-- ORDER BY step_id, operator_id;

-- 14.4 - WAREHOUSE COST ANALYSIS

-- Use an authorized role with access to the history views.
USE WAREHOUSE SOUNDPULSE_WH;

SELECT
    DATE(start_time) AS usage_date,
    warehouse_name,
    ROUND(SUM(credits_used_compute), 4)
        AS compute_credits,
    ROUND(SUM(credits_used_cloud_services), 4)
        AS cloud_services_credits,
    ROUND(SUM(credits_used), 4)
        AS total_credits
FROM SNOWFLAKE.ACCOUNT_USAGE.WAREHOUSE_METERING_HISTORY
WHERE warehouse_name = 'SOUNDPULSE_WH'
  AND start_time >= DATEADD(DAY, -30, CURRENT_TIMESTAMP())
GROUP BY 1, 2
ORDER BY 1 DESC;
