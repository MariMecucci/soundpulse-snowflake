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
FROM {{ source('raw', 'listening_events') }}
