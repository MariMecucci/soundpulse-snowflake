WITH subscription_matches AS (
    SELECT e.batch_id, e.source_file, e.source_row_number,
           COUNT(s.listener_id) AS subscription_match_count,
           MAX(s.plan) AS subscription_plan
    FROM {{ ref('parsed_events') }} e
    LEFT JOIN {{ ref('stg_subscriptions') }} s
      ON e.listener_id = s.listener_id
     AND e.event_ts_utc::DATE >= s.valid_from
     AND (s.valid_to IS NULL OR e.event_ts_utc::DATE < s.valid_to)
    GROUP BY e.batch_id, e.source_file, e.source_row_number
),
checked AS (
    SELECT e.*, t.artist_id, t.release_id, t.genre, t.duration_ms,
           m.subscription_match_count,
           CASE WHEN m.subscription_match_count = 1 THEN m.subscription_plan END AS subscription_plan,
           CASE
               WHEN e.event_id IS NULL OR e.event_id = 'null' THEN 'MISSING_EVENT_ID'
               WHEN e.event_ts_utc IS NULL THEN 'INVALID_TIMESTAMP'
               WHEN t.track_id IS NULL THEN 'UNKNOWN_TRACK'
               WHEN l.listener_id IS NULL THEN 'UNKNOWN_LISTENER'
               WHEN e.played_ms IS NULL OR e.played_ms < 0 OR e.played_ms > t.duration_ms THEN 'INVALID_DURATION'
               WHEN e.market_code IS NULL OR e.market_code NOT IN ('BR','KR','US','GB','JP','FR','DE','MX','CA','AU') THEN 'INVALID_MARKET'
               WHEN e.device IS NULL OR e.device NOT IN ('mobile','desktop','tablet','smart_speaker') THEN 'INVALID_DEVICE'
               WHEN e.event_ts_utc::DATE < l.signup_date THEN 'BEFORE_SIGNUP'
               WHEN m.subscription_match_count = 0 THEN 'MISSING_SUBSCRIPTION'
               WHEN m.subscription_match_count > 1 THEN 'AMBIGUOUS_SUBSCRIPTION'
           END AS rejection_reason
    FROM {{ ref('parsed_events') }} e
    LEFT JOIN {{ ref('stg_tracks') }} t ON e.track_id = t.track_id
    LEFT JOIN {{ ref('stg_listeners') }} l ON e.listener_id = l.listener_id
    JOIN subscription_matches m ON e.batch_id = m.batch_id
      AND e.source_file = m.source_file AND e.source_row_number = m.source_row_number
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (
        PARTITION BY event_id
        ORDER BY IFF(rejection_reason IS NULL, 0, 1),
                 loaded_at, batch_id, source_file, source_row_number
    ) AS event_rank
    FROM checked
)
SELECT *,
       CASE WHEN rejection_reason IS NOT NULL THEN 'REJECTED'
            WHEN event_rank > 1 THEN 'DUPLICATE'
            ELSE 'ACCEPTED' END AS event_status
FROM ranked
