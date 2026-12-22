"""The short in-game guide: /ff guide and the Guide buttons open it, in English and Ukrainian."""

import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean

OPEN = r'''
local F, UI = ForeverFlip, ForeverFlip.UI
local shown
local show = UI.showText
UI.showText = function(title, value, ...) shown = { title = title, value = value }; return show(title, value, ...) end
'''


class GuideTests(unittest.TestCase):
    def test_slash_command_opens_every_section(self):
        run(SETUP + OPEN + r'''
        SlashCmdList.FOREVERFLIP('guide')
        assert(shown and shown.title == 'guide', 'the guide window')
        assert(UI.exportFrame:IsShown() and UI.exportFrame.box:GetText():find(UI.GUIDE[1][1], 1, true))
        for _, section in ipairs(UI.GUIDE) do
            assert(shown.value:find(section[1], 1, true), section[1])
        end
        assert(shown.value:find('Sure: the chance', 1, true))
        shown = nil
        SlashCmdList.FOREVERFLIP('help')
        assert(shown, '/ff help opens it too')''')

    def test_the_settings_have_a_guide_button(self):
        run(SETUP + OPEN + r'''
        UI.ensurePage('settings')
        UI.show('settings:data')
        assert(UI.guideButton and UI.guideButton:IsVisible())
        UI.guideButton:Click()
        assert(shown and shown.title == 'guide')''')

    def test_every_paragraph_is_translated(self):
        run(SETUP + r'''
        local F, UI = ForeverFlip, ForeverFlip.UI
        F.Locale.apply('uk')
        for _, section in ipairs(UI.GUIDE) do
            assert(F.Locale.text(section[1]) ~= section[1], section[1])
            for _, p in ipairs(section[2]) do
                assert(F.Locale.text(p) ~= p, p)
            end
        end
        assert(UI.guideText():find('Перші кроки', 1, true))''')

    def test_classic_opens_it(self):
        lua = classic()
        lua.execute(OPEN + r'''
        SlashCmdList.FOREVERFLIP('guide')
        assert(shown and shown.value:find('Review only', 1, true))''')
        clean(lua)


if __name__ == "__main__":
    unittest.main()
