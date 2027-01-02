"""Core.lua: one failing step of login, or of opening or closing the auction house, stops no other."""

import re
import subprocess
import unittest

import lupa.lua51 as lupa

from test_addon import ADDON, HERE, load_lua, runtime, toc_files

TOC = ADDON / 'ForeverFlip.toc'

# The error must reach the report a player copies, under the step's name.
REPORTED = """
local found
for _, e in ipairs(ForeverFlip.db.errors or {{}}) do
    if e.message:find('broken step', 1, true) and e.message:find('{name}', 1, true) then found = true end
end
assert(found, 'the error is reported under its step')
"""


def client(*without):
    """A fresh client that has loaded the files, bar those of `without`, and not yet told the addon so."""
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    load_lua(lua, HERE / 'mock.lua')
    for path in toc_files():
        if path.name not in without:
            load_lua(lua, path)
    return lua


def new_files():
    """The files the addon lists now and did not in the release of its version, or in the last stable one, from
    which most players come; None without either tag. The Farm lists of one game came with Farm.lua, so a game
    without them misses that one too."""
    version = re.search(r'^## Version: *(\S+)', TOC.read_text(encoding='utf-8'), re.M).group(1)
    tags = subprocess.run(['git', 'tag', '--list', 'v*', '--sort=-version:refname'], cwd=ADDON, capture_output=True, text=True)
    stable = [tag for tag in tags.stdout.split() if '-' not in tag and tag != f'v{version}']
    released = [subprocess.run(['git', 'show', f'{tag}:ForeverFlip/ForeverFlip.toc'], cwd=ADDON, capture_output=True)
                for tag in (f'v{version}', *stable[:1])]
    released = [listed(git.stdout) for git in released if not git.returncode]
    return sorted({path.name for path in toc_files()} - set.intersection(*released)) if released else None


def listed(toc):
    return {line.strip().replace('\\', '/').rsplit('/', 1)[-1] for line in toc.decode('utf-8-sig').splitlines()
            if line.strip().endswith('.lua')}


def broken(step):
    return f"{step}=function() error('broken step') end\nlocal F, E = ForeverFlip, ForeverFlip.Engine\n"


def reported(step):
    return REPORTED.format(name=step.replace('ForeverFlip.', ''))


class LoginTests(unittest.TestCase):
    def test_a_failing_hook_leaves_the_tooltips_and_the_login_tasks(self):
        for step in ('ForeverFlip.Locale.apply', 'ForeverFlip.AH.hookBrowse', 'ForeverFlip.Crafting.watchCrafts',
                     'ForeverFlip.Mail.hook', 'ForeverFlip.Merchant.hook', 'ForeverFlip.Share.register'):
            with self.subTest(broken=step):
                client().execute(broken(step) + '''
                local tooltips, queued = false, {}
                F.UI.tooltips = function() tooltips = true end
                local defer = E.deferLogin
                E.deferLogin = function(name, ...) queued[name] = true return defer(name, ...) end
                fire('ADDON_LOADED', 'ForeverFlip')
                assert(tooltips, 'the tooltips are installed')
                for _, name in ipairs({ 'raw_import', 'announce', 'raw_prune', 'bids_prune', 'deal_cells' }) do
                    assert(queued[name], name .. ' waits for its turn')
                end''' + reported(step))

    def test_a_failing_step_of_entering_the_world_leaves_the_later_ones(self):
        for step in ('ForeverFlip.Analytics.recordGold', 'ForeverFlip.Crafting.saveProfile',
                     'ForeverFlip.Trade.repairInvoices', 'ForeverFlip.Log.entered'):
            with self.subTest(broken=step):
                runtime(open_ah=False).execute(broken(step) + '''
                local looked, later = false, {}
                F.Advisor.login = function() looked = true end
                F.Share.later = function(_, _, name) later[name] = true end
                F.Share.joined = nil
                fire('PLAYER_ENTERING_WORLD', true)
                assert(looked, 'the advisor still looks at the login')
                assert(later.join and later.mail, 'the channel and the mail line are still asked for')'''
                                               + reported(step))


class VisitTests(unittest.TestCase):
    def test_a_failing_step_still_shows_the_window_in_the_auction_house(self):
        for step in ('ForeverFlip.AH.refreshPlayer', 'ForeverFlip.AH.readPriceStep', 'ForeverFlip.Trade.readDurations',
                     'ForeverFlip.Scan.restore', 'ForeverFlip.Scan.resume'):
            with self.subTest(broken=step):
                runtime(open_ah=False).execute(broken(step) + '''
                local shown, show = false, F.UI.auctionHouseShown
                F.UI.auctionHouseShown = function(...) shown = true return show(...) end
                F.Trade.ownedDue = nil
                fire('AUCTION_HOUSE_SHOW')
                assert(shown, 'the page hears the house opened')
                assert(F.Trade.ownedDue == 0, 'the own auctions are asked for')''' + reported(step))

    def test_a_failing_step_still_lets_go_of_the_closed_auction_house(self):
        for step in ('ForeverFlip.AH.throttleReset', 'ForeverFlip.Scan.stop', 'ForeverFlip.Trade.releasePost',
                     'ForeverFlip.Deals.clear', 'ForeverFlip.Sniper.reset'):
            with self.subTest(broken=step):
                runtime().execute(broken(step) + '''
                local cancelled, closed = false, false
                F.Trade.cancel = function() cancelled = true end
                F.UI.auctionHouseClosed = function() closed = true end
                fire('AUCTION_HOUSE_CLOSED')
                assert(cancelled, 'the trade in hand is dropped')
                assert(closed, 'the page hears the house closed')
                assert(E.house == nil, 'no house is open')''' + reported(step))


class NewFileTests(unittest.TestCase):
    def test_every_file_added_since_the_release_is_missed(self):
        added = new_files()
        if added is None:
            self.skipTest('the tag of the released version is not in this checkout')
        told = "fire('ADDON_LOADED', 'ForeverFlip') return ForeverFlip.Engine.staleFiles ~= nil"
        for name in added:
            with self.subTest(missing=name):
                self.assertTrue(client(name).execute(told), 'name something of it in filesMissing (Core.lua)')
        self.assertTrue(not added or client(*added).execute(told), 'all of them, as after /reload')
        self.assertFalse(client().execute(told), 'nothing is missing')

    def test_a_running_game_without_the_history_file_is_told_to_restart(self):
        # The game reads an addon's file list when it starts: a build of the same version installed
        # over a running game runs without the files it added, and their callers fail.
        client('History.lua').execute('''fire('ADDON_LOADED', 'ForeverFlip')
        assert(ForeverFlip.Engine.staleFiles, 'the player is told to restart the game')
        assert(ForeverFlip.db == nil, 'the saved data is left as the game read it')''')

    def test_every_key_and_button_repeats_the_notice_until_the_restart(self):
        bindings = (ADDON / 'Bindings.xml').read_text(encoding='utf-8')
        calls = re.findall(r'ForeverFlip\.Engine\.\w+\(\)', bindings)
        self.assertEqual(len(calls), 8)
        lua = client('History.lua')
        lua.execute('''fire('ADDON_LOADED', 'ForeverFlip')
        notices = 0
        DEFAULT_CHAT_FRAME = { AddMessage = function(_, text)
            if text:find('Exit the game and start it again', 1, true) then notices = notices + 1 end
        end }''')
        calls += ["ForeverFlip_OnCompartmentClick(nil, 'LeftButton')", "SlashCmdList.FOREVERFLIP('')"]
        for n, call in enumerate(calls, 1):
            with self.subTest(call=call):
                lua.execute(call)
                self.assertEqual(lua.eval('notices'), n)
        lua.execute('ForeverFlip_OnCompartmentEnter(nil, UIParent) ForeverFlip_OnCompartmentLeave()')
        self.assertEqual(lua.eval('notices'), len(calls), 'pointing at the button opens no window')


if __name__ == '__main__':
    unittest.main()
