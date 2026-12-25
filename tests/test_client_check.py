"""/ff client lists which newer game calls exist and whether the ones the addon relies on work."""

import unittest

from test_addon import HERE
from test_unread_records import client


CHECK = b'''
local shown
ForeverFlip.UI.showText = function(_, text) shown = text end
SlashCmdList.FOREVERFLIP('client')
return shown
'''


class ClientCheckTests(unittest.TestCase):
    def test_a_client_with_none_of_them_is_told_apart_from_one_that_compresses(self):
        old = client(False).execute(CHECK).decode()
        self.assertIn('Saved history stays uncompressed in this client.', old)
        self.assertRegex(old, r'Missing: .*C_EncodingUtil\.CompressString')
        self.assertIn('A frozen table refuses a write: no', old)
        new = client(True).execute(CHECK).decode()
        self.assertRegex(new, r'The game has: .*C_EncodingUtil\.DecodeBase64')
        self.assertRegex(new, r'Saved history: \d+ bytes became \d+ .* The same text: yes')

    def test_the_icon_it_tries_is_in_the_package(self):
        self.assertTrue((HERE.parent / 'ForeverFlip' / 'Media' / 'Codex-check.svg').is_file())
        self.assertIn('*.svg', (HERE.parent / 'tools' / 'build.py').read_text(encoding='utf-8'))

    WHISPERS = b'''
        GetTime = function() return now - 1000000 end -- the frame clock, as in the game: not the time of day
        local F, sent = ForeverFlip, {}
        UnitName = function() return 'Lasqa', surname end
        F.AH.refreshPlayer()
        Ambiguate = function(name) return (name:gsub('%-Realm$', '')) end
        Enum.SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, ChannelThrottle = 8 }
        C_ChatInfo = { SendAddonMessage = function(prefix, text, channel, target)
            assert(#text == 255 and channel == 'WHISPER' and not text:find('%z'), channel)
            if allowance then
                if allowance < 1 then return 3 end
                allowance = allowance - 1
            end
            sent[#sent + 1] = { prefix, change and change(text) or text, target }
            return 0
        end }
        local shown
        F.UI.showText = function(_, text) shown = text end
        SlashCmdList.FOREVERFLIP('client')
        assert(not shown, 'the text waits for the whispers')
        for _ = 1, 200 do
            run(0.25)
            allowance = allowance and allowance + 0.25
            local wire = sent
            sent = {}
            for _, m in ipairs(wire) do
                if m[3]:gsub('%-Realm$', '') == online then
                    fire('CHAT_MSG_ADDON', m[1], m[2], 'WHISPER', online .. '-Realm')
                end
                fire('CHAT_MSG_ADDON', 'OtherAddon', '!T01', 'WHISPER', m[3])
            end
            if shown then return shown end
        end
        error('no result')'''

    def check(self, before, online=b'Lasqa Twinpeaks'):
        lua = client(True)
        lua.globals()[b'surname'], lua.globals()[b'online'] = b'Twinpeaks', online
        lua.execute(before)
        return lua.execute(self.WHISPERS).decode()

    def test_it_whispers_to_the_full_name_and_compares_every_byte(self):
        text = self.check(b'')
        self.assertRegex(text, r'Whispers to yourself: 30 of 30 came back in [\d.]+ s, 30 of them unchanged')
        self.assertIn('The game slowed them down: no', text)
        self.assertIn('An answer to their sender arrives: yes', text)
        self.assertIn('Your own messages are recognized: yes', text)

    def test_a_client_that_counts_whispers_too_is_told(self):
        text = self.check(b'allowance = 10')
        self.assertRegex(text, r'30 of 30 came back in [\d.]+ s, 30 of them unchanged')
        self.assertIn('The game slowed them down: yes', text)

    def test_changed_and_lost_whispers_are_told_apart(self):
        text = self.check(b"change = function(text) return (text:gsub('\\200', '?')) end")
        self.assertRegex(text, r'30 of 30 came back in [\d.]+ s, \d of them unchanged')
        text = self.check(b'', online=b'Lasqa')
        self.assertIn('Whispers to yourself: 0 of 30 came back in 0.0 s, 0 of them unchanged', text)


if __name__ == '__main__':
    unittest.main()
