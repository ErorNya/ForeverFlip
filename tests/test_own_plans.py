"""The player's own purchase plan: bought under it, counted, and kept through Hide and Show again."""

import unittest

from test_addon import SETUP, run

PLAN = '''
local F=ForeverFlip
local D,T,Sh,UI=F.Deals,F.Trade,F.Shopping,F.UI
F.db.settings.autoVerify=false
addAuction(10,60,15)
assert(Sh.add('c:10',90,20,'Linen Cloth'))
assert(Sh.setPlan('c:10',{budget=900,perDay=2}))
local function check() D.verify('c:10');run(0.1);answer();UI.refresh() end
local function plan() return Sh.saved('c:10').plan end
'''
SITE = SETUP + '''
ForeverFlipPlans={generated=now,plans={{id=7,title='Bags',state='active',scope=ForeverFlip.Engine.scope(),
    items={{item=30,action='buy_and_sell',quantity=2,max=35000,target=50000}}}}}
''' + PLAN


class OwnPlanTests(unittest.TestCase):
    def test_a_planned_item_is_bought_from_my_list(self):
        run(SETUP + PLAN + '''UI.show('shop');UI.refresh()
        UI.shopTable.rows[1]:Click();check()
        local d=Sh.savedDeal('c:10')
        assert(d and d.qty==10 and d.cost==600 and d.plan==nil, 'the budget buys ten at 90')
        assert(UI.shopBuy:IsVisible() and UI.shopBuy:IsEnabled())
        UI.shopBuy:Click();T.onQuote(60,600);T.confirm();T.onCommodityBought()
        assert(plan().spent==600 and plan().today==1, tostring(plan().spent))
        assert(Sh.saved('c:10').qty==10)''')

    def test_a_purchase_from_all_counts_toward_the_plan_and_the_plan_page_opens(self):
        run(SITE + '''check()
        assert(T.buy('c:10','shop'));T.onQuote(60,600);T.confirm();T.onCommodityBought()
        local journal=F.Engine.char().journal
        assert(journal[#journal].kind=='buy' and journal[#journal].plan==nil, 'no table in the journal')
        assert(plan().spent==600 and plan().today==1, tostring(plan().spent))
        assert(Sh.saved('c:10').qty==20, 'the target of the list is for purchases made there')
        UI.show('advisor:plan');UI.refresh()''')

    def test_a_journal_with_a_plan_table_from_before_is_read(self):
        run(SITE + '''local c=F.Engine.char()
        c.journal[#c.journal+1]={at=now,kind='buy',key='i:30',qty=1,amount=5,plan={budget=900}}
        c.journal[#c.journal+1]={at=now,kind='buy',key='i:30',qty=1,amount=5,plan=7}
        F.Plans.changed()
        assert(F.Plans.bought(7,30)==1)
        UI.show('advisor:plan');UI.refresh()''')

    def test_a_spent_plan_stops_a_purchase_from_any_page(self):
        run(SETUP + PLAN + '''check()
        local d=D.forPurchase('c:10','shop');assert(T.canBuy(d))
        plan().spent=900
        assert(not T.canBuy(d) and not T.buy('c:10','shop'))''')

    def test_show_again_brings_the_plan_back_with_what_it_spent(self):
        run(SETUP + PLAN + '''plan().spent,plan().day,plan().today=870,math.floor(now/86400),1
        local hour=date('*t',now).hour
        plan().from,plan().to=hour,(hour+1)%24
        UI.show('shop');UI.refresh();UI.shopTable.rows[1]:Click();UI.refresh()
        UI.shopIgnore:Click();UI.refresh()
        assert(not Sh.saved('c:10') and Sh.blocked('c:10'))
        UI.show('shop:hidden');UI.refresh();UI.shopTable.rows[1]:Click();UI.refresh()
        UI.shopShow:Click();UI.refresh()
        local e=assert(Sh.saved('c:10'));local p=assert(e.plan)
        assert(e.max==90 and e.qty==20 and p.budget==900 and p.spent==870 and p.perDay==2)
        assert(p.today==1 and p.day==math.floor(now/86400) and p.from==hour)
        assert(Sh.entry('c:10')==nil, 'what is left buys none at 90')''')

    def test_removing_an_item_removes_its_planned_deal(self):
        run(SETUP + PLAN + '''check();assert(D.forPurchase('c:10','shop'))
        Sh.remove('c:10');assert(not D.forPurchase('c:10','shop'))''')


class LateAnswerTests(unittest.TestCase):
    BOUGHT = SETUP + PLAN + '''local c = F.Engine.char()
    UI.show('shop'); UI.refresh(); UI.shopTable.rows[1]:Click(); check()
    UI.shopBuy:Click(); fire('COMMODITY_PRICE_UPDATED', 60, 600); now = now + 1
    assert(T.confirm() and T.op.cost == 600)
    '''

    def test_a_purchase_settled_later_counts_toward_the_list_and_the_plan(self):
        run(self.BOUGHT + '''run(32)
        assert(#c.unknown == 1)
        T.settle(1, true)
        assert(Sh.saved('c:10').qty == 10, 'ten of the twenty are here')
        assert(plan().spent == 600 and plan().today == 1, tostring(plan().spent))''')

    def test_a_purchase_without_an_answer_holds_the_budget_and_the_units(self):
        run(self.BOUGHT + '''run(32)
        assert(#c.unknown == 1 and not plan().spent)
        local e = assert(Sh.entry('c:10'))
        assert(e.qty == 3, '300 of the 900 are left at 90: ' .. tostring(e.qty))
        check()
        local d = Sh.savedDeal('c:10')
        assert(d and d.qty == 3 and d.cost == 180, d and d.qty)
        Sh.setPlan('c:10', { budget = 600 })
        assert(Sh.waiting('c:10') == 'unanswered' and not Sh.entry('c:10'), tostring(Sh.waiting('c:10')))
        Sh.setPlan('c:10', { perDay = 1 })
        assert(Sh.waiting('c:10') == 'unanswered')
        Sh.setPlan('c:10', nil)
        assert(Sh.entry('c:10').qty == 10, 'ten of the twenty may be here')
        Sh.saved('c:10').qty = 10
        assert(Sh.waiting('c:10') == 'unanswered' and not Sh.entry('c:10'))
        T.settle(1, false)
        assert(not Sh.waiting('c:10') and Sh.entry('c:10').qty == 10)''')

    def test_a_site_plan_and_a_trip_hold_the_units_too(self):
        run(SITE + '''local c = F.Engine.char()
        Sh.remove('c:10')
        assert(Sh.entry('i:30').qty == 2)
        c.unknown = { { key = 'i:30', name = 'Linen Bag', qty = 1, cost = 30000, plan = 7, at = now } }
        F.Plans.changed()
        assert(Sh.entry('i:30').qty == 1)
        T.settle(1, false)
        assert(Sh.entry('i:30').qty == 2)
        local trip = { from = F.Engine.scope(), items = { ['c:10'] = { qty = 10, bought = 3, max = 90, sell = 150 } } }
        F.Transfer.trip = function() return trip end
        c.unknown = { { key = 'c:10', qty = 5, cost = 300, strategy = 'transfer', shopMax = 90, resell = 150, at = now } }
        assert(F.Transfer.order('c:10').qty == 2)''')

    def test_not_bought_leaves_the_list_and_the_plan(self):
        run(self.BOUGHT + '''run(32); T.settle(1, false)
        assert(Sh.saved('c:10').qty == 20 and (plan().spent or 0) == 0)''')

    def test_the_plan_counts_a_purchase_answered_after_an_edit(self):
        run(self.BOUGHT + '''local rule = Sh.saved('c:10')
        assert(Sh.add('c:10', 95, 20, 'Linen Cloth'))
        assert(Sh.saved('c:10') ~= rule and plan(), 'the edited row keeps its plan')
        T.onCommodityBought()
        assert(plan().spent == 600 and plan().today == 1, tostring(plan().spent))''')


if __name__ == '__main__':
    unittest.main()
