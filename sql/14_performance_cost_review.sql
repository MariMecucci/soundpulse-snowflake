-- Read-only review. Use a role with access to the two ACCOUNT_USAGE views.
-- Use a small warehouse. Review only the last seven complete UTC days.
-- Data may arrive late. Rerun before interpreting a partial final day.
WITH runs AS (
    SELECT query_parameterized_hash, total_elapsed_time, bytes_scanned,
           queued_overload_time, partitions_scanned, partitions_total
    FROM snowflake.account_usage.query_history
    WHERE warehouse_name = 'SOUNDPULSE_WH'
      AND query_type = 'SELECT' AND execution_status = 'SUCCESS'
      AND query_parameterized_hash IS NOT NULL
      AND start_time >= DATEADD(day, -7, DATE_TRUNC('day', CONVERT_TIMEZONE('UTC', CURRENT_TIMESTAMP())))
      AND start_time < DATE_TRUNC('day', CONVERT_TIMEZONE('UTC', CURRENT_TIMESTAMP()))
)
SELECT query_parameterized_hash AS query_family,
       COUNT(*) AS executions,
       ROUND(SUM(total_elapsed_time) / 1000, 2) AS cumulative_seconds,
       ROUND(MEDIAN(total_elapsed_time) / 1000, 3) AS median_seconds,
       ROUND(PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY total_elapsed_time) / 1000, 3) AS p95_seconds,
       ROUND(SUM(bytes_scanned) / 1048576, 2) AS scanned_mib,
       SUM(queued_overload_time) AS overload_ms,
       SUM(IFF(partitions_total > 0 AND partitions_scanned > partitions_total, 1, 0)) AS review_scans
FROM runs
GROUP BY query_parameterized_hash ORDER BY cumulative_seconds DESC LIMIT 20;

-- Metering is warehouse-wide. Do not join hourly credit totals to every query.
SELECT CONVERT_TIMEZONE('UTC', start_time)::DATE AS day_utc,
       ROUND(SUM(credits_used_compute), 6) AS compute_credits,
       ROUND(SUM(credits_used_cloud_services), 6) AS cloud_services_credits,
       ROUND(SUM(credits_used), 6) AS credits_before_adjustments
FROM snowflake.account_usage.warehouse_metering_history
WHERE warehouse_name = 'SOUNDPULSE_WH'
  AND start_time >= DATEADD(day, -7, DATE_TRUNC('day', CONVERT_TIMEZONE('UTC', CURRENT_TIMESTAMP())))
  AND start_time < DATE_TRUNC('day', CONVERT_TIMEZONE('UTC', CURRENT_TIMESTAMP()))
GROUP BY 1 ORDER BY 1;

SHOW WAREHOUSES LIKE 'SOUNDPULSE_WH';
SHOW TASKS IN SCHEMA SOUNDPULSE_DB.AUTOMATION;
