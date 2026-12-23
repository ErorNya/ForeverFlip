"""A setting that waits for a reload opens the window that offers it."""
import unittest

from test_addon import SETUP, run
from test_classic_ui import classic, clean

BASE = SETUP + """local F, UI = ForeverFlip, ForeverFlip.UI
local s, uk = F.db.settings, F.Locale.uk
local reloads = 0
function ReloadUI()
    assert(UI.confirmFrame:IsShown(), 'the click counts while its window stands')
    reloads = reloads + 1
end
local function asking()
    local w = UI.confirmFrame
    return w and w:IsShown() and w.which == 'FOREVERFLIP_INTERFACE' and w or nil
end
local function checkErrors()
    assert(not (F.db.errors and F.db.errors[1]), F.db.errors and F.db.errors[1] and F.db.errors[1].message)
end
UI.show('settings:display')
local english, ukrainian = UI.languageChoice.buttons[1], UI.languageChoice.buttons[2]
"""


class ReloadOfferTests(unittest.TestCase):
    def test_a_language_asks_in_its_own_words_and_reloads(self):
        run(BASE + """
        ukrainian:Click()
        local w = asking()
        assert(w and s.language == 'uk', 'the window opens')
        assert(w.heading:GetText() == uk['Reload the interface?'], w.heading:GetText())
        assert(w.note:GetText() == uk['The language is saved. It applies to every Forever Flip window after a reload.'])
        assert(w.accept:GetText() == uk['Reload now'] and w.cancel:GetText() == uk['Later'])
        assert(F.Locale.current == 'en', 'the windows already built keep theirs')
        w.accept:Click()
        assert(reloads == 1 and not asking())
        checkErrors()
        """)

    def test_later_keeps_the_choice_and_a_second_click_asks_again(self):
        run(BASE + """
        ukrainian:Click()
        asking().cancel:Click()
        assert(not asking() and s.language == 'uk' and reloads == 0)
        ukrainian:Click()
        assert(asking(), 'offered again')
        asking().cancel:Click()
        UI.warcraftButton:Click()
        asking().cancel:Click()
        UI.warcraftButton:Click()
        assert(asking() and s.look == 'warcraft')
        checkErrors()
        """)

    def test_going_back_to_what_is_loaded_takes_the_question_away(self):
        run(BASE + """
        english:Click()
        assert(not asking(), 'nothing changed')
        ukrainian:Click()
        assert(asking())
        english:Click()
        assert(not asking() and s.language == 'en')
        UI.warcraftButton:Click()
        assert(asking())
        UI.modernButton:Click()
        assert(not asking() and s.look == nil)
        -- Another question on screen is not this one's to close.
        UI.common.ask('OTHER', { title = 'Other', accept = 'Go' })
        english:Click()
        assert(UI.confirmFrame:IsShown() and UI.confirmFrame.which == 'OTHER')
        checkErrors()
        """)

    def test_a_language_and_a_look_are_one_question(self):
        run(BASE + """
        local both = 'The new look and the language are saved. They apply to every Forever Flip window after a reload.'
        ukrainian:Click()
        asking().cancel:Click()
        UI.warcraftButton:Click()
        assert(asking().note:GetText() == uk[both], asking().note:GetText())
        UI.modernButton:Click()
        assert(asking().note:GetText()
            == uk['The language is saved. It applies to every Forever Flip window after a reload.'], 'the look is back')
        checkErrors()
        """)

    def test_the_chat_command_asks_too(self):
        run(BASE + """
        SlashCmdList.FOREVERFLIP('lang uk')
        assert(s.language == 'uk' and asking())
        SlashCmdList.FOREVERFLIP('lang en')
        assert(s.language == 'en' and not asking())
        checkErrors()
        """)

    def test_classic_asks_with_the_games_own_window(self):
        lua = classic()
        lua.execute("""
        local shown, hidden = {}, {}
        function ReloadUI() end
        StaticPopupDialogs = StaticPopupDialogs or {}
        StaticPopup_Show = function(which, words) shown[#shown + 1] = { which, words } end
        StaticPopup_Hide = function(which) hidden[#hidden + 1] = which end
        UI.show('settings:display')
        local function press(caption)
            for _, w in ipairs(widgets) do
                if w.kind == 'Button' and w:IsVisible() and w:GetText() == caption then w:Click() return end
            end
            error('missing ' .. caption)
        end
        press('Українська')
        assert(F.db.settings.language == 'uk' and #shown == 1 and shown[1][1] == 'FOREVERFLIP_INTERFACE')
        assert(shown[1][2]:find(F.Locale.uk['Reload the interface?'], 1, true), shown[1][2])
        assert(StaticPopupDialogs.FOREVERFLIP_INTERFACE.button1 == F.Locale.uk['Reload now'])
        assert(F.Locale.current == 'en')
        press('English')
        assert(#shown == 1 and hidden[#hidden] == 'FOREVERFLIP_INTERFACE')
        """)
        clean(lua)


if __name__ == "__main__":
    unittest.main()
