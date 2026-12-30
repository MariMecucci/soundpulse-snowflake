# SoundPulse · Music streaming analytics

**Snowflake · dbt · Python · DuckDB · GitHub Actions**

How many streams count if a listener skips a song, an event arrives late, or the same file lands twice? SoundPulse follows each synthetic playback from source records to reconciled metrics across ten markets and six genres.

**[Download the interactive report](SoundPulse.html)** · [Architecture](docs/architecture.md) · [Validation record](docs/validation/release.md) · [Data contracts](docs/data-model.md)

Open the HTML file in a browser after downloading it from GitHub. Filter by period, playback market or genre. All data is embedded as monthly aggregates. The report works offline after Snowflake trial expiry.

| Baseline metric | Result |
| --- | ---: |
| Playback events | 50,000 |
| Qualified streams (≥30 seconds) | 41,065 |
| Listening hours | 1,900.5 |
| Early skips | 17.87% |
| Completion (≥90% of track) | 50.46% |

The seeded simulation covers October 1 through November 29, 2026 UTC. K-pop accounts for 13,689 qualified streams. Catalog mix and random sampling drive these results. They describe a fictional service.

## Architecture

```mermaid
flowchart TD
  A[Python generator] --> B[JSONL and CSV]
  B --> C[Snowflake stage and RAW]
  C --> D[dbt staging and event classification]
  D --> E[Rejected and duplicate events]
  D --> F[Accepted playback fact]
  F --> G[Market, artist and platform marts]
  B --> H[Python aggregate snapshot]
  H --> I[Offline dashboard]
  B --> J[DuckDB replay of dbt SQL]
  J --> K[Compare all 120 groups]
  H --> K
```

## Reproduce locally or in Codespaces

Use Python 3.12 from the repository root. The report and unit tests use only the standard library.

```bash
python -m unittest discover -s tests -v
python -m src.build_demo
```

To exercise the analytical SQL and replay checks, use a fresh virtual environment.

```bash
python -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-ci.txt
python -m src.check_warehouse
```

The [workflow](.github/workflows/ci.yml) also parses the dbt project with a placeholder profile, checks SQL syntax and verifies the committed report. CI has no Snowflake credentials or deployment step.

## Snowflake implementation

1. [Generate synthetic inputs](data/README.md) with `python -m src.generate_data --events 50000 --seed 42`. Load only the baseline before running fixed-count checks.
2. Review the [warehouse setup](docs/validation/snowflake-infrastructure.md) and [RAW load](docs/validation/raw-ingestion.md). Run the numbered setup and ingestion scripts in a dedicated sandbox.
3. Follow the SQL path through [Silver reference](sql/05_silver_reference.sql), [Silver events](sql/06_silver_events.sql) and [Gold](sql/07_gold_analytics.sql), or use [dbt](soundpulse_dbt) against those RAW sources in a separate target schema.
4. See the [validation guide](docs/validation/release.md) for private dbt execution, regional access checks, CDC evidence and warehouse credit review. The later Snowsight labs require existing objects.

## Snowflake lab guide

Run individual sections in a sandbox. Review grants and fixture writes first. The [validation record](docs/validation/release.md) lists prerequisites and separates local tests from live observations.

| Step | What to inspect |
| --- | --- |
| [08 · dbt setup](sql/08_dbt_setup.sql) | Prepare the development schema before building models |
| [09 · Incremental validation](sql/09_incremental_validation.sql) | Compare a separately provisioned incremental fact to the full view |
| [10 · Observability](sql/10_observability.sql) | Reconcile received, accepted, rejected and duplicate rows per batch |
| [11 · RBAC](sql/11_security_rbac.sql) | Review analyst, engineer and auditor privileges |
| [12 · Governance](sql/12_data_governance.sql) | Inspect pseudonyms, suppressed groups, masking and regional access |
| [13 · Automation](sql/13_automation_orchestration.sql) | Trace CDC changes through a MERGE and a validation task |
| [14 · Performance and credits](sql/14_performance_cost_optimization.sql) | Inspect slow queries and warehouse metering |
| [15 · Final counts](sql/15_final_validation.sql) | Confirm the first fixture load and CDC test backlog |

In the recorded Snowflake run, 50,016 raw rows produced 50,010 accepted plays with 50,010 distinct IDs. The offline dashboard intentionally uses the clean 50,000-event baseline.

[Project scope](docs/project-plan.md) · [Source evidence](docs/validation/source-generation.md) · [Silver reference checks](docs/validation/silver-reference.md) · [Silver event checks](docs/validation/silver-events.md)

All source data is synthetic. No affiliation with a streaming service or artist. [MIT license](LICENSE).
