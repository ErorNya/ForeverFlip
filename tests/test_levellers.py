"""Materials that levellers buy: the table tools/make_levelling.py writes from the recipe book, the line in the
tooltip and in a deal's details, and the button that stars the ones that sell."""
import pathlib
import sys
import unittest

from test_addon import QUIET_SETUP, SETUP, run
from test_buy_navigation import BUY
from test_buy_versions import STARS
from test_classic_ui import classic
from test_deal_display import TIP
from test_status_ui import SETUP as DEALS

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import make_levelling  # noqa: E402

LINEN, COPPER_BAR, THREAD = 2589, 2840, 2320


class Table(unittest.TestCase):
    BOOK = '''
F.Static.recipeBlocks = {
    [129] = {
        text = [=[
1 1,30,60,1,T,0,900,1,10:1
2 40,50,100,1,T,,901,1,10:2,11:1
3 200,210,290,1,R,,902,1,10:1
4 220,230,320,1,R,,903,1,12:1
5 300,300,360,1,T,,904,1,13:1
6 100,110,150,1,14,,905,1,14:1
]=],
    },
}
F.Static.patternBlocks = {
    [129] = {
        text = [=[
3 950,200,,,0,
4 951,220,2200,,0,Somebody@45@A
]=],
    },
}
'''

    def test_a_material_covers_the_skills_anyone_can_learn_it_for(self):
        users = make_levelling.users(self.BOOK)
        self.assertEqual(users[10], {129: (1, 100)}, "a recipe no trainer or merchant has does not count")
        self.assertEqual(users[11], {129: (40, 100)})
        self.assertEqual(users[12], {129: (220, 300)}, "a merchant sells the recipe, and levelling ends at 300")
        self.assertNotIn(13, users)
        self.assertNotIn(14, users, "a specialisation is not for everyone")

    def test_the_shipped_table_is_the_one_the_tool_writes(self):
        book = (ROOT / "ForeverFlip/Data/RecipeBook.lua").read_text(encoding="utf-8")
        self.assertEqual((ROOT / "ForeverFlip/Data/Levellers.lua").read_text(encoding="utf-8"), make_levelling.text(book))

    def test_linen_cloth_is_used_by_first_aid_from_skill_1(self):
        run(SETUP + """
        local found
        for _, u in ipairs(ForeverFlip.Levelling.users(2589)) do
            if u.line == 129 then found = u end
        end
        assert(found and found.from == 1 and found.to >= 100, found and found.to)
        assert(#ForeverFlip.Levelling.users(6948) == 0, 'nobody levels on a hearthstone')
        """)

    def test_retail_has_other_professions(self):
        run(SETUP + """
        ForeverFlip.AH.isRetail = function() return true end
        assert(#ForeverFlip.Levelling.users(2589) == 0)
        """)


CLOTH = QUIET_SETUP + TIP + """
addItem(2589, 'Linen Cloth', 13, 'commodity')
"""


class Tooltip(unittest.TestCase):
    HOVER = CLOTH + """
    GameTooltip:SetHyperlink(link(2589))
    local text = read()
    assert(text:find('Levellers use it', 1, true) and text:find('First Aid 1-100', 1, true), text)
    F.db.settings.tooltipLevelling = false
    F.Engine.changed()
    GameTooltip:SetHyperlink(link(2589))
    assert(not read():find('Levellers use it', 1, true), read())
    """

    def test_the_line_and_its_switch(self):
        run(self.HOVER)

    def test_the_line_and_its_switch_in_classic(self):
        classic().execute(self.HOVER)

    def test_the_switch_is_in_both_settings_and_in_the_setup(self):
        run(QUIET_SETUP + """
        UI.show('settings:tooltips'); UI.refresh()
        assert(UI.tooltipSwitches.tooltipLevelling:GetChecked())
        """)
        classic().execute("UI.show('settings:tooltips') assert(UI.tooltipSwitches.tooltipLevelling:GetChecked())")


class Details(unittest.TestCase):
    DEAL = DEALS + """
    addItem(2589, 'Linen Cloth', 13, 'commodity')
    local d = deal(10)
    d.key, d.id, d.name, d.link, d.kind = 'c:2589', 2589, 'Linen Cloth', link(2589), 'commodity'
    F.Deals.list = { d, deal(20) }
    UI.show('deals:vendor')
    local function said(key)
        UI.selected = key
        UI.refreshDeals()
        local lines = {}
        for _, r in ipairs(UI.dealBox.card().rows) do lines[#lines + 1] = tostring(r[1]) .. ' ' .. tostring(r[2]) end
        return UI.dealBox.full(), table.concat(lines, ' ## ')
    end
    local text, card = said('c:2589')
    assert(text:find('Levellers use it: ', 1, true) and text:find('First Aid 1-100', 1, true), text)
    assert(card:find('Levellers use it ', 1, true) and card:find('First Aid 1-100', 1, true), card)
    text, card = said(F.Deals.list[2].key)
    assert(not (text .. card):find('Levellers', 1, true), text .. card)
    """

    def test_a_deal_says_who_uses_it(self):
        run(self.DEAL)

    def test_a_deal_says_who_uses_it_in_classic(self):
        classic().execute(self.DEAL)


MATERIALS = BUY + STARS + """
local M, D = F.Market, F.Deals
local market = F.Data.market(F.db, F.Engine.scope())
local function sold(id, name, price, units)
    addItem(id, name, 1, 'commodity')
    local h = {}
    M.recordSales(h, { [price] = units }, 24 * 3600, now)
    h.sales.pairs = 4
    h.scan = { market = price, at = now }
    market.history['c:' .. id] = h
end
sold(2589, 'Linen Cloth', 100, 40)
sold(2840, 'Copper Bar', 500, 30)
sold(2320, 'Coarse Thread', 50, 30)
sold(71, 'Copper Slime', 900, 30)
F.Crafting.merchantPrice = function(id) return id == 2320 and 10 or nil end
local fav = F.db.settings.favorites
"""


class Button(unittest.TestCase):
    def test_the_ones_that_bring_the_most_gold_a_day_come_first(self):
        run(MATERIALS + """
        local got = F.Levelling.materials(market.history, now, 30)
        assert(table.concat(got, ' ') == 'c:2840 c:2589', table.concat(got, ' '))
        assert(#F.Levelling.materials(market.history, now, 1) == 1)
        """)

    def test_opening_the_favorites_stars_nothing(self):
        run(MATERIALS + """
        assert(not visible('Add levelling materials'), 'only with the star on')
        favorites()
        assert(button('Add levelling materials'):IsEnabled() and next(fav) == nil)
        """)

    def test_a_click_stars_them_and_another_takes_them_off(self):
        run(MATERIALS + """
        local function onSale(id, name, price)
            return { id = id, name = name, link = link(id), kind = 'commodity', checkedAt = now,
                rows = { { unit = price, qty = 5 } } }
        end
        F.Scan.last = { scope = F.Engine.scope(), at = now, groups = {
            ['c:2840'] = onSale(2840, 'Copper Bar', 500), ['c:2589'] = onSale(2589, 'Linen Cloth', 100),
            ['c:71'] = onSale(71, 'Copper Slime', 900),
        } }
        favorites()
        button('Add levelling materials'):Click()
        assert(fav['c:2840'] and fav['c:2589'] and not fav['c:71'] and not fav['c:2320'])
        assert(buyRow('Copper Bar') and buyRow('Linen Cloth') and not buyRow('Copper Slime'))
        button('Remove levelling materials'):Click()
        assert(next(fav) == nil and not buyRow('Copper Bar') and visible('Add levelling materials'))
        """)

    def test_without_a_scan_the_page_says_what_to_press(self):
        run(MATERIALS + """
        F.Scan.last = nil
        favorites()
        button('Add levelling materials'):Click()
        assert(not buyRow('Copper Bar') and visible('Press Check my list to see live prices.'))
        """)

    def test_an_item_starred_before_stays(self):
        run(MATERIALS + """
        fav['c:2589'] = true
        favorites()
        button('Add levelling materials'):Click()
        button('Remove levelling materials'):Click()
        assert(fav['c:2589'] and not fav['c:2840'])
        """)

    def test_without_sales_it_says_so(self):
        run(MATERIALS + """
        for k in pairs(market.history) do market.history[k] = nil end
        favorites()
        button('Add levelling materials'):Click()
        assert(next(fav) == nil and visible('Not enough sales seen yet.'))
        """)

    def test_retail_has_no_such_button(self):
        run(MATERIALS + """
        F.AH.isRetail = function() return true end
        favorites()
        assert(not visible('Add levelling materials'))
        """)


if __name__ == "__main__":
    unittest.main()
