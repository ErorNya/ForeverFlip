"""A scan in sections (FF5): its size and prices, who is sent which copy, and what a broken transfer leaves."""
import random
import re
import unittest
import zlib

from test_share_channel import SHARE
from test_share_packed import client

PLAYER = SHARE + '''
F.db.settings.shareAuto, F.db.settings.shareChannel = false, false
Enum.SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, ChannelThrottle = 8 }
UnitName = function() return me end
F.AH.refreshPlayer()
GetChannelName = function() return 5 end
GetNumGroupMembers = function() return members end
C_ChatInfo.SendAddonMessage = function(_, text, channel, target) return send(text, channel, target) end
Sh.SECTION = 3000
scope = F.Engine.scope()
market = F.Data.market(F.db, scope).history
today = math.floor(now / 86400)
-- A number below `top` that looks random and is the same for every player.
local function mix(i, o, top) return (i * i * 31 + i * 7919 + o * 104729) % top end
-- `count` commodities and three times as many pieces of gear, a third of them seen on one day only.
function house(count)
    for i = 1, count * 4 do
        local gear, price = i > count, 20 + mix(i, 0, 99991)
        local days = {}
        for o = (gear and i % 3 == 0) and 0 or 6, 0, -1 do
            local m = math.floor(price * (1 + mix(i, o, 31) / 100))
            days[#days + 1] =
                { d = today - o, min = m - mix(i, o + 9, math.floor(m / 10) + 1), m = m, n = 3 + mix(i, o, 50), s = mix(i, o, 4) }
        end
        market[(gear and 'g:%d:#7' or 'c:%d'):format(2000 + i)] = { days = days, units = 3 }
    end
    fullScan()
end
-- A player whose own scan saw each item yesterday.
function knows(count)
    for i = 1, count * 4 do
        local price = 20 + mix(i, 0, 99991)
        market[(i > count and 'g:%d:#7' or 'c:%d'):format(2000 + i)] =
            { scan = { market = price, at = now - 86400 }, units = 5 }
    end
end
-- The items whose days have arrived.
function got()
    local items, gear = 0, 0
    for key, h in pairs(market) do
        local kind = h.days and #h.days > 0 and key:match('^(%a):2%d%d%d')
        items, gear = items + (kind and 1 or 0), gear + (kind == 'g' and 1 or 0)
    end
    return items, gear
end
'''


class Realm:
    """Players of one realm: what one addon sends reaches the others, within the client's allowance."""

    def __init__(self, free_whispers=True):
        self.players, self.wire, self.log = {}, [], []
        self.free_whispers, self.tokens, self.refused = free_whispers, {}, 0

    def join(self, name, code='', packs=True):
        lua = client()
        if not packs:  # as every version before 3.8.0: it does not know the question, nor the sections
            lua.globals()[b'C_EncodingUtil'] = None
        lua.globals()[b'me'], lua.globals()[b'members'] = name.encode(), 3
        lua.globals()[b'send'] = lambda text, channel, target: self.send(name, text, channel, target)
        lua.execute((PLAYER + code).encode())
        self.players[name], self.tokens[name] = lua, 10
        return lua

    def send(self, name, text, channel, target):
        assert 0 < len(text) <= 255 and b'\0' not in text, text
        if not (channel == b'WHISPER' and self.free_whispers):
            if self.tokens[name] < 1:
                self.refused += 1
                return 3
            self.tokens[name] -= 1
        self.wire.append((name, text, channel, target))
        return 0

    def run(self, seconds, until=None, lost=lambda text: False):
        """Returns the seconds that passed until `until` (a Lua condition of one player) held."""
        for quarter in range(int(seconds * 4)):
            for name, lua in self.players.items():
                self.tokens[name] = min(10, self.tokens[name] + 0.25)
                lua.execute(b'run(0.25)')
            sent, self.wire = self.wire, []
            for name, text, channel, target in sent:
                self.log.append((name, text, channel))
                for other, lua in self.players.items():
                    if (channel != b'WHISPER' or target.split(b'-')[0] == other.encode()) and not lost(text):
                        lua.globals()[b'fire'](b'CHAT_MSG_ADDON', b'ForeverFlip', text, channel, name.encode() + b'-Realm')
            if until and self.players[until[0]].eval(until[1].encode()):
                return quarter / 4
        if until:
            raise AssertionError(f'{until[1]} never held for {until[0]}')

    def copies(self, name):
        """The transfers `name` started, in order: 'sections' or 'text'."""
        seen = {}
        for sender, text, _ in self.log:
            if sender == name and text[:2] == b'!5':
                seen[text[2:6]] = 'sections'
            elif sender == name and text[:1] != b'!':
                seen[text.split(b':')[0]] = 'text'
        return list(seen.values())


class SectionTests(unittest.TestCase):
    def test_every_item_comes_back_with_its_counts_and_prices_within_1_percent(self):
        lua = client()
        lua.globals()[b'me'], lua.globals()[b'members'] = b'Me', 0
        lua.execute((PLAYER + '''house(300)
        local built = Sh.build(true)
        local text, parts = Sh.encode(Sh.snapshot()), math.ceil(#built.text / Sh.CHUNK)
        assert(built.text == text and built.parts < parts / 3, built.parts .. ' of ' .. parts)
        local want, gear, count = {}, false, 0
        for _, it in ipairs(Sh.decode(text).items) do want[it.key] = it end
        local function near(a, b) return a == b or a and b and math.abs(a - b) <= b * 0.01 + 0.5 end
        for _, data in ipairs(built.sections) do
            assert(not data:find('%z'))
            local ctx = Sh.sectionBegin(data)
            assert(Sh.sectionSome(ctx) and ctx.snap.at == F.Scan.last.at and ctx.snap.scope == scope)
            for _, it in ipairs(ctx.snap.items) do
                local w = want[it.key]
                want[it.key], count = nil, count + 1
                assert(near(it.m, w.m) and near(it.min, w.min) and it.n == w.n and #it.days == #w.days, it.key)
                gear = gear or it.key:sub(1, 1) == 'g'
                assert(not gear or it.key:sub(1, 1) == 'g', 'gear goes last')
                local days = {}
                for _, d in ipairs(w.days) do days[d.o] = d end
                for _, d in ipairs(it.days) do
                    local e = days[d.o]
                    assert(near(d.m, e.m) and near(d.min, e.min) and d.n == e.n and d.s == e.s, it.key)
                end
            end
        end
        assert(next(want) == nil and count >= 1200, count)''').encode())

    def test_it_is_written_and_read_a_slice_a_frame(self):
        realm = Realm()
        realm.join('Ann', '''house(300)
        local clock = 0
        function debugprofilestop() clock = clock + 1.5 return clock end
        local calls, most, pack = 0, 0, F.Compat.deflate
        F.Compat.deflate = function(...) calls = calls + 1 return pack(...) end
        local built = Sh.build()
        while not built do
            most, calls = math.max(most, calls), 0
            built = Sh.build()
        end
        assert(#built.sections > 10 and most >= 1 and most <= 2, most .. ' sections in one frame')''')

    def test_damaged_sections_bring_nothing_and_stop_nothing(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(20)')
        bob = realm.join('Bob')
        data = ann.eval(b'ForeverFlip.Share.build(true).sections[1]')
        try_one = bob.eval(b'''function(data)
            local S = ForeverFlip.Share
            local ctx = S.sectionBegin(data)
            local whole = ctx and S.sectionSome(ctx)
            for _, it in ipairs(whole and ctx.snap.items or {}) do assert(S.canonical(it.key), it.key) end
            return whole and true or false
        end''')
        plain = zlib.decompress(re.sub(b'\1[\1\2]', lambda m: b'\0' if m[0] == b'\1\1' else b'\1', data), -15)

        def pack(text):
            return re.sub(b'[\0\1]', lambda m: b'\1\1' if m[0] == b'\0' else b'\1\2', zlib.compress(text, 6, -15))
        self.assertTrue(try_one(data) and try_one(pack(plain)))
        dice = random.Random(5)
        for _ in range(300):
            at = dice.randrange(len(plain))
            try_one(pack(plain[:at] + bytes([dice.randrange(256)]) + plain[at + 1:]))
        for bad in (b'', b'x', data[:-9], data[9:], pack(plain[:-1]), pack(plain + b'x'),
                    pack(b'FF3|Realm-Alliance|a|zzzzzzzzzz|0,0,0,0,0,0,0,0,0,0,0|'), pack(b'FF3|Realm-Alliance|a|1|')):
            self.assertFalse(try_one(bad), bad)
        bob.execute(b'''local S = ForeverFlip.Share
        for _, text in ipairs({ '!5', '!5abcd01010101', '!5abcd00010101x', '!5abcd02010101x', '!5abcdzzzz0101x', '!5abcd0101zzzzx' }) do
            S.onMessage(S.PREFIX, text, 'GUILD', 'Evil-Realm')
        end
        assert(next(S.streams) == nil)
        S.onMessage(S.PREFIX, '!5abcd01010101x', 'GUILD', 'Evil-Realm')
        run(1)
        assert(#S.received == 0 and not S.working)''')


class WhoGetsWhatTests(unittest.TestCase):
    def test_the_guild_gets_sections_first_and_the_text_for_older_versions(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(60)')
        bob = realm.join('Bob', 'knows(60)')
        old = realm.join('Old', 'knows(60)', packs=False)
        ann.execute(b'assert(ForeverFlip.Share.send("GUILD"))')
        realm.run(400, ('Bob', '#ForeverFlip.Share.received == 1'))
        self.assertEqual(realm.copies('Ann'), ['sections'])
        self.assertEqual(bob.eval(b'got()')[0], 240)
        realm.run(900, ('Old', '#ForeverFlip.Share.received == 1'))
        self.assertEqual(realm.copies('Ann'), ['sections', 'text'])
        self.assertEqual(old.eval(b'got()')[0], 240)
        self.assertEqual(realm.refused, 0)
        bob.execute(b'''local S = ForeverFlip.Share
        assert(#S.received == 1 and next(S.streams) == nil)
        for _, r in pairs(S.inbox) do assert(r.held and next(r.parts) == nil, 'the text is not collected again') end''')

    def test_a_group_that_reads_sections_is_sent_nothing_else(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(20)')
        realm.join('Bob', 'knows(20)')
        realm.join('Cid', 'knows(20)')
        ann.execute(b'assert(ForeverFlip.Share.send("PARTY"))')
        realm.run(200, ('Ann', 'not ForeverFlip.Share.busy()'))
        self.assertEqual(realm.copies('Ann'), ['sections'])
        self.assertEqual(ann.eval(b'ForeverFlip.Engine.message'), b'share_sent')

    def test_a_packed_text_is_left_out_when_someone_reads_sections(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(60) Sh.MAX_PARTS = 90')
        realm.join('Bob', 'knows(60)')
        ann.execute(b'assert(ForeverFlip.Share.send("GUILD"))')
        realm.run(400, ('Ann', 'not ForeverFlip.Share.busy()'))
        self.assertTrue(ann.eval(b'not ForeverFlip.Share.built and not ForeverFlip.Share.building'))
        self.assertEqual(realm.copies('Ann'), ['sections'])

    def test_one_player_gets_the_copy_they_read(self):
        for packs, copy in ((True, 'sections'), (False, 'text')):
            realm = Realm()
            ann = realm.join('Ann', 'house(20)')
            realm.join('Bob', 'knows(20)', packs=packs)
            ann.execute(b'assert(ForeverFlip.Share.send("WHISPER", "Bob"))')
            realm.run(300, ('Bob', '#ForeverFlip.Share.received == 1'))
            self.assertEqual(realm.copies('Ann'), [copy])

    def test_a_player_who_has_the_scan_or_takes_none_is_sent_nothing(self):
        for reason in (b'ForeverFlip.db.settings.shareReceive = false',
                       b'ForeverFlip.Share.hold(scope, theirs)'):
            realm = Realm()
            ann = realm.join('Ann', 'house(20)')
            bob = realm.join('Bob')
            bob.globals()[b'theirs'] = ann.eval(b'ForeverFlip.Scan.last.at')
            bob.execute(reason)
            ann.execute(b'assert(ForeverFlip.Share.send("WHISPER", "Bob"))')
            realm.run(20, ('Ann', 'not ForeverFlip.Share.busy()'))
            self.assertEqual(realm.copies('Ann'), [])
            self.assertEqual(ann.eval(b'ForeverFlip.Engine.message'), b'share_declined')
            self.assertTrue(ann.eval(b'not ForeverFlip.Share.built and not ForeverFlip.Share.building'))

    def test_the_realm_channel_serves_both_and_sections_go_first(self):
        realm = Realm()
        channel = 'F.db.settings.shareChannel = true '
        ann = realm.join('Ann', 'house(60)' + channel)
        realm.join('Bob', 'knows(60)' + channel)
        realm.join('Cid', 'knows(60)' + channel)
        realm.join('Old', 'knows(60)' + channel, packs=False)
        ann.execute(b'assert(ForeverFlip.Share.send("CHANNEL"))')
        realm.run(400, ('Bob', '#ForeverFlip.Share.received == 1'))
        realm.run(900, ('Old', '#ForeverFlip.Share.received == 1'))
        self.assertEqual(realm.copies('Ann'), ['sections', 'text'])


class LargeHouseTests(unittest.TestCase):
    """A scan no text can carry: past S.PACKED_TEXT, or more than S.MAX_PARTS packed."""

    LIMITS = {'longer than a packed text': 'Sh.MAX_PARTS, Sh.PACKED_TEXT = 20, 10000 ',
              'too many parts packed': 'Sh.MAX_PARTS = 5 '}
    CHANNEL = 'F.db.settings.shareChannel = true '

    def test_it_reaches_everyone_who_reads_sections(self):
        for name, limit in self.LIMITS.items():
            for send in ('"GUILD"', '"PARTY"', '"WHISPER", "Bob"', '"CHANNEL"'):
                with self.subTest(name, send=send):
                    realm = Realm()
                    ann = realm.join('Ann', 'house(60) ' + limit + self.CHANNEL)
                    self.assertGreater(ann.eval(b'#ForeverFlip.Share.encode(ForeverFlip.Share.snapshot())'), 10000)
                    bob = realm.join('Bob', 'knows(60) ' + self.CHANNEL)
                    realm.join('Old', 'knows(60) ' + self.CHANNEL, packs=False)
                    ann.execute(f'assert(ForeverFlip.Share.send({send}))'.encode())
                    realm.run(400, ('Bob', '#ForeverFlip.Share.received == 1'))
                    realm.run(20, ('Ann', 'not ForeverFlip.Share.busy()'))
                    self.assertEqual(realm.copies('Ann'), ['sections'])
                    self.assertEqual(bob.eval(b'got()')[0], 240)
                    self.assertEqual(ann.eval(b'ForeverFlip.Engine.message'), b'share_sent')

    def test_the_message_says_why_nothing_was_sent(self):
        for name, limit in self.LIMITS.items():
            for bob, packs, message in (('F.db.settings.shareReceive = false', True, b'share_declined'),
                                        ('', False, b'share_no_answer')):
                for send in ('"GUILD"', '"WHISPER", "Bob"'):
                    with self.subTest(name, message=message, send=send):
                        realm = Realm()
                        ann = realm.join('Ann', 'house(60) ' + limit)
                        realm.join('Bob', bob, packs=packs)
                        ann.execute(f'assert(ForeverFlip.Share.send({send}))'.encode())
                        realm.run(30, ('Ann', 'not ForeverFlip.Share.busy()'))
                        self.assertEqual(realm.copies('Ann'), [])
                        self.assertEqual(ann.eval(b'ForeverFlip.Engine.message'), message)

    def test_gear_past_the_most_sections_a_receiver_takes_stays_out(self):
        realm = Realm()
        few = 'Sh.MOST_SECTIONS = 5 '
        ann = realm.join('Ann', 'house(60) Sh.SECTION, Sh.MAX_PARTS = 1000, 5 ' + few)
        bob = realm.join('Bob', 'knows(60) ' + few)
        ann.execute(b'assert(ForeverFlip.Share.send("GUILD"))')
        realm.run(400, ('Bob', '#ForeverFlip.Share.received == 1'))
        items, gear = bob.eval(b'got()')
        self.assertEqual(items - gear, 60, 'every commodity is among them')
        self.assertTrue(0 < gear < 180, gear)


class HistoryTests(unittest.TestCase):
    def test_both_sides_keep_what_was_shared_and_how_many_asked(self):
        channel = 'F.db.settings.shareChannel = true '
        for send, how, takers in (('"GUILD"', 'GUILD', 2), ('"PARTY"', 'PARTY', 2), ('"WHISPER", "Bob"', 'WHISPER', 1),
                                  ('"CHANNEL"', 'CHANNEL', 1)):
            with self.subTest(how=how):
                realm = Realm()
                ann = realm.join('Ann', 'house(20)' + channel)
                bob = realm.join('Bob', 'knows(20)' + channel)
                realm.join('Cid', 'knows(20)' + channel)
                ann.execute(f'assert(ForeverFlip.Share.send({send}))'.encode())
                realm.run(900, ('Ann', 'not ForeverFlip.Share.busy()'))
                ann.execute(f"""local log = ForeverFlip.db.shareLog
                local e = log[1]
                assert(#log == 1 and e.what == 'sent' and e.how == '{how}' and e.items >= 80, #log)
                assert(e.takers == {takers}, e.takers)
                assert(e.who == {"'Bob'" if how == 'WHISPER' else 'nil'}, tostring(e.who))""".encode())
                realm.run(60, ('Bob', '#ForeverFlip.Share.received == 1'))
                bob.execute(b"""local log = ForeverFlip.db.shareLog
                assert(#log == 1 and log[1].what == 'in' and log[1].who:find('^Ann') and log[1].items >= 80)""")

    def test_an_offer_nobody_takes_is_kept_as_not_sent(self):
        for send in ('"WHISPER", "Bob"', '"CHANNEL"'):
            with self.subTest(send=send):
                realm = Realm()
                ann = realm.join('Ann', 'house(20) F.db.settings.shareChannel = true')
                realm.join('Bob', 'F.db.settings.shareReceive = false')
                ann.execute(f'assert(ForeverFlip.Share.send({send}))'.encode())
                realm.run(30, ('Ann', 'not ForeverFlip.Share.busy()'))
                ann.execute(b"""local log = ForeverFlip.db.shareLog
                assert(#log == 1 and log[1].what == 'none' and log[1].takers == 0 and log[1].items >= 80)""")

    def test_a_refused_part_is_kept_as_stopped_and_the_list_is_short(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(200)')
        realm.join('Bob', 'knows(200)')
        ann.execute(b'assert(ForeverFlip.Share.send("WHISPER", "Bob"))')
        realm.run(400, ('Bob', 'got() >= 250'))
        ann.execute(b"""local S, log = ForeverFlip.Share
        C_ChatInfo.SendAddonMessage = function() return 9 end
        run(5)
        log = ForeverFlip.db.shareLog
        assert(#log == 1 and log[1].what == 'stopped' and log[1].who == 'Bob')
        for i = 1, S.LOG + 3 do
            S.mergeEnd({ snap = { scope = scope, at = now }, merged = i, from = 'P' .. i, how = 'GUILD' })
        end
        assert(#log == S.LOG and log[1].who == 'P' .. S.LOG + 3, #log)
        S.mergeEnd({ snap = { scope = scope, at = now }, merged = 5, from = 'community', how = 'community' })
        assert(log[1].who ~= 'community', 'Sync has cells of its own')""")


class BrokenTransferTests(unittest.TestCase):
    def test_no_encoded_copy_survives_the_transfer_or_a_cancelled_offer(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(20) F.db.settings.shareChannel=true')
        realm.join('Bob', 'knows(20)')
        ann.execute(b'''local S=ForeverFlip.Share
        refs=setmetatable({},{__mode='v'})
        local build=S.build
        S.build=function(...)
            local result=build(...)
            if result then refs[1], refs[2]=result,result.sections end
            return result
        end
        assert(S.send('WHISPER','Bob'))''')
        realm.run(300, ('Bob','#ForeverFlip.Share.received==1'))
        ann.execute(b'''local S=ForeverFlip.Share
        assert(not S.busy())
        collectgarbage('collect')
        assert(next(refs)==nil)
        assert(S.send('CHANNEL'))
        run(1)
        assert(refs[1] and refs[2] and S.busy())
        S.leave()
        collectgarbage('collect')
        assert(next(refs)==nil and not S.busy())''')

    def test_what_arrived_stays_and_the_scan_can_come_again(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(200)')
        bob = realm.join('Bob', 'knows(200)')
        ann.execute(b'assert(ForeverFlip.Share.send("WHISPER", "Bob"))')
        realm.run(400, ('Bob', 'got() >= 250'))
        ann.execute(b'''local S = ForeverFlip.Share
        assert(S.messagesLeft() > 10)
        C_ChatInfo.SendAddonMessage = function() return 9 end''')  # Ann leaves
        items, gear = bob.eval(b'got()')
        self.assertGreaterEqual(items - gear, 200, 'every commodity is in before the gear')
        realm.run(400)
        bob.execute(b'''local S = ForeverFlip.Share
        assert(next(S.streams) == nil and #S.received == 0)
        assert(next(ForeverFlip.db.sharedSeen) == nil, 'the scan counts as not received')''')
        self.assertEqual(bob.eval(b'got()')[0], items)
        ann.execute(b'''C_ChatInfo.SendAddonMessage = function(_, text, channel, target) return send(text, channel, target) end
        assert(ForeverFlip.Share.send("WHISPER", "Bob"))''')
        realm.run(400, ('Bob', '#ForeverFlip.Share.received == 1'))
        self.assertEqual(bob.eval(b'got()')[0], 800)

    def test_a_logout_in_the_middle_lets_the_scan_come_again(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(200)')
        bob = realm.join('Bob', 'knows(200)')
        ann.execute(b'assert(ForeverFlip.Share.send("WHISPER", "Bob"))')
        realm.run(400, ('Bob', 'got() >= 250'))
        bob.execute(b'''assert(next(ForeverFlip.db.sharedSeen))
        ForeverFlip.Share.dropUnread()
        assert(next(ForeverFlip.db.sharedSeen) == nil)''')

    def test_the_text_fills_in_for_a_section_that_lost_a_part(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(20)')
        bob = realm.join('Bob', 'knows(20)')
        ann.execute(b'assert(ForeverFlip.Share.send("GUILD"))')
        realm.run(900, ('Bob', '#ForeverFlip.Share.received == 1'), lost=lambda text: text[:2] == b'!5' and text[6:12] == b'020902')
        self.assertEqual(realm.copies('Ann'), ['sections', 'text'])
        self.assertEqual(bob.eval(b'got()')[0], 80)

    def test_a_damaged_section_lets_the_text_bring_the_rest(self):
        for section in (b'01', b'02', b'03'):
            with self.subTest(section=section):
                realm = Realm()
                ann = realm.join('Ann', 'house(20)')
                bob = realm.join('Bob', 'knows(20)')
                send = realm.send

                def damage(name, text, channel, target):
                    if text[:2] == b'!5' and text[6:8] == section and text[10:12] == b'01':
                        text = text[:20] + b'xx' + text[22:]
                    return send(name, text, channel, target)

                realm.send = damage
                ann.execute(b'assert(ForeverFlip.Share.send("GUILD"))')
                realm.run(900, ('Bob', '#ForeverFlip.Share.received == 1'))
                self.assertEqual(realm.copies('Ann'), ['sections', 'text'])
                self.assertEqual(bob.eval(b'got()')[0], 80)

    def test_a_scan_that_breaks_off_before_its_first_merge_can_come_again(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(20)')
        realm.join('Bob', 'knows(20)')
        ann.execute(b'assert(ForeverFlip.Share.send("GUILD"))')
        realm.run(400, ('Bob', '#ForeverFlip.Share.received == 1'))
        parts = [text for name, text, _ in realm.log if name == 'Ann' and text[:2] == b'!5']
        late = realm.join('Cid', 'knows(20)')
        for text in parts[:-1] + [b'abcd:1:2:FF3|x']:  # Ann's next transfer starts at once
            late.globals()[b'fire'](b'CHAT_MSG_ADDON', b'ForeverFlip', text, b'GUILD', b'Ann-Realm')
        late.execute(b'''run(30)
        assert(got() > 0, 'what arrived is kept')
        assert(#ForeverFlip.Share.received == 0 and next(ForeverFlip.db.sharedSeen) == nil)''')


class WhisperPaceTests(unittest.TestCase):
    def seconds(self, free, channel=b'WHISPER'):
        realm = Realm(free_whispers=free)
        ann = realm.join('Ann', 'house(200)')
        realm.join('Bob', 'knows(200)')
        ann.globals()[b'to'] = channel
        ann.execute(b'assert(ForeverFlip.Share.send(to, "Bob")) run(0)')
        took = realm.run(900, ('Bob', '#ForeverFlip.Share.received == 1'))
        self.assertEqual(realm.players['Bob'].eval(b'got()')[0], 800)
        parts = sum(who == 'Ann' and text.startswith(b'!5') for who, text, _ in realm.log)
        return took, parts, realm.refused

    def test_whispers_go_faster_where_the_client_lets_them(self):
        took, parts, refused = self.seconds(True)
        self.assertTrue(refused == 0 and took < parts * 0.4 + 10, (took, parts, refused))
        # A client that counts whispers too refuses one now and then, and no part is lost.
        took, parts, refused = self.seconds(False)
        self.assertTrue(0 < refused < 10 and took < parts * 1.1 + 10, (took, parts, refused))
        took, parts, refused = self.seconds(True, b'PARTY')
        self.assertTrue(refused == 0 and parts - 12 < took, (took, parts, refused))


class UnknownNameTests(unittest.TestCase):
    """The client takes a whisper to any name and only prints that nobody online has it."""

    def realm(self, packs=True):
        realm = Realm()
        ann = realm.join('Ann', 'house(20)', packs=packs)
        ann.execute(b'''ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
        lines = 0
        C_ChatInfo.SendAddonMessage = function(_, text, channel, target)
            if channel == 'WHISPER' and target ~= 'Bob Stone' then
                missing = target
                return 0
            end
            return send(text, channel, target)
        end
        function tick()
            run(0.25)
            if missing then
                lines, missing = lines + 1, fire('CHAT_MSG_SYSTEM', ERR_CHAT_PLAYER_NOT_FOUND_S:format(missing))
            end
        end''')
        return ann

    def test_a_scan_to_a_name_nobody_has_stops_at_the_first_message(self):
        ann = self.realm()
        ann.execute(b'''local S = ForeverFlip.Share
        assert(S.send('WHISPER', ' bob '))
        for _ = 1, 80 do tick() end
        assert(lines == 1 and not S.busy() and not S.built and not S.building, lines)
        assert(ForeverFlip.Engine.message == 'share_no_player', ForeverFlip.Engine.message)''')

    def test_refused_question_cannot_queue_the_full_history(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(20)')
        ann.execute(b'''local S = ForeverFlip.Share
        attempts=0
        C_ChatInfo.SendAddonMessage = function()
            attempts=attempts+1
            return 9
        end
        assert(S.send('WHISPER', 'Bob'))
        run(20)
        assert(attempts==1 and not S.busy() and ForeverFlip.Engine.message=='error')''')

    def test_queued_question_waits_for_client_throttle_before_starting_reply_timer(self):
        realm = Realm()
        ann = realm.join('Ann', 'house(20)')
        realm.join('Bob', 'F.db.settings.shareReceive=false')
        ann.execute(b'''local S = ForeverFlip.Share
        S.nextSend=GetTime()+10
        assert(S.send('WHISPER', 'Bob'))''')
        realm.run(20)
        self.assertEqual(realm.copies('Ann'), [])
        self.assertEqual(ann.eval(b'ForeverFlip.Engine.message'), b'share_declined')

    def test_a_player_who_left_ends_only_their_own_copy(self):
        ann = self.realm(packs=False)
        ann.execute(b'''local S = ForeverFlip.Share
        assert(S.send('WHISPER', 'Gone') and S.send('GUILD'))
        for _ = 1, 40 do tick() end
        assert(lines >= 1 and lines < 10, lines)
        assert(S.busy() and S.outbox[1].channel == 'GUILD', 'the guild still gets it')
        fire('CHAT_MSG_SYSTEM', "No player named 'Someone' is currently playing.")
        assert(S.busy())''')


if __name__ == '__main__':
    unittest.main()
