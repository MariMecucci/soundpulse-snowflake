import json
import unittest
from src.build_demo import render


class ReportTests(unittest.TestCase):
    def test_snapshot(self):
        html = render()
        rows = json.loads(html.split("const rows=")[1].split(";")[0])
        self.assertEqual(len({tuple(r[:3]) for r in rows}), 120)
        self.assertEqual(len(rows), 120)
        self.assertEqual([sum(r[i] for r in rows) for i in range(3, 7)],
                         [50000, 41065, 25228, 6841651290])
        for _, _, _, plays, streams, completed, ms in rows:
            self.assertTrue(0 < completed <= streams <= plays)
            self.assertGreaterEqual(ms, 30000 * streams)
        self.assertNotIn("listener_id", html)
        self.assertNotIn("event_id", html)
