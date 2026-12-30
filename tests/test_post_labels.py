"""The Sell page says what its next click does, and shows names of items still loading."""

import unittest

from test_hidden_items import HIDE
from test_addon import run
from test_sorting import SORT


NEXT = SORT + """local T,c=F.Trade,F.Engine.char()
F.db.settings.duration=0
putBag(0,1,10,20)
F.Data.addPosition(c,'c:10','Linen Cloth',7,70,'flip',150,now)
T.prices['c:10']={rows={{unit=150,qty=20}},at=now}
-- Sorted by quantity: personal stock, held, no price, guessed price,
-- then the seven bought cloth and an older, smaller purchase.
for id=11,15 do
    local key='c:'..id
    addItem(id,key,10,'commodity')
    putBag(0,id,id,id==15 and 2 or 50-id)
    if id~=11 then F.Data.addPosition(c,key,key,2,100,'flip',100,now-30) end
    if id~=13 then T.prices[key]={at=now,rows=id==14 and {} or {{unit=500,qty=20}}} end
end
T.held['c:12']=true
UI.show('sell');header(UI.sellTable,'Qty'):Click()
assert(not UI.sellSelected and UI.sellTable.sorted[1].key=='c:11')
local auto=UI.durations[4]
"""

# Three stacks nobody bought, all with a price: 5, 2 and 3 units.
LOOT = SORT + """local T,c=F.Trade,F.Engine.char()
F.db.settings.duration=0
for i,n in ipairs({5,2,3}) do
    local key='c:'..(30+i)
    addItem(30+i,'Loot '..i,1,'commodity')
    putBag(0,i,30+i,n)
    T.prices[key]={at=now,rows={{unit=500,qty=20}}}
end
UI.show('sell')
"""
RETAIL = """GetBuildInfo=function() return '12.1.7','71586','Dec 1 2026',120107 end
T.readDurations()
"""


class PostLabelTests(unittest.TestCase):
    def test_auto_and_price_preview_the_bought_quantity_in_shown_order(self):
        run(NEXT + """
        T.expectedHours=function(k,q,p)
            return k=='c:10' and q==7 and p==149 and 176.7 or .1,'own posts'
        end
        T.undercutsPerHour=function() return 3.1 end
        T.depositFor=function(_,q,d) return ({7,26,79})[d] end
        UI.refreshSell()
        assert(UI.sellQtyGhost:GetText()=='7' and auto:GetText()=='Best')
        for i,v in ipairs({'0','1','49'}) do assert(UI.sellCoins[i].ghost:GetText()==v) end
        tooltipLines={}
        auto:GetScript('OnEnter')(auto)
        assert(table.concat(tooltipLines):find('176.7 h',1,true))
        assert(table.concat(tooltipLines):find('Best will post for 2 hours.',1,true))
        assert(#calls==0 and not F.Deals.search and #F.Deals.requests==0)
        assert(T.held['c:12'] and not T.held['c:13'] and not T.held['c:14'])
        UI.postNext:Click()
        local post=lastCall('PostCommodity')
        assert(post[2].slot==1 and post[3]==1 and post[4]==7 and post[5]==149)""")

    def test_preview_obeys_client_limit_without_consuming_the_decoy_warning(self):
        run(NEXT + """
        T.prices['c:10'].rows={{unit=150,qty=1},{unit=5000,qty=9}}
        C_AuctionHouse.GetAvailablePostCount=function() return 4 end
        UI.refreshSell()
        assert(UI.sellQtyGhost:GetText()=='4' and next(T.warned)==nil)
        UI.postNext:Click()
        assert(T.warned['c:10'] and not lastCall('PostCommodity'))
        UI.postNext:Click()
        assert(lastCall('PostCommodity')[4]==4)""")

    def test_nothing_ready_clears_the_previous_preview(self):
        run(NEXT + """
        T.held['c:10'],T.held['c:15'],T.held['c:11']=true,true,true
        UI.refreshSell()
        assert(auto:GetText()=='Best' and UI.sellQtyGhost:GetText()=='')
        for _,box in ipairs(UI.sellCoins) do assert(box.ghost:GetText()=='0') end
        assert(not T.held['c:14'] and #calls==0 and #F.Deals.requests==0)""")

    def test_post_next_goes_on_with_what_was_not_bought(self):
        # Loot has no purchase behind it: with only loot in the bags the button stayed grey under a
        # full list, and no other button of the Modern window posts one item after another.
        for client in ("", RETAIL):
            with self.subTest(client=client and "Retail" or "Forever"):
                run(LOOT + client + """
                UI.refresh()
                assert(#T.toPost()==0)
                assert(UI.postNext:IsShown() and UI.postNext:IsEnabled())
                assert(UI.postNext:GetText()=='Post next' and UI.sellQtyGhost:GetText()=='5')
                assert(UI.sellCoins[2].ghost:GetText()=='4' and UI.sellCoins[3].ghost:GetText()=='99')
                UI.postNext:Click()
                local post=lastCall('PostCommodity')
                assert(post and post[4]==5 and post[5]==499)
                assert(not lastCall('PostItem'))""")

    def test_post_next_takes_purchases_first_and_then_the_rest_in_shown_order(self):
        run(LOOT + """
        F.Data.addPosition(c,'c:32','Bought',2,100,'flip',100,now)
        UI.refresh()
        assert(UI.sellQtyGhost:GetText()=='2',UI.sellQtyGhost:GetText())
        T.held['c:32']=true
        UI.refresh()
        assert(UI.sellQtyGhost:GetText()=='5',UI.sellQtyGhost:GetText())
        T.held['c:31']=true
        UI.refresh()
        assert(UI.sellQtyGhost:GetText()=='3',UI.sellQtyGhost:GetText())""")

    def test_a_click_that_finds_no_price_for_a_purchase_posts_the_rest(self):
        # The purchase has no seller and no history, so its price is a guess and a click passes it over.
        run(LOOT + """
        F.Data.addPosition(c,'c:32','Bought',2,100,'flip',100,now)
        T.prices['c:32']={at=now,rows={}}
        UI.refresh()
        UI.postNext:Click()
        assert(T.held['c:32'] and lastCall('PostCommodity')[4]==5)""")

    def test_post_next_leaves_hidden_items_and_what_a_merchant_pays_more_for(self):
        run(LOOT + """
        T.hide('c:31','Loot')
        T.setRouteChoice('c:32','vendor')
        UI.refresh()
        assert(UI.sellQtyGhost:GetText()=='3',UI.sellQtyGhost:GetText())
        T.hide('c:33','Loot')
        UI.refresh()
        assert(not UI.postNext:IsEnabled() and UI.sellQtyGhost:GetText()=='')""")

    def test_classic_and_the_key_keep_their_purchases_first_queue(self):
        run(LOOT + """
        local ok,why=T.postNext()
        assert(not ok and why=='nothing_to_post' and not lastCall('PostCommodity'))""")

    def test_hidden_page_tracks_sale_and_duration_choices_and_clears_old_estimate(self):
        run(HIDE + """
        F.db.settings.duration=0
        F.db.settings.saleMode='quick'
        UI.refreshSell()
        UI.durations[4]:SetText('Auto • 24')
        hiddenTab:Click()
        assert(UI.durations[4]:GetText()=='Best')
        UI.saleModes[2]:Click()
        UI.durations[2]:Click()
        assert(UI.saleModes[2].ffSlice.name=='seg-on' and UI.saleModes[1].ffSlice.name=='seg')
        assert(UI.durations[2].ffSlice.name=='seg-on' and UI.durations[4].ffSlice.name=='seg')
        saleTab:Click()
        assert(F.db.settings.duration==2 and UI.saleMode()=='patient')
        UI.saleModes[3]:Click()
        assert(UI.saleMode()=='auto' and UI.saleModes[3].ffSlice.name=='seg-on')
        assert(not lastCall('PostCommodity') and not lastCall('PostItem'))""")

    def test_post_labels_follow_money_style_without_changing_the_price(self):
        run(HIDE + """
        local price = UI.sellPrice
        price:SetText('3g 4s 5c')
        assert(UI.sellCoins[1].unitLabel:IsShown()) -- no inline coin support in this mock
        F.Util.coins=true
        for _,style in ipairs({'letters','short','coins'}) do
            F.db.settings.moneyStyle=style
            UI.theme.applyPreferences()
            for i,box in ipairs(UI.sellCoins) do
                assert(box.unitLabel:GetText()==('gsc'):sub(i,i))
                assert(box.unitLabel:IsShown()==(style~='coins'))
                assert(box.unitCoin:IsShown()==(style=='coins'))
            end
            assert(price:GetText()=='3g 4s 5c')
        end""")

    def test_without_prices_the_posting_buttons_say_they_check_them(self):
        # The game takes a post only from a click: the first click reads the prices and the next
        # one posts. "Post AH-worthy" on both clicks looked like a button that needs two presses.
        run(HIDE + """T.prices={}
        UI.refresh()
        assert(UI.postAll:GetText():find('^Check prices'),UI.postAll:GetText())
        T.prices['c:10']={at=F.Engine.clock(),rows={{unit=150,qty=100}}}
        UI.refresh()
        assert(UI.postAll:GetText():find('^Post all'),UI.postAll:GetText())""")

    def test_an_item_link_without_a_name_shows_the_items_name(self):
        # While a scan runs the client drops items from its cache, and Retail's bag link reads
        # "[]": put as it was, the row showed "|...".
        run(HIDE + """bags[0][2].hyperlink='|cnIQ1:|Hitem:10::::::::::::|h[]|h|r'
        UI.refresh()
        local r=row('c:10')
        assert(r,'the row is there')
        local text=r.name:GetText()
        assert(not text:find('%[%]'),'no empty link: '..text)""")


    def test_retail_durations_are_twelve_twenty_four_and_forty_eight_hours(self):
        # Retail lists for 12, 24 and 48 hours: the buttons said 2/8/24 and Auto weighed the
        # deposits over WoW Forever's hours.
        run(HIDE + """assert(UI.durations[1]:GetText()=='2 h' and UI.durations[3]:GetText()=='24 h')
        GetBuildInfo=function() return '12.0.1','1','Nov 1 2026',120001 end
        F.Trade.readDurations()
        UI.refresh()
        local H=F.Trade.DURATION_HOURS
        assert(H[1]==12 and H[2]==24 and H[3]==48,table.concat(H,','))
        assert(UI.durations[1]:GetText()=='12 h',UI.durations[1]:GetText())
        assert(UI.durations[3]:GetText()=='48 h',UI.durations[3]:GetText())
        assert(UI.durations[4]:GetText():find('^Best'),UI.durations[4]:GetText())""")


if __name__ == '__main__':
    unittest.main()
