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

    def test_selected_profession_and_shopping_do_not_decode_the_rest_of_the_book(self):
        run("""
        local F = ForeverFlip
        local S, P = F.Static, F.Levelling
        local row = assert(P.recipe(129, 3275))
        assert(row.item == 1251 and row.reagents[1][1] == 2589)
        assert(S.recipes[129] and not S.recipes[164] and not S.patterns and not S.products)
        assert(not S.recipeBlocks[129].text and S.recipeBlocks[164].text)
        assert(P.pattern(129, 7929).items[1] == 16112)
        assert(S.patterns[129] and not S.patterns[164])
        F.AH.isRetail = function() return true end
        F.Shopping.sources('i:3473')
        assert(not S.products and not S.recipes[164])
        F.AH.isRetail = function() return false end
        local result = F.Shopping.sources('i:3473')
        assert(result.recipe and result.recipe.spell == 3324)
        assert(S.recipes[164] and not S.recipes[333])
        for bucket in pairs(S.products) do assert(bucket == 3473 % S.productBuckets) end
        local book = S.recipeBook()
        assert(book[164] == S.recipeBook(164) and book[333] == S.recipeBook(333))
        """)

    def test_corrupt_recipe_block_never_publishes_partial_rows_and_can_retry(self):
        run("""
        local F, S = ForeverFlip, ForeverFlip.Static
        local b = S.recipeBlocks[129]
        local text, count = b.text, b.count
        b.version = 2
        assert(not S.recipeBook(129) and not S.recipes)
        b.version, b.count = 1, count+1
        assert(not S.recipeBook() and not S.recipes)
        for _, block in pairs(S.recipeBlocks) do assert(block.text) end
        b.count, b.text = count, text:gsub('3275 1,','3275 2,',1)
        assert(#F.Levelling.spells(129)==0 and not S.recipes)
        b.text = text .. '3275 duplicate' .. string.char(10)
        b.count, b.checksum = count+1, F.Raw.hash(b.text)
        assert(not S.recipeBook(129) and not S.recipes)
        b.text, b.count, b.checksum = text, count, F.Raw.hash(text)
        assert(#F.Levelling.spells(129)==count and S.recipes[129][3275])
        """)

    def test_all_recipes_and_product_lookups_agree(self):
        run("""
        local S = ForeverFlip.Static
        local total = 0
        for line, spells in pairs(S.recipeBook()) do
            for spell, row in pairs(spells) do
                local item = tonumber(row:match("^[^,]*,[^,]*,[^,]*,[^,]*,[^,]*,[^,]*,(%d+),"))
                if item and item > 0 then
                    local selected = S.recipeProducts(item)[spell]
                    if type(selected) == 'table' then
                        local found = false
                        for _, candidate in ipairs(selected) do found = found or candidate == line end
                        assert(found)
                    else
                        assert(selected == line)
                    end
                    total = total + 1
                end
            end
        end
        local indexed = 0
        for _, bucket in pairs(S.products) do
            for _, spells in pairs(bucket) do
                for _, lines in pairs(spells) do
                    indexed = indexed + (type(lines) == 'table' and #lines or 1)
                end
            end
        end
        assert(total > 2000 and indexed == total, tostring(total) .. '/' .. tostring(indexed))
        """)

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
