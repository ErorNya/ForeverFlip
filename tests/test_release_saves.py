"""Files written by each released version open in this one with nothing lost."""

import gzip
import json
import pathlib
import unittest

from test_simulation import fresh_runtime, load_lua, HERE

SAVES = sorted((pathlib.Path(__file__).resolve().parent / 'saves').glob('*.lua.gz'))


class ReleaseSaveTests(unittest.TestCase):
    def open(self, path):
        head, body = gzip.decompress(path.read_bytes()).decode('utf-8').split('\n', 1)
        facts = json.loads(head)
        lua = fresh_runtime(f"now = {facts['now']}\n{body}", open_ah=False)
        return lua, facts

    def test_every_release_opens_with_its_journal_stock_and_prices(self):
        self.assertGreaterEqual(len(SAVES), 7)
        for path in SAVES:
            with self.subTest(release=path.name):
                lua, facts = self.open(path)
                found = lua.eval("""(function()
                    local F = ForeverFlip
                    local c = F.Data.char(F.db, F.Engine.owner())
                    local stock, items, priced = 0, 0, 0
                    for _, p in pairs(c.positions) do stock = stock + p.qty end
                    for _, market in pairs(F.db.markets) do
                        for _, h in pairs(market.history) do
                            h = F.Data.openHistory(h)
                            items = items + 1
                            if h.days and #h.days > 0 then priced = priced + 1 end
                        end
                    end
                    return table.concat({ #c.journal, stock, items, priced, F.db.settings.minProfit,
                        F.db.schemaVersion - F.Data.SCHEMA_VERSION, #(F.db.errors or {}) }, ' ')
                end)()""")
                self.assertEqual(found, f"{facts['journal']} {facts['stock']} {facts['items']} {facts['priced']} 777 0 0")

    def test_a_session_goes_on_with_the_oldest_and_the_newest_file(self):
        for path in (SAVES[0], SAVES[-1]):
            with self.subTest(release=path.name):
                lua, _ = self.open(path)
                load_lua(lua, HERE / 'sim.lua')
                lua.execute("""
                    fire('AUCTION_HOUSE_SHOW'); ForeverFlip.UI.frame:Show()
                    sim.setup(12, 6, 4); sim.list(300); now = now + 901
                    ForeverFlip.db.lastScan = 0
                    fullScan(); sim.play(5); sim.drawAll()
                    fire('PLAYER_LOGOUT')
                    local seen = ForeverFlip.db.errors and ForeverFlip.db.errors[1]
                    assert(not seen, seen and seen.message)
                """)


if __name__ == '__main__':
    unittest.main()
