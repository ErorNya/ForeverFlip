"""Waylaid Crates and Craftsman's Writs: what they ask for and what that costs."""

import json
import pathlib
import sys
import unittest

from test_addon import SETUP, run

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import make_orders  # noqa: E402

BASE = SETUP + '''local F,UI,O=ForeverFlip,ForeverFlip.UI,ForeverFlip.Orders
'''

TIP = BASE + '''F.Static.orders[777]='20x10 5x11 2x12'
F.Crafting.buyCost=function(_,id) return ({[10]=100,[11]=1000})[id] end
F.Compat.itemCount=function(id) return id==10 and 8 or 0 end
local lines={}
UI.common.tipOrder({AddDoubleLine=function(_,a,b) lines[#lines+1]=a..'|'..b end,AddLine=function(_,a) lines[#lines+1]=a end},
    777,function(title) lines[#lines+1]=title end,function(s) return s end)
'''


class OrderTests(unittest.TestCase):
    def test_a_crate_lists_its_bundles_and_a_writ_its_item(self):
        run(BASE + '''local rows=O.of(248684)
        assert(#rows==2 and rows[1].id==2589 and rows[1].count==40 and rows[2].id==2318 and rows[2].count==20)
        assert(#O.of(22600)==1 and O.of(22600)[1].count==120)
        assert(O.of(10)==nil and O.of(nil)==nil)
        F.AH.isRetail=function() return true end
        assert(O.of(248684)==nil,'the numbers are WoW Forever items')''')

    def test_the_cheapest_bundle_is_first_and_held_units_are_worth_money_too(self):
        run(BASE + '''F.Static.orders[777]='20x1 10x2 5x3 1x4'
        local price={100,150,1000}
        local held={[1]=0,[2]=0,[3]=5}
        local r=O.priced(777,function(id) return price[id] end,function(id) return held[id] end)
        assert(r[1].id==2 and r[1].value==1500 and r[1].cost==1500)
        assert(r[2].id==1 and r[3].id==3 and r[3].cost==0 and r[3].value==5000,'free to give, dear to lose')
        assert(r[4].id==4 and r[4].value==nil,'no price comes last')''')

    def test_the_tooltip_says_what_is_missing(self):
        run(TIP + '''assert(lines[1]=='Fill it with one of these',lines[1])
        assert(lines[2]:find('20 x',1,true) and lines[2]:find('have 8, the rest',1,true),lines[2])
        assert(lines[3]:find('5 x',1,true) and not lines[3]:find('have',1,true),lines[3])
        assert(lines[4]:find('no price',1,true),lines[4])''')

    def test_a_writ_says_its_reputation_and_what_a_point_costs(self):
        run(TIP + '''for i=#lines,1,-1 do lines[i]=nil end
        assert(O.reputation(777)==nil,'a crate does not say')
        F.Static.orders[778]='30x10 +75'
        assert(#O.of(778)==1 and O.reputation(778)==75)
        UI.common.tipOrder({AddDoubleLine=function(_,a,b) lines[#lines+1]=a..'|'..b end},778,
            function(title) lines[#lines+1]=title end,function(s) return s end)
        assert(lines[3]=='  Reputation|+75  ('..F.Util.money(40)..' a point)',lines[3])
        F.Static.orders[779]='1x12 +50'; lines={}
        UI.common.tipOrder({AddDoubleLine=function(_,a,b) lines[#lines+1]=a..'|'..b end},779,
            function(title) lines[#lines+1]=title end,function(s) return s end)
        assert(lines[3]=='  Reputation|+50',lines[3])
        F.AH.isRetail=function() return true end
        assert(O.reputation(778)==nil)''')

    def test_a_crate_nobody_trades_still_gets_its_lines(self):
        run(SETUP + '''fullScan()
        local F=ForeverFlip
        F.Static.orders[987]='20x10'
        items[987]=items[987] or items[10]
        GameTooltip.itemLink=link(987,'Waylaid Crate: Test')
        GameTooltip.lines={}
        local seen
        local old=F.UI.common.tipOrder
        F.UI.common.tipOrder=function(t,id,...) seen=id; return old(t,id,...) end
        for _,fn in ipairs(tooltipCalls) do fn(GameTooltip) end
        assert(seen==987,tostring(seen))''')


class GeneratorTests(unittest.TestCase):
    ITEMS = {
        1: {"name": {"en_US": "Silverleaf"}},
        2: {"name": {"en_US": "Lesser Mana Potion"}, "preview_item": {"binding": {"type": "TO_ACCOUNT"}}},
        3: {"name": {"en_US": "Lesser Mana Potion"}},
        4: {"name": {"en_US": "Waylaid Crate: Herbs"}, "preview_item": {"spells": [
            {"description": {"en_US": "Use: Fill the crate:\r\n- 20 Silverleaf\r\n- 4 Nothing Known"}}]}},
        5: {"name": {"en_US": "Craftsman's Writ: Lesser Mana Potion"}},
        6: {"name": {"en_US": "Craftsman's Writ - Silverleaf"}},
    }
    QUESTS = {9: {"title": {"en_US": "Craftsman's Writ - Silverleaf"},
                  "description": {"en_US": "The bearer.\r\n\r\n30 Silverleaves.\r\n\r\nTo fill"}}}

    def test_names_become_items_and_the_quest_gives_the_count(self):
        found, unknown = make_orders.orders(self.ITEMS, self.QUESTS)
        self.assertEqual(found, {4: [(20, 1)], 5: [(1, 3)], 6: [(30, 1)]})
        self.assertEqual(unknown, ["nothing known"])

    def test_a_writs_quest_names_its_reputation(self):
        def writ(quest):
            return {"preview_item": {"item_starts_quest": {"quest": {"id": quest}}}}

        def gives(*values):
            return {"rewards": {"reputations": [{"reward": {"id": 2586 + i}, "value": v} for i, v in enumerate(values)]}}

        quests = {9: gives(75, 75), 10: gives(50), 11: gives(50, 75), 12: {}}
        self.assertEqual([make_orders.reputation(writ(n), quests) for n in (9, 10, 11, 12, 13)], [75, 50, 0, 0, 0])
        self.assertEqual(make_orders.reputation({}, quests), 0)
        self.assertIn('    [6] = "30x1 +75",\n', make_orders.lua_of({6: [(30, 1)]}, {6: 75}))

    def test_the_file_is_what_the_tool_writes(self):
        text = make_orders.OUT.read_text(encoding="utf-8")
        self.assertRegex(text, r'\[22600\] = "120x12643 \+50"')
        self.assertIn('    [248684] = "40x2589 20x2318",\n', text)
        self.assertEqual(json.dumps(make_orders.text_of(b"{}")), '"{}"')


if __name__ == '__main__':
    unittest.main()
