-- Baseline-only gate: run before fixture ingestion. A returned row is a failure.
WITH checks AS (
    SELECT 'RAW_ROWS' AS test_name, 50000 AS expected, COUNT(*) AS actual
    FROM {{ source('raw', 'listening_events') }}
    UNION ALL SELECT 'RAW_LINEAGE_KEYS', 50000, COUNT(*) FROM (
        SELECT batch_id, source_file, source_row_number
        FROM {{ source('raw', 'listening_events') }} GROUP BY 1,2,3
    )
    UNION ALL SELECT 'CLASSIFIED_ROWS', 50000, COUNT(*)
    FROM {{ ref('classified_events') }}
    UNION ALL SELECT 'ACCEPTED_EVENTS', 50000, COUNT(*)
    FROM {{ ref('stg_listening_events') }}
    UNION ALL SELECT 'UNIQUE_ACCEPTED_IDS', 50000, COUNT(DISTINCT event_id)
    FROM {{ ref('stg_listening_events') }}
    UNION ALL SELECT 'REJECTED_EVENTS', 0, COUNT(*)
    FROM {{ ref('rejected_events') }}
    UNION ALL SELECT 'DUPLICATE_EVENTS', 0, COUNT(*)
    FROM {{ ref('duplicate_events') }}
    UNION ALL SELECT 'SUBSCRIPTION_MATCH_VIOLATIONS', 0, COUNT(*)
    FROM {{ ref('classified_events') }}
    WHERE subscription_match_count <> 1
    UNION ALL SELECT 'METRIC_FLAG_VIOLATIONS', 0, COUNT(*)
    FROM {{ ref('stg_listening_events') }}
    WHERE is_qualified_stream IS NULL OR is_early_skip IS NULL OR is_completed IS NULL
       OR is_qualified_stream = is_early_skip
)
SELECT * FROM checks WHERE actual IS DISTINCT FROM expected
