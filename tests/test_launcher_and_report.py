"""The bug report, the minimap and compartment buttons, and the
page in the game's Options."""
import unittest

from test_addon import SETUP, run


class LauncherAndReportTests(unittest.TestCase):
    def test_report_is_short_and_names_no_character(self):
        run(SETUP + """local F = ForeverFlip
        UnitName = function() return 'Zyxwen' end
        local me = UnitName('player')
        F.db.errors = { { at = F.Engine.clock(), version = F.version,
            message = me .. ' Interface/AddOns/X: boom in WTF/Account/SECRET#1/x ' .. string.rep('long ', 200) } }
        for i = 1, 60 do F.Log.add('info', 'line ' .. i .. ' ' .. string.rep('y', 200)) end
        local text = F.Report.text()
        assert(#text <= F.Report.MAX, #text)
        assert(text:find('Forever Flip ' .. F.version, 1, true) and text:find('boom', 1, true))
        assert(not text:find('SECRET', 1, true), text)
        assert(not text:find(me, 1, true), text)""")

    def test_options_welcome_and_buttons(self):
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        local added
        Settings = { RegisterCanvasLayoutCategory = function(p, name)
            return { GetID = function() return name end } end,
            RegisterAddOnCategory = function(c) added = c end,
            OpenToCategory = function(id) added.opened = id end }
        Minimap = CreateFrame('Frame')
        Minimap.GetWidth = function() return 140 end
        AddonCompartmentFrame = nil
        UI.enteredWorld()
        assert(added and UI.minimapButton and UI.minimapButton:IsShown())
        UI.optionsFrame:Show()
        if UI.optionsFrame:GetScript('OnShow') then UI.optionsFrame:GetScript('OnShow')(UI.optionsFrame) end
        assert(#UI.optionsFrame.boxes == 5)
        F.db.settings.minimapButton = false
        UI.updateMinimap()
        assert(not UI.minimapButton:IsShown())
        ForeverFlip_OnCompartmentClick('ForeverFlip', 'RightButton')
        assert(added.opened == 'Forever Flip')
        ForeverFlip_OnCompartmentEnter('ForeverFlip', Minimap)
        ForeverFlip_OnCompartmentLeave()""")

    def test_discord_and_github_are_offered_in_the_options_and_on_the_first_settings_page(self):
        # Players asked where to talk, get help and download Sync.
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        local shown = {}
        StaticPopupDialogs = {}
        StaticPopup_Show = function(name, text, _, data) shown = { name = name, text = text, data = data } end
        Settings = { RegisterCanvasLayoutCategory = function(p, name) return { name = name } end,
            RegisterAddOnCategory = function() end }
        UI.registerOptions()
        UI.optionsFrame:GetScript('OnShow')(UI.optionsFrame)
        local p = UI.optionsFrame
        assert(p.discordButton and p.githubButton, 'Options -> AddOns -> Forever Flip has both')
        p.discordButton:Click()
        assert(shown.name == 'FOREVERFLIP_LINK' and shown.data == 'https://discord.gg/4GCQkCXE2S', tostring(shown.data))
        assert(shown.text:find('help', 1, true))
        p.githubButton:Click()
        assert(shown.data:find('github.com/ErorNya/ForeverFlipSync', 1, true) and shown.text:find('Sync', 1, true))
        local box = { SetText = function(self, t) self.text = t end, HighlightText = function() end, SetFocus = function() end }
        StaticPopupDialogs.FOREVERFLIP_LINK.OnShow({ editBox = box }, shown.data)
        assert(box.text == shown.data, 'the link is in the box to copy')
        UI.show('settings:presets')
        assert(UI.discordButton:IsVisible() and UI.githubButton:IsVisible(), 'the first Settings page has both')
        assert(UI.communityNote:GetText():find('Get 7 day prices', 1, true), 'what GitHub brings, over its button')
        assert(UI.common.communityText():find(UI.common.SYNC_COLOR .. 'Forever Flip Sync|r', 1, true), 'Sync in its own colour')

        UI.githubButton:Click()
        assert(shown.data:find('ForeverFlipSync', 1, true))""")



if __name__ == "__main__":
    unittest.main()
