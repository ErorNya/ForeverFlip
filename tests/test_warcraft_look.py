"""Settings -> Interface -> Warcraft: the Modern window in the game's stone, bronze and gold, with its fonts."""

import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean


class WarcraftLookTests(unittest.TestCase):
    def test_the_look_swaps_the_neutrals_the_accent_and_the_fonts(self):
        run(SETUP + r'''
        local F, UI = ForeverFlip, ForeverFlip.UI
        local T, C = UI.theme, UI.theme.rgb
        local panel, gold = { C.panel[1], C.panel[2], C.panel[3] }, { C.gold[1], C.gold[2], C.gold[3] }
        -- The mock has no font objects: a minimal one records the file it is given.
        function CreateFont(name)
            local f = {}
            function f:CopyFontObject() end
            function f:GetFont() return self.file, 12, '' end
            function f:SetFont(file) self.file = file end
            function f:SetTextColor() end
            function f:SetShadowOffset() end
            _G[name] = f
            return f
        end
        GameFontHighlight = GameFontHighlight or CreateFont('GameFontHighlight')
        local function file(key)
            local f = T.text(key, 12)
            return (f:GetFont())
        end
        assert(file('ForeverFlipLookProbe'):find('Codex', 1, true), 'Inter by default')
        F.db.settings.look = 'warcraft'
        T.applyPreferences()
        assert(T.warcraft and T.customAccent)
        assert(C.panel[1] > C.panel[3], 'warm stone, not grey')
        assert(math.abs(C.gold[1] - 1) < 0.01 and C.gold[3] < 0.1, 'the game\'s heading gold')
        assert(T.code.white ~= '|cffeeeeee')
        local used = file('ForeverFlipLookProbe')
        assert(tostring(used):find('FRIZQT', 1, true), tostring(used))
        F.db.settings.look = nil
        T.applyPreferences()
        assert(not T.warcraft)
        for j = 1, 3 do
            assert(math.abs(C.panel[j] - panel[j]) < 1e-9 and math.abs(C.gold[j] - gold[j]) < 1e-9, 'back as it was')
        end
        assert(file('ForeverFlipLookProbe'):find('Codex', 1, true))''')

    def test_three_interface_buttons_and_a_reload_prompt(self):
        run(SETUP + r'''
        local F, UI = ForeverFlip, ForeverFlip.UI
        local asked = 0
        UI.common.askReload = function() asked = asked + 1 end
        UI.ensurePage('settings')
        UI.show('settings:display')
        assert(UI.modernButton and UI.warcraftButton and UI.classicButton)
        assert(not UI.modernButton:IsEnabled() and UI.warcraftButton:IsEnabled())
        UI.warcraftButton:Click()
        assert(F.db.settings.look == 'warcraft' and not F.db.settings.classicUI and asked == 1)
        assert(not UI.warcraftButton:IsEnabled() and UI.modernButton:IsEnabled())
        UI.modernButton:Click()
        assert(F.db.settings.look == nil and asked == 1, 'back to what was loaded: no reload')
        UI.classicButton:Click()
        assert(F.db.settings.classicUI == true and asked == 2)''')

    def test_a_reset_keeps_the_look(self):
        run(SETUP + r'''
        assert(ForeverFlip.Data.KEPT_SETTINGS.look)''')

    def test_classic_settings_show_the_three_choices(self):
        lua = classic()
        lua.execute(r'''
        UI.show('settings')
        assert(UI.warcraftButton, 'the Warcraft choice in Classic')''')
        clean(lua)


if __name__ == "__main__":
    unittest.main()
