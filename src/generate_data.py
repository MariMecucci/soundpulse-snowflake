"""Deterministic synthetic music-streaming source generator (stdlib only)."""
import argparse
import csv
import hashlib
import json
import random
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

MARKETS = ("BR", "KR", "US", "GB", "JP", "FR", "DE", "MX", "CA", "AU")
GENRES = ("K-pop", "Pop", "R&B", "Dance", "Hip-hop", "Indie")
DEVICES = ("mobile", "desktop", "tablet", "smart_speaker")


def write_csv(path, rows):
    with path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def write_jsonl(path, rows):
    with path.open("w", encoding="utf-8", newline="\n") as f:
        for row in rows:
            f.write(json.dumps(row, sort_keys=True, ensure_ascii=False) + "\n")


def generate(output, seed=42, events=50000, start=date(2026, 10, 1), days=60):
    if events < 1 or days < 2:
        raise ValueError("events must be positive and days must be at least 2")
    rng = random.Random(seed)
    output = Path(output)
    output.mkdir(parents=True, exist_ok=True)
    baseline = output / "baseline"
    fixtures = output / "fixtures"
    baseline.mkdir(exist_ok=True)
    fixtures.mkdir(exist_ok=True)
    artists = [
        {"artist_id": f"ART_{i:03}", "artist_name": f"Fictional Artist {i:02}",
         "origin_market": "KR" if i <= 10 else rng.choice(MARKETS)}
        for i in range(1, 31)
    ]
    releases, tracks = [], []
    for i, artist in enumerate(artists, 1):
        genre = "K-pop" if i <= 10 else rng.choice(GENRES[1:])
        for j in range(2):
            rid = f"REL_{len(releases)+1:03}"
            releases.append({"release_id": rid, "release_title": f"Fictional Release {rid}",
                             "release_date": (start - timedelta(days=rng.randint(1, 365))).isoformat()})
            for k in range(5):
                tid = f"TRK_{len(tracks)+1:04}"
                tracks.append({"track_id": tid, "artist_id": artist["artist_id"],
                               "release_id": rid, "title": f"Fictional Track {tid}",
                               "genre": genre, "duration_ms": rng.randint(120, 300)*1000})
    listeners, subscriptions = [], []
    for i in range(1, 2001):
        lid = f"USR_{i:05}"
        signup = start - timedelta(days=rng.randint(1, 365))
        market = rng.choice(MARKETS)
        listeners.append({"listener_id": lid, "home_market": market, "signup_date": signup.isoformat()})
        if i % 5 == 0:
            switch = start + timedelta(days=days//2)
            subscriptions.extend([
                {"listener_id": lid, "plan": "Free", "valid_from": signup.isoformat(), "valid_to": switch.isoformat()},
                {"listener_id": lid, "plan": "Premium", "valid_from": switch.isoformat(), "valid_to": ""},
            ])
        else:
            subscriptions.append({"listener_id": lid, "plan": rng.choice(("Free", "Premium")),
                                  "valid_from": signup.isoformat(), "valid_to": ""})
    for name, rows in (("artists", artists), ("releases", releases), ("tracks", tracks),
                       ("listeners", listeners), ("subscriptions", subscriptions)):
        write_csv(baseline / (name + ".csv"), rows)

    epoch = datetime.combine(start, datetime.min.time(), tzinfo=timezone.utc)
    def playback(i, offset=None):
        listener = rng.choice(listeners)
        track = rng.choice(tracks)
        duration = track["duration_ms"]
        p = rng.random()
        played = (rng.randint(0, 29999) if p < .18 else
                  rng.randint(duration*9//10, duration) if p < .68 else
                  rng.randint(30000, duration*9//10-1))
        seconds = rng.randrange(days*86400) if offset is None else offset
        return {"event_id": f"EVT_{i:08}", "listener_id": listener["listener_id"],
                "track_id": track["track_id"],
                "event_ts": (epoch+timedelta(seconds=seconds)).isoformat().replace("+00:00", "Z"),
                "played_ms": played, "context": {
                    "device": rng.choice(DEVICES),
                    "market_code": listener["home_market"] if rng.random() < .92 else rng.choice(MARKETS)}}
    rows = [playback(i) for i in range(1, events+1)]
    write_jsonl(baseline / "listening_events.jsonl", rows)
    duplicate = dict(rows[0])
    invalid = [
        {**rows[0], "event_id": "BAD_DURATION", "played_ms": -1},
        {**rows[0], "event_id": "BAD_TRACK", "track_id": "UNKNOWN"},
        {**rows[0], "event_id": "BAD_TIMESTAMP", "event_ts": "not-a-date"},
        {**rows[0], "event_id": "BAD_LISTENER", "listener_id": "UNKNOWN"},
        {**rows[0], "event_id": "BAD_MARKET", "context": {**rows[0]["context"], "market_code": "XX"}},
    ]
    late = [playback(events+i, offset=i*60) for i in range(1, 11)]
    write_jsonl(fixtures / "duplicate_events.jsonl", [duplicate])
    write_jsonl(fixtures / "invalid_events.jsonl", invalid)
    write_jsonl(fixtures / "late_events.jsonl", late)
    paths = sorted([*baseline.glob("*.csv"), *baseline.glob("*.jsonl"), *fixtures.glob("*.jsonl")])
    counts = {"artists": len(artists), "releases": len(releases), "tracks": len(tracks),
              "listeners": len(listeners), "subscriptions": len(subscriptions), "playback_events": len(rows),
              "duplicate_fixture": 1, "invalid_fixture": len(invalid), "late_fixture": len(late)}
    manifest = {"synthetic": True, "seed": seed, "start": start.isoformat(), "days": days,
                "counts": counts, "files": {str(p.relative_to(output)): hashlib.sha256(p.read_bytes()).hexdigest() for p in paths}}
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True)+"\n", encoding="utf-8")
    return manifest


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=Path("data/generated"))
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--events", type=int, default=50000)
    parser.add_argument("--start", type=date.fromisoformat, default=date(2026, 10, 1))
    parser.add_argument("--days", type=int, default=60)
    args = parser.parse_args()
    print(json.dumps(generate(args.output, args.seed, args.events, args.start, args.days)["counts"], indent=2))
