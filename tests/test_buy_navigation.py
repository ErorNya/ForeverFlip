"""Exercise the actual Buy widgets, including delayed auction house events, in Lua 5.1."""
import unittest

from test_addon import run
from test_deal_display import TIP


BUY = """
local F = ForeverFlip
local A, UI, T = F.AH, F.UI, F.Trade
F.db.settings.autoVerify = false
Enum.AuctionHouseFilter = {
    UncollectedOnly=1, UsableOnly=2, PoorQuality=6, CommonQuality=7,
    UncommonQuality=8, RareQuality=9, EpicQuality=10, LegendaryQuality=11,
}
enableBrowse(2)
enableHooks()
A.browseHooked=false
A.hookBrowse()
local function visible(text, kind)
    for _, w in ipairs(widgets) do
        if w:IsVisible() and (not kind or w.kind==kind) and w:GetText()==text then return w end
    end
    return nil
end
local function button(text)
    return assert(visible(text, 'Button'), 'missing button '..text)
end
local function label(text)
    return assert(visible(text, 'FontString'), 'missing label '..text)
end
local function toggle(text)
    local box = label(text).parent
    assert(box.kind=='CheckButton')
    -- WoW toggles the value before firing OnClick. The mock leaves it untouched.
    box:SetChecked(not box:GetChecked())
    box:Click()
end
local function query()
    return assert(lastCall('SendBrowseQuery'), 'no player query')[2]
end
local function editBoxes(parent)
    local out={}
    for _, w in ipairs(widgets) do
        if w:IsVisible() and w.kind=='EditBox' and w.parent==parent then out[#out+1]=w end
    end
    return unpack(out)
end
UI.win.show('buy')
local search = button('Search')
local input = editBoxes(search.parent)
local function quantityField()
    return assert(editBoxes(label('QUANTITY').parent))
end
-- The filter panel has no button of its own: a change is searched for after a short pause.
local timers={}
C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
local function settle()
    local due=timers
    timers={}
    for _,fn in ipairs(due) do fn() end
end
local function filterPanel()
    return label('Minimum quality').parent
end
"""

ORE = BUY + """
for i,name in ipairs({'Copper Ore','Iron Ore','Silver Ore','Gold Ore','Tin Ore'}) do
    addItem(70+i,name,8,'commodity')
    addAuction(70+i,15+i,2*i)
end
input:SetText('Ore')
search:Click()
browseAnswer()
local rows = label('Copper Ore').parent.parent
local function more()
    rows.scripts.OnMouseWheel(rows, -1)
end
local function quoteCopper()
    label('Copper Ore').parent:Click()
    assert(visible('Back') and not visible('Check price') and F.Deals.search)
    answer()
    local action=button('Buy (2 clicks)')
    action:Click()
    fire('COMMODITY_PRICE_UPDATED',16,16)
    assert(T.op and T.op.state=='quoted')
    return action
end
"""


SIMPLE = BUY + """
F.db.settings.mode='simple'
addItem(71,'Copper Ore',100,'commodity')
addAuction(71,16,2)
fullScan()
UI.showSimple()
local copper=UI.simple.rows[1]
assert(copper.key=='c:71' and copper:IsVisible())
IsModifiedClick=function(kind) return kind=='CHATLINK' end
local function buyRow(id)
    for _, widget in ipairs(widgets) do
        local entry=rawget(widget,'entry')
        if entry and entry.id==id and widget:IsVisible() then return widget end
    end
    return nil
end
local function filterIndicator()
    local filter=button('Filter')
    for _,w in ipairs(widgets) do
        if w.parent==filter and w.kind=='Texture' and select(2,w:GetSize())==2 then return w end
    end
    error('missing filter indicator')
end
"""


LISTINGS = BUY + """
addItem(71,'Rusty Hatchet',18,'item')
local cheap=addAuction(71,7900,1,'First')
local second=addAuction(71,8000,1,'Second')
second.minBid=4100
local bidOnly=addAuction(71,0,1,'Third')
bidOnly.minBid=3200
addAuction(71,10,1,'Me')
local get=C_AuctionHouse.GetItemSearchResultInfo
C_AuctionHouse.GetItemSearchResultInfo=function(key,index)
    local r=get(key,index)
    if r then
        r.timeLeft = r.auctionID==cheap.id and 2 or 3
        if r.auctionID==second.id then r.bidAmount,r.bidIncrement=4200,100 end
    end
    return r
end
input:SetText('Hatchet')
search:Click()
browseAnswer()
label('Rusty Hatchet').parent:Click()
assert(not visible('Check price') and not lastCall('PlaceBid') and F.Deals.search)
answer()
local function lot(id)
    for _,w in ipairs(widgets) do
        local e=rawget(w,'entry')
        if w:IsVisible() and e and e.lot and e.lot.auctionID==id then return w end
    end
end
"""

BAGS = BUY + """
addItem(71,'Runecloth Bag',18,'item')
local bag=addAuction(71,5000,1,'First')
addAuction(71,5000,1,'First')
addAuction(71,5000,1,'First')
addAuction(71,5100,1,'Second')
addAuction(71,6000,1,'Third')
addAuction(71,0,1,'Fourth').minBid=3200
addAuction(71,10,1,'Me')
input:SetText('Bag')
search:Click()
browseAnswer()
label('Runecloth Bag').parent:Click()
answer()
-- What stands beside the Quantity box: the average, the total and the note.
local function beside()
    local out={}
    for _,w in ipairs(widgets) do
        if w.kind=='FontString' and w:IsVisible() and w.parent==quantityField().parent then out[#out+1]=w:GetText() end
    end
    return (table.concat(out,'|'):gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r',''))
end
local NOTE='Price check only, not a purchase.'
local function expect(typed,each,total,note)
    if typed then quantityField():SetText(typed) end
    local want='QUANTITY|AVG EACH|'..each..'|TOTAL|'..total..'|'..note
    assert(beside()==want, tostring(typed)..': '..beside())
end
"""


class PriceCheck(unittest.TestCase):
    """The Quantity box of bags and other single auctions, asked for by a player on 29 December 2026.
    It adds up the cheapest auctions and leaves the purchase alone: the server sells one per click."""

    def test_the_cheapest_auctions_are_added_up(self):
        run(BAGS + """
        assert(visible('6 available'))
        expect(nil,'50s','50s',NOTE)
        expect('3','50s','1g 50s',NOTE)
        expect('4','50s 25c','2g 1s',NOTE)
        expect('5','52s 20c','2g 61s',NOTE)
        expect('25','52s 20c','2g 61s','Only 5 can be bought out.\\n'..NOTE)
        expect('','-','—',NOTE)
        expect('0','-','—',NOTE)
        -- The order of the table is the player's own.
        local seller=label('SELLER').parent
        seller:Click()
        seller:Click()
        expect('4','50s 25c','2g 1s',NOTE)
        """)

    def test_an_uneven_average_is_marked_as_rounded(self):
        run(BAGS + """
        addAuction(71,5001,1,'Fifth')
        button('Refresh'):Click()
        run(1)
        answer()
        quantityField():SetText('6')
        assert(beside():find('AVG EACH|~',1,true),beside())
        """)

    def test_a_check_buys_nothing_and_buyout_still_takes_one(self):
        run(BAGS + """
        local request=lastCall('SendSearchQuery')
        local offer=F.Deals.browseOffer
        quantityField():SetText('4')
        assert(F.Deals.browseOffer==offer and offer.qty==1 and offer.cost==5000)
        assert(not lastCall('PlaceBid') and not T.op and lastCall('SendSearchQuery')==request)
        button('Buyout'):Click()
        assert(T.op.qty==1 and T.op.cost==5000 and lastCall('PlaceBid')[3]==5000)
        T.onItemBought(T.op.auctionID)
        UI.refreshHousePage()
        assert(F.Engine.spent==5000)
        -- The list is old after a purchase, so there is nothing to add up until Refresh.
        expect(nil,'-','—',NOTE)
        for i,a in ipairs(auctions) do if a==bag then table.remove(auctions,i) break end end
        button('Refresh'):Click()
        run(1)
        answer()
        assert(quantityField():GetText()=='4')
        expect(nil,'52s 75c','2g 11s',NOTE)
        """)

    def test_ignored_sellers_are_left_out(self):
        run(BAGS + """
        F.Sellers.set('First',true)
        expect('2','55s 50c','1g 11s',NOTE)
        expect('3','55s 50c','1g 11s','Only 2 can be bought out.\\n'..NOTE)
        """)

    def test_auctions_without_a_buyout_have_no_price_to_add_up(self):
        run(BAGS + """
        for i=#auctions,1,-1 do if auctions[i].buyout>0 then table.remove(auctions,i) end end
        button('Refresh'):Click()
        run(1)
        answer()
        assert(visible('1 available'))
        expect('5','-','—',NOTE)
        """)

    def test_only_single_auctions_have_the_note(self):
        run(BAGS + """
        quantityField():SetText('4')
        button('Back'):Click()
        assert(not visible(NOTE))
        addItem(72,'Runecloth',8,'commodity')
        addAuction(72,100,20)
        input:SetText('Runecloth')
        search:Click()
        browseAnswer()
        label('Runecloth').parent:Click()
        run(1)
        answer()
        assert(quantityField():GetText()=='1' and not visible(NOTE) and button('Buy (2 clicks)'))
        button('Back'):Click()
        input:SetText('Bag')
        search:Click()
        browseAnswer()
        label('Runecloth Bag').parent:Click()
        run(1)
        answer()
        expect(nil,'50s','50s',NOTE)
        """)


class ListingControls(unittest.TestCase):
    def test_partial_pages_wait_for_throttle_and_do_not_create_partial_orders(self):
        run(BUY + """
        addItem(71,"Copper Ore",8,"commodity")
        addAuction(71,101,2)
        input:SetText("Ore")
        search:Click()
        browseAnswer()
        label("Copper Ore").parent:Click()
        local full,asked=false,0
        C_AuctionHouse.HasFullCommoditySearchResults=function() return full end
        C_AuctionHouse.RequestMoreCommoditySearchResults=function(id) assert(id==71) asked=asked+1 end
        throttleReady=false
        answer()
        assert(F.Deals.search.waitPage and asked==0 and not F.Deals.browseOffer)
        run(0.5)
        assert(asked==0 and not lastCall("StartCommoditiesPurchase"))
        throttleReady=true
        run(0.5)
        assert(asked==1 and not F.Deals.browseOffer)
        answer()
        assert(asked==1 and not F.Deals.browseOffer)
        addAuction(71,110,4)
        full=true
        fire("COMMODITY_SEARCH_RESULTS_ADDED",71)
        assert(not F.Deals.search and visible("6 available"))
        quantityField():SetText("5")
        assert(F.Deals.browseOffer.cost==532 and not lastCall("StartCommoditiesPurchase"))
        """)

    def test_missing_page_disables_trade_and_allows_refresh(self):
        run(ORE + """
        label("Copper Ore").parent:Click()
        C_AuctionHouse.HasFullCommoditySearchResults=function() return false end
        C_AuctionHouse.RequestMoreCommoditySearchResults=function() return false end
        answer()
        assert(not F.Deals.search and not F.Deals.browseOffer)
        assert(visible("Incomplete results. Press Refresh to try again."))
        assert(not button("Buy"):IsEnabled() and button("Refresh"):IsEnabled())
        C_AuctionHouse.HasFullCommoditySearchResults=function() return true end
        button("Refresh"):Click()
        run(1)
        answer()
        assert(F.Deals.browseOffer.cost==16 and not T.op)
        """)

    def test_every_price_the_quantity_buys_from_is_lit(self):
        run(BUY + """
        addItem(71,'Copper Ore',8,'commodity')
        for i=1,20 do addAuction(71,100+i,2) end
        input:SetText('Ore')
        search:Click()
        browseAnswer()
        label('Copper Ore').parent:Click()
        answer()
        for _,w in ipairs(widgets) do
            local entry=rawget(w,'entry')
            if entry and entry.through then
                w.selected.SetAlpha=function(self,alpha) self.strength=alpha end
            end
        end
        -- What the page shows: 1 for a price bought whole, 0.5 for one bought in part, 0 for the rest.
        local function lit()
            local out,first={},nil
            for _,w in ipairs(widgets) do
                local entry=rawget(w,'entry')
                if entry and entry.through and w:IsVisible() then
                    first=math.min(first or 999,entry.through)
                    local on=w.selected:IsShown()
                    assert(on==w.selectedMark:IsShown())
                    out[entry.through/2]=on and w.selected.strength or 0
                end
            end
            local text={}
            for i=first/2,20 do if out[i] then text[#text+1]=out[i] end end
            return table.concat(text,' '),first/2
        end
        local function starts(expected,from,why)
            local text,first=lit()
            assert(text:sub(1,#expected)==expected and first==from,why..': '..text..' from '..first)
        end
        quantityField():SetText('6')
        starts('1 1 1 0 0',1,'three prices')
        quantityField():SetText('1')
        starts('0.5 0 0',1,'one unit of two')
        quantityField():SetText('7')
        starts('1 1 1 0.5 0',1,'the last one in part')
        quantityField():SetText('')
        starts('0 0 0',1,'no quantity')
        quantityField():SetText('99')
        starts('0 0 0',1,'more than there is')
        quantityField():SetText('33')
        local text,first=lit()
        assert(first>1 and text:find('1 0.5 0',1,true),'the last price bought from is in view: '..text)
        for _,w in ipairs(widgets) do
            local entry=rawget(w,'entry')
            if entry and entry.through and w:IsVisible() then w.parent.scripts.OnMouseWheel(w.parent,1) break end
        end
        local _,above=lit()
        UI.refreshHousePage()
        assert(above<first and select(2,lit())==above, 'the player may scroll away from it')
        quantityField():SetText('4')
        starts('1 1 0',1,'back at the top')
        """)

    def test_same_price_group_buys_and_books_one_auction(self):
        run(LISTINGS.replace("input:SetText('Hatchet')", """
        addAuction(71,7900,1,'First')
        addAuction(71,7900,1,'First')
        input:SetText('Hatchet')
        """) + TIP + """
        assert(visible('5 available') and lot(cheap.id).entry.count==3)
        local row=lot(cheap.id)
        row:GetScript('OnEnter')(row)
        assert(read():find('Available = 3',1,true) and read():find('Buyout = 79s',1,true),read())
        local other=lot(second.id)
        other:GetScript('OnEnter')(other)
        assert(read():find('Buyout = 80s',1,true) and read():find('Next bid = 43s',1,true),read())
        assert(read():find('Seller = Second',1,true) and not read():find('79s',1,true),read())
        row:Click()
        assert(F.Deals.browseOffer.qty==1 and F.Deals.browseOffer.cost==7900)
        button("Buyout"):Click()
        assert(T.op.qty==1 and T.op.cost==7900 and T.op.auctionID==cheap.id)
        T.onItemBought(cheap.id)
        local j=F.Engine.char().journal
        assert(j[#j].qty==1 and j[#j].amount==7900 and F.Engine.spent==7900)
        """)

    def test_hover_follows_quantity_and_changed_quote_without_extra_searches(self):
        run(BUY + TIP + """
        function GameTooltip:SetItemByID(id) self:SetHyperlink(link(id)) end
        addItem(71,'Copper Ore',8,'commodity')
        addAuction(71,101,2)
        addAuction(71,110,4)
        input:SetText('Ore')
        search:Click()
        browseAnswer()
        label('Copper Ore').parent:Click()
        answer()
        local request=lastCall('SendSearchQuery')
        local level
        for _,w in ipairs(widgets) do
            if w:IsVisible() and rawget(w,'entry') and w.entry.through==6 then level=w end
        end
        level:GetScript('OnEnter')(level)
        assert(read():find('Price each = 1s 10c',1,true) and read():find('Running total = 6s 42c',1,true),read())
        assert(not read():find('Your order',1,true),read())
        quantityField():SetText('3')
        assert(read():find('Estimated total = 3s 12c',1,true) and read():find('Quantity = 3',1,true),read())
        button("Buy (2 clicks)"):Click()
        fire("COMMODITY_PRICE_UPDATED",100,300)
        UI.refreshHousePage()
        assert(read():find("Final total = 3s",1,true) and read():find("Avg each = 1s",1,true),read())
        assert(not read():find("3s 12c",1,true),read())
        assert(request==lastCall('SendSearchQuery') and not lastCall('ConfirmCommoditiesPurchase'))
        """)

    def test_select_individual_buyout_and_return_to_search(self):
        run(LISTINGS + """
        assert(visible('3 available') and visible('Medium') and visible('Long'))
        assert(lot(cheap.id) and lot(second.id) and lot(bidOnly.id) and not lot(4))
        assert(F.Deals.browseOffer.cost==7900)
        lot(second.id):Click()
        assert(visible('Next bid 43s') and button('Bid'):IsEnabled())
        local selected=F.Deals.browseOffer
        assert(selected.cost==8000 and selected.lots[1].auctionID==second.id)
        assert(not lastCall('PlaceBid'))
        button('Buyout'):Click()
        local purchase=assert(lastCall('PlaceBid'))
        assert(purchase[2]==second.id and purchase[3]==8000)
        assert(T.op.qty==1 and T.op.auctionID==second.id)
        local request=lastCall('SendBrowseQuery')
        button('Back'):Click()
        assert(lastCall('SendBrowseQuery')==request and input:GetText()=='Hatchet')
        assert(visible('Rusty Hatchet') and not visible('Back') and T.op.state=='awaiting')
        """)

    def test_bid_only_row_requires_explicit_bid_and_records_actual_amount(self):
        run(LISTINGS+"""
        lot(bidOnly.id):Click()
        assert(not button('Buyout'):IsEnabled() and not F.Deals.browseOffer)
        local bid=button('Bid')
        local amount=editBoxes(bid.parent)
        amount:SetText('31s')
        assert(not bid:IsEnabled())
        amount:SetText('34s 2c')
        bid:Click()
        assert(not lastCall('PlaceBid') and button('Confirm bid'))
        amount:SetText('35s')
        assert(button('Bid') and not lastCall('PlaceBid'))
        bid:Click()
        bid:Click()
        local sent=assert(lastCall('PlaceBid'))
        assert(sent[2]==bidOnly.id and sent[3]==3500)
        assert(F.Engine.char().bids[sent[2]].amount==3500 and not T.op)
        assert(not bid:IsEnabled() and not F.Deals.browseOffer)
        """)

    def test_invalid_money_and_expired_bid_confirmation_do_not_spend(self):
        run(LISTINGS+"""
        lot(bidOnly.id):Click()
        local bid=button('Bid')
        local amount=editBoxes(bid.parent)
        for _,value in ipairs({'43s10s','32scc','41s 1g','0.35999g','4g1g','1 33s'}) do
            amount:SetText(value)
            assert(not bid:IsEnabled(),value)
        end
        amount:SetText('0.45g')
        bid:Click()
        assert(button('Confirm bid'))
        now=now+11
        bid:Click()
        assert(not lastCall('PlaceBid') and button('Confirm bid'))
        now=now+60
        UI.refreshHousePage()
        assert(not bid:IsEnabled() and not lastCall('PlaceBid') and button('Bid'))
        """)

    def test_changed_listing_and_invalid_bid_never_use_a_different_auction(self):
        run(LISTINGS+"""
        lot(second.id):Click()
        local bid=button('Bid')
        local amount=editBoxes(bid.parent)
        amount:SetText('80s')
        assert(not bid:IsEnabled())
        amount:SetText('43s')
        bid:Click()
        second.buyout=8300
        bid:Click()
        button('Buyout'):Click()
        assert(not lastCall('PlaceBid') and not T.op)
        """)

    def test_ignored_seller_and_replaced_search_disable_both_actions(self):
        run(LISTINGS+"""
        F.Sellers.set('Second',true)
        lot(second.id):Click()
        assert(not button('Bid'):IsEnabled() and not button('Buyout'):IsEnabled())
        lot(cheap.id):Click()
        assert(button('Buyout'):IsEnabled())
        F.AH.noteItemSearch({itemID=12})
        UI.refreshHousePage()
        assert(not button('Buyout'):IsEnabled() and not F.Deals.browseOffer and not T.op)
        """)

    def test_quantity_levels_and_local_changes_preserve_search_and_sort(self):
        run(BUY+"""
        addItem(71,'Copper Ore',8,'commodity')
        addAuction(71,101,2)
        addAuction(71,110,4)
        addAuction(71,110,3)
        input:SetText('Ore')
        search:Click()
        browseAnswer()
        label('Copper Ore').parent:Click()
        answer()
        local last=lastCall('SendSearchQuery')
        assert(visible('9 available'))
        local level
        for _,w in ipairs(widgets) do
            if w:IsVisible() and rawget(w,'entry') and w.entry.through==9 then level=w end
        end
        assert(level.entry.count==7)
        level:Click()
        assert(quantityField():GetText()=='9' and F.Deals.browseOffer.cost==972)
        quantityField():SetText('3')
        assert(F.Deals.browseOffer.cost==312 and F.Deals.browseOffer.maxUnit==110)
        assert(last==lastCall('SendSearchQuery') and not lastCall('StartCommoditiesPurchase'))
        now=now+F.Deals.FRESH+1
        UI.refreshHousePage()
        assert(not F.Deals.browseOffer and not button('Buy'):IsEnabled())
        """)

class BuyNavigationTests(unittest.TestCase):
    def test_multiple_price_levels_purchase_with_private_order_and_no_automatic_confirmation(self):
        run(BUY + """
        addItem(71,'Copper Ore',8,'commodity')
        addAuction(71,16,2)
        addAuction(71,24,4)
        local existing={qty=4,max=15,resell=90}
        F.Shopping.orders['c:71']=existing
        input:SetText('Ore')
        search:Click()
        browseAnswer()
        label('Copper Ore').parent:Click()
        answer()
        local quantity=quantityField()
        quantity:SetText('4')
        local action=button('Buy (2 clicks)')
        local deal=assert(F.Deals.forPurchase('c:71','browse'))
        assert(deal.qty==4 and deal.cost==80 and deal.maxUnit==24 and #deal.lots==2)
        assert(action:IsEnabled() and not lastCall('StartCommoditiesPurchase'))
        action:Click()
        fire('COMMODITY_PRICE_UPDATED',20,80)
        UI.refreshHousePage()
        assert(T.op.state=='quoted' and not action:IsEnabled())
        action:Click()
        assert(not lastCall('ConfirmCommoditiesPurchase'))
        now=now+1
        UI.refreshHousePage()
        assert(action:IsEnabled())
        action:Click()
        assert(T.op.state=='awaiting' and lastCall('ConfirmCommoditiesPurchase')[3]==4)
        fire('COMMODITY_PURCHASE_SUCCEEDED')
        UI.refreshHousePage()
        local e=F.Engine.char().journal
        assert(not T.op and e[#e].qty==4 and e[#e].amount==80)
        assert(F.Shopping.orders['c:71']==existing and existing.qty==4)
        assert(not F.Deals.forPurchase('c:71','browse'))
        """)

    def test_malformed_or_raised_quote_never_confirms_or_leaves_an_order(self):
        for total in ('0', '-1', '16.5', '20', '0/0'):
            with self.subTest(total=total):
                run(ORE + """
                label('Copper Ore').parent:Click()
                answer()
                local action=button('Buy (2 clicks)')
                action:Click()
                fire('COMMODITY_PRICE_UPDATED',16,"""+total+""")
                UI.refreshHousePage()
                assert(not T.op and not next(F.Shopping.orders))
                assert(lastCall('CancelCommoditiesPurchase') and not lastCall('ConfirmCommoditiesPurchase'))
                assert(not F.Deals.searching() and not action:IsEnabled() and button('Refresh'):IsEnabled())
                """)

    def test_insufficient_gold_or_a_changed_spending_limit_cancels_the_quote(self):
        for edit in ("money=10", "F.db.settings.spendLimit=1;F.Engine.spent=9990"):
            with self.subTest(edit=edit):
                run(ORE + """
                local action=quoteCopper()
                """ + edit + """
                now=now+1
                UI.refreshHousePage()
                action:Click()
                assert(not T.op and lastCall('CancelCommoditiesPurchase'))
                assert(not lastCall('ConfirmCommoditiesPurchase'))
                """)

    def test_a_replaced_selection_or_quantity_cannot_reuse_a_delayed_check(self):
        run(ORE + """
        label('Copper Ore').parent:Click()
        local quantity=quantityField()
        assert(not quantity:IsEnabled())
        quantity:SetText('2')
        answer()
        assert(F.Deals.browseOffer.qty==2 and F.Deals.browseOffer.cost==32)
        now=now+1
        button('Refresh'):Click()
        assert(not F.Deals.browseOffer)
        button('Back'):Click()
        label('Iron Ore').parent:Click()
        answer()
        assert(not F.Deals.browseOffer and not T.op and visible('Loading auctions…'))
        """)

    def test_theme_keeps_favorite_focus_and_validation_outlines(self):
        run(BUY + """
        local theme=UI.theme
        local star
        for _,w in ipairs(widgets) do
            if w.kind=='Button' and w.parent==search.parent and w:GetText()=='' then star=w end
        end
        assert(star):Click()
        local b,s=input.ffField,star.ffSlice
        local function tint(self,r,g,b) self.tint={r,g,b} end
        b.ring.SetVertexColor,s.ring.SetVertexColor=tint,tint
        local function check(box,color)
            assert(box.ring:IsShown())
            for i=1,3 do assert(box.ring.tint[i]==color[i]) end
        end
        input:GetScript('OnEditFocusGained')(input)
        F.db.settings.accent='amber'
        theme.applyPreferences()
        check(b,theme.rgb.word)
        check(s,theme.rgb.coin)
        input:GetScript('OnEditFocusLost')(input)
        theme.fieldOutline(input,theme.rgb.red)
        theme.applyPreferences()
        check(b,theme.rgb.red)
        star:Click()
        check(s,theme.rgb.hair)
        """)

    def test_search_focus_and_scaling_keep_the_query_and_filters_live(self):
        run(BUY + """
        assert(input.ghost:IsShown())
        input:GetScript('OnEditFocusGained')(input)
        assert(not input.ghost:IsShown())
        input:SetText('Ore')
        input:GetScript('OnEditFocusLost')(input)
        assert(not input.ghost:IsShown())
        UI.theme.pixelRatio=function() return .85 end
        UI.theme.refreshEdges()
        button('Filter'):Click()
        toggle('Usable Only')
        settle()
        assert(query().searchString=='Ore' and input:GetText()=='Ore')
        """)

    def test_simple_shift_search_replaces_the_visible_query_and_restores_filters_on_exit(self):
        run(SIMPLE + """
        input:SetText('Silk')
        label('Armor').parent:Click()
        label('Cloth').parent:Click()
        label('Chest').parent:Click()
        button('Filter'):Click()
        local low,high,quality,minimum=editBoxes(filterPanel())
        low:SetText('25'); quality:SetText('4'); minimum:SetText('3')
        toggle('Usable Only')
        settle()
        button('Filter'):Click()
        local indicator=filterIndicator()
        assert(indicator:IsVisible())
        local before=A.browseSerial
        addAuction(71,16,5) -- the local scan still has only two
        copper:Click()
        assert(UI.win.view=='buy' and input:IsVisible() and input:GetText()=='Copper Ore')
        assert(not indicator:IsVisible() and not visible('Chest'))
        assert(A.browseSerial==before+1, 'a single new query')
        local q=query()
        assert(q.searchString=='Copper Ore' and #q.itemClassFilters==0 and #q.filters==0)
        assert(not q.minLevel and not q.maxLevel)
        browseAnswer()
        assert(buyRow(71).entry.count==7 and not UI.simpleState.selected)
        UI.win.show('sell'); UI.win.show('buy')
        assert(input:GetText()=='Silk' and visible('Chest') and indicator:IsVisible())
        button('Filter'):Click()
        assert(low:GetText()=='25' and quality:GetText()=='4' and minimum:GetText()=='3')
        assert(label('Usable Only').parent:GetChecked())
        search:Click()
        assert(#query().itemClassFilters==2 and query().itemClassFilters[1].inventoryType==5)
        """)

    def test_explicit_category_and_filter_changes_after_shift_search_survive_tab_switch(self):
        run(SIMPLE + """
        label('Weapons').parent:Click()
        copper:Click()
        input:SetText('Ore')
        search:Click()
        assert(#query().itemClassFilters==0)
        label('Trade Goods').parent:Click()
        label('Metal & Stone').parent:Click()
        button('Filter'):Click()
        toggle('Uncollected Only')
        settle()
        UI.win.show('sell'); UI.win.show('buy')
        assert(input:GetText()=='Ore' and visible('Metal & Stone') and filterIndicator():IsVisible())
        search:Click()
        local q=query()
        assert(#q.itemClassFilters==1 and q.itemClassFilters[1].subClassID==7)
        table.sort(q.filters)
        assert(table.concat(q.filters,',')=='1,6,7,8,9,10,11')
        """)

    def test_shift_lookup_bypasses_favorites_and_ignores_a_replaced_reply(self):
        run(SIMPLE + """
        addItem(72,'Iron Ore',1,'commodity'); addAuction(72,17,1)
        local favorite
        for _,w in ipairs(widgets) do
            if w.kind=='Button' and w.parent==search.parent and w:GetText()=='' then favorite=w end
        end
        assert(favorite):Click()
        assert(not buyRow(71))
        copper:Click()
        C_AuctionHouse.SendBrowseQuery({searchString='Iron',sorts={},filters={},itemClassFilters={}})
        browseAnswer()
        assert(not buyRow(72))
        copper:Click()
        browseAnswer()
        assert(buyRow(71) and not F.db.settings.favorites['c:71'])
        UI.win.show('sell'); UI.win.show('buy')
        assert(not buyRow(71), 'previous favorites mode restored')
        """)

    SHIFT = """
    ChatFrameUtil={InsertLink=function() return false end}
    """ + BUY + """
    addItem(71,'Copper Ore',8,'commodity'); addAuction(71,16,2)
    input:SetText('Iron')
    local function sent() return lastCall('SendBrowseQuery') and query().searchString end
    """

    def test_shift_click_on_an_item_anywhere_searches_it(self):
        run(self.SHIFT + """
        input.HasFocus=function() return false end
        ChatFrameUtil.InsertLink(link(71))
        assert(input:GetText()=='Copper Ore', input:GetText())
        assert(sent()=='Copper Ore', tostring(sent()))
        browseAnswer()
        assert(label('Copper Ore'), 'the item is listed')
        addItem(72,'Iron Ore',8,'commodity')
        ChatFrameUtil.InsertLink(link(72))
        assert(input:GetText()=='Iron Ore' and sent()=='Iron Ore', 'the next click replaces it')
        """)

    def test_the_answer_to_a_shift_click_is_not_dropped_a_frame_later(self):
        run(self.SHIFT + """
        input.HasFocus=function() return false end
        deferText=true
        ChatFrameUtil.InsertLink(link(71))
        nextFrame()
        browseAnswer()
        assert(label('Copper Ore'),'the item is listed')
        """)

    def test_a_mixed_choice_of_rarities_is_not_reset_a_frame_later(self):
        run(BUY + """
        button('Filter'):Click()
        deferText=true
        local function flip(name) toggle(name); nextFrame() end
        flip('Poor'); flip('Common'); flip('Rare')
        local on={}
        for _,name in ipairs({'Poor','Common','Uncommon','Rare','Epic','Legendary'}) do
            on[#on+1]=label(name).parent:GetChecked() and 1 or 0
        end
        assert(table.concat(on)=='001011',table.concat(on))
        """)

    def test_shift_click_leaves_the_search_line_alone_when_another_field_took_the_link(self):
        run(self.SHIFT + """
        local before=sent()
        local function unchanged(why) assert(input:GetText()=='Iron' and sent()==before, why) end
        ChatFrameUtil.InsertLink('|cff71d5ff|Hspell:133:0|h[Fireball]|h|r')
        ChatFrameUtil.InsertLink('|cffffff00|Hachievement:6:0|h[Level 10]|h|r')
        unchanged('only items and pets are searched')
        ChatFrameUtil.GetActiveWindow=function() return {} end
        ChatFrameUtil.InsertLink(link(71))
        unchanged('a typed chat line takes the link')
        ChatFrameUtil.GetActiveWindow=nil
        local typed={HasFocus=function() return true end}
        MacroFrameText=typed
        ChatFrameUtil.InsertLink(link(71))
        unchanged('a typed macro takes the link')
        MacroFrameText=nil
        ProfessionsFrame={CraftingPage={RecipeList={SearchBox=typed}}}
        ChatFrameUtil.InsertLink(link(71))
        unchanged('the search of the professions takes the link')
        ProfessionsFrame=nil
        CommunitiesFrame={ChatEditBox=typed}
        ChatFrameUtil.InsertLink(link(71))
        unchanged('a typed community line takes the link')
        CommunitiesFrame=nil
        UI.win.show('sell')
        ChatFrameUtil.InsertLink(link(71))
        unchanged('not while the Buy page is hidden')
        """)

    def test_shift_click_on_a_stack_does_not_leave_the_split_window_open(self):
        run(self.SHIFT + """
        local later={}
        C_Timer={After=function(_,fn) later[#later+1]=fn end}
        StackSplitFrame={shown=false}
        function StackSplitFrame:IsShown() return self.shown end
        function StackSplitFrame:Hide() self.shown=false end
        ChatFrameUtil.InsertLink(link(71))
        StackSplitFrame.shown=true -- the game opens it when nobody took the link
        assert(#later>0)
        for _,fn in ipairs(later) do fn() end
        assert(not StackSplitFrame.shown and input:GetText()=='Copper Ore')
        -- One the player opened before the click is theirs.
        later,StackSplitFrame.shown={},true
        ChatFrameUtil.InsertLink(link(71))
        for _,fn in ipairs(later) do fn() end
        assert(StackSplitFrame.shown)
        """)

    def test_shift_click_keeps_a_gear_items_ending_and_a_pets_name(self):
        run(self.SHIFT + """
        addItem(20,'Northern Shortsword',10,'gear')
        ChatFrameUtil.InsertLink(link(20,'Northern Shortsword of Nature Protection'))
        assert(input:GetText()=='Northern Shortsword of Nature Protection', input:GetText())
        assert(sent()=='Northern Shortsword of Nature Protection')
        ChatFrameUtil.InsertLink('|cff0070dd|Hbattlepet:40:1:3:152:13:10:0x0|h[Bombay Cat]|h|r')
        assert(input:GetText()=='Bombay Cat' and sent()=='Bombay Cat', input:GetText())
        """)

    def test_simple_shift_click_while_typing_chat_does_not_change_buy(self):
        run(SIMPLE + """
        local inserted
        ChatFrameUtil={GetActiveWindow=function() return {} end,
            InsertLink=function(s) inserted=s; return true end}
        input:SetText('Iron')
        local before=A.browseSerial
        copper:Click()
        assert(inserted==link(71) and input:GetText()=='Iron' and A.browseSerial==before)
        """)

    def test_shift_lookup_cancels_the_previous_quote_without_confirming_it(self):
        run(SIMPLE + """
        addItem(72,'Iron Ore',1,'commodity'); addAuction(72,17,1)
        input:SetText('Iron')
        search:Click()
        browseAnswer()
        buyRow(72):Click()
        answer()
        local action=button('Buy (2 clicks)')
        action:Click()
        fire('COMMODITY_PRICE_UPDATED',17,17)
        assert(T.op and T.op.state=='quoted')
        copper:Click()
        assert(not T.op and lastCall('CancelCommoditiesPurchase') and not action:IsVisible())
        browseAnswer()
        assert(buyRow(71) and not buyRow(72))
        assert(not lastCall('ConfirmCommoditiesPurchase') and not lastCall('PlaceBid'))
        """)

    def test_shift_lookup_waits_for_the_server_without_unfiltered_retry(self):
        run(SIMPLE + """
        throttleReady=false
        local before=A.browseSerial
        copper:Click()
        assert(input:GetText()=='Copper Ore' and A.browseSerial==before)
        throttleReady=true
        fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        run(1)
        assert(A.browseSerial==before+1 and query().searchString=='Copper Ore')
        browseAnswer()
        assert(buyRow(71))
        """)

    def test_a_second_click_leaves_the_category_as_in_the_game(self):
        run(BUY + """
        local armor = label('Armor').parent
        armor:Click()
        label('Cloth').parent:Click()
        label('Chest').parent:Click()
        assert(#query().itemClassFilters==2)
        label('Chest').parent:Click() -- the slot is left, its armor type stays
        assert(#query().itemClassFilters>2 and visible('Chest'))
        label('Cloth').parent:Click() -- then the type, and Armor stays
        local all=query().itemClassFilters
        assert(not visible('Chest') and visible('Plate') and #all>20)
        armor:Click() -- and the category itself: All
        assert(not visible('Plate') and #query().itemClassFilters==0)
        -- A click on the open category leaves it from any depth.
        armor:Click()
        label('Cloth').parent:Click()
        label('Chest').parent:Click()
        armor:Click()
        assert(not visible('Plate') and #query().itemClassFilters==0)
        """)

    def test_category_expansion_sends_only_the_selected_branch(self):
        run(BUY + """
        input:SetText('Cloth')
        local goods = label('Trade Goods').parent
        assert(not visible('Cloth','FontString'))
        goods:Click()
        local cloth = label('Cloth').parent
        local group = query().itemClassFilters
        assert(#group==9)
        for i, sub in ipairs({1,5,6,7,8,9,12,10,11}) do
            assert(group[i].classID==7 and group[i].subClassID==sub)
        end
        goods:Click()
        assert(not cloth:IsVisible() and #query().itemClassFilters==0)
        goods:Click()
        assert(cloth:IsVisible() and #query().itemClassFilters==9)
        cloth:Click()
        local q=query()
        assert(q.searchString=='Cloth' and #q.itemClassFilters==1 and #q.filters==0)
        local entry=q.itemClassFilters[1]
        assert(entry.classID==7 and entry.subClassID==5 and entry.inventoryType==nil)
        label('Containers').parent:Click()
        assert(not cloth:IsVisible() and visible('Regular Bags'))
        label('Regular Bags').parent:Click()
        local bags=query().itemClassFilters
        assert(#bags==2 and bags[1].classID==1 and bags[1].subClassID==0 and bags[2].subClassID==1)
        label('All').parent:Click()
        assert(not visible('Regular Bags') and #query().itemClassFilters==0)
        assert(input:GetText()=='Cloth')
        """)

    def test_armor_uses_inventory_types_and_includes_robes(self):
        run(BUY + """
        label('Armor').parent:Click()
        label('Plate').parent:Click()
        local entries=query().itemClassFilters
        assert(#entries==11 and entries[1].inventoryType==nil)
        for i,slot in ipairs({1,3,5,6,7,8,9,10,28,20}) do
            local e=entries[i+1]
            assert(e.classID==4 and e.subClassID==4 and e.inventoryType==slot)
        end
        """)

    def test_chest_limits_cloth_to_chests_and_robes_until_it_is_left(self):
        run(BUY + """
        label('Armor').parent:Click()
        local cloth=label('Cloth').parent
        cloth:Click()
        local broader=query().itemClassFilters
        assert(#broader>2)
        label('Chest').parent:Click()
        local slots=query().itemClassFilters
        assert(#slots==2)
        for i,slot in ipairs({5,20}) do
            assert(slots[i].classID==4 and slots[i].subClassID==1 and slots[i].inventoryType==slot)
        end
        label('Chest').parent:Click()
        local restored=query().itemClassFilters
        assert(#restored==#broader)
        for i,entry in ipairs(restored) do
            assert(entry.classID==4 and entry.subClassID==1 and entry.inventoryType==broader[i].inventoryType)
        end
        """)

    def test_level_range_quality_shortcut_and_independent_checkboxes(self):
        run(BUY + """
        label('Trade Goods').parent:Click()
        label('Cloth').parent:Click()
        button('Filter'):Click()
        assert(not visible('Apply') and not visible('Reset'))
        local low,high,quality,minimum=editBoxes(filterPanel())
        low:SetText('15'); minimum:SetText('12'); high:SetText('34')
        quality:SetText('9')
        assert(quality:GetText()=='5' and not label('Epic').parent:GetChecked())
        quality:SetText('3')
        assert(not label('Uncommon').parent:GetChecked() and label('Rare').parent:GetChecked())
        toggle('Epic')
        assert(quality:GetText()=='', 'noncontiguous qualities have no minimum shortcut')
        toggle('Usable Only'); toggle('Uncollected Only')
        high.scripts.OnEnterPressed(high)
        local q=query()
        assert(not visible('Minimum quality') and q.minLevel==15 and q.maxLevel==34)
        assert(#q.itemClassFilters==1 and q.itemClassFilters[1].subClassID==5)
        table.sort(q.filters)
        assert(table.concat(q.filters,',')=='1,2,9,11')
        button('Filter'):Click()
        assert(minimum:GetText()=='12' and not label('Epic').parent:GetChecked())
        assert(label('Rare').parent:GetChecked() and label('Legendary').parent:GetChecked())
        low:SetText('8')
        low.scripts.OnEscapePressed(low)
        settle()
        assert(query().minLevel==8, 'Escape only closes the panel')
        button('Filter'):Click()
        assert(low:GetText()=='8')
        low:SetText(''); high:SetText(''); minimum:SetText(''); quality:SetText('0')
        toggle('Usable Only'); toggle('Uncollected Only')
        settle()
        q=query()
        assert(not q.minLevel and not q.maxLevel and #q.filters==0)
        assert(#q.itemClassFilters==1 and q.itemClassFilters[1].subClassID==5)
        """)

    def test_filters_are_searched_once_after_the_last_change_and_the_panel_stays_open(self):
        run(BUY + """
        button('Filter'):Click()
        local serial=A.browseSerial
        settle()
        assert(A.browseSerial==serial, 'opening the panel changes nothing')
        toggle('Poor'); toggle('Common')
        local low=editBoxes(filterPanel())
        low:SetText('2'); low:SetText('20')
        assert(A.browseSerial==serial, 'not a query for every click and digit')
        settle()
        assert(A.browseSerial==serial+1 and query().minLevel==20 and #query().filters==4)
        assert(visible('Minimum quality'), 'the panel stays open for the next change')
        toggle('Common')
        settle()
        assert(A.browseSerial==serial+2, 'and the next change is searched for')
        low:SetText('20')
        settle()
        assert(A.browseSerial==serial+2, 'the same filters are not searched for again')
        toggle('Poor')
        search:Click()
        serial=A.browseSerial
        assert(#query().filters==0 and not visible('Minimum quality'))
        settle()
        assert(A.browseSerial==serial, 'Search took the change along')
        """)

    def test_the_filter_panel_closes_on_a_click_elsewhere_and_keeps_the_change(self):
        run(BUY + """
        button('Filter'):Click()
        toggle('Usable Only')
        local box=filterPanel()
        box.IsMouseOver=function() return true end
        box.scripts.OnEvent(box,'GLOBAL_MOUSE_DOWN')
        assert(box:IsVisible(), 'a click inside')
        local over=false
        box.IsMouseOver=function() return false end
        button('Filter').IsMouseOver=function() return over end
        box.scripts.OnEvent(box,'GLOBAL_MOUSE_DOWN')
        assert(not box:IsVisible())
        settle()
        assert(query().filters[1]==Enum.AuctionHouseFilter.UsableOnly)
        button('Filter'):Click()
        assert(label('Usable Only').parent:GetChecked())
        """)

    def test_a_filter_change_does_not_close_the_item_the_player_opened(self):
        run(BUY + """
        addItem(71,'Copper Ore',8,'commodity')
        addAuction(71,100,5)
        input:SetText('Ore')
        search:Click()
        browseAnswer()
        button('Filter'):Click()
        toggle('Usable Only')
        label('Copper Ore').parent:Click()
        answer()
        local serial=A.browseSerial
        settle()
        assert(visible('Back') and visible('5 available') and A.browseSerial==serial, 'the item stays open')
        button('Back'):Click()
        run(1)
        assert(not visible('Back') and A.browseSerial==serial+1, 'the list is searched on the way back')
        assert(query().filters[1]==Enum.AuctionHouseFilter.UsableOnly)
        """)

    def test_an_impossible_level_range_keeps_the_last_good_one_and_says_why(self):
        run(BUY + """
        button('Filter'):Click()
        local low,high=editBoxes(filterPanel())
        local why='Minimum level exceeds maximum level'
        low:SetText('15'); high:SetText('30')
        settle()
        high:SetText('4')
        assert(not visible(why), 'the player may still be typing 40')
        high:SetText('40')
        settle()
        assert(query().maxLevel==40 and not visible(why))
        low:SetText('55')
        assert(visible(why))
        toggle('Usable Only')
        settle()
        assert(query().minLevel==15 and query().maxLevel==40, 'the last good range')
        assert(query().filters[1]==Enum.AuctionHouseFilter.UsableOnly, 'the other filters are kept')
        low.scripts.OnEnterPressed(low)
        assert(visible(why), 'Enter does not hide the reason')
        """)

    def test_empty_rarity_selection_never_sends_an_unfiltered_query(self):
        run(BUY + """
        button('Filter'):Click()
        for _, name in ipairs({'Poor','Common','Uncommon','Rare','Epic','Legendary'}) do toggle(name) settle() end
        assert(visible('Choose at least one rarity'))
        for _,call in ipairs(calls) do
            assert(call[1]~='SendBrowseQuery' or #call[2].filters>0, 'an unfiltered query')
        end
        assert(#query().filters==1 and query().filters[1]==Enum.AuctionHouseFilter.LegendaryQuality)
        """)

    def test_unavailable_item_class_does_not_break_local_preview_or_match_a_category(self):
        run(BUY + """
        addItem(71,'Copper Ore',8,'commodity')
        F.Scan.last={scope=F.Engine.scope(),at=now,stats={},groups={
            ['c:71']={id=71,rows={{unit=18,qty=4}}}
        }}
        C_AuctionHouse.SendBrowseQuery=nil
        C_Item.GetItemInfoInstant=function() error('lookup unavailable') end
        C_Item.IsItemDataCachedByID=function() error('cache unavailable') end
        label('All').parent:Click()
        assert(visible('Copper Ore'))
        label('Trade Goods').parent:Click()
        assert(not visible('Copper Ore') and visible('Filters unavailable'))
        """)

    def test_broad_server_page_cannot_fill_cloth_with_other_items(self):
        run(BUY + """
        addItem(71,'Linen Cloth',8,'commodity')
        addItem(72,'Copper Ore',8,'commodity')
        addAuction(71,12,10)
        addAuction(72,10,20)
        C_Item.GetItemInfoInstant=function(id)
            return id, '', '', '', 1, 7, id==71 and 5 or 7
        end
        label('Trade Goods').parent:Click()
        label('Cloth').parent:Click()
        browseAnswer()
        assert(visible('Linen Cloth') and not visible('Copper Ore'))
        label('Metal & Stone').parent:Click()
        browseAnswer()
        assert(not visible('Linen Cloth') and visible('Copper Ore'))
        """)

    def test_minimum_available_is_applied_locally_to_server_rows(self):
        run(ORE + """
        button('Filter'):Click()
        local _,_,_,minimum=editBoxes(filterPanel())
        minimum:SetText('4')
        settle()
        browseAnswer()
        assert(not visible('Copper Ore') and visible('Iron Ore'))
        more(); browseAnswer()
        assert(visible('Silver Ore') and not visible('Copper Ore'))
        """)

    def test_wheel_loads_pages_once_and_preserves_earlier_rows(self):
        run(ORE + """
        assert(visible('Iron Ore') and not visible('Silver Ore'))
        more(); more()
        assert(browsePendingNow())
        browseAnswer()
        assert(visible('Copper Ore') and visible('Gold Ore') and not visible('Tin Ore'))
        more(); browseAnswer()
        assert(visible('Copper Ore') and visible('Silver Ore') and visible('Tin Ore'))
        more()
        local count=0
        for _,call in ipairs(calls) do
            if call[1]=='RequestMoreBrowseResults' then count=count+1 end
        end
        assert(count==2 and not browsePendingNow())
        """)

    def test_edited_input_and_foreign_browse_invalidate_outstanding_replies(self):
        run(ORE + """
        input:SetText('Silver')
        input.scripts.OnEnterPressed(input)
        input:SetText('Gold')
        browseAnswer()
        assert(not visible('Silver Ore'))
        search:Click()
        C_AuctionHouse.SendBrowseQuery({searchString='Tin',sorts={},filters={},itemClassFilters={}})
        browseAnswer()
        assert(not visible('Tin Ore'), 'another browse replaced this search')
        search:Click()
        browseAnswer()
        assert(visible('Gold Ore') and not visible('Tin Ore'))
        """)

    def test_busy_house_defers_new_query_and_ignores_the_previous_reply(self):
        run(BUY + """
        addItem(71,'Copper Ore',8,'commodity'); addAuction(71,16,2)
        addItem(72,'Iron Ore',8,'commodity'); addAuction(72,17,2)
        input:SetText('Copper')
        search:Click()
        throttleReady=false
        input:SetText('Iron')
        search:Click()
        assert(query().searchString=='Copper')
        browseAnswer()
        assert(not visible('Copper Ore'))
        run(2)
        assert(not browsePendingNow())
        throttleReady=true
        fire('AUCTION_HOUSE_THROTTLED_SYSTEM_READY')
        run(1)
        assert(A.browseSerial==2 and query().searchString=='Iron')
        browseAnswer()
        assert(visible('Iron Ore') and not visible('Copper Ore'))
        """)

    def test_failed_next_page_preserves_rows_and_rejects_late_additions(self):
        run(ORE + """
        more()
        fire('AUCTION_HOUSE_BROWSE_FAILURE')
        assert(visible('The auction house is busy. Try again in a moment.'))
        assert(visible('Copper Ore') and visible('Iron Ore'))
        browseAnswer()
        assert(not visible('Silver Ore') and not visible('Gold Ore'))
        assert(A.browseSerial==1, 'a page failure must not restart the search')
        """)

    def test_unanswered_query_times_out_without_more_input_and_ignores_late_reply(self):
        run(BUY + """
        addItem(71,'Copper Ore',8,'commodity'); addAuction(71,16,2)
        input:SetText('Copper')
        search:Click()
        assert(visible('Search…'))
        run(F.Shopping.LOOKUP_TIMEOUT+3)
        assert(visible('The auction house is busy. Try again in a moment.'), 'request should time out while idle')
        browseAnswer()
        assert(not visible('Copper Ore'))
        search:Click()
        browseAnswer()
        assert(visible('Copper Ore'))
        """)

    def test_changing_row_restores_old_order_and_ignores_old_price_check(self):
        run(ORE + """
        assert(F.Shopping.order('c:71', 20, 2, 'Copper Ore'))
        local old=F.Shopping.orderEntry('c:71')
        label('Copper Ore').parent:Click()
        local check=button('Refresh')
        assert(F.Deals.search and F.Shopping.orderEntry('c:71')==old)
        button('Back'):Click()
        label('Iron Ore').parent:Click()
        assert(F.Shopping.orderEntry('c:71')==old)
        answer()
        assert(check:IsVisible() and not check:IsEnabled() and visible('Loading auctions…'))
        assert(not F.Deals.browseOffer)
        assert(not T.op and not lastCall('StartCommoditiesPurchase') and not lastCall('PlaceBid'))
        """)

    def test_price_check_started_before_the_next_page_can_finish_after_it(self):
        run(ORE + """
        more()
        label('Copper Ore').parent:Click()
        local action=button('Buy')
        assert(not F.Shopping.orderEntry('c:71') and F.Deals.search)
        browseAnswer()
        assert(action:IsVisible() and not F.Shopping.orderEntry('c:71'))
        answer()
        assert(not F.Shopping.orderEntry('c:71'))
        assert(action:IsEnabled() and action:GetText()=='Buy (2 clicks)')
        assert(not lastCall('StartCommoditiesPurchase') and not lastCall('PlaceBid'))
        """)

    def test_pagination_keeps_an_unchanged_quote_but_drops_a_repriced_row(self):
        run(ORE + """
        more()
        local action=quoteCopper()
        local quote=T.op
        browseAnswer()
        assert(not visible('Silver Ore') and action:IsVisible() and T.op==quote)
        assert(not lastCall('CancelCommoditiesPurchase'))
        fire('AUCTION_HOUSE_BROWSE_RESULTS_ADDED', {
            {itemKey={itemID=71,itemLevel=0,itemSuffix=0,battlePetSpeciesID=0},minPrice=14,totalQuantity=2}
        })
        assert(visible('Silver Ore') and not action:IsVisible() and not T.op and lastCall('CancelCommoditiesPurchase'))
        assert(not lastCall('ConfirmCommoditiesPurchase'))
        """)

    def test_category_change_cancels_the_quote_and_drops_the_selection(self):
        run(ORE + """
        local action=quoteCopper()
        more()
        assert(not browsePendingNow(), 'do not request more while an item is selected')
        label('Trade Goods').parent:Click()
        assert(not action:IsVisible() and not T.op and lastCall('CancelCommoditiesPurchase'))
        assert(not lastCall('ConfirmCommoditiesPurchase') and not lastCall('PlaceBid'))
        """)


class CountAfterBackTests(unittest.TestCase):
    PLANS = BUY + """
    addItem(90,'Plans: Copper Chain Vest',100,'item')
    addItem(91,'Plans: Rough Bronze Boots',100,'item')
    for i=1,24 do addAuction(90,500+i,1) end
    addAuction(91,700,3)
    fullScan()
    local function count()
        for _,w in ipairs(widgets) do
            local e=rawget(w,'entry')
            if e and e.id==90 and w:IsVisible() and not e.lot then return e.count end
        end
    end
    -- The item's own auctions, once some were bought after the list had counted them.
    local function open(left)
        for i=#auctions,1,-1 do
            if auctions[i].item==90 and left<24 then table.remove(auctions,i);left=left+1 end
        end
        label('Plans: Copper Chain Vest').parent:Click()
        answer();UI.refreshHousePage()
    end
    input:SetText('Plans')
    """

    def test_the_list_keeps_what_the_open_item_told(self):
        run(self.PLANS + """
        search:Click();browseAnswer()
        assert(count()==24,count())
        open(10)
        button('Back'):Click()
        assert(count()==10,count())
        run(3);UI.refreshHousePage()
        assert(count()==10,'and not the older number again: '..count())
        """)

    def test_another_browse_does_not_bring_the_last_scan_back(self):
        run(self.PLANS + """
        for i=1,6 do addAuction(90,900+i,1) end
        search:Click();browseAnswer()
        assert(count()==30,count())
        C_AuctionHouse.SendBrowseQuery({searchString='x',sorts={},filters={},itemClassFilters={}})
        local boots=label('Plans: Rough Bronze Boots').parent
        boots.scripts.OnClick(boots,'RightButton')
        assert(count()==30,'a new favorite draws the list again, and the last scan had 24: '..count())
        """)

    def test_an_item_that_fell_under_the_minimum_leaves_the_list(self):
        run(self.PLANS + """
        button('Filter'):Click()
        local _,_,_,minimum=editBoxes(filterPanel())
        minimum:SetText('20');settle()
        search:Click();browseAnswer()
        assert(count()==24,tostring(count()))
        open(10)
        button('Back'):Click()
        assert(count()==nil and visible('Plans: Copper Chain Vest')==nil)
        """)


class KeptAnswerTests(unittest.TestCase):
    """AH-01 of 28 December 2026: a look at another tab brought back the last scan's prices."""

    # The auction house has 226 scrolls from 210 copper; the deal found earlier takes 225 of them for 246 each.
    SCROLL = """
    F.db.settings.sniper=false
    addItem(71,'Scroll of Agility II',350,'commodity')
    addAuction(71,210,45); addAuction(71,255,180); addAuction(71,450,1)
    for id=72,75 do addItem(id,'Sample '..id,2,'commodity'); addAuction(id,400+id,9) end
    F.Deals.replace({},F.Engine.scope())
    fire('COMMODITY_SEARCH_RESULTS_UPDATED',71)
    assert(#F.Deals.list==1 and F.Deals.list[1].qty==225 and F.Deals.list[1].cost==55350)
    local function saved()
        for _,w in ipairs(widgets) do
            local text=w.kind=='FontString' and w:IsVisible() and w:GetText()
            if text and text:find('Saved prices • press Search to see live ones',1,true) then return true end
        end
        return false
    end
    local function rows()
        local out={}
        for _,w in ipairs(widgets) do
            local e=rawget(w,'entry')
            if e and e.values and w:IsVisible() and not e.lot then out[#out+1]=e.id..'='..e.price..'/'..e.count end
        end
        table.sort(out)
        return table.concat(out,' ')
    end
    local function away(key)
        UI.win.show(key or 'mine')
        run(1)
    end
    local function back()
        UI.win.show('buy')
        run(1)
    end
    """
    ALL = SCROLL + """
    search:Click(); browseAnswer(); run(1)
    assert(rows()=='71=210/226 72=472/9',rows())
    """

    def test_a_look_at_another_tab_keeps_the_live_prices(self):
        for text, shown in (("Scroll of Agility II", "71=210/226"), ("", "71=210/226 72=472/9")):
            with self.subTest(search=text):
                run(BUY + self.SCROLL + f"local text,shown='{text}','{shown}'" + """
                input:SetText(text)
                search:Click(); browseAnswer(); run(1)
                assert(rows()==shown,rows())
                local before=A.browseSerial
                for _,key in ipairs({'mine','sell','codex'}) do
                    away(key); back()
                    assert(rows()==shown,key..': '..rows())
                    assert(not saved())
                end
                assert(A.browseSerial==before,'and asks nothing again')
                """)

    def test_a_count_of_the_pages_loaded_so_far_says_so(self):
        run(BUY + self.SCROLL + """
        local class=A.browseClass
        A.browseClass=function(id) return id>=71 and id<=75 and 0 or class(id) end
        local function counts()
            local out={}
            for _,w in ipairs(widgets) do
                local text=w.kind=='FontString' and w:IsVisible() and w:GetText()
                if type(text)=='string' and text:find('^%d+%+?$') and rawget(w,'width')==30 then
                    out[#out+1]=text
                end
            end
            return table.concat(out,' ')
        end
        local function hint()
            for _,w in ipairs(widgets) do
                local text=w.kind=='FontString' and w:IsVisible() and w:GetText()
                if type(text)=='string' and text:find('scroll down to load the rest',1,true) then return true end
            end
            return false
        end
        search:Click(); browseAnswer(); run(1)
        assert(counts()=='2+',counts()); assert(hint())
        away(); back()
        assert(counts()=='2+',counts())
        for i=1,2 do
            for _,w in ipairs(widgets) do
                local e=rawget(w,'entry')
                if e and e.id==71 and w:IsVisible() then w.parent:GetScript('OnMouseWheel')(w.parent,-1); break end
            end
            if browsePendingNow() then browseAnswer() end
            run(1)
        end
        assert(A.browseFull() and counts()=='5',counts()); assert(not hint())
        """)

    def test_the_rest_of_the_pages_still_loads_after_another_tab(self):
        run(BUY + self.ALL + """
        away(); back()
        for _,w in ipairs(widgets) do
            local e=rawget(w,'entry')
            if e and e.id==71 and w:IsVisible() then w.parent:GetScript('OnMouseWheel')(w.parent,-1); break end
        end
        assert(browsePendingNow(),'the next page is asked for')
        away()
        browseAnswer()
        back()
        assert(rows()=='71=210/226 72=472/9 73=473/9 74=474/9',rows())
        """)

    def test_an_answer_that_comes_while_another_tab_is_open_is_not_lost(self):
        run(BUY + self.SCROLL + """
        search:Click()
        away()
        browseAnswer()
        back()
        assert(rows()=='71=210/226 72=472/9' and not saved(),rows())
        """)

    def test_a_search_that_failed_behind_another_tab_says_so(self):
        run(BUY + self.SCROLL + """
        search:Click()
        away()
        fire('AUCTION_HOUSE_BROWSE_FAILURE')
        back()
        assert(visible('The auction house is busy. Try again in a moment.'))
        """)

    def test_a_hidden_page_asks_for_nothing(self):
        run(BUY + self.ALL + """
        away()
        local before=#calls
        fire('AUCTION_HOUSE_BROWSE_RESULTS_ADDED',{})
        run(3)
        for i=before+1,#calls do
            assert(calls[i][1]~='SendBrowseQuery' and calls[i][1]~='RequestMoreBrowseResults',calls[i][1])
        end
        """)

    def test_saved_prices_are_named_as_such(self):
        run(BUY + self.SCROLL + """
        UI.housePage('buy')
        assert(rows()=='71=210/225' and saved(),'the lowest price of the deal, not its average: '..rows())
        search:Click(); browseAnswer(); run(1)
        assert(not saved())
        -- The text was changed and not searched for: the answer belongs to another search.
        input:SetText('Scroll')
        away(); back()
        assert(saved())
        """)

    def test_leaving_the_auction_house_drops_the_answer(self):
        for leave in ("away(); fire('AUCTION_HOUSE_CLOSED')", "fire('AUCTION_HOUSE_CLOSED')", "UI.win.hide()"):
            with self.subTest(leave=leave):
                run(BUY + self.ALL + leave + """
                run(1)
                fire('AUCTION_HOUSE_SHOW')
                run(1); back()
                assert(rows()~='71=210/226 72=472/9',rows())
                assert(not browsePendingNow())
                """)

    def test_a_lookup_from_simple_does_not_pass_its_answer_to_the_earlier_filters(self):
        run(BUY + self.SCROLL + """
        input:SetText('Scroll of Agility II')
        label('Weapons').parent:Click()
        browseAnswer(); run(1)
        UI.searchHouseItem('Scroll of Agility II')
        browseAnswer(); run(1)
        assert(rows()=='71=210/226',rows())
        away(); back()
        assert(rows()~='71=210/226','weapons are chosen again, and this answer had no filter')
        """)

    def test_a_filter_changed_just_before_leaving_is_searched_for_on_return(self):
        run(BUY + self.ALL + """
        button('Filter'):Click()
        toggle('Usable Only')
        local before=A.browseSerial
        away()
        settle()
        assert(A.browseSerial==before)
        back()
        assert(A.browseSerial==before+1 and #query().filters>0)
        """)


class LateNameTests(unittest.TestCase):
    """The game answers a search before it has loaded every item in it."""

    LATE = BUY + """
    addItem(71,'Copper Ore',8,'commodity') addAuction(71,16,2)
    addItem(858,'Lesser Healing Potion',20,'commodity') addAuction(858,30,5)
    assert(A.kindOf(858)=='commodity')
    items[858].cached=false
    local function arrive()
        items[858].cached=true
        fire('ITEM_DATA_LOAD_RESULT',858,true)
        UI.refreshHousePage()
    end
    search:Click();browseAnswer()
    """

    def test_a_row_gets_its_name_when_the_item_loads(self):
        run(self.LATE + """
        assert(visible('Copper Ore') and not visible('858') and visible('Loading item data…'))
        arrive()
        assert(visible('Lesser Healing Potion') and not visible('Loading item data…'))
        """)

    def test_an_open_item_gets_its_name_and_stays_open(self):
        run(self.LATE + """
        label('Loading item data…').parent:Click()
        assert(visible('Back') and visible('Loading item data…'))
        arrive()
        assert(visible('Back') and visible('Lesser Healing Potion') and not visible('Loading item data…'))
        button('Back'):Click()
        assert(visible('Lesser Healing Potion') and visible('Copper Ore'))
        """)
