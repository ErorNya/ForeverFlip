"""What the player loots is counted by where it came from, without a button, and lands in runs, days and sales."""

import unittest

from test_addon import ADDON, load_lua, runtime

BASE = '''
F=ForeverFlip;P=F.Farm
addItem(2770,'Copper Ore',5,'commodity') addItem(2835,'Rough Stone',2,'commodity')
addItem(2447,'Peacebloom',10,'commodity') addItem(2589,'Linen Cloth',13,'commodity')
addItem(2318,'Light Leather',15,'commodity') addItem(4306,'Silk Cloth',150,'commodity')
addItem(1206,'Moss Agate',400,'commodity') addItem(2836,'Coarse Stone',15,'commodity')
addItem(774,'Malachite',15,'commodity') addItem(818,'Tigerseye',100,'commodity')
fire('AUCTION_HOUSE_CLOSED')
run(3)
enableWorld()
function day(how,id)
    local n=0
    for _,e in ipairs(P.loot(30)) do if e.how==how and e.id==id then n=n+e.qty end end
    return n
end
'''


def world(code='', data=True):
    lua = runtime()
    if data:
        for name in ('PlacesForever.lua', 'TradersForever.lua'):
            load_lua(lua, ADDON / 'Data' / name)
    lua.execute(BASE + code)
    return lua


class LootTests(unittest.TestCase):
    def test_a_vein_an_enemy_and_a_chest_are_told_apart(self):
        world('''
        loot('GameObject',1731,{{2770,3},{2835,2},{774,1}})
        assert(day('m',2770)==3 and day('m',2835)==2 and day('m',774)==1, 'a vein')
        run(10) loot('GameObject',1617,{{2447,2}})
        assert(day('h',2447)==2,'a plant')
        run(10) loot('Creature',299,{{2589,2}})
        assert(day('e',2589)==2,'an enemy')
        run(10) loot('GameObject',2843,{{2589,1},{818,1}})
        assert(day('c',2589)==1 and day('c',818)==1,'a chest')
        run(10) loot('Creature',299,{{2318,1}})
        assert(day('s',2318)==1,'skinned')
        ''')

    def test_cultivation_does_not_teach_a_wild_plant(self):
        world('''
        P.saved().objects[657382]=2447
        loot('GameObject',657382,{{2447,2}})
        assert(day('h',2447)==0 and day('c',2447)==2)
        run(10) loot('GameObject',656160,{{2447,1}})
        assert(day('h',2447)==1)
        ''')

    def test_a_chest_with_ore_in_it_is_no_vein(self):
        world('''
        local function chest(number,items) run(20) loot('GameObject',number,items) return P.saved().objects[number] end
        assert(not chest(9001,{{2770,2},{2589,3},{774,1}}),'cloth lay with it')
        assert(not chest(9002,{{2447,2},{2318,1}}),'leather lay with it')
        assert(not chest(9003,{{2770,1},{2447,1}}),'ore and a herb')
        addItem(858,'Lesser Healing Potion',10,'commodity') local read=C_Item.GetItemInfoInstant
        C_Item.GetItemInfoInstant=function(id) if id==858 then return id,'','','',1,0,1 end return read(id) end
        assert(not chest(9004,{{2770,1},{858,2}}),'potions lay with it')
        assert(day('c',2770)==4 and day('m',2770)==0,'what a chest gave is no mining')
        assert(chest(9005,{{2770,3},{2835,2},{774,1}})==2770,'a vein the list does not have')
        ''')

    def test_what_a_window_or_the_player_himself_brings_is_no_loot(self):
        world('''
        fire('MAIL_SHOW') gain(2770,20) fire('BAG_UPDATE_DELAYED') run(2)
        fire('MAIL_CLOSED') gain(2770,20) fire('BAG_UPDATE_DELAYED') run(4)
        fire('TRADE_SHOW') gain(2447,5) fire('BAG_UPDATE_DELAYED') fire('TRADE_CLOSED') run(4)
        gain(2589,3) fire('BAG_UPDATE_DELAYED') fire('TRADE_SKILL_ITEM_CRAFTED_RESULT',{itemID=2589}) run(4)
        gain(2318,1) fire('BAG_UPDATE_DELAYED') fire('PLAYER_EQUIPMENT_CHANGED',5) run(4)
        assert(#P.loot(30)==0,'nothing was farmed')
        gain(774,1) fire('BAG_UPDATE_DELAYED') fire('QUEST_TURNED_IN',1) run(4)
        assert(day('q',774)==1,'a quest gave it')
        gain(818,1) fire('BAG_UPDATE_DELAYED') run(4)
        assert(day('o',818)==1,'rolled for')
        ''')

    def test_moving_a_stack_between_bags_is_no_loot(self):
        world('''
        loot('GameObject',1731,{{2770,3}}) run(8)
        bags[1]={} bags[1][4]=bags[0][1] bags[0][1]=nil
        fire('BAG_UPDATE',0) fire('BAG_UPDATE',1) fire('BAG_UPDATE_DELAYED') run(4)
        assert(day('m',2770)==3 and #P.loot(30)==1)
        ''')

    def test_the_day_is_kept_as_one_text_and_read_back(self):
        world('''
        loot('GameObject',1731,{{2770,3}}) run(8)
        fire('PLAYER_LOGOUT')
        local text for _,v in pairs(F.db.farm.loot) do text=v end
        assert(type(text)=='string' and text:find('2770'),tostring(text))
        now=now+86400
        loot('GameObject',1731,{{2770,2}})
        assert(day('m',2770)==5,'both days: '..day('m',2770))
        local e for _,x in ipairs(P.loot(30)) do e=x end
        assert(e.places[1429]==5)
        local n=0 for _,x in ipairs(P.loot(1)) do n=n+x.qty end
        assert(n==2,'today only')
        ''')

    def test_a_reading_of_the_log_that_was_stopped_is_not_the_whole_log(self):
        world('''
        now=now+86400 local day=F.Util.localDay(F.Engine.clock()) local log=P.saved().loot
        for d=1,20 do log[day-d]='f2,'..(1400+d)..',c:6291' end
        local job=coroutine.create(function() P.observed(coroutine.yield) end) assert(coroutine.resume(job))
        addItem(6291,'Raw Brilliant Smallfish',2,'commodity')
        world.fishing=true loot('GameObject',999,{{6291,1}}) run(5) -- a catch while the log is read
        local function zones() local n=0 for _ in pairs(P.observed()) do n=n+1 end return n end
        assert(zones()==21,zones())
        while coroutine.status(job)~='dead' do assert(coroutine.resume(job)) end assert(zones()==21)
        ''')

    def test_a_visit_to_a_dungeon_is_a_run_that_notices_itself(self):
        world('''
        world.map,world.dungeon=nil,'The Stockade' fire('PLAYER_ENTERING_WORLD',false,false) run(5)
        loot('Creature',1696,{{2589,4}}) now=now+600 run(1)
        world.map,world.dungeon=1429,nil fire('PLAYER_ENTERING_WORLD',false,false)
        assert(#P.sessions(7)==0,'he may walk back in')
        now=now+2000
        local list=P.sessions(7)
        assert(#list==1 and list[1].place=='The Stockade' and list[1].auto,'the visit is kept')
        assert(list[1].secs>=600 and list[1].secs<700,list[1].secs)
        ''')

    def test_coins_of_an_enemy_count_and_a_sale_does_not(self):
        world('''
        loot('Creature',299,{{2589,1}}) money=money+37 fire('PLAYER_MONEY')
        local coin=0 for _,e in ipairs(P.loot(30)) do if e.key=='coin' then coin=e.qty end end
        assert(coin==37,coin)
        fire('MERCHANT_SHOW') money=money+500 fire('PLAYER_MONEY') fire('MERCHANT_CLOSED')
        run(5) money=money+500 fire('PLAYER_MONEY')
        for _,e in ipairs(P.loot(30)) do if e.key=='coin' then assert(e.qty==37) end end
        ''')

    def test_ore_the_lists_do_not_know(self):
        world('''
        -- An older zone of Retail: three qualities of one ore with one name, and a chest with a bar in it.
        local class={[190395]=7,[190396]=7,[190394]=7,[190311]=7,[36000]=2,[190452]=9}
        C_Item.GetItemInfoInstant=function(id) return id,'','','',1,class[id]==2 and 2 or 7,class[id] end
        for _,id in ipairs({190395,190396,190394}) do addItem(id,'Serevite Ore',50,'commodity') end
        addItem(190311,'Draconium Bar',900,'commodity') addItem(36000,'Sword',10,'gear')
        addItem(190452,'Hochenblume',5,'commodity')
        loot('GameObject',381102,{{190395,2}}) run(4)
        assert(P.group(190395)=='ore' and P.saved().objects[381102]==190395)
        loot('GameObject',381102,{{190396,1}}) loot('GameObject',381199,{{190394,1}}) run(4)
        assert(P.plain(190394)==190395 and P.group(190394)=='ore','one name, one material')
        loot('GameObject',381500,{{190452,1}}) run(4) assert(P.group(190452)=='herb')
        loot('GameObject',999,{{190311,1},{36000,1}}) run(4)
        assert(not P.group(190311) and not P.saved().objects[999],'a chest is no vein')
        ''')


if __name__ == '__main__':
    unittest.main()
