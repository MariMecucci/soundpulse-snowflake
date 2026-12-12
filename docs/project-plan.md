# Project plan — SOUNDPULSE

Goal: demonstrate an end-to-end Snowflake data engineering workflow for a fictional music streaming business, with a public dashboard that can survive trial expiry. All implementation is browser-based and free-first.

| Phase | Weight | Exit criteria |
| --- | ---: | --- |
| 1 Repository | 5% | public repository with README, license and ignore rules |
| 2 Online environment | 5% | Codespaces terminal, Python, Git and origin verified |
| 3 Architecture and model | 5% | versioned architecture, data contracts, metrics and scope |
| 4 Synthetic sources | 10% | deterministic generator, fixtures and passing tests |
| 5 Snowflake setup | 5% | verified trial, authenticated session, warehouse and roles |
| 6 RAW ingestion | 10% | real staged load with row-count evidence |
| 7 Transformation and dbt | 15% | verified Silver and Gold models and dbt tests |
| 8 Incremental processing | 10% | replay and late-arrival correctness verified |
| 9 Reliability and security | 10% | audit, quality, least privilege and cost evidence |
| 10 CI/CD | 10% | successful offline CI; live automation only if securely feasible |
| 11 Dashboard | 10% | working public snapshot-backed app and documented private connection path |
| 12 Validation and publication | 5% | reproducible docs, evidence, public link and limitations |

Weights are planning estimates, not measured time. As of 2026-12-12, phases 1–6 are complete under the baseline ingestion milestone. See [RAW ingestion evidence](validation/raw-ingestion.md). See [source generation evidence](validation/source-generation.md) and [Snowflake infrastructure evidence](validation/snowflake-infrastructure.md). Connector authentication remains pending; baseline ingestion was performed through Snowsight; dedicated least-privilege runtime roles are part of the reliability phase. No external API token or card is needed for the planned demo; Snowflake authentication is still required for real execution. No paid service is authorized.
