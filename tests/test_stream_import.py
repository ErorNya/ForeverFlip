"""Memory bounds, retries and identity checks for the login price import."""

import pathlib
import sys
import tempfile
import unittest
from unittest.mock import patch

from test_addon import run, runtime
from test_login_import import BASE


class StreamImportTests(unittest.TestCase):
    def test_watchdog_releases_stalled_decode_and_merge_for_a_complete_retry(self):
        for method in ("decodeSome", "mergeSome"):
            with self.subTest(method=method):
                run(BASE + f'local method="{method}"\n' + '''
                local packed=ForeverFlipShared.scans
                local before=packed[1]
                local original=S[method]
                S[method]=function() return false end
                R.startImport()
                for i=1,20 do
                    now=now+20
                    R.step()
                    if not R.job then break end
                end
                assert(not R.job and not R.merging and F.Engine.message=="sync_retry")
                assert(not F.Data.held(packed) and packed[1]==before and not F.db.communitySignature)
                assert(not next(history))
                S[method]=original
                R.startImport()
                while R.job do R.step() end
                assert(history["c:1"].shared.m==101 and history["c:50"].shared.m==150)
                assert(#history["c:1"].days==1 and not F.Data.held(packed))
                ''')

    def test_english_and_russian_fallback_do_not_build_ukrainian_until_requested(self):
        run('''
        local T=ForeverFlip.Locale
        assert(not rawget(T,"uk") and T.text("saved")=="Saved.")
        GetLocale=function() return "ruRU" end
        T.apply()
        assert(T.current=="en" and not rawget(T,"uk") and T.text("Full scan")=="Full scan")
        GetLocale=function() return "ukUA" end
        T.apply()
        local words=rawget(T,"uk")
        assert(words and T.text("Full scan")==words["Full scan"] and BINDING_NAME_FOREVERFLIP_SCAN==words["Full scan"])
        T.apply("en")
        assert(T.text("Full scan")=="Full scan" and BINDING_NAME_FOREVERFLIP_SCAN=="Full scan")
        T.apply("uk")
        assert(T.uk==words and T.text("untranslated")== "untranslated")
        ''')

    def test_additional_borrower_keeps_the_input_and_equal_revision_sales_recheck_the_body(self):
        run(BASE + '''
        local pack=ForeverFlipShared
        local at=now-300
        pack.scans={scan(at)}
        pack.sales,pack.official,pack.revisions={[scope]="c:11,8,6o"},{[scope]=at},{[scope]="ab.01"}
        local token=F.Data.acquire(pack.scans,"replay")
        R.startImport()
        while R.job do R.step() end
        assert(pack.scans[1]==scan(at) and pack.sales[scope] and history["c:11"].community.s==8)
        F.Data.release(token,"replay")
        pack.sales[scope]="c:11,7,6o"
        R.startImport()
        while R.job do R.step() end
        assert(history["c:11"].community.s==7 and not pack.sales[scope] and #pack.scans[1]<#scan(at))
        ''')

    def test_hot_scan_schema_reopens_as_named_fields_after_warm_pack_save_and_interruption(self):
        run(BASE + '''
        local D,U=F.Data,F.Util
        local first=U.scanRow(now,120,{4,5},90,now-300)
        local second=U.scanRow(now,120,{6,7})
        first.low,first.recovered,first.source=100,false,"local"
        first.above[1],first.market=8,121
        assert(first[2]==121 and second.market==120 and second.above[1]==6 and not second.was)
        local entry={scan=first,units=5}
        history["c:1"]=entry
        assert(D.packWarm(entry))
        local reopened=entry.scan
        assert(reopened.market==121 and reopened.above[1]==8 and reopened.low==100)
        assert(reopened.source=="local" and reopened.recovered==false and not reopened[8])
        entry.scan=first
        D.chunkHistories(F.db)
        D.openChunks(F.db)
        local loaded=history["c:1"].scan
        assert(loaded.was==90 and loaded.wasAt==now-300 and loaded.above[1]==8 and loaded.low==100)
        D.packHistories(F.db)
        local plain=rawget(history["c:1"],"scan")
        assert(plain and not getmetatable(plain) and plain.source=="local" and rawget(plain,"market")==121)
        local interrupted={}
        for k,v in pairs(first) do interrupted[k]=v end
        local broken={now,"bad",nil,nil,nil,nil,nil,interrupted[8]}
        local db={markets={a={history={good={scan=interrupted},bad={scan=broken}}}}}
        D.openHistories(db)
        assert(db.markets.a.history.good.scan.market==121 and not db.markets.a.history.good.scan[8])
        assert(db.markets.a.history.bad.scan==broken and broken[2]=="bad")
        ''')

    def test_hot_scan_rows_use_less_heap_than_the_same_named_fields(self):
        run(BASE + '''
        local function measured(make)
            local rows={}
            collectgarbage("collect")
            local before=collectgarbage("count")
            for i=1,3000 do
                local row=make(i)
                row.low=i-1
                rows[i]=row
            end
            collectgarbage("collect")
            local used=collectgarbage("count")-before
            assert(rows[3000].low==2999)
            return used
        end
        local compact=measured(function(i) return F.Util.scanRow(now,i,{1,2,3,4},i+2,now-60) end)
        local named=measured(function(i)
            return {at=now,market=i,above={1,2,3,4},was=i+2,wasAt=now-60}
        end)
        assert(compact<named*0.9,compact.." / "..named)
        ''')
    def test_numeric_rows_stay_inside_the_stream_and_each_batch_finishes_before_the_next(self):
        run(BASE + '''
        R.IMPORT_BATCH=3
        local first, consumed, old= nil, 0, S.mergeSome
        S.mergeSome=function(ctx,done)
            local items=ctx.snap.items
            assert(#items<=3 and not rawget(items[1],"key") and items[1].key==items[1][1])
            if ctx.i==1 and ctx.snap.at==now-600 then
                first=first or items[1]
                assert(first==items[1])
            end
            local before=ctx.i
            local finished=old(ctx,done)
            consumed=consumed+ctx.i-before
            return finished
        end
        local ordinary=S.decode(ForeverFlipShared.scans[1])
        assert(rawget(ordinary.items[1],"key")=="c:1")
        R.startImport()
        local job=R.job
        while R.job do R.step() end
        assert(job.peakRows==3 and job.rows==100 and consumed==100)
        assert(history["c:1"].shared.m==101 and history["c:50"].shared.m==150)
        assert(ordinary.items[1].m==101 and ordinary.items[1].key=="c:1")
        ''')

    def test_unsorted_sales_pairs_keep_each_scope_and_never_reuse_the_previous_house(self):
        run(BASE + '''
        R.IMPORT_BATCH=2
        local other=scope:gsub("Alliance$", "Neutral")
        local function row(at,n,house)
            return "FF1|"..house.."|"..S.enc(at).."|c:11,a,8,"..n
        end
        ForeverFlipShared.scans={row(now-60,1,scope),row(now-720,8,other),row(now-660,9,scope),
                                 row(now-360,6,scope),row(now-120,7,other)}
        assert(R.importCommunity()==5)
        assert(history["c:11"].community.s==8)
        assert(F.db.markets[other].history["c:11"].community.s==1)
        assert(R.importCommunity()==0)
        ''')

    def test_body_identity_rejects_bad_headers_and_accepts_equal_length_corrections(self):
        run(BASE + '''
        local at=now-60
        local id=scope.."@"..at
        local text="FF3|"..scope.."|"..S.enc(at).."|c:11,a,8,3,;c:12,a,9,4,"
        local meta={version=1,bytes=#text,rows=2,checksum=R.hash(text)}
        local pack={scans={text},siteBlocks={[id]=meta},official={[scope]=at},revisions={[scope]="ab.11"}}
        ForeverFlipShared=pack
        for _,field in ipairs({"version","bytes","rows","checksum"}) do
            meta[field]=meta[field]+1
            assert(R.importCommunity()==0 and not history["c:11"] and not F.db.communitySignature)
            meta[field]=meta[field]-1
        end
        assert(R.importCommunity()==1 and history["c:11"].shared.m==10)
        pack.scans[1]=text:gsub("c:11,a","c:11,b")
        assert(R.importCommunity()==0 and history["c:11"].shared.m==10)
        meta.checksum=R.hash(pack.scans[1])
        assert(R.importCommunity()==1 and history["c:11"].shared.m==11)
        assert(R.importCommunity()==0)
        ''')

    def test_verified_site_handle_tracks_replacement_and_expires_before_release(self):
        run(BASE + '''
        local at=now-60
        local good="FF3|"..scope.."|"..S.enc(at).."|c:11,a,9,2,;c:12,b,8,4,;c:13,c,7,6,"
        local other="OtherRealm-Alliance"
        local foreign="FF3|"..other.."|"..S.enc(at).."|c:21,z,9,2,"
        local id=scope.."@"..at
        local meta={version=1,bytes=#good,rows=3,checksum=R.hash(good)}
        local pack={scans={foreign,good}, official={[scope]=at,[other]=at},
            revisions={[scope]="ab.01",[other]="ab.02"},siteBlocks={
                [id]=meta,[other.."@"..at]={version=1,bytes=#foreign,rows=1,checksum=R.hash(foreign)}
            }}
        ForeverFlipShared=pack
        R.RECORDS,R.IMPORT_BATCH=1,1
        R.startImport()
        local job=R.job
        assert(not R.siteQuote(scope,"c:13",nil,now))
        while R.job and not job.previews do R.step() end
        local q=R.siteQuote(scope,"c:13",nil,now)
        assert(q and q.m==12 and q.n==6 and q.at==at and not history["c:13"])
        assert(not R.siteQuote(scope,"c:21",nil,now))
        assert(not R.siteQuote(scope,"c:13",{},now))
        local forged={shared={from="community",at=at,m=100,lazy=true}}
        assert(not R.siteQuote(scope,"c:13",forged,now))
        for _,field in ipairs({"version","bytes","rows","checksum"}) do
            meta[field]=meta[field]+1
            assert(not R.siteQuote(scope,"c:13",nil,now))
            meta[field]=meta[field]-1
        end
        local market=F.db.markets[scope]
        market.siteAt=at+1
        assert(not R.siteQuote(scope,"c:13",nil,now))
        market.siteAt=nil
        pack.revisions[scope]="ab.02"
        assert(not R.siteQuote(scope,"c:13",nil,now))
        pack.revisions[scope]="ab.01"
        pack.scans[1],pack.scans[2]=good,foreign
        assert(not R.siteQuote(scope,"c:13",nil,now))
        R.stopImport()
        assert(not job.previews and not R.siteQuote(scope,"c:13",nil,now))
        R.startImport()
        job=R.job
        while R.job and not job.previews do R.step() end
        assert(R.siteQuote(scope,"c:13",nil,now).m==12)
        while R.job do R.step() end
        assert(not job.previews and #pack.scans[1]<#good and not R.siteItem(scope,"c:13",now))
        assert(R.siteQuote(scope,"c:13",history["c:13"],now).m==12)
        ''')

    def test_lazy_official_read_uses_the_index_sync_actually_installs(self):
        sync = pathlib.Path(__file__).resolve().parents[2] / "sync"
        if not (sync / "site_link.py").is_file():
            self.skipTest("Sync checkout is needed to generate Index.lua")
        with patch.object(sys, "path", [str(sync), *sys.path]):
            import ffscan
            import site_link
        lua = runtime()
        lua.execute('''ForeverFlip.Engine.realmName=function() return "EU Normal" end''')
        at, home, other = lua.eval('now-60'), "EU Normal-Alliance", "EU Normal-Neutral"
        records = [f"c:{n},2s,28,5,//fc.{ffscan.enc36(32500)}.{ffscan.enc36(825000)}.k" for n in range(1000, 1700)]
        prices = {
            home: (at, f"FF3|{home}|{ffscan.enc36(at)}|" + ";".join(records), None),
            other: (at, f"FF1|{other}|{ffscan.enc36(at)}|c:1699,5k,4f,1", None),
        }
        with tempfile.TemporaryDirectory() as folder:
            site_link.write_official(pathlib.Path(folder), [prices])
            for name in ("Data.lua", "Index.lua"):
                lua.execute((pathlib.Path(folder) / ffscan.OFFICIAL_DATA.parent / name).read_text(encoding="utf-8"))
        lua.execute('''
        local F=ForeverFlip
        local R,S=F.Raw,F.Share
        local home,other=F.Engine.scope(),"EU Normal-Neutral"
        local history=F.Data.market(F.db,home).history
        local h={}
        history["c:1699"]=h
        debugprofilestop=nil
        R.RECORDS,R.IMPORT_BATCH=1,1
        R.startImport()
        local job=R.job
        while R.job and not (job.previews and job.previews[home] and job.previews[other]) do
            R.step()
            now=now+15
        end
        assert(job.previews and #job.previews[home].keys==22 and now>1800000120)
        local old,decoded=S.decodeSome,0
        S.decodeSome=function(ctx,...)
            decoded=decoded+1
            assert(#ctx.body<100)
            return old(ctx,...)
        end
        local q=R.siteQuote(home,"c:1699",h,now)
        assert(q and q.perDay==3.25 and q.sure==0.825 and q.hours==2 and q.m==100)
        assert(R.siteQuote(other,"c:1699",nil,now).m==200)
        for i=1,200 do assert(not R.siteQuote(home,"c:"..i,nil,now)) end
        assert(decoded==2 and not h.shared)
        S.decodeSome=old
        assert(F.Deals.rateOf("c:1699",h,100,now).perDay==q.perDay)
        assert(not history["c:1698"])
        local rate=F.Deals.rateOf("c:1698",nil,100,now)
        local sure=F.Deals.siteSure("c:1698",100,1,now)
        local daily,awaySure,site=F.Deals.houseSales(home,"c:1698",100,now)
        assert(rate.known and rate.siteOnly and rate.perDay==3.25)
        assert(sure>0 and site and awaySure==sure and daily==3.25)
        assert(not F.Deals.siteDemand("c:1698",nil,100,now) and not history["c:1698"])
        h.scan={market=20000,at=now}
        assert(not R.siteQuote(home,"c:1699",h,now))
        h.scan=nil
        while R.job do R.step() end
        assert(not job.previews and h.shared.m==q.m and h.shared.sure==q.sure and h.shared.perDay==q.perDay)
        ''')

    def test_sliced_import_finishes_home_before_earlier_away_slots(self):
        run(BASE + '''
        local away=scope:gsub("Alliance$", "Neutral")
        local function pack(house, price)
            return "FF1|"..house.."|"..S.enc(now-30).."|c:11,"..price..",7,2"
        end
        local data=ForeverFlipShared
        data.scans={pack(away,"b"),pack(scope,"a")}
        data.official={[away]=now-30,[scope]=now-30}
        data.revisions={[away]="ab.01",[scope]="cd.01"}
        debugprofilestop=nil
        R.RECORDS=1
        R.startImport()
        while R.job and not history["c:11"] do R.step() end
        assert(R.job and history["c:11"].shared.m==10)
        assert(not F.Data.market(F.db,away).history["c:11"])
        while R.job do R.step() end
        assert(F.Data.market(F.db,away).history["c:11"].shared.m==11)
        assert(data.scans[1]:find(away,1,true) and data.scans[2]:find(scope,1,true))
        ''')

    def test_corrected_community_content_refreshes_without_double_counting_the_scan(self):
        run(BASE + '''
        local text=scan(now-300)
        ForeverFlipShared.scans={text}
        assert(R.importCommunity()==1)
        ForeverFlipShared.scans[1]=text:gsub("c:1,2t","c:1,2u")
        assert(R.importCommunity()==1 and history["c:1"].shared.m==102)
        assert(#history["c:1"].days==1 and R.importCommunity()==0)
        ''')

    def test_cancelled_and_replaced_imports_release_only_their_own_input(self):
        run(BASE + '''
        R.IMPORT_BATCH=2
        local D=F.Data
        local scans=ForeverFlipShared.scans
        R.startImport()
        local old, callback=R.job,R.job.resume
        while not R.merging do R.step() end
        assert(D.held(scans))
        R.startImport()
        callback()
        assert(old.input.record==nil and D.held(scans) and R.job~=old)
        ForeverFlipShared={scans={scan(now-120)}}
        R.step()
        assert(not D.held(scans) and not R.job and not R.merging)
        R.startImport()
        while R.job do R.step() end
        assert(not D.held(ForeverFlipShared.scans))
        assert(history["c:50"].shared.at==now-120)
        ''')

    def test_released_scan_identity_metadata_drops_slots_from_a_replaced_pack(self):
        run(BASE + '''
        local data=ForeverFlipShared
        data.scans={scan(now-300),scan(now-600)}
        R.startImport()
        while R.job do R.step() end
        assert(type(data.imported)=="table" and data.imported[1] and data.imported[2])
        local first=data.scans[1]
        data.scans={first}
        R.startImport()
        while R.job do R.step() end
        assert(data.imported[1] and not data.imported[2])
        data.scans={scan(now-900)}
        R.startImport()
        while R.job do R.step() end
        assert(data.imported[1] and not data.imported[2])
        ''')

    def test_nested_holds_block_compaction_and_reject_wrong_or_double_release(self):
        run(BASE + '''
        local D=F.Data
        local entry={days={{d=4,m=5}},sales={pairs=3}}
        history["c:10"]=entry
        local a,b=D.acquire(entry,"review"),D.acquire(entry,"tooltip")
        assert(not pcall(D.release,a,"tooltip"))
        D.release(a,"review")
        assert(not pcall(D.release,a,"review") and D.held(entry))
        assert(not D.packHistory(entry,true))
        D.repackStep(F.db,100,now)
        D.repackStep(F.db,100,now+1000)
        assert(rawget(entry,"days") and history["c:10"]==entry)
        D.release(b,"tooltip")
        assert(not D.held(entry) and D.packHistory(entry,true))
        assert(entry.days[1].m==5)
        ''')
