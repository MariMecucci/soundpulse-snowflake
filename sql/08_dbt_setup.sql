-- 08 | Prepare the dbt development schema in an existing SoundPulse environment.
-- This step creates the schema only. Run dbt separately to build the models.
USE ROLE SYSADMIN;
USE WAREHOUSE SOUNDPULSE_WH;

CREATE SCHEMA IF NOT EXISTS SOUNDPULSE_DB.DBT_DEV;
SHOW SCHEMAS LIKE 'DBT_DEV' IN DATABASE SOUNDPULSE_DB;

-- Historical cleanup from the Snowsight worksheet, excluded from setup.
-- These commands remove views or interrupt warehouse availability.
-- DROP VIEW IF EXISTS SOUNDPULSE_DB.DBT_DEV.ASSERT_LISTENER_SUBSCRIPTION_BASELINE;
-- ALTER WAREHOUSE SOUNDPULSE_WH SUSPEND;
-- SHOW WAREHOUSES LIKE 'SOUNDPULSE_WH';
-- DROP VIEW IF EXISTS SOUNDPULSE_DB.DBT_DEV.ASSERT_MARTS_BASELINE;
