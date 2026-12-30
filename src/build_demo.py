"""Build a portable report from the fixed synthetic baseline only."""
import csv
import json
from collections import defaultdict
from pathlib import Path
from tempfile import TemporaryDirectory

from src.generate_data import generate


def aggregate(baseline):
    with (baseline / "tracks.csv").open(encoding="utf-8") as f:
        tracks = {t["track_id"]: t for t in csv.DictReader(f)}
    seen = set()
    groups = defaultdict(lambda: [0, 0, 0, 0])
    with (baseline / "listening_events.jsonl").open(encoding="utf-8") as f:
        for line in f:
            event = json.loads(line)
            track = tracks[event["track_id"]]
            ms, duration = event["played_ms"], int(track["duration_ms"])
            if event["event_id"] in seen or not 0 <= ms <= duration:
                raise ValueError("Invalid baseline event")
            seen.add(event["event_id"])
            key = (event["event_ts"][:7], event["context"]["market_code"], track["genre"])
            row = groups[key]
            row[0] += 1
            row[1] += int(ms >= 30000)
            row[2] += int(10 * ms >= 9 * duration)
            row[3] += ms
    return [[*key, *groups[key]] for key in sorted(groups)]


def render():
    with TemporaryDirectory() as work:
        generate(Path(work))
        rows = aggregate(Path(work) / "baseline")
    if sum(r[3] for r in rows) != 50000:
        raise ValueError("Event total does not reconcile")
    template = Path(__file__).resolve().parents[1] / "dashboard" / "template.html"
    return template.read_text(encoding="utf-8").replace("__ROWS__", json.dumps(rows))


if __name__ == "__main__":
    Path("SoundPulse.html").write_text(render(), encoding="utf-8")
