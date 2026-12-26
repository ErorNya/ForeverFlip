"""tools/backtest.py: lots read from raw scan lines, the two strategies, and what later scans count
as sold; and the scores tools/calibrate.py gives a forecast."""

import contextlib
import io
import pathlib
import random
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "tools"))
import backtest  # noqa: E402
import calibrate  # noqa: E402


class BacktestTests(unittest.TestCase):
    def test_rows_skip_own_lots_gear_and_bids(self):
        lots = backtest.parse_rows("10,5,500,0,0,2,0,c,\n10,1,90,0,0,2,1,c,\n20,1,0,50,0,2,0,i,\n30,1,900,0,0,2,0,g,Sword")
        self.assertEqual(lots, {"c:10": [(100.0, 5)]})

    def test_resale_sells_under_the_next_lot(self):
        rows = [(50, 2), (100, 10), (110, 10)]
        units, cost, sell = backtest.resale(rows, 0.2, 0.05)
        self.assertEqual((units, cost), (2, 100))
        self.assertAlmostEqual(sell, 99)
        self.assertIsNone(backtest.resale([(100, 5), (101, 5)], 0.2, 0.05), "no gap: nothing")

    def test_reset_buys_everything_under_the_usual_price(self):
        rows = [(50, 2), (60, 2), (100, 10), (110, 10)]
        units, cost, sell = backtest.reset(rows, 0.2, 0.05)
        self.assertEqual(units, 4)
        self.assertEqual(sell, 99)

    def test_units_gone_later_count_as_sold(self):
        first = {"c:10": [(50, 2), (100, 10), (110, 10)]}
        later = {"c:10": [(100, 6), (110, 10)]}
        r = backtest.replay([(0, first), (3600, later)], backtest.resale, 0.2, 0.05, 24)
        self.assertEqual(r["deals"], 1)
        self.assertAlmostEqual(r["left"], 0)
        self.assertAlmostEqual(r["sold"], (99 * 0.95 - 50) * 2)
        none = backtest.replay([(0, first), (3600, first)], backtest.resale, 0.2, 0.05, 24)
        self.assertAlmostEqual(none["sold"], 0)
        self.assertEqual(none["deals"], 2, "each scan buys the same cheap lots")
        self.assertAlmostEqual(none["left"], 200)


class FillTests(unittest.TestCase):
    def test_a_price_that_emptied_may_have_been_a_cancel(self):
        before = [(10, 5), (12, 8), (20, 3)]
        self.assertEqual(backtest.surely_gone(before, [(12, 6), (20, 3)], 12), 2)
        self.assertEqual(backtest.gone_at(before, [(12, 6), (20, 3)], 12), 7)
        self.assertEqual(backtest.surely_gone(before, [(10, 5), (12, 9), (20, 1)], 12), 0, 'new units, and above')

    def test_the_low_figure_never_passes_the_high_one(self):
        chance = random.Random(4)
        def house():
            return {'c:1': [(p, chance.randint(1, 9)) for p in range(10, 40, 3) if chance.random() < .7]}
        sold = 0
        for _ in range(300):
            r = backtest.replay([(i * 900, house()) for i in range(4)], backtest.reset, .1, .05, 24)
            self.assertLessEqual(r['low'], r['sold'] + 1e-9)
            sold += r['low']
        self.assertGreater(sold, 0)

    def test_unsold_units_lose_their_deposit(self):
        scans = [(0, {'c:1': [(10, 4), (100, 10)]}), (3600, {'c:1': [(100, 10)]})]
        free = backtest.replay(scans, backtest.resale, .1, .05, 24)
        paid = backtest.replay(scans, backtest.resale, .1, .05, 24, deposit=.1)
        self.assertEqual((free['deals'], free['sold'], free['low']), (1, 0, 0))
        self.assertAlmostEqual(paid['sold'], -4 * 99 * .1)


class HeldOutTests(unittest.TestCase):
    def test_the_best_setting_is_shown_on_scans_it_was_not_chosen_on(self):
        scans = [(i * 3600, {'c:1': [(10, 4), (100, 40 - 2 * i)]}) for i in range(9)]
        best, first, last = backtest.held_out(scans, backtest.resale, .05, 24)
        self.assertIn(best, backtest.ROIS)
        self.assertEqual((first['deals'], last['deals']), (6, 3))
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            backtest.report('House', scans, .05, 24)
        self.assertIn('best of 4 on the first 6 scans', out.getvalue())

    def test_few_scans_say_so(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            backtest.report('House', [(0, {'c:1': [(10, 4), (100, 10)]})], .05, 24)
        self.assertIn('too few to hold some out', out.getvalue())


class ScoreTests(unittest.TestCase):
    def test_the_true_mean_scores_best_where_most_items_sell_nothing(self):
        chance = random.Random(19)
        seen = [10 if chance.random() < .1 else 0 for _ in range(4000)]
        def mean(rate):
            return sum(calibrate.deviance(rate, s) for s in seen) / len(seen)
        truth = sum(seen) / len(seen)
        self.assertLess(mean(truth), min(mean(truth * 2), mean(truth / 2), mean(0)))
        # The median absolute error picks zero: the reason for this score.
        median = lambda rate: sorted(abs(rate - s) for s in seen)[2000]  # noqa: E731
        self.assertLess(median(0), median(truth))

    def test_bands_follow_the_forecast_and_skip_stale_ones(self):
        rows = [dict(perDay=1, ref=0), dict(perDay=1, ref=2), dict(perDay=30, ref=1),
                dict(perDay=1, ref=9, stale=True), dict(perDay=None, ref=3)]
        found = {b['predicted']: b for b in calibrate.scores(rows, 'ref')}
        self.assertEqual({k: b['n'] for k, b in found.items()}, {'0.5-2': 2, '10-50': 1})
        self.assertAlmostEqual(found['0.5-2']['skill'], 0)

    def test_sale_chance_has_skill_when_it_beats_the_average(self):
        good = [dict(saleChance=.9, hit=True)] * 5 + [dict(saleChance=.1, hit=False)] * 5
        flat = [dict(saleChance=.5, hit=True)] * 5 + [dict(saleChance=.5, hit=False)] * 5
        self.assertGreater(calibrate.brier(good)['skill'], .9)
        self.assertAlmostEqual(calibrate.brier(flat)['skill'], 0)
        self.assertIsNone(calibrate.brier([]))


if __name__ == "__main__":
    unittest.main()
