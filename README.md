# SOUNDPULSE — Global Music Data Platform

**Snowflake · Python · SQL · dbt · Data Reliability · CI/CD**

SOUNDPULSE is a portfolio data platform for a fictional international music streaming business. It is designed to turn synthetic playback events, music catalog and subscription data into reliable analytical models for K-pop, pop, R&B and other genres.

> Status: architecture and data contracts documented; browser-based development environment verified. Synthetic source generation verified in Codespaces (50,000 playback events, 7 passing unit tests). Snowflake infrastructure verified in Snowsight (standard X-Small warehouse, monitored compute, four project schemas and internal stage). RAW baseline ingestion verified in Snowsight (54,790 records, 7/7 reconciliation checks). Silver reference and baseline event processing verified in Snowsight (10/10 reference checks and 9/9 event checks; 50,000 accepted unique events). Gold SQL prototype added; execution pending. External connector authentication, dbt, incremental fixtures and dashboard remain pending.

## Business questions
- Which genres and releases drive qualified streams across markets?
- How do listening hours, early skips and completion rates vary?
- Can repeated and late-arriving events be handled without double counting?
- Can business metrics be reconciled with raw inputs and traced to validated models?
- Can the public demo remain usable after a temporary Snowflake trial ends?

## Proposed architecture
```mermaid
flowchart LR
 A[Synthetic JSONL and CSV] --> B[Snowflake RAW]
 B --> C[SILVER validated events]
 C --> D[GOLD dimensional models]
 D --> E[Versioned aggregate snapshots]
 E --> F[Public Streamlit dashboard]
```

## Design documents
- [Architecture and engineering decisions](docs/architecture.md)
- [Data model, contracts and metric definitions](docs/data-model.md)
- [Implementation roadmap and acceptance criteria](docs/project-plan.md)
- [Observed Snowflake infrastructure evidence](docs/validation/snowflake-infrastructure.md)
- [Observed RAW ingestion evidence](docs/validation/raw-ingestion.md)
- [Silver reference model and quality gate](sql/05_silver_reference.sql)
- [Observed Silver reference evidence](docs/validation/silver-reference.md)
- [Observed Silver event evidence](docs/validation/silver-events.md)
- [Gold dimensional models and quality gate](sql/07_gold_analytics.sql)

## Generate synthetic sources

```bash
python -m src.generate_data --events 50000 --seed 42
python -m unittest discover -s tests -v
```

See [source generation and fixture contracts](data/README.md) and [observed validation evidence](docs/validation/source-generation.md). Generated files are intentionally excluded from Git.

## Planned stack and constraints
Python, Snowflake SQL, Snowpark, dbt Core, GitHub Actions, DuckDB and Streamlit. Development takes place in the browser using Codespaces and Snowsight. The goal is zero financial spending and no local installations; Snowflake trial availability and free hosting limits apply. Real Snowflake access requires secure authentication. The public demo will not expose Snowflake credentials.

All business data will be synthetic. This is not affiliated with Spotify or any real artist, label or platform. No actual stream counts, royalties or fraud findings are claimed.

## License
MIT — see [LICENSE](LICENSE).
