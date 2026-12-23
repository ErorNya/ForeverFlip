"""Damaged texts from outside (an import, a shared scan, a cut save) are refused without an error.

Each reader gets valid texts with a few random changes: bytes replaced, cut, doubled, or a piece known
to upset number readers put in. The seed is fixed, so a failure prints the same text on every run."""

import random
import unittest

import lupa.lua51 as lupa

from test_addon import HERE, load_lua, toc_files

READERS = rb"""
local F = ForeverFlip
local D, R, S, M = F.Data, F.Rules, F.Share, F.Market
local WHY = { format = true, version = true, cut = true, value = true }
local function finite(t, depth)
    for k, v in pairs(t) do
        if type(v) == 'number' then assert(v - v == 0, 'not finite: ' .. tostring(k)) end
        if type(v) == 'table' and depth < 6 then finite(v, depth + 1) end
    end
end
local rich = {
    days = { { d = 20000, m = 1234, n = 5 }, { d = 20001, m = 1250.5, n = 7 } },
    scan = { at = 1766000000, n = 12, low = 99 }, on = true, name = 'x',
}
local readers = {
    rules = function(s)
        local pack, why = R.import(s)
        if not pack then assert(WHY[why], tostring(why)) return false end
        local copy = F.Util.copy(F.db.settings)
        R.applyPackage(copy, pack)
        assert(R.import(R.export(copy)), 'its own export is refused')
        return true
    end,
    shopping = function(s)
        local entry = F.Shopping.parseEntry(s)
        F.Shopping.parseMax(s)
        finite(entry, 1)
        return entry.id ~= nil
    end,
    share = function(s)
        local pack = S.decode(s)
        if not pack then return false end
        finite(pack, 1)
        return true
    end,
    value = function(s)
        local v = D.decodeValue(s)
        if v == nil then return false end
        local text = D.encodeValue(v)
        assert(not text or D.decodeValue(text) ~= nil, 'its own text is refused')
        return true
    end,
    days = function(s)
        local days = D.decodeDays(s)
        if days then finite(days, 1) end
        return days ~= nil
    end,
    chunk = function(s)
        local m = { history = {}, hz2 = { s } }
        local n = D.openChunks({ markets = { home = m } })
        assert(n > 0 or m.hz2 and m.hz2[1] == s or next(m.history) == nil, 'an unread chunk is lost')
        return n > 0
    end,
    -- Records read on first use: what cannot be read has to go back into the file as it was.
    unread = function(s)
        local m = { history = {}, hz3 = { s } }
        local db = { markets = { home = m } }
        local n, failed = D.openChunks(db), false
        for _, h in pairs(m.history) do
            finite({ h.units, h.scan }, 1)
            if D.thaw(h) then
                finite(D.openHistory(h).days or {}, 1)
            else
                failed = true
            end
        end
        D.chunkHistories(db)
        local kept = false
        for _, text in ipairs(m.hz3 or {}) do kept = kept or text == s end
        assert(n > 0 or kept, 'an unread chunk is lost')
        return n > 0 and not failed
    end,
    raw = function(s) return F.Raw.parse(s) and true or false end,
    lots = function(s)
        M.unpackLots(s) M.unpackOwners(s) M.unpackPending(s)
        return true
    end,
}
local value = D.encodeValue(rich)
local db = { markets = { home = { history = { ['i:1'] = rich, ['i:2'] = { units = 5 } } } } }
D.chunkHistories(db)
local names = D.encodeValue({ A = 'units', B = 'name' })
local item = '{A' .. D.encodeValue(5) .. 'B' .. D.encodeValue('Ore') .. '}'
return function(name, s) return pcall(readers[name], s) end, {
    rules = R.export(F.db.settings),
    value = value,
    days = D.encodeDays({ { d = 20000, m = 1234, min = 9, n = 5 }, { d = 20001, m = 1250.5, n = 7 } }),
    chunk = '2:' .. names .. D.encodeValue('i:1') .. item .. D.encodeValue('i:2') .. item
        .. D.encodeValue('i:3') .. value,
    unread = db.markets.home.hz3[1],
}
"""

SEEDS = {
    'shopping': [b'"Copper Ore";id=2770;max=5000;qty=10', b'Sword;id=2771;s=12;min=5;max=80%', b' 80 % '],
    'share': [
        b'FF1|Realm-Alliance|t1abcd|2770,1a,1a,5;2771,zz,zz,1;',
        b'FF2|Realm-Horde|t1abcd|2770,1a,1a,5,fg.1a.5/fh.1b.6;',
        b'FF3|Realm-Horde|t1abcd|2770,1a,1a,5,fg.1a.5/fh.1b.6;g:1:2:x,1,1,1,;',
    ],
    'raw': [b'2770,5,1200,,,2,1,c,Copper Ore'],
    'lots': [b'100:5:2,120:1:1', b'100x5x2;7', b'a:1,b:2'],
}
PIECES = [b'', b'-', b'1e309', b'nan', b'-1', b'0', b'99999999999999999999', b'inf', b'0x10', b'\x00', b'%s', b'|',
          b'||', b';', b',', b'{', b'}', b's5:', b'n1;', b'nnan;', b'\xd0\x86', b'\xb2', b'\r\n', b' ', b'set ', b'end ']
# About a second a reader: a settings package is a long text and is applied and written again.
COUNT = {'rules': 1500, 'chunk': 6000, 'unread': 3000}


def damaged(rnd, text):
    s = bytearray(text)
    for _ in range(rnd.randint(1, 4)):
        i, k = rnd.randrange(len(s) + 1), rnd.random()
        if k < .3 and s:
            s[min(i, len(s) - 1)] = rnd.randrange(256)
        elif k < .5:
            del s[i:i + rnd.randint(1, 6)]
        elif k < .8:
            s[i:i] = rnd.choice(PIECES)
        else:
            j = rnd.randrange(len(s) + 1)
            s[i:i] = s[min(i, j):max(i, j)][:200]
    return bytes(s)


def whole(text):
    """The settings text with its last line counting the lines again, so the change itself is read."""
    lines = [x for x in text.split(b'\n') if x.strip() and not x.startswith(b'end ')]
    return b'\n'.join(lines + [b'end %d' % len(lines)])


class BrokenTextTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        lua = lupa.LuaRuntime(unpack_returned_tuples=True, encoding=None)
        load_lua(lua, HERE / 'mock.lua')
        for path in toc_files():
            load_lua(lua, path)
        lua.execute(b"fire('ADDON_LOADED', 'ForeverFlip')")
        cls.read, made = lua.execute(READERS)
        cls.seeds = {name: [made[name.encode()]] for name in ('rules', 'value', 'days', 'chunk', 'unread')}
        cls.seeds.update(SEEDS)

    def refuse(self, name):
        rnd = random.Random(20261223)
        for text in self.seeds[name]:
            ok, read = self.read(name.encode(), text)
            self.assertTrue(ok and (read or text == b' 80 % '), (name, text, read))
        pool = list(self.seeds[name])
        accepted = 0
        for _ in range(COUNT.get(name, 15000)):
            text = damaged(rnd, rnd.choice(pool))
            if name == 'rules' and rnd.random() < .8:
                text = whole(text)
            ok, read = self.read(name.encode(), text)
            self.assertTrue(ok, (name, read, text))
            if read:
                accepted += 1
                if len(pool) < 400 and len(text) < 20000:
                    pool.append(text)
        self.assertGreater(accepted, 0, 'only refused texts were tried')

    def test_a_settings_text(self):
        self.refuse('rules')

    def test_a_shopping_entry(self):
        self.refuse('shopping')

    def test_a_shared_scan(self):
        self.refuse('share')

    def test_a_saved_value(self):
        self.refuse('value')

    def test_saved_days(self):
        self.refuse('days')

    def test_a_saved_piece_of_history(self):
        self.refuse('chunk')

    def test_a_saved_piece_of_history_read_on_first_use(self):
        self.refuse('unread')

    def test_a_raw_scan(self):
        self.refuse('raw')

    def test_packed_lots(self):
        self.refuse('lots')

    def test_the_three_texts_that_raised_errors(self):
        for name, text in (
            ('rules', b'ForeverFlipSettings \xb2\nend 1'),
            ('shopping', b'\xb2%'),
            ('value', b'{nnan;n1;}'),
            ('chunk', b'2:{}s3:i:1{nnan;n1;}'),
        ):
            ok, read = self.read(name.encode(), text)
            self.assertTrue(ok, (name, read))
            self.assertFalse(read, name)


if __name__ == '__main__':
    unittest.main()
