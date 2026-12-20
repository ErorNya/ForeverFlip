"""Regression checks for the ActionSkill-inspired pacing, lazy static data and bounded caches."""
import unittest

from test_addon import SETUP, run, runtime


class OptimizationHardeningTests(unittest.TestCase):
    def test_pacing_uses_game_time_after_subtracting_addon_time(self):
        run(SETUP + r'''
        local E = ForeverFlip.Engine
        E.backgroundMs, E.frameMs = E.BACKGROUND_MS, nil
        E.paceFrame(0.05, 45) -- 5 ms belonged to the game, not the addon
        assert(E.frameMs == 5, E.frameMs)
        assert(E.backgroundMs == E.BACKGROUND_MS, E.backgroundMs)
        E.paceFrame(0.1, 0)
        assert(E.backgroundMs < E.BACKGROUND_MS, E.backgroundMs)
        E.paceFrame(0.016, 0)
        assert(E.backgroundMs <= E.BACKGROUND_MS, E.backgroundMs)
        ''')

    def test_recipe_book_is_loaded_only_when_a_recipe_consumer_asks(self):
        lua = runtime(open_ah=False)
        assert lua.eval("ForeverFlip.Static.recipes == nil"), "recipe data was built at login"
        assert lua.eval("ForeverFlip.Static.patterns == nil"), "recipe teaching data was built at login"
        lua.execute("local b=ForeverFlip.Static.recipeBook(); assert(b[164] and b[164][2660]); assert(ForeverFlip.Static.recipeBook()==b)")
        assert lua.eval("ForeverFlip.Static.patterns == nil"), "recipe teaching data was built by recipe loading"
        lua.execute("local p=ForeverFlip.Static.recipePatterns(); assert(p[129] and p[129][7929]); assert(ForeverFlip.Static.recipePatterns()==p)")

    def test_between_house_negative_and_unknown_sales_are_cached_by_revision(self):
        run(SETUP + r'''
        local D, F = ForeverFlip.Deals, ForeverFlip
        local m = F.Data.market(F.db, "Neutral")
        m.history["c:999"] = { scan = { at = now, market = 100 } }
        local old = F.Market.saleability
        local calls = 0
        F.Market.saleability = function(...) calls = calls + 1; return old(...) end
        local a,b,c = D.houseSales("Neutral", "c:999", 100, now)
        local x,y,z = D.houseSales("Neutral", "c:999", 100, now + 1)
        assert(a == x and b == y and c == z and calls == 1, calls)
        F.Engine.changed()
        D.houseSales("Neutral", "c:999", 100, now + 1)
        assert(calls == 2, calls)
        ''')


if __name__ == "__main__":
    unittest.main()
