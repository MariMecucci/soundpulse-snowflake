SELECT date_day, market_code, genre,
    COUNT(*) AS playback_events,
    SUM(IFF(is_qualified_stream, 1, 0)) AS qualified_streams,
    SUM(IFF(is_early_skip, 1, 0)) AS early_skips,
    SUM(IFF(is_completed, 1, 0)) AS completed_streams,
    SUM(played_ms) AS listening_ms,
    SUM(played_ms) / 3600000.0 AS listening_hours,
    COUNT(DISTINCT IFF(is_qualified_stream, listener_id, NULL)) AS active_listeners,
    SUM(IFF(is_early_skip, 1, 0)) / NULLIF(COUNT(*), 0) AS early_skip_rate,
    SUM(IFF(is_completed, 1, 0)) / NULLIF(COUNT(*), 0) AS completion_rate
FROM {{ ref('fct_playback') }}
GROUP BY date_day, market_code, genre
