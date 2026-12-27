"""Every interface string passed to the translation function has a Ukrainian translation."""

import re
import unittest

from test_addon import ADDON, runtime, source
CALL = re.compile(r'\b(?:L|Locale\.text)\(\s*"((?:[^"\\]|\\.)*)"\s*\)')
ESCAPES = {'\\n': '\n', '\\"': '"', '\\\\': '\\'}


def unescape(text):
    return re.sub(r'\\[n"\\]', lambda m: ESCAPES[m.group(0)], text)


def placeholders(text):
    """The kinds of value a format string takes, in order; %% is a plain percent sign."""
    return re.findall(r'%[-+#0]*\d*(?:\.\d+)?([cdeEfgGiouqsxX])', text.replace('%%', ''))


def literals():
    found = set()
    for path in ADDON.rglob('*.lua'):
        if path.name == 'Locale.lua':
            continue
        for match in CALL.finditer(path.read_text(encoding='utf-8')):
            found.add(unescape(match.group(1)))
    return found


class LocaleTest(unittest.TestCase):
    def test_every_literal_is_translated(self):
        lua = runtime()
        uk = lua.eval('ForeverFlip.Locale.uk')
        missing = sorted(s for s in literals() if uk[s] is None)
        self.assertEqual(missing, [], 'missing Ukrainian translations')

    def test_a_translation_takes_the_same_values_in_the_same_order(self):
        # string.format raises on a missing or swapped %s and %d, and only for Ukrainian players.
        uk = runtime().eval('ForeverFlip.Locale.uk')
        wrong = [english for english, text in uk.items() if isinstance(english, str) and isinstance(text, str)
                 and placeholders(english) != placeholders(text)]
        self.assertEqual(wrong, [])

    def test_the_placeholders_are_found(self):
        self.assertEqual(placeholders('%d of %.1f at 5%% for %s (%+d, %02d)'), ['d', 'f', 's', 'd', 'd'])
        self.assertEqual(placeholders('5% less'), [])


class LocaleTableTest(unittest.TestCase):
    def test_no_key_is_translated_twice(self):
        import collections
        text = source('Locale.lua').read_text(encoding='utf-8')
        keys = re.findall(r'^    \["((?:[^"\\]|\\.)*)"\] =', text, re.M)
        twice = [k for k, n in collections.Counter(keys).items() if n > 1]
        self.assertEqual(twice, [])


if __name__ == '__main__':
    unittest.main()
