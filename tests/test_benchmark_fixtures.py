"""Verify equal workloads in the simulated client and reject wrong results."""

import json
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

from lupa.lua51 import LuaError
from test_addon import runtime

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import benchmark_fixtures as bench


class WorkCounts(unittest.TestCase):
    def test_no_workload_takes_more_steps_or_memory_than_recorded(self):
        recorded = json.loads(bench.COUNTS.read_text(encoding="utf-8"))
        self.assertEqual(set(recorded), set(bench.SCENARIOS))
        for name, now in bench.count_work().items():
            for what, value in now.items():
                with self.subTest(workload=name, what=what):
                    self.assertLessEqual(value, recorded[name][what] * 1.15 + 20,
                        "slower than recorded; if it has to be, run tools/benchmark_fixtures.py --counts")


class BenchmarkFixtures(unittest.TestCase):
    def test_full_workload_checks_rows_and_records_heap_after_idle(self):
        report = bench.run_benchmark()
        self.assertTrue(report["live_checkpoint_required"])
        self.assertEqual(report["idle_seconds"], 5)
        rows = {r["name"]: r for r in report["results"]}
        self.assertEqual(len(rows), 7)
        for name, result in rows.items():
            with self.subTest(scenario=name):
                self.assertGreater(result["logical_frames"], 0)
                self.assertGreater(result["semantic_assertions"], 0)
                self.assertGreater(result["heap_before_kb"], 0)
                self.assertGreaterEqual(result["heap_peak_kb"], result["heap_before_kb"])
                self.assertGreater(result["heap_after_idle_kb"], 0)
                self.assertGreater(result["heap_after_gc_kb"], 0)
                self.assertGreaterEqual(result["cpu_ms"], 0)
                self.assertGreater(result["wall_ms"], 0)
                self.assertEqual(result["semantic_before"], result["semantic_after"])
        actual = {name: result["semantic_after"] for name, result in rows.items()}
        self.assertEqual(actual["histories"], {"home": 20653, "neutral": 20653, "packed": 41306, "sales": 330448})
        self.assertEqual(actual["deals"], {"rows": 2500, "profit": 1268270, "cost": 1714611})
        self.assertEqual(actual["scan"], {"rows": 5000, "cost": 1014690, "units": 17500})
        self.assertEqual(actual["quick"], {"rows": 500, "cost": 100954, "units": 1750})
        self.assertEqual(actual["check_all"], actual["quick"])
        self.assertEqual((rows["check_all"]["verified"], rows["check_all"]["provisional"]), (100, 400))
        self.assertEqual(actual["sync"], {"legacy": 10, "current": 100, "sold": 4, "perDay": 3.25, "saleChance": .635})
        self.assertEqual(actual["crafting"], {"recipes": 3, "cost": 30, "output": 2, "spend": 60, "ore": 6})

    def test_changed_material_quantity_fails_even_when_the_cost_is_correct(self):
        client = runtime(open_ah=False)
        client.execute("""
            local C = ForeverFlip.Crafting
            local materialOrder = C.materialOrder
            C.materialOrder = function(plan)
                local order = materialOrder(plan)
                order[1].qty = order[1].qty - 1
                return order
            end
        """)
        with patch.object(bench, "runtime", return_value=client), self.assertRaisesRegex(AssertionError, "ore"):
            bench.run_benchmark(.01, ["crafting"])

    def test_changed_quick_scan_price_fails_even_when_row_counts_match(self):
        client = runtime()
        client.execute("""
            local S = ForeverFlip.Sniper
            local low = S.low
            S.low = function(id)
                local row = low(id)
                if row and id == 500002 then
                    return {price = row.price + 1, qty = row.qty}
                end
                return row
            end
        """)
        with patch.object(bench, "runtime", return_value=client), self.assertRaisesRegex(LuaError, "Quick Scan price"):
            bench.run_benchmark(.01, ["quick"])

    def test_scaled_run_keeps_both_houses_and_rejects_bad_inputs(self):
        result = bench.run_benchmark(.00001, ["histories"])["results"][0]["semantic_after"]
        self.assertEqual((result["home"], result["neutral"]), (1, 1))
        for scale in (0, -1, 1.5, float("nan")):
            with self.assertRaises(ValueError):
                bench.run_benchmark(scale)
        with self.assertRaises(ValueError):
            bench.run_benchmark(selected=["missing"])
