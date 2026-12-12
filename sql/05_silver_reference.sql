-- Initial Silver reference models (SQL prototype; dbt migration pending).
-- Execute one statement at a time in this order. Stop on any error or FAIL.
USE ROLE SYSADMIN;
USE WAREHOUSE SOUNDPULSE_WH;

CREATE OR REPLACE VIEW SOUNDPULSE_DB.SILVER.STG_ARTISTS AS
SELECT NULLIF(TRIM(artist_id), '') AS artist_id,
       NULLIF(TRIM(artist_name), '') AS artist_name,
       UPPER(NULLIF(TRIM(origin_market), '')) AS origin_market
FROM SOUNDPULSE_DB.RAW.ARTISTS;

CREATE OR REPLACE VIEW SOUNDPULSE_DB.SILVER.STG_RELEASES AS
SELECT NULLIF(TRIM(release_id), '') AS release_id,
       NULLIF(TRIM(release_title), '') AS release_title,
       TRY_TO_DATE(release_date, 'YYYY-MM-DD') AS release_date
FROM SOUNDPULSE_DB.RAW.RELEASES;

CREATE OR REPLACE VIEW SOUNDPULSE_DB.SILVER.STG_TRACKS AS
SELECT NULLIF(TRIM(track_id), '') AS track_id,
       NULLIF(TRIM(artist_id), '') AS artist_id,
       NULLIF(TRIM(release_id), '') AS release_id,
       NULLIF(TRIM(title), '') AS title,
       NULLIF(TRIM(genre), '') AS genre,
       CASE WHEN REGEXP_LIKE(TRIM(duration_ms), '[0-9]+')
            THEN TRY_TO_NUMBER(TRIM(duration_ms)) END AS duration_ms
FROM SOUNDPULSE_DB.RAW.TRACKS;

CREATE OR REPLACE VIEW SOUNDPULSE_DB.SILVER.STG_LISTENERS AS
SELECT NULLIF(TRIM(listener_id), '') AS listener_id,
       UPPER(NULLIF(TRIM(home_market), '')) AS home_market,
       TRY_TO_DATE(signup_date, 'YYYY-MM-DD') AS signup_date
FROM SOUNDPULSE_DB.RAW.LISTENERS;

CREATE OR REPLACE VIEW SOUNDPULSE_DB.SILVER.STG_SUBSCRIPTIONS AS
SELECT NULLIF(TRIM(listener_id), '') AS listener_id,
       NULLIF(TRIM(plan), '') AS plan,
       TRY_TO_DATE(valid_from, 'YYYY-MM-DD') AS valid_from,
       TRY_TO_DATE(NULLIF(TRIM(valid_to), ''), 'YYYY-MM-DD') AS valid_to,
       NULLIF(TRIM(valid_to), '') IS NOT NULL
           AND TRY_TO_DATE(NULLIF(TRIM(valid_to), ''), 'YYYY-MM-DD') IS NULL AS invalid_end_date
FROM SOUNDPULSE_DB.RAW.SUBSCRIPTIONS;

-- Validation gate: preserve rows rather than silently discarding bad references.
-- For each failed test, investigate RAW before consuming these views.
WITH
a AS (SELECT * FROM SOUNDPULSE_DB.SILVER.STG_ARTISTS),
r AS (SELECT * FROM SOUNDPULSE_DB.SILVER.STG_RELEASES),
t AS (SELECT * FROM SOUNDPULSE_DB.SILVER.STG_TRACKS),
l AS (SELECT * FROM SOUNDPULSE_DB.SILVER.STG_LISTENERS),
s AS (SELECT * FROM SOUNDPULSE_DB.SILVER.STG_SUBSCRIPTIONS),
intervals AS (
    SELECT *, LEAD(valid_from) OVER (
        PARTITION BY listener_id ORDER BY valid_from, valid_to NULLS LAST
    ) AS next_start
    FROM s
),
checks AS (
    SELECT 'ARTISTS_INVALID_OR_DUPLICATE' AS test_name,
        COUNT(*) - COUNT(DISTINCT artist_id)
        + COALESCE(COUNT_IF(artist_name IS NULL OR origin_market IS NULL OR origin_market NOT IN ('BR','KR','US','GB','JP','FR','DE','MX','CA','AU')),0) AS violations FROM a
    UNION ALL SELECT 'RELEASES_INVALID_OR_DUPLICATE',
        COUNT(*) - COUNT(DISTINCT release_id)
        + COALESCE(COUNT_IF(release_title IS NULL OR release_date IS NULL),0) FROM r
    UNION ALL SELECT 'TRACKS_INVALID_OR_DUPLICATE',
        COUNT(*) - COUNT(DISTINCT track_id)
        + COALESCE(COUNT_IF(title IS NULL OR genre IS NULL OR genre NOT IN ('K-pop','Pop','R&B','Dance','Hip-hop','Indie') OR duration_ms IS NULL OR duration_ms < 30000),0) FROM t
    UNION ALL SELECT 'LISTENERS_INVALID_OR_DUPLICATE',
        COUNT(*) - COUNT(DISTINCT listener_id)
        + COALESCE(COUNT_IF(signup_date IS NULL OR home_market IS NULL OR home_market NOT IN ('BR','KR','US','GB','JP','FR','DE','MX','CA','AU')),0) FROM l
    UNION ALL SELECT 'TRACK_ARTIST_ORPHANS', COUNT(*) FROM t
        WHERE NOT EXISTS (SELECT 1 FROM a WHERE a.artist_id = t.artist_id)
    UNION ALL SELECT 'TRACK_RELEASE_ORPHANS', COUNT(*) FROM t
        WHERE NOT EXISTS (SELECT 1 FROM r WHERE r.release_id = t.release_id)
    UNION ALL SELECT 'SUBSCRIPTION_LISTENER_ORPHANS', COUNT(*) FROM s
        WHERE NOT EXISTS (SELECT 1 FROM l WHERE l.listener_id = s.listener_id)
    UNION ALL SELECT 'SUBSCRIPTION_INVALID_FIELDS', COUNT(*) FROM s
        WHERE plan IS NULL OR plan NOT IN ('Free','Premium') OR valid_from IS NULL
           OR invalid_end_date OR (valid_to IS NOT NULL AND valid_to <= valid_from)
    UNION ALL SELECT 'SUBSCRIPTION_DUPLICATE_KEYS', COUNT(*) FROM (
        SELECT listener_id, valid_from FROM s GROUP BY listener_id, valid_from HAVING COUNT(*) > 1
    )
    UNION ALL SELECT 'SUBSCRIPTION_OVERLAPS', COUNT(*) FROM intervals
        WHERE next_start IS NOT NULL AND (valid_to IS NULL OR next_start < valid_to)
)
SELECT test_name, violations, IFF(violations = 0, 'PASS', 'FAIL') AS status
FROM checks ORDER BY test_name;
-- Counts above are violations, not necessarily distinct bad rows.
-- Event-level subscription coverage, event quarantine and deduplication follow.
