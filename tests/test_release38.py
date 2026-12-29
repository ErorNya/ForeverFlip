"""Compatibility with 0x38 profiles, journals, deals and site feeds."""

import re
import unittest

from test_addon import SETUP, run, toc_files
from test_sale_chance import FULL
from test_site_demand import SITE
from test_startup_steps import client


class Release38Tests(unittest.TestCase):
    def test_only_the_adapter_knows_the_retired_fields_and_captions(self):
        retired = re.compile(
            r"\b(?:sure|sureOne|sureHours|sureAt|sureOf|SURE_HOURS|SURE_KEEP|SURE_LOT_WEIGHT)\b"
            r"|\b\w*Sure\b|\bSure%|\b[Cc]hance to [Ss]ell\b|\b[Oo]ne sells\b|\bfc\."
        )
        files = toc_files()
        self.assertIn("DealChance.lua", [p.name for p in files])
        self.assertNotIn("DealSure.lua", [p.name for p in files])
        for path in files:
            if path.name != "Release38.lua":
                with self.subTest(path=path.name):
                    found = retired.search(path.read_text(encoding="utf-8-sig"))
                    self.assertIsNone(found, f"0x38 reference in {path.name}: {found}")

    def test_thresholds_and_custom_profiles_survive_a_round_trip(self):
        client().execute("""
        local F=ForeverFlip
        local s={allMinSure=.41,resetMinSure=.23,settingsUnits={allMinSure='percent',resetMinSure='percent'}}
        for _,name in pairs(F.Rules.SLOT_KEYS) do
            s[name]={allMinSure=.34,resetMinSure=.14,units={allMinSure='percent',resetMinSure='percent'}}
        end
        ForeverFlipData={settings=s,schemaVersion=F.Data.SCHEMA_VERSION}
        fire('ADDON_LOADED','ForeverFlip')
        assert(s==F.db.settings and s.allMinSaleChance==.41 and s.resetMinSaleChance==.23)
        assert(not s.allMinSure and not s.resetMinSure and not s.settingsUnits.allMinSure)
        assert(s.settingsUnits.allMinSaleChance=='percent' and s.settingsUnits.resetMinSaleChance=='percent')
        for _,name in pairs(F.Rules.SLOT_KEYS) do
            local profile=s[name]
            assert(profile.allMinSaleChance==.34 and profile.resetMinSaleChance==.14)
            assert(profile.units.allMinSaleChance=='percent' and profile.units.resetMinSaleChance=='percent')
            assert(not profile.allMinSure and not profile.units.resetMinSure)
        end
        s.allMinSaleChance,s.resetMinSaleChance=.53,.17
        s.myProfile=F.Rules.capture(s)
        fire('PLAYER_LOGOUT')
        assert(s.allMinSure==.53 and s.resetMinSure==.17 and s.settingsUnits.allMinSure=='percent')
        assert(s.myProfile.allMinSure==.53 and s.myProfile.units.resetMinSure=='percent')
        -- Changes made on 0x38 between logins take precedence over the newer copy.
        s.allMinSure,s.resetMinSure=.32,.12
        F.Data.open(ForeverFlipData)
        assert(s.allMinSaleChance==.32 and s.resetMinSaleChance==.12)
        assert(not s.allMinSure and not s.resetMinSure)
        """)

    def test_each_switch_that_is_gone_is_told_once_to_who_had_it_on(self):
        told = r"""
        function told()
            local n = 0
            for _, line in ipairs(ForeverFlip.Log.history) do
                for _, switch in ipairs(ForeverFlip.Release38.GONE) do
                    if line.text == ForeverFlip.Locale.text(switch[2]) then n = n + 1 end
                end
            end
            return n
        end
        function said() return select(2, table.concat(printed, ' '):gsub(' is gone', '')) end
        """
        switches = ('autoScan', 'autoVerify', 'rawScans', 'shareAuto')
        for on in ((), ('rawScans',), switches):
            with self.subTest(on=on):
                saved = ','.join(f"{name}={'true' if name in on else 'false'}" for name in switches)
                lua = client()
                lua.execute(told + f"ForeverFlipData={{settings={{{saved}}},schemaVersion=19}}"
                            "fire('ADDON_LOADED','ForeverFlip')")
                self.assertEqual(lua.eval('told()'), len(on))
                self.assertEqual(lua.eval('said()'), len(on), 'in chat, where a player sees it without the log')
                lua.execute("""local db = ForeverFlip.db
                assert(db.switchesGone == nil and db.settings.autoScan == nil and db.settings.rawScans == nil)
                assert(ForeverFlip.Data.open(db).switchesGone == nil, 'once')""")

    def test_a_new_profile_hears_nothing_of_the_old_switches(self):
        client().execute("""
        fire('ADDON_LOADED','ForeverFlip')
        assert(ForeverFlip.db.switchesGone == nil)
        for _, line in ipairs(ForeverFlip.Log.history) do
            assert(not line.text:find(' is gone', 1, true), line.text)
        end""")

    def test_the_messages_about_the_old_switches_are_translated(self):
        lua = client()
        self.assertEqual(lua.eval("""(function()
            for _, switch in ipairs(ForeverFlip.Release38.GONE) do
                if not ForeverFlip.Locale.uk[switch[2]] then return switch[1] end
            end
            return 'all'
        end)()"""), 'all')

    def test_legacy_packages_import_but_export_only_current_keys(self):
        run("""
        local F=ForeverFlip
        local s=F.db.settings
        s.allMinSaleChance,s.resetMinSaleChance=.37,.13
        s.myProfile2=F.Rules.capture(s)
        local text=F.Rules.export(s)
        assert(text:find('allMinSaleChance') and text:find('resetMinSaleChance') and not text:find('Sure'))
        local old=text:gsub('allMinSaleChance','allMinSure'):gsub('resetMinSaleChance','resetMinSure')
        local pack=assert(F.Rules.import(old))
        assert(pack.unknown==0 and pack.settings.allMinSaleChance==.37 and pack.settings.resetMinSaleChance==.13)
        assert(pack.mine2.allMinSaleChance==.37 and pack.mine2.units.resetMinSaleChance=='percent')
        assert(not pack.settings.allMinSure and not pack.mine2.units.resetMinSure)
        """)

    def test_fresh_profile_posts_and_deals_never_write_old_fields(self):
        run(FULL + """
        assert(not D.sure and not D.sureOf and not D.sureAt and not D.dealSure)
        assert(not M.SURE_HOURS and not M.confidence and not M.stackSure)
        assert(not F.DealFilter.parse("sure>20").late[1])
        assert(d.saleChance and not d.evSure and not d.sure and not d.guessedSure and not d.wholeSure)
        assert(h.sales.confirmedUnits>0 and not h.sales.sure)
        s.myProfile=F.Rules.capture(s)
        putBag(0,1,10,5)
        assert(F.Trade.post(F.AH.bagItems()[1],5,1000,3))
        fire('AUCTION_HOUSE_AUCTION_CREATED',777)
        local journal=F.Engine.char().journal
        local post=journal[#journal]
        assert(post.saleChance and post.saleHours==24 and post.qty==5 and not post.sure and not post.sureOne)
        fire('PLAYER_LOGOUT')
        assert(not s.allMinSure and not s.resetMinSure and not s.settingsUnits.allMinSure)
        assert(not s.myProfile.resetMinSure and not s.myProfile.units.allMinSure)
        """)

    def test_only_the_rate_and_hours_survive_an_old_site_forecast(self):
        run(SITE + """
        local function update(old,revision)
            ForeverFlipShared.scans[1]=text.."//fc."..S.enc(32500).."."..S.enc(old)..".k/sh.0.4/0.2s"
            ForeverFlipShared.revisions[scope]=revision
            assert(F.Raw.importCommunity()==1)
            assert(h.shared.perDay==3.25 and h.shared.hours==2 and not h.shared.sure)
            local p,approx=D.saleChanceOf(key,100,1,now)
            assert(approx and math.abs(p-M.rateChances(3.25,24)(1))<.001)
            return p
        end
        assert(update(0,'ac.01')==update(1000000,'ad.01'))
        ForeverFlipShared.scans[1]=text.."//fc.2s.zzzz.k/sh.o.1/sh.1.0/0.2s"
        ForeverFlipShared.revisions[scope]='ae.01'
        ForeverFlipShared.sales[scope]=""
        assert(F.Raw.importCommunity()==1)
        assert(not h.shared.sure and not h.shared.perDay and not h.shared.hours)
        """)

    def test_mixed_journal_scores_only_the_batch_in_its_original_window(self):
        run(FULL + """
        local A,c=F.Analytics,F.Engine.char()
        c.journal={}
        for i=1,A.CALIBRATION_MIN do
            local k='c:'..i
            table.insert(c.journal,{kind='post',key=k,qty=3,saleChance=.1,saleHours=2,at=now-10800})
            table.insert(c.journal,{kind='sell',key=k,qty=1,at=now-9000})
            table.insert(c.journal,{kind='sell',key=k,qty=3,at=now-60})
            table.insert(c.journal,{kind='post',key=k,qty=1,sure=.9,sureOne=true,at=now-60})
        end
        local result=assert(A.calibration(now))
        assert(result.n==A.CALIBRATION_MIN and result.observed==0)
        """)

    def test_restore_discards_legacy_resale_scores_and_profit(self):
        run(FULL + """
        local S=F.Scan
        S.save()
        local saved=F.Data.market(F.db,scope).last
        saved.saleBooks=nil
        local old=assert(D.route(saved.deals[1],"flip"))
        old.forecast,old.saleChance,old.chanceParts=nil,nil,nil
        old.sure,old.evSure,old.guessedSure,old.wholeSure,old.ev=.1,.2,.3,.4,555555
        S.last=nil
        D.replace({},scope)
        assert(S.restore(scope))
        local r=assert(D.get(key,"flip"))
        assert(not r.sure and not r.evSure and not r.wholeSure and not r.guessedSure)
        assert(r.ev~=555555)
        """)

    def test_older_posts_do_not_score_the_new_forecast(self):
        run(SETUP + """local A = ForeverFlip.Analytics
        local c = ForeverFlip.Data.char(ForeverFlip.db, ForeverFlip.Engine.owner())
        for i=1,A.CALIBRATION_MIN do
            c.journal[#c.journal+1]={kind="post",key="c:"..i,qty=5,sure=0.5,at=now-900000,sureOne=i%2==0}
            c.journal[#c.journal+1]={kind="sell",key="c:"..i,qty=1,at=now-899000}
        end
        local result,n=A.calibration(now)
        assert(not result and n==0)""")


if __name__ == "__main__":
    unittest.main()
