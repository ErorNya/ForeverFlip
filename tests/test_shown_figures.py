"""A column sorts by what it shows, and a percent is of the price named beside it."""

import re
import unittest

from test_addon import QUIET_SETUP, SETUP, run
from test_classic_ui import classic, clean

MARKET = '''
local F,UI=ForeverFlip,ForeverFlip.UI
addItem(40,'Charlie',100,'item');addItem(50,'Alpha',100,'item');addItem(60,'Bravo',100,'item')
UI.show(UI.classic and 'analytics' or 'stats')
local function draw() if UI.classic then UI.refreshAnalytics() else UI.refreshStats() end end
draw()
if UI.marketPanel and not UI.marketPanel:IsShown() then UI.marketToggle:Click() end
local rows={
    {key='i:50',market=300,cheap=100,change=.2,perDay=1,timing={now=.9,high={p=1},low={p=4}}},
    {key='i:60',market=100,cheap=300,change=.1,perDay=3,timing={now=.1,high={p=3},low={p=2}}},
    {key='i:40',market=200,cheap=200,change=.3,perDay=2,timing={now=.5,high={from=8,to=12},low={from=22,to=2}}},
}
F.Analytics.market=function() return {items=3,cheapNow=rows,sellNow=rows,gaps=rows},false end
local function order(view,header)
    UI.marketView=view;UI.marketTable.sortIndex,UI.marketTable.descending=nil,nil
    draw();UI.marketTable.headers[header]:Click();draw()
    local out={}
    for _,r in ipairs(UI.marketTable.rows) do if r:IsShown() then out[#out+1]=r.key:sub(3) end end
    return table.concat(out,',')
end
'''


class SortTests(unittest.TestCase):
    CHECKS = '''F.Deals.rateOf=function() return nil end
    assert(order('cheapNow',3)=='60,40,50', order('cheapNow',3)) -- 12 PM, 8 AM, 12 AM
    assert(order('sellNow',3)=='40,50,60', order('sellNow',3)) -- 10 PM, 6 PM, 6 AM
    assert(order('cheapNow',4)=='50,40,60', order('cheapNow',4)) -- the change against now
    assert(order('gaps',3)=='60,40,50', order('gaps',3)) -- the cheapest price
    '''

    def test_best_time_sorts_by_the_hours_it_shows(self):
        run(SETUP + MARKET + self.CHECKS)

    def test_classic_sorts_by_them_too(self):
        lua = classic()
        lua.execute(SETUP + MARKET + self.CHECKS)
        clean(lua)

    def test_sells_a_day_sorts_by_the_rate_it_shows(self):
        run(SETUP + MARKET + '''
        local shown={['i:50']=9,['i:60']=2,['i:40']=5}
        local history=F.Data.market(F.db,F.Engine.scope()).history
        for key in pairs(shown) do history[key]=history[key] or {} end
        F.Deals.rateOf=function(key) return {known=true,perDay=shown[key]} end
        assert(order('cheapNow',5)=='50,40,60', order('cheapNow',5))
        F.Deals.rateOf=function(key) return {known=key~='i:50',perDay=shown[key]} end
        assert(order('gaps',5)=='40,60,50', order('gaps',5))''')


class UsualPercentTests(unittest.TestCase):
    HISTORY = QUIET_SETUP + '''
    local function card(id,kind,lowest,market,prior)
        addItem(id,'Item '..id,1,kind)
        local key=F.Util.key(kind,id,'Item '..id)
        local ah=F.Data.market(F.db,F.Engine.scope());ah.scannedAt=now
        local h={days={},scan={at=now,market=market,low=lowest},units=1};ah.history[key]=h
        local today=math.floor(now/86400)
        for i=13,0,-1 do
            local m=i==0 and market or prior
            h.days[#h.days+1]={d=today-i,m=m,lm=m,min=i==0 and lowest or m}
        end
        UI.showHistory(key,link(id))
        local w=UI.historyFrame
        assert(w.figures[2].label:GetText()=='Usual price')
        return w.figures[1].value:GetText()
    end
    '''

    def test_the_card_compares_with_the_usual_price_under_it(self):
        cases = (("commodity", 188, 199, 427, "6%"), ("gear", 7199, 7199, 5624, None),
                 ("commodity", 300, 200, 100, "+50%"), ("commodity", 100, 400, 100, "75%"))
        for i, (kind, low, usual, median, percent) in enumerate(cases, 10001):
            with self.subTest(low=low, usual=usual, median=median):
                shown = run(self.HISTORY + f"return card({i},'{kind}',{low},{usual},{median})")
                found = re.search(r"([+]?\d+%) vs\. usual", shown)
                self.assertEqual(found and found.group(1), percent, shown)


if __name__ == '__main__':
    unittest.main()
