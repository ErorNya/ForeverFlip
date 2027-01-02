"""Retail sells one piece of gear at many item levels, each at its own price. The addon keeps them apart by the level in
the key ("g:81:@610"), and still reads what was saved before it did."""

import unittest

from test_addon import run

# A name such as "Oilskin Vest@610" gives a lot its item level: the link carries it, the shown name does not.
RETAIL = r"""
GetBuildInfo=function() return '12.1.7','71586','Dec 1 2026',120107 end
local F,U=ForeverFlip,ForeverFlip.Util
F.db.settings.autoVerify=false; F.db.settings.sniper=false
addItem(10,'Linen Cloth',100,'commodity')
addItem(81,'Oilskin Vest',2,'gear')
local function split(name)
    local words,level=name:match('^(.-)@(%d+)$')
    return words or name,tonumber(level) or 500
end
function link(id,name)
    local words,level=split(name or items[id].name)
    return '|cff1eff00|Hitem:'..id..'::::::::80:1484::1:1:'..level..'|h['..words..']|h|r'
end
unknownLevel=nil -- the level the game has not loaded yet
C_Item.GetDetailedItemLevelInfo=function(item)
    local n=type(item)=='number' and 500 or tonumber(tostring(item):match(':(%d+)|h%['))
    if n~=unknownLevel then return n,false,n end
end
local AH=C_AuctionHouse
local info,rows=AH.GetReplicateItemInfo,itemRows
AH.GetReplicateItemInfo=function(i)
    local out={info(i)}
    if out[1] then out[1]=split(out[1]) end
    return unpack(out,1,18)
end
AH.GetItemSearchResultInfo=function(key,i)
    local out={}
    for _,r in ipairs(rows(key.itemID)) do
        local level=tonumber(r.itemLink:match(':(%d+)|h%['))
        if (key.itemLevel or 0)==0 or key.itemLevel==level then
            r.itemKey={itemID=key.itemID,itemLevel=level,itemSuffix=0,battlePetSpeciesID=0}
            out[#out+1]=r
        end
    end
    return out[i]
end
AH.GetNumItemSearchResults=function(key)
    local n=0
    while AH.GetItemSearchResultInfo(key,n+1) do n=n+1 end
    return n
end
local LOW,HIGH='g:81:@610','g:81:@623'
local function history(key) return F.Data.market(F.db,F.Engine.scope()).history[key] end
"""
SCAN = RETAIL + """
addAuction(81,20000,1,'Seller','Oilskin Vest@610'); addAuction(81,30000,1,'Seller','Oilskin Vest@610')
addAuction(81,900000,1,'Seller','Oilskin Vest@623')
"""


class Keys(unittest.TestCase):
    def test_a_piece_is_named_by_its_level(self):
        run(RETAIL + """
        local key,kind=F.AH.keyFor(81,link(81,'Oilskin Vest@610'))
        assert(key==LOW and kind=='gear',key)
        assert(F.AH.keyFor(81,link(81,'Oilskin Vest@623'))==HIGH)
        assert(F.AH.keyFor(10)=='c:10')
        local item=U.parseKey(LOW)
        assert(item.id==81 and item.level==610 and item.name=='oilskin vest' and not item.suffix)
        assert(U.currentKey('g:81:@610:oilskin vest')==LOW)
        assert(F.AH.variant(item)=='@610')""")

    def test_a_level_the_game_has_not_loaded_waits(self):
        run(RETAIL + """unknownLevel=610
        assert(F.AH.keyFor(81,link(81,'Oilskin Vest@610'))==nil)
        assert(F.AH.keyFor(81,link(81,'Oilskin Vest@623'))==HIGH)
        unknownLevel=nil
        assert(F.AH.keyFor(81,link(81,'Oilskin Vest@610'))==LOW)""")

    def test_a_suffix_keeps_its_own_key(self):
        run(RETAIL + """
        local key=F.AH.keyFor(81,link(81,'Oilskin Vest of the Quickblade@610'))
        assert(key and not U.levelOf(key) and key:find('^g:81:'),key)""")

    def test_a_caged_pet_is_named_by_its_species(self):
        run(RETAIL + """addItem(82800,'Pet Cage',0,'item')
        local key=F.AH.keyFor(82800,'|cff0070dd|Hbattlepet:1155:25:3:1546:276:260:0000|h[Anubisath Idol]|h|r')
        assert(key=='i:82800:p1155',key)
        assert(F.AH.petOf({itemID=82800,battlePetSpeciesID=1155})==key)
        assert(not F.AH.petOf({itemID=82800,battlePetSpeciesID=0}))
        assert(U.parseKey(key).kind=='item' and U.parseKey(key).id==82800)
        assert(F.AH.variant(U.parseKey(key))=='p1155')""")

    def test_forever_never_asks_for_a_level(self):
        run("""local F,U=ForeverFlip,ForeverFlip.Util
        addItem(81,'Oilskin Vest',2,'gear')
        C_Item.GetDetailedItemLevelInfo=function() error('asked') end
        assert(not F.Compat.gearByLevel())
        local key=F.AH.keyFor(81,link(81))
        assert(key==U.key('gear',81,'Oilskin Vest') and not U.levelOf(key))
        assert(not U.wholeGear(key) and U.covering({[key]=1},key)==key)""")

    def test_the_level_is_shown_once_after_the_name(self):
        run(RETAIL + """local UI=F.UI
        local shown=UI.common.nameOf(LOW,link(81,'Oilskin Vest@610'))
        assert(shown:find('%[Oilskin Vest %(610%)%]'),shown)
        assert(UI.common.withLevel(LOW,shown)==shown)
        assert(UI.common.nameOf(HIGH):find('Oilskin Vest %(623%)'))
        assert(UI.common.nameOf('c:10'):find('Linen Cloth') and not UI.common.nameOf('c:10'):find('%('))
        local id,level,suffix=F.AH.versionOf(U.parseKey(HIGH))
        assert(id==81 and level==623 and suffix==0)""")


class Scans(unittest.TestCase):
    def test_each_level_has_its_own_price(self):
        run(SCAN + """fullScan()
        assert(history(LOW).scan.low==20000 and history(HIGH).scan.low==900000)
        assert(not history('g:81:#0') and not history('g:81:oilskin vest'))""")

    def test_a_raw_line_carries_the_level_and_reads_back(self):
        run(SCAN + """fullScan()
        local R,scope=F.Raw,F.Engine.scope()
        assert(R.fresh.rows:find('@610:Oilskin Vest',1,true),R.fresh.rows)
        ForeverFlipRaw={format=R.FORMAT,scans={R.fresh}}
        local scan=R.scansFor(scope)[1]
        local seen={}
        for line in (scan.rows..'\\n'):gmatch('(.-)\\n') do
            local r=R.parse(line)
            if r then seen[R.keyOf(r)]=(seen[R.keyOf(r)] or 0)+1 end
        end
        assert(seen[LOW]==2 and seen[HIGH]==1,tostring(seen[LOW])..' '..tostring(seen[HIGH]))
        local low=R.pricePoints(scope,81,'@610')
        assert(low[#low].unit==20000,'the other level is another item')
        local high=R.pricePoints(scope,81,'@623')
        assert(high[#high].unit==900000)""")

    def test_a_pet_line_carries_the_species(self):
        run(RETAIL + """
        local r=F.Raw.parse('82800,1,5000,0,0,0,0,i,p1155')
        assert(F.Raw.keyOf(r)=='i:82800:p1155',F.Raw.keyOf(r))
        assert(F.Raw.keyOf(F.Raw.parse('82800,1,5000,0,0,0,0,i,Pet Cage'))=='i:82800')""")

    def test_a_lot_whose_level_comes_late_is_not_priced_with_another(self):
        run(SCAN + """unknownLevel=610
        fullScan()
        -- The lots of one item are read in the order of the list, so those behind the waiting one wait too.
        assert(not next(F.Data.market(F.db,F.Engine.scope()).history),'no price without a level')
        assert(not F.Raw.fresh.rows:find('@500',1,true) and not F.Raw.fresh.rows:find('g,Oilskin Vest',1,true),
            F.Raw.fresh.rows)
        unknownLevel=nil; now=now+3600
        fullScan()
        assert(history(LOW).scan.low==20000 and history(HIGH).scan.low==900000)""")


class Lists(unittest.TestCase):
    def test_a_rule_without_a_level_holds_for_every_level(self):
        run(SCAN + """local S=F.Shopping
        local whole=U.key('gear',81,'Oilskin Vest')
        assert(U.wholeGear(whole) and U.wholeKey(LOW)==whole)
        F.db.shopping={[whole]={max=25000,qty=1,name='Oilskin Vest'}}
        assert(S.saved(LOW)==F.db.shopping[whole] and S.saved(HIGH)==F.db.shopping[whole])
        fullScan()
        history(LOW).days={{d=20000,min=20000,m=21000}}; history(HIGH).days={{d=20000,min=900000,m=900000}}
        local h=F.Data.market(F.db,F.Engine.scope()).history
        assert(S.lowestOf(whole,h,20000)==20000 and S.lowestOf(HIGH,h,20000)==900000)
        assert(S.lowestOf(whole,h,20001)==nil,'older than asked')
        F.db.shopping={[HIGH]={max=25000,qty=1}}
        assert(S.saved(HIGH) and not S.saved(LOW),'a rule for one level is for that level')""")

    def test_an_item_ignored_before_stays_so(self):
        run(RETAIL + """local S=F.Shopping
        F.db.ignored={}; S.block('g:81:#0','Oilskin Vest')
        assert(S.blocked(LOW) and S.blocked(HIGH))
        S.unblock(LOW); assert(not S.blocked(HIGH))""")

    def test_a_name_is_for_all_levels_and_a_link_for_its_own(self):
        run(RETAIL + """local S=F.Shopping
        local found
        S.find(link(81,'Oilskin Vest@610'),function(key) found=key end)
        assert(found==LOW,tostring(found))
        S.find('81',function(key) found=key end)
        assert(found==U.key('gear',81,'Oilskin Vest'),tostring(found))""")

    def test_an_id_of_an_item_the_game_loads_late_is_for_all_levels_too(self):
        run(RETAIL + """local S,keyFor=F.Shopping,F.AH.keyFor
        local loaded,found
        F.AH.keyFor=function(...) if loaded then return keyFor(...) end end
        S.find('81',function(key) found=key end)
        assert(not found and S.lookup)
        loaded=true; S.step()
        assert(found==U.key('gear',81,'Oilskin Vest'),tostring(found))""")

    def test_a_removed_rule_takes_its_offers_at_every_level(self):
        setup = SCAN + """local S,D=F.Shopping,F.Deals
        local whole=U.key('gear',81,'Oilskin Vest')
        local function offered(key) local d=D.get(key,'all'); return d and D.route(d,'shop') end
        assert(S.add(whole,25000,nil,'Oilskin Vest'))
        """
        run(setup + """fullScan()
        assert(offered(LOW),'listed under its level')
        S.remove(whole)
        assert(not offered(LOW),'the offer of a removed rule stayed')""")
        run(setup + """S.add(LOW,25000,nil,'Oilskin Vest')
        fullScan()
        S.remove(whole)
        assert(offered(LOW),'the rule for one level keeps its offer')""")

    def test_an_item_hidden_at_every_level_leaves_the_pages_at_once(self):
        run(SCAN + """local S,D=F.Shopping,F.Deals
        local whole=U.key('gear',81,'Oilskin Vest')
        S.add(whole,25000,nil,'Oilskin Vest')
        fullScan()
        assert(D.get(LOW,'all'))
        F.Sniper.putBack(LOW); F.Bids.offers[LOW]={}; F.Bids.offers['g:82:@610']={}
        S.block(whole,'Oilskin Vest')
        assert(not D.get(LOW,'all'),'its deal stayed on the list')
        for _,c in ipairs(F.Sniper.candidates) do assert(c.key~=LOW,'still waits for a check') end
        assert(not F.Bids.offers[LOW] and F.Bids.offers['g:82:@610'],'other items keep their bids')""")

    def test_a_way_chosen_before_holds_for_every_level(self):
        run(RETAIL + """local T=F.Trade
        local whole=U.key('gear',81,'Oilskin Vest')
        putBag(0,1,81,1,'Oilskin Vest@610')
        T.sellWay=function() return 'vendor',nil,{auctionUnits=0,vendorUnits=1} end
        local function offered() for _,v in ipairs(T.vendorSellList()) do if v.key==LOW then return true end end end
        assert(offered())
        F.db.routeChoice={[whole]='auction'}
        assert(T.routeChoice(LOW)=='auction' and not offered(),'the merchant took what was chosen for the auction house')
        T.setRouteChoice(HIGH,'vendor')
        assert(T.routeChoice(HIGH)=='vendor' and T.routeChoice(LOW)=='auction','a level can have its own')
        T.setRouteChoice(LOW,nil)
        assert(not T.routeChoice(LOW) and offered(),'the reset takes the old choice back')""")


class OldSaves(unittest.TestCase):
    def test_the_name_behind_the_level_goes_at_the_login_and_only_once(self):
        run(RETAIL + """local db=F.db
        db.levelKeys=nil
        local market=F.Data.market(db,F.Engine.scope())
        market.history['g:81:@610:oilskin vest']={days={{d=5,m=100}}}
        db.shopping={['g:81:@610:oilskin vest']={max=90,qty=1}}
        local c=F.Engine.char()
        c.positions['g:81:@610:oilskin vest']={qty=2,cost=500}
        c.journal[#c.journal+1]={key='g:81:@610:oilskin vest',kind='buy'}
        F.Data.adoptEndings(db)
        assert(db.levelKeys and market.history[LOW].days[1].m==100 and db.shopping[LOW].max==90)
        assert(c.positions[LOW].cost==500 and c.journal[#c.journal].key==LOW)
        assert(not market.history['g:81:@610:oilskin vest'])
        F.Data.adoptEndings(db)
        assert(c.positions[LOW].cost==500)""")

    def test_stock_saved_without_a_level_moves_to_the_level_in_the_bags(self):
        run(RETAIL + """local c=F.Engine.char()
        c.positions['g:81:#0']={qty=1,cost=777}
        c.journal[#c.journal+1]={key='g:81:#0',kind='buy'}
        unknownLevel=610
        putBag(0,1,81,1,'Oilskin Vest@610'); F.Trade.onBags()
        assert(c.positions['g:81:#0'],'a level not loaded yet moves nothing')
        unknownLevel=nil
        F.Trade.onBags()
        assert(c.positions[LOW] and c.positions[LOW].cost==777 and not c.positions['g:81:#0'])
        assert(c.journal[#c.journal].key==LOW)""")

    def test_a_listing_saved_without_a_level_is_not_booked_as_sold(self):
        run(RETAIL + """local c=F.Engine.char()
        c.listings[#c.listings+1]={key='g:81:#0',name='Oilskin Vest',price=20000,open=1,qty=1,at=now-60}
        owned={{auctionID=5,itemKey={itemID=81,itemLevel=610,itemSuffix=0,battlePetSpeciesID=0},
            itemLink=link(81,'Oilskin Vest@610'),status=0,quantity=1,buyoutAmount=20000,timeLeftSeconds=9000}}
        fire('OWNED_AUCTIONS_UPDATED')
        assert(#c.listings==1 and c.listings[1].key==LOW and c.listings[1].open==1,c.listings[1].key)""")


class Stock(unittest.TestCase):
    def test_materials_in_the_warband_bank_are_not_bought_again(self):
        # Crafting takes them from there, so they are as good as in the bank.
        run(RETAIL + """local C=F.Crafting
        C_Item.GetItemCount=function(id,bank,uses,reagent,account)
            assert(not uses,'charges are not units')
            return 3+(bank and 20 or 0)+(reagent and 100 or 0)+(account and 1000 or 0)
        end
        assert(C.have(10)==1123 and C.have(10,true)==3,C.have(10))
        assert(F.Compat.itemCount(10,true)==23,'what one character may carry leaves them out')
        GetBuildInfo=function() return '1.60.1','71619','Dec 9 2026',16001 end
        assert(C.have(10)==23,'WoW Forever has no such banks')""")


class Trades(unittest.TestCase):
    def test_a_purchase_for_every_level_is_stock_of_the_level_bought(self):
        run(SCAN + """local D,T=F.Deals,F.Trade
        local whole=U.key('gear',81,'Oilskin Vest')
        F.db.shopping={[whole]={max=25000,qty=1,name='Oilskin Vest'}}
        fullScan()
        D.verify(whole); answer()
        assert(T.buy(whole))
        local id=lastCall('PlaceBid')[2]
        fire('AUCTION_HOUSE_PURCHASE_COMPLETED',id)
        local c=F.Engine.char()
        assert(c.positions[LOW] and c.positions[LOW].qty==1,'under the level that was bought')
        assert(not c.positions[whole] and c.journal[#c.journal].key==LOW)
        assert(F.db.shopping[whole].qty==1,'a rule counts down only what My list bought')""")

    def test_a_sale_mail_goes_to_the_level_with_that_price(self):
        run(RETAIL + """local c=F.Engine.char()
        local function post(key,price)
            c.listings[#c.listings+1]={key=key,name='Oilskin Vest',price=price,open=1,qty=1,at=now-60}
            c.positions[key]={qty=1,cost=1000}
        end
        post(LOW,20000); post(HIGH,900000)
        F.Trade.onInvoice({item='Oilskin Vest',count=1,bid=900000,buyout=900000,cut=45000,deposit=0})
        local sold=c.journal[#c.journal]
        assert(sold.kind=='sell' and sold.key==HIGH,tostring(sold.key))
        assert(c.positions[LOW] and not c.positions[HIGH])""")

    def test_a_sale_mail_goes_to_the_quality_rank_with_that_price(self):
        # Two ranks of one reagent are two items with one name, and the mail gives the name alone.
        for order in ('rank(10,100) rank(11,300)', 'rank(11,300) rank(10,100)'):
            with self.subTest(order=order):
                run(RETAIL + """local c=F.Engine.char()
                local function rank(id,price)
                    c.listings[#c.listings+1]={key='c:'..id,name='Mycobloom',price=price,open=5,qty=5,at=now-60}
                    c.positions['c:'..id]={name='Mycobloom',qty=5,cost=price*4}
                end
                """ + order + """
                F.Trade.onInvoice({item='Mycobloom',count=5,bid=1500,cut=75})
                local sold=c.journal[#c.journal]
                assert(sold.key=='c:11' and sold.amount==1425 and sold.profit==225,sold.key..' '..sold.profit)
                assert(c.positions['c:10'].qty==5 and not c.positions['c:11'])
                assert(c.listings[1].open+c.listings[2].open==5)""")

    def test_a_returned_post_is_taken_off_the_rank_in_the_letter(self):
        run(RETAIL + """local c=F.Engine.char()
        for _,id in ipairs({10,11}) do
            c.listings[#c.listings+1]={key='c:'..id,name='Mycobloom',price=100,open=5,qty=5,deposit=50,at=now-60}
        end
        function GetInboxItemLink() return '|cffffffff|Hitem:11|h[Mycobloom]|h|r' end
        inbox={{sender='Auction House',subject='Auction expired: Mycobloom (5)',items=1}}
        fire('MAIL_SHOW');fire('MAIL_INBOX_UPDATE')
        F.Mail.record(1)
        assert(c.listings[1].open==5 and c.listings[2].open==0,c.listings[1].open)
        assert(c.journal[#c.journal].kind=='expired' and c.journal[#c.journal].key=='c:11')
        -- A rank posted elsewhere takes nothing off the one posted here.
        F.Trade.onFailedPost('Mycobloom',5,'|cffffffff|Hitem:12|h[Mycobloom]|h|r')
        assert(c.listings[1].open==5 and c.journal[#c.journal].key==nil)
        F.Trade.onFailedPost('Mycobloom',5)
        assert(c.listings[1].open==0,'a letter without a link goes by its name')""")


PACK = RETAIL + r"""
local S,M=F.Share,F.Market
local scope,e=F.Engine.scope(),S.enc
-- Ten days: the three newest from the site's own collection, the older seven filled from AzerothAuctions.
local function days(price,sold)
    local out={}
    for age=0,9 do out[#out+1]=table.concat({e(age),e(price-age),e(price),e(40),e(age<3 and sold or 0)},'.') end
    return table.concat(out,'/')
end
local at=now-600
F.db.markets={}
local text='FF3|'..scope..'|'..e(at)..'|'..table.concat({
    'c:10,'..e(130)..','..e(120)..','..e(40)..','..days(130,30)..'//fd.3',
    'g:81:@610,'..e(20000)..','..e(20000)..','..e(1)..','..e(0)..'.'..e(20000)..'.'..e(20000)..'.1.0',
    'g:81:@623,'..e(900000)..','..e(900000)..','..e(1)..',',
    'i:82800:p1155,'..e(5000)..','..e(5000)..','..e(1)..',',
},';')
ForeverFlipShared={scans={text},official={[scope]=at},revisions={[scope]='ab.01'}}
F.db.settings.shareReceive=true
assert(F.Raw.importCommunity()==1)
"""


class Packs(unittest.TestCase):
    def test_levels_and_pets_are_read(self):
        run(PACK + """
        assert(history(LOW).shared.m==20000 and history(HIGH).shared.m==900000)
        assert(history('i:82800:p1155').shared.m==5000)""")

    def test_a_filled_day_is_not_a_day_without_sales(self):
        run(PACK + """local h=history('c:10')
        assert(h.fd==math.floor(at/86400)-3,tostring(h.fd))
        local sales=M.dailySales(h,now,30,true)
        assert(sales and sales.days==3 and sales.units==90 and sales.perDay==30,sales and sales.days)
        h.fd=nil
        assert(M.dailySales(h,now,30,true).days==10,'without the tag seven days count as unsold')""")

    def test_filled_days_are_credited_where_they_are_drawn(self):
        run(PACK + """local h,UI=history('c:10'),F.UI
        local month=M.rangePrices(h,now,'month')
        assert(#month==10 and month[1].filled and not month[10].filled)
        local credit=UI.common.pastCredit(month)
        assert(credit=='Data: AzerothAuctions (azerothauctions.com)',credit)
        assert(not UI.common.pastCredit(month,8),'the last three days are our own')
        h.fd=nil
        assert(not UI.common.pastCredit((M.rangePrices(h,now,'month'))))""")

    def test_the_chart_names_the_source_without_a_hover(self):
        run(PACK + """local UI=F.UI
        fire('AUCTION_HOUSE_SHOW')
        UI.showHistory('c:10')
        local view
        for _,v in ipairs(UI.insights) do if v.window then view=v end end
        assert(view and view.range=='month' and view.credit:IsShown())
        assert(view.credit:GetText()=='Data: AzerothAuctions (azerothauctions.com)',view.credit:GetText())
        history('c:10').fd=nil
        UI.showHistory('g:81:@610'); UI.showHistory('c:10')
        assert(not view.credit:IsShown(),'our own days need no credit')""")

    def test_the_mark_of_filled_days_survives_a_reload(self):
        run(PACK + """local before=history('c:10').fd
        F.Data.packHistory(history('c:10'))
        assert(before and history('c:10').fd==before)
        F.Data.chunkHistories(F.db); F.Data.openChunks(F.db); F.Data.openHistories(F.db)
        assert(history('c:10').fd==before)
        assert(history(LOW).shared.m==20000 and history('i:82800:p1155').shared.m==5000)""")

    def test_a_key_that_is_no_level_is_refused(self):
        run(RETAIL + """local S=F.Share
        local head='FF3|'..F.Engine.scope()..'|'..S.enc(now-600)..'|'
        for _,key in ipairs({'g:81:@0','i:82800:p0','c:10:p5','g:81:@610x'}) do
            local snap=S.decode(head..key..',5k,5k,1,')
            assert(not snap or #snap.items==0,key)
        end""")


if __name__ == "__main__":
    unittest.main()
