"""DEV mode's own checks: jobs measured by the game's profiler and constant tables made read-only."""

import unittest

from test_addon import run
from test_job_memory import QUIET_SETUP

SETUP = """
local F = ForeverFlip
local C, Log, E = F.Compat, F.Log, F.Engine
"""

CONSTANTS = """
local D, R = F.Data, F.Rules
local named = {
    DEFAULTS=D.DEFAULTS, START=D.START, PRESETS=D.PRESETS, PRESET_UNITS=D.PRESET_UNITS, DAY_KEYS=D.DAY_KEYS,
    COLD_FIELDS=D.COLD_FIELDS, WARM_FIELDS=D.WARM_FIELDS, FIELDS=R.FIELDS, OPTIONS=R.OPTIONS, CORE=R.CORE,
    PROFILE=R.PROFILE, SWITCHES=R.SWITCHES, STRATEGIES=R.STRATEGIES,
}
"""


class MeasureTests(unittest.TestCase):
    def test_the_profiler_counts_what_a_job_allocated(self):
        run(SETUP + """
        C_AddOnProfiler = { MeasureCall=function(fn, ...)
            return { allocatedBytes=4096, deallocatedBytes=9999 }, fn(...)
        end }
        local kb, ok, a, b = C.measure(function(x, y) return x + y, 'two' end, 2, 3)
        assert(kb == 4 and ok and a == 5 and b == 'two')
        kb, ok, a = C.measure(function() error('broken', 0) end)
        assert(kb == 4 and ok == false and a == 'broken')
        """)

    def test_without_the_profiler_the_job_just_runs(self):
        run(SETUP + """
        C_AddOnProfiler = nil
        local kb, ok, a = C.measure(function(x) return x end, 7)
        assert(kb == nil and ok and a == 7)
        """)

    def test_a_profiler_that_refuses_is_asked_once_and_the_job_runs_once(self):
        run(SETUP + """
        local asked, done = 0, 0
        C_AddOnProfiler = { MeasureCall=function() asked = asked + 1 error('not allowed') end }
        for _ = 1, 3 do
            local kb, ok, a = C.measure(function() done = done + 1 return done end)
            assert(kb == nil and ok and a == done)
        end
        assert(asked == 1 and done == 3)
        """)

    def test_an_error_after_the_job_ran_does_not_run_it_again(self):
        run(SETUP + """
        local done = 0
        C_AddOnProfiler = { MeasureCall=function(fn, ...) fn(...) error('no room') end }
        local _, ok, why = C.measure(function() done = done + 1 end)
        assert(done == 1 and not ok and why:find('no room', 1, true))
        """)

    def test_a_long_job_of_the_frame_update_is_measured_in_dev_mode_only(self):
        run(QUIET_SETUP + """
        local E, Log = F.Engine, F.Log
        local calls = 0
        C_AddOnProfiler = { MeasureCall=function(fn, ...)
            calls = calls + 1
            return { allocatedBytes=1024 * 1024 }, fn(...)
        end }
        local ran = 0
        local function frame()
            F.Raw.job = { phase='merge', current=1, total=1, resume=function() ran = ran + 1 end }
            E.update(.01)
        end
        E.update(.01) -- the first frame runs the login tasks, one of which starts an import
        frame()
        assert(ran == 1 and calls == 0, ran .. ' ' .. calls)
        Log.setDev(true)
        Log.clearTrace()
        frame()
        assert(ran == 2)
        assert(calls > 0)
        local s = Log.jobs['Merging prices']
        assert(s.calls == 1 and s.kb == 1024, s.kb)
        assert(F.db.traceStats['part.Raw.step.ms'].kb == 1024)
        printed = {}
        SlashCmdList.FOREVERFLIP('memory')
        local text = F.UI.exportFrame.box:GetText()
        assert(text:find('1.0 MiB allocated', 1, true), text)
        """)


class ConstantTests(unittest.TestCase):
    def test_dev_mode_freezes_the_constant_tables(self):
        run(SETUP + CONSTANTS + """
        local frozen = {}
        table.freeze = function(t) assert(type(t) == 'table') frozen[t] = true return t end
        Log.setDev(true)
        table.freeze = nil
        for name, t in pairs(named) do
            assert(frozen[t], name)
            for k, v in pairs(t) do assert(type(v) ~= 'table' or frozen[v], name .. '.' .. tostring(k)) end
        end
        """)

    def test_a_client_without_freeze_or_one_that_refuses_changes_nothing(self):
        run(SETUP + """
        table.freeze = nil
        assert(C.freeze({}) == false)
        table.freeze = function() error('not this table') end
        assert(C.freeze({ a={} }) == false)
        Log.setDev(true)
        table.freeze = nil
        """)

    def test_nothing_writes_into_them_or_saves_them_as_its_own(self):
        run(SETUP + CONSTANTS + """
        local function text(t, seen)
            local rows = {}
            for k, v in pairs(t) do
                rows[#rows + 1] = tostring(k) .. '=' .. (type(v) == 'table' and '{' .. text(v) .. '}' or tostring(v))
            end
            table.sort(rows)
            return table.concat(rows, ';')
        end
        local before, constant = {}, {}
        local function mark(t) constant[t] = true for _, v in pairs(t) do if type(v) == 'table' then mark(v) end end end
        for name, t in pairs(named) do before[name] = text(t) mark(t) end
        for _, page in ipairs({ 'deals', 'shop', 'sell', 'analytics', 'settings', 'bids', 'craft', 'house' }) do
            pcall(F.UI.show, page)
            nextFrame()
        end
        for name in pairs(D.PRESETS) do R.apply(F.db.settings, D.PRESETS[name], D.PRESET_UNITS[name]) end
        assert(R.import(R.export(F.db.settings)))
        D.resetSettings(F.db)
        F.db.settings.dev = true
        D.reset(F.db)
        for name, t in pairs(named) do assert(text(t) == before[name], name) end
        local function owned(t, path, seen)
            assert(not constant[t], path)
            if seen[t] then return end
            seen[t] = true
            for k, v in pairs(t) do if type(v) == 'table' then owned(v, path .. '.' .. tostring(k), seen) end end
        end
        owned(F.db, 'db', {})
        """)


if __name__ == '__main__':
    unittest.main()
