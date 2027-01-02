"""Offline sale estimates against public snapshots, private invoices and optional regional data."""

import importlib.util
import io
import pathlib
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout

from test_unread_records import compressed

ROOT = pathlib.Path(__file__).resolve().parent.parent

APPDATA = '''select(2, ...).LoadData("AUCTIONDB_REGION_SALE","Forever-EU",[[return {downloadTime=1794703501,\
fields={"itemString","regionSale","regionSoldPerDay","regionSalePercent"},\
data={{789,1T8,EHF,AB},{790,0,0,0},{"i:791::2:1",5,5,5},{2589,100,7Q8,FA}}}]]) --<x>
select(2, ...).LoadData("AUCTIONDB_REGION_STAT","Forever-EU",[[return {downloadTime=1794701746,\
fields={"itemString","regionMarketValue"},data={{789,1000000A},{2589,C8}}}]]) --<y>
'''

SAVE = '''ForeverFlipData = { markets = {
  ["Realm-Alliance"] = { history = {
    ["c:2589"] = { scan = { at = 1000, market = 400, above = { 0, 0, 0, 0 }, low = 390 } },
    ["i:789"] = { scan = { at = 1000, market = 2000, above = { 0, 0, 0, 0 } },
      sales = { hours = 20, pairs = 10, at = 1000, watched = 20, b = { [10] = 8, [11] = 1900 } } },
    ["g:15210:raider's shortsword"] = { scan = { at = 1000, market = 9000, above = { 0, 0, 0, 0 } } },
  } },
} }
'''


def tool():
    spec = importlib.util.spec_from_file_location('calibrate', ROOT / 'tools' / 'calibrate.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class CalibrateToolTests(unittest.TestCase):
    def setUp(self):
        self.cal = tool()
        self.tmp = tempfile.TemporaryDirectory()
        base = pathlib.Path(self.tmp.name)
        self.tsm, self.save = base / 'AppData.lua', base / 'ForeverFlip.lua'
        self.tsm.write_text(APPDATA, encoding='utf-8')
        self.save.write_text(SAVE, encoding='utf-8')

    def tearDown(self):
        self.tmp.cleanup()

    def test_tsm_numbers_are_base_32_and_long_ones_come_in_two_halves(self):
        self.assertEqual(self.cal.tsm_number('1T8'), 1 * 1024 + 29 * 32 + 8)
        self.assertEqual(self.cal.tsm_number('1000000A'), 10 + 32 * 2**30)

    def test_region_data_is_read_with_sale_rate_and_daily_sold_back_in_units(self):
        data = self.cal.read_tsm(self.tsm)
        sale = data[('AUCTIONDB_REGION_SALE', 'Forever-EU')]
        self.assertEqual(sale['at'], 1794703501)
        self.assertEqual(sale['items'][789]['regionSale'], 1960)
        self.assertAlmostEqual(sale['items'][789]['regionSoldPerDay'], 14.895)
        self.assertAlmostEqual(sale['items'][789]['regionSalePercent'], 0.331)
        self.assertNotIn(791, sale['items'])  # an item string with bonus IDs is not a plain item

    def test_a_missing_tsm_file_is_named_before_any_work(self):
        said = io.StringIO()
        with self.assertRaises(SystemExit) as stop, redirect_stderr(said):
            self.cal.main(['--save', str(self.save), '--tsm', str(self.tsm.with_name('gone.lua'))])
        self.assertEqual(stop.exception.code, 2)
        self.assertIn('gone.lua', said.getvalue())
        self.assertIn('TSM 4.15.16', said.getvalue())

    def test_an_item_without_own_sales_but_selling_in_the_region_is_counted_as_cold(self):
        scope, rows = self.cal.addon_estimates(self.cal.load_addon(self.save), None)
        self.assertEqual(scope, 'Realm-Alliance')
        self.assertEqual(sorted(r['key'] for r in rows), ['c:2589', 'i:789'])  # gear versions are left out
        result = self.cal.compare(rows, self.cal.read_tsm(self.tsm), 'Forever-EU')
        self.assertEqual([j['key'] for j in result['cold']], ['c:2589'])
        self.assertIn(400 / 1024, result['sale'])
        self.assertIn(400 / 392, result['market'])

    def test_the_history_a_logout_leaves_gives_the_same_estimates(self):
        rows = ''.join('["c:%d"] = { scan = { at = 1000, market = 400, above = { 0, 0, 0, 0 } } }, ' % i
                       for i in range(3000, 3100))
        plain = SAVE.replace('history = {', 'history = { ' + rows)
        self.save.write_text(plain, encoding='utf-8')
        _, want = self.cal.addon_estimates(self.cal.load_addon(self.save), None)
        self.save.write_bytes(compressed(plain.encode()))
        scope, rows = self.cal.addon_estimates(self.cal.load_addon(self.save), None)
        self.assertEqual((scope, len(rows)), ('Realm-Alliance', 102))
        self.assertEqual(sorted(rows, key=lambda r: r['key']), sorted(want, key=lambda r: r['key']))

    def test_sales_are_compared_with_their_limits_and_by_the_regions_volume(self):
        _, rows = self.cal.addon_estimates(self.cal.load_addon(self.save), None)
        sold = next(r for r in rows if r['key'] == 'i:789')
        self.assertAlmostEqual(sold['perDay'], 8 / (20 + 4) * 24)  # 8 units in 20 hours, 4 prior hours
        self.assertEqual(sold['hours'], 20)
        self.assertLess(sold['low'], sold['perDay'])
        self.assertGreater(sold['high'], sold['perDay'])
        result = self.cal.compare(rows, self.cal.read_tsm(self.tsm), 'Forever-EU')
        self.assertEqual(result['perDay'], [8.0 / 14.895])
        self.assertEqual((result['inside'], result['ranged']), (0, 1))  # 14.9 a day is past 8 a day's upper limit
        band = next(b for b in result['bands'] if b['band'] == (10, 50))
        self.assertEqual((band['n'], band['zero']), (1, 0))

    def test_whole_lots_smoothing_and_sale_chance_use_the_original_observations(self):
        lua = self.cal.load_addon(self.save)
        lua.execute("""
        local sales = ForeverFlipData.markets['Realm-Alliance'].history['i:789'].sales
        sales.watched = 30
        sales.bl = { [10]=4, [11]=1900 }
        """)
        _, rows = self.cal.addon_estimates(lua, None)
        row = next(r for r in rows if r["key"] == "i:789")
        self.assertEqual((row["watched"], row["hours"], row["partial"], row["whole"]), (30, 20, 4, 4))
        self.assertEqual((row["localOnly"], row["wholeFull"], row["noPrior"]), (7.4, 8, 8.88))
        h = lua.globals().ForeverFlipData.markets["Realm-Alliance"].history["i:789"]
        p, parts = lua.globals().ForeverFlip.Market.saleChance(h, 2000, 1, 1000)
        self.assertEqual((row["saleChance"], parts.real), (p, 0.75))
        self.assertEqual((row["saleChanceQty"], row["saleChanceHours"]), (1, 24))
        self.assertNotIn("sureOne", row)
        self.assertGreater(p, 0)

    def test_saved_data_is_read_as_literals(self):
        self.save.write_text(SAVE + '\nerror("do not run this")', encoding='utf-8')
        with self.assertRaises(ValueError):
            self.cal.load_addon(self.save)

    def test_snapshot_uses_the_selected_batch_and_the_house_clock(self):
        settings = 'settings = {auctionDurations={forever={6,18,36}}},'
        self.save.write_text(SAVE.replace('markets =', settings + 'markets ='), encoding='utf-8')
        lua = self.cal.load_addon(self.save)
        lua.execute("""
            local m = ForeverFlipData.markets
            m['Realm-Server'] = m['Realm-Alliance']
        """)
        for side, expected in [('Alliance', 36), ('Server', 48)]:
            with self.subTest(side=side):
                scope, rows = self.cal.addon_estimates(lua, 'Realm-' + side, quantity=7)
                row = next(r for r in rows if r["key"] == "i:789")
                h = lua.globals().ForeverFlipData.markets[scope].history["i:789"]
                p, parts = lua.globals().ForeverFlip.Market.saleChance(
                    h, 2000, 7, 1000, None, None, None, None, expected)
                self.assertEqual((row["saleChanceQty"], row["saleChanceHours"], row["saleChance"]),
                                 (7, expected, p))
                self.assertEqual(parts.selling, expected)

    def test_the_report_runs_from_the_command_line_and_writes_its_rows(self):
        self.tsm.write_text(APPDATA.replace("1794703501", "1010").replace("1794701746", "1001"), encoding='utf-8')
        out, table = io.StringIO(), pathlib.Path(self.tmp.name) / 'rows.csv'
        with redirect_stdout(out):
            code = self.cal.main(['--save', str(self.save), '--tsm', str(self.tsm), '--csv', str(table)])
        self.assertEqual(code, 0, out.getvalue())
        self.assertIn('2 items with a usual price, 2 also in TSM', out.getvalue())
        self.assertIn("inside Est./day's 80% limits: 0% of 1 items", out.getvalue())
        self.assertIn('c:2589', table.read_text(encoding='utf-8'))

    def test_pack_is_local_same_day_positive_only_and_keeps_stale_values_separate(self):
        pack, out = self.save.with_name("Data.lua"), io.StringIO()
        pack.write_text('local covered = { ["Realm-Alliance"] = 3000, }\n'
                        'shared.sales = { ["Realm-Alliance"] = "i:789,a,6o;g:2:#8,1,1e", }\n'
                        'error("do not execute the pack")', encoding='utf-8')
        at, ref = self.cal.read_official(pack, "Realm-Alliance")
        self.assertEqual(ref["i:789"], (10, 24))
        self.assertEqual(ref["g:2:#8"], (1, 5))
        self.assertEqual(self.cal.read_official(pack, "Realm-Neutral"), (0, {}))
        self.assertEqual(at, 3000)
        rows = [dict(key="i:789", at=1000, perDay=8), dict(key="i:789", at=1000, perDay=0),
                dict(key="i:789", at=1000, perDay=3, stale=True), dict(key="i:789", at=90000),
                dict(key="g:2:#8", at=3000)]
        self.cal.observe_pack(rows, at, ref)
        self.assertNotIn("pack", rows[-2])
        self.assertNotIn("pack", rows[-1])
        b = list(self.cal.errors(rows, "pack"))[3]
        self.assertEqual((b["n"], b["missing"], b["zeros"], b["mae"], b["ratio"]), (2, 1, 1, 6, 0.4))
        with redirect_stdout(out):
            self.assertEqual(self.cal.main(["--save", str(self.save), "--official", str(pack),
                                            "--tsm", str(self.tsm)]), 0)
        self.assertIn("Skipped TSM", out.getvalue())
        self.assertIn("mae=2", out.getvalue())

    def test_next_day_snapshots_separate_zero_evidence_gaps_and_other_houses(self):
        import sqlite3
        path = self.save.with_name("prices.db")
        db = sqlite3.connect(path)
        with db:
            db.executescript("CREATE TABLE snapshots(region,house,kind,at,gap);"
                             "CREATE TABLE hourly(region,house,kind,at,item,proven,est,cancelled,expired,units);"
                             "CREATE TABLE daily(region,house,kind,day,item,bonus);"
                             "INSERT INTO daily VALUES('eu',111,'items',1,27,'8');")
            for house in (111, 117):
                for i in range(1, 26):
                    t = 86400 + i * 3600
                    db.execute("INSERT INTO snapshots VALUES('eu',?,'commodities',?,3600)", (house, t))
                    db.execute("INSERT INTO snapshots VALUES('eu',?,'items',?,3600)", (house, t))
                    db.execute("INSERT INTO hourly VALUES('eu',?,'items',?,27,3,1,2,3,9)", (house, t))
                    for item in (7, 8, 9):
                        if item == 9 and i > 5:
                            continue
                        db.execute("INSERT INTO hourly VALUES('eu',?,'commodities',?,?,?,1,2,3,?)",
                                   (house, t, item, int(item == 7 or house == 117), 50 - i if item == 7 else 5))
        db.close()
        rows = [dict(key=key) for key in ("c:7", "c:8", "c:9", "g:7:#0")]
        self.cal.observe_db(rows, path, "EU Normal-Alliance", 1)
        self.assertEqual([rows[0][k] for k in ("proven", "inferred", "combined", "cancelled", "expired")],
                         [24, 24, 48, 48, 72])
        self.assertEqual(rows[1]["proven"], 0)
        self.assertEqual(rows[2]["dbHours"], 5)
        self.assertNotIn("proven", rows[2])
        self.assertNotIn("dbHours", rows[3])
        self.assertEqual((rows[0]["netGone"], rows[1]["netGone"]), (24, 0))
        future = [dict(key="c:7"), dict(key="i:27")]
        self.cal.observe_db(future, path, "EU Normal-Alliance", 1, forward=True)
        self.assertEqual((future[0]["dbFrom"], future[0]["dbTo"]), (90000, 176400))
        self.assertNotIn("dbHours", future[1])

    def test_release38_late_mail_confirms_sales_without_a_current_forecast(self):
        lua = self.cal.load_addon(self.save)
        lua.execute("""
        local scope = 'EU Normal-Alliance'
        ForeverFlipData.chars={one={journal={
          {at=500,kind='post',key='c:4',qty=3,amount=600,scope=scope},
          {at=510,kind='cancel',key='c:4',qty=3,scope=scope},
          {at=520,kind='post',key='c:4',qty=3,amount=300,scope=scope,perDay=5,sureOne=true,sure=.7,hours=2},
          {at=525,kind='expired',key='c:4',qty=3,lossQty=0},
          {at=530,kind='sell',key='c:4',qty=1,amount=95,name='Cloth'},
          {at=531,kind='sell',key='c:4',qty=1,amount=95,name='Cloth'},
          {at=7800,kind='expired',key='c:4',qty=2},
        },invoices={{at=89700,item='Cloth',qty=1,net=95,cut=5}}}}
        """)
        actual, outcomes, counts = self.cal.own_sales(lua.globals().ForeverFlipData, "EU Normal-Alliance", 0)
        self.assertEqual(actual["c:4"], dict(own=1, earliest=520, latest=530, mailRead=89700))
        self.assertEqual((counts["cancelled"], counts["matched"], outcomes), (1, 1, []))
        self.assertIsNone(self.cal.brier(outcomes))
        self.assertFalse(self.cal.own_sales(lua.globals().ForeverFlipData, "EU Normal-Neutral", 0)[0])
        self.assertFalse(self.cal.own_sales(lua.globals().ForeverFlipData, "EU Normal-Alliance", 1)[0])

    def test_sale_chance_uses_the_posted_batch_and_the_original_horizon(self):
        lua = self.cal.load_addon(self.save)
        data = lua.execute("""
        local scope = 'EU Normal-Alliance'
        return {chars={one={journal={
          {at=10,kind='post',key='c:4',qty=2,amount=10,scope=scope,saleChance=.1,hours=2,saleHours=2},
          {at=20,kind='sell',key='c:4',qty=1,amount=5,name='A',postedAt=10},
          {at=7210,kind='expired',key='c:4',qty=1,postedAt=10},
          {at=30,kind='post',key='c:5',qty=3,amount=15,scope=scope,saleChance=.8,hours=72,saleHours=72},
          {at=259230,kind='sell',key='c:5',qty=3,amount=15,name='B',postedAt=30},
          {at=40,kind='post',key='c:6',qty=2,amount=10,scope=scope,sure=.9,hours=2,sureOne=true},
          {at=7240,kind='expired',key='c:6',qty=2,postedAt=40},
          {at=50,kind='post',key='c:7',qty=2,amount=10,scope=scope,saleChance=.9,hours=2},
          {at=7250,kind='expired',key='c:7',qty=2,postedAt=50},
          {at=60,kind='post',key='c:8',qty=4,amount=20,scope=scope,saleChance=.6,hours=2,saleHours=8},
          {at=7260,kind='expired',key='c:8',qty=4,postedAt=60},
        },invoices={{at=3600,item='A',qty=1,net=5,cut=0},{at=260000,item='B',qty=3,net=15,cut=0}}}}}
        """)
        _, outcomes, counts = self.cal.own_sales(data, 'EU Normal-Alliance', 0)
        self.assertEqual(counts["unresolved"], 0)
        self.assertEqual([(o["target"], o["saleHours"], o["hit"]) for o in outcomes],
                         [(2, 2, False), (3, 72, True), (4, 8, False)])
        self.assertEqual(self.cal.brier(outcomes)["n"], 2)
        self.assertAlmostEqual(self.cal.brier(outcomes)["brier"], .025)
        out = io.StringIO()
        with redirect_stdout(out):
            self.cal.posted_forecasts(data, 'EU Normal-Alliance')
        self.assertIn('Sale chance 2 h', out.getvalue())
        self.assertIn('Sale chance 72 h', out.getvalue())
        self.assertNotIn('48 h', out.getvalue())
        self.assertIn('shorter than forecast', out.getvalue())

    def test_one_invoice_cannot_prove_different_houses_posts_or_days(self):
        lua = self.cal.load_addon(self.save)
        scope = "EU Normal-Alliance"
        for other, at in [("EU Normal-Neutral", 30), (scope, 30), (scope, 86430)]:
            with self.subTest(other=other, at=at):
                data = lua.execute("""
                local scope, other, at = ...
                return {chars={one={journal={
                  {at=10,kind='post',key='c:4',qty=1,amount=5,scope=scope,perDay=50,saleChance=.1,hours=2,saleHours=2},
                  {at=20,kind='sell',key='c:4',qty=1,amount=5,name='Test',scope=scope,postedAt=10},
                  {at=at,kind='post',key='c:4',qty=1,amount=5,scope=other,perDay=60,saleChance=.2,hours=2,saleHours=2},
                  {at=at+10,kind='sell',key='c:4',qty=1,amount=5,name='Test',scope=other,postedAt=at},
                },invoices={{at=90000,item='Test',qty=1,net=5,cut=0}}}}}
                """, scope, other, at)
                for market, day in [(scope, 0), (other, at // 86400)]:
                    actual, outcomes, counts = self.cal.own_sales(data, market, day)
                    self.assertEqual((actual, outcomes, counts["matched"]), ({}, [], 0))

    def test_an_expired_post_never_supplies_a_partial_sale_forecast(self):
        lua = self.cal.load_addon(self.save)
        data = lua.execute("""
        local scope = 'EU Normal-Alliance'
        return {chars={one={journal={
          {at=10,kind='post',key='c:4',qty=2,amount=10,scope=scope,perDay=50,saleChance=.1,hours=2,saleHours=2},
          {at=20,kind='sell',key='c:4',qty=1,amount=5,name='Test',scope=scope,postedAt=10},
          {at=30,kind='post',key='c:4',qty=1,amount=5,scope=scope,perDay=600,saleChance=.2,hours=2,saleHours=2},
          {at=7300,kind='expired',key='c:4',qty=1,scope=scope,postedAt=30},
        },invoices={{at=3600,item='Test',qty=1,net=5,cut=0}}}}}
        """)
        out = io.StringIO()
        with redirect_stdout(out):
            self.cal.posted_forecasts(data, "EU Normal-Alliance")
        self.assertIn("fraction sold 0", out.getvalue())
        self.assertNotIn("'mae': 599", out.getvalue())
        # Once the remaining unit returns, only the original forecast qualifies.
        lua.execute("""
        local c = (...).chars.one
        table.insert(c.journal,{at=7400,kind='expired',key='c:4',qty=1,postedAt=10})
        """, data)
        out = io.StringIO()
        with redirect_stdout(out):
            self.cal.posted_forecasts(data, "EU Normal-Alliance")
        self.assertIn("'mae': 49", out.getvalue())

    def test_tsm_must_match_the_selected_house_region(self):
        self.save.write_text(SAVE.replace("Realm-Alliance", "US Normal-Alliance"), encoding="utf-8")
        eu = APPDATA.replace("1794703501", "1010").replace("1794701746", "1001")
        self.tsm.write_text(eu, encoding="utf-8")
        args = ["--save", str(self.save), "--tsm", str(self.tsm)]
        for opts in ([], ["--region", "Forever-EU"]):
            out = io.StringIO()
            with redirect_stdout(out):
                self.assertEqual(self.cal.main(args + opts), 2)
            self.assertNotIn("also in TSM", out.getvalue())
        self.tsm.write_text(eu + eu.replace("Forever-EU", "Forever-US"), encoding="utf-8")
        out = io.StringIO()
        with redirect_stdout(out):
            self.assertEqual(self.cal.main(args), 0)
        self.assertIn("Forever-US", out.getvalue())
        self.assertNotIn("Forever-EU", out.getvalue())

    def test_an_unknown_region_is_refused(self):
        with redirect_stdout(io.StringIO()):
            self.assertEqual(self.cal.main(['--save', str(self.save), '--tsm', str(self.tsm),
                                            '--region', 'Nowhere']), 2)


if __name__ == '__main__':
    unittest.main()
