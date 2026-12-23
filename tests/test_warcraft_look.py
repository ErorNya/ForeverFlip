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
        for _, name in ipairs({ 'GameFontHighlight', 'GameFontHighlightSmall', 'GameFontHighlightLarge' }) do
            _G[name] = _G[name] or CreateFont(name)
        end
        local function file(key)
            local f = T.text(key, 12)
            return (f:GetFont())
        end
        assert(file('ForeverFlipLookProbe'):find('Codex', 1, true), 'Inter by default')
        F.db.settings.look = 'warcraft'
        T.applyPreferences()
        assert(T.warcraft and T.customAccent)
        assert(T.expert.menuStep == 27, 'the menu steps like the Buy tab categories')
        assert(C.panel[1] > C.panel[3], 'warm stone, not grey')
        assert(math.abs(C.gold[1] - 1) < 0.01 and C.gold[3] < 0.1, 'the game\'s heading gold')
        assert(T.code.white ~= '|cffeeeeee')
        local used = file('ForeverFlipLookProbe')
        assert(tostring(used):find('FRIZQT', 1, true), tostring(used))
        -- That file has no Ukrainian letters: they came out as empty squares.
        F.Locale.current = 'uk'
        T.applyPreferences()
        for _, set in ipairs({ 'text', 'strong', 'mono', 'tracked', 'heading', 'caption', 'figure', 'face' }) do
            local name = (T[set]('ForeverFlipLookProbe' .. set, 12, C.white):GetFont())
            assert(name:find('ForeverFlip\\Media\\Codex', 1, true), set .. ': ' .. tostring(name))
        end
        assert(T.warcraft and T.minus() == '−')
        F.Locale.current = 'en'
        T.applyPreferences()
        assert(file('ForeverFlipLookProbe'):find('FRIZQT', 1, true) and T.minus() == '-')
        assert(file('ForeverFlipOwnPlain105'):find('Codex', 1, true), 'a language is named in letters that have it')
        F.db.settings.look = nil
        T.applyPreferences()
        assert(not T.warcraft and T.expert.menuStep > 34, 'Modern keeps its step')
        for j = 1, 3 do
            assert(math.abs(C.panel[j] - panel[j]) < 1e-9 and math.abs(C.gold[j] - gold[j]) < 1e-9, 'back as it was')
        end
        assert(file('ForeverFlipLookProbe'):find('Codex', 1, true))''')

    def test_the_selector_offers_three_looks_and_asks_for_a_reload(self):
        run(SETUP + r'''
        local F, UI = ForeverFlip, ForeverFlip.UI
        local asked = 0
        UI.common.askReload = function() asked = asked + 1 end
        UI.ensurePage('settings')
        UI.show('settings:display')
        assert(UI.modernButton and UI.warcraftButton and UI.classicButton:GetText() == 'Classic 3.5')
        assert(rawget(UI.modernButton, 'ffVariant') and UI.modernButton.ffVariant ~= UI.warcraftButton.ffVariant)
        local on = UI.modernButton.ffVariant
        UI.warcraftButton:Click()
        assert(F.db.settings.look == 'warcraft' and not F.db.settings.classicUI and asked == 1)
        assert(UI.warcraftButton.ffVariant == on and UI.modernButton.ffVariant ~= on)
        UI.modernButton:Click()
        assert(F.db.settings.look == nil and asked == 1, 'back to what was loaded: no reload')
        UI.classicButton:Click()
        assert(F.db.settings.classicUI == true and UI.classicButton.ffVariant == on and asked == 2)
        UI.modernButton:Click()
        assert(F.db.settings.classicUI == nil and asked == 2)''')

    def test_a_chosen_card_of_the_setup_window_is_filled_whole(self):
        # The category art of the chips has one height: over a card it was a bar across the words.
        run(SETUP + r'''
        local F, UI = ForeverFlip, ForeverFlip.UI
        F.db.settings.look = 'warcraft'
        local T = UI.theme
        T.applyPreferences()
        local owner = CreateFrame('Frame', nil, UIParent)
        local card, chip = T.box(owner, 'BACKGROUND', 0, 'card-on'), T.box(owner, 'BACKGROUND', 0, 'chip-on')
        assert(card.wcGroup == 'card' and chip.wcGroup == 'sub')
        local dress = card.wc.card
        assert(#dress > 5 and dress[1]:IsShown())
        dress.tone({ 1, 0, 0 }, { 0, 1, 0 })
        card:set('panel')
        assert(card.wcGroup == 'inset' and not dress[1]:IsShown())''')

    def test_the_setup_window_offers_the_same_three_looks(self):
        run(SETUP + r'''
        local F, UI = ForeverFlip, ForeverFlip.UI
        local asked = 0
        UI.common.askReload = function() asked = asked + 1 end
        UI.showWelcome()
        local w = UI.welcomeFrame
        assert(w.modernChoice and w.warcraftChoice and w.classicChoice)
        local function done() w.go(5); w.nextButton:Click(); assert(not w:IsShown()) end
        w.warcraftChoice:Click()
        assert(F.db.settings.look == nil, 'the look waits for the last step')
        done()
        assert(F.db.settings.look == 'warcraft' and asked == 1)
        UI.showWelcome()
        done()
        assert(F.db.settings.look == 'warcraft' and asked == 1, 'nothing chosen: nothing asked')
        UI.showWelcome()
        w.modernChoice:Click()
        done()
        assert(F.db.settings.look == nil and asked == 1, 'back to what was loaded')
        UI.showWelcome()
        w.classicChoice:Click()
        w.go(5)
        local said = false
        for _, t in ipairs(widgets) do
            said = said or t:IsVisible() and t:GetText() == 'Classic 3.5 · Expert'
        end
        assert(said, 'the review names it')
        assert(F.db.settings.classicUI == nil, 'the last step applies it')
        done()
        assert(F.db.settings.classicUI == true and asked == 2)''')

    def test_a_reset_keeps_the_look(self):
        run(SETUP + r'''
        assert(ForeverFlip.Data.KEPT_SETTINGS.look)''')

    def test_classic_settings_show_the_three_choices(self):
        lua = classic()
        lua.execute(r'''
        local asked = 0
        UI.common.askReload = function() asked = asked + 1 end
        UI.show('settings')
        assert(UI.classic and F.db.settings.classicUI == true)
        assert(UI.modernButton:IsEnabled() and UI.warcraftButton:IsEnabled() and not UI.classicButton:IsEnabled())
        UI.warcraftButton:Click()
        assert(F.db.settings.classicUI == nil and F.db.settings.look == 'warcraft' and asked == 1)
        assert(not UI.warcraftButton:IsEnabled() and UI.classicButton:IsEnabled())
        UI.classicButton:Click()
        assert(F.db.settings.classicUI == true and F.db.settings.look == 'warcraft' and asked == 1)''')
        clean(lua)

    def test_the_look_dresses_window_buttons_panels_and_menu_in_the_game_art(self):
        run(SETUP + r"""
        local F, UI = ForeverFlip, ForeverFlip.UI
        local T = UI.theme
        F.db.settings.look = 'warcraft'
        T.applyPreferences()
        local owner = CreateFrame('Frame')
        local function shown(box, group)
            local any = false
            for _, t in ipairs(box.wc[group] or {}) do
                any = any or t:IsShown()
            end
            return any
        end
        local win = T.box(owner, 'BACKGROUND', -8, 'window')
        assert(win.wcKind == 'frame' and shown(win, 'frame') and not win.m:IsShown(), 'rock and metal')
        local button = T.box(owner, 'BACKGROUND', -6, 'btn-blue')
        assert(button.wcKind == 'red' and shown(button, 'button'))
        button:set('btn-off')
        assert(button.wcKind == 'off' and shown(button, 'button'))
        local panel = T.box(owner, 'BACKGROUND', -7, 'panel')
        assert(panel.wcKind == 'inset' and shown(panel, 'inset') and not panel.ring:IsShown())
        local field = T.box(owner, 'BACKGROUND', -7, 'field')
        assert(field.wcKind == nil and field.m:IsShown(), 'fields keep their own shape')
        local row = CreateFrame('Button')
        row.selected, row.highlight = row:CreateTexture(), row:CreateTexture()
        row.label = row:CreateFontString()
        T.nav(row)
        assert(row.ffWcNav and row.ffWcNav.normal:GetAtlas() == 'auctionhouse-nav-button')
        row.selected:Show()
        assert(row.ffWcNav.lit:IsShown())
        row.selected:Hide()
        assert(not row.ffWcNav.lit:IsShown())
        local chosen = CreateFrame('Button', nil, owner)
        T.button(chosen, '7 days')
        chosen:Disable()
        T.chosen(chosen)
        assert(chosen.ffSlice.wcKind == 'chosen', 'the chosen period is pressed in, not greyed')
        local idle = CreateFrame('Button', nil, owner)
        T.button(idle, 'Hide')
        idle:Disable()
        T.variant(idle, nil)
        assert(idle.ffSlice.wcKind == 'off')
        F.db.settings.look = nil
        T.applyPreferences()
        assert(win.wcKind == nil and not shown(win, 'frame') and win.m:IsShown(), 'Modern again')
        assert(not shown(button, 'button') and not shown(panel, 'inset'))""")


if __name__ == "__main__":
    unittest.main()
