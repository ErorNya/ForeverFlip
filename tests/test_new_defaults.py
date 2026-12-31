"""The settings a new profile starts with, and how the setup window brings an older profile to them."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic
from test_new_profile_preset import load

# Settings as the maintainer wants them after the setup, page by page.
WANTED = """
local function wanted(F)
    local s, Log = F.db.settings, F.Log
    for key, value in pairs({
        sniper = false, sniperNoGear = false, learnBrowsing = true, backgroundSearch = true,
        autoVerify = false, shareReceive = false, shareAuto = false, shareChannel = true,
        tellAuctions = true, alerts = true, alertSound = true, alertFlash = true, alertPosition = 'BOTTOM',
        alertDuration = 4, alertRepeatMinutes = 10, soundSold = true, soundOutbid = true, logSound = true,
        soundUndercut = true, soundExpired = true,
        openSimple = true, startTab = 'codex', tooltipPrices = true, tooltipShift = false,
    }) do
        assert(s[key] == value, key .. ' ' .. tostring(s[key]))
    end
    for _, key in ipairs({ 'Selling', 'Recommendation', 'Demand', 'Chart', 'Heading', 'Times', 'References',
        'Warnings', 'Stock', 'Levelling' }) do
        assert(s['tooltip' .. key] ~= false, key)
    end
    assert(s.openPage == nil and Log.echoes('error'))
    assert(not Log.echoes('deal') and not Log.echoes('trade') and not Log.echoes('scan'))
    assert(not Log.tracing() and not Log.dev())
end
"""

# Every one of them the other way round, in a profile from before they came.
OLD = SETUP + WANTED + """local F, UI = ForeverFlip, ForeverFlip.UI
local D, s = F.Data, F.db.settings
local function turn()
    s = F.db.settings
    for _, entry in ipairs(D.START) do
        local key, value = entry[1], entry[2]
        if type(value) == 'boolean' then
            D.setStart(s, key, not value)
        end
    end
    s.trace, s.dev = nil, true
    s.alertPosition, s.alertDuration, s.alertRepeatMinutes = 'LEFT', 9, 25
    s.startTab, s.openPage, s.tooltipPrices, s.tooltipShift = 'buy', 'shop', true, true
    F.db.startSet = nil
end
local function update()
    F.db.seenVersion = '3.4.0'
    UI.showWelcome('update')
    return UI.welcomeFrame
end
-- The settings the list names, by the words on its lines.
local function listed(w)
    local out, count = {}, 0
    for _, line in ipairs(w.changeLines) do
        if line.after:IsShown() then
            out[line.name:GetText()] = line.now:GetText() .. '>' .. line.after:GetText()
            count = count + 1
        end
    end
    return out, count
end
"""


class NewProfileTests(unittest.TestCase):
    def test_a_new_profile_has_them_and_is_not_asked(self):
        load('ForeverFlipData=nil').execute(WANTED + """wanted(ForeverFlip)
        assert(ForeverFlip.db.startSet == ForeverFlip.Data.START_SET)""")

    def test_the_trace_report_says_it_is_off(self):
        load('ForeverFlipData=nil').execute("""local Log = ForeverFlip.Log
        assert(Log.traceCommand('')[1]:find('/ff trace on', 1, true), Log.traceCommand('')[1])
        Log.traceCommand('on')
        assert(not (Log.traceCommand('100')[1] or ''):find('/ff trace on', 1, true))""")

    def test_an_update_alone_changes_nothing(self):
        load("""ForeverFlipData={introSeen=true, settings={sniper=true, shareReceive=true,
            shareChannel=false, tooltipShift=true, logEcho={error=true, deal=true}}}""").execute("""
        local F = ForeverFlip
        local s = F.db.settings
        assert(s.sniper and s.shareReceive and not s.shareChannel and s.tooltipShift)
        assert(F.Log.echoes('deal') and F.Log.tracing() and s.openSimple == nil)
        assert(F.db.startSet == nil, 'still to be asked')""")

    def test_deleting_the_data_keeps_the_answer_and_a_reset_of_settings_is_one(self):
        run(SETUP + WANTED + """local F = ForeverFlip
        F.db.startSet, F.db.settings.sniper = nil, true
        assert(F.Data.reset(F.db).startSet == nil and F.Data.reset(F.db).settings.sniper)
        F.UI.resetSettings()
        assert(F.db.startSet == F.Data.START_SET)
        wanted(F)""")


class SetupTests(unittest.TestCase):
    def test_the_setup_lists_every_change_before_it_makes_one(self):
        run(OLD + """turn()
        local before = F.Util.copy(s)
        local joined
        F.Share.join = function() joined = true end
        local w = update()
        assert(w.changeNote:IsShown() and w.changeButton:IsVisible())
        assert(w.changeNote.line:GetText() == 'New default settings: ' .. #D.START .. ' of yours will change',
            w.changeNote.line:GetText())
        w.go(5)
        w.nextButton:Click()
        assert(w:IsShown() and w.changes:IsShown() and not w.pages[5]:IsShown(), 'the list comes first')
        local out, count = listed(w)
        assert(count == #D.START, count)
        assert(out['Sniper between scans'] == 'On>Off' and out['Join the realm channel'] == 'Off>On')
        assert(out['Start in'] == 'Expert>Simple' and out['Start page'] == 'Shopping list>Last')
        assert(out['Expert starting tab'] == 'Buy>Forever Flip' and out.Position == 'Left side>Bottom')
        assert(out['Banner duration'] == '9 s>4 s', out['Banner duration'])
        assert(out['Repeat after'] == '25 min>10 min', out['Repeat after'])
        assert(out['Chat channels • Deals'] == 'On>Off' and out['Forever Flip lines'] == 'Only with Shift>Always')
        assert(out['DEV mode'] == 'On>Off')
        for key, value in pairs(before) do
            assert(type(value) == 'table' or s[key] == value, 'nothing applied yet: ' .. key)
        end
        w.back:Click()
        assert(w.pages[5]:IsShown() and not w.changes:IsShown() and w.step == 5, 'Back closes the list')
        w.nextButton:Click()
        assert(not w:IsShown() and joined, 'told once, applied on the next click')
        wanted(F)
        assert(F.db.startSet == D.START_SET and UI.simpleMode())""")

    def test_a_list_opened_on_the_first_step_is_enough(self):
        run(OLD + """s.sniper, F.db.startSet = true, nil
        s.openSimple, s.shareReceive, s.trace = true, false, false
        local w = update()
        assert(w.changeNote.line:GetText():find(': 1 of yours', 1, true), w.changeNote.line:GetText())
        w.changeButton:Click()
        local out, count = listed(w)
        assert(w.changes:IsShown() and not w.pages[1]:IsShown() and count == 1)
        assert(out['Sniper between scans'] == 'On>Off')
        assert(w.changeLines[1].name:GetText():lower() == 'scanning', 'under the page of Settings that has it')
        w.changes.back:Click()
        assert(w.pages[1]:IsShown())
        w.go(5)
        w.nextButton:Click()
        assert(not w:IsShown() and not s.sniper)""")

    def test_what_the_player_puts_back_in_the_setup_stays(self):
        run(OLD + """s.sniper, s.learnBrowsing, F.db.startSet = true, false, nil
        s.openSimple, s.shareReceive, s.trace = true, false, false
        local w = update()
        w.go(4)
        assert(not w.switches.sniper:GetChecked() and w.switches.learnBrowsing:GetChecked())
        for _, key in ipairs({ 'sniper', 'learnBrowsing' }) do
            w.switches[key]:SetChecked(key == 'sniper')
            w.switches[key]:Click()
        end
        w.go(1)
        assert(not w.changeNote:IsShown(), 'nothing of theirs changes any more')
        w.go(5)
        w.nextButton:Click()
        assert(not w:IsShown() and s.sniper and not s.learnBrowsing)""")

    def test_keep_settings_keeps_them_and_is_the_answer(self):
        run(OLD + """turn()
        local before = F.Util.copy(s)
        local w = update()
        w.skip:Click()
        for key, value in pairs(before) do
            assert(type(value) == 'table' or s[key] == value, key)
        end
        assert(F.db.startSet == D.START_SET)
        w = update()
        assert(not w.changeNote:IsShown() and w.draft.sniper, 'the next update does not ask again')
        w.go(5)
        w.nextButton:Click()
        assert(not w:IsShown() and s.sniper)""")

    def test_closing_the_window_or_cancel_leaves_the_question_open(self):
        run(OLD + """s.sniper, F.db.startSet = true, nil
        update().close:Click()
        assert(s.sniper and F.db.startSet == nil)
        UI.showWelcome()
        local w = UI.welcomeFrame
        assert(w.mode == 'manual' and w.changeNote:IsShown(), 'Open setup in Settings asks as well')
        w.skip:Click()
        assert(s.sniper and F.db.startSet == nil)""")

    def test_a_player_who_has_them_already_sees_no_list(self):
        run(OLD + """F.db.startSet = nil
        D.start(s)
        local w = update()
        assert(not w.changeNote:IsShown())
        w.go(5)
        w.nextButton:Click()
        assert(not w:IsShown() and F.db.startSet == D.START_SET)
        wanted(F)""")

    def test_the_open_tooltips_page_follows(self):
        run(OLD + """turn()
        UI.show('settings:tooltips')
        assert(not UI.tooltipSwitches.tooltipDemand:GetChecked())
        local w = update()
        w.showChanges(true)
        w.finish()
        assert(UI.tooltipSwitches.tooltipDemand:GetChecked() and s.tooltipDemand)""")

    def test_the_list_speaks_the_language_picked_in_the_window(self):
        run(OLD + """turn()
        local w = update()
        w.changeButton:Click()
        w.languageChoice.buttons[2]:Click()
        w = UI.welcomeFrame
        assert(w.changes:IsShown() and not w.pages[1]:IsShown())
        local out, count = listed(w)
        assert(count == #D.START and out[F.Locale.uk['Sniper between scans']] == 'Увімк.>Вимк.')
        for name in pairs(out) do
            assert(name:find('[\\208\\209]'), 'without Ukrainian: ' .. name)
        end""")

    def test_the_longest_list_fits_two_columns(self):
        run(OLD + """turn()
        local w = update()
        local deepest, columns = 0, {}
        w.showChanges(true)
        for _, line in ipairs(w.changeLines) do
            local set = line.name.SetPoint
            line.name.SetPoint = function(self, point, rel, to, x, y)
                if point == 'LEFT' then deepest, columns[x] = math.min(deepest, y), (columns[x] or 0) + 1 end
                return set(self, point, rel, to, x, y)
            end
        end
        w.showChanges(true)
        local widths = {}
        for _, n in pairs(columns) do widths[#widths + 1] = n end
        assert(#widths == 2 and math.abs(widths[1] - widths[2]) <= 2, widths[1] .. ' ' .. tostring(widths[2]))
        assert(deepest > -410, 'the page is 417.9 high: ' .. deepest)""")


class ClassicTests(unittest.TestCase):
    def test_the_mode_picked_in_the_classic_welcome_is_where_it_opens_next(self):
        lua = classic(welcome=True)
        lua.execute("""F.db.settings.openSimple = true
        UI.welcomeFrame.expertChoice:Click()
        assert(F.db.settings.openSimple == false and UI.startsExpert())""")


if __name__ == "__main__":
    unittest.main()
