"""Transfer boundaries in isolated Lua clients. All messages stay inside the fixture."""

import unittest

from test_addon import run
from test_share_packed import client


SCAN = '''
local F, S = ForeverFlip, ForeverFlip.Share
local at, scope = now - 900, F.Engine.scope()
local head = 'FF3|' .. scope .. '|' .. S.enc(at) .. '|'
local row = 'c:70001,a,a,1,'
local history = F.Data.market(F.db, scope).history
local function receive(msg)
    S.onMessage(S.PREFIX, msg, 'GUILD', 'Friend-Realm')
end
'''


class TransferTests(unittest.TestCase):
    def test_numeric_settings_keep_both_limits_in_each_unit(self):
        run('''local R = ForeverFlip.Rules
        for key, field in pairs(R.FIELDS) do
            for _, unit in ipairs({'exact', 'percent'}) do
                local spec = field[unit]
                if spec then
                    for _, n in ipairs({spec.min, spec.max}) do
                        local text = R.export({[key] = n, settingsUnits = {[key] = unit}})
                        local pack = R.import(text)
                        assert(pack and pack.settings[key] == n and pack.units[key] == unit, text)
                    end
                end
            end
        end''')

    def test_an_empty_or_broken_paste_allows_a_complete_retry(self):
        run(SCAN + '''
        local ok, why = S.import(head)
        assert(not ok and why == 'share_invalid', 'header accepted without prices')
        for _, body in ipairs({'c:70001,', row .. ';c:70002,b,', row .. ';c:999oops,1,1,1,',
            row .. ';c:32,1,1,1,0.', row .. ';c:32,1,1,1,0.1.1.1.1/', row .. ';'}) do
            S.import(head .. body)
            run(1)
            assert(not S.received[1] and not history['c:70001'], 'partial scan merged')
            assert(not F.db.sharedSeen[scope .. '@' .. at], 'retry blocked')
        end
        assert(S.import(head .. row))
        run(1)
        assert(S.received[1].items == 1 and history['c:70001'].shared.m == 10)
        ''')

    def test_bad_input_type_does_not_throw_or_reserve_a_scan(self):
        run(SCAN + '''
        for _, bad in ipairs({false, {}, 0}) do
            assert(select(2, S.import(bad)) == 'share_invalid')
        end
        assert(select(2, S.import(nil)) == 'share_invalid')
        assert(not S.working and not S.received[1])
        ''')

    def test_discarding_held_chunks_resets_the_count_for_a_reused_id(self):
        run(SCAN + '''
        S.hold(scope, now)
        receive('abcd:2:2:discard')
        receive('abcd:1:2:FF3|' .. scope .. '|' .. S.enc(now) .. '|')
        receive('abcd:1:2:' .. head)
        assert(#S.pending == 0)
        receive('abcd:2:2:' .. row)
        assert(#S.pending == 1 and S.pending[1].text == head .. row)
        ''')

    def test_a_later_section_cannot_switch_to_an_unrelated_realm(self):
        client().execute((SCAN + '''
        local function send(section, realm, id)
            local text = 'FF3|' .. realm .. '|' .. S.enc(at) .. '|c:' .. id .. ',a,a,1,'
            local data = S.sectionsSome(S.sectionsBegin(text))[1]
            assert(#data <= S.PART)
            receive('!5abcd0' .. section .. '020101' .. data)
        end
        for i = 70001, 70002 do
            history['c:' .. i] = {scan = {at = at - 900, market = 10}, units = 5}
        end
        send(1, scope, 70001)
        send(2, 'Other-Alliance', 70002)
        run(1)
        assert(history['c:70001'].shared.m == 10)
        assert(not history['c:70002'].shared, 'foreign price in own history')
        assert(not S.received[1] and not F.db.sharedSeen[scope .. '@' .. at])
        ''').encode())

    def test_a_section_has_to_use_every_column_even_when_read_in_slices(self):
        client().execute((SCAN + r'''
        local text = head .. row .. ';c:70002,b,b,2,'
        local data = S.sectionsSome(S.sectionsBegin(text))[1]
        local ctx = S.sectionBegin(data)
        assert(ctx.left == 2 and S.sectionSome(ctx) and #ctx.snap.items == 2)
        local columns = ctx.text:sub(#head + 3)
        for _, count in ipairs({'0', '1', '3'}) do
            local bad = F.Compat.deflate(head .. count .. '|' .. columns)
            local read = S.sectionBegin((bad:gsub('[%z\1]', {['\0']='\1\1', ['\1']='\1\2'})))
            if read then
                local ok
                repeat ok = S.sectionSome(read, function() return true end) until ok ~= nil
                assert(not ok, 'accepted ' .. count .. ' items in a two-item section')
            end
        end
        ''').encode())
