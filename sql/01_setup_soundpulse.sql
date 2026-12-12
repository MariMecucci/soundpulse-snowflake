-- SOUNDPULSE: initial infrastructure bootstrap for a dedicated trial account.
-- Run in order in Snowsight. Stop if any statement fails.
-- No credentials, paid AI, serverless jobs or scheduled tasks.
-- Phase A: account-level administration of a project-specific monitor.
USE ROLE ACCOUNTADMIN;
CREATE RESOURCE MONITOR IF NOT EXISTS SOUNDPULSE_MONITOR WITH
    CREDIT_QUOTA = 10
    FREQUENCY = NEVER
    START_TIMESTAMP = IMMEDIATELY
    TRIGGERS ON 100 PERCENT DO SUSPEND_IMMEDIATE;

-- Phase B: create project-owned compute, initially suspended.
USE ROLE SYSADMIN;
CREATE WAREHOUSE IF NOT EXISTS SOUNDPULSE_WH WITH
    WAREHOUSE_TYPE = 'STANDARD'
    WAREHOUSE_SIZE = 'XSMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE
    INITIALLY_SUSPENDED = TRUE
    STATEMENT_TIMEOUT_IN_SECONDS = 300;

-- Phase C: only ACCOUNTADMIN can assign the resource monitor.
USE ROLE ACCOUNTADMIN;
ALTER WAREHOUSE SOUNDPULSE_WH SET RESOURCE_MONITOR = SOUNDPULSE_MONITOR;
SHOW WAREHOUSES LIKE 'SOUNDPULSE_WH';
SHOW RESOURCE MONITORS LIKE 'SOUNDPULSE_MONITOR';

-- Phase D: logical data infrastructure, owned by SYSADMIN.
USE ROLE SYSADMIN;
CREATE DATABASE IF NOT EXISTS SOUNDPULSE_DB;
CREATE SCHEMA IF NOT EXISTS SOUNDPULSE_DB.RAW;
CREATE SCHEMA IF NOT EXISTS SOUNDPULSE_DB.SILVER;
CREATE SCHEMA IF NOT EXISTS SOUNDPULSE_DB.GOLD;
CREATE SCHEMA IF NOT EXISTS SOUNDPULSE_DB.AUDIT;
CREATE STAGE IF NOT EXISTS SOUNDPULSE_DB.RAW.INGESTION_STAGE;
SHOW SCHEMAS IN DATABASE SOUNDPULSE_DB;
SHOW STAGES IN SCHEMA SOUNDPULSE_DB.RAW;

-- Verify the assigned resource monitor, warehouse size and suspend settings
-- before starting compute. IF NOT EXISTS does not repair existing objects.
-- Quota is in credits, not USD. Monitor does not cap storage/serverless costs
-- and suspension may not occur at the exact quota due to metering latency.
-- Dedicated deployment, ingestion and read-only analytics roles follow later.
