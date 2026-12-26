"""One batch forecast through the real scan, a price check, and a posting."""
import unittest

from test_addon import SETUP, run


FULL = SETUP + """
enableTimeLeft()
local F=ForeverFlip
local D,M=F.Deals,F.Market
local scope,key='EU Normal-Alliance','c:10'
F.Engine.scope=function() return scope end
D.scope=scope
local s=F.db.settings
s.minProfit,s.minROI,s.resaleMinSales,s.resaleSeenOnly,s.capPaid=1,0,0,false,false
s.resaleDays=3
s.skipNeverSold=false
auctions={}
addAuction(10,1000,120)
addAuction(10,10000,300)
local function scan() now=now+901 F.db.lastScan=0 fullScan() end
scan()
for i=1,6 do M.recordSales(F.Data.market(F.db,scope).history[key],{[10000]=3},900,now) end
scan()
local h=F.Data.market(F.db,scope).history[key]
local d=D.get(key,'flip')
local book=F.Scan.last.saleBooks[key]
"""


class SaleChanceTests(unittest.TestCase):
    def test_calibrated_exit_is_compared_and_reused_on_check(self):
        run(FULL + """
        assert(book.units==420 and book.lots==2 and book.cheap==120)
        assert(d.qty==120 and d.exit==10000 and d.chanceParts.calibrated)
        assert(math.abs(d.saleChance-0.2453207747153194)<1e-10)
        assert(d.ev==M.dealExpected(d,d.saleChance))
        local g={key=key,id=10,kind='commodity',market=10000,rows={{unit=1000,qty=120},{unit=10000,qty=300}}}
        local fn=M.saleFromScan
        M.saleFromScan=function(item,price,qty,bought,...)
            assert(price~=d.exit or qty~=120 or bought~=120,'the checked winner was already priced')
            return fn(item,price,qty,bought,...)
        end
        local checked=assert(D.evaluate(g,nil,h,now))
        assert(checked.exit==d.exit and checked.saleChance==d.saleChance)
        assert(F.UI.dealSaleChance(checked,now)==d.saleChance)
        assert(F.DealFilter.parse("chance>20").late[1].field=="saleChance")
        """)

    def test_cached_until_inputs_change(self):
        run(FULL + """
        local count, fn = 0, M.saleChance
        M.saleChance=function(...) count=count+1 return fn(...) end
        local first = d.saleChance
        F.Trade.prices[key]={at=now+1,rows={{unit=500,qty=10000}}}
        M.recordSales(h,{[10000]=1500},3600,now+1)
        for i=1,20 do assert(D.dealSaleChance(d,now+i*3600)==first) end
        assert(count==0)
        d.exit=9500
        local p,_,parts=D.dealSaleChance(d,now)
        assert(count==1 and not parts.calibrated and p~=first and p==d.saleChance)
        local held=F.Engine.char().positions
        held[key]={qty=25}
        assert(D.dealSaleChance(d,now)<p and count==2)
        held[key]=nil
        d.exit=10000
        assert(D.dealSaleChance(d,now)==first and count==3)
        M.MAX_LISTING_HOURS=48
        p,_,parts=D.dealSaleChance(d,now)
        assert(count==4 and not parts.calibrated and parts.selling==48)
        assert(p==M.saleChance(book.history,10000,120,book.at,1,{ahead=0},nil,nil,48))
        M.MAX_LISTING_HOURS=24
        scan()
        assert(F.Scan.last.saleBooks[key]~=book)
        assert(D.dealSaleChance(d,now)~=first and d.ev==M.dealExpected(d,d.saleChance))
        """)

    def test_reload_keeps_only_the_frozen_inputs_of_saved_deals(self):
        run(FULL + """
        local S, first = F.Scan, d.saleChance
        local market = F.Data.market(F.db,scope)
        S.last.saleBooks['c:999']=book
        S.save()
        local saved=market.last
        assert(saved.saleBooks[key] and not saved.saleBooks['c:999'])
        M.recordSales(h,{[10000]=1500},3600,now+1)
        S.last=nil
        D.replace({},scope)
        assert(S.restore(scope))
        local restored=assert(D.get(key,'flip'))
        local expected=M.saleFromScan(book,10000,145,120)
        local count, fn=0,M.saleChance
        M.saleChance=function(...) count=count+1 return fn(...) end
        assert(D.dealSaleChance(restored,now)==first and restored.chanceParts.calibrated and count==0)
        F.Engine.char().positions[key]={qty=25}
        local p=D.dealSaleChance(restored,now)
        assert(count==1 and p==expected)
        assert(restored.ev==M.dealExpected(restored,p))
        assert(D.dealSaleChance(restored,now+50000)==p and count==1)
        S.save()
        market.last.saleBooks[key].counts=false
        S.last=nil
        D.replace({},scope)
        assert(S.restore(scope))
        restored=assert(D.get(key,'flip'))
        assert(D.dealSaleChance(restored,now)==p)
        restored.exit=9800
        assert(not D.dealSaleChance(restored,now) and not restored.ev and not restored.saleChance)
        """)

    def test_queue_counts_lots_past_the_tracked_prefix(self):
        run(FULL + """
        for i=1,320 do addAuction(10,10000,1) end
        addAuction(10,9500,10)
        scan()
        local updated=assert(F.Scan.last.saleBooks[key])
        assert(updated.lots==323 and updated.units==750 and updated.counts[9500]==10)
        local _,parts=M.saleFromScan(updated,10000,120,120)
        assert(parts.calibrated and parts.ahead==10)
        local _,held=M.saleFromScan(updated,10000,140,120)
        assert(not held.calibrated and held.ahead==10)
        """)

    def test_no_fit_for_other_house_kind_or_different_plan(self):
        run(FULL + """
        for _,k in ipairs({'c:10','i:10','g:10:#0'}) do
            for _,home in ipairs({scope,'Elsewhere-Alliance'}) do
                local b=M.saleBook(home,k,book.at,book.history,book.counts,2,10000,1)
                local p,parts=M.saleFromScan(b,10000,120,120)
                local use=home==scope and k:sub(1,1)~='g'
                assert((parts.calibrated or false)==use and p>=0 and p<=1)
                if k=='i:10' and use then
                    local base=M.saleChance(b.history,10000,120,book.at,1,{ahead=0})
                    local z=-0.958960339+0.341761356*math.log(base/(1-base))-0.306368304*math.log(120)
                        +0.358583498*math.log(420)+0.024938421*math.log(2)
                    assert(math.abs(p-1/(1+math.exp(-z)))<1e-10)
                end
                local _,small=M.saleFromScan(b,10000,3,3)
                assert(not small.calibrated and small.ahead==117)
            end
        end
        """)

    def test_an_undercut_and_a_resale_use_the_same_distribution(self):
        run(FULL + """
        for _,hours in ipairs({0, 0.25, 2, 8, 24, 48}) do
            local q={ahead=20}
            local tail=M.saleChance(h,10000,120,now,1,q,nil,nil,hours,true)
            assert(tail(0)==1)
            for _,qty in ipairs({1,3,7,120}) do
                local p=M.saleChance(h,10000,qty,now,1,q,nil,nil,hours)
                assert(tail(qty)==p and tail(qty)<=tail(qty-1))
            end
        end
        assert(M.rateTail(7,12,10,24,1,200)(0)==1)
        """)

    def test_save_limit_discards_repricing_cache_before_history(self):
        run(FULL + """
        local db, data=F.db,F.Data
        F.Scan.save()
        local saved=data.market(db,scope).last
        local first=saved.deals[1].saleChance
        local books=saved.saleBooks
        saved.saleBooks=nil
        local limit=data.countConstants(db)
        saved.saleBooks=books
        for i=1,1000 do books[key].counts[1000000+i]=1 end
        local n,lost=data.fitSave(db,nil,limit+100,limit)
        assert(n==data.countConstants(db) and lost==0 and not saved.saleBooks)
        assert(saved.deals[1].saleChance==first and data.market(db,scope).history[key])
        """)

    def test_missing_book_never_gets_a_new_probability_from_a_search(self):
        run(FULL + """
        local s=F.Scan.last
        s.saleBooks={}
        local first=d.saleChance
        local g={key=key,id=10,kind='commodity',market=10000,rows={{unit=1000,qty=120},{unit=10000,qty=300}}}
        M.recordSales(h,{[10000]=1500},3600,now+1)
        assert(D.dealSaleChance(d,now+2)==first)
        local checked=D.evaluate(g,nil,h,now+2)
        assert(not checked or not checked.saleChance or checked.saleChance==first)
        d.exit=9500
        assert(not D.dealSaleChance(d,now+2) and not d.ev)
        """)

    def after_loosening(self, sales, lots="", switch=""):
        """The resale of item 10 after a scan that asked for `sales` a day, found on a realm without
        a fitted exit: there only a resale that passed the checks had its Sale chance worked out."""
        return run(FULL.replace("EU Normal-Alliance", "Elsewhere-Alliance") + lots + """
        s.median=false
        D.replace({},scope)
        s.resaleMinSales=%s
        scan()
        local S=F.Scan
        """ % sales + switch + """
        local d=D.get(key,'flip')
        if not d then return nil end
        assert(D.dealSaleChance(d,now)==d.saleChance)
        return d.qty,d.exit,d.saleChance,d.ev,S.last.saleBooks[key].units
        """)

    LOOSEN = """
        assert(not D.get(key,'flip'))
        s.resaleMinSales=0
        S.onSettings(false,true)
        local n=0
        while S.repricing do S.step() n=n+1 assert(n<1000) end
        """

    def test_a_loosened_check_lists_deals_with_their_sale_chance(self):
        self.assertIsNone(self.after_loosening("1e6"))
        scanned = self.after_loosening("0")
        self.assertIsNotNone(scanned[2])
        self.assertEqual(self.after_loosening("1e6", switch=self.LOOSEN), scanned)

    def test_a_loosened_check_still_counts_lots_past_the_tracked_prefix(self):
        lots = "for i=1,320 do addAuction(10,10000,1) end addAuction(10,9500,10) "
        scanned = self.after_loosening("0", lots)
        self.assertEqual(scanned[4], 750)
        self.assertEqual(self.after_loosening("1e6", lots, self.LOOSEN), scanned)

    def test_a_loosened_check_does_not_trust_a_scan_with_unread_lots(self):
        switch = "S.last.unreadable=1 " + self.LOOSEN + """
        local d=D.get(key,'flip')
        assert(d and not d.saleChance and not S.last.saleBooks[key])
        if true then return end
        """
        self.assertIsNone(self.after_loosening("1e6", switch=switch))

    def test_a_deal_without_a_sale_takes_what_est_day_goes_by(self):
        run(FULL + """
        book.history={days=h.days} book.quote=nil
        local due,similar,asked=true,.3
        D.estimatesDue=function() return due end
        D.saleChanceOf=function(k,price,qty,_,queue)
            asked=k==key and price==d.exit and qty==d.qty and queue.ahead==0
            return similar,true
        end
        d.saleChance,d.forecast=nil,nil
        local p,approx=D.dealSaleChance(d,now)
        assert(asked and p==.3 and approx and not d.saleChance,'not kept while similar items are still read')
        due,similar=false,.4
        p,approx=D.dealSaleChance(d,now)
        assert(p==.4 and approx and d.saleChance==.4 and d.ev==M.dealExpected(d,.4))
        similar=.5
        assert(D.dealSaleChance(d,now)==.4,'the same until the next scan')
        d.saleChance=nil
        assert(D.dealSaleChance(d,now)==.5,'a dash is worked out again')
        """)

    def test_selected_post_duration_and_incomplete_journal_entries(self):
        run(FULL + """
        local q={ahead=0}
        local short=D.saleChanceOf(key,10000,120,now,q,2)
        local day=D.saleChanceOf(key,10000,120,now,q,24)
        assert(short<day and D.saleChanceOf(key,10000,120,now,q,2)==short)
        local A,c=F.Analytics,F.Engine.char()
        c.journal={}
        for i=1,A.CALIBRATION_MIN do
            local k='c:'..i
            table.insert(c.journal,{kind='post',key=k,qty=3,saleChance=.1,saleHours=2,at=now-10800})
            table.insert(c.journal,{kind='sell',key=k,qty=1,at=now-9000})
            table.insert(c.journal,{kind='sell',key=k,qty=3,at=now-60})
        end
        table.insert(c.journal,{kind='post',key=key,qty=1,saleChance=.9,at=now-500000})
        table.insert(c.journal,{kind='post',key=key,saleHours=2,saleChance=.9,at=now-500000})
        table.insert(c.journal,{kind='post',key=key,qty=2,saleHours=8,hours=2,saleChance=.9,at=now-500000})
        table.insert(c.journal,{kind='post',key=key,qty=2,saleHours=2,saleChance=2,at=now-500000})
        local result=assert(A.calibration(now))
        assert(result.n==A.CALIBRATION_MIN and result.observed==0)
        """)


if __name__ == "__main__":
    unittest.main()
