# Architecture — proposed design (v0.1)

## Context and boundaries
SOUNDPULSE models a fictional global music streaming service, including K-pop, pop and R&B. All events, listeners, artists, subscriptions and financial assumptions are synthetic. No external music API, audio files or real user data are required. No real Snowflake execution has been performed yet.

## Data flow
```mermaid
flowchart TD
 A[Seeded Python generator] --> B[JSONL events and CSV reference data]
 B --> C[Snowflake internal stage]
 C --> D[RAW immutable batch records / VARIANT]
 D --> E[SILVER typed, deduplicated, quarantined]
 E --> F[GOLD facts, dimensions and marts]
 F --> G[Approved aggregate snapshots]
 G --> H[Public Streamlit / DuckDB demo]
 F --> I[Authenticated private validation]
 D --> J[Run audit and quality checks]
 E --> J
 F --> J
 J --> G
```

## Decisions
- Batch ingestion of simulated event streams, not real-time streaming. Internal stages and COPY INTO will provide a reproducible initial ingestion path.
- Preserve raw payload, source file, batch ID and ingestion timestamp. Parse nested payloads in Silver with Snowflake SQL; quarantine invalid records with reason codes.
- Use dbt Core for dependency-managed SQL models and data tests. Use Snowpark for a bounded, justified transformation experiment rather than duplicating SQL models.
- Incremental MERGE keyed by event_id; retain deterministic winner for duplicates, use a bounded lookback or explicit batch replay for late-arriving records. Reconcile with a full rebuild.
- Gold exposes only documented aggregate metrics and dimensional models. No unrestricted public Snowflake access.
- Public demo uses versioned synthetic aggregate snapshots with provenance, date and source mode. A private authenticated run is required before claiming real Snowflake integration.
- CI runs offline tests without credentials. Live deployment/validation is manual initially; automated Snowflake deployment is optional only after secure noninteractive authentication is established.

## Reliability and costs
Use a small warehouse with auto-suspend, resource monitor where applicable, manually bounded workloads, no continuously running tasks. Track credits and query history. Native telemetry and serverless features are optional, consume credits, and are not fully covered by warehouse resource monitors. Audit batch ID, row counts, duration, validation outcomes and error summaries; never log credentials. Use least-privilege roles for deployment, ingestion and read-only analytics.

## Execution constraints
Browser-only development in GitHub Codespaces and Snowsight; public UI via Streamlit Community Cloud subject to free limits. No paid APIs or payment card. Trial access is temporary and eligibility/balance must be verified before live work. Stop Codespaces when idle. Keep credentials out of Git and public apps. Python version and dependencies to be validated before pinning.
