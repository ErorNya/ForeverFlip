"""Words the pages make at run time: capitals, sentences, counts, captions and the texts kept in tables."""
import re
import unittest

from test_addon import ADDON, SETUP, run, runtime
from test_classic_ui import classic, clean

BASE = SETUP + "local F, UI = ForeverFlip, ForeverFlip.UI\n"


class WordTests(unittest.TestCase):
    def test_capitals_leave_markup_alone_and_know_ukrainian_letters(self):
        run(BASE + """
        local caps = UI.theme.caps
        assert(caps('Usual price')=='USUAL PRICE' and caps('')=='')
        assert(caps('Їжак і ґанок є')=='ЇЖАК І ҐАНОК Є', caps('Їжак і ґанок є'))
        assert(caps('|cffaabbccready|r |Tpath\\\\file:12|t x')=='|cffaabbccREADY|r |Tpath\\\\file:12|t X')
        """)

    def test_a_status_starts_with_a_capital_in_modern_only(self):
        run(BASE + """
        assert(UI.sentence('ready')=='Ready' and UI.sentence('')=='')
        assert(UI.sentence('|cff00ff00ready now|r')=='|cff00ff00Ready now|r')
        assert(UI.sentence('є в сумках')=='Є в сумках', UI.sentence('є в сумках'))
        assert(UI.sentence('100% sure')=='100% sure')
        """)
        lua = classic()
        lua.execute("assert(UI.sentence('ready')=='ready')")
        clean(lua)

    def test_the_scan_caption_stays_whole_in_ukrainian_and_widens_the_button(self):
        lua = runtime()
        lua.globals().measureText = True
        lua.execute(BASE + """
        F.Locale.apply('uk')
        UI.show('deals')
        F.Compat.caps.fullScan = true
        local left = 0
        F.Scan.cooldown = function() return left end
        F.Sniper.canQuick = function() return true end
        UI.refreshStatus()
        local short, plain = UI.scanButton:GetText(), UI.scanButton.width
        left = 920
        UI.refreshStatus()
        local long = UI.scanButton:GetText()
        assert(long:find('15:20',1,true) and long~=short, long)
        assert(UI.scanButton.width > plain, 'a longer caption takes a wider button')
        -- The countdown keeps the width, so nothing beside the button moves.
        local wide, sets = UI.scanButton.width, 0
        local fit = UI.scanButton.fitWidth
        UI.scanButton.fitWidth = function(...) sets = sets + 1 return fit(...) end
        left = 919
        UI.refreshStatus()
        assert(UI.scanButton:GetText():find('15:19',1,true) and UI.scanButton.width==wide and sets==0)
        -- No letter is cut in half.
        for _, text in ipairs({ short, long }) do
            local rest = text:gsub('[\\194-\\244][\\128-\\191]+', '')
            assert(not rest:find('[\\128-\\255]'), text)
        end
        """)

    def test_texts_kept_in_tables_are_translated(self):
        locale = (ADDON / "Locale/Locale.lua").read_text(encoding="utf-8")
        known = set(re.findall(r'^    \["((?:[^"\\]|\\.)*)"\] =', locale, re.M))
        known |= set(re.findall(r"^    (\w+) =", locale, re.M))

        def table(file, name):
            text = (ADDON / file).read_text(encoding="utf-8")
            body = re.search(r"^local %s = \{(.*?)^\}|^local %s = \{([^\n]*)\}$" % (name, name), text, re.S | re.M)
            self.assertIsNotNone(body, "%s has no table %s" % (file, name))
            return body.group(1) or body.group(2)

        found = 0
        for file, name in (
            ("UI/UIDeals.lua", "MONTHS"),
            ("UI/UIDeals.lua", "WEEKDAYS"),
            ("UI/UISettings.lua", "LEVELS"),
            ("UI/UISettings.lua", "PURPOSE"),
            ("UI/UIWelcome.lua", "STEPS"),
            ("UI/UIWelcome.lua", "MODES"),
            ("UI/UIMail.lua", "WORDS"),
            ("UI/UIAnalytics.lua", "MARKET_VIEWS"),
        ):
            words = re.findall(r'"((?:[^"\\]|\\.)*)"', table(file, name))
            for word in words:
                if not re.match(r"[A-Z]", word):
                    continue
                found += 1
                with self.subTest(table=name, text=word):
                    self.assertIn(word, known)
        self.assertGreater(found, 80)


class CountTests(unittest.TestCase):
    def test_the_by_item_count_equals_the_rows_for_one_and_all_characters(self):
        run(BASE + """
        local A = F.Analytics
        local d = F.db
        F.Data.addPosition = F.Data.addPosition
        local mine = F.Engine.char()
        mine.stats = { ['c:10']={ bought=1, sold=1, profit=5 }, ['c:20']={ bought=2, sold=0, profit=0 } }
        mine.positions = { ['c:20']={ { qty=2, unit=5 } }, ['c:30']={ { qty=1, unit=5 } } }
        for _, scope in ipairs({ false, 'all' }) do
            local s = scope or nil
            assert(A.itemCount(s)==#A.itemStats(s), A.itemCount(s) .. ' / ' .. #A.itemStats(s))
        end
        assert(A.itemCount()==3, A.itemCount())
        F.Deals.list = { { key='c:10' }, { key='c:20' } }
        UI.showTrades = nil
        assert(UI.itemCount()==3, 'own results first')
        UI.showTrades = false
        assert(UI.itemCount()==2, 'the market list')
        mine.stats, mine.positions = {}, {}
        UI.showTrades = nil
        assert(UI.itemCount()==2, 'no results: the market list')
        """)

    def test_a_tab_that_has_no_room_for_its_count_tells_it_on_hover(self):
        run(BASE + """
        UI.show('deals:all')
        local row
        for _, chip in ipairs(UI.chips) do if chip.row.id=='deals:flip' then row = chip.row end end
        assert(row, 'the Resale tab')
        local said = {}
        GameTooltip = setmetatable({}, { __index=function() return function() end end })
        function GameTooltip:SetText(t) said[#said+1] = t end
        function GameTooltip:AddLine(t) said[#said+1] = t end
        UI.theme.chipCount(row, 12)
        row.ffBadge.text:Hide()
        row.scripts.OnEnter(row)
        assert(said[1]=='Resale' and said[2]=='12 items', table.concat(said, '|'))
        said = {}
        row.ffBadge.text:Show()
        row.scripts.OnEnter(row)
        assert(#said==0, 'the tab says it itself')
        """)

    def test_the_selling_tabs_are_laid_out_only_when_a_count_changes(self):
        run(BASE + """
        UI.show('sell:sale')
        UI.refresh()
        local laid = 0
        local layout = UI.layoutChips
        UI.layoutChips = function(...) laid = laid + 1 return layout(...) end
        F.Engine.changed(); UI.refresh()
        F.Engine.changed(); UI.refresh()
        local still = laid
        F.Trade.hiddenItems = function() return { {}, {}, {} } end
        F.Engine.changed(); UI.refresh()
        assert(laid > still and UI.menuKids['sell:hidden'].count==3)
        local after = laid
        F.Engine.changed(); UI.refresh()
        assert(laid==after, 'the same counts lay nothing out')
        """)


class SettingsPackageTests(unittest.TestCase):
    def test_export_import_and_why_open_from_modern_and_classic(self):
        body = """
        UI.show('settings:presets')
        if UI.whyButton then UI.whyButton:Click() else UI.showWhy() end
        assert(UI.exportFrame:IsShown() and #UI.exportFrame.box:GetText()>50, 'why these values')
        UI.exportFrame:Hide()
        UI.show('settings:data')
        UI.exportSettings()
        local text = UI.exportFrame.box:GetText()
        assert(#text>100, text)
        F.db.settings.maxGold = 123450000
        UI.importSettings()
        local w = UI.exportFrame
        w.box:SetText('nonsense')
        w.import:Click()
        assert(F.db.settings.maxGold==123450000, 'a wrong package changes nothing')
        """
        run(BASE + body)
        lua = classic()
        lua.execute(body)
        clean(lua)

    def test_a_shopping_line_of_an_auctionator_style_text_is_read_as_name_count_and_gold(self):
        run(BASE + """
        local p = F.Shopping.preview('Bismuth | 20 | 200')
        local e = p.rows[1]
        assert(#p.rows==1 and e.name=='Bismuth' and e.qty==20, tostring(e.name) .. '/' .. tostring(e.qty))
        assert(e.price==2000000 or e.max==2000000 or e.limit==2000000, 'gold')
        """)


if __name__ == "__main__":
    unittest.main()
