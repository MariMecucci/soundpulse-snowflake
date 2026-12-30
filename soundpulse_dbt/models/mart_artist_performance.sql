SELECT f.date_day, f.artist_id, a.artist_name,
    COUNT(*) AS playback_events,
    SUM(IFF(is_qualified_stream, 1, 0)) AS qualified_streams,
    SUM(IFF(is_early_skip, 1, 0)) AS early_skips,
    SUM(IFF(is_completed, 1, 0)) AS completed_streams,
    SUM(played_ms) AS listening_ms,
    SUM(played_ms) / 3600000.0 AS listening_hours,
    COUNT(DISTINCT IFF(is_qualified_stream, f.listener_id, NULL)) AS active_listeners,
    SUM(IFF(is_early_skip, 1, 0)) / NULLIF(COUNT(*), 0) AS early_skip_rate,
    SUM(IFF(is_completed, 1, 0)) / NULLIF(COUNT(*), 0) AS completion_rate
FROM {{ ref('fct_playback') }} f
LEFT JOIN {{ ref('dim_artist') }} a ON f.artist_id = a.artist_id
GROUP BY f.date_day, f.artist_id, a.artist_name
