"""Lua 5.1 compiles at most 200 local variables in one file's main chunk. Past that the file does not
load at all, so each file keeps room to grow and is split before it gets there."""

import unittest

import lupa.lua51 as lupa

from test_addon import ADDON, toc_files

LIMIT = 200
ROOM = 10


class LocalLimitTests(unittest.TestCase):
    def test_every_file_has_room_for_more_locals(self):
        lua = lupa.LuaRuntime(unpack_returned_tuples=True)
        compiles = lua.eval('function(source) return loadstring(source) ~= nil end')
        for path in toc_files():
            if 'Libs' in path.parts:
                continue
            source = path.read_text(encoding='utf-8')
            with self.subTest(file=path.relative_to(ADDON).as_posix()):
                self.assertTrue(compiles(source + '\nlocal _' * ROOM),
                                f'fewer than {ROOM} of {LIMIT} locals are left: split the file')


if __name__ == '__main__':
    unittest.main()
