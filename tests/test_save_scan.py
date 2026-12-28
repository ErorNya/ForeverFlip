"""Settings, Scanning: the button that sends the last full scan to the community through Forever Flip Sync."""

import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean

READY = '''local F, UI, R = ForeverFlip, ForeverFlip.UI, ForeverFlip.Raw
local reloads = 0
ReloadUI = function() reloads = reloads + 1 end
local function scanned()
    fullScan()
    while F.Scan.packing() do F.Scan.step() end
end
local function send()
    UI.show('settings:scan')
    UI.refreshShare()
    return UI.shareCommunity
end
'''


class SendScanTests(unittest.TestCase):
    def test_a_scan_stays_out_of_the_saved_file_until_it_is_sent(self):
        run(SETUP + READY + '''assert(not send():IsEnabled() and UI.common.form.communityState() == 'Make a full scan first')
        scanned()
        assert(R.fresh and #R.saved() == 0 and not R.unsaved)
        fire('PLAYER_LOGOUT')
        assert(#R.saved() == 0, 'a logout saves nothing the player did not send')
        assert(send():IsEnabled())''')

    def test_the_click_asks_first_and_the_answer_saves_and_reloads(self):
        run(SETUP + READY + '''scanned()
        local scan = R.fresh
        send():Click()
        local ask = UI.confirmFrame
        assert(ask:IsShown() and reloads == 0 and R.fresh == scan, 'nothing before the answer')
        ask.cancel:Click()
        assert(not ask:IsShown() and reloads == 0 and R.fresh == scan and #R.saved() == 0)
        send():Click()
        ask.accept:Click()
        assert(reloads == 1 and R.saved()[1] == scan and #R.saved() == 1)
        assert(ForeverFlipRaw.format == R.FORMAT and not R.fresh)
        UI.common.sendScan()
        ask.accept:Click()
        assert(reloads == 2 and #R.saved() == 1, 'the same scan once, after a reload that did not come')''')

    def test_running_work_keeps_the_interface(self):
        run(SETUP + READY + '''scanned()
        F.Mail.job = {}
        UI.common.sendScan()
        assert(reloads == 0 and F.Engine.message == 'reload_busy' and not UI.confirmFrame:IsShown())
        F.Mail.job = nil
        UI.common.sendScan()
        F.Mail.job = {} -- it began while the question was open
        UI.confirmFrame.accept:Click()
        assert(reloads == 0 and R.fresh and #R.saved() == 0)
        F.Mail.job = nil''')

    def test_a_newer_scan_takes_the_place_of_one_not_sent(self):
        run(SETUP + READY + '''scanned()
        local first = R.fresh
        now = now + 3600
        scanned()
        assert(R.fresh ~= first and R.fresh.at > first.at)
        R.send()
        assert(#R.saved() == 1)
        for i = 1, R.KEEP + 1 do
            now = now + 3600
            scanned()
            R.send()
        end
        assert(#R.saved() == R.KEEP and R.saved()[1].at > R.saved()[2].at)
        ForeverFlipShared = { generated = now, uploaded = { [R.saved()[2].scope .. '@' .. R.saved()[2].at] = true } }
        now = now + 3600
        scanned()
        R.send()
        assert(#R.saved() == R.KEEP and R.saved()[2].at > R.saved()[3].at)''')

    def test_the_classic_page_has_the_button(self):
        lua = classic()
        lua.execute(SETUP + READY + '''assert(not send():IsEnabled())
        scanned()
        assert(send():IsEnabled())
        send():Click()
        assert(reloads == 0 and R.fresh)''')
        clean(lua)


if __name__ == '__main__':
    unittest.main()
