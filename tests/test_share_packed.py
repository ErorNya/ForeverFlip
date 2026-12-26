"""A history too large for FF3 goes packed (FF4), only to those who say they can read it, and the first
messages after a pause leave together."""
import base64
import unittest
import zlib

import lupa.lua51 as lupa

from test_addon import EXISTING, HERE, SETUP, load_lua, run, toc_files
from test_share_channel import SHARE


def client():
    """The simulated client with the game's own Deflate and Base64."""
    lua = lupa.LuaRuntime(unpack_returned_tuples=True, encoding=None)
    load_lua(lua, HERE / 'mock.lua')
    for path in toc_files():
        load_lua(lua, path)
    lua.execute(b"fire('ADDON_LOADED','ForeverFlip')")
    lua.execute(b"local ask=ForeverFlip.UI.confirmFrame if ask then ask:Hide() end")
    lua.execute(EXISTING)
    lua.execute(b"local s=ForeverFlip.db.settings;s.shareReceive=true;s.shareChannel=true;s.trace=nil")
    lua.execute(b"fire('AUCTION_HOUSE_SHOW')")
    wrap = lua.eval(b'function(f) return function(...) return f(...) end end')
    lua.globals()[b'C_EncodingUtil'] = lua.table_from({
        b'CompressString': wrap(lambda s, *_: zlib.compress(s, 6, -15)),
        b'DecompressString': wrap(lambda s, *_: zlib.decompress(s, -15)),
        b'EncodeBase64': wrap(lambda s, *_: base64.b64encode(s)),
        b'DecodeBase64': wrap(lambda s, *_: base64.b64decode(s, validate=True))})
    return lua


# A house of 400 items whose text takes about 110 parts, in a client that takes 60.
LARGE = SHARE + '''
addHistory(400, 7); fullScan(); Sh.BLOCK = 4096; Sh.BLOCK_PACKED = 4000
Enum.SendAddonMessageResult = nil
local plain = Sh.encode(Sh.snapshot())
local parts = math.ceil(#plain / Sh.CHUNK)
Sh.MAX_PARTS = 60
assert(parts > 60, parts)
'''


class PackedShareTests(unittest.TestCase):
    def test_a_history_too_large_for_ff3_arrives_whole(self):
        messages, plain = client().execute((LARGE + '''
        assert(Sh.send('GUILD'))
        run(6)  -- nobody says to read sections
        assert(sentMessages[1][2]:sub(1, 3) == '!V|')
        local total, packed = Sh.outbox[1].total, Sh.outbox[1].text
        assert(total <= 60 and packed:sub(1, 4) == 'FF4|', total)
        assert(#Sh.outbox[1].text < #plain / 3)
        run(total + 5)
        table.remove(sentMessages, 1)
        assert(#sentMessages == total, #sentMessages .. '/' .. total)
        assert(not Sh.built and not Sh.busy())
        local snap = Sh.decode(packed)
        assert(snap.history and Sh.encode(snap) == plain, 'the same text comes out')
        local texts = {}
        for i, m in ipairs(sentMessages) do texts[i] = m[2] end
        return table.concat(texts, '\\n'), plain''').encode())
        other = client()
        other.globals()[b'arrived'], other.globals()[b'plain'] = messages, plain
        other.execute((SHARE + '''Sh.BLOCK, Sh.BLOCK_PACKED = 4096, 4000
        local whole, begin = nil, Sh.decodeBegin
        Sh.decodeBegin = function(text) whole = text return begin(text) end
        for text in arrived:gmatch('[^\\n]+') do Sh.onMessage(Sh.PREFIX, text, 'GUILD', 'Friend-Realm') end
        run(20)
        assert(whole == plain, 'the text is whole')
        assert(#Sh.received == 1 and Sh.received[1].from:find('Friend', 1, true), #Sh.received)
        -- A first sender's prices wait for a second player to confirm them.
        assert(F.db.sharedHeld['Realm-Alliance']['c:10'])''').encode())

    def test_a_history_that_fits_stays_readable_for_every_version(self):
        client().execute((LARGE + '''
        Sh.MAX_PARTS = 5000
        assert(Sh.send('GUILD')); run(6)
        assert(Sh.outbox[1].text == plain)''').encode())

    def test_it_is_built_a_slice_a_frame(self):
        client().execute((LARGE + '''
        local calls, pack = 0, F.Compat.packText
        F.Compat.packText = function(...) calls = calls + 1 return pack(...) end
        local clock = 0
        function debugprofilestop() clock = clock + 1.5 return clock end
        local most, frames = 0, 0
        local built = Sh.build()
        while not built do
            most, calls, frames = math.max(most, calls), 0, frames + 1
            assert(frames < 20000)
            assert(not (Sh.building.text and Sh.building.records), 'the records go once the text has them')
            built = Sh.build()
        end
        assert(most >= 1 and most <= 4, most .. ' blocks in one frame')
        assert(Sh.encode(Sh.decode(built.text)) == plain)''').encode())

    def test_only_a_player_who_reads_it_is_sent_it(self):
        client().execute((LARGE + '''
        joined(); Sh.join()
        local at = Sh.enc(F.Scan.last.at)
        assert(Sh.send('CHANNEL')); run(4)
        local offer = sent('!H|')
        assert(offer and offer[2] == '!H|Realm-Alliance|' .. at .. '|4|5', offer and offer[2])
        request('Old-Realm'); run(0.5)
        assert(data() == 0, 'a version before FF4 asked')
        Sh.onMessage(Sh.PREFIX, '!R|Me|Realm-Alliance|' .. at .. '|4', 'CHANNEL', 'New-Realm'); run(14)
        assert(data() > 0)''').encode())

    def test_a_request_from_an_older_version_does_not_silence_the_others(self):
        run(SHARE + '''joined(); F.db.settings.shareReceive = true
        local at = Sh.enc(now - 60)
        local function other(text) Sh.onMessage(Sh.PREFIX, text, 'CHANNEL', 'Holder-Realm') end
        other('!H|Realm-Alliance|' .. at .. '|4')
        Sh.onMessage(Sh.PREFIX, '!R|Holder-Realm|Realm-Alliance|' .. at, 'CHANNEL', 'Old-Realm'); run(4)
        assert(sent('!R|')[2] == '!R|Holder-Realm|Realm-Alliance|' .. at .. '|4', 'asks for itself')
        -- A plain offer asked for by anyone is on its way to everyone.
        sentMessages = {}
        at = Sh.enc(now - 30)
        other('!H|Realm-Alliance|' .. at)
        Sh.onMessage(Sh.PREFIX, '!R|Holder-Realm|Realm-Alliance|' .. at, 'CHANNEL', 'Old-Realm'); run(4)
        assert(not sent('!R|'))''')

    def test_damaged_and_oversized_packs_are_refused(self):
        lua = client()
        lua.execute((LARGE + '''
        local Z = C_EncodingUtil
        local unpacked, inflate = 0, Z.DecompressString
        Z.DecompressString = function(...) local out = inflate(...) unpacked = math.max(unpacked, #out) return out end
        local function pack(text, bytes)
            return 'FF4|' .. Sh.enc(bytes or #text) .. '|' .. Z.EncodeBase64(Z.CompressString(text))
        end
        local small = 'FF3|Realm-Alliance|' .. Sh.enc(now) .. '|c:10,a,a,a,'
        assert(#Sh.decode(pack(small)).items == 1)
        assert(Sh.decode(pack(small, #small + 1)) == nil, 'another length than it says')
        assert(Sh.decode(pack(small) .. '|AAAA') == nil, 'more after the last block')
        assert(Sh.decode('FF4|' .. Sh.enc(#small) .. '|not base 64!') == nil)
        assert(Sh.decode('FF4|zzzzzzzz|AAAA') == nil and Sh.decode('FF4|0|') == nil and Sh.decode('FF4|') == nil)
        assert(Sh.decode(pack(pack(small))) == nil, 'a pack inside a pack')
        unpacked = 0
        local bomb = Z.EncodeBase64(Z.CompressString(string.rep('a', 6000000)))
        assert(#bomb > Sh.BLOCK_PACKED and Sh.decode('FF4|2s|' .. bomb) == nil and unpacked == 0)
        -- In the queue it goes the same way: dropped, and the next one is read.
        Sh.pending = {}
        Sh.onMessage(Sh.PREFIX, 'a:1:1:FF4|2s|AAAA', 'GUILD', 'Bad-Realm')
        for _ = 1, 5 do Sh.work() end
        assert(not Sh.working)''').encode())

    def test_a_client_that_cannot_unpack_refuses_it_quietly(self):
        run(SETUP + '''local S = ForeverFlip.Share
        assert(C_EncodingUtil == nil and S.decode('FF4|a|AAAA') == nil)''')


class AllowanceTests(unittest.TestCase):
    CODE = SHARE + '''addHistory(150, 7); fullScan()
        Enum.SendAddonMessageResult = %s
        local at = {}
        local start = now
        C_ChatInfo.SendAddonMessage = function() at[#at + 1] = now - start; return 0 end
        assert(Sh.send('GUILD')); run(12)
        '''

    def test_the_first_messages_after_a_pause_leave_together(self):
        run(self.CODE % '{ Success = 0, AddonMessageThrottle = 3, ChannelThrottle = 8 }' + '''
        assert(at[8] and at[8] < 2 and at[9] > at[1] + 0.9, at[8])
        assert(#at <= 8 + 13, #at)''')

    def test_a_client_that_tells_no_result_gets_one_a_second(self):
        run(self.CODE % 'nil' + 'assert(#at <= 13 and at[2] - at[1] >= 0.9, #at)')


if __name__ == '__main__':
    unittest.main()
