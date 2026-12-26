"""Retention boundaries for shared history and scan/analytics caches."""

import unittest

from test_addon import SETUP, run


class CacheLifetimeTests(unittest.TestCase):
    def test_historical_only_shared_item_survives_scan_tidy_then_expires(self):
        run(SETUP + '''local F=ForeverFlip;local S=F.Share
        local snap=S.decode('FF3|'..F.Engine.scope()..'|'..S.enc(now-600)..'|c:99,0,0,0,1.2s.2s.a.1')
        assert(S.merge(snap,'Friend','import')==1)
        local history=F.Data.market(F.db,F.Engine.scope()).history
        local h=history['c:99'];assert(h and not h.scan and not h.shared)
        fullScan()
        assert(history['c:99']==h,'a current historical day survives scan tidy')
        assert(F.Scan.stale(h,now+15*86400),'history still expires after its retention window')''')

    def test_scan_groups_release_after_consumers_expire(self):
        run(SETUP + '''fullScan();local F=ForeverFlip;local last=F.Scan.last
        local listed,history=last.listed,F.Data.market(F.db,last.scope).history
        last.checkedGroups={['c:10']=last.groups['c:10']}
        local groups=last.groups
        now=last.at+300;F.Scan.step()
        assert(last.groups==groups and F.Trade.scanPrice('c:10'),'300-second boundary is usable')
        now=last.at+301;F.Scan.step()
        assert(not last.groups and not last.checkedGroups,'expired listing copies are released')
        assert(last.listed==listed and history['c:10'],'summary counts and market history remain')''')

    def test_kept_scan_rows_are_packed_and_price_the_same_after_a_preset_change(self):
        house = SETUP + '''local F,S,D=ForeverFlip,ForeverFlip.Scan,ForeverFlip.Deals
        addItem(31,'Wool Bag',900,'item')
        local odd=addAuction(31,700,3);odd.buyout=2000 -- 666.67 a bag
        addAuction(31,650,2,'Other')
        addItem(40,'Wool Cloth',300,'commodity')
        for i=1,45 do addAuction(40,250,2,i%3==0 and 'Seller' or 'Other'..i) end -- equal prices past 40 rows
        addAuction(40,120,4,'Cheap')
        addAuction(20,600,1,'Seller','Northern Shortsword of the Owl')
        fullScan()
        local function dump(rows)
          local out={}
          for i,r in ipairs(rows) do
            local names={}
            local list=r.owners or r.priceOwners and r.priceOwners.owners or {}
            for n,v in ipairs(list) do names[n]=tostring(v) end
            out[i]=string.format('%.17g/%.17g/%s/%s/%s',r.unit,r.qty,tostring(r.owner),
              r.owners and 'c' or r.priceOwners and 'p' or '-',table.concat(names,','))
          end
          return table.concat(out,';')
        end
        local before={}
        for k,g in pairs(S.last.profileGroups) do before[k]=dump(g.rows) end
        now=now+301
        '''
        reprice = '''
        F.db.settings.vendorMinProfit=1;F.db.settings.minProfit=1;F.db.settings.minROI=0
        S.onSettings(false,true)
        local n=0
        while S.repricing do S.step();n=n+1;assert(n<1000) end
        local out={}
        for _,d in ipairs(D.list) do
          for r in D.eachRoute(d) do out[#out+1]=table.concat({r.key,r.mode,r.qty,r.cost,r.profit},' ') end
        end
        table.sort(out)
        return table.concat(out,'\\n')'''
        packed = run(house + '''
        local n=0
        while not S.last.packed do S.step();n=n+1;assert(n<1000) end
        local count,tail=0,false
        for k,g in pairs(S.last.profileGroups) do
          assert(g.packedRows and not g.rows,k)
          local back=S.unpackGroup(g)
          assert(dump(back.rows)==before[k],k..': '..dump(back.rows)..' ~= '..before[k])
          assert(back.id==g.id and back.kind==g.kind and back.market==g.market)
          tail=tail or before[k]:find('/c/') ~= nil
          count=count+1
        end
        assert(count>=4 and tail,'items, gear, fractional prices and pooled sellers are packed')
        ''' + reprice)
        plain = run(house + '''
        S.last.packed=true
        for i=1,20 do S.step() end
        for k,g in pairs(S.last.profileGroups) do assert(g.rows and not g.packedRows) end
        ''' + reprice)
        self.assertTrue(packed)
        self.assertEqual(packed, plain)

    def test_rows_round_trip_through_packing(self):
        run('''local U=ForeverFlip.Util
        local rows={{unit=2000/3,qty=3,owner='Seller-Other Realm'},{unit=5,qty=1},
          {unit=7,qty=10,owner='A',owners={'A',false,'B'},auctionID=123456789012,band=2},
          {unit=9,qty=1,owner='C',priceOwners={owners={false}}}}
        local back=U.unpackRows(U.packRows(rows))
        assert(#back==4 and back[1].unit==2000/3 and back[1].owner=='Seller-Other Realm')
        assert(back[2].owner==nil and back[2].qty==1 and back[2].auctionID==nil and back[2].band==nil)
        assert(back[3].owners[1]=='A' and back[3].owners[2]==false and back[3].owners[3]=='B')
        assert(back[3].auctionID==123456789012 and back[3].band==2)
        assert(back[4].priceOwners.owners[1]==false and not back[4].owners)
        for i,r in ipairs(back) do
          local n,m=0,0
          for _ in pairs(r) do n=n+1 end
          for _ in pairs(rows[i]) do m=m+1 end
          assert(n==m,'the same fields: '..i)
        end
        assert(#U.unpackRows(U.packRows({}))==0)
        assert(U.packRows({{unit=1,qty=1,link='x'}})==nil,'a row with a link is kept as it is')
        assert(U.packRows({{unit=1,qty=1,owner='bad\\2name'}})==nil)
        assert(U.packRows({{unit=0/0,qty=1}})==nil)''')

    def test_old_price_checks_are_packed_and_read_back_the_same(self):
        run(SETUP + '''local F,T,U=ForeverFlip,ForeverFlip.Trade,ForeverFlip.Util
        local rows,gear={},{}
        for i=1,60 do rows[i]={unit=100+i,qty=i%4+1,auctionID=5000+i,owner='Seller'..(i%3),band=i%4} end
        rows[60].owners={'A',false}
        for i=1,30 do gear[i]={unit=100+i,qty=1,link='x'} end
        T.prices['c:10']={rows=rows,at=now}
        T.prices['g:20:x']={rows=gear,at=now-900}
        T.prices['c:11']={rows={{unit=5,qty=1}},at=now-900}
        local before=T.decoy({key='c:10'})
        T.packPrices(now)
        assert(rawget(T.prices['c:10'],'rows')==rows,'a fresh check stays as it is')
        now=now+601;T.packAt=0;T.packPrices(now)
        local check=T.prices['c:10']
        assert(rawget(check,'rows')==nil and type(rawget(check,'packedRows'))=='string')
        assert(rawget(T.prices['g:20:x'],'rows')==gear,'rows with links stay tables')
        assert(rawget(T.prices['c:11'],'rows'),'a one-lot answer is not worth packing')
        assert(T.decoy({key='c:10'})==before)
        local back=check.rows
        assert(#back==60 and rawget(check,'rows')==back and not rawget(check,'packedRows'))
        for i,r in ipairs(rows) do
          for _,f in ipairs({'unit','qty','auctionID','owner','band'}) do assert(back[i][f]==r[f],i..f) end
        end
        assert(back[60].owners[1]=='A' and back[60].owners[2]==false)
        T.packAt=0;T.packPrices(now+60)
        assert(rawget(check,'rows')==back,'read back a minute ago: kept open')
        T.packAt=0;T.packPrices(now+700)
        assert(rawget(check,'packedRows') and #check.rows==60)''')

    def test_hovered_items_do_not_fill_the_sale_chance_cache(self):
        run(SETUP + '''local F,D=ForeverFlip,ForeverFlip.Deals
        D.CHANCE_ITEMS=20
        for id=1,60 do addItem(5000+id,'Hovered '..id,100,'commodity') end
        local function items() local n=0 for _ in pairs(D.chanceCache) do n=n+1 end return n end
        for id=1,15 do D.saleChanceAt('c:'..(5000+id),200,now) end
        assert(items()==15)
        now=now+D.CHANCE_IDLE+1
        for id=16,60 do now=now+1;D.saleChanceAt('c:'..(5000+id),200,now) end
        assert(items()<=D.CHANCE_IDLE+D.CHANCE_ITEMS,'items no longer asked for are dropped: '..items())
        assert(not D.chanceCache['c:5001'] and not D.chanceCache['c:5020'])
        assert(D.chanceCache['c:5060'],'the newest stays')
        local s1=D.saleChanceAt('c:5060',200,now)
        local computed=D.chanceComputed
        assert(D.saleChanceAt('c:5060',200,now)==s1 and D.chanceComputed==computed,'a kept Sale chance is read back')''')

    def test_market_cache_refreshes_time_dependent_timing(self):
        run('''local F=ForeverFlip;local M=F.Market
        local h={scan={at=now,market=1000},flow={hours=24,sold={2,2,2,2},pairs=3,at=now,market=1000},
          t={w={1,1,1,1,1,1,1},wn={1,1,1,1,1,1,1},p={0.8,1,1.2,1},pn={2,2,2,2}}}
        F.Data.market(F.db,F.Engine.scope()).history['c:10']=h
        F.Analytics.refresh("manual"); F.Analytics.build()
        local first=F.Analytics.market(now)
        assert(F.Analytics.market(now+1)==first,'same-minute reads reuse the cache')
        local later=F.Analytics.market(now+6*3600)
        assert(later==first,'clock reads do not rebuild market lists')
        assert(later.liquid[1].timing.now==first.liquid[1].timing.now,'timing waits for an explicit update')
        F.Analytics.refresh("manual", now+6*3600); F.Analytics.build()
        local refreshed=F.Analytics.market(now+6*3600)
        assert(refreshed.liquid[1].timing.now==M.timing(h,now+6*3600).now,'manual timing update uses the requested time')''')


if __name__ == '__main__':
    unittest.main()
