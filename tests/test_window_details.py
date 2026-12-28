"""Sounds of sales and outbids, the window's size, the data summary, My results, and table headers
that fit their columns in both languages."""

import unittest

from test_addon import SETUP, run, runtime
from test_classic_ui import classic

BASE = SETUP + r'''local F, UI = ForeverFlip, ForeverFlip.UI
ERR_AUCTION_OUTBID_S = "You have been outbid on %s."
local function box(page, setting)
    for _, b in ipairs(UI.settingFrames[page].optionBoxes) do
        if b.setting == setting then return b end
    end
end
'''

PAGES = ['deals', 'shop', 'mybids', 'crafting', 'deals:disenchant', 'sell', 'auctions', 'undercuts',
         'analytics', 'stats', 'journal']


class EventSoundTests(unittest.TestCase):
    def test_a_sale_sounds_once_in_a_few_seconds(self):
        run(BASE + r'''local before = sounds
        fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Linen Cloth.')
        assert(sounds == before + 1, 'a sale sounds')
        fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Linen Cloth.')
        assert(sounds == before + 1, 'a second sale at once makes no second sound')
        now = now + 4
        fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Linen Bag.')
        assert(sounds == before + 2)
        F.db.settings.soundSold = false; now = now + 10
        fire('CHAT_MSG_SYSTEM', 'A buyer has been found for your auction of Linen Bag.')
        assert(sounds == before + 2, 'turned off')''')

    def test_an_outbid_on_a_bid_of_ours_sounds(self):
        run(BASE + r'''local before = sounds
        fire('CHAT_MSG_SYSTEM', 'You have been outbid on Linen Bag.')
        assert(sounds == before, 'no bid of ours: no sound')
        F.Bids.outbid = function() return true end
        fire('CHAT_MSG_SYSTEM', 'You have been outbid on Linen Bag.')
        assert(sounds == before + 1)
        F.db.settings.soundOutbid = false; now = now + 10
        fire('CHAT_MSG_SYSTEM', 'You have been outbid on Linen Bag.')
        assert(sounds == before + 1, 'turned off')''')

    UNDERCUT = r'''local T = F.Trade
        T.owned = { { auctionID = 7, qty = 2, key = 'c:10', name = 'Linen Cloth', price = 100 },
            { auctionID = 8, qty = 1, key = 'i:30', name = 'Linen Bag', price = 900 } }
        local function undercut(key, unit)
            T.prices[key] = { at = F.Engine.clock(), rows = { { unit = unit, qty = 1 } } }
            T.noticeUndercuts()
        end
        local before = sounds
        '''

    def test_undercuts_found_by_one_check_make_one_sound(self):
        run(BASE + self.UNDERCUT + r'''undercut('c:10', 80)
        assert(sounds == before + 1, 'an undercut sounds')
        T.noticeUndercuts(); now = now + 5; undercut('i:30', 800)
        assert(sounds == before + 1, 'Check prices finds them one after another')
        now = now + 61; T.noticeUndercuts()
        assert(sounds == before + 1, 'the same undercuts are not news')
        undercut('c:10', 70)
        assert(sounds == before + 2, 'a lower price is')
        F.db.settings.soundUndercut = false; now = now + 61; undercut('c:10', 60)
        assert(sounds == before + 2, 'turned off')''')

    def test_an_undercut_sounds_without_its_chat_line_too(self):
        run(BASE + self.UNDERCUT + r'''F.db.settings.tellAuctions = false
        undercut('c:10', 80)
        assert(sounds == before + 1)''')

    def test_a_kept_or_ignored_item_makes_no_undercut_sound(self):
        run(BASE + self.UNDERCUT + r'''T.hide('c:10', 'Linen Cloth'); F.db.ignored = { ['i:30'] = 'Linen Bag' }
        undercut('c:10', 80); undercut('i:30', 800)
        assert(sounds == before, 'nothing puts them up again, so there is nothing to answer')''')

    def test_an_expired_auction_sounds_unless_it_is_off(self):
        run(BASE + r'''ERR_AUCTION_EXPIRED_S = 'Your auction of %s has expired.'
        local before = sounds
        fire('CHAT_MSG_SYSTEM', 'Your auction of Linen Cloth has expired.')
        assert(sounds == before + 1)
        F.db.settings.soundExpired = false; now = now + 10
        fire('CHAT_MSG_SYSTEM', 'Your auction of Linen Bag has expired.')
        assert(sounds == before + 1, 'turned off')''')

    def test_the_new_sounds_have_switches_in_both_looks(self):
        run(BASE + r'''UI.show('settings:messages')
        for _, key in ipairs({ 'soundUndercut', 'soundExpired' }) do
            local b = assert(box('messages', key), key)
            assert(b:GetChecked(), 'on for a new profile')
            b:SetChecked(false); b:Click()
            assert(F.db.settings[key] == false, key)
        end''')
        classic().execute(BASE + r'''UI.show('settings:messages')
        for _, key in ipairs({ 'soundUndercut', 'soundExpired' }) do
            local b = assert(UI[key .. 'Box'], key)
            assert(b:GetChecked(), 'on for a new profile')
            b:SetChecked(false); b:Click()
            assert(F.db.settings[key] == false, key)
            F.db.settings[key] = true; UI.refreshMessages()
            assert(b:GetChecked(), key .. ' follows the setting')
        end''')

    def test_the_alerts_page_switches_them(self):
        run(BASE + r'''UI.show('settings:messages')
        local sold, outbid = box('messages', 'soundSold'), box('messages', 'soundOutbid')
        assert(sold:GetChecked() and outbid:GetChecked(), 'on for a new profile')
        sold:SetChecked(false); sold:Click()
        assert(F.db.settings.soundSold == false and F.db.settings.soundOutbid == true)''')


class WindowScaleTests(unittest.TestCase):
    def test_the_display_page_sizes_the_window_and_reset_brings_it_back(self):
        run(BASE + r'''UI.show('settings:display')
        assert(UI.scaleBox:GetText():find('100'), UI.scaleBox:GetText())
        F.db.settings.uiScalePercent = 90
        UI.applyUIScale(); UI.syncUIScale()
        assert(UI.uiScalePercent() == 90 and UI.scaleBox:GetText():find('90'), UI.scaleBox:GetText())
        UI.resetSettings()
        assert(UI.uiScalePercent() == 100 and not F.db.settings.windowScale)
        local function migrated(inner, outer, auto)
            local settings = F.Data.open({settings = {windowScale = inner, uiScalePercent = outer, pixelPerfect = auto}}).settings
            assert(settings.windowScale == nil)
            return settings.uiScalePercent
        end
        assert(migrated(.9) == 90 and migrated(1.1, 100) == 110 and migrated(1.1, 80) == 80)
        assert(migrated(.9, 100, true) == 100 and migrated(7) == 100 and migrated('broken') == 100)''')


class DataSummaryTests(unittest.TestCase):
    def test_the_data_page_says_what_is_saved(self):
        run(BASE + r'''fullScan()
        F.db.fitDropped = { at = now, items = 42, constants = 1 }
        -- The account's last request can be of another auction house: it says nothing about these prices.
        F.db.lastScan, F.Scan.last.at = F.Engine.clock(), F.Engine.clock() - 7200
        UI.show('settings:data')
        local rows = {}
        for _, row in ipairs((UI.common.form.dataFacts())) do rows[row[1]] = row[2] end
        assert(rows['Items with price history'] == '4', rows['Items with price history'])
        assert(rows['Last full scan'] == '2 h ago', rows['Last full scan'])
        assert(rows['Last full scan'] == UI.age(F.Scan.last.at, true), 'the time beside the menu')
        local _, notes = UI.common.form.dataFacts()
        assert(UI.safetyText:GetText() == 'Notes: 1', UI.safetyText:GetText())
        assert(#notes == 1 and notes[1]:find('At the last logout 42 items', 1, true), notes[1])''')


class ResultsViewTests(unittest.TestCase):
    def test_my_results_lists_every_item_of_the_period(self):
        run(BASE + r'''local c = F.Data.char(F.db, F.Engine.owner())
        c.journal[#c.journal + 1] = { at = now - 60, kind = 'sell', key = 'c:10', name = 'Linen Cloth', qty = 5, amount = 1000, profit = 400 }
        c.journal[#c.journal + 1] = { at = now - 30, kind = 'sell', key = 'c:30', name = 'Linen Bag', qty = 1, amount = 500, profit = -100 }
        UI.show('stats'); UI.setMarketPanel(true); UI.analyticsDays = 1; UI.viewButtons.results:Click()
        local h = UI.marketTable.headers
        assert(h[2]:GetText() == 'Profit' and h[5]:GetText() == 'Return', h[2]:GetText())
        local rows = UI.marketTable.rows
        assert(rows[1]:IsShown() and rows[2]:IsShown() and not rows[3]:IsShown())
        local first, second = rows[1].cols, rows[2].cols
        assert(first[1]:GetText():find('4s', 1, true) and first[3]:GetText() == '5' and first[4]:GetText():find('67'), first[1]:GetText() .. '|' .. first[3]:GetText())
        local lost = second[1]:GetText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
        assert(lost:find('^[-−]') or lost:find('^\226\136\146'), lost)
        UI.viewButtons.gaps:Click()
        assert(h[2]:GetText() == 'Usual price', 'the market lists get their names back')''')


class NameFlickerTests(unittest.TestCase):
    def test_a_row_keeps_its_name_while_the_item_reloads(self):
        run(BASE + r'''local nameOf = UI.shared.nameOf
        local first = nameOf('c:10')
        assert(F.Util.linkName(first) == 'Linen Cloth', first)
        local info = F.Compat.itemInfo
        F.Compat.itemInfo = function() return nil end   -- dropped from the client's cache
        assert(nameOf('c:10') == first, nameOf('c:10'))
        assert(nameOf('c:10', '|cff1eff00|Hitem:10::|h[]|h|r') == first, 'an empty link keeps it too')
        assert(nameOf('c:99999') == 'item:99999', 'never seen: the id')
        F.Compat.itemInfo = info''')


class MenuSummaryTests(unittest.TestCase):
    def test_the_scan_card_shows_the_last_scan_in_four_figures(self):
        run(BASE + r'''UI.leftPanel.GetHeight = function() return 700 end
        enableBrowse(); fullScan(); UI.show('deals')
        local card = UI.scanCard
        assert(card:IsShown() and not UI.summary:IsShown(), 'the full summary is only in the hover')
        assert(card.age:GetText() == 'just now' or card.age:GetText():find('ago'), card.age:GetText())
        for i = 1, 4 do assert(card.figures[i]:GetText():find('[0-9]'), i) end
        local summary = UI.summary:GetText()
        assert(summary:find('Auctions') and summary:find('Sniper'), summary)
        UI.show('journal:disenchant')
        assert(card:IsShown() and (UI.menuMaxOffset or 0) == 0, 'the views are tabs above the page: the menu does not grow')
        local view
        for _, c in ipairs(UI.categories) do
            for _, sub in ipairs(c.subs) do
                for _, k in ipairs(sub.kids or {}) do
                    if k.id == 'journal:disenchant' then view = k end
                end
            end
        end
        assert(view and view:IsShown() and view.selected:IsShown(), 'the open view is in sight')''')

    def test_a_short_window_keeps_the_menu_and_gives_up_the_card(self):
        run(BASE + r'''local height = 700
        UI.leftPanel.GetHeight = function() return height end
        UI.show('deals')
        assert(UI.scanCard:IsShown())
        height = UI.common.scanCardRoom()
        UI.common.fitScanCard()
        assert(not UI.scanCard:IsShown())
        height = 700
        UI.common.fitScanCard()
        assert(UI.scanCard:IsShown(), 'and takes it back with the room')''')

    def test_the_snipers_dot_and_line_follow_its_state(self):
        run(BASE + r'''enableBrowse(); fullScan(); UI.show('deals')
        local dot, line = UI.sniperDot, UI.scanCard.sniper
        assert(dot.width == dot.height)
        local color
        function dot:SetVertexColor(r, g, b) color = {r, g, b} end
        F.db.settings.sniper = true
        UI.refreshSummary()
        local c = F.Sniper.paused() and UI.theme.rgb.amber or UI.theme.rgb.green
        assert(color[1] == c[1] and color[2] == c[2] and line:GetText() ~= 'Sniper off', line:GetText())
        F.db.settings.sniper = false
        UI.refreshSummary()
        c = UI.theme.rgb.muted
        assert(color[1] == c[1] and color[3] == c[3] and line:GetText() == 'Sniper off', line:GetText())''')

    def test_the_classic_summary_grows_back_when_the_panel_does_without_a_page_change(self):
        classic().execute(r'''local UI = ForeverFlip.UI
        UI.leftPanel.GetHeight = function() return 300 end
        UI.show('deals')
        local short = UI.summaryLines
        UI.leftPanel.GetHeight = function() return 480 end -- the window laid out after
        UI.refresh()
        assert(UI.summaryLines > short, short .. ' -> ' .. UI.summaryLines)''')


class ChooseButtonTests(unittest.TestCase):
    def test_the_full_labels_come_back_whole_after_the_short_ones(self):
        classic().execute(r'''local UI = ForeverFlip.UI; UI.show('sell')
        for _, b in ipairs({ UI.chooseAH, UI.chooseVendor }) do
            b.SetWidth = function(s, w) rawset(s, "testWidth", w) end
            b.GetWidth = function(s) return rawget(s, "testWidth") or 0 end
        end
        local list = UI.sellButtonsList
        list.GetWidth = function() return 300 end
        UI.layoutSellButtons()
        assert(UI.chooseShort and UI.chooseAH:GetText() == 'AH', UI.chooseAH:GetText())
        list.GetWidth = function() return 800 end
        UI.layoutSellButtons()
        for _, b in ipairs({ UI.chooseAH, UI.chooseVendor }) do
            assert(not UI.chooseShort and b:GetText():find('Choose', 1, true), b:GetText())
            assert(not rawget(b, 'labelCut'), 'the label is not cut: ' .. b:GetText() .. ' at ' .. b:GetWidth())
            assert(b:GetWidth() >= #b:GetText() * 7 + 24)
        end''')


class HeaderFitTests(unittest.TestCase):
    """Every fixed column's name fits in its width (the sort arrow takes 13 px), estimated at
    CHAR_WIDTH px a letter; a name that does not fit is cut in the game."""

    def overflow(self, language):
        lua = runtime(open_ah=False)
        pages = '{' + ','.join("'%s'" % p for p in PAGES) + '}'
        return lua.execute(r'''measureText = true
        ForeverFlip.db.settings.language = '%s'; ForeverFlip.Locale.apply('%s')
        fire('AUCTION_HOUSE_SHOW'); ForeverFlip.UI.frame:Show()
        for _, id in ipairs(%s) do ForeverFlip.UI.show(id) end
        -- The columns widen to their headings once the window has a size, which this client lacks.
        local fitted, seen = 0, {}
        local function fit(t, deep)
            if type(t) ~= 'table' or seen[t] then return end
            seen[t] = true
            if rawget(t, 'headers') and rawget(t, 'fit') then
                local header = t.headers[2].parent
                function header:GetWidth() return 900 end
                for _, h in ipairs(t.headers) do
                    function h:GetFontString() return self end
                end
                t.fit()
                fitted = fitted + 1
            end
            if deep > 0 then
                for _, inner in pairs(t) do fit(inner, deep - 1) end
            end
        end
        fit(ForeverFlip.UI, 2)
        assert(fitted > 8, fitted)
        local bad = {}
        for _, w in ipairs(widgets) do
            local width = rawget(w, 'columnWidth')
            if width then
                local need = w:GetUnboundedStringWidth()
                if need > width - 13 then
                    bad[#bad + 1] = string.format('%%s (%%d px, needs %%d)', w:GetText(), width, need)
                end
            end
        end
        return table.concat(bad, '; ')''' % (language, language, pages))

    def test_english_headers_fit(self):
        self.assertEqual(self.overflow('en'), '')

    def test_ukrainian_headers_fit(self):
        self.assertEqual(self.overflow('uk'), '')


if __name__ == '__main__':
    unittest.main()
