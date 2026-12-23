"""Regression tests for bounded runtime dispatch, item callbacks and phase watchdogs."""

import unittest

from lupa import lua51 as lupa

from test_addon import HERE, SETUP, load_lua, run, toc_files


class RuntimeOptimizationTests(unittest.TestCase):
    def test_nested_events_are_deferred_and_arguments_are_not_retained(self):
        run(SETUP + r'''
        local F = ForeverFlip
        local E = F.Engine
        local seen = {}
        E.listeners = {}
        E.listen('outer', function(a, b)
            seen[#seen + 1] = 'outer:' .. a .. ':' .. b
            E.emit('inner', 'x', nil, 'z')
            seen[#seen + 1] = 'outer:end'
        end)
        E.listen('inner', function(a, b, c)
            assert(a == 'x' and b == nil and c == 'z')
            seen[#seen + 1] = 'inner'
        end)
        E.emit('outer', 'a', 'b')
        assert(table.concat(seen, ',') == 'outer:a:b,outer:end,inner', table.concat(seen, ','))
        E.emit('outer', 'c', 'd')
        assert(#seen == 6)
        ''')

    def test_item_info_dispatcher_supports_id_filters_self_removal_and_ttl(self):
        run(SETUP + r'''
        local F = ForeverFlip
        local A = F.AH
        local seen, all = {}, 0
        local services = A.itemInfoListenerCount()
        assert(services == 2)
        local one
        one = A.onItemInfo(10, function(id, ok, mine)
            seen[#seen + 1] = id .. ':' .. tostring(ok) .. ':' .. tostring(mine)
            return false
        end)
        A.onItemInfo(nil, function(id)
            all = all + id
        end, 2)
        assert(A.itemInfoListeners(11, true, false) == services + 1 and #seen == 0)
        assert(A.itemInfoListeners(10, true, true) == services + 2 and #seen == 1 and all == 21)
        assert(A.itemInfoListenerCount() == services + 1)
        now = now + 3
        A.itemInfoListeners(12, true, false)
        assert(A.itemInfoListenerCount() == services)
        ''')

    def test_watchdog_touches_progress_and_recovers_only_after_stall(self):
        run(SETUP + r'''
        local F = ForeverFlip
        local E = F.Engine
        local job, stalls = {}, 0
        assert(not E.watchdog(job, 'decode', now, 5, function() stalls = stalls + 1 end))
        now = now + 4
        E.watchdogTouch(job, 'decode', now)
        now = now + 4
        assert(not E.watchdog(job, 'decode', now, 5, function() stalls = stalls + 1 end))
        now = now + 2
        assert(E.watchdog(job, 'decode', now, 5, function() stalls = stalls + 1 end))
        assert(stalls == 1 and job.watchdog.stalls == 1)
        ''')

    def test_login_housekeeping_retries_without_blocking_the_first_frame(self):
        run(SETUP + r'''
        local F = ForeverFlip
        local E = F.Engine
        local calls = 0
        E.deferLogin('test', function()
            calls = calls + 1
            return calls == 2
        end, 1)
        E.update(.01)
        assert(calls == 0, 'not due yet')
        for _ = 1, 200 do
            now = now + 1
            E.update(1)
        end
        assert(calls == 2, tostring(calls))
        ''')

    def test_login_tasks_run_on_the_clock_the_frame_update_passes(self):
        # The due time came from time() and the check from GetTime(): the price import, the update
        # notice and both cleanups never ran in the game.
        lua = lupa.LuaRuntime(unpack_returned_tuples=True)
        load_lua(lua, HERE / 'mock.lua')
        for path in toc_files():
            load_lua(lua, path)
        lua.execute(r'''
        local F = ForeverFlip
        local ran = {}
        F.Raw.startImport = function() ran.import = true end
        F.Raw.announceUpdate = function() ran.announce = true return true end
        F.Raw.prune = function() ran.raw = true return 0 end
        F.Bids.prune = function() ran.bids = true end
        assert(GetTime() ~= time(), 'the simulated clocks differ, as in the game')
        fire('ADDON_LOADED', 'ForeverFlip')
        for _ = 1, 10 do
            now = now + 1
            F.Engine.update(1)
        end
        assert(ran.import and ran.announce and ran.raw and ran.bids)
        ''')


if __name__ == '__main__':
    unittest.main()
