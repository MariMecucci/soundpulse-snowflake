# Architecture and engineering decisions

## Where a playback becomes a metric

A deterministic Python generator writes event JSONL and reference CSVs. Batch metadata in Snowflake RAW preserves the original payload and the combination of batch, file and source row. The SQL Silver and Gold views and the dbt DAG provide separate paths over the same source layer.

```mermaid
flowchart TD
  R[RAW payload] --> P[Typed event and lineage]
  P --> S[Subscription at playback time]
  S --> V{Valid record?}
  V -->|No| Q[Rejection reason]
  V -->|Yes| W{First valid event ID?}
  W -->|No| D[Duplicate]
  W -->|Yes| F[Playback fact]
  F --> M[Daily markets and genres]
  F --> A[Daily artists]
  F --> O[Platform overview]
```

- The [classifier](../soundpulse_dbt/models/classified_events.sql) accepts exactly one subscription covering the event date. The end date is exclusive. Missing or overlapping matches are rejected.
- Valid records take precedence over invalid copies. Load time and lineage break ties. A late event retains its original UTC day.
- Skip and completion rates use additive numerators and denominators. Distinct qualified listeners must be recomputed over the requested scope.
- The versioned dbt models use views. Re-evaluating all inputs makes replay behavior easy to compare at this scale. A separate Snowsight lab demonstrates Streams and Tasks on test tables. It does not feed the public dashboard.
- The report ships monthly aggregates from Python. DuckDB executes translated dbt SQL independently to check every aggregate. This keeps the demo available without hosting, credentials or a running warehouse. A hosted Streamlit application remains optional.

## Operational boundaries

Use a small auto-suspending warehouse for private work. Check task state and actual metering before leaving a sandbox unattended. Keep raw payloads, listener identifiers, mapping tables, profiles and connection details out of public exports. The GitHub workflow runs offline checks only. See [validation](validation/release.md) for the scope of each result.
