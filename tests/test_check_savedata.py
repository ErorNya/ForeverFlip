"""tools/check_savedata.py: the rules the real saved data is held to."""

import pathlib
import sys
import tempfile
import unittest
from unittest import mock

from test_addon import run, toc_files
from test_unread_records import compressed

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / 'tools'))
import check_savedata  # noqa: E402
from saved_literals import Reader, price_pack  # noqa: E402


def account(language_key):
    folder = tempfile.TemporaryDirectory()
    game = pathlib.Path(folder.name)
    saved = game / 'WTF' / 'Account' / 'ONE' / 'SavedVariables' / 'ForeverFlip.lua'
    saved.parent.mkdir(parents=True)
    (game / 'WTF' / 'Config.wtf').write_text('SET textLocale "enUS"', encoding='utf-8')
    saved.write_text('''ForeverFlipData = { markets = { ["EU-Alliance"] = {
        history = { ["%s"] = { scan = { at = 1000, market = 500 } } },
        last = { at = 1000, stats = {}, deals = { { key = "c:5", mode = "flip", profit = 1 } } },
    } } }''' % language_key, encoding='utf-8')
    return folder, game, saved


class SavedDataCheckTests(unittest.TestCase):
    def broken(self, key):
        folder, game, saved = account(key)
        with folder:
            return check_savedata.check(game, saved)[1]

    def test_check_reads_the_account_and_the_official_pack_without_writing(self):
        folder, game, saved = account('c:6')
        with folder:
            pack = game / 'Interface/AddOns/ForeverFlip_Official/Data.lua'
            pack.parent.mkdir(parents=True)
            pack.write_text('''ForeverFlipShared = {generated=46656, official={["EU-Alliance"]=46656},
                scans={"FF1|EU-Alliance|1000|c:5,2s,2s,5"}}''')
            original = saved.read_bytes()
            self.assertEqual(check_savedata.savedata.active_files(game), [saved])
            notes, errors = check_savedata.check(game, saved)
            self.assertEqual(errors, [], notes)
            self.assertIn('loaded ForeverFlip_Official', notes)
            self.assertTrue(any('EU-Alliance:' in n for n in notes), notes)
            self.assertTrue(any('dropped 0 items' in n for n in notes), notes)
            self.assertIn('reopened 2 price entries from chunks, 0 unread chunks', notes)
            self.assertEqual(original, saved.read_bytes())

    def test_a_history_the_game_compressed_is_read(self):
        folder, game, saved = account('c:5')
        with folder:
            rows = ''.join('["c:%d"] = { scan = { at = 1000, market = 500 }, units = 3 }, ' % i for i in range(100, 200))
            saved.write_bytes(compressed(saved.read_bytes().replace(b'history = { ', b'history = { ' + rows.encode())))
            notes, errors = check_savedata.check(game, saved)
            self.assertEqual(errors, [], notes)
            self.assertTrue(any('EU-Alliance: 101 price entries' in n for n in notes), notes)
            self.assertIn('reopened 101 price entries from chunks, 0 unread chunks', notes)

    def played(self, locale, *names, endings=''):
        """A save last played in that language, its newest scan holding gear of these names."""
        folder, game, saved = account('g:527:' + names[0].lower())
        with folder:
            text = saved.read_text(encoding='utf-8')
            more = ''.join('["g:%d:%s"] = { scan = { at = 1000, market = 500 } }, ' % (600 + i, name.lower())
                           for i, name in enumerate(names[1:]))
            text = text.replace('history = { ', 'history = { ' + more)
            text = text.replace('ForeverFlipData = {', 'ForeverFlipData = { gearLocale = "%s", gearEndings = { %s },'
                                % (locale, endings))
            saved.write_text(text, encoding='utf-8')
            return check_savedata.check(game, saved)

    def test_an_account_is_read_in_the_language_it_was_played_in(self):
        # The game's language is one setting for all accounts. A save last played in Russian was
        # read as an English one, and 29,738 good entries were reported.
        blade = '\u041a\u043b\u0438\u043d\u043e\u043a'
        for locale, names, fault in (('ruRU', (blade,), False), ('ruRU', ('Blade', blade), True),
                                     ('enUS', ('Blade',), False)):
            with self.subTest(locale=locale, names=names):
                notes, errors = self.played(locale, *names)
                self.assertEqual(any('not in the client' in e for e in errors), fault, (notes, errors))
                self.assertEqual(any('last played in ruRU, the game is set to enUS' in n for n in notes),
                                 locale == 'ruRU', notes)

    def test_a_scan_made_before_the_language_changed_is_no_fault(self):
        # The maintainer scanned Retail in English and logged in in Russian: 18,960 entries were reported.
        notes, errors = self.played('ruRU', 'Blade', 'Axe')
        self.assertFalse(any('not in the client' in e for e in errors), errors)
        self.assertTrue(any('newest scan was made in another language' in n and '2 gear entries' in n
                            for n in notes), notes)
        # A few names learned from tooltips since do not make it a scan of this language, many do.
        learned = '[527] = { [0] = "blade" }'
        many = ['Axe %d' % i for i in range(20)]
        for names, fault in ((('Blade', 'Axe'), True), (('Blade', *many), False)):
            with self.subTest(names=len(names)):
                notes, errors = self.played('ruRU', *names, endings=learned)
                self.assertEqual(any('not in the client' in e for e in errors), fault, (notes, errors))

    def test_literal_reader_keeps_binary_strings_and_numeric_keys(self):
        with tempfile.TemporaryDirectory() as folder:
            path = pathlib.Path(folder) / 'data.lua'
            path.write_bytes(b'\xef\xbb\xbf-- A scan\r\n' + br'''
                ForeverFlipData = { [0] = 2.5e-2, [7] = true, copy = false, missing = nil,
                    packed = "\000\195\169\\\"abc", [9] = 'a\'b' };
                ForeverFlipRaw = { [=[first
second]=], -- [1]
                    [3] = 0xff }
            ''')
            values = Reader(path).assignments(b'ForeverFlipData', b'ForeverFlipRaw')
            self.assertEqual(values[b'ForeverFlipData'], {
                0: 0.025, 7: True, b'copy': False, b'missing': None,
                b'packed': b'\0\xc3\xa9\\"abc', 9: b"a'b"})
            self.assertEqual(values[b'ForeverFlipRaw'], {1: b'first\nsecond', 3: 255})

    def test_save_and_pack_statements_are_rejected_before_starting_lua(self):
        for target in ('ForeverFlip.lua', 'ForeverFlip_Shared', 'ForeverFlip_Official'):
            with self.subTest(target=target):
                folder, game, saved = account('c:5')
                with folder:
                    path = saved
                    if target != 'ForeverFlip.lua':
                        path = game / 'Interface/AddOns' / target / 'Data.lua'
                        path.parent.mkdir(parents=True)
                        path.write_bytes(b'ForeverFlipShared = { scans = {} }')
                    path.write_bytes(path.read_bytes() + b'\nerror("must never run")')
                    original = path.read_bytes()
                    with mock.patch('lupa.lua51.LuaRuntime', side_effect=AssertionError):
                        _, errors = check_savedata.check(game, saved)
                    self.assertTrue(any(target in e and 'unsupported' in e for e in errors), errors)
                    self.assertEqual(path.read_bytes(), original)

    def test_generated_pack_keeps_other_houses_and_newer_community_scans(self):
        with tempfile.TemporaryDirectory() as folder:
            pack = pathlib.Path(folder) / 'Data.lua'
            pack.write_bytes(b'''-- Written by the Forever Flip collector.
local shared = type(ForeverFlipShared) == "table" and ForeverFlipShared or {}
ForeverFlipShared = shared
shared.generated = shared.generated or 46656
local covered = { ["EU-Alliance"] = 46656 }
shared.official = covered
shared.sales = {}
shared.revisions = { ["EU-Alliance"] = "rev" }
local kept = {}
for _, text in ipairs(type(shared.scans) == "table" and shared.scans or {}) do
    local scope, at = text:match("^FF%d+|([^|]+)|(%w+)|")
    if not (scope and covered[scope] and (tonumber(at, 36) or 0) <= covered[scope] + 3600) then
        kept[#kept + 1] = text
    end
end
kept[#kept + 1] = "FF1|EU-Alliance|1000|c:5,2s,2s,5"
shared.scans = kept
''')
            other, newer = b'FF1|EU-Horde|1000|', b'FF1|EU-Alliance|2000|'
            shared = {b'generated': 123, b'scans': {1: other, 2: b'FF1|EU-Alliance|1000|', 3: newer}}
            result = price_pack(pack, shared)
            self.assertEqual(result[b'scans'], [other, newer, b'FF1|EU-Alliance|1000|c:5,2s,2s,5'])
            self.assertEqual(result[b'generated'], 123)
            self.assertEqual(result[b'revisions'], {b'EU-Alliance': b'rev'})
            pack.write_bytes(pack.read_bytes() + b'\nerror("rejected")')
            with self.assertRaises(ValueError):
                price_pack(pack, None)

    def test_logout_reports_dropped_entries_and_checks_each_reopened_house(self):
        folder, game, saved = account('c:5')
        with folder:
            module = mock.Mock()
            module.read_text.return_value = '''
                local D = ForeverFlip.Data
                D.fitSave = function(db)
                    db.markets["EU-Alliance"].hz3 = {"broken"}
                    return 20, 1
                end
            '''
            with mock.patch('test_addon.toc_files', return_value=toc_files() + [module]):
                _, errors = check_savedata.check(game, saved)
            self.assertIn('logout dropped 1 price entries', errors)
            self.assertIn('could not reopen 1 history chunks', errors)
            self.assertIn('EU-Alliance: 1 price entries before logout, 0 after reopening', errors)

    def test_the_price_packs_need_forever_flip_and_it_does_not_list_them(self):
        # A pack that needs Forever Flip stays off while it is disabled; listing the packs as its
        # own optional dependencies as well would make the two wait for each other.
        toc = (check_savedata.HERE.parent / 'ForeverFlip' / 'ForeverFlip.toc').read_text(encoding='utf-8')
        deps = next(line for line in toc.splitlines() if line.startswith('## OptionalDeps:'))
        self.assertNotIn('ForeverFlip_Shared', deps)
        self.assertNotIn('ForeverFlip_Official', deps)

    def test_official_prices_reach_the_saved_realm_even_with_an_older_shared_pack(self):
        for shared in (False, True):
            with self.subTest(shared=shared):
                folder, game, saved = account('c:6')
                with folder:
                    original = saved.read_bytes()
                    addons = game / 'Interface' / 'AddOns'
                    if shared:
                        community = addons / 'ForeverFlip_Shared' / 'Data.lua'
                        community.parent.mkdir(parents=True)
                        community.write_text('ForeverFlipShared = { generated = 1000, scans = {} }', encoding='utf-8')
                    official = addons / 'ForeverFlip_Official' / 'Data.lua'
                    official.parent.mkdir(parents=True)
                    official.write_text("""
                        local s = ForeverFlipShared or {}
                        ForeverFlipShared = s
                        s.generated = s.generated or 46656
                        s.official = { ["EU-Alliance"] = 46656 }
                        s.scans = { 'FF1|EU-Alliance|1000|c:5,2s,2s,5' }
                    """, encoding='utf-8')
                    notes, errors = check_savedata.check(game, saved)
                    self.assertEqual(errors, [], notes)
                    self.assertTrue(any('EU-Alliance: 2 price entries' in n for n in notes), notes)
                    self.assertEqual(original, saved.read_bytes())

    def test_trimmed_deal_recovers_only_the_scanned_market_reference(self):
        run('''
        local F = ForeverFlip
        local s = F.Engine.scope()
        local m = F.Data.market(F.db, s)
        local function saved(id)
            return {key='i:'..id,id=id,kind='item',mode='flip',strategy='median',profit=10,
                    found=now-120,verified=now-10,market=421,exit=999,qty=5}
        end
        local a, b, c = saved(1), saved(2), saved(3)
        b.found = now-10
        local shared = {m=700,at=now-2}
        m.history[b.key] = {shared=shared}
        m.history[c.key] = {scan={at=now-120,market=230,low=97}}
        m.last = {at=now-120,stats={},deals={a,b,c}}
        assert(F.Scan.restore(s))
        local h = assert(m.history[a.key])
        assert(h.scan.market==421 and h.scan.at==now-120 and h.scan.recovered)
        assert(not h.scan.low and not h.units and not h.lots and not h.days and not h.sales)
        assert(not F.Market.marketReference(h,now).current and not F.Market.saleability(h,421,now).known)
        assert(not F.Trade.canBuy(a) and not a.verified and not b.verified)
        assert(m.history[b.key].shared==shared and F.Market.usual(m.history[b.key])==700)
        assert(m.history[b.key].scan.at==now-120)
        assert(m.history[c.key].scan.market==230 and not m.history[c.key].scan.recovered)
        local snap=assert(F.Share.snapshot())
        for _,it in ipairs(snap.items) do assert(it.key ~= a.key and it.key ~= b.key) end
        F.Market.recordFlow(h,{[0]=5,[1]=450},450,now)
        assert(not h.flow and not h.scan.recovered and h.scan.market==450)
        ''')

    def test_trimmed_prices_reject_partial_unread_unrelated_and_quick_entries(self):
        run('''
        local F = ForeverFlip
        local s=F.Engine.scope()
        local m=F.Data.market(F.db,s)
        local function check(patch,partial,at)
            local deal={key='c:50',id=50,kind='commodity',mode='flip',profit=20,market=89,found=now-120}
            for k,v in pairs(patch) do deal[k]=v end
            m.last={at=at or now-120,stats={},deals={deal},unread={[51]=true},partial=partial}
            F.Scan.last=nil
            assert(F.Scan.restore(s))
            assert(not m.history[deal.key],deal.key)
        end
        check({quick=true})
        check({anyEnding=true})
        check({key='c:51',id=51})
        check({id=88})
        check({kind='item'})
        check({found=now-121})
        check({found=now+1})
        check({market=0})
        check({},true)
        check({},false,now-15*86400)
        ''')

    def test_a_deal_without_prices_is_told(self):
        found = self.broken('c:6')
        self.assertTrue(any('c:5' in line for line in found), found)
        self.assertFalse(any('language' in line for line in found), found)

    def test_names_of_another_language_in_the_newest_scan_are_told(self):
        _, found = self.played('enUS', 'меч', 'Blade')
        self.assertTrue(any('1 gear entries of the newest scan' in line for line in found), found)


if __name__ == '__main__':
    unittest.main()
