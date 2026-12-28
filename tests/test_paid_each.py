"""Paid/each on Selling: what one unit was bought for, also after it was made into something else."""

import unittest

from test_addon import run
from test_classic_ui import classic

STOCK = '''local F=ForeverFlip;local T,UI,D,C,U=F.Trade,F.UI,F.Data,F.Crafting,F.Util
F.db.settings.sniper=false;F.db.settings.autoVerify=false
addItem(10,'Copper Bar',5,'commodity');addItem(11,'Tin Bar',5,'commodity');addItem(12,'Bronze Bar',5,'commodity')
addItem(13,'Strange Dust',5,'commodity');addItem(14,'Lesser Essence',5,'commodity')
local c=D.char(F.db,F.Engine.owner());local t0=now-9000
local function buy(id,units,cost,at,mixed)
    D.addPosition(c,'c:'..id,'item '..id,units,cost,'flip',nil,at or t0,nil,nil,nil,nil,nil,nil,mixed)
end
local function craft(parts,made,at,missing)
    local inputs={};for id,n in pairs(parts) do inputs[#inputs+1]={key='c:'..id,qty=n} end
    return D.convert(c,'craft',inputs,{{key='c:12',name='Bronze Bar',qty=made}},at or now,missing)
end
local function paid(id) local each,average,why=D.paidEach(c,'c:'..id);return each,average and true or false,why or {} end
local function plain(s) return (s:gsub('|c%x%x%x%x%x%x%x%x',''):gsub('|r','')) end
'''


class PaidTests(unittest.TestCase):
    def test_one_price_is_exact_and_two_are_an_average(self):
        run(STOCK + '''assert(paid(10)==nil,'never bought')
        buy(10,5,500);local each,average=paid(10);assert(each==100 and not average)
        buy(10,5,1500);each,average=paid(10);assert(each==200 and average,'1s and 3s within one row of the journal')
        buy(11,3,100);each,average=paid(11);assert(math.floor(each)==33 and average,'does not divide')
        buy(13,4,400,t0,true);each,average=paid(13);assert(each==100 and average,'one purchase over lots of several prices')''')

    def test_lost_deposits_are_not_what_was_paid(self):
        run(STOCK + '''buy(10,5,500);D.addCost(c,'c:10',50,now,5)
        local each,average,why=paid(10)
        assert(each==100 and not average and why.lost==10,tostring(each)..' '..tostring(why.lost))''')

    def test_a_craft_takes_what_its_materials_cost(self):
        run(STOCK + '''buy(10,4,400);buy(11,4,800)
        craft({[10]=2,[11]=2},2)
        local each,average,why=paid(12)
        assert(each==300 and not average and why.made=='craft',tostring(each)..tostring(average))
        craft({[10]=1,[11]=1},1,now+5)
        each,average=paid(12);assert(each==300 and not average,'the same price again')
        buy(10,1,500,now+10);craft({[10]=1,[11]=1},1,now+20)
        each,average=paid(12);assert(each>300 and average,'a dearer bar went into the last one')''')

    def test_deposits_lost_on_materials_stay_apart_and_stay_counted(self):
        run(STOCK + '''buy(10,2,200);D.addCost(c,'c:10',40,now,2)
        craft({[10]=2},1)
        local each,_,why=paid(12)
        assert(each==200 and why.lost==40 and c.positions['c:12'].cost==240,tostring(each)..' '..tostring(why.lost))''')

    def test_a_disenchant_shares_the_price_of_the_item(self):
        run(STOCK + '''buy(10,1,1000)
        D.convert(c,'disenchant',{{key='c:10',qty=1}},{{key='c:13',name='Dust',qty=2,value=100},{key='c:14',name='Essence',qty=1,value=300}},now)
        local dust,average,why=paid(13);local essence=paid(14)
        assert(dust==200 and essence==600 and average and why.made=='disenchant',dust..' '..essence)
        assert(dust*2+essence==1000,'nothing is lost')
        craft({[13]=2,[14]=1},1)
        assert(paid(12)==1000,'and goes on into what is made of them')''')

    def test_materials_nobody_bought_are_named(self):
        run(STOCK + '''buy(10,1,100);craft({[10]=1},1,now,true)
        local each,average,why=paid(12);assert(each==100 and average and why.partial)''')

    def test_a_disenchant_of_an_item_the_game_has_not_loaded_keeps_its_price(self):
        run(STOCK + '''local DE=F.Disenchant;buy(10,1,1000)
        local band=DE.band;DE.band=function() return nil end
        GetNumLootItems=function() return 1 end
        GetLootSlotLink=function() return link(13) end
        GetLootSlotInfo=function() return 1,'Dust',4 end
        DE.casting={id=10,link=link(10),at=now}
        DE.onLoot();DE.band=band
        assert(not c.positions['c:10'] and paid(13)==250,tostring(paid(13)))''')

    def test_a_craft_cast_in_the_game_says_when_a_material_was_not_bought(self):
        run(STOCK + '''c.recipes={[900]={name='Bronze',out=12,n=2,nMax=2,learned=true,r={{10,1},{11,1}}}}
        buy(10,2,200);C.onCast(900)
        local each,average,why=paid(12);assert(each==50 and average and why.partial,tostring(each))''')


PAGE = STOCK + '''putBag(0,1,10,5);putBag(0,2,11,3);putBag(0,3,13,4);putBag(0,4,12,2)
buy(10,5,500);D.addCost(c,'c:10',50,now,5);buy(11,3,100);buy(12,1,700)
UI.show('sell');UI.refresh()
local function column() for i,h in ipairs(UI.sellTable.headers) do
    if (h:GetText() or ''):upper():find('PAID/EACH',1,true) then return i end end end
local function cell(id) for _,r in ipairs(UI.sellTable.rows) do
    if r:IsShown() and r.item and r.item.id==id then return r.cols[column()-1] end end end
local function said(id) return plain(cell(id):GetText()) end
'''


class PageTests(unittest.TestCase):
    def test_the_column_stands_on_both_pages(self):
        for name, start in (('Modern', run), ('Classic', classic)):
            with self.subTest(page=name):
                start(PAGE + '''assert(column(),'no Paid/each')
                local one=said(10);assert(not one:find('~',1,true) and one~='—' and one~='-',one)
                assert(said(11):find('~',1,true),said(11))
                assert(said(13)=='—' or said(13)=='-','nothing known: '..said(13))
                assert(said(12):find('~',1,true),'two in the bags and one of them bought: '..said(12))''')

    def test_the_column_explains_itself(self):
        for name, start in (('Modern', run), ('Classic', classic)):
            with self.subTest(page=name):
                start(PAGE + '''local function hover(id)
                    tooltipLines={};cell(id):GetScript('OnEnter')(cell(id));return plain(table.concat(tooltipLines,' ## '))
                end
                assert(hover(10):find('Lost deposits add 10c to each',1,true),hover(10))
                assert(hover(12):find('1 of 2 units',1,true),hover(12))
                assert(hover(11):find('average',1,true),hover(11))''')

    def test_it_sorts(self):
        run(PAGE + '''UI.sellTable.headers[column()]:Click();UI.refresh()
        assert(UI.sellTable.sorted[1].id==12 and UI.sellTable.sorted[2].id==10,UI.sellTable.sorted[1].id)''')

    def test_the_tooltip_and_the_card_say_the_same_price(self):
        run(PAGE + '''local market=D.market(F.db,F.Engine.scope());market.history['c:10']={scan={at=now,market=300}};market.scannedAt=now
        UI.tipCache=nil;tooltipLines={};GameTooltip.itemLink=link(10)
        for _,fn in ipairs(tooltipCalls) do fn(GameTooltip) end
        local text=plain(table.concat(tooltipLines,' ## '))
        assert(text:find('5, paid 1s each (50c lost on reposts)',1,true),text)''')


if __name__ == '__main__':
    unittest.main()
