"""Classic.lua empties the shared UI table of everything that is not on its keep list. A Modern function that
Classic starts to call is nil there until its name is added, and only a player saw that. Here every function
Classic can still reach is read, and a call of a removed name has to be tested first or named below."""

import re
import unittest

from test_addon import HERE, lupa, load_lua, toc_files
from test_classic_ui import classic

# Files whose functions stay reachable but never run in Classic: it makes no UI.theme, no UI.win and no side menu.
MODERN_ONLY = ('UITheme.lua', 'UIWindow.lua', 'UIScanCard.lua', 'UIHouseBuy.lua')
# Functions both windows share, with the removed names they use and what keeps Classic away from the call.
# A new entry needs the same look at the code around it.
NEVER_REACHED = {
    # Classic takes the other branch of `if UI.classic` right there.
    'UI.common.bidRows': 'bindRowItem showSure theme',  # the theme: UI.bidKpis, tiles only Modern draws
    'UI.common.myBidRows': 'bindRowItem pageStep',  # pageStep: only tables with `explain`, Modern's
    'UI.common.paintInfo': 'bindRowItem showSure',
    'UI.common.shoppingRows': 'bindRowItem',
    'refreshProgress': 'theme',
    'shell': 'dialog DIALOG_TOP',
    # No inset is what Classic's headers want: headerCell then takes its own 2 px.
    'UI.common.tableColumns': 'LEFT_CELL_INSET',
    # Only Modern's price history starts the job (UI.forecastJob).
    'E.update': 'forecastStep',
    # Only a widget of the Modern window calls them.
    'UI.common.paintCrumb': 'theme',  # UI.crumb
    'UI.common.postTip': 'autoReason saleMode',  # the hover of Modern's Post and Receive
    'UI.common.tableScroll': 'pageStart',  # t.turn, for the arrows of UIPageFoot.lua
    'costAndProfit': 'theme',  # its tiles
    'tableRows': 'listName rangeClick',  # the rows of Modern's table_
    # The scale has a box on Modern's Interface page alone.
    'UI.saveSettings': 'setUIScale',
}

PAGES = ('deals:all', 'deals:vendor', 'deals:flip', 'deals:median', 'deals:disenchant', 'shop', 'bids', 'mybids',
         'sell:sale', 'sell:auctions', 'sell:undercut', 'stats', 'kpi', 'analytics', 'craft', 'levelling',
         'journal', 'advisor', 'transfer', 'settings', 'settings:display')

REACHABLE = '''
local seen, out, stack = {}, {}, {}
local function push(v)
    local kind = type(v)
    if (kind == "table" or kind == "function") and not seen[v] then
        seen[v] = true
        stack[#stack + 1] = v
    end
end
push(ForeverFlip.UI) push(ForeverFlip.Engine) push(widgets)
while #stack > 0 do
    local v = table.remove(stack)
    if type(v) == "table" then
        for k, x in next, v do push(k) push(x) end
    else
        local info = debug.getinfo(v, "S")
        if info.what ~= "C" then
            out[#out + 1] = info.source .. "\\t" .. info.linedefined .. "\\t" .. info.lastlinedefined
        end
        local n = 1
        while true do
            local name, x = debug.getupvalue(v, n)
            if not name then break end
            push(x)
            n = n + 1
        end
    end
end
return table.concat(out, "\\n")
'''
NAMES = '''local names = {}
for k, v in pairs(ForeverFlip.UI) do names[#names + 1] = tostring(k) .. ":" .. type(v) end
return table.concat(names, " ")'''


def names(lua):
    return dict(name.split(':') for name in lua.execute(NAMES).split())


def loaded_names():
    """What the UI files put into UI before a window of either look is made."""
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    load_lua(lua, HERE / 'mock.lua')
    for path in toc_files():
        load_lua(lua, path)
    return names(lua)


def owner(text, line):
    """The name of the outermost function a line stands in: in a Classic file, inside F.classicWindow."""
    margin = '    ' if any(row.startswith('F.classicWindow(') for row in text) else ''
    while line and not re.match(margin + r'(?:local )?(?:function |[\w.]+ = function)', text[line - 1]):
        line -= 1
    return line and re.sub(r'^\s*(?:local )?(?:function )?|\(.*| = function.*', '', text[line - 1])


def own_lines(text, first, last, inner):
    """The lines of one function without those of the reachable functions inside it."""
    return [(n, re.sub(r'--.*', '', text[n - 1])) for n in range(first, last + 1)
            if not any(a < n <= b for a, b in inner)]


class ClassicKeepList(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        lua = classic()
        for page in PAGES:
            lua.execute(f"UI.show('{page}') UI.refresh()")
        kept = names(lua)
        text = {p.name: p.read_text(encoding='utf-8').split('\n') for p in toc_files() if 'Libs' not in p.parts}
        functions = {}
        for row in lua.execute(REACHABLE).split('\n'):
            source, first, last = row.rsplit('\t', 2)
            name = re.sub(r'^[@=]', '', source).replace('\\', '/').rsplit('/', 1)[-1]
            if name in text and name not in MODERN_ONLY and int(first) > 0:
                functions.setdefault(name, set()).add((int(first), int(last)))
        cls.count = sum(map(len, functions.values()))
        cls.removed = {name: kind for name, kind in loaded_names().items() if name not in kept}
        cls.calls = {}
        for file, ranges in functions.items():
            for first, last in ranges:
                inner = [r for r in ranges if r != (first, last) and first <= r[0] and r[1] <= last]
                body = '\n'.join(text[file][first - 1:last])
                for line, code in own_lines(text[file], first, last, inner):
                    for name, use in re.findall(r'(?<![\w.])(?<!function )(?:F\.)?UI\.(\w+)\b(\S?)', code):
                        # Reading an absent table is how the code asks for it; using it is the error.
                        if name not in cls.removed or cls.removed[name] == 'table' and use not in ('.', '[', ':'):
                            continue
                        if not re.search(rf'\bUI\.{name}\s+(?:and|then|or|=)', body):
                            cls.calls.setdefault(owner(text[file], line), {}).setdefault(name, f'{file}:{line}')

    def test_no_function_classic_reaches_calls_a_removed_one(self):
        self.assertGreater(self.count, 3000, 'the walk found the functions')
        self.assertGreater(len(self.removed), 100, 'Classic removes the Modern pages')
        new = {f'{where} UI.{name}' for function, names in self.calls.items() for name, where in names.items()
               if name not in NEVER_REACHED.get(function, '').split()}
        self.assertEqual(new, set(), 'add the name to `keep` in Classic.lua, or test for it before the call')

    def test_the_reviewed_list_has_no_leftovers(self):
        listed = {(function, name) for function, names in NEVER_REACHED.items() for name in names.split()}
        found = {(function, name) for function, names in self.calls.items() for name in names}
        self.assertEqual(listed - found, set())


if __name__ == '__main__':
    unittest.main()
