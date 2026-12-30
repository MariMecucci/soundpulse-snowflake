-- 15.1 Final platform validation
-- Run after the first fixture batch in the existing Snowflake lab.
-- Expected counts in column order: 50016, 50010, 50010, 2000, 30, 0.
USE ROLE SYSADMIN;
USE WAREHOUSE SOUNDPULSE_WH;
USE DATABASE SOUNDPULSE_DB;

SELECT
    (SELECT COUNT(*) FROM RAW.LISTENING_EVENTS) AS raw_events,
    (SELECT COUNT(*) FROM DBT_DEV.FCT_PLAYBACK) AS accepted_events,
    (SELECT COUNT(DISTINCT event_id) FROM DBT_DEV.FCT_PLAYBACK) AS unique_events,
    (SELECT COUNT(*) FROM DBT_DEV.DIM_LISTENER) AS total_listeners,
    (SELECT COUNT(*) FROM DBT_DEV.DIM_ARTIST) AS total_artists,
    (SELECT COUNT(*) FROM AUTOMATION.STRM_CDC_TEST_EVENTS) AS pending_cdc_records;
