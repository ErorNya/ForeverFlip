"""Frames held long by the player's own frame rate limit are not slow frames (Core.lua: onLimit)."""

import unittest

from test_addon import run

LIMITS = '''local F, E = ForeverFlip, ForeverFlip.Engine
local cvars = { useMaxFPS = false, maxFPS = '144', useMaxFPSBk = true, maxFPSBk = '8' }
C_CVar = { GetCVarBool = function(name) return cvars[name] end, GetCVar = function(name) return cvars[name] end }
E.frameMs, E.paceMs = nil, E.BACKGROUND_MS
local function frames(n, seconds) for _ = 1, n do now = now + seconds; E.paceFrame(seconds) end end
'''


class FrameLimitTests(unittest.TestCase):
    def test_the_background_limit_leaves_a_quarter_of_the_frame(self):
        run(LIMITS + '''frames(60, 0.125)
        assert(E.capped and math.abs(E.backgroundMs - 31.25) < 0.01, E.backgroundMs)
        assert(E.pace() == 1, 'items are asked for at the full pace, not above it')
        assert(math.abs(E.workSlice(4) - 4 * 31.25 / 12) < 0.01, E.workSlice(4))
        frames(1, 0.007)
        assert(not E.capped and E.paceMs == E.BACKGROUND_MS and E.workSlice(4) == 4, 'back in front')''')

    def test_a_slow_game_still_gets_less_work(self):
        run(LIMITS + '''frames(60, 0.1)
        assert(not E.capped and math.abs(E.backgroundMs - 3) < 0.01, E.backgroundMs)
        cvars.useMaxFPSBk = false
        now = now + 10; frames(60, 0.125)
        assert(not E.capped and math.abs(E.backgroundMs - 3) < 0.01, 'the limit is off')''')

    def test_one_frame_of_that_length_is_not_the_limit(self):
        run(LIMITS + '''frames(30, 0.01); frames(1, 0.125)
        assert(not E.capped and E.paceMs < E.BACKGROUND_MS)''')

    def test_a_client_that_does_not_tell_its_limits(self):
        run(LIMITS + '''C_CVar = nil; frames(60, 0.125)
        assert(not E.capped and math.abs(E.backgroundMs - 3) < 0.01)
        C_CVar = { GetCVarBool = function() error('no such CVar') end, GetCVar = function() error('no such CVar') end }
        now = now + 10; frames(10, 0.125)
        assert(not E.capped)''')


TRACE = LIMITS + '''F.db.settings.trace, F.db.settings.dev = true, true
local lines, trace = {}, F.Log.trace
F.Log.trace = function(kind, text, ...)
    lines[#lines + 1] = kind .. ' ' .. (select('#', ...) > 0 and string.format(text, ...) or tostring(text))
    return trace(kind, text, ...)
end
local function said(kind) local out = {} for _, line in ipairs(lines) do
    if line:find(kind, 1, true) == 1 then out[#out + 1] = line end end return out end
local function step(seconds) now = now + seconds; E.update(seconds) end
'''


class LongFrameTraceTests(unittest.TestCase):
    def test_a_freeze_names_the_busiest_addons(self):
        run(TRACE + '''Enum.AddOnProfilerMetric = { LastTime = 3 }
        C_AddOnProfiler = {
            GetAddOnMetric = function() return 2 end,
            GetOverallMetric = function() return 40 end,
            GetApplicationMetric = function() return 1900 end,
            GetTopKAddOnsForMetric = function() return { { addOnName = 'Other', metricValue = 31 } } end,
        }
        step(0.01); step(1.9)
        local gaps = said('frame.gap')
        assert(#gaps == 1 and gaps[1]:find('game 1900, addons 40, Forever Flip 2; Other 31', 1, true), gaps[1])''')

    def test_frames_at_the_limit_are_counted_apart(self):
        run(TRACE + '''F.db.traceStats = {}
        for _ = 1, 30 do step(0.125) end
        assert(#said('frame.limit on') == 1)
        assert(F.db.traceStats['frame.capped.ms'].n == 28)
        assert(F.db.traceStats['frame.gap.ms'].n == 2, 'only the frames before the limit was saleChance')
        step(0.01)
        assert(#said('frame.limit off') >= 1)''')


if __name__ == '__main__':
    unittest.main()
