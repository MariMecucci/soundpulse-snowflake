# Synthetic source generation

Run from the repository root in Codespaces (Python 3.11+; standard library only):

```bash
python -m src.generate_data --events 50000 --seed 42
python -m unittest discover -s tests -v
```

Outputs in `data/generated/` (ignored by Git):

- `baseline/`: five CSV reference datasets and 50,000 unique JSONL playback records by default.
- `fixtures/duplicate_events.jsonl`: exact replay of one baseline event.
- `fixtures/invalid_events.jsonl`: five records with controlled validation failures.
- `fixtures/late_events.jsonl`: ten unique records with early event timestamps intended for later ingestion.
- `manifest.json`: counts, configuration and SHA-256 fingerprints.

Default scenario: 30 fictional artists, 60 releases, 300 tracks, 2,000 listeners, 2,400 subscription periods, 10 possible markets, 60 days starting 2026-10-01. Subscription end dates are exclusive, empty means open-ended. The JSON context holds device and market_code; batch ID and ingestion timestamps are added by the eventual RAW ingestion process, not by the generator.

The simulated behavior is not representative of actual music platform data. Reproduce with the same seed, parameters and Python runtime. Fixture validation tests confirm that the intentionally flawed examples are present; Snowflake rejection and incremental replay are not implemented by this generator.

Expected default counts: 50,000 baseline playback events; 1 replay, 5 invalid and 10 late fixture events. No cloud connection or external API is used. Generation and tests must run successfully before the phase is marked complete.
