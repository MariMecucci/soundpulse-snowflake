# Data model and contracts

## Source contracts
| Source | Grain | Required fields |
| --- | --- | --- |
| listening_events.jsonl | one playback event | event_id, listener_id, track_id, event_ts (UTC), played_ms, context.device, context.market_code; ingestion adds batch metadata |
| tracks.csv | one track | track_id, artist_id, release_id, title, genre, duration_ms |
| artists.csv | one fictional artist | artist_id, artist_name, origin_market |
| releases.csv | one release | release_id, release_title, release_date |
| listeners.csv | one synthetic listener | listener_id, home_market, signup_date |
| subscriptions.csv | one plan period per listener | listener_id, plan, valid_from, valid_to (exclusive or null) |

Use deterministic seed, stable IDs, UTC timestamps, fictional labels and configurable date range. Generate controlled duplicate, invalid and late-event fixtures separately from the clean baseline. Playback events should include a nested context object for device and market to exercise VARIANT extraction.

## Layer design
RAW: append-only event payloads with batch_id, source_file, source_row_number and loaded_at; staged CSV reference records.

SILVER: stg_listening_events, stg_tracks, stg_artists, stg_releases, stg_listeners, stg_subscriptions, rejected_events. Validate IDs, timestamp, allowed markets and device, numeric durations, referential integrity and subscription interval overlap. Resolve duplicate event IDs deterministically, retaining raw evidence. Reject playback duration outside [0, track duration] under this simplified event contract.

GOLD:
| Model | Grain | Key |
| --- | --- | --- |
| dim_track | one track | track_id |
| dim_artist | one artist | artist_id |
| dim_release | one release | release_id |
| dim_listener | one synthetic listener | listener_id |
| dim_date | one UTC calendar date | date_day |
| fct_playback | one accepted playback event | event_id |
| mart_daily_market_genre | day × market × genre | date_day, market_code, genre |
| mart_artist_performance | day × artist | date_day, artist_id |
| mart_pipeline_runs | one pipeline run | run_id |

Track joins to artist and release; fact joins to track, listener and date. Resolve subscription plan as of event_ts without fan-out; missing matches are flagged, not silently treated as paid. Use observed playback market rather than home market for market analytics.

## Metric definitions
- Playback events: count accepted unique event IDs. Qualified streams: played_ms >= 30000 (project convention, not a claim about platform reporting); generate tracks at least 30 seconds long.
- Active listeners: distinct listeners with at least one qualified stream in the selected interval; not additive across dates.
- Listening hours: sum played_ms / 3600000 across valid events.
- Early skip rate: valid events with played_ms < 30000 / all valid events.
- Completion rate: events reaching at least 90% of track duration / all valid events.
- Royalty scenario: qualified streams × explicitly hypothetical rate, currency and scenario; not actual payouts.
- Suspicious activity: rule-based signals for review, not proven fraud.
- Quality: accepted/rejected/duplicate counts, referential integrity, freshness and reconciliation with raw batches.

## Acceptance
Tests cover uniqueness, non-null, relationships, valid ranges, duplicate replay, late arrival, invalid records, no join fan-out and incremental/full-build reconciliation. See the [validation record](validation/release.md) for measured coverage. Royalty scenarios, suspicious activity and mart_pipeline_runs remain design proposals.

