"""Gear keys by the game's ending number, the same in every client language, and the move of what
was saved under translated names."""
import unittest

from test_addon import SETUP, run


class GearKeyTests(unittest.TestCase):
    def test_a_learned_ending_moves_saved_data_at_the_next_login(self):
        run(SETUP + """local F, U = ForeverFlip, ForeverFlip.Util
        F.db.gearEndings, F.db.gearPending = {}, nil
        U.endingsChanged()
        local old = U.key('gear', 527, 'Wolf Blade of the Tiger')
        assert(old == 'g:527:wolf blade of the tiger')
        local market = F.Data.market(F.db, F.Engine.scope())
        market.history[old] = { days = { { d = 5, m = 100 } } }
        local char = F.Engine.char()
        char.positions[old] = { qty = 2, cost = 500 }
        F.db.shopping = { [old] = { max = 90, qty = 1 } }
        char.journal[#char.journal + 1] = { key = old, kind = 'buy' }
        local link = '|cff1eff00|Hitem:527::::::::22:1484::1:1:12727|h[Wolf Blade of the Tiger]|h|r'
        assert(U.endingFromLink(527, link) == 14307)
        U.learnEnding(527, U.endingFromLink(527, link), U.linkName(link))
        assert(U.key('gear', 527, 'Wolf Blade of the Tiger') == old, 'not in the middle of a session')
        assert(F.Data.adoptEndings(F.db) == 1)
        local new = 'g:527:#14307'
        assert(U.key('gear', 527, 'Wolf Blade of the Tiger') == new)
        local item = U.parseKey(new)
        assert(item.suffix == 14307 and item.name == 'wolf blade of the tiger')
        assert(market.history[new].days[1].m == 100 and market.history[old] == nil)
        assert(char.positions[new].qty == 2 and F.db.shopping[new].max == 90)
        assert(char.journal[#char.journal].key == new)
        assert(not U.otherLanguage(new) and U.otherLanguage('g:527:#14308'))
        assert(U.currentKey(old) == new)""")

    def test_an_ending_first_seen_in_a_scan_joins_its_numbered_history_at_once(self):
        run(SETUP + """local F, U = ForeverFlip, ForeverFlip.Util
        F.db.gearEndings, F.db.gearPending = {}, nil
        U.endingsChanged()
        local function link(bonus, name)
            return '|cff1eff00|Hitem:527::::::::22:1484::1:1:' .. bonus .. '|h[' .. name .. ']|h|r'
        end
        assert(U.otherLanguage('g:527:#14307'), 'the site brought it, this client has no name for it')
        U.learnEnding(527, U.endingFromLink(527, link(12727, 'x')), 'Wolf Blade of the Tiger')
        assert(U.key('gear', 527, 'Wolf Blade of the Tiger') == 'g:527:#14307')
        assert(U.parseKey('g:527:#14307').name == 'wolf blade of the tiger')
        assert(not U.otherLanguage('g:527:#14307'))
        -- Data saved under a name in an earlier session keeps it until the login moves it.
        local history = F.Data.market(F.db, F.Engine.scope()).history
        history['g:527:wolf blade of the bear'] = { days = { { d = 5, m = 100 } } }
        U.learnEnding(527, 14308, 'Wolf Blade of the Bear')
        assert(U.key('gear', 527, 'Wolf Blade of the Bear') == 'g:527:wolf blade of the bear')
        -- A number that already has another name is left to the login too.
        U.learnEnding(527, 14307, 'Wolf Blade of the Owl')
        assert(U.endingName(527, 14307) == 'wolf blade of the tiger')
        F.Data.adoptEndings(F.db)
        assert(history['g:527:#14308'] and not history['g:527:wolf blade of the bear'])""")

    def test_what_was_saved_under_a_name_keeps_the_name_until_the_login(self):
        run(SETUP + """local F, U = ForeverFlip, ForeverFlip.Util
        F.db.gearEndings, F.db.gearPending = {}, nil
        U.endingsChanged()
        local old, other = 'g:527:wolf blade of the bear', 'Alt - Realm'
        F.db.chars[other] = { positions = { [old] = { qty = 1, cost = 500 } } }
        U.learnEnding(527, 14308, 'Wolf Blade of the Bear')
        assert(U.key('gear', 527, 'Wolf Blade of the Bear') == old, 'the stock keeps its cost')
        F.db.shopping = { ['g:527:wolf blade of the owl'] = { max = 90 } }
        U.learnEnding(527, 14309, 'Wolf Blade of the Owl')
        assert(U.key('gear', 527, 'Wolf Blade of the Owl') == 'g:527:wolf blade of the owl')
        F.Data.adoptEndings(F.db)
        assert(F.db.chars[other].positions['g:527:#14308'].cost == 500 and F.db.shopping['g:527:#14309'])
        assert(U.key('gear', 527, 'Wolf Blade of the Bear') == 'g:527:#14308')""")

    def test_another_client_language_keeps_the_numbered_data(self):
        run(SETUP + """local F, U = ForeverFlip, ForeverFlip.Util
        F.db.gearEndings, F.db.gearPending, F.db.gearLocale = {}, nil, nil
        U.endingsChanged()
        U.learnEnding(527, 14307, 'Blade of the Tiger')
        F.Data.adoptEndings(F.db)
        local market = F.Data.market(F.db, F.Engine.scope())
        market.history['g:527:#14307'] = { days = { { d = 5, m = 100 } } }
        GetLocale = function() return 'ruRU' end
        F.Data.adoptEndings(F.db)
        assert(U.parseKey('g:527:#14307').name == '')
        -- The Russian name's own data, from before its number was known.
        local ru = 'клинок тигра'
        market.history['g:527:' .. ru] = { days = { { d = 6, m = 120 } } }
        U.learnEnding(527, 14307, 'Клинок тигра')
        F.Data.adoptEndings(F.db)
        local h = market.history['g:527:#14307']
        assert(#h.days == 2 and h.days[1].d == 5 and market.history['g:527:' .. ru] == nil)""")

    def test_what_the_last_scan_learned_is_used_before_the_language_changes(self):
        run(SETUP + """local F, U = ForeverFlip, ForeverFlip.Util
        F.db.gearEndings, F.db.gearPending, F.db.gearLocale = {}, nil, 'enUS'
        U.endingsChanged()
        local history = F.Data.market(F.db, F.Engine.scope()).history
        local char = F.Engine.char()
        history['g:20:northern shortsword'] = { days = { { d = 5, m = 100 } } }
        char.positions['g:20:northern shortsword'] = { qty = 1, cost = 500 }
        history['g:20:northern shortsword of the aurora'] = { days = { { d = 5, m = 300 } } }
        F.AH.keyFor(20, '|cff1eff00|Hitem:20::::::::22:1484::1:0|h[Northern Shortsword]|h|r')
        GetLocale = function() return 'ruRU' end
        assert(F.Data.adoptEndings(F.db) == 1)
        assert(history['g:20:#0'].days[1].m == 100 and not history['g:20:northern shortsword'])
        assert(char.positions['g:20:#0'].cost == 500)
        assert(history['g:20:northern shortsword of the aurora'], 'its number is not known')
        assert(F.db.gearLocale == 'ruRU' and next(F.db.gearEndings) == nil and F.db.gearPending == nil)
        assert(U.endingName(20, 0) == nil, 'an English name would match no Russian lot')
        -- The first Russian scan finds the English scan's prices.
        items[20].name = 'Северный короткий меч'
        local key = F.AH.keyFor(20, '|cff1eff00|Hitem:20::::::::22:1484::1:0|h[Северный короткий меч]|h|r')
        assert(key == 'g:20:#0' and not U.otherLanguage(key))""")

    def test_exact_name_precedes_a_case_folded_alias(self):
        run(SETUP + """local F, U = ForeverFlip, ForeverFlip.Util
        F.db.gearEndings = { [527] = { [1] = 'клинок', [2] = 'Клинок' } }
        U.endingsChanged()
        assert(U.key('gear', 527, 'клинок') == 'g:527:#1')
        assert(U.key('gear', 527, 'Клинок') == 'g:527:#2')
        assert(U.fold('ЁЄІЇҐ É×') == 'ёєіїґ é×')""")


if __name__ == "__main__":
    unittest.main()
