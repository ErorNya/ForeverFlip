import unittest

from test_addon import run
from test_packed_history import RECORD


class ColdUpdates(unittest.TestCase):
    def test_login_merges_raw_overrides_without_opening_packed_histories(self):
        run(RECORD + """
        local old = record()
        assert(D.packHistory(old))
        local h = {z=old.z, dz=old.dz, community={s=30, h=4}, flow={hours=1/3}}
        local sold = {z=old.z, community={s=70, h=2}}
        local db = {markets={home={history={['c:1']=h, ['c:2']=sold}}}}
        local decoded = D.historyStats.decoded
        D.openHistories(db)
        assert(D.historyStats.decoded == decoded)
        assert(h.z and h.dz == old.dz and not rawget(h,'community') and not rawget(h,'flow'))
        assert(sold.z and not rawget(sold,'community'))
        D.reading(function()
            assert(h.community.s == 30 and h.flow.hours == 1/3 and h.sales.pairs == 3)
            assert(sold.community.s == 70 and sold.shared.m == 22376)
        end)
        D.packHistories(db)
        assert(h.community.s == 30 and h.flow.hours == 0.3333 and h.hp.n == 12)
        """)

    def test_login_keeps_unsupported_overrides_and_damaged_packed_values(self):
        run(RECORD + """
        local old = record()
        assert(D.packHistory(old))
        local override = {s=50, extra=function() return 7 end}
        local unsupported = {z=old.z, community=override}
        local damaged = {z='9:unknown', community={s=35}}
        local invalid = {z='1:{s-4:}', community={s=45}}
        D.openHistories({markets={home={history={unsupported, damaged, invalid}}}})
        assert(not unsupported.z and unsupported.community == override and unsupported.community.extra() == 7)
        assert(unsupported.hp.n == 12 and unsupported.sales.pairs == 3)
        assert(damaged.z == '9:unknown' and damaged.community.s == 35)
        assert(invalid.z == '1:{s-4:}' and invalid.community.s == 45)
        """)

    def test_packed_sales_update_keeps_unrelated_fields_and_raw_overrides(self):
        run(RECORD + """
        local h = record()
        h.hp.note = 's9:community{not a field}'
        h.hp.extra = {community = {s=12, h=1}}
        assert(D.packHistory(h, true))
        local decoded, dz = D.historyStats.decoded, h.dz
        local override = {pairs=44}
        h.sales, h.community = override, {h=3, s=99}
        D.reading(function()
            assert(h.community.s == 99)
            assert(D.setCold(h, 'community', {s=5, h=2.5}))
            assert(h.community.s == 5 and not rawget(h,'community'))
            assert(D.setCold(h, 'community', nil))
            assert(h.community == nil)
            local z = h.z
            assert(D.setCold(h, 'community', nil) and z == h.z)
            assert(D.setCold(h, 'community', {h=3, s=11}))
            assert(h.community.s == 11 and h.community.h == 3)
            assert(D.setCold(h, 'community', {h=3, s=11}))
            assert(h.hp.note == 's9:community{not a field}' and h.hp.extra.community.s == 12)
        end)
        assert(h.dz == dz and h.z and not rawget(h,'community') and h.sales == override)
        assert(D.historyStats.decoded == decoded)
        D.openHistory(h)
        assert(h.community.s == 11 and h.sales == override and h.shared.m == 22376)
        """)

    def test_unknown_packed_fields_survive_replacement_and_removal(self):
        run(RECORD + """
        local unknown = {nested={{s='s9:community', v=true}}, [3]={a=false}}
        local blob = {future=unknown, community={s=90}}
        local h = setmetatable({z=D.Z_VERSION..':'..D.encodeValue(blob)}, D.HISTORY_MT)
        assert(D.setCold(h, 'community', {s=20}))
        assert(same(D.decodeTagged(h.z).future, unknown))
        assert(D.setCold(h, 'community', nil))
        assert(same(D.decodeTagged(h.z), {future=unknown}))
        """)

    def test_precise_and_rounded_sales_change_and_clear_at_logout(self):
        run(RECORD + """
        local m = D.market(F.db, F.Engine.scope())
        local h, clear, fresh = record(), record(), record()
        h.sales.hours, clear.sales.hours = 1/7, 2/7
        m.history['c:1'], m.history['c:2'], m.history['c:3'] = h, clear, fresh
        for _, entry in pairs(m.history) do D.packHistory(entry, true) end
        assert(D.setCold(h, 'community', {s=90, h=3/7}))
        assert(D.setCold(clear, 'community', nil))
        assert(D.setCold(fresh, 'community', {s=70, h=4/7}))
        D.reading(function()
            assert(h.sales.hours == 1/7 and h.community.h == 3/7)
            assert(clear.sales.hours == 2/7 and clear.community == nil)
            assert(fresh.community.h == 4/7)
        end)
        assert(h.z and clear.z and fresh.z)
        D.chunkHistories(F.db)
        D.openChunks(F.db)
        D.openHistories(F.db)
        h, clear, fresh = m.history['c:1'], m.history['c:2'], m.history['c:3']
        assert(h.sales.hours == 0.1429 and h.community.h == 0.4286 and h.community.s == 90)
        assert(clear.sales.hours == 0.2857 and clear.community == nil)
        assert(fresh.community.s == 70 and fresh.community.h == 0.5714)
        """)

    def test_bad_values_and_malformed_text_leave_everything_untouched(self):
        run(RECORD + """
        local h = record()
        h.sales.hours = 1/7
        assert(D.packHistory(h, true))
        local override, original = {s=4, h=5}, h.z
        h.community = override
        local cycle = {}
        cycle.bad = cycle
        for _, bad in ipairs({cycle, {rate=1/3, bad=function() end}, {s=0/0}, 3}) do
            assert(not D.setCold(h, 'community', bad))
            assert(h.z == original and h.community == override)
        end
        for _, bad in ipairs({'2:{}', '1:{', '1:{s9:community}', '1:{s9:community{x}}',
                              '1:{s9:community{s1:anbad;}}', '1:{s9:community{}s9:community{}}',
                              '1:{s9:community{s-5:as1:b}}', '1:{s9:community{s100:aT}}'}) do
            h.z = bad
            assert(not D.setCold(h, 'community', {s=25}) and h.z == bad and h.community == override)
            assert(not D.setCold(h, 'community', nil) and h.z == bad and h.community == override)
        end
        h.z = original
        D.packHistory(h)
        assert(h.sales.hours == 0.1429 and h.community == override)
        """)

    def test_replacing_sales_on_open_records_preserves_their_identity(self):
        run(RECORD + """
        local h, sold = record(), {h=1, s=2}
        local days, sales = h.days, h.sales
        assert(D.setCold(h, 'community', sold) and h.community == sold)
        assert(D.setCold(h, 'community', nil) and h.community == nil)
        assert(h.days == days and h.sales == sales and not h.z and not h.dz)
        assert(not D.setCold(h, 'days', sold) and h.days == days)
        """)


if __name__ == '__main__':
    unittest.main()
