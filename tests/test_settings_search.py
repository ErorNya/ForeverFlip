"""The search field under Settings finds a row of any page by its name, note or tooltip."""
import unittest

from test_addon import SETUP, run as plain
from test_classic_ui import classic


def run(code):
    plain(SETUP + code)


FIND = '''local F, UI = ForeverFlip, ForeverFlip.UI
UI.show('settings:presets')
local box = UI.settingSearch
local function find(typed)
    box:SetText(typed); box.scripts.OnTextChanged(box, true)
    local out = {}
    if not box.list:IsShown() then return out, box.list end
    for _, row in ipairs(box.list.rows) do if row:IsShown() then out[#out + 1] = row.label:GetText() end end
    return out, box.list
end
'''


class SettingsSearchTests(unittest.TestCase):
    def test_a_row_is_found_on_any_page_and_opened_marked(self):
        code = FIND + '''assert(box and box:IsVisible(), 'the field stands under Settings')
        local found = find('skip weapons')
        assert(#found == 1 and found[1] == 'Skip weapons and armor', table.concat(found, ', '))
        assert(box.list.rows[1].page:GetText() == 'Sniper', box.list.rows[1].page:GetText())
        box.list.rows[1]:Click()
        assert(UI.settingsTab == 'sniper' and UI.settingFrames.sniper:IsVisible(), UI.settingsTab)
        assert(box:GetText() == '' and not box.list:IsShown(), 'the list goes with the choice')
        local on = box.mark:GetParent()
        assert(box.mark:IsVisible() and (on == UI.settingFrames.sniper or on:GetParent() == UI.settingFrames.sniper))
        box.mark.scripts.OnHide(box.mark) -- the game hides it with its page
        UI.show('settings:data'); UI.show('settings:sniper')
        assert(not box.mark:IsShown(), 'another page takes the mark away')
        UI.show('deals:all')
        assert(not box:IsVisible(), 'only under Settings')'''
        run(code)
        classic().execute(code)

    def test_names_come_first_and_notes_and_tooltips_count(self):
        code = FIND + '''local found = find('undercut')
        assert(#found > 1 and found[1]:lower():find('undercut', 1, true), table.concat(found, ', '))
        assert(#(find('visit')) >= 1 and #(find('u')) == 0, 'one letter finds nothing')
        local none, list = find('qwertyuiop')
        assert(#none == 0 and list:IsShown() and list.note:GetText() == 'No setting has this word.', list.note:GetText())
        find(''); assert(not list:IsShown())'''
        run(code)
        classic().execute(code)

    def test_enter_opens_the_first_and_every_page_is_searched(self):
        code = FIND + '''local pages = {}
        for _, id in ipairs(UI.SETTING_PAGES) do
            find('zz') -- every page is drawn by now
            local rows = UI.settingFrames[id].searchRows
            assert(rows and #rows > 0, 'nothing of this page can be found: ' .. id)
            for _, r in ipairs(rows) do assert(type(r.label) == 'string' and r.label ~= '', id) end
        end
        find('sniper between'); box.scripts.OnEnterPressed(box)
        assert(UI.settingsTab == 'scan', UI.settingsTab)
        find('sniper'); box.scripts.OnEscapePressed(box)
        assert(box:GetText() == '' and not box.list:IsShown())'''
        run(code)
        classic().execute(code)

    def test_a_translated_client_finds_both_names(self):
        code = FIND + '''assert(#(find('Skip weapons')) == 1, 'the English name')
        assert(#(find('озброєння')) + #(find('зброю')) + #(find('броню')) >= 1, 'the Ukrainian one')'''
        run("ForeverFlip.Locale.current = 'uk'\n" + code)


if __name__ == '__main__':
    unittest.main()
