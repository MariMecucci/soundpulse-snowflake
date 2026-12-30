SELECT event_id, listener_id, track_id, artist_id, release_id, date_day,
       event_ts_utc, market_code, genre, device, subscription_plan,
       played_ms, duration_ms, is_qualified_stream, is_early_skip, is_completed,
       batch_id, source_file, source_row_number, loaded_at
FROM {{ ref('stg_listening_events') }}
