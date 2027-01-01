"""Every interface string passed to the translation function has a Ukrainian translation."""

import re
import unittest

from test_addon import ADDON, runtime, source
from test_classic_ui import classic
CALL = re.compile(r'\b(?:L|Locale\.text|phrase)\(')
STRING = re.compile(r'"((?:[^"\\\n]|\\.)*)"|\'((?:[^\'\\\n]|\\.)*)\'')
# Compared with, looked up by or joined to something: not a text of its own.
NOT_SHOWN = re.compile(r'(?:[=~]=|\[|\.\.)$')
ESCAPES = {'\\n': '\n', '\\"': '"', '\\\\': '\\'}


def unescape(text):
    return re.sub(r'\\[n"\\]', lambda m: ESCAPES[m.group(0)], text)


def placeholders(text):
    """The kinds of value a format string takes, in order; %% is a plain percent sign."""
    return re.findall(r'%[-+#0]*\d*(?:\.\d+)?([cdeEfgGiouqsxX])', text.replace('%%', ''))


def arguments(text, start):
    """The strings a call that opens before `start` may pass on: L("a") and L(x and "a" or "b")."""
    at, depth = start, 1
    while depth:
        string = STRING.match(text, at)
        if string:
            if depth == 1 and not NOT_SHOWN.search(text[start:at].rstrip()):
                yield unescape(string[1] if string[1] is not None else string[2])
            at = string.end()
            continue
        depth += {'(': 1, ')': -1}.get(text[at], 0)
        at += 1


def literals():
    found = set()
    for path in ADDON.rglob('*.lua'):
        if path.name == 'Locale.lua' or path.name.startswith(('Places', 'Traders')):
            continue  # the lists of places are packed text, where "L(" is a spot on a map
        text = path.read_text(encoding='utf-8')
        for match in CALL.finditer(text):
            found.update(s for s in arguments(text, match.end()) if re.search('[A-Za-z]', s))
    return found - {'no_data'}  # the key of a table of reasons (UI.qualityReason)


class LocaleTest(unittest.TestCase):
    def test_every_literal_is_translated(self):
        lua = runtime()
        uk = lua.eval('ForeverFlip.Locale.uk')
        missing = sorted(s for s in literals() if uk[s] is None)
        self.assertEqual(missing, [], 'missing Ukrainian translations')

    def test_the_strings_of_a_choice_are_found(self):
        def found(text):
            return list(arguments(text, text.index('(') + 1))
        self.assertEqual(found("""L(on and "a" or 'b "c"')"""), ['a', 'b "c"'])
        self.assertEqual(found("""L(kind == "x" and "a" or NAMES["y"])"""), ['a'])
        self.assertEqual(found("""L(name("x"), "a")"""), ['a'])

    def test_a_text_kept_in_a_table_is_translated(self):
        # These reach the translation through a variable, where the check above cannot see them.
        for build in (runtime, classic):
            with self.subTest(window=build.__name__):
                lua = build()
                uk = lua.eval('ForeverFlip.Locale.uk')
                messages = lua.eval('ForeverFlip.UI.shared.MESSAGES')
                self.assertEqual([text for text in messages.values() if uk[text] is None], [])
                codes = set()
                for path in ADDON.rglob('*.lua'):
                    codes.update(re.findall(r'\bnotify\("(\w+)"\)', path.read_text(encoding='utf-8')))
                self.assertIn('scan_cancelled', codes)
                self.assertEqual(sorted(c for c in codes if messages[c] is None and uk[c] is None), [],
                                 'the player would read the code')

    def test_the_filters_name_themselves_in_ukrainian(self):
        for n in (1, 2, 65):
            with self.subTest(deals=n):
                lua = runtime()
                lua.execute("""local s=ForeverFlip.db.settings
                ForeverFlip.Rules.apply(s,{allMinSaleChance=.6},{allMinSaleChance='percent'})""")
                note = lua.eval('function(n) return ForeverFlip.UI.common.hiddenNote({saleChance=n}) end')
                every = lua.eval("""function(n) return ForeverFlip.UI.common.hiddenNote(
                    {saleChance=n,cost=n,limits=n,weak=n,ready=n,kind=n}) end""")
                self.assertEqual(note(n), f'Hidden by the filters: {n} below Minimum sale chance 60%. '
                                          'Change them in Settings > Buying.')
                lua.execute("ForeverFlip.Locale.apply('uk')")
                self.assertEqual(note(n), f'Приховано фільтрами: {n} нижче мінімального шансу продажу 60%. '
                                          'Змінити їх можна в меню «Налаштування > Купівля».')
                self.assertEqual(re.findall('[A-Za-z]{2,}', every(n)), [])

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
