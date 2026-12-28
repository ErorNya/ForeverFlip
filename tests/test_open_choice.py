"""The item tooltip, Selling and the merchant give one answer about an item in the bags, and where the player has to
choose between the auction house and a merchant, all three say so."""

import unittest

from test_addon import run
from test_classic_ui import classic

CHITIN = '''local F=ForeverFlip;local T,UI,D=F.Trade,F.UI,F.Data
F.db.settings.sniper=false;F.db.settings.autoVerify=false
addItem(20498,'Silithid Chitin',1000,'commodity');putBag(0,1,20498,6);putBag(0,2,20498,20)
local key='c:20498';local c=D.char(F.db,F.Engine.owner())
local chance=0.6
F.Deals.saleChanceAt=function() return chance end
F.Deals.saleChanceOf=function() return chance,false end
local function auctionPrice(unit)
    local market=D.market(F.db,F.Engine.scope())
    market.history[key]={scan={at=now,market=unit}};market.scannedAt=now
    T.prices[key]={rows={{unit=unit,qty=100}},at=now};F.Engine.changed()
end
local function bought(units,mode)
    c.positions[key]=nil
    if units>0 then D.addPosition(c,key,'Silithid Chitin',units,units*500,mode,1800,now,nil,mode=='flip' and 'median' or mode) end
end
local function merchantTakes()
    local n=0
    for _,s in ipairs(T.vendorSellList()) do n=n+s.count end
    return n
end
local function tooltip()
    UI.tipCache=nil;tooltipLines={};GameTooltip.itemLink=link(20498)
    for _,fn in ipairs(tooltipCalls) do fn(GameTooltip) end
    return table.concat(tooltipLines,' ## '):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')
end
local function recommends() local text=tooltip();return text:match('Recommendation = (.-) ##') or '',text end
local function chitin() for _,r in ipairs(UI.sellTable.rows) do if r.key==key and r:IsShown() then return r end end end
local function visit() fire('AUCTION_HOUSE_CLOSED');MerchantFrame:Show();fire('MERCHANT_SHOW') end
'''
ASKS = 'Press Choose AH or Choose vendor on Selling'


class TooltipTests(unittest.TestCase):
    def test_an_open_choice_is_called_one(self):
        run(CHITIN + f'''auctionPrice(1800)
        assert(T.sellWay(key,20498)=='undecided')
        local rec,text=recommends()
        assert(rec=='Auction at 17s 99c or Vendor at 10s',rec)
        assert(text:find('{ASKS}',1,true),text)
        T.setRouteChoice(key,'vendor')
        rec,text=recommends()
        assert(rec=='Vendor at 10s',rec)
        assert(not text:find('{ASKS}',1,true),'nothing left to choose')''')

    def test_it_recommends_what_selling_says(self):
        # Bought for a merchant, the tooltip advised the auction house. Bought for resale, it advised a merchant,
        # who was then not offered the item.
        run(CHITIN + '''local checked=0
        for _,mode in ipairs({'none','vendor','flip'}) do
            for _,price in ipairs({900,1100,1300,1800,3000}) do
                for _,odds in ipairs({0,0.3,0.6,0.95}) do
                    now=now+30;chance=odds
                    bought(mode=='none' and 0 or 26,mode);auctionPrice(price)
                    local way,rec=T.sellWay(key,20498),recommends()
                    local label=mode..' '..price..' '..odds..': '..way..', '..rec
                    if way=='vendor' then
                        assert(rec=='Vendor at 10s',label)
                        assert(merchantTakes()==26,label)
                    else
                        assert(rec:sub(1,6)~='Vendor',label)
                        assert(merchantTakes()==0,label)
                    end
                    checked=checked+1
                end
            end
        end
        assert(checked==60)''')

    def test_an_item_not_in_the_bags_keeps_both_near_equal_ways(self):
        run(CHITIN + '''bags={};putBag(0,1,20498,0);T.bagCount=function() return 0 end
        chance=0;auctionPrice(1100)
        local rec=recommends()
        assert(rec=='Vendor at 10s or Auction at 10s 99c',rec)''')

    def test_the_classic_tooltip_asks_too(self):
        classic().execute(CHITIN + f'''auctionPrice(1800)
        local rec,text=recommends()
        assert(rec:find('^Auction at 17') and rec:find(' or Vendor at 10',1,true),rec)
        assert(text:find('{ASKS}',1,true),text)''')


class MerchantTests(unittest.TestCase):
    def test_the_page_names_what_waits_for_a_choice(self):
        run(CHITIN + f'''auctionPrice(1800);visit()
        local view,win=UI.merchantView,UI.merchantWin
        assert(merchantTakes()==0 and not UI.merchantButton:IsEnabled())
        assert(view.sellNote:GetText()=='Choose AH or vendor on Selling first: Silithid Chitin',view.sellNote:GetText())
        assert(view.refused:GetText()=='1 stay in your bags',view.refused:GetText())
        assert(win.refusedNote:find('{ASKS}',1,true) and win.refusedNote:find('Silithid Chitin',1,true),win.refusedNote)
        tooltipLines={{}}
        UI.common.merchantSaleTip(UI.merchantButton)
        local tip=table.concat(tooltipLines,' ')
        assert(tip:find('{ASKS}',1,true) and tip:find('Silithid Chitin',1,true),tip)
        T.setRouteChoice(key,'vendor');F.Engine.changed();now=now+1;UI.merchant(true)
        assert(merchantTakes()==26 and UI.merchantButton:IsEnabled())
        assert(view.refused:GetText()=='' and not win.refusedNote)''')

    def test_what_selling_sends_to_the_auction_house_does_not_wait(self):
        run(CHITIN + '''chance=0.95;auctionPrice(3000);visit()
        assert(T.sellWay(key,20498)=='auction' and #T.waitingNames()==0)
        auctionPrice(1800);T.hide(key,'Silithid Chitin');T.vendorSellList()
        assert(#T.waitingNames()==0,'a hidden item is kept on purpose')''')

    def test_classic_names_it_under_its_list(self):
        classic().execute(CHITIN + f'''auctionPrice(1800)
        MerchantFrame:Show();fire('MERCHANT_SHOW');UI.merchantSelect(true);UI.merchant(true)
        local note=UI.merchantView.sellNote:GetText() or ''
        assert(note:find('{ASKS}',1,true) and note:find('Silithid Chitin',1,true),note)''')


class MixedStockTests(unittest.TestCase):
    """Six units bought for a merchant and twenty others, which may bring more on the auction house."""

    CHECK = '''bought(6,'vendor');auctionPrice(1800)
        assert(T.sellWay(key,20498)=='vendor' and merchantTakes()==6)
        UI.show('sell');UI.refresh()
        local r=chitin()
        local best,note=r.cols[3]:GetText(),r.cols[%d]:GetText()
        assert(best:find('Vendor',1,true) and best:find('(6)',1,true),best)
        assert(note:find('Choose',1,true),note)
        assert(T.waitingNames()[1]=='Silithid Chitin')
        T.setRouteChoice(key,'vendor');F.Engine.changed();UI.refresh()
        assert(merchantTakes()==26 and #T.waitingNames()==0)
        best=chitin().cols[3]:GetText()
        assert(not best:find('(',1,true),best)'''

    def test_selling_counts_the_units_a_merchant_gets_and_asks_about_the_rest(self):
        run(CHITIN + self.CHECK % 7)

    def test_classic_does_too(self):
        classic().execute(CHITIN + self.CHECK % 6)

    def test_the_tooltip_asks_about_the_rest(self):
        run(CHITIN + f'''bought(6,'vendor');auctionPrice(1800)
        local rec,text=recommends()
        assert(rec=='Vendor at 10s' and text:find('{ASKS}',1,true),text)''')

    def test_stacks_that_hold_the_bought_units_go_whole(self):
        # Twenty bought, in stacks of 6 and 20: both hold some of them, so nothing is left to ask about.
        run(CHITIN + '''bought(20,'vendor');auctionPrice(1800)
        assert(merchantTakes()==26 and #T.waitingNames()==0)
        UI.show('sell');UI.refresh()
        local best=chitin().cols[3]:GetText()
        assert(not best:find('(',1,true),best)''')


if __name__ == '__main__':
    unittest.main()
