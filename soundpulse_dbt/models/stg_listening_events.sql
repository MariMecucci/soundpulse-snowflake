SELECT event_id, listener_id, track_id, event_ts_utc,
       event_ts_utc::DATE AS date_day, played_ms, market_code, device,
       artist_id, release_id, genre, duration_ms, subscription_plan,
       played_ms >= 30000 AS is_qualified_stream,
       played_ms < 30000 AS is_early_skip,
       played_ms * 10 >= duration_ms * 9 AS is_completed,
       batch_id, source_file, source_row_number, loaded_at
FROM {{ ref('classified_events') }}
WHERE event_status = 'ACCEPTED'
