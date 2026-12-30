-- Independent, read-only checks for the existing Snowsight environment.
-- Select the appropriate role in Snowsight and run each section separately.
-- 08-10. DBT_DEV owner. Compare the count and uniqueness before interpreting totals.
SELECT COUNT(*) AS raw_events FROM SOUNDPULSE_DB.RAW.LISTENING_EVENTS;
SELECT COUNT(*) AS accepted, COUNT(DISTINCT event_id) AS unique_events
FROM SOUNDPULSE_DB.DBT_DEV.FCT_PLAYBACK;
SELECT batch_id, received_records, accepted_records, rejected_records,
       duplicate_records, quality_status,
       received_records - (accepted_records + rejected_records + duplicate_records) AS difference
FROM SOUNDPULSE_DB.DBT_DEV.VW_BATCH_QUALITY ORDER BY batch_id;

-- 11-12. Review grants and policy bindings with an authorized governance role.
SHOW GRANTS ON TABLE SOUNDPULSE_DB.GOVERNANCE.LISTENER_TOKEN_MAP;
SHOW GRANTS ON TABLE SOUNDPULSE_DB.GOVERNANCE.ROLE_MARKET_ACCESS;
SELECT policy_name, policy_kind, ref_entity_name, policy_status
FROM TABLE(SOUNDPULSE_DB.INFORMATION_SCHEMA.POLICY_REFERENCES(
    REF_ENTITY_NAME => 'SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL',
    REF_ENTITY_DOMAIN => 'VIEW'));

-- Repeat with BR, US and KR analyst roles separately and secondary roles disabled.
-- Expect only the assigned market, all IDs masked and zero unauthorized rows.
WITH expected AS (
    SELECT CASE CURRENT_ROLE()
        WHEN 'SOUNDPULSE_ANALYST_BR' THEN 'BR'
        WHEN 'SOUNDPULSE_ANALYST_US' THEN 'US'
        WHEN 'SOUNDPULSE_ANALYST_KR' THEN 'KR' END AS market
)
SELECT CURRENT_ROLE() AS active_role, COUNT(*) AS visible_rows,
       SUM(IFF(e.market IS NOT NULL AND v.home_market = e.market, 0, 1)) AS unauthorized_rows,
       SUM(IFF(v.listener_id = '*********', 0, 1)) AS unmasked_rows
FROM SOUNDPULSE_DB.GOVERNANCE.VW_LISTENER_REGIONAL v CROSS JOIN expected e;

-- 13. Automation owner. Inspect latest audit and current backlog separately.
SELECT execution_time, source_records, target_records, pending_records, duplicate_records,
       mismatched_records, validation_status, pipeline_health
FROM SOUNDPULSE_DB.AUTOMATION.VW_CDC_MONITORING
ORDER BY execution_time DESC LIMIT 10;
SELECT COUNT(*) AS pending_now FROM SOUNDPULSE_DB.AUTOMATION.STRM_CDC_TEST_EVENTS;
