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


if __name__ == '__main__':
    unittest.main()
