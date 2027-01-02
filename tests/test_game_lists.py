"""The lists of places, merchants and ways that ship for one of the two games: each client keeps only its own."""

import unittest

import lupa.lua51 as lupa

from test_addon import ADDON, HERE, load_lua, toc_files

GAMES = {'Forever': "'1.60.1','71542','Jan 1 2027',16001", 'Retail': "'12.1.7','71586','Jan 1 2027',120107"}
# Numbers, texts and tables of a list in one text, whatever order Lua walks them in.
FLAT = '''local out = {}
local function walk(at, v)
    if type(v) ~= 'table' then out[#out + 1] = at .. '=' .. tostring(v) return end
    for k, x in pairs(v) do walk(at .. '/' .. tostring(k), x) end
end
for _, name in ipairs({ 'places', 'traders', 'walk' }) do walk(name, ForeverFlip.Static[name]) end
table.sort(out)
return table.concat(out, '\\n')'''


def client(game, files):
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    load_lua(lua, HERE / 'mock.lua')
    lua.execute(f'GetBuildInfo = function() return {GAMES[game]} end')
    for path in files:
        load_lua(lua, path)
    return lua


class GameListTests(unittest.TestCase):
    def test_each_game_keeps_its_own_lists(self):
        every = toc_files(lists=True)
        lists = {p for p in every if p not in toc_files()}
        self.assertEqual({p.stem for p in lists},
                         {'PlacesForever', 'TradersForever', 'WalkForever', 'PlacesRetail', 'TradersRetail'})
        for game in GAMES:
            own = [p for p in every if p not in lists or p.stem.endswith(game)]
            with self.subTest(game=game):
                lua = client(game, every)
                self.assertEqual(lua.execute(FLAT), client(game, own).execute(FLAT), 'nothing of the other game')
                lua.execute('''local S = ForeverFlip.Static
                assert(next(S.places.zones) and next(S.traders.npcs) and next(S.traders.goods))''')
                self.assertEqual(lua.eval('ForeverFlip.Static.walk ~= nil'), game == 'Forever')
                self.assertEqual(lua.eval('ForeverFlip.Static.places.second ~= nil'), game == 'Retail')

    def test_a_game_updated_while_it_runs_keeps_its_lists(self):
        # /reload reads the new files in the order of the list read at the start: in 0x40b2 the lists stood before
        # Compat.lua, and the game itself left out those of the other one.
        every = toc_files(lists=True)
        lists = [p for p in every if p not in toc_files()]
        for game in GAMES:
            own = [p for p in lists if p.stem.endswith(game)]
            rest = [p for p in every if p not in lists]
            with self.subTest(game=game):
                early = client(game, rest[:1] + own + rest[1:])
                self.assertEqual(early.execute(FLAT), client(game, every).execute(FLAT))

    def test_the_game_is_known_before_the_first_list(self):
        names = [p.name for p in toc_files(lists=True)]
        first = min(names.index(p.name) for p in (ADDON / 'Data').glob('Places*.lua'))
        self.assertLess(names.index('Compat.lua'), first)


if __name__ == '__main__':
    unittest.main()
