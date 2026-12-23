"""The bug report, the minimap and compartment buttons, and the
page in the game's Options."""
import unittest

from test_addon import SETUP, run


class LauncherAndReportTests(unittest.TestCase):
    def test_the_report_hides_the_surname_too(self):
        run(SETUP + """local F = ForeverFlip
        for _, name in ipairs({ { 'Nysara', 'Riventide' }, { 'Riven', 'Riventide' }, { 'Nysara' } }) do
            UnitName = function() return name[1], name[2] end
            F.db.errors = {}
            F.Engine.report('EU Normal-' .. table.concat(name, ' ') .. ' failed, ' .. (name[2] or name[1]) .. ' again')
            local text = F.Report.text()
            assert(text:find('EU Normal-(me)', 1, true) and text:find('failed, (me) again', 1, true), text)
            for _, part in ipairs({ 'Nysara', 'Riven', 'tide' }) do
                assert(not text:find(part, 1, true), part .. ' is in the report: ' .. text)
            end
            for i = #F.Log.history, 1, -1 do F.Log.history[i] = nil end
        end""")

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
        assert(UI.launcher:IsShown() and not added.opened, 'the launcher, which leads to the Settings')
        ForeverFlip_OnCompartmentClick('ForeverFlip', 'RightButton')
        assert(not UI.launcher:IsShown(), 'a second click closes it')
        ForeverFlip_OnCompartmentEnter('ForeverFlip', Minimap)
        ForeverFlip_OnCompartmentLeave()""")

    def test_discord_and_github_are_offered_in_the_options_and_data_settings_page(self):
        # Players asked where to talk, get help and download Sync.
        run(SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
        local shown = {}
        local function asked()
            local w = UI.confirmFrame
            shown = { name = w:IsShown() and w.which, text = w.note:GetText(), data = w.link:GetText() }
        end
        Settings = { RegisterCanvasLayoutCategory = function(p, name) return { name = name } end,
            RegisterAddOnCategory = function() end }
        UI.registerOptions()
        UI.optionsFrame:GetScript('OnShow')(UI.optionsFrame)
        local p = UI.optionsFrame
        assert(p.discordButton and p.githubButton, 'Options -> AddOns -> Forever Flip has both')
        p.discordButton:Click(); asked()
        assert(shown.name == 'FOREVERFLIP_LINK' and shown.data == 'https://discord.gg/4GCQkCXE2S', tostring(shown.data))
        assert(shown.text:find('help', 1, true))
        p.githubButton:Click(); asked()
        local release = 'https://github.com/ErorNya/ForeverFlip/releases/latest'
        assert(shown.data == release and shown.text:find('Sync', 1, true), shown.data)
        -- What is typed over the link by mistake does not stay.
        UI.confirmFrame.link:SetText('x')
        UI.confirmFrame.link.scripts.OnTextChanged(UI.confirmFrame.link, true)
        assert(UI.confirmFrame.link:GetText() == shown.data, 'the link stays in the box to copy')
        UI.show('settings:data')
        assert(UI.discordButton:IsVisible() and UI.githubButton:IsVisible(), 'the Data page has both')
        assert(UI.communityNote:GetText():find('seven days of prices', 1, true), 'what GitHub brings, over its button')
        assert(UI.common.communityText():find(UI.common.SYNC_COLOR .. 'Forever Flip Sync|r', 1, true), 'Sync in its own colour')

        UI.githubButton:Click(); asked()
        assert(shown.data == release, shown.data)""")



if __name__ == "__main__":
    unittest.main()
