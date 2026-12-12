# Synthetic source generation — validation evidence

Date: 2026-12-12. Environment: GitHub Codespaces, Python 3.14.2. Evidence: repository owner's terminal screenshots supplied during development; not an independently rerun integration test.

The default generator ran with seed 42 and a 60-day scenario starting 2026-10-01. The observed manifest reported 30 artists, 60 releases, 300 tracks, 2,000 listeners, 2,400 subscription periods, 50,000 baseline playback events, one duplicate fixture, five invalid fixtures and ten late events. All nine data files were present. SHA-256 fingerprints were recorded by the generator in its manifest.

Command: `python -m unittest discover -s tests -v`.

Observed summary: `Ran 7 tests in 0.234s`, `OK`, `Exit code: 0`.

Tests cover generation counts, reproducibility, unique IDs, foreign keys and ranges, subscription as-of matching, fixture separation and invalid parameters. Unit tests use smaller samples; the manifest confirms the reported full-scale generation counts, not exhaustive quality validation of every generated record.

No Snowflake ingestion, SQL transformation, live connection or public dashboard is validated at this stage. Generated files are excluded from Git; reproduce using the documented commands.
