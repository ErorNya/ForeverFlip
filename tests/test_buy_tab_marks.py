"""Own auctions without competitors, the sniper summary and the marks in the game's Buy tab."""

import unittest

from test_addon import SETUP, run

OWN = SETUP + '''local F=ForeverFlip
local T,UI=F.Trade,F.UI
-- a recipe only the player sells: the scan sees one unit and does not name sellers (of any lot)
addItem(70,'Recipe: Crispy Bat Wing',25,'item')
for i=#auctions,1,-1 do if auctions[i].owner=='Me' then table.remove(auctions,i) end end
addAuction(70,108000,1,'Unknown')
for _,a in ipairs(auctions) do a.owner='' end
-- the player's auction list is read when the auction house opens, before the scan
owned={{auctionID=9,itemKey={itemID=70},quantity=1,buyoutAmount=108000,status=0,timeLeftSeconds=7200}}
fire('OWNED_AUCTIONS_UPDATED')
fullScan()
'''

# A check of the player's auctions whose searches get no answer, and what My auctions says then.
SILENCE = '''
local function check()
    T.checkOwned() run(0.1) assert(F.Deals.search, 'a search was sent') run(11)
end
local function page()
    UI.show('auctions') UI.ownedSelected = T.owned[1].auctionID UI.refreshAuctions()
    local plain = UI.auctionTable.rows[1].cols[4]:GetText():gsub('|c%x%x%x%x%x%x%x%x', ''):gsub('|r', '')
    return plain, UI.auctionText:GetText()
end
'''


class OwnAuctionTests(unittest.TestCase):
    def test_item_only_the_player_sells_is_alone_without_a_search(self):
        run(OWN + '''assert(not F.Scan.last.ownersKnown)
        assert(T.ownedStatus(T.owned[1])=='alone')
        assert(T.checkOwned()==0,'no search for an item nobody else sells')''')

    def test_scan_naming_owners_counts_other_units(self):
        run(SETUP + '''local F=ForeverFlip;local T=F.Trade;fullScan();assert(F.Scan.last.ownersKnown)
        owned={{auctionID=6,itemKey={itemID=30},quantity=1,buyoutAmount=25000,status=0}}
        fire('OWNED_AUCTIONS_UPDATED');assert(T.ownedStatus(T.owned[1])~='alone','another seller lists it')''')

    def test_silence_after_a_scan_that_saw_only_yours_names_the_scan(self):
        # WoW Forever does not answer a search of an item nobody else sells: the player's auction
        # is shown as the only one, not as "no answer" (an in-game report). A lost reply looks the
        # same, so the page says what that rests on.
        run(OWN + SILENCE + '''F.Scan.last.at=now-1800
        check()
        local status,_,asOf,silent=T.ownedStatus(T.owned[1])
        assert(status=='alone' and silent and asOf==F.Scan.last.at, tostring(status)..' '..tostring(asOf))
        local column,note=page()
        assert(column=='Only yours?' and note:find('did not answer. The scan 30 min ago',1,true),column..note)''')

    def test_classic_and_simple_mode_do_not_state_it_as_a_fact_either(self):
        from test_classic_ui import classic, clean
        lua = classic()
        lua.execute(OWN.replace(SETUP, '') + SILENCE + '''F.Scan.last.at=now-1800
        check()
        local column,note=page()
        assert(column=='only yours?' and note:find('did not answer. The scan 30 min ago',1,true),column..note)
        assert(UI.common.ownedWord(T.owned[1])=='only yours?')
        T.prices[T.owned[1].key]={at=now,rows={}}
        local word,saleChance=UI.common.ownedWord(T.owned[1])
        assert(word=='only yours' and saleChance,'a search told it')''')
        clean(lua)

    def test_silence_alone_never_says_only_yours(self):
        # The scan saw another seller, or there was none: the reply may be lost.
        for scan in ('', 'F.Scan.last=nil'):
            with self.subTest(scan=scan or 'saw another seller'):
                run(SETUP + 'local F,UI=ForeverFlip,ForeverFlip.UI;local T=F.Trade' + SILENCE + '''
                fullScan();F.Scan.last.groups=nil -- the search path
                owned={{auctionID=6,itemKey={itemID=30},quantity=1,buyoutAmount=25000,status=0}}
                fire('OWNED_AUCTIONS_UPDATED');%s
                check()
                assert(T.ownedStatus(T.owned[1])=='no_answer',tostring(T.ownedStatus(T.owned[1])))
                local column,note=page()
                assert(column:find('No answer',1,true) and note:find('a full scan tells which',1,true),column..note)''' % scan)

    def test_silence_keeps_the_undercut_an_earlier_check_found(self):
        run(SETUP + 'local F,UI=ForeverFlip,ForeverFlip.UI;local T=F.Trade' + SILENCE + '''
        fullScan();F.Scan.last.groups=nil
        owned={{auctionID=6,itemKey={itemID=30},quantity=1,buyoutAmount=25000,status=0}}
        fire('OWNED_AUCTIONS_UPDATED')
        T.prices['i:30']={at=now,rows={{unit=20000,qty=1}}}
        assert(T.ownedStatus(T.owned[1])=='undercut')
        check()
        local status,cheapest=T.ownedStatus(T.owned[1])
        assert(status=='undercut' and cheapest==20000,tostring(status))''')

    def test_leaving_the_auction_house_answers_no_check(self):
        run(SETUP + 'local F,UI=ForeverFlip,ForeverFlip.UI;local T=F.Trade' + SILENCE + '''
        fullScan();F.Scan.last.groups=nil
        owned={{auctionID=6,itemKey={itemID=30},quantity=1,buyoutAmount=25000,status=0}}
        fire('OWNED_AUCTIONS_UPDATED');T.checkOwned();run(0.1);assert(F.Deals.search)
        fire('AUCTION_HOUSE_CLOSED')
        assert(not T.prices['i:30'] and not T.noAnswer['i:30'],'a check cut short tells nothing')''')

    def test_page_shows_only_yours(self):
        run(OWN + '''UI.show('auctions');UI.refresh()
        assert(UI.auctionTable.rows[1].cols[4]:GetText():find('Only yours',1,true))''')


class SummaryTests(unittest.TestCase):
    def test_sniper_figures_are_in_the_summary(self):
        run(SETUP + '''local F=ForeverFlip;enableBrowse();fullScan();F.db.settings.sniper=true
        F.Sniper.rounds,F.Sniper.items=3,900;F.UI.refresh()
        local s=F.UI.summary:GetText();assert(s:find('Sniper: 3 rounds',1,true) and s:find('Read 900',1,true),s)
        assert(not F.UI.status:GetText():find('sniper',1,true),F.UI.status:GetText())''')


class MarkTests(unittest.TestCase):
    def test_marks_in_the_auction_list_of_an_item(self):
        run(SETUP + '''local F=ForeverFlip;fullScan()
        local function row(data) local r=CreateFrame('Button');r.rowData=data;return r end
        local cheap=row({itemID=10,unitPrice=60,quantity=5,numOwnerItems=0})
        local dear=row({itemID=10,unitPrice=150,quantity=5,numOwnerItems=0})
        local asked=0
        local list={ScrollBox={GetFrames=function() asked=asked+1;return {cheap,dear} end}}
        AuctionHouseFrame.CommoditiesBuyFrame=CreateFrame('Frame');AuctionHouseFrame.CommoditiesBuyFrame.ItemList=list
        F.UI.frame:Hide() run(0.6) -- the game's Buy tab in view
        local UI=F.UI
        assert(asked>0,'the rows are listed with the game\\'s own GetFrames')
        assert(UI.markOf(cheap) and UI.markOf(cheap):IsShown(),'60c is below the 100c vendor price')
        assert(not UI.markOf(dear) or not UI.markOf(dear):IsShown())
        assert(rawget(cheap,'ffMark')==nil,'nothing is written into the rows of the game')''')

    def test_rows_under_forever_flips_page_are_not_walked(self):
        run(SETUP + '''local F,UI=ForeverFlip,ForeverFlip.UI;fullScan()
        local row=CreateFrame('Button');row.rowData={itemID=10,unitPrice=60,quantity=5,numOwnerItems=0}
        local walked=0
        AuctionHouseFrame.CommoditiesBuyFrame=CreateFrame('Frame')
        AuctionHouseFrame.CommoditiesBuyFrame.ItemList={ScrollBox={GetFrames=function() walked=walked+1;return {row} end}}
        run(2)
        assert(walked==0,'our page covers them: '..walked)
        F.UI.frame:Hide() run(0.6) -- the game's Buy tab in view
        assert(walked>0 and UI.markOf(row) and UI.markOf(row):IsShown(),'marked once the Buy tab is in view')''')

    def test_commodity_tiers_take_the_item_from_the_list_the_game_keeps_it_on(self):
        # The game's price tiers hold only quantity and unit price; the item ID is on the list
        # (AuctionHouseCommoditiesListMixin:SetItemID), not on the buy frame around it.
        run(SETUP + '''local F=ForeverFlip;fullScan()
        local function row(data) local r=CreateFrame('Button');r.rowData=data;return r end
        local cheap=row({unitPrice=60,quantity=5})
        local dear=row({unitPrice=150,quantity=5})
        local box={GetFrames=function() return {cheap,dear} end}
        AuctionHouseFrame=CreateFrame('Frame');AuctionHouseFrame:Show()
        local buy=CreateFrame('Frame');buy:Show();AuctionHouseFrame.CommoditiesBuyFrame=buy
        buy.ItemList={ScrollBox=box,itemID=10}
        F.UI.frame:Hide() run(0.6) -- the game's Buy tab in view
        assert(F.UI.markOf(cheap) and F.UI.markOf(cheap):IsShown(),'60c tier is below the 100c vendor price')
        assert(not F.UI.markOf(dear) or not F.UI.markOf(dear):IsShown())''')

    def test_rows_are_found_by_the_game_method_not_by_a_field(self):
        # A ScrollBox is a frame of the client, not a Lua table: a field read with rawget returns
        # nothing (a table with ScrollTarget is what the tests used to build) and the rows must be
        # found through GetFrames.
        run(SETUP + '''local F=ForeverFlip;fullScan()
        local row=CreateFrame('Button');row.rowData={itemID=10,unitPrice=60,quantity=5,numOwnerItems=0}
        local box={GetFrames=function() return {row} end}
        local calls=0
        box.GetScrollTarget=function() calls=calls+1 end
        F.UI.markRows(box,true,nil)
        assert(F.UI.markOf(row) and F.UI.markOf(row):IsShown(),'the row is marked')
        assert(calls==0,'the widget is not asked for fields')''')

    def test_the_item_list_marks_items_with_a_deal_and_walks_the_deals_once(self):
        run(SETUP + '''local F=ForeverFlip;fullScan()
        local rows, reads = {}, 0
        for i = 1, 20 do
            local row = CreateFrame('Button')
            row.elementData = { itemKey = { itemID = 5000 + i }, minPrice = 9e9, totalQuantity = 5 }
            rows[i] = row
        end
        rows[3].elementData.containsOwnerItem = true
        local counted = setmetatable({ key = 'i:5002' }, { __index = function(_, k)
            if k == 'id' then reads = reads + 1 return 5002 end
        end })
        F.Deals.list = { { id = 5001, key = 'i:5001' }, counted, { id = 5003, key = 'i:5003' } }
        F.UI.markRows({ GetFrames = function() return rows end }, false, nil, {})
        local function shown(i) local mark = F.UI.markOf(rows[i]) return mark ~= nil and mark:IsShown() end
        assert(shown(1) and shown(2), 'an item with a deal is marked whatever its lowest price')
        assert(not shown(3), 'not a row of the player\\'s own auctions')
        assert(not shown(4), 'nor an item without a deal at a high price')
        assert(reads <= 2, 'the deals are walked once for all the rows: ' .. reads)''')

    def test_a_price_at_the_limit_is_marked_and_one_copper_more_is_not(self):
        run(SETUP + '''local F=ForeverFlip;fullScan()
        local limit=F.Sniper.threshold(F.AH.keyFor(10),10,F.Data.market(F.db,F.Engine.scope()).history)
        local function row(price)
            local r=CreateFrame('Button');r.rowData={itemID=10,unitPrice=price,quantity=5,numOwnerItems=0};return r
        end
        local at,over=row(limit),row(limit+1)
        F.UI.markRows({GetFrames=function() return {at,over} end},true,nil)
        assert(F.UI.markOf(at) and F.UI.markOf(at):IsShown(),'the limit itself can hold a deal: '..limit)
        assert(not F.UI.markOf(over),'a copper more cannot')''')

    def test_the_off_switch_leaves_every_mark_hidden_once(self):
        # The marks of the game's Buy tab are repainted on a timer, so the switch must be seen by the
        # timer, not by a click: the auction house has to be shown for the timer to look at the rows.
        run(SETUP + '''local F=ForeverFlip;fullScan()
        local row=CreateFrame('Button');row.rowData={itemID=10,unitPrice=60,quantity=5,numOwnerItems=0}
        local box={GetFrames=function() return {row} end}
        AuctionHouseFrame=CreateFrame('Frame');AuctionHouseFrame:Show()
        AuctionHouseFrame.CommoditiesBuyFrame=CreateFrame('Frame');AuctionHouseFrame.CommoditiesBuyFrame:Show()
        AuctionHouseFrame.CommoditiesBuyFrame.ItemList={ScrollBox=box}
        F.UI.frame:Hide() run(0.6) -- the game's Buy tab in view
        local mark=F.UI.markOf(row)
        assert(mark and mark:IsShown(),'60c is below the 100c vendor price')
        F.db.settings.highlight=false
        run(1.2)
        assert(not mark:IsShown(),'hidden when the setting goes off')
        assert(F.UI.markOf(row)==nil,'and forgotten, not hidden again twice a second')''')


if __name__ == '__main__':
    unittest.main()
