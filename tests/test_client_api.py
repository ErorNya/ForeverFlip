"""Every game name the addon uses exists in WoW Forever or Retail, and the simulated client invents none.

tests/client_api.json comes from Blizzard's own interface files (tools/client_api.py).
"""

import json
import pathlib
import re
import struct
import sys
import unittest

import lupa.lua51 as lupa
from test_addon import runtime, toc_files

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'tools'))
import client_api

API = json.loads((HERE / 'client_api.json').read_text(encoding='utf-8'))
RUN = 'not in tests/client_api.json: a misspelt name, or run tools/client_api.py after adding it'

# In the game, but not in Blizzard's documentation.
UNDOCUMENTED = {
    'C_TradeSkillUI.GetAllRecipeIDs',  # other addons read recipes with it; GetFilteredRecipeIDs is the fallback
    'C_TradeSkillUI.GetRecipeCooldown',  # Blizzard_Professions.lua reads a recipe's cooldown with it
    'C_MerchantFrame.GetBuybackItemInfo',  # asked for first; the global GetBuybackItemInfo answers without it
}
# Capitals in Modules/AH.lua that are its own constants, not the game's functions.
OWN = {'C_AuctionHouse.FOREIGN_WAIT', 'C_AuctionHouse.STUCK'}
# Methods of other addons' objects, of Blizzard's Lua objects and of the bundled libraries.
OTHER = set('''AddMessage Cancel Clear CreateBackdrop CreateCheckbox CreateDivider CreateFromBagAndSlot CreateRadio
    CreateTab CreateTitle DecodeLoc FrameHidden FrameShown GetBagAndSlot GetBagID GetButton GetEditBox GetFrames GetItem
    GetNodesForMap GetNodesForZone HandleScrollBar NewDataObject RegisterCallback
    SetBackdrop SetBackdropColor StripTextures'''.split())
# The addon writes these globals on purpose: saved data, the API, slash commands, the minimap menu.
WRITES = re.compile(r'ForeverFlip(Data|Raw|API|_OnCompartment\w+)?|SLASH_FOREVERFLIP\d|BINDING_\w+')


def global_names(path):
    """(written, name, line) of each global a file reads or writes, from its Lua 5.1 bytecode."""
    compile_ = lupa.LuaRuntime(encoding=None).eval('function(s, n) return string.dump(assert(loadstring(s, n))) end')
    code = compile_(path.read_bytes(), path.name.encode())
    int_size, size_size = code[7], code[8]
    at, found = 12, []

    def number(size):
        nonlocal at
        at += size
        return int.from_bytes(code[at - size:at], 'little')

    def text():
        nonlocal at
        length = number(size_size)
        at += length
        return code[at - length:at - 1].decode('latin-1') if length else ''

    def function():
        nonlocal at
        text(), number(int_size), number(int_size)
        at += 4
        count = number(int_size)
        steps = struct.unpack_from(f'<{count}I', code, at)
        at += 4 * count
        constants = []
        for _ in range(number(int_size)):
            kind = number(1)
            constants.append(text() if kind == 4 else number({0: 0, 1: 1, 3: 8}[kind]))
        for _ in range(number(int_size)):
            function()
        count = number(int_size)
        lines = struct.unpack_from(f'<{count}i', code, at)
        at += 4 * count
        for _ in range(number(int_size)):
            text(), number(int_size), number(int_size)
        for _ in range(number(int_size)):
            text()
        for line, step in zip(lines, steps):
            if step & 63 in (5, 7):  # GETGLOBAL, SETGLOBAL
                found.append((step & 63 == 7, constants[step >> 14], line))

    function()
    return found


class ClientApiTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.used = client_api.used(client_api.sources())
        cls.calls = set(API['forever']['calls']) | set(API['retail']['calls'])

    def test_every_game_function_exists_in_a_client(self):
        self.assertEqual(self.used['calls'] - self.calls - UNDOCUMENTED - OWN, set(), RUN)

    def test_native_qa_contracts_are_documented_on_each_target(self):
        events = {'AUCTION_HOUSE_SHOW', 'AUCTION_HOUSE_CLOSED', 'PLAYER_LOGOUT', 'CHAT_MSG_ADDON',
                  'ADDON_ACTION_BLOCKED', 'ADDON_ACTION_FORBIDDEN'}
        calls = {'C_AuctionHouse.ReplicateItems', 'C_AuctionHouse.GetNumReplicateItems',
                 'C_AuctionHouse.GetReplicateItemInfo', 'C_ChatInfo.SendAddonMessage',
                 'C_EncodingUtil.CompressString', 'C_EncodingUtil.DecompressString',
                 'C_EncodingUtil.EncodeBase64', 'C_EncodingUtil.DecodeBase64'}
        for target in ('forever', 'retail'):
            with self.subTest(target=target, build=API[target]['build']):
                self.assertEqual(events - set(API[target]['events']), set(), RUN)
                self.assertEqual(calls - set(API[target]['calls']), set(), RUN)

    def test_the_undocumented_list_has_no_leftovers(self):
        self.assertEqual((UNDOCUMENTED | OWN) - self.used['calls'], set())

    def test_the_simulated_client_invents_no_function(self):
        self.assertEqual(client_api.mocked() - self.calls, set(), RUN)

    def test_every_event_the_addon_listens_to_exists_in_a_client(self):
        lua = runtime()
        heard = set(lua.eval("""(function()
            local out = {}
            for _, w in ipairs(widgets) do
                for event in pairs(rawget(w, 'events') or {}) do out[#out + 1] = event end
            end
            return table.concat(out, ' ')
        end)()""").split())
        self.assertGreater(len(heard), 30)
        self.assertEqual(heard - set(API['forever']['events']) - set(API['retail']['events']), set(), RUN)

    def test_every_widget_method_exists_on_some_widget(self):
        known = set((HERE / 'widget_methods.lua').read_text(encoding='utf-8').split())
        ours = '\n'.join(p.read_text(encoding='utf-8') for p in toc_files() if 'Libs' not in p.parts)
        self.assertEqual(client_api.used(ours)['methods'] - known - OTHER, set(), RUN)

    def test_a_misspelt_method_fails_in_the_simulated_client(self):
        lua = runtime()
        self.assertTrue(lua.eval("not pcall(function() CreateFrame('Frame'):SetPoints('TOP') end)"))
        self.assertTrue(lua.eval("not pcall(function() CreateFrame('Frame'):SetMaxLetters(5) end)"))


class GlobalTests(unittest.TestCase):
    def test_no_file_leaks_a_global(self):
        leaks = [f'{path.name}:{line} {name}' for path in toc_files() for written, name, line in global_names(path)
                 if written and not WRITES.fullmatch(name)]
        self.assertEqual(leaks, [], 'a missing "local"')


if __name__ == '__main__':
    unittest.main()
