"""What is kept of an error: how often it came and since when, errors BugGrabber caught, the game's values
the addon's code has touched, and settings of a wrong type put right."""
import unittest

from test_addon import run


class ErrorCountTests(unittest.TestCase):
    def test_a_repeated_error_is_told_once_and_counted(self):
        run('''local F, E = ForeverFlip, ForeverFlip.Engine
        F.db.errors = {}
        local told = 0
        local add = F.Log.add
        F.Log.add = function(kind, ...) if kind == 'error' then told = told + 1 end return add(kind, ...) end
        E.report('boom'); now = now + 100; E.report('boom'); now = now + 100; E.report('boom')
        local e = F.db.errors[1]
        assert(told == 1 and #F.db.errors == 1 and e.n == 3 and e.last - e.at == 200, e.n)
        assert(F.Report.text():find('x3 since', 1, true), F.Report.text())''')

    def test_an_error_of_an_earlier_session_goes_on_counting(self):
        run('''local F = ForeverFlip
        F.db.errors = { { at = now - 9000, version = '3.0', message = 'other' },
            { at = now - 8000, version = '3.0', message = 'boom', n = 4 }, 'damaged' }
        F.Engine.report('boom')
        local e = F.db.errors[1]
        assert(#F.db.errors == 3 and e.message == 'boom' and e.n == 5 and e.sessions == 2)
        assert(e.at == now - 8000 and e.last == now and e.version == F.version)
        F.db.errors[3] = nil
        assert(F.Report.text():find('x5 in 2 sessions since', 1, true), F.Report.text())''')

    def test_a_flood_of_different_errors_stops_after_ten_a_minute(self):
        run('''local F, E = ForeverFlip, ForeverFlip.Engine
        F.db.errors = {}
        now = now + 1000
        for i = 1, 50 do E.report('bad value ' .. i) end
        assert(#F.db.errors == E.ERROR_BURST and E.errorsSkipped == 40)
        assert(F.Report.text():find('and 40 more', 1, true))
        now = now + 61; E.report('later')
        assert(F.db.errors[1].message == 'later')''')

    def test_buggrabbers_errors_that_name_us_reach_the_report(self):
        run('''local F = ForeverFlip
        F.db.errors = { { at = now, version = F.version, message = 'Interface/AddOns/ForeverFlip/UI/UI.lua:1: known | x' } }
        local db = {
            { message = 'Interface/AddOns/Other/Other.lua:5: not ours', stack = 'Other/Other.lua:5', time = now, counter = 9 },
            { message = 'attempt to index nil', time = now, counter = 7, locals = 'name = "Secretname"',
                stack = '[string "x"]\\nInterface/AddOns/ForeverFlip/UI/UIDeals.lua:77: in function\\nmore' },
            { message = 'Interface/AddOns/ForeverFlip/UI/UI.lua:1: known', time = now, counter = 2 },
        }
        BugGrabber = { GetDB = function() return db end }
        local text = F.Report.text()
        assert(text:find('BugGrabber', 1, true) and text:find('x7 attempt to index nil | ForeverFlip/UI/UIDeals.lua:77', 1, true), text)
        assert(not text:find('not ours', 1, true) and not text:find('Secretname', 1, true))
        assert(select(2, text:gsub('BugGrabber', '')) == 1, 'one it already lists is not repeated')
        BugGrabber.GetDB = function() error('changed') end
        assert(not F.Report.text():find('BugGrabber', 1, true))''')


class TaintTests(unittest.TestCase):
    SECURE = '''local F, E = ForeverFlip, ForeverFlip.Engine
        AuctionHouseFrame = AuctionHouseFrame or {}
        local dirty = {}
        function issecurevariable(owner, key)
            local by = dirty[key or owner]
            if by then return false, by end
            return true
        end
        '''

    def test_a_blocked_action_names_what_we_touched(self):
        run(self.SECURE + '''dirty.displayMode, dirty.UISpecialFrames = 'ForeverFlip', 'Another'
        E.onBlocked('ADDON_ACTION_BLOCKED', 'ForeverFlip', 'PostItem()')
        local doing = F.db.blockedActions[1].doing
        assert(doing:find('tainted AuctionHouseFrame.displayMode', 1, true) and not doing:find('UISpecial'), doing)''')

    def test_dev_mode_traces_each_value_once(self):
        run(self.SECURE + '''F.Log.setDev(true)
        local seen = {}
        local trace = F.Log.trace
        F.Log.trace = function(event, fmt, name) if event == 'taint' then seen[#seen + 1] = name end end
        run(3); assert(#seen == 0)
        dirty.MerchantFrame = 'ForeverFlip'
        run(5); assert(#seen == 1 and seen[1] == 'MerchantFrame')
        F.Log.trace = trace; F.Log.setDev(false)
        dirty.MailFrame = 'ForeverFlip'; run(3); assert(#seen == 1)''')

    def test_a_client_without_the_check_goes_on(self):
        run('''issecurevariable = nil
        ForeverFlip.Engine.onBlocked('ADDON_ACTION_BLOCKED', 'ForeverFlip', 'PostItem()')
        assert(not ForeverFlip.db.blockedActions[1].doing:find('tainted'))''')


class SettingTypeTests(unittest.TestCase):
    def test_a_setting_of_another_type_goes_back_to_its_default(self):
        run('''local D = ForeverFlip.Data
        local db = D.open({ schemaVersion = D.SCHEMA_VERSION, salesModel = D.SALES_MODEL, settings = {
            minProfit = '1500', minROI = {}, spendShare = 0/0, alerts = 'yes', logEcho = 5, settingsUnits = 'percent',
            duration = 2, sniper = true, windowPos = { 'TOP' }, tooltipChart = false } })
        local s = db.settings
        assert(s.minProfit == 1500, 'a number written as text is still the player\\'s number')
        assert(s.minROI == D.DEFAULTS.minROI and s.spendShare == D.DEFAULTS.spendShare and s.alerts == D.DEFAULTS.alerts)
        assert(type(s.logEcho) == 'table' and s.logEcho ~= D.DEFAULTS.logEcho and type(s.settingsUnits) == 'table')
        assert(s.duration == 2 and s.sniper == true and s.windowPos[1] == 'TOP' and s.tooltipChart == false)''')

    def test_a_save_of_a_newer_version_comes_out_of_a_session_unchanged(self):
        run('''local F, D = ForeverFlip, ForeverFlip.Data
        local scope = F.Engine.scope()
        ForeverFlipData = { schemaVersion = D.SCHEMA_VERSION + 1, salesModel = D.SALES_MODEL,
            settings = { duration = { later = true }, laterKey = { a = 1 } }, laterTable = { 1, 2 },
            markets = { [scope] = { history = { ['c:10'] = { hz9 = 'later form', scan = { at = now - 100, low = 50, n = 3 } } },
                hz9 = { 'later chunk' }, laterStats = 7 } }, chars = { X = { laterLedger = { 1 } } } }
        F.db = D.open(ForeverFlipData)
        fire('PLAYER_LOGOUT')
        local db = F.db
        assert(db.schemaVersion == D.SCHEMA_VERSION + 1 and db.settings.duration.later and db.settings.laterKey.a == 1)
        assert(#db.laterTable == 2 and db.chars.X.laterLedger[1] == 1)
        local m = db.markets[scope]
        assert(m.hz9[1] == 'later chunk' and m.laterStats == 7)
        D.openChunks(db); D.openHistories(db)
        assert(D.plainRecord(m.history['c:10']).hz9 == 'later form')''')


if __name__ == '__main__':
    unittest.main()
