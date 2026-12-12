import csv
import json
import tempfile
import unittest
from datetime import datetime
from pathlib import Path

from src.generate_data import generate, MARKETS, DEVICES


def csv_rows(path):
    with path.open(encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def json_rows(path):
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()]


class GeneratorTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.manifest = generate(self.root / "a", events=500)
        self.base = self.root / "a" / "baseline"
        self.fixtures = self.root / "a" / "fixtures"
        self.events = json_rows(self.base / "listening_events.jsonl")

    def test_reproducibility(self):
        other = generate(self.root / "b", events=500)
        self.assertEqual(self.manifest, other)

    def test_counts(self):
        c = self.manifest["counts"]
        self.assertEqual((c["artists"], c["releases"], c["tracks"], c["listeners"],
                          c["subscriptions"], c["playback_events"]), (30,60,300,2000,2400,500))
        self.assertEqual(len(self.events), 500)

    def test_unique_event_ids(self):
        self.assertEqual(len({e["event_id"] for e in self.events}), len(self.events))

    def test_foreign_keys_and_ranges(self):
        tracks = {t["track_id"]: t for t in csv_rows(self.base / "tracks.csv")}
        artists = {a["artist_id"] for a in csv_rows(self.base / "artists.csv")}
        releases = {r["release_id"] for r in csv_rows(self.base / "releases.csv")}
        listeners = {l["listener_id"] for l in csv_rows(self.base / "listeners.csv")}
        for t in tracks.values():
            self.assertIn(t["artist_id"], artists)
            self.assertIn(t["release_id"], releases)
        for e in self.events:
            self.assertIn(e["listener_id"], listeners)
            self.assertIn(e["track_id"], tracks)
            self.assertLessEqual(0, e["played_ms"])
            self.assertLessEqual(e["played_ms"], int(tracks[e["track_id"]]["duration_ms"]))
            self.assertIn(e["context"]["market_code"], MARKETS)
            self.assertIn(e["context"]["device"], DEVICES)
            self.assertIsNotNone(datetime.fromisoformat(e["event_ts"]).tzinfo)

    def test_subscription_as_of_no_fanout(self):
        subscriptions = {}
        for s in csv_rows(self.base / "subscriptions.csv"):
            subscriptions.setdefault(s["listener_id"], []).append(s)
        for e in self.events:
            day = e["event_ts"][:10]
            matching = [s for s in subscriptions[e["listener_id"]] if s["valid_from"] <= day
                        and (not s["valid_to"] or day < s["valid_to"])]
            self.assertEqual(len(matching), 1)

    def test_fixtures_are_separate(self):
        dup = json_rows(self.fixtures / "duplicate_events.jsonl")
        self.assertEqual(dup, self.events[:1])
        bad = json_rows(self.fixtures / "invalid_events.jsonl")
        self.assertEqual(len(bad), 5)
        self.assertEqual(bad[0]["played_ms"], -1)
        self.assertEqual(bad[1]["track_id"], "UNKNOWN")
        self.assertEqual(bad[2]["event_ts"], "not-a-date")
        self.assertEqual(bad[3]["listener_id"], "UNKNOWN")
        self.assertEqual(bad[4]["context"]["market_code"], "XX")
        late = json_rows(self.fixtures / "late_events.jsonl")
        self.assertEqual(len(late), 10)
        self.assertTrue({e["event_id"] for e in late}.isdisjoint(e["event_id"] for e in self.events))
        self.assertTrue(all(e["event_ts"][:10] == self.manifest["start"] for e in late))

    def test_invalid_parameters(self):
        with self.assertRaises(ValueError):
            generate(self.root / "invalid", events=0)


if __name__ == "__main__":
    unittest.main()
