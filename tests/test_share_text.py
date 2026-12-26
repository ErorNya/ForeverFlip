"""A scan as text: what the game's edit box does to it, a paste of two megabytes, and an import by slices."""

import unittest

from test_addon import run, runtime
from test_classic_ui import classic
from test_share import SHARE
from test_share_channel import SHARE as MANY
from test_share_packed import LARGE, client

# What Ctrl+C takes from the game's edit box: "||" is one "|", and a code of the game's is not copied.
BOX = '''
local UI = F.UI
local function copied(box)
    return (box:GetText():gsub('||', '\\1'):gsub('|[tTrhHaAnN]', ''):gsub('\\1', '|'))
end
-- Ctrl+V: a letter at a time in one frame. The box takes none, or keeps the text when it has room.
local function paste(box, text)
    local letter = box:GetScript('OnChar')
    if not letter then box:SetText(text) return end
    for i = 1, #text do letter(box, text:sub(i, i)) end
    while box:GetScript('OnUpdate') do box:GetScript('OnUpdate')(box) end
end
local function history(key) return F.Data.market(F.db, F.Engine.scope()).history[key] end
local function text(count, at)
    local items = {}
    for i = 1, count do items[i] = { key = 'c:' .. (50000 + i), m = 31000, min = 30000, n = 3 } end
    return Sh.encode({ scope = 'Realm-Alliance', at = at or now + 600, items = items })
end
'''
GAME = SHARE + BOX
# December 2026: the time of a scan starts with a "t" in base 36, as in the player's report.
WINTER = 'now = 1798166969\n'


class ScanTextTests(unittest.TestCase):
    def test_the_copied_text_keeps_the_time_of_the_scan(self):
        run(WINTER + GAME + '''
        local plain = Sh.encode(Sh.snapshot())
        assert(plain:find('Alliance|t', 1, true), plain:sub(1, 40))
        UI.exportScan()
        assert(copied(UI.exportFrame.box) == plain, copied(UI.exportFrame.box):sub(1, 40))
        ''')

    def test_a_text_that_lost_it_in_an_older_release_is_still_read(self):
        run(WINTER + GAME + '''
        local broken, cut = text(1):gsub('|t', '', 1)
        assert(cut == 1 and Sh.decode(broken) == nil)
        assert(Sh.import(broken)); run(1)
        assert(history('c:50001').shared.m == 31000)
        local _, why = Sh.import(text(1):gsub('Alliance', 'Nowhere'):gsub('|t', '', 1))
        assert(why == 'share_invalid', tostring(why))
        ''')

    def test_a_large_house_is_copied_packed_and_read_back(self):
        client().execute((LARGE + BOX + '''
        UI.exportScan()
        run(1)
        local shown = copied(UI.exportFrame.box)
        assert(shown:sub(1, 4) == 'FF4|' and #shown < #plain / 2, shown:sub(1, 20))
        F.Scan.last, F.db.sharedSeen = nil, {}
        assert(Sh.import((shown:gsub('|', '||'))))
        run(5)
        assert(Sh.received[1].items > 400, Sh.received[1].items)
        ''').encode())

    def test_a_large_paste_never_enters_the_box(self):
        for name, lua in (("modern", runtime()), ("classic", classic())):
            with self.subTest(name):
                lua.execute(GAME + '''
                UI.importScan()
                local w, scan = UI.exportFrame, text(500)
                paste(w.box, scan)
                assert(#scan > 9000 and w.pasted == scan and w.box:GetText() == '')
                local line = UI.classic and w.title or w.status
                assert(line:GetText():find('characters pasted', 1, true), line:GetText())
                paste(w.box, 'x') -- a key pressed by mistake
                assert(w.pasted == scan)
                w.import:Click()
                assert(not w:IsShown())
                w:GetScript('OnHide')(w)
                assert(not w.pasted, 'two megabytes are not kept')
                run(5)
                assert(history('c:50500').shared.m == 31000)
                ''')

    def test_the_other_boxes_still_take_text(self):
        run(GAME + '''
        UI.importScan()
        UI.importShopping()
        local w = UI.exportFrame
        assert(not w.box:GetScript('OnChar') and not w.pasted)
        paste(w.box, 'Linen Cloth | 20 | 200')
        assert(w.box:GetText() == 'Linen Cloth | 20 | 200')
        ''')

    def test_the_items_are_read_over_frames_and_a_message_says_when(self):
        run(GAME + '''
        local t = 0
        debugprofilestop = function() t = t + 0.05 return t end
        F.Engine.message = nil
        assert(Sh.import(text(3000)))
        assert(not history('c:50001') and Sh.received[1] == nil, 'nothing is read in the click')
        local frames = 0
        while not Sh.received[1] and frames < 5000 do frames = frames + 1 run(0.05) end
        assert(frames > 5 and frames < 5000, frames)
        assert(Sh.received[1].items == 3000 and F.Engine.message == 'share_received', F.Engine.message)
        ''')

    def test_what_is_wrong_with_the_text_is_said_at_once(self):
        run(GAME + '''
        local function why(value) return select(2, Sh.import(value)) end
        assert(why('hello') == 'share_invalid')
        assert(why(text(1, now - 8 * 86400)) == 'old')
        assert(why((text(1):gsub('Realm', 'Other'))) == 'other_realm')
        local scan = text(1)
        assert(Sh.import(scan) and why(scan) == 'duplicate')
        UI.importScan()
        paste(UI.exportFrame.box, 'not a scan at all')
        UI.exportFrame.import:Click()
        assert(UI.exportFrame:IsShown() and F.Engine.message == 'share_invalid')
        ''')

    def test_a_logout_before_the_end_lets_the_scan_be_pasted_again(self):
        run(GAME + '''
        local first, second = text(3000), text(1, now - 300)
        assert(Sh.import(first) and Sh.import(second))
        run(0.05)
        assert(Sh.working and Sh.stepDue(now))
        Sh.dropUnread()
        assert(F.db.sharedSeen['Realm-Alliance@' .. Sh.dec(first:match('|(%w+)|'))] == nil)
        assert(F.db.sharedSeen['Realm-Alliance@' .. Sh.dec(second:match('|(%w+)|'))] == nil)
        run(60)
        Sh.hold('Realm-Alliance', now)
        Sh.dropUnread()
        assert(F.db.sharedSeen['Realm-Alliance@' .. now], 'a scan read to the end stays known')
        ''')

    def test_a_scan_still_being_written_opens_when_it_is_ready(self):
        run(MANY + BOX + '''
        addHistory(3000, 7); fullScan()
        local t = 0
        debugprofilestop = function() t = t + 0.05 return t end
        UI.exportScan()
        assert(F.Engine.message == 'share_writing' and not UI.exportFrame)
        local frames = 0
        while not UI.exportFrame and frames < 5000 do frames = frames + 1 run(0.05) end
        assert(frames < 5000 and copied(UI.exportFrame.box) == Sh.encode(Sh.snapshot()))
        assert(not Sh.built and not Sh.building)
        UI.exportFrame:GetScript('OnHide')(UI.exportFrame)
        assert(UI.exportFrame.box:GetText() == '')
        F.Data.market(F.db, F.Engine.scope()).history, F.Engine.message = {}, nil
        UI.exportScan(); run(1)
        assert(F.Engine.message == 'no_scan', 'a scan without items is said too')
        F.Scan.last, F.Engine.message = nil, nil
        UI.exportScan()
        assert(F.Engine.message == 'no_scan')
        ''')


if __name__ == "__main__":
    unittest.main()
