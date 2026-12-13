# Silver reference quality — observed validation

Date: 2026-12-13. Evidence: repository owner's Snowsight screenshots, not an independent execution.

Five conventional staging views were listed in SOUNDPULSE_DB.SILVER: STG_ARTISTS, STG_LISTENERS, STG_RELEASES, STG_SUBSCRIPTIONS and STG_TRACKS, owned by SYSADMIN.

The query in sql/05_silver_reference.sql returned 10 rows, all PASS with zero violations. Checks: ARTISTS_INVALID_OR_DUPLICATE, LISTENERS_INVALID_OR_DUPLICATE, RELEASES_INVALID_OR_DUPLICATE, SUBSCRIPTION_DUPLICATE_KEYS, SUBSCRIPTION_INVALID_FIELDS, SUBSCRIPTION_LISTENER_ORPHANS, SUBSCRIPTION_OVERLAPS, TRACKS_INVALID_OR_DUPLICATE, TRACK_ARTIST_ORPHANS and TRACK_RELEASE_ORPHANS. Observed duration: 2.3 seconds (not a benchmark).

These checks validate reference data under the defined rules. Event-level subscription coverage, event rejection, duplicate replay, late arrivals, Gold and dbt are not validated by this report.
