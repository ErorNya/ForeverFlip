"""Helpers rewritten to leave less garbage answer exactly as before."""
import random
import unittest

from test_addon import runtime


def slow_enc(n):
    digits, out = '0123456789abcdefghijklmnopqrstuvwxyz', ''
    while n > 0:
        out, n = digits[n % 36] + out, n // 36
    return out or '0'


class LightHelperTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = runtime()
        cls.F = cls.lua.globals().ForeverFlip

    def test_base_36_writes_every_size_of_number(self):
        chance = random.Random(36)
        numbers = [*range(1400), 1295, 1296, 46655, 46656, 1679615, 1679616, 2 ** 40,
                   *(chance.randrange(10 ** chance.randint(1, 15)) for _ in range(2000))]
        for n in numbers:
            self.assertEqual(self.F.Share.enc(n), slow_enc(n))
        self.assertEqual((self.F.Share.enc(None), self.F.Share.enc(-5), self.F.Share.enc(37.9)), ('0', '0', '11'))

    def test_fold_lowers_every_letter_it_did(self):
        # U+00D7 is the multiplication sign, U+00DF has no capital here. Cyrillic goes to U+042F.
        capitals = [chr(c) for c in (*range(0xC0, 0xD7), *range(0xD8, 0xDF), *range(0x400, 0x430), 0x490)]
        for letter in capitals:
            self.assertEqual(self.F.Util.fold('A' + letter + 'z'), 'a' + letter.lower() + 'z', letter)
        for text in ('×', 'ß', 'ґ', 'Ąż', '魔法', 'plain', ''):
            self.assertEqual(self.F.Util.fold(text), text if text != 'plain' else 'plain')
        self.assertEqual(self.F.Util.fold(None), '')

    def test_plain_money_shows_only_the_coins_a_sum_has(self):
        cases = {0: '0c', 5: '5c', 100: '1s', 105: '1s 5c', 10000: '1g', 10005: '1g 5c', 10100: '1g 1s',
                 123456: '12g 34s 56c', -250: '-2s 50c', 99.6: '1s'}
        for copper, text in cases.items():
            self.assertEqual((self.F.Util.plainMoney(copper), self.F.Util.tradeMoney(copper)), (text, text))
        self.assertEqual(self.F.Util.plainMoney(float('nan')), '?')

    def test_bucket_values_do_not_leak_into_the_next_item(self):
        value = self.lua.eval('''function(list)
            local b={}; for k,q in pairs(list) do b[2*k]=q; b[2*k+1]=100*k end
            return ForeverFlip.Market.bucketValue(b)
        end''')
        self.assertEqual(value(self.lua.table_from({k: 1 for k in range(1, 11)})), (300, 10))
        self.assertEqual(value(self.lua.table_from({7: 4})), (700, 4))
        self.assertEqual(value(self.lua.table_from({2: 1, 9: 9})), (900, 10))
        self.assertEqual(value(self.lua.table_from({})), (None, 0))

    def test_counting_bags_leaves_them_as_they_were_read(self):
        lua = runtime()
        reads = lua.eval('''(function()
            local A=ForeverFlip.AH
            local rows={}
            for i=1,3 do rows[i]={key="c:10",id=10,kind="commodity",count=20,bag=0,slot=i,loc={}} end
            rows[3].locked=true
            local n=0
            A.readBags=function() n=n+1 return rows end
            A.invalidateBags()
            C_AuctionHouse.GetAvailablePostCount=nil
            local copy=A.bagItems()[1]
            assert(copy~=rows[1] and copy.count==20)
            local free,total=A.postCount(rows[1])
            assert(free==40 and total==60, tostring(free).." "..tostring(total))
            assert(ForeverFlip.Trade.bagCount("c:10")==60 and ForeverFlip.Trade.bagCounts()["c:10"]==60)
            for i,row in ipairs(rows) do assert(row.count==20 and A.bagRows()[i]==row) end
            return n
        end)()''')
        self.assertEqual(reads, 1)

    def test_a_failed_import_says_where_it_stopped(self):
        lua = runtime()
        lua.execute('''
            debugstack=function(thread, ...)
                if type(thread)=="thread" then return debug.traceback(thread) end
                return ""
            end
            ForeverFlipShared={ scans={ "FF1|Realm-Alliance|"..ForeverFlip.Share.enc(now-60).."|c:10,a,a,a" } }
            local function deepFault() error("broken record") end
            ForeverFlip.Share.mergeBegin=function() deepFault() end
        ''')
        ok, text = lua.eval('''(function()
            ForeverFlip.Raw.startImport()
            for _=1,50 do
                local ok,err=pcall(ForeverFlip.Raw.step)
                if not ok then return false,err end
            end
            return true,""
        end)()''')
        self.assertFalse(ok)
        self.assertIn('broken record', text)
        self.assertIn('Raw.lua', text)
        self.assertIsNone(lua.eval('ForeverFlip.Raw.job'))


if __name__ == '__main__':
    unittest.main()
