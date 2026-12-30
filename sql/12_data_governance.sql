-- 12 | Governance lab for an isolated synthetic environment. Execute one section at a time.
-- Existing objects are retained. Confirm policy bindings before granting regional access.

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

USE DATABASE SOUNDPULSE_DB;

SELECT
    table_schema,
    table_name,
    column_name,
    data_type
FROM SOUNDPULSE_DB.INFORMATION_SCHEMA.COLUMNS
WHERE table_schema <> 'INFORMATION_SCHEMA'
AND (
       column_name ILIKE '%EMAIL%'
    OR column_name ILIKE '%NAME%'
    OR column_name ILIKE '%LISTENER%'
    OR column_name ILIKE '%USER%'
    OR column_name ILIKE '%COUNTRY%'
    OR column_name ILIKE '%BIRTH%'
    OR column_name ILIKE '%PHONE%'
)
ORDER BY
    table_schema,
    table_name,
    ordinal_position;

   -- Inspect listener dimension structure

SELECT
    column_name,
    data_type,
    is_nullable,
    ordinal_position
FROM SOUNDPULSE_DB.INFORMATION_SCHEMA.COLUMNS
WHERE table_schema = 'DBT_DEV'
AND table_name = 'DIM_LISTENER'
ORDER BY ordinal_position;

-- Validate listener identifier quality

SELECT
    COUNT(*) AS total_records,
    COUNT(DISTINCT listener_id) AS unique_listeners,
    COUNT_IF(listener_id IS NULL) AS null_identifiers,
    MIN(LENGTH(listener_id)) AS min_id_length,
    MAX(LENGTH(listener_id)) AS max_id_length
FROM SOUNDPULSE_DB.DBT_DEV.DIM_LISTENER;

-- Identify listener ID distribution across layers

SELECT
    table_schema,
    table_name,
    data_type
FROM SOUNDPULSE_DB.INFORMATION_SCHEMA.COLUMNS
WHERE column_name = 'LISTENER_ID'
ORDER BY
    table_schema,
    table_name;

DESCRIBE VIEW SOUNDPULSE_DB.DBT_DEV.DIM_LISTENER;

    -- =====================================================
-- 12.1 - GOVERNANCE SCHEMA SETUP
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

USE DATABASE SOUNDPULSE_DB;

CREATE SCHEMA IF NOT EXISTS SOUNDPULSE_DB.GOVERNANCE
COMMENT = 'Centralized data governance, masking policies and secure views';

SHOW SCHEMAS LIKE 'GOVERNANCE'
IN DATABASE SOUNDPULSE_DB;

USE ROLE SECURITYADMIN;

SHOW GRANTS ON SCHEMA
SOUNDPULSE_DB.GOVERNANCE;

SHOW FUTURE GRANTS IN DATABASE
SOUNDPULSE_DB;

SHOW FUTURE GRANTS IN SCHEMA
SOUNDPULSE_DB.GOVERNANCE;

-- =====================================================
-- 12.2 - SECURE ANALYTICAL VIEW
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

CREATE SECURE VIEW IF NOT EXISTS
    SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_SIGNUPS_MONTHLY
AS
SELECT
    home_market,
    DATE_TRUNC('MONTH', signup_date) AS signup_month,
    COUNT(DISTINCT listener_id) AS total_listeners
FROM SOUNDPULSE_DB.DBT_DEV.DIM_LISTENER
GROUP BY
    home_market,
    DATE_TRUNC('MONTH', signup_date);

SELECT *
FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_SIGNUPS_MONTHLY
ORDER BY
    signup_month DESC,
    total_listeners DESC
LIMIT 20;

SELECT
    table_schema,
    table_name,
    is_secure
FROM SOUNDPULSE_DB.INFORMATION_SCHEMA.VIEWS
WHERE table_schema = 'GOVERNANCE'
AND table_name = 'VW_LISTENER_SIGNUPS_MONTHLY';

SELECT
    SUM(total_listeners) AS total_listeners,
    MIN(total_listeners) AS smallest_group,
    MAX(total_listeners) AS largest_group
FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_SIGNUPS_MONTHLY;

-- =====================================================
-- 12.3 - SMALL GROUP SUPPRESSION
-- =====================================================

USE ROLE SYSADMIN;

CREATE SECURE VIEW IF NOT EXISTS
    SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_SIGNUPS_PROTECTED
AS
SELECT
    home_market,
    signup_month,
    total_listeners
FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_SIGNUPS_MONTHLY
WHERE total_listeners >= 5;

SELECT
    COUNT(*) AS total_groups,
    SUM(total_listeners) AS total_listeners,
    MIN(total_listeners) AS smallest_group,
    MAX(total_listeners) AS largest_group,
    COALESCE(
        COUNT_IF(total_listeners < 5), 0
    ) AS privacy_violations
FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_SIGNUPS_PROTECTED;

-- Simulate small group suppression

WITH simulated_groups AS (

    SELECT
        column1 AS home_market,
        column2 AS total_listeners
    FROM VALUES
        ('BR', 26),
        ('FR', 15),
        ('JP', 5),
        ('IT', 3),
        ('CA', 1)
)

SELECT
    home_market,
    total_listeners,
    CASE
        WHEN total_listeners >= 5 THEN 'VISIBLE'
        ELSE 'SUPPRESSED'
    END AS privacy_status
FROM simulated_groups
ORDER BY total_listeners DESC;

-- =====================================================
-- 12.4 - DATA PSEUDONYMIZATION
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

CREATE TABLE IF NOT EXISTS
SOUNDPULSE_DB.GOVERNANCE.LISTENER_TOKEN_MAP
(
    listener_id VARCHAR NOT NULL,
    listener_token VARCHAR(36) NOT NULL,
    created_at TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Restricted mapping between listener identifiers and persistent pseudonyms';

MERGE INTO
    SOUNDPULSE_DB.GOVERNANCE.LISTENER_TOKEN_MAP AS target

USING (
    SELECT DISTINCT listener_id
    FROM SOUNDPULSE_DB.DBT_DEV.DIM_LISTENER
    WHERE listener_id IS NOT NULL
) AS source

ON target.listener_id = source.listener_id

WHEN NOT MATCHED THEN
    INSERT (
        listener_id,
        listener_token
    )
    VALUES (
        source.listener_id,
        UUID_STRING()
    );

    SELECT
    COUNT(*) AS total_records,

    COUNT(DISTINCT listener_id)
        AS unique_original_ids,

    COUNT(DISTINCT listener_token)
        AS unique_tokens,

    COUNT(*) - COUNT(DISTINCT listener_token)
        AS duplicate_tokens,

    COUNT(*) - COUNT(listener_token)
        AS null_tokens,

    MIN(LENGTH(listener_token))
        AS min_token_length,

    MAX(LENGTH(listener_token))
        AS max_token_length

FROM SOUNDPULSE_DB.GOVERNANCE.LISTENER_TOKEN_MAP;

-- =====================================================
-- 12.5 - PSEUDONYMIZED SECURE VIEW
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

CREATE SECURE VIEW IF NOT EXISTS
    SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_PSEUDONYMIZED
AS

SELECT
    t.listener_token,
    d.home_market,
    DATE_TRUNC('MONTH', d.signup_date) AS signup_month

FROM SOUNDPULSE_DB.DBT_DEV.DIM_LISTENER AS d

INNER JOIN SOUNDPULSE_DB.GOVERNANCE.LISTENER_TOKEN_MAP AS t
    ON d.listener_id = t.listener_id;

SELECT
    COUNT(*) AS total_records,

    COUNT(DISTINCT listener_token)
        AS unique_tokens,

    COUNT(*) - COUNT(DISTINCT listener_token)
        AS duplicate_tokens,

    COUNT(*) - COUNT(listener_token)
        AS null_tokens

FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_PSEUDONYMIZED;

SELECT
    COUNT(*) AS listeners_without_token

FROM SOUNDPULSE_DB.DBT_DEV.DIM_LISTENER AS d

LEFT JOIN SOUNDPULSE_DB.GOVERNANCE.LISTENER_TOKEN_MAP AS t
    ON d.listener_id = t.listener_id

WHERE t.listener_id IS NULL;

SELECT
    COUNT(*) AS exposed_original_identifiers

FROM SOUNDPULSE_DB.INFORMATION_SCHEMA.COLUMNS

WHERE table_schema = 'GOVERNANCE'
  AND table_name = 'VW_LISTENER_PSEUDONYMIZED'
  AND column_name = 'LISTENER_ID';

-- =====================================================
-- 12.6 - GOVERNANCE RBAC & ACCESS CONTROL
-- =====================================================

USE ROLE SECURITYADMIN;

SHOW ROLES LIKE 'SOUNDPULSE%';

SHOW GRANTS ON TABLE
SOUNDPULSE_DB.GOVERNANCE.LISTENER_TOKEN_MAP;

SHOW GRANTS ON VIEW
SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_PSEUDONYMIZED;

-- Optional auditor checks. The first two queries should be denied.

-- USE ROLE SOUNDPULSE_AUDITOR;

-- USE SECONDARY ROLES NONE;

-- USE WAREHOUSE SOUNDPULSE_WH;

-- SELECT COUNT(*)
-- FROM SOUNDPULSE_DB.GOVERNANCE.LISTENER_TOKEN_MAP;

-- SELECT COUNT(*)
-- FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_PSEUDONYMIZED;

-- SELECT *
-- FROM SOUNDPULSE_DB.DBT_DEV.VW_BATCH_QUALITY;

-- =====================================================
-- 12.7 - SECURITY AUDIT AND QUERY HISTORY
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

SELECT
    start_time,
    role_name,
    execution_status,
    error_code,
    query_type

FROM TABLE(
    SOUNDPULSE_DB.INFORMATION_SCHEMA.QUERY_HISTORY_BY_USER(
        RESULT_LIMIT => 500
    )
)

WHERE (
    query_text ILIKE '%LISTENER_TOKEN_MAP%'
    OR query_text ILIKE '%VW_LISTENER_PSEUDONYMIZED%'
    OR query_text ILIKE '%VW_BATCH_QUALITY%'
)

AND query_text NOT ILIKE '%QUERY_HISTORY_BY_USER%'

ORDER BY start_time DESC

LIMIT 20;

-- 12.8 - ANALYST ACCESS CONTROL
-- =====================================================

USE ROLE SECURITYADMIN;

SHOW GRANTS TO ROLE SOUNDPULSE_ANALYST;

SHOW GRANTS TO ROLE SOUNDPULSE_ENGINEER;

SHOW GRANTS OF ROLE SOUNDPULSE_ANALYST;

-- 12.8.1 - ROLE PRIVILEGES COMPARISON

SHOW GRANTS TO ROLE SOUNDPULSE_ANALYST

->> SHOW GRANTS TO ROLE SOUNDPULSE_ENGINEER

->> SELECT
        "grantee_name" AS role_name,
        "privilege" AS privilege_type,
        "granted_on" AS object_type,
        "name" AS object_name
    FROM $2

    UNION ALL

    SELECT
        "grantee_name",
        "privilege",
        "granted_on",
        "name"
    FROM $1

    ORDER BY 1, 3, 4;

-- =====================================================
-- 12.8.2 - GOVERNANCE ACCESS GRANTS
-- =====================================================

GRANT USAGE ON SCHEMA
SOUNDPULSE_DB.GOVERNANCE
TO ROLE SOUNDPULSE_ANALYST;

GRANT SELECT ON VIEW
SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_SIGNUPS_PROTECTED
TO ROLE SOUNDPULSE_ANALYST;

SHOW GRANTS TO ROLE SOUNDPULSE_ANALYST;

-- Optional analyst checks. Only the protected view should be readable.

-- USE ROLE SOUNDPULSE_ANALYST;

-- USE SECONDARY ROLES NONE;

-- USE WAREHOUSE SOUNDPULSE_WH;

-- SELECT
--     CURRENT_ROLE(),
--     COUNT(*) AS total_groups,
--     SUM(total_listeners) AS total_listeners,
--     MIN(total_listeners) AS smallest_group
-- FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_SIGNUPS_PROTECTED;

-- SELECT COUNT(*)
-- FROM SOUNDPULSE_DB.GOVERNANCE.LISTENER_TOKEN_MAP;

-- SELECT COUNT(*)
-- FROM SOUNDPULSE_DB.DBT_DEV.DIM_LISTENER;

-- SELECT COUNT(*)
-- FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_PSEUDONYMIZED;

-- SELECT COUNT(*)
-- FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_SIGNUPS_MONTHLY;

-- =====================================================
-- 12.9 - ENGINEERING ACCESS CONTROL
-- =====================================================

USE ROLE SECURITYADMIN;

GRANT USAGE ON WAREHOUSE SOUNDPULSE_WH
TO ROLE SOUNDPULSE_ENGINEER;

GRANT USAGE ON DATABASE SOUNDPULSE_DB
TO ROLE SOUNDPULSE_ENGINEER;

GRANT USAGE ON SCHEMA SOUNDPULSE_DB.RAW
TO ROLE SOUNDPULSE_ENGINEER;

GRANT USAGE ON SCHEMA SOUNDPULSE_DB.SILVER
TO ROLE SOUNDPULSE_ENGINEER;

GRANT USAGE ON SCHEMA SOUNDPULSE_DB.DBT_DEV
TO ROLE SOUNDPULSE_ENGINEER;

GRANT SELECT ON TABLE
SOUNDPULSE_DB.RAW.LISTENING_EVENTS
TO ROLE SOUNDPULSE_ENGINEER;

GRANT SELECT ON VIEW
SOUNDPULSE_DB.DBT_DEV.VW_BATCH_QUALITY
TO ROLE SOUNDPULSE_ENGINEER;

SHOW GRANTS TO ROLE SOUNDPULSE_ENGINEER;

-- Optional engineering checks. Token map access should be denied.

-- USE ROLE SOUNDPULSE_ENGINEER;

-- USE SECONDARY ROLES NONE;

-- USE WAREHOUSE SOUNDPULSE_WH;

-- SELECT
--     CURRENT_ROLE(),
--     COUNT(*) AS total_raw_events
-- FROM SOUNDPULSE_DB.RAW.LISTENING_EVENTS;

-- SELECT
--     batch_id,
--     received_records,
--     accepted_records,
--     rejected_records,
--     duplicate_records,
--     quality_status
-- FROM SOUNDPULSE_DB.DBT_DEV.VW_BATCH_QUALITY;

-- SELECT COUNT(*)
-- FROM SOUNDPULSE_DB.GOVERNANCE.LISTENER_TOKEN_MAP;

-- =====================================================
-- 12.10 - DYNAMIC DATA MASKING
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

USE DATABASE SOUNDPULSE_DB;

USE SCHEMA GOVERNANCE;

-- 12.10.1 - Listener ID Masking Policy

CREATE MASKING POLICY IF NOT EXISTS
    SOUNDPULSE_DB.GOVERNANCE.MP_LISTENER_ID

AS (val VARCHAR)

RETURNS VARCHAR ->

    CASE
        WHEN val IS NULL THEN NULL

        WHEN CURRENT_ROLE() = 'SYSADMIN'
            THEN val

        WHEN CURRENT_ROLE() = 'SOUNDPULSE_ENGINEER'
            THEN CONCAT('******', RIGHT(val, 3))

        ELSE '*********'
    END;

    SHOW MASKING POLICIES
IN SCHEMA SOUNDPULSE_DB.GOVERNANCE;

DESCRIBE MASKING POLICY
SOUNDPULSE_DB.GOVERNANCE.MP_LISTENER_ID;

-- 12.10.2 - Masking demonstration view

CREATE SECURE VIEW IF NOT EXISTS
    SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_MASKED

(
    listener_id WITH MASKING POLICY SOUNDPULSE_DB.GOVERNANCE.MP_LISTENER_ID,
    home_market,
    signup_month
)

AS
SELECT
    listener_id,
    home_market,
    DATE_TRUNC('MONTH', signup_date) AS signup_month
FROM SOUNDPULSE_DB.DBT_DEV.DIM_LISTENER;

DESCRIBE VIEW
SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_MASKED;

-- =====================================================
-- 12.10.3 - MASKING POLICY VALIDATION
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

SELECT
    CURRENT_ROLE() AS active_role,
    COUNT(*) AS total_records,
    COUNT(DISTINCT listener_id) AS distinct_ids
FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_MASKED;

EXECUTE USING POLICY_CONTEXT(
    CURRENT_ROLE => 'SOUNDPULSE_ENGINEER'
)
AS
SELECT
    COUNT(*) AS total_records,
    COUNT_IF(
        REGEXP_LIKE(listener_id, '[*]{6}[^*]{3}')
    ) AS partially_masked
FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_MASKED;

EXECUTE USING POLICY_CONTEXT(
    CURRENT_ROLE => 'SOUNDPULSE_ANALYST'
)
AS
SELECT
    COUNT(*) AS total_records,
    COUNT_IF(listener_id = '*********')
        AS fully_masked
FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_MASKED;

EXECUTE USING POLICY_CONTEXT(
    CURRENT_ROLE => 'SOUNDPULSE_AUDITOR'
)
AS
SELECT
    COUNT(*) AS total_records,
    COUNT_IF(listener_id = '*********')
        AS fully_masked
FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_MASKED;

-- =====================================================
-- 12.11 - ROW ACCESS POLICIES
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

SELECT
    home_market,
    COUNT(*) AS total_listeners,
    ROUND(
        COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (),
        2
    ) AS market_percentage

FROM SOUNDPULSE_DB.DBT_DEV.DIM_LISTENER

GROUP BY home_market

ORDER BY total_listeners DESC;

-- =====================================================
-- 12.11.1 - REGIONAL ACCESS ROLES
-- =====================================================

USE ROLE SECURITYADMIN;

CREATE ROLE IF NOT EXISTS SOUNDPULSE_ANALYST_BR
COMMENT = 'Regional analyst - Brazil';

CREATE ROLE IF NOT EXISTS SOUNDPULSE_ANALYST_US
COMMENT = 'Regional analyst - United States';

CREATE ROLE IF NOT EXISTS SOUNDPULSE_ANALYST_KR
COMMENT = 'Regional analyst - South Korea';

GRANT ROLE SOUNDPULSE_ANALYST_BR TO ROLE SYSADMIN;

GRANT ROLE SOUNDPULSE_ANALYST_US TO ROLE SYSADMIN;

GRANT ROLE SOUNDPULSE_ANALYST_KR TO ROLE SYSADMIN;

-- =====================================================
-- 12.11.2 - REGIONAL ACCESS MAPPING
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

CREATE TABLE IF NOT EXISTS
    SOUNDPULSE_DB.GOVERNANCE.ROLE_MARKET_ACCESS
(
    role_name VARCHAR NOT NULL,
    market_code VARCHAR NOT NULL,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Regional access mapping for row-level security';

MERGE INTO
    SOUNDPULSE_DB.GOVERNANCE.ROLE_MARKET_ACCESS AS target

USING (
    SELECT
        column1 AS role_name,
        column2 AS market_code
    FROM VALUES
        ('SOUNDPULSE_ANALYST_BR', 'BR'),
        ('SOUNDPULSE_ANALYST_US', 'US'),
        ('SOUNDPULSE_ANALYST_KR', 'KR')
) AS source

ON target.role_name = source.role_name
AND target.market_code = source.market_code

WHEN NOT MATCHED THEN
    INSERT (
        role_name,
        market_code,
        is_active
    )
    VALUES (
        source.role_name,
        source.market_code,
        TRUE
    );

    SELECT
    role_name,
    market_code,
    is_active,
    created_at
FROM SOUNDPULSE_DB.GOVERNANCE.ROLE_MARKET_ACCESS
ORDER BY market_code;

-- =====================================================
-- 12.11.3 - REGIONAL ROW ACCESS POLICY
-- =====================================================

CREATE ROW ACCESS POLICY IF NOT EXISTS
    SOUNDPULSE_DB.GOVERNANCE.RAP_HOME_MARKET

AS (p_market VARCHAR)

RETURNS BOOLEAN ->

    CURRENT_ROLE() = 'SYSADMIN'

    OR EXISTS (
        SELECT 1
        FROM SOUNDPULSE_DB.GOVERNANCE.ROLE_MARKET_ACCESS AS m
        WHERE m.role_name = CURRENT_ROLE()
          AND m.market_code = p_market
          AND m.is_active = TRUE
    );

SHOW ROW ACCESS POLICIES
IN SCHEMA SOUNDPULSE_DB.GOVERNANCE;

DESCRIBE ROW ACCESS POLICY
SOUNDPULSE_DB.GOVERNANCE.RAP_HOME_MARKET;

-- 12.11.4 - Create the protected view before issuing grants.

CREATE SECURE VIEW IF NOT EXISTS
    SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL
(
    listener_id WITH MASKING POLICY
        SOUNDPULSE_DB.GOVERNANCE.MP_LISTENER_ID,

    home_market,

    signup_month
)

WITH ROW ACCESS POLICY
    SOUNDPULSE_DB.GOVERNANCE.RAP_HOME_MARKET
    ON (home_market)

AS

SELECT
    listener_id,
    home_market,
    DATE_TRUNC('MONTH', signup_date) AS signup_month

FROM SOUNDPULSE_DB.DBT_DEV.DIM_LISTENER;

SELECT
    COUNT(*) AS total_records,
    COUNT(DISTINCT home_market) AS total_markets
FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL;

-- Stop if either policy is absent or inactive. Verify both names and column bindings.

SELECT
    policy_name,
    policy_kind,
    ref_entity_name,
    ref_column_name,
    policy_status

FROM TABLE(
    SOUNDPULSE_DB.INFORMATION_SCHEMA.POLICY_REFERENCES(
        REF_ENTITY_NAME =>
        'SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL',
        REF_ENTITY_DOMAIN => 'VIEW'
    )
);

-- Manual approval required after inspecting the policy bindings.
-- Uncomment only for the intended regional roles.

-- -- 12.11.5 - REGIONAL ACCESS GRANTS
-- -- =====================================================

-- USE ROLE SECURITYADMIN;

-- -- Warehouse access

-- GRANT USAGE ON WAREHOUSE SOUNDPULSE_WH
-- TO ROLE SOUNDPULSE_ANALYST_BR;

-- GRANT USAGE ON WAREHOUSE SOUNDPULSE_WH
-- TO ROLE SOUNDPULSE_ANALYST_US;

-- GRANT USAGE ON WAREHOUSE SOUNDPULSE_WH
-- TO ROLE SOUNDPULSE_ANALYST_KR;

-- -- Database access

-- GRANT USAGE ON DATABASE SOUNDPULSE_DB
-- TO ROLE SOUNDPULSE_ANALYST_BR;

-- GRANT USAGE ON DATABASE SOUNDPULSE_DB
-- TO ROLE SOUNDPULSE_ANALYST_US;

-- GRANT USAGE ON DATABASE SOUNDPULSE_DB
-- TO ROLE SOUNDPULSE_ANALYST_KR;

-- -- Governance schema access

-- GRANT USAGE ON SCHEMA SOUNDPULSE_DB.GOVERNANCE
-- TO ROLE SOUNDPULSE_ANALYST_BR;

-- GRANT USAGE ON SCHEMA SOUNDPULSE_DB.GOVERNANCE
-- TO ROLE SOUNDPULSE_ANALYST_US;

-- GRANT USAGE ON SCHEMA SOUNDPULSE_DB.GOVERNANCE
-- TO ROLE SOUNDPULSE_ANALYST_KR;

-- -- Regional secure view access

-- GRANT SELECT ON VIEW
-- SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL
-- TO ROLE SOUNDPULSE_ANALYST_BR;

-- GRANT SELECT ON VIEW
-- SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL
-- TO ROLE SOUNDPULSE_ANALYST_US;

-- GRANT SELECT ON VIEW
-- SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL
-- TO ROLE SOUNDPULSE_ANALYST_KR;

-- Run only after role assignment. Each role should see only its own market.

-- -- Regional security test - Brazil

-- USE ROLE SOUNDPULSE_ANALYST_BR;

-- USE SECONDARY ROLES NONE;

-- USE WAREHOUSE SOUNDPULSE_WH;

-- SELECT
--     CURRENT_ROLE() AS active_role,
--     home_market,
--     COUNT(*) AS total_records,
--     COUNT_IF(listener_id = '*********')
--         AS masked_records

-- FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL

-- GROUP BY home_market;

-- -- Regional security test - United States

-- USE ROLE SOUNDPULSE_ANALYST_US;

-- USE SECONDARY ROLES NONE;

-- USE WAREHOUSE SOUNDPULSE_WH;

-- SELECT
--     CURRENT_ROLE() AS active_role,
--     home_market,
--     COUNT(*) AS total_records,
--     COUNT_IF(listener_id = '*********')
--         AS masked_records

-- FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL

-- GROUP BY home_market;

-- -- Regional security test - South Korea

-- USE ROLE SOUNDPULSE_ANALYST_KR;

-- USE SECONDARY ROLES NONE;

-- USE WAREHOUSE SOUNDPULSE_WH;

-- SELECT
--     CURRENT_ROLE() AS active_role,
--     home_market,
--     COUNT(*) AS total_records,
--     COUNT_IF(listener_id = '*********')
--         AS masked_records

-- FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL

-- GROUP BY home_market;

-- SELECT
--     CURRENT_ROLE() AS active_role,
--     COUNT(*) AS unauthorized_records

-- FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL

-- WHERE home_market = 'BR';

-- Optional single-session test. Roll back on any error.

-- -- =====================================================
-- -- 12.11.6 - DYNAMIC ACCESS REVOCATION
-- -- =====================================================

-- USE ROLE SYSADMIN;

-- USE WAREHOUSE SOUNDPULSE_WH;

-- BEGIN TRANSACTION;

-- UPDATE SOUNDPULSE_DB.GOVERNANCE.ROLE_MARKET_ACCESS
-- SET is_active = FALSE
-- WHERE role_name = 'SOUNDPULSE_ANALYST_KR'
-- AND market_code = 'KR'
-- AND is_active = TRUE;

-- EXECUTE USING POLICY_CONTEXT(
--     CURRENT_ROLE => 'SOUNDPULSE_ANALYST_KR'
-- )
-- AS
-- SELECT
--     COUNT(*) AS visible_records
-- FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL;

-- ROLLBACK;

-- EXECUTE USING POLICY_CONTEXT(
--     CURRENT_ROLE => 'SOUNDPULSE_ANALYST_KR'
-- )
-- AS
-- SELECT
--     COUNT(*) AS visible_records
-- FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL;

-- =====================================================
-- 12.12 - FINAL SECURITY AUDIT
-- =====================================================

USE ROLE SYSADMIN;

USE WAREHOUSE SOUNDPULSE_WH;

SELECT
    policy_name,
    policy_kind,
    ref_entity_name,
    ref_column_name,
    policy_status

FROM TABLE(
    SOUNDPULSE_DB.INFORMATION_SCHEMA.POLICY_REFERENCES(
        REF_ENTITY_NAME =>
        'SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL',
        REF_ENTITY_DOMAIN => 'VIEW'
    )
);

SELECT
    table_name,
    table_owner,
    is_secure,
    created

FROM SOUNDPULSE_DB.INFORMATION_SCHEMA.VIEWS

WHERE table_schema = 'GOVERNANCE'

ORDER BY table_name;

SELECT
    role_name,
    market_code,
    is_active,

    CASE
        WHEN is_active = TRUE THEN 'ENABLED'
        ELSE 'DISABLED'
    END AS access_status

FROM SOUNDPULSE_DB.GOVERNANCE.ROLE_MARKET_ACCESS

ORDER BY market_code;

USE ROLE SECURITYADMIN;

SHOW GRANTS ON TABLE
SOUNDPULSE_DB.GOVERNANCE.LISTENER_TOKEN_MAP;

SHOW GRANTS ON TABLE
SOUNDPULSE_DB.GOVERNANCE.ROLE_MARKET_ACCESS;
