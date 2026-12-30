"""Exercise dbt classification and marts offline using typed synthetic inputs."""
from pathlib import Path
from tempfile import TemporaryDirectory

import duckdb
from jinja2 import StrictUndefined
from jinja2.sandbox import SandboxedEnvironment
from sqlglot import transpile

from src.build_demo import aggregate
from src.generate_data import generate

env = SandboxedEnvironment(undefined=StrictUndefined)
env.globals.update(ref=lambda name: name, source=lambda schema, name: name)


def query(name, folder="models"):
    path = Path("soundpulse_dbt", folder, name + ".sql")
    rendered = env.from_string(path.read_text(encoding="utf-8")).render()
    return transpile(rendered, read="snowflake", write="duckdb")[0]


def check(db, root):
    generate(root)
    for name in ("listeners", "tracks", "subscriptions", "artists", "releases"):
        db.execute(f"CREATE TABLE stg_{name} AS SELECT * FROM read_csv_auto(?)",
                   [str(root / "baseline" / (name + ".csv"))])
    db.execute("ALTER TABLE stg_subscriptions ADD COLUMN invalid_end_date BOOLEAN DEFAULT FALSE")
    db.execute("""CREATE TABLE listening_events(
        batch_id INTEGER, source_file VARCHAR, source_row_number BIGINT,
        loaded_at INTEGER, payload JSON)""")
    db.execute("""CREATE VIEW parsed_events AS SELECT *,
        payload->>'event_id' AS event_id, payload->>'listener_id' AS listener_id,
        payload->>'track_id' AS track_id, TRY_CAST(payload->>'event_ts' AS TIMESTAMP) AS event_ts_utc,
        CAST(payload->>'played_ms' AS BIGINT) AS played_ms,
        payload->>'$.context.market_code' AS market_code, payload->>'$.context.device' AS device
        FROM listening_events""")
    for name in ("dim_artist", "dim_listener", "dim_track", "dim_release", "classified_events",
                 "stg_listening_events", "duplicate_events", "rejected_events", "fct_playback",
                 "mart_daily_market_genre", "mart_artist_performance", "mart_platform_overview"):
        db.execute(f"CREATE VIEW {name} AS " + query(name))
    for batch in range(3):
        folder = "baseline" if batch == 0 else "fixtures"
        for path in sorted((root / folder).glob("*.jsonl")):
            db.execute("""INSERT INTO listening_events SELECT ?, ?, row_number() OVER (), ?, json
                          FROM read_json_objects(?, format='newline_delimited')""",
                       [batch, path.name, batch, str(path)])
        counts = db.execute("""SELECT (SELECT COUNT(*) FROM listening_events),
            (SELECT COUNT(DISTINCT event_id) FROM fct_playback),
            (SELECT COUNT(*) FROM fct_playback), (SELECT COUNT(*) FROM rejected_events),
            (SELECT COUNT(*) FROM duplicate_events)""").fetchone()
        print("batch, raw, unique, accepted, rejected, duplicate", batch, *counts)
        expected = [(50000, 50000, 50000, 0, 0), (50016, 50010, 50010, 5, 1),
                    (50032, 50010, 50010, 10, 12)][batch]
        if counts != expected:
            raise ValueError((counts, expected))
        for path in Path("soundpulse_dbt/tests").glob("*.sql"):
            if batch and path.stem != "assert_mart_totals":
                continue
            failures = db.execute(query(path.stem, "tests")).fetchall()
            if failures:
                raise ValueError((path, failures))
        if batch == 0:
            rows = db.execute("""SELECT strftime(date_day, '%Y-%m'), market_code, genre,
                SUM(playback_events), SUM(qualified_streams), SUM(completed_streams), SUM(listening_ms)
                FROM mart_daily_market_genre GROUP BY 1,2,3 ORDER BY 1,2,3""").fetchall()
            if [list(r) for r in rows] != aggregate(root / "baseline"):
                raise ValueError("Dashboard differs from dbt market mart")


if __name__ == "__main__":
    with TemporaryDirectory() as work, duckdb.connect() as connection:
        check(connection, Path(work))
