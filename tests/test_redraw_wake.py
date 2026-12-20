"""A deal's status turns at its second: the page asks to be redrawn when a check goes stale
(Engine.wakeAt) instead of waiting for the slow whole redraw."""
import unittest

from test_addon import SETUP, run

WAKE = SETUP + '''
local F, E = ForeverFlip, ForeverFlip.Engine
fullScan()
assert(#F.Deals.list > 0, 'the cloth is a deal')
local d = F.Deals.list[1]
F.Deals.list = {d}
d.verified = F.Engine.clock()
F.UI.refresh()
local redraws = 0
local refresh = F.UI.refresh
F.UI.refresh = function(...) redraws = redraws + 1 return refresh(...) end
'''


class RedrawWakeTests(unittest.TestCase):
    def test_a_fresh_check_asks_for_a_redraw_when_it_goes_stale(self):
        run(WAKE + '''
        assert(E.redrawAt == d.verified + F.Deals.FRESH + 1, tostring(E.redrawAt))
        E.update(1); E.update(1)
        assert(redraws == 0, 'nothing changed yet: ' .. redraws)
        now = d.verified + F.Deals.FRESH + 1
        E.update(1); E.update(1)
        assert(redraws == 1, 'redrawn when the check went stale: ' .. redraws)
        assert(E.redrawAt == nil, 'a stale check asks for nothing more')
        ''')

    def test_the_slow_redraw_still_runs_without_a_wake(self):
        run(WAKE + '''
        d.verified, d.found = nil, nil
        F.UI.refresh()
        redraws = 0
        assert(E.redrawAt == nil)
        for _ = 1, E.SLOW_REDRAW + 1 do E.update(1) end
        assert(redraws == 1, redraws)
        ''')

    def test_price_only_and_old_scan_change_on_the_first_expired_second(self):
        run(WAKE + '''
        local t = E.clock()
        d.verified, d.provisional, d.found = nil, t - 1199, t - 1196
        F.UI.refresh()
        redraws = 0
        local function status()
            local view = F.UI.dealView()
            return view.rows[1].cols[view == F.UI.vendorTable and 6 or 7]:GetText()
        end
        assert(status():find('priced') and E.redrawAt == t + 2, status())
        now = t + 1; E.update(1)
        assert(redraws == 0)
        now = t + 2; E.update(1)
        assert(redraws == 1 and not status():find('priced') and E.redrawAt == t + 5, status())
        now = t + 5; E.update(1)
        assert(redraws == 2 and status():find('old scan') and E.redrawAt == nil, status())
        ''')

    def test_a_new_draw_replaces_the_old_deadline(self):
        run(WAKE + '''
        local t = E.clock()
        E.wakeAt(t + 2)
        E.wakeAt(t + 7)
        assert(E.redrawAt == t + 2)
        d.verified = t - F.Deals.FRESH + 9
        F.UI.refresh()
        assert(E.redrawAt == t + 10)
        redraws = 0
        now = t + 2; E.update(1)
        assert(redraws == 0)
        ''')


if __name__ == '__main__':
    unittest.main()
