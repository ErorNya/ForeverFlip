"""Until 3.9.0-beta.2 a sale left the lost deposits of its units with the stock that stayed. Schema 20 works the
share out again, or Paid/each and the minimum price would stand below what the units were bought for."""

import unittest

from test_addon import run

OLD = '''local D=ForeverFlip.Data;local T0=1700000000
local function event(at,kind,qty,amount) return {at=T0+at,kind=kind,qty=qty,amount=amount} end
local function stock(p,lots)
    for i,lot in ipairs(lots) do lot.id,lot.key,lot.name,lot.at=i,'c:10','Bar',T0 end
    p.name,p.since='Bar',T0
    local db=D.open({schemaVersion=19,salesModel=D.SALES_MODEL,settings={},
        chars={['A-B']={positions={['c:10']=p},lots=lots,lotsJoined=1,journal={},stats={}}}})
    local c=db.chars['A-B'];local each=D.paidEach(c,'c:10')
    return c.positions['c:10'],each
end
'''


class LostShareTests(unittest.TestCase):
    def test_sold_units_take_their_share_along(self):
        # 26 for 9s 90c each, 1g 56s lost on the post, 6 sold to a merchant.
        run(OLD + '''local p,each=stock({qty=20,cost=31800,lost=15600},{{qty=26,cost=25740,left=20,sold=6,received=6000,lost=15600,
            events={event(0,'buy',26,25740),event(50,'expired',26,15600),event(90,'vendor',6,6000)}}})
        assert(p.lost==12000 and p.cost==31800,p.lost)
        assert(each==990,each)''')

    def test_a_post_loses_nothing(self):
        # Its movement holds the asking price of the whole post, 6g here.
        run(OLD + '''local p,each=stock({qty=20,cost=31800,lost=15600},{{qty=26,cost=25740,left=20,sold=6,received=6000,lost=15600,
            events={event(0,'buy',26,25740),event(20,'post',26,60000),event(50,'expired',26,15600),event(90,'vendor',6,6000)}}})
        assert(p.lost==12000 and each==990,p.lost)''')

    def test_a_loss_after_the_sale_stays_whole(self):
        run(OLD + '''local p,each=stock({qty=20,cost=31800,lost=12000},{{qty=26,cost=25740,left=20,sold=6,received=6000,lost=12000,
            events={event(0,'buy',26,25740),event(50,'vendor',6,6000),event(90,'expired',20,12000)}}})
        assert(p.lost==12000 and each==990,p.lost)''')

    def test_two_purchases_share_as_the_stock_does(self):
        run(OLD + '''local p,each=stock({qty=10,cost=1600,lost=200},{
            {qty=10,cost=1000,left=0,sold=10,received=2000,lost=100,
                events={event(0,'buy',10,1000),event(50,'cancel',10,100),event(90,'sell',10,2000)}},
            {qty=10,cost=2000,left=10,sold=0,received=0,lost=100,events={event(20,'buy',10,2000),event(50,'cancel',10,100)}}})
        assert(p.lost==100 and each==150,p.lost)''')

    def test_without_every_movement_the_purchase_decides(self):
        run(OLD + '''local p,each=stock({qty=20,cost=31800,lost=15600},{{qty=26,cost=25740,left=20,sold=6,received=6000,lost=15600}})
        assert(p.lost==12000 and each==990,p.lost)''')

    def test_a_product_keeps_the_deposits_of_its_materials(self):
        # Development builds after 3.9.0-beta.2 handed them on, and the product's own movements do not show them.
        run(OLD + '''local db=D.open({salesModel=D.SALES_MODEL,settings={},chars={}})
        local c=D.char(db,'A-B')
        D.addPosition(c,'c:10','Bar',2,400,'flip',nil,T0)
        D.addCost(c,'c:10',80,T0+10,2)
        D.log(c,{at=T0+10,key='c:10',kind='expired',qty=2,amount=80,name='Bar'})
        D.convert(c,'craft',{{key='c:10',qty=2}},{{key='c:12',name='Rod',qty=2}},T0+20)
        D.convert(c,'craft',{{key='c:12',qty=1}},{{key='c:13',name='Key',qty=1}},T0+30)
        db.schemaVersion=19
        c=D.open(db).chars['A-B']
        for _,key in ipairs({'c:12','c:13'}) do
            local p=c.positions[key]
            assert(p.qty==1 and p.cost==240 and p.lost==40 and D.paidUnit(p)==200,key..' '..tostring(p.lost))
        end''')

    def test_equal_results_share_the_price_and_the_deposits_apart(self):
        # Rounded together, the last of three results took more deposits than cost, and the three "paid" 2 for 1.
        run(OLD + '''local c=D.char(D.open({salesModel=D.SALES_MODEL,settings={},chars={}}),'A-B')
        D.addPosition(c,'i:30','Bag',1,1,'flip',nil,T0);D.addCost(c,'i:30',299,T0+10,1)
        local made={}
        for i=1,3 do made[i]={key='c:'..i,name='Dust '..i,qty=1} end
        D.convert(c,'disenchant',{{key='i:30',qty=1}},made,T0+20)
        local cost,lost,paid=0,0,0
        for _,m in ipairs(made) do
            local p=c.positions[m.key]
            cost,lost,paid=cost+p.cost,lost+p.lost,paid+D.paidUnit(p)
        end
        assert(cost==300 and lost==299 and paid==1,cost..' '..lost..' '..paid)''')

    def test_stock_no_purchase_covers_is_left_alone(self):
        run(OLD + '''local p=stock({qty=20,cost=31800,lost=15600},{})
        assert(p.lost==15600,p.lost)''')


if __name__ == '__main__':
    unittest.main()
