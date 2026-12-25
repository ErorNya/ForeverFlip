"""25 December to 4 January: the coin's snow, holiday goods, the Christmas greeting and the 2026 card."""

import unittest

import lupa.lua51 as lupa

from test_addon import EXISTING, HERE, SETUP, load_lua, toc_files


def start(day, classic=False, language='en'):
    """The addon opened at noon of `day` ('2026-12-25'), local time."""
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    load_lua(lua, HERE / 'mock.lua')
    lua.execute('''function noon(y, m, d) return os.time({ year = y, month = m, day = d, hour = 12 }) end''')
    lua.execute('now = noon(%d, %d, %d)' % tuple(int(n) for n in day.split('-')))
    for path in toc_files():
        load_lua(lua, path)
    lua.globals().classic, lua.globals().language = classic, language
    # The mock's textures forget their file: this one keeps the coin's.
    lua.execute('''local create = CreateFrame
        function CreateFrame(...)
            local f = create(...)
            local texture = f.CreateTexture
            f.CreateTexture = function(...)
                local t = texture(...)
                t.SetTexture = function(self, file) self.texture = file end
                return t
            end
            return f
        end
        Minimap = CreateFrame('Frame')''')
    lua.execute('''
        ForeverFlipData = { settings = { language = language, classicUI = classic or nil }, introSeen = true }
        fire('ADDON_LOADED', 'ForeverFlip')
        F, UI, S = ForeverFlip, ForeverFlip.UI, ForeverFlip.Season
        if UI.confirmFrame then UI.confirmFrame:Hide() end
        F.db.seenVersion = F.version
        F.Util.coins = false
        COIN = "Interface\\\\AddOns\\\\ForeverFlip\\\\Media\\\\Logo"
        function coins(file)
            local n = 0
            for _, w in ipairs(widgets) do
                if rawget(w, 'texture') == file then n = n + 1 end
            end
            return n
        end
        function press(caption)
            for _, w in ipairs(widgets) do
                if w.kind == 'Button' and w:IsVisible() and w:GetText() == caption then w:Click() return end
            end
            error('missing ' .. caption)
        end''')
    lua.execute(EXISTING)
    lua.execute('F.db.settings.mode = "expert"; F.db.settings.openSimple = nil; F.db.settings.minimapButton = true')
    lua.execute("fire('AUCTION_HOUSE_SHOW'); UI.frame:Show(); UI.updateMinimap()")
    lua.execute(SETUP)
    return lua


class Dates(unittest.TestCase):
    def test_the_season_is_25_december_to_4_january(self):
        start('2026-12-25').execute('''
            for _, d in ipairs({ { 2026, 12, 24 }, { 2027, 1, 5 }, { 2026, 7, 1 } }) do
                assert(not S.on(noon(unpack(d))), d[2] .. '/' .. d[3])
            end
            for _, d in ipairs({ { 2026, 12, 25 }, { 2026, 12, 31 }, { 2027, 1, 1 }, { 2027, 1, 4 } }) do
                assert(S.on(noon(unpack(d))), d[2] .. '/' .. d[3])
            end''')

    def test_the_goods_stop_being_a_resale_on_31_december(self):
        start('2026-12-25').execute('''
            assert(not S.resaleOff(17197, noon(2026, 12, 30)))
            assert(S.resaleOff(17197, noon(2026, 12, 31)) and S.resaleOff(17197, noon(2027, 1, 4)))
            assert(not S.resaleOff(17197, noon(2027, 1, 5)), 'back to normal')
            assert(not S.resaleOff(6889, noon(2026, 12, 31)), 'Small Egg sells all year')''')


class Coin(unittest.TestCase):
    def test_the_coin_wears_snow_and_the_switch_takes_it_off(self):
        for classic in (False, True):
            with self.subTest(classic=classic):
                start('2026-12-26', classic).execute('''
                    assert(coins(COIN .. '-winter') > 0 and coins(COIN) == 0, coins(COIN .. '-winter'))
                    UI.optionSet('winterLook', false)
                    assert(coins(COIN .. '-winter') == 0 and coins(COIN) > 0)
                    UI.optionSet('winterLook', true)
                    assert(coins(COIN .. '-winter') > 0 and coins(COIN) == 0)''')

    def test_the_switch_is_in_settings_during_the_season_only(self):
        for classic in (False, True):
            for day, shown in (('2026-12-24', False), ('2026-12-25', True), ('2027-01-05', False)):
                with self.subTest(classic=classic, day=day):
                    lua = start(day, classic)
                    lua.globals().shown = shown
                    lua.execute('''
                        UI.show('settings:display')
                        local found = false
                        for _, w in ipairs(widgets) do
                            if rawget(w, 'text') == 'Winter look' and w:IsVisible() then found = true end
                        end
                        assert(found == shown)
                        assert((coins(COIN .. '-winter') > 0) == shown)''')


class Goods(unittest.TestCase):
    PLAN = '''
        local A, T = F.Advisor, F.Trade
        T.toPostAll = function() return { { key = 'c:17197', id = 17197 }, { key = 'c:2589', id = 2589 } } end
        T.quote = function() return { post = 500, net = 475, vendor = 100 } end
        F.AH.bagRows = function() return { { key = 'c:17197', count = 4 }, { key = 'c:2589', count = 2 } } end
        local c = F.Data.char(F.db, F.Engine.owner())
        c.positions['c:17197'] = { qty = 4, cost = 400, since = now, name = 'Gingerbread Cookie' }
        plan = {}
        for _, a in ipairs(A.plan()) do plan[a.id] = a end
        verdict = A.positions()[1].verdict'''

    def test_held_goods_have_a_line_of_their_own_in_the_plan(self):
        lua = start('2026-12-26')
        lua.execute(self.PLAN + '''
            assert(plan.winter.count == 1 and plan.winter.gold == 4 * 375, plan.winter.gold)
            assert(plan.post.count == 1, 'not counted under posting too')
            assert(not plan.liquidate and verdict == 'sell_now', verdict)''')

    def test_outside_the_season_they_are_posted_like_the_rest(self):
        lua = start('2027-01-05')
        lua.execute(self.PLAN + '''
            assert(not plan.winter and plan.post.count == 2 and verdict ~= 'sell_now', verdict)''')

    def test_the_plan_row_is_drawn_in_both_looks(self):
        for classic in (False, True):
            with self.subTest(classic=classic):
                start('2026-12-26', classic).execute(self.PLAN + '''
                    UI.show('advisor')
                    local found
                    for _, w in ipairs(widgets) do
                        local text = rawget(w, 'text')
                        if type(text) == 'string' and text:find('Sell your Winter Veil goods (1)', 1, true) then
                            found = true
                        end
                    end
                    assert(found, 'the row')
                    assert(not (F.db.errors and F.db.errors[1]), F.db.errors and F.db.errors[1] and F.db.errors[1].message)''')

    def test_no_resale_or_reset_of_the_goods_from_31_december(self):
        lua = start('2026-12-30')
        lua.execute('''
            local M, D = F.Market, F.Deals
            local function judge(id)
                local key, h = 'c:' .. id, {}
                M.recordSales(h, { [7800] = 30 }, 24 * 3600, now)
                h.sales.pairs = 4
                h.days = { { d = math.floor(now / 86400), m = 7800, min = 7800, n = 50 } }
                local rows = { { unit = 900, qty = 2 }, { unit = 998, qty = 6 }, { unit = 7800, qty = 40 } }
                local deal, why = D.evaluate({ key = key, id = id, kind = 'commodity', rows = rows, market = 7800,
                    scope = F.Engine.scope() }, 1, h, now)
                return deal, why
            end
            assert(judge(17197), 'a resale on 30 December')
            now = noon(2026, 12, 31)
            local deal, why = judge(17197)
            assert(not deal and why == 'not_selling', tostring(why))
            assert(judge(2589), 'other goods go on')''')


class ChristmasLine(unittest.TestCase):
    def said(self, day, extra=''):
        lua = start(day)
        lua.execute('local add = F.Log.add; said = 0; F.Log.add = function(k, t, o) '
                    'if tostring(t):find("Merry Christmas", 1, true) then said = said + 1 end return add(k, t, o) end')
        lua.execute(extra)
        for name in ('Linen Cloth', 'Wool Cloth'):
            lua.execute(f"fire('CHAT_MSG_SYSTEM', ERR_AUCTION_SOLD_S:format('{name}')); now = now + 60")
        return lua.globals().said

    def test_the_first_sale_of_25_december_is_greeted_once(self):
        self.assertEqual(self.said('2026-12-25'), 1)

    def test_no_greeting_on_other_days_or_when_turned_off(self):
        self.assertEqual(self.said('2026-12-26'), 0)
        self.assertEqual(self.said('2026-12-25', 'F.db.settings.tellAuctions = false'), 0)
        self.assertEqual(self.said('2026-12-25', 'F.db.settings.winterLook = false'), 0)

    def test_the_greeting_comes_again_next_year(self):
        lua = start('2026-12-25')
        lua.execute('''
            assert(S.firstSale() and not S.firstSale())
            now = noon(2027, 12, 25)
            assert(S.firstSale() and not S.firstSale())''')


class Greetings(unittest.TestCase):
    def test_the_words_change_with_the_year_and_follow_the_switch(self):
        start('2026-12-25').execute('''
            assert(S.greeting() == 'Happy Winter Veil' and S.greeting(noon(2026, 12, 31)) == 'Happy Winter Veil')
            assert(S.greeting(noon(2027, 1, 1)) == 'Happy New Year' and S.greeting(noon(2027, 1, 4)) == 'Happy New Year')
            assert(S.greeting(noon(2026, 12, 24)) == nil and S.greeting(noon(2027, 1, 5)) == nil)
            F.db.settings.winterLook = false
            assert(S.greeting() == nil)''')

    def test_the_minimap_button_greets_in_both_looks(self):
        for classic in (False, True):
            for day, shown in (('2026-12-26', True), ('2026-12-20', False)):
                start(day, classic=classic).execute('''
                    local lines, add = {}, GameTooltip.AddLine
                    GameTooltip.AddLine = function(self, text, ...) lines[#lines + 1] = text return add(self, text, ...) end
                    UI.launcherTooltip(UIParent)
                    greeted = table.concat(lines, '\\n'):find('Happy Winter Veil', 1, true) ~= nil
                    assert(greeted == %s, table.concat(lines, '\\n'))''' % str(shown).lower())

    def test_the_header_has_snowflakes_that_follow_the_switch(self):
        flakes = '''
            local shown, all = 0, 0
            for _, w in ipairs(widgets) do
                if rawget(w, 'texture') == 'Interface\\\\AddOns\\\\ForeverFlip\\\\Media\\\\Snowflake' then
                    all = all + 1
                    if w:IsShown() then shown = shown + 1 end
                end
            end
            return shown, all'''
        lua = start('2026-12-26')
        shown, every = lua.execute(flakes)
        self.assertEqual((shown, every), (every, 7))
        lua.execute("UI.optionSet('winterLook', false)")
        self.assertEqual(lua.execute(flakes), (0, 7))
        self.assertEqual(start('2026-12-20').execute(flakes), (0, 7))

    def test_the_goods_say_when_to_sell_them_in_both_tooltips(self):
        for classic in (False, True):
            for day, item, warned in (('2026-12-26', 17197, True), ('2027-01-02', 17197, True),
                                      ('2027-01-03', 17197, False), ('2026-12-26', 2589, False)):
                lua = start(day, classic=classic)
                lua.globals().id = item
                text = lua.execute('''
                    addItem(17197, 'Gingerbread Cookie', 10, 'commodity')
                    addItem(2589, 'Linen Cloth', 13, 'commodity')
                    local history = F.Data.market(F.db, F.Engine.scope()).history
                    history[F.AH.keyFor(id)] = { days = { { d = math.floor(now / 86400), m = 200, min = 150, n = 50 } },
                        at = now, median = 200, last = 200 }
                    F.Data.market(F.db, F.Engine.scope()).scannedAt = now
                    F.Scan.last = { at = now }
                    local tip = UI.tipRecorder()
                    tip.GetItem = function() return 'x', 'item:' .. id end
                    tip.Show = function() end
                    F.Data.reading(UI.tooltipLines, tip, nil)
                    local out = {}
                    for _, c in ipairs(tip.calls) do out[#out + 1] = tostring(c[2]) end
                    return table.concat(out, '\\n')''')
                self.assertTrue(text, (day, item, classic))
                self.assertEqual('Sell it by 2 January' in text, warned, (day, item, classic, text))


class Year(unittest.TestCase):
    RECORDS = '''
        local c = F.Data.char(F.db, F.Engine.owner())
        local function day(y, m, d) return math.floor(os.time({ year = y, month = m, day = d, hour = 12 }) / 86400) end
        c.daily = {
            [day(2026, 12, 12)] = { profit = 5000, sales = 3 },
            [day(2026, 12, 13)] = { profit = -800, sales = 1 },
            [day(2026, 12, 14)] = { profit = 0, sales = 0, buys = 2 },
            [day(2027, 1, 2)] = { profit = 90000, sales = 9 },
        }
        c.stats['c:2589'] = { name = 'Linen Cloth', profit = 4200, sold = 40 }
        c.stats['c:2592'] = { name = 'Wool Cloth', profit = 90100, sold = 50 }
        c.journal = { { at = noon(2027, 1, 2), kind = 'sell', key = 'c:2592', profit = 90000, amount = 95000 } }
        local other = F.Data.char(F.db, 'Realm-Other')
        other.daily = { [day(2026, 12, 12)] = { profit = 1000, sales = 1 } }
        other.stats['c:2589'] = { name = 'Linen Cloth', profit = 1000, sold = 4 }'''

    def test_the_year_ends_on_31_december_and_counts_every_character(self):
        lua = start('2027-01-03')
        lua.execute(self.RECORDS + '''
            local y = S.year()
            assert(y.year == 2026 and y.profit == 5200 and y.sales == 5 and y.days == 2, y.profit .. ' ' .. y.sales)
            assert(y.best.day == day(2026, 12, 12) and y.best.profit == 6000, y.best.profit)
            assert(y.item.key == 'c:2589' and y.item.profit == 5200, 'January is not part of it: ' .. y.item.key)''')

    def test_the_card_exists_for_2026_only(self):
        start('2026-12-25').execute('''
            assert(S.closing() == 2026 and S.closing(noon(2027, 1, 4)) == 2026)
            assert(S.closing(noon(2026, 12, 24)) == nil and S.closing(noon(2027, 1, 5)) == nil)
            assert(S.closing(noon(2027, 12, 26)) == nil, 'sixty days of records are no year')''')

    def test_analytics_opens_the_card(self):
        lua = start('2026-12-28')
        lua.execute(self.RECORDS + '''
            UI.show('analytics')
            press('2026 in gold')
            local w = UI.confirmFrame
            assert(w:IsShown() and w.heading:GetText() == '2026 in gold', w.heading:GetText())
            local note = w.note:GetText()
            assert(note:find('12 Dec', 1, true) and note:find('Linen Cloth', 1, true), note)
            assert(w.item.detail:GetText() == '5 sales on 2 days', w.item.detail:GetText())''')

    def test_the_card_can_be_copied_without_coin_pictures(self):
        for classic in (False, True):
            start('2026-12-28', classic=classic).execute(self.RECORDS + '''
                F.Util.coins = true
                local title, text
                UI.showText = function(a, b) title, text = a, b end
                local ask = UI.common.ask
                UI.common.ask = function(_, q) q.onAccept() end
                UI.common.showYear()
                assert(title == '2026 in gold', title)
                assert(not text:find('|T', 1, true), text)
                assert(text:find('^Forever Flip, 2026 in gold\\nProfit 52s, 5 sales on 2 days\\nBest day: 12 Dec'), text)''')

    def test_the_first_login_of_january_sums_up_the_year_once(self):
        lua = start('2027-01-02')
        lua.execute(self.RECORDS + '''
            local line = S.newYear()
            assert(line:find('Happy New Year. In 2026 your sales (5) brought', 1, true), line)
            assert(S.newYear() == nil, 'once')
            F.db.winterYear = nil
            assert(S.newYear(noon(2026, 12, 31)) == nil and S.newYear(noon(2027, 1, 5)) == nil)
            F.db.settings.winterLook = false
            assert(S.newYear() == nil)''')

    def test_a_year_without_profit_is_not_mentioned(self):
        start('2027-01-02').execute("assert(S.newYear() == nil and F.db.winterYear == nil)")

    def test_the_card_opens_without_a_single_sale(self):
        start('2026-12-28').execute('''
            UI.show('analytics')
            press('2026 in gold')
            assert(UI.confirmFrame.item.detail:GetText() == '0 sales on 0 days')''')

    def test_classic_shows_it_in_the_game_popup(self):
        lua = start('2026-12-28', classic=True)
        lua.execute(self.RECORDS + '''
            local text
            StaticPopupDialogs = {}
            StaticPopup_Show = function(_, t) text = t end
            UI.show('analytics')
            press('2026')
            assert(text and text:find('2026 in gold', 1, true) and text:find('5 sales on 2 days', 1, true), text)''')

    def test_january_stays_out_of_the_best_item_after_its_entries_left_the_journal(self):
        lua = start('2027-01-03')
        lua.execute(self.RECORDS + '''
            local me = F.Engine.char()
            local before = S.year().item
            assert(before.key == 'c:2589' and before.profit == 5200, before.profit)
            for i = 1, 510 do
                F.Data.log(me, { at = now + i, kind = 'expired', key = 'c:1', name = 'x', qty = 1, amount = 0 })
            end
            for _, e in ipairs(me.journal) do assert(e.key == 'c:1', 'every sale left the journal') end
            local after = S.year().item
            assert(after.key == 'c:2589' and after.profit == 5200, after.key .. ' ' .. after.profit)''')


if __name__ == '__main__':
    unittest.main()
