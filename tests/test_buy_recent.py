"""The list of recent searches under the search line of the Buy tab."""

import unittest

from test_addon import run
from test_buy_navigation import BUY

RECENT = BUY + """
local function find(text) input:SetText(text); search:Click(); if browsePendingNow() then browseAnswer() end; run(1) end
local function focus() input:GetScript('OnEditFocusGained')(input) end
local function box()
    local head=visible('RECENT SEARCHES','FontString')
    return head and head.parent
end
local function listed()
    local frame,out=box(),{}
    for _,w in ipairs(widgets) do
        if frame and w.kind=='Button' and w.parent==frame and w:IsVisible() and rawget(w,'search') then
            out[#out+1]=w.search
        end
    end
    return table.concat(out,'|')
end
local function pick(text)
    for _,w in ipairs(widgets) do
        if w:IsVisible() and rawget(w,'search')==text then w:Click(); return end
    end
    error('not listed: '..text)
end
"""


class RecentSearchTests(unittest.TestCase):
    def test_the_last_searches_open_with_the_cursor_and_a_click_repeats_one(self):
        run(RECENT + """focus()
        assert(not box(), 'nothing to show yet')
        find('Copper Ore'); find('Tin;Wool'); find('')
        focus()
        assert(listed()=='Tin;Wool|Copper Ore', listed())
        local asked=A.browseSerial
        pick('Copper Ore')
        assert(input:GetText()=='Copper Ore' and query().searchString=='Copper Ore' and A.browseSerial==asked+1)
        assert(not box(), 'the list closes')
        focus()
        assert(listed()=='Tin;Wool', 'the search in the line is not offered again: '..listed())""")

    def test_a_search_is_listed_once_and_the_oldest_leave(self):
        run(RECENT + """for i=1,9 do find('Item '..i) end
        find('  item 4 '); input:SetText(''); focus()
        assert(listed()=='item 4|Item 9|Item 8|Item 7|Item 6|Item 5|Item 3|Item 2', listed())
        assert(#F.db.recentSearches==8)""")

    def test_typing_closes_the_list_and_an_emptied_line_opens_it(self):
        run(RECENT + """find('Copper'); input:SetText(''); focus()
        assert(box())
        input:SetText('T'); input:GetScript('OnTextChanged')(input,true)
        assert(not box())
        input:SetText(''); input:GetScript('OnTextChanged')(input,true)
        assert(listed()=='Copper')""")

    def test_it_closes_on_a_click_elsewhere_on_escape_and_with_the_tab(self):
        run(RECENT + """find('Copper'); input:SetText('')
        local function opened() focus(); return assert(box()) end
        local frame=opened()
        local inside=true
        frame.IsMouseOver=function() return inside end
        input.IsMouseOver=function() return false end
        input:GetScript('OnEditFocusLost')(input)
        frame.scripts.OnEvent(frame,'GLOBAL_MOUSE_DOWN')
        assert(box(), 'the click on a row comes after both')
        inside=false
        frame.scripts.OnEvent(frame,'GLOBAL_MOUSE_DOWN')
        assert(not box())
        opened(); input:GetScript('OnEditFocusLost')(input)
        assert(not box(), 'the cursor went to another field')
        inside=true
        opened(); input:GetScript('OnEscapePressed')(input)
        assert(not box())
        opened(); UI.win.show('sell'); UI.win.show('buy')
        assert(not box())""")

    def test_clear_forgets_them(self):
        run(RECENT + """find('Copper'); input:SetText(''); focus()
        button('Clear'):Click()
        assert(not box() and #F.db.recentSearches==0)
        focus()
        assert(not box())""")

    def test_a_broken_saved_list_does_no_harm(self):
        run(RECENT + """F.db.recentSearches='broken'; focus()
        assert(not box())
        F.db.recentSearches={5,'Tin',{}}; focus()
        assert(listed()=='Tin', listed())
        find('Copper'); input:SetText(''); focus()
        assert(listed()=='Copper|Tin', listed())""")

    def test_shift_click_is_a_search_too(self):
        run(RECENT + """UI.searchHouseItem('Silk Cloth'); run(1)
        input:SetText(''); focus()
        assert(listed()=='Silk Cloth', listed())""")


if __name__ == "__main__":
    unittest.main()
