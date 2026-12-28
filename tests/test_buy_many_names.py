"""Several names with ; between them in the search line of the Buy tab: one query each, one list."""

import unittest

from test_addon import run
from test_buy_navigation import BUY, ORE

MANY = BUY + """
for i,name in ipairs({'Copper Ore','Iron Ore','Tin Ore','Wool Cloth','Linen Cloth'}) do
    addItem(70+i,name,8,'commodity')
    addAuction(70+i,15+i,2*i)
end
local function sent()
    local out={}
    for _,c in ipairs(calls) do
        if c[1]=='SendBrowseQuery' then out[#out+1]=c[2].searchString end
    end
    return table.concat(out,'|')
end
local function count(id)
    for _,w in ipairs(widgets) do
        local e=rawget(w,'entry')
        if e and e.id==id and w:IsVisible() and not e.lot then return e.count end
    end
end
local function find(text) input:SetText(text); search:Click() end
-- Answers and lets the next query leave, `n` times.
local function answers(n) for _=1,n do browseAnswer(); run(1) end end
"""


class ManyNamesTests(unittest.TestCase):
    def test_each_name_has_its_query_and_all_share_the_list(self):
        run(MANY + """find(' copper ore ;Wool Cloth;; ')
        assert(sent()=='copper ore', sent())
        browseAnswer()
        assert(visible('Copper Ore') and not visible('Wool Cloth'))
        assert(visible('Search… 2/2'), 'the line says that a name is still to come')
        run(1)
        assert(sent()=='copper ore|Wool Cloth', sent())
        browseAnswer(); run(5)
        assert(visible('Copper Ore') and visible('Wool Cloth') and not visible('Iron Ore'))
        assert(sent()=='copper ore|Wool Cloth' and not visible('Search… 2/2'), sent())""")

    def test_an_item_two_names_find_counts_once(self):
        run(MANY + """find('Tin;Tin Ore;tin')
        answers(2); run(5)
        assert(sent()=='Tin|Tin Ore', 'the same name again is not asked for: '..sent())
        assert(count(73)==6, tostring(count(73)))""")

    def test_an_answer_told_twice_counts_once(self):
        run(MANY + """find('Copper;Tin')
        answers(2)
        fire('AUCTION_HOUSE_BROWSE_RESULTS_UPDATED')
        UI.refreshHousePage()
        assert(count(71)==2 and count(73)==6, tostring(count(71))..' '..tostring(count(73)))""")

    def test_the_pages_of_a_name_load_before_the_next_one(self):
        run(MANY + """find('Ore;Wool')
        answers(1)
        assert(lastCall('RequestMoreBrowseResults') and sent()=='Ore', 'no scrolling is needed')
        answers(2)
        assert(sent()=='Ore|Wool', sent())
        assert(visible('Copper Ore') and visible('Tin Ore') and visible('Wool Cloth'))""")

    def test_a_name_with_too_many_pages_leaves_the_rest_to_a_search_of_its_own(self):
        run(MANY + """for i=1,20 do addItem(200+i,'Dust '..i,1,'commodity'); addAuction(200+i,100+i,1) end
        A.browseClass=function() return 0 end
        find('Dust;Wool')
        local asked=0
        while sent()=='Dust' and asked<12 do answers(1); asked=asked+1 end
        assert(asked==4 and sent()=='Dust|Wool', asked..' '..sent())
        answers(1); run(3)
        assert(visible('Dust 1') and visible('Wool Cloth'))
        local plus=false
        for _,w in ipairs(widgets) do
            local text=w.kind=='FontString' and w:IsVisible() and w:GetText()
            if type(text)=='string' and text:find('^%d+%+$') then plus=true end
        end
        assert(plus, 'the count keeps its +')""")

    def test_saved_prices_show_every_name_too(self):
        run(MANY + """fullScan()
        input:SetText('copper; wool'); UI.win.show('sell'); UI.win.show('buy')
        assert(visible('Copper Ore') and visible('Wool Cloth') and not visible('Tin Ore'))
        assert(sent()=='', 'nothing was asked')""")

    def test_new_text_drops_the_names_that_are_left(self):
        run(MANY + """find('Copper;Wool;Linen')
        throttleReady=false
        browseAnswer()
        input:SetText('Tin'); throttleReady=true; run(5)
        assert(sent()=='Copper', sent())
        find('Copper;Wool;Linen')
        browseAnswer()
        input:SetText('Tin'); browseAnswer(); run(5)
        assert(sent()=='Copper|Copper|Wool' and not visible('Wool Cloth'), sent())""")

    def test_a_name_without_an_answer_is_not_left_out_in_silence(self):
        run(MANY + """find('Copper;Wool;Tin')
        answers(1)
        run(F.Shopping.LOOKUP_TIMEOUT+3)
        assert(visible('The auction house is busy. Try again in a moment.'))
        assert(visible('Copper Ore') and sent()=='Copper|Wool', sent())""")

    def test_another_browse_in_between_does_not_lose_the_next_name(self):
        run(MANY + """find('Copper;Wool')
        throttleReady=false
        browseAnswer()
        C_AuctionHouse.SendBrowseQuery({searchString='Tin',sorts={},filters={},itemClassFilters={}})
        browseAnswer()
        assert(not visible('Tin Ore'), 'that answer was for somebody else')
        throttleReady=true; fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY'); run(1)
        assert(sent()=='Copper|Tin|Wool', sent())
        browseAnswer(); run(1)
        assert(visible('Copper Ore') and visible('Wool Cloth') and not visible('Tin Ore'))""")

    def test_another_browse_that_takes_an_answer_says_so(self):
        run(MANY + """find('Copper;Wool')
        C_AuctionHouse.SendBrowseQuery({searchString='Tin',sorts={},filters={},itemClassFilters={}})
        browseAnswer(); run(1)
        assert(not visible('Tin Ore'))
        assert(visible('The auction house is busy. Try again in a moment.'))""")

    def test_an_open_item_holds_the_next_name_until_back(self):
        run(MANY + """find('Copper;Wool')
        throttleReady=false
        browseAnswer()
        label('Copper Ore').parent:Click()
        throttleReady=true; fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY'); run(0.2)
        answer(); run(15)
        assert(sent()=='Copper', sent())
        button('Back'):Click(); run(1)
        assert(sent()=='Copper|Wool', sent())
        browseAnswer(); run(1)
        assert(visible('Copper Ore') and visible('Wool Cloth'))""")

    def test_a_name_answered_behind_an_open_item_is_there_after_back(self):
        run(MANY + """find('Copper;Wool')
        browseAnswer()
        label('Copper Ore').parent:Click()
        browseAnswer(); run(1)
        assert(visible('Back') and not visible('Wool Cloth'), 'the item stays open')
        button('Back'):Click(); run(1)
        assert(visible('Copper Ore') and visible('Wool Cloth') and sent()=='Copper|Wool', sent())""")

    def test_a_first_name_that_finds_nothing_does_not_end_the_search(self):
        run(MANY + """find('Mithril;Wool')
        answers(1)
        assert(sent()=='Mithril|Wool' and not visible('No items found'), sent())
        answers(1)
        assert(visible('Wool Cloth'))""")

    def test_a_single_name_is_sent_as_typed(self):
        run(ORE + """assert(query().searchString=='Ore')
        input:SetText(' Tin Ore'); search:Click()
        assert(query().searchString==' Tin Ore')
        run(1); input:SetText(' ; '); search:Click(); run(1)
        assert(query().searchString=='', query().searchString)""")


if __name__ == "__main__":
    unittest.main()
