"""The count of All with Minimum Sale chance set: a redraw keeps the answers it has, the frames renew them."""

import unittest

from test_addon import QUIET_SETUP, run
from test_classic_ui import classic

# 400 resales with a Sale chance of 60%. `asked` counts how often it was worked out.
RESALES = """
UI.frame:Hide() -- a page on screen asks for the Sale chance of its own rows too
local s = F.db.settings
s.allMinSaleChance, s.allFlip, s.allHideWeak, s.allReadyOnly, s.allMaxGold, s.profileLimits = 0.45, true, false, false, 0, false
D.list = {}
for n = 1, 400 do
    local id = 1000 + n
    addItem(id, 'Potion ' .. n, 10, 'commodity')
    D.list[n] = { key = 'c:' .. id, id = id, kind = 'commodity', mode = 'flip', qty = 1, cost = 100,
        profit = 10 + n, maxUnit = 100, exit = 200 + n, found = now }
end
local asked, saleChance = 0, {}
D.dealSaleChance = function(d) asked = asked + 1 return saleChance[d.key] or 0.6 end
local function count()
    asked = 0
    F.DealAll.nextRound()
    -- The Classic window has no counts beside its pages, only the list.
    return UI.dealCount and UI.dealCount('all') or #UI.dealsForView('all')
end
local function frames(n)
    asked = 0
    for _ = 1, n do now = now + 0.02 F.Engine.update(0.02) end
end
assert(count() == 400 and asked == 400, 'the first count asks for every deal: ' .. asked)
"""
SETUP = QUIET_SETUP + RESALES


class RecountTests(unittest.TestCase):
    def test_a_redraw_asks_no_deal_again_when_the_answers_run_out(self):
        run(SETUP + """
        now = now + 60
        assert(count() == 400 and asked == 0, asked .. ' worked out inside the redraw')
        frames(200)
        assert(asked == 400, 'renewed in the frames after it: ' .. asked)
        assert(count() == 400 and asked == 0)
        frames(20)
        assert(asked == 0, 'nothing is due again yet: ' .. asked)
        """)

    def test_the_renewal_takes_its_share_of_a_frame_and_no_more(self):
        run(SETUP + """
        now = now + 60
        count()
        local t = 0
        debugprofilestop = function() t = t + 0.5 return t end
        local most, all = 0, 0
        for _ = 1, 400 do frames(1) most, all = math.max(most, asked), all + asked end
        assert(all == 400, all)
        assert(most <= 100, most .. ' in one frame')
        """)

    def test_a_lower_sale_chance_removes_the_deal_and_redraws_the_page(self):
        run(SETUP + """
        now = now + 60
        saleChance['c:1001'] = 0.3
        assert(count() == 400, 'the redraw still has the old answer')
        F.Engine.dirty = false
        local version = F.Engine.version
        frames(200)
        assert(F.Engine.version > version, 'the page is asked to draw again')
        assert(count() == 399 and asked == 0)
        """)

    def test_an_answer_that_stays_the_same_draws_nothing(self):
        run(SETUP + """
        frames(200) -- what the login still had to do
        now = now + 60
        count()
        local version = F.Engine.version
        frames(200)
        assert(asked == 400 and F.Engine.version == version)
        """)

    def test_a_new_scan_and_new_prices_renew_every_answer(self):
        run(SETUP + """
        local market = F.Data.market(F.db, F.Engine.scope())
        for _, change in ipairs({
            function() F.Scan.last = { at = now, items = 1, stats = {}, listed = {} } end,
            function() market.siteAt = now end,
        }) do
            now = now + 1
            change()
            assert(count() == 400 and asked == 0, asked)
            frames(200)
            assert(asked == 400, asked)
        end
        """)

    def test_one_new_item_in_the_history_renews_nothing_early(self):
        run(SETUP + """
        F.Share.historyChanged(F.Data.market(F.db, F.Engine.scope()).history, 'c:5000')
        now = now + 1
        assert(count() == 400 and asked == 0)
        frames(50)
        assert(asked == 0, asked)
        """)

    def test_what_the_player_changes_counts_at_once(self):
        run(SETUP + """
        saleChance['c:1001'] = 0.3
        D.list[1].verified = now
        assert(count() == 399 and asked == 1, 'the deal checked again: ' .. asked)
        s.allMinSaleChance = 0.7
        assert(count() == 0 and asked == 400, 'another Minimum Sale chance: ' .. asked)
        s.allMinSaleChance = 0
        assert(count() == 400)
        """)

    def test_a_deal_gone_before_its_turn_is_not_asked(self):
        run(SETUP + """
        now = now + 60
        count()
        s.allMinSaleChance = 0.5
        frames(200)
        assert(asked == 0, 'the answers under the old setting were dropped: ' .. asked)
        assert(count() == 400)
        """)

    def test_the_classic_window_renews_them_too(self):
        classic().execute(QUIET_SETUP + RESALES + """
        now = now + 60
        assert(count() == 400 and asked == 0)
        frames(200)
        assert(asked == 400, asked)
        """)


if __name__ == '__main__':
    unittest.main()
