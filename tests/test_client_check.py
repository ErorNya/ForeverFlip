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


if __name__ == '__main__':
    unittest.main()
