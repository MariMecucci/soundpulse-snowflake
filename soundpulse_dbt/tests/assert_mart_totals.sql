-- Reconcile additive measures across three independent groupings.
WITH expected AS (
    SELECT COUNT(*) AS events, COALESCE(SUM(played_ms), 0) AS ms,
           COALESCE(SUM(IFF(played_ms >= 30000, 1, 0)), 0) AS streams,
           COALESCE(SUM(IFF(played_ms * 10 >= duration_ms * 9, 1, 0)), 0) AS completed
    FROM {{ ref('stg_listening_events') }}
), actual AS (
    {% for model in ['mart_daily_market_genre', 'mart_artist_performance', 'mart_platform_overview'] %}
    SELECT '{{ model }}' AS mart, SUM(playback_events) AS events, SUM(listening_ms) AS ms,
           SUM(qualified_streams) AS streams, SUM(completed_streams) AS completed,
           SUM(early_skips) AS skips
    FROM {{ ref(model) }}
    {% if not loop.last %} UNION ALL {% endif %}
    {% endfor %}
)
SELECT a.* FROM actual a CROSS JOIN expected e
WHERE e.events = 0 OR a.events IS DISTINCT FROM e.events OR a.ms IS DISTINCT FROM e.ms
   OR a.streams IS DISTINCT FROM e.streams OR a.completed IS DISTINCT FROM e.completed
   OR a.skips IS DISTINCT FROM (e.events - e.streams)
