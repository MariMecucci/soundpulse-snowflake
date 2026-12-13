-- Gold dimensional SQL prototype. Execute in order; stop on error/FAIL.
-- Baseline calendar matches the generator manifest: 2026-10-01, 60 days.
-- Extend the calendar before accepting events outside this contract.
USE ROLE SYSADMIN;
USE WAREHOUSE SOUNDPULSE_WH;

CREATE OR REPLACE VIEW SOUNDPULSE_DB.GOLD.DIM_ARTIST AS
SELECT artist_id, artist_name, origin_market
FROM SOUNDPULSE_DB.SILVER.STG_ARTISTS;

CREATE OR REPLACE VIEW SOUNDPULSE_DB.GOLD.DIM_RELEASE AS
SELECT release_id, release_title, release_date
FROM SOUNDPULSE_DB.SILVER.STG_RELEASES;

CREATE OR REPLACE VIEW SOUNDPULSE_DB.GOLD.DIM_TRACK AS
SELECT track_id, artist_id, release_id, title, genre, duration_ms
FROM SOUNDPULSE_DB.SILVER.STG_TRACKS;

CREATE OR REPLACE VIEW SOUNDPULSE_DB.GOLD.DIM_LISTENER AS
SELECT listener_id, home_market, signup_date
FROM SOUNDPULSE_DB.SILVER.STG_LISTENERS;

CREATE OR REPLACE VIEW SOUNDPULSE_DB.GOLD.DIM_DATE AS
WITH calendar AS (
    SELECT DATEADD(day, ROW_NUMBER() OVER (ORDER BY SEQ4()) - 1,
                   '2026-10-01'::DATE)::DATE AS date_day
    FROM TABLE(GENERATOR(ROWCOUNT => 60))
)
SELECT date_day, YEAR(date_day) AS calendar_year,
       MONTH(date_day) AS calendar_month, DAY(date_day) AS day_of_month
FROM calendar;

-- Grain: one accepted event. Natural keys and lineage retained.
-- Subscription plan was resolved at playback time in Silver.
CREATE OR REPLACE VIEW SOUNDPULSE_DB.GOLD.FCT_PLAYBACK AS
SELECT event_id, listener_id, track_id, artist_id, release_id, date_day,
       event_ts_utc, market_code, genre, device, subscription_plan,
       played_ms, duration_ms, is_qualified_stream, is_early_skip, is_completed,
       batch_id, source_file, source_row_number, loaded_at
FROM SOUNDPULSE_DB.SILVER.STG_LISTENING_EVENTS;

-- Grain: date x observed playback market x genre.
CREATE OR REPLACE VIEW SOUNDPULSE_DB.GOLD.MART_DAILY_MARKET_GENRE AS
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
FROM SOUNDPULSE_DB.GOLD.FCT_PLAYBACK
GROUP BY date_day, market_code, genre;

-- Grain: date x artist. LEFT JOIN retains visibility of any missing dimension.
CREATE OR REPLACE VIEW SOUNDPULSE_DB.GOLD.MART_ARTIST_PERFORMANCE AS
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
FROM SOUNDPULSE_DB.GOLD.FCT_PLAYBACK f
LEFT JOIN SOUNDPULSE_DB.GOLD.DIM_ARTIST a ON f.artist_id = a.artist_id
GROUP BY f.date_day, f.artist_id, a.artist_name;

-- One-row KPIs for the entire currently accepted dataset.
CREATE OR REPLACE VIEW SOUNDPULSE_DB.GOLD.MART_PLATFORM_OVERVIEW AS
SELECT
    COUNT(*) AS playback_events,
    SUM(IFF(is_qualified_stream, 1, 0)) AS qualified_streams,
    SUM(IFF(is_early_skip, 1, 0)) AS early_skips,
    SUM(IFF(is_completed, 1, 0)) AS completed_streams,
    SUM(played_ms) AS listening_ms,
    SUM(played_ms) / 3600000.0 AS listening_hours,
    COUNT(DISTINCT IFF(is_qualified_stream, listener_id, NULL)) AS active_listeners,
    SUM(IFF(is_early_skip, 1, 0)) / NULLIF(COUNT(*), 0) AS early_skip_rate,
    SUM(IFF(is_completed, 1, 0)) / NULLIF(COUNT(*), 0) AS completion_rate
FROM SOUNDPULSE_DB.GOLD.FCT_PLAYBACK;

-- Active listeners are non-additive: recompute distinct qualified listeners
-- for the requested slice. Rates must be recalculated from additive numerators
-- and denominators, never averaged unweighted across groups.

SHOW VIEWS IN SCHEMA SOUNDPULSE_DB.GOLD;

-- Baseline validation. Rerun before loading the fixtures; fixed counts
-- represent the clean baseline only. Compare additive metrics exactly in ms.
WITH f AS (
    SELECT COUNT(*) AS n, COUNT(DISTINCT event_id) AS unique_n,
        SUM(played_ms) AS ms, SUM(IFF(is_qualified_stream,1,0)) AS q,
        SUM(IFF(is_early_skip,1,0)) AS skips, SUM(IFF(is_completed,1,0)) AS completed
    FROM SOUNDPULSE_DB.GOLD.FCT_PLAYBACK
), s AS (
    SELECT COUNT(*) AS n, SUM(played_ms) AS ms
    FROM SOUNDPULSE_DB.SILVER.STG_LISTENING_EVENTS
), m AS (
    SELECT SUM(playback_events) AS n, SUM(listening_ms) AS ms,
           SUM(qualified_streams) AS q, SUM(early_skips) AS skips,
           SUM(completed_streams) AS completed
    FROM SOUNDPULSE_DB.GOLD.MART_DAILY_MARKET_GENRE
), a AS (
    SELECT SUM(playback_events) AS n, SUM(listening_ms) AS ms,
           SUM(qualified_streams) AS q, SUM(early_skips) AS skips,
           SUM(completed_streams) AS completed
    FROM SOUNDPULSE_DB.GOLD.MART_ARTIST_PERFORMANCE
), checks AS (
    SELECT 'DIM_ARTIST_ROWS' AS test_name, 30 AS expected, COUNT(*) AS actual FROM SOUNDPULSE_DB.GOLD.DIM_ARTIST
    UNION ALL SELECT 'DIM_RELEASE_ROWS', 60, COUNT(*) FROM SOUNDPULSE_DB.GOLD.DIM_RELEASE
    UNION ALL SELECT 'DIM_TRACK_ROWS', 300, COUNT(*) FROM SOUNDPULSE_DB.GOLD.DIM_TRACK
    UNION ALL SELECT 'DIM_LISTENER_ROWS', 2000, COUNT(*) FROM SOUNDPULSE_DB.GOLD.DIM_LISTENER
    UNION ALL SELECT 'DIM_DATE_ROWS', 60, COUNT(*) FROM SOUNDPULSE_DB.GOLD.DIM_DATE
    UNION ALL SELECT 'FACT_ROWS', 50000, n FROM f
    UNION ALL SELECT 'FACT_UNIQUE_IDS', 50000, unique_n FROM f
    UNION ALL SELECT 'FACT_ORPHANS', 0, COUNT(*)
    FROM SOUNDPULSE_DB.GOLD.FCT_PLAYBACK p
    LEFT JOIN SOUNDPULSE_DB.GOLD.DIM_TRACK t ON p.track_id = t.track_id
    LEFT JOIN SOUNDPULSE_DB.GOLD.DIM_ARTIST ar ON p.artist_id = ar.artist_id
    LEFT JOIN SOUNDPULSE_DB.GOLD.DIM_RELEASE r ON p.release_id = r.release_id
    LEFT JOIN SOUNDPULSE_DB.GOLD.DIM_LISTENER l ON p.listener_id = l.listener_id
    LEFT JOIN SOUNDPULSE_DB.GOLD.DIM_DATE d ON p.date_day = d.date_day
    WHERE t.track_id IS NULL OR ar.artist_id IS NULL OR r.release_id IS NULL
       OR l.listener_id IS NULL OR d.date_day IS NULL
    UNION ALL SELECT 'FACT_SILVER_ROWS', s.n, f.n FROM s CROSS JOIN f
    UNION ALL SELECT 'FACT_SILVER_MS', s.ms, f.ms FROM s CROSS JOIN f
    UNION ALL SELECT 'MARKET_GENRE_ROWS', f.n, m.n FROM f CROSS JOIN m
    UNION ALL SELECT 'MARKET_GENRE_MS', f.ms, m.ms FROM f CROSS JOIN m
    UNION ALL SELECT 'MARKET_GENRE_QUALIFIED', f.q, m.q FROM f CROSS JOIN m
    UNION ALL SELECT 'MARKET_GENRE_SKIPS', f.skips, m.skips FROM f CROSS JOIN m
    UNION ALL SELECT 'MARKET_GENRE_COMPLETED', f.completed, m.completed FROM f CROSS JOIN m
    UNION ALL SELECT 'ARTIST_ROWS', f.n, a.n FROM f CROSS JOIN a
    UNION ALL SELECT 'ARTIST_MS', f.ms, a.ms FROM f CROSS JOIN a
    UNION ALL SELECT 'ARTIST_QUALIFIED', f.q, a.q FROM f CROSS JOIN a
    UNION ALL SELECT 'ARTIST_SKIPS', f.skips, a.skips FROM f CROSS JOIN a
    UNION ALL SELECT 'ARTIST_COMPLETED', f.completed, a.completed FROM f CROSS JOIN a
)
SELECT test_name, expected, actual, IFF(expected = actual,'PASS','FAIL') AS status
FROM checks ORDER BY test_name;

-- First analytical output. Rates are fractions; convert to percent in the UI.
SELECT * FROM SOUNDPULSE_DB.GOLD.MART_PLATFORM_OVERVIEW;

SELECT genre, SUM(qualified_streams) AS qualified_streams,
       SUM(listening_ms) / 3600000.0 AS listening_hours,
       SUM(early_skips) / NULLIF(SUM(playback_events),0) AS early_skip_rate
FROM SOUNDPULSE_DB.GOLD.MART_DAILY_MARKET_GENRE
GROUP BY genre ORDER BY qualified_streams DESC, genre;
