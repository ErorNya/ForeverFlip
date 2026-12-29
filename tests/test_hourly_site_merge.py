"""The hourly site pack merges into packed records without reading them back, with the same result."""

import unittest

from test_addon import run


FIXTURE = r"""
local F, D, S, R = ForeverFlip, ForeverFlip.Data, ForeverFlip.Share, ForeverFlip.Raw
now = math.floor(now / 86400) * 86400 + 12 * 3600
local home = F.Engine.realm() .. '-Alliance'
local today, hour = math.floor(now / 86400), math.floor(now / 3600)
F.db.markets = {}
F.db.settings.shareReceive = false
local m = D.market(F.db, home)
local function rows(n, last)
    local t = {}
    for i = n - 1, 0, -1 do
        t[#t + 1] = {d = last - i, m = 100 + i, min = 90 + i, n = 3, s = 1, cm = 100 + i, cmin = 90 + i}
    end
    return t
end
local function rec(days, extra)
    local h = {
        days = days,
        sales = {hours = 4.25, pairs = 3, rates = {0, 0.5}},
        flow = {hours = 1 / 3, at = now - 7200},
        hp = {at = now - 86400, n = 3, f = {[0] = 1.1, [5] = 0.9}},
        t = {b = 60, w = {1, 0.75}, wn = {6, 1}, p = {}, pn = {}},
        shared = {at = now - 3 * 3600, m = 105, min = 95, n = 40, from = 'community'},
        community = {s = 2, h = 1.5},
        siteHours = F.Market.ringPut(nil, hour - 3, 104, F.Market.HOURS_KEPT),
    }
    for k, v in pairs(extra or {}) do
        h[k] = v or nil
    end
    D.packHistory(h, true)
    return h
end
m.history['c:1'] = rec(rows(5, today))          -- today's row is the newest
m.history['c:2'] = rec(rows(5, today - 1))      -- a new row for today
m.history['c:3'] = rec(rows(14, today - 1))     -- a new row would push the oldest out
m.history['c:4'] = rec(rows(3, today + 1))      -- a later day than the pack's
m.history['c:5'] = rec({})                      -- no daily rows
m.history['c:6'] = {days = rows(2, today)}      -- read back, not packed
m.history['i:7'] = rec(rows(2, today), {sales = false, t = false, community = false})
m.history['c:8'] = rec(rows(4, today), {shared = false, hp = false})
m.history['c:10'] = rec(rows(14, today))        -- a full record that already has today
-- A full record with a gap: yesterday and today are both new, and the oldest rows are the player's own.
local gap = rows(14, today - 2)
for i = 1, 2 do
    local d = gap[i]
    d.cm, d.cmin, d.lm, d.lmin, d.ls, d.cs = i == 2 and d.m or nil, i == 2 and d.min or nil, d.m, d.min, 4, i
end
m.history['c:11'] = rec(gap)
m.siteAt, m.siteRevision = now - (HOURS or 3) * 3600, '30s:aa'
F.db.sharedSeen = {}

local enc = S.enc
local function item(key, price)
    local hp = {'hp', enc(14)}
    for i = 0, 23 do
        hp[#hp + 1] = enc(900 + i * 10)
    end
    return key .. ',' .. enc(price) .. ',' .. enc(price - 5) .. ',' .. enc(70) .. ','
        .. '0.' .. enc(price - 5) .. '.' .. enc(price) .. '.' .. enc(7) .. '.' .. enc(2)
        .. '/1.' .. enc(price - 9) .. '.' .. enc(price - 2) .. '.' .. enc(6) .. '.' .. enc(4)
        .. '/3.' .. enc(80) .. '.' .. enc(85) .. '.3.1'
        .. '/e.' .. enc(71) .. '.' .. enc(76) .. '.2.3'
        .. '/k.' .. enc(70) .. '.' .. enc(75) .. '.2.1'
        .. '//fr.' .. enc(12345) .. '.' .. enc(25)
        .. '/' .. table.concat(hp, '.')
        .. '/sh.1.' .. enc(3)
        .. '/0.' .. enc(price) .. '/1.' .. enc(price + 1) .. '/5.' .. enc(price + 9)
end
local items = {}
for i, key in ipairs({'c:1', 'c:2', 'c:3', 'c:4', 'c:5', 'c:6', 'i:7', 'c:8', 'c:9', 'c:10', 'c:11'}) do
    items[i] = item(key, 100 + i * 7)
end
ForeverFlipShared = {
    scans = {'FF3|' .. home .. '|' .. enc(now) .. '|' .. table.concat(items, ';')},
    official = {[home] = now},
    revisions = {[home] = 'ab.01'},
    sales = {[home] = 'c:1,5,a;c:2,3,9'},
}
local function ser(v, out)
    if type(v) == 'table' then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(type(a)) .. tostring(a) < tostring(type(b)) .. tostring(b) end)
        out[#out + 1] = '{'
        for _, k in ipairs(keys) do
            ser(k, out) out[#out + 1] = '=' ser(v[k], out) out[#out + 1] = ','
        end
        out[#out + 1] = '}'
    elseif type(v) == 'number' then
        out[#out + 1] = string.format('%.17g', v)
    else
        out[#out + 1] = tostring(v)
    end
end
function dump()
    local keys, out = {}, {}
    for k in pairs(m.history) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, k in ipairs(keys) do
        local h = D.openHistory(m.history[k])
        local plain = {}
        for f, x in pairs(h) do plain[f] = x end
        out[#out + 1] = k .. ' '
        ser(plain, out)
        out[#out + 1] = '\n'
    end
    out[#out + 1] = tostring(m.siteAt) .. ' ' .. tostring(m.siteRevision) .. ' ' .. tostring(m.siteSalesRevision)
    return table.concat(out)
end
views = 0
local view = D.mergeView
D.mergeView = function(...)
    local v = view(...)
    views = views + (v and 1 or 0)
    return v
end
"""

ONCE = "HOURS = @HOURS@\n" + FIXTURE + r"""
S.MERGE_VIEW = @VIEW@
assert(R.importCommunity() == 1)
return dump(), views
"""

# The login job, cut by a logout after `stop` items and started again.
STOPPED = FIXTURE + r"""
R.IMPORT_BATCH, R.RECORDS = 2, 1
R.startImport()
local stopped
for _ = 1, 10000 do
    if not R.job then break end
    R.step()
    if not stopped and R.merging and R.merging.merged >= @STOP@ then
        stopped = R.merging.merged
        R.stopImport()
        assert(type(F.db.importResume) == 'table' and next(F.db.importResume))
        R.startImport()
    end
end
assert(stopped and not R.job and F.db.importResume == nil)
return dump(), stopped
"""


class HourlySiteMergeTests(unittest.TestCase):
    def test_packed_records_merge_without_reading_back_and_end_the_same(self):
        # Every packed record but c:4, which has a later day; c:6 is open and c:9 is new.
        # The pack before is from the same day, from yesterday (12 h is midnight), and from days ago.
        for hours in (3, 12, 13, 36, 24 * 5, 24 * 13):
            with self.subTest(hours=hours):
                script = ONCE.replace("@HOURS@", str(hours))
                old, old_views = run(script.replace("@VIEW@", "false"))
                new, new_views = run(script.replace("@VIEW@", "true"))
                self.assertEqual(old_views, 0)
                self.assertEqual(new_views, 8)
                self.assertEqual(new, old)
                self.assertIn("30s:ab", new)

    def test_a_login_import_cut_short_continues_at_the_item_it_stopped_at(self):
        whole, _ = run(ONCE.replace("@HOURS@", "3").replace("@VIEW@", "true"))
        for stop in (1, 4, 7):
            with self.subTest(stop=stop):
                again, stopped = run(STOPPED.replace("@STOP@", str(stop)))
                self.assertGreaterEqual(stopped, stop)
                self.assertEqual(again, whole)

    def test_a_different_pack_starts_over(self):
        run(FIXTURE + r"""
        F.db.importResume = {['other|1|x|9|1'] = {pos = 5, skip = 0, merged = 3}}
        local key = table.concat({home, now, 'ab.01', #ForeverFlipShared.scans[1], m.siteAt}, '|')
        F.db.importResume[home .. '|1|older|9|1'] = {pos = 99999999, skip = 0, merged = 3}
        assert(R.importCommunity() == 1)
        assert(F.db.importResume and F.db.importResume['other|1|x|9|1'] and not F.db.importResume[key])
        for k in pairs(F.db.importResume) do assert(k:sub(1, #home) ~= home, k) end
        """)


# A pack cut short after four items, then the same hour again with a corrected price for two of them.
CORRECTED = FIXTURE + r"""
R.IMPORT_BATCH, R.RECORDS = 2, 1
local function step(merged)
    for _ = 1, 10000 do
        if not R.job or R.merging and R.merging.merged >= merged then return end
        R.step()
    end
end
if CUT then
    R.startImport()
    step(4)
    assert(R.job and R.merging)
    R.stopImport()
end
local text = ForeverFlipShared.scans[1]
for _, key in ipairs({'c:1', 'c:4'}) do
    local n
    text, n = text:gsub(key .. ',[^,]+,', key .. ',' .. enc(120) .. ',', 1)
    assert(n == 1)
end
ForeverFlipShared.scans[1], ForeverFlipShared.revisions[home] = text, 'ab.02'
R.startImport()
step(math.huge)
assert(not R.job and m.siteRevision == '30s:ab')
return D.openHistory(m.history['c:1']).shared.m, D.openHistory(m.history['c:4']).shared.m, m.history['c:9'] ~= nil
"""


class CorrectedPackTests(unittest.TestCase):
    def test_a_corrected_pack_replaces_what_an_import_cut_short_merged(self):
        for cut in ("false", "true"):
            with self.subTest(cut=cut):
                self.assertEqual(run(f"CUT = {cut}\n" + CORRECTED), (120, 120, True))


if __name__ == "__main__":
    unittest.main()
