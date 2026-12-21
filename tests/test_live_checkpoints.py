"""Synthetic worksheets exercise validation and reporting only."""

import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import live_checkpoints as live  # noqa: E402


def fixture():
    run = live.worksheet()
    run.update(dict.fromkeys(live.CONTEXT, "fixture"))
    run.update(client="Forever", layout="Classic", version="base", scale=1)
    for row, at in zip(run["checkpoints"], (0, 3, 5, 40, 50, 60, 65, 365, 1925, 1932)):
        row.update(elapsed_s=at, process_mib=1024, ForeverFlip_kib=128, GoldCapped_kib="unloaded")
        if row["step"] in live.SCANS:
            row.update(complete=True, rows=100, workload="set A", duration_s=2)
    return run


class LiveCheckpoints(unittest.TestCase):
    def test_new_never_overwrites_or_invents_a_measurement(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "run.json"
            live.main(["new", str(path)])
            template = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(len(template["checkpoints"]), 10)
            for row in template["checkpoints"]:
                self.assertTrue(all(row[key] is None for key in live.MEMORY))
            with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
                live.main(["new", str(path)])
            self.assertEqual(template, json.loads(path.read_text(encoding="utf-8")))
            path.write_text(json.dumps(fixture()), encoding="utf-8-sig")
            with contextlib.redirect_stdout(io.StringIO()) as out:
                live.main(["report", str(path)])
            self.assertIn("idle_31m", out.getvalue())

    def test_missing_and_unloaded_are_distinct_from_zero_in_both_reports(self):
        before, after = fixture(), fixture()
        after["version"] = "next"
        after["checkpoints"][3].update(process_mib=1026, ForeverFlip_kib=127.5, duration_s=1, lua_mib=10)
        before["checkpoints"][3]["ForeverFlip_Shared_kib"] = 0
        after["checkpoints"][3]["ForeverFlip_Shared_kib"] = 0
        self.assertIn("base -> next", live.report(before, after))
        self.assertIn("100\t-1.00\t+2.00\tNA\t-0.50\tNA\t+0.00\tunloaded", live.report(before, after))
        self.assertIn("128\tNA\t0\tunloaded", live.report(before))

    def test_different_workloads_and_incomplete_scans_never_produce_deltas(self):
        for key in live.CONTEXT:
            after = fixture()
            after[key] = 0.9 if key == "scale" else "changed"
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, key):
                live.report(fixture(), after)
        for field, value in (("complete", False), ("rows", 99), ("workload", "other"), ("GoldCapped_kib", 50)):
            after = fixture()
            after["checkpoints"][5][field] = value
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "check_all"):
                live.report(fixture(), after)
            if field == "complete":
                self.assertIn("100 incomplete", live.report(after))

    def test_invalid_timing_missing_client_and_invalid_units_are_rejected(self):
        for index, field, value in ((1, "step", "login"), (2, "elapsed_s", 2), (7, "elapsed_s", 364),
                                    (8, "elapsed_s", 1924), (0, "process_mib", "unloaded"), (1, "lua_mib", True),
                                    (2, "ForeverFlip_kib", -1), (3, "rows", False), (4, "duration_s", float("nan")),
                                    (5, "process_mib", float("inf"))):
            run = fixture()
            run["checkpoints"][index][field] = value
            with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                live.report(run)
        run = fixture()
        run["client"] = None
        with self.assertRaisesRegex(ValueError, "client"):
            live.report(run)
