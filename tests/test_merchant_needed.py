"""What a click at a merchant leaves in the bags: the pieces of an equipment set, what a quest in the log
still asks for, and closed boxes among the grey items."""

import unittest

from test_addon import run
from test_classic_ui import classic
from test_merchant_sell_line import BASE

BAGS = BASE + r'''
local UI=F.UI
C_TooltipInfo=nil
for i=1,8 do addItem(7000+i,'Thing '..i,10*i,'commodity') end
local function item(slot,id,quality,more)
    local b={bag=0,slot=slot,key=tostring(id),id=id,count=5,link=link(id),loc={},quality=quality}
    for k,v in pairs(more or {}) do b[k]=v end
    return b
end
bags={}
AH.merchantItems=function() return bags end
T.sellWay=function() return 'vendor' end
local function ids(list)
    local out={}
    for _,s in ipairs(list) do out[#out+1]=s.id..'x'..s.count end
    table.sort(out)
    return table.concat(out,' ')
end
local sets={}
C_Container.GetContainerItemEquipmentSetInfo=function(bag,slot) return sets[slot]~=nil,sets[slot] or '' end
local quests={}
C_QuestLog={
    GetNumQuestLogEntries=function() return #quests,#quests end,
    GetInfo=function(i) return quests[i] end,
    GetQuestObjectives=function(id)
        for _,q in ipairs(quests) do if q.questID==id then return q.objectives end end
    end,
}
local function quest(id,...)
    local objectives={}
    for i,text in ipairs({...}) do
        objectives[i]={text=text,type='item',finished=false,numRequired=tonumber(text:match('/(%d+)')) or 1}
    end
    quests[#quests+1]={questID=id,isHeader=false,isHidden=false,objectives=objectives}
    return quests[#quests]
end
'''


class EquipmentSetTests(unittest.TestCase):
    def test_a_grey_piece_of_a_set_is_not_junk(self):
        run(BAGS + r'''
        bags={item(1,7001,0),item(2,7002,0)}
        sets[2]='Fishing'
        assert(ids(T.junkList())=='7001x5',ids(T.junkList()))
        sets={}
        assert(ids(T.junkList())=='7001x5 7002x5','taken out of the set')''')

    def test_sell_to_vendor_leaves_a_set_piece_until_the_player_sends_it_there(self):
        run(BAGS + r'''
        bags={item(1,7003,1),item(2,7004,1)}
        sets[1]='Town'
        assert(ids(T.vendorSellList())=='7004x5',ids(T.vendorSellList()))
        F.db.routeChoice={['7003']='vendor'}
        assert(ids(T.vendorSellList())=='7003x5 7004x5',ids(T.vendorSellList()))''')


class QuestTests(unittest.TestCase):
    def test_what_a_quest_asks_for_stays_in_both_forms_of_its_line(self):
        run(BAGS + r'''
        bags={item(1,7001,0),item(2,7002,0),item(3,7003,1),item(4,7004,1)}
        quest(11,'3/5 Thing 1','Thing 3: 5/5')
        assert(ids(T.junkList())=='7002x5',ids(T.junkList()))
        assert(ids(T.vendorSellList())=='7002x5 7004x5',ids(T.vendorSellList()))
        quests={}; now=now+1
        assert(ids(T.junkList())=='7001x5 7002x5','the quest is handed in')''')

    def test_only_the_units_the_quests_ask_for_stay(self):
        run(BAGS + r'''
        bags={item(1,7003,1,{count=20}),item(2,7003,1,{count=20}),item(3,7003,1,{count=5})}
        quest(11,'0/10 Thing 3')
        assert(ids(T.vendorSellList())=='7003x20 7003x5','20 of 45 stay for 10: '..ids(T.vendorSellList()))
        quest(12,'0/15 Thing 3'); now=now+1
        assert(ids(T.vendorSellList())=='7003x20','two quests need 25: '..ids(T.vendorSellList()))''')

    def test_other_lines_of_the_quest_log_keep_nothing(self):
        run(BAGS + r'''
        bags={item(1,7001,0),item(2,7002,0),item(3,7003,0),item(4,7004,0)}
        quest(11,'0/8 Thing 1').objectives[1].type='monster'
        quest(12,'0/8 Thing 2').isHeader=true
        quest(13,'0/8 Thing 3').isHidden=true
        quest(14,'0/8 Thing 40',' : 0/8','Speak with Thing 4')
        assert(ids(T.junkList())=='7001x5 7002x5 7003x5 7004x5',ids(T.junkList()))''')

    def test_stock_bought_for_a_merchant_goes_all_the_same(self):
        run(BAGS + r'''
        bags={item(1,7003,1)}
        quest(11,'0/10 Thing 3')
        assert(ids(T.vendorSellList())=='')
        F.Engine.char().positions['7003']={qty=5,cost=20,mode='vendor'}
        assert(ids(T.vendorSellList())=='7003x5')
        bags[2]=item(2,7003,1,{count=12})
        assert(ids(T.vendorSellList())=='7003x5','the quest keeps its own stack: '..ids(T.vendorSellList()))''')

    def test_a_client_that_cannot_answer_changes_nothing(self):
        run(BAGS + r'''
        bags={item(1,7001,0)}
        quest(11,'0/10 Thing 1'); sets[1]='Town'
        C_QuestLog.GetQuestObjectives=function() error('restricted') end
        C_Container.GetContainerItemEquipmentSetInfo=function() error('restricted') end
        assert(ids(T.junkList())=='7001x5')
        C_QuestLog,C_Container.GetContainerItemEquipmentSetInfo=nil,nil; now=now+1
        assert(ids(T.junkList())=='7001x5')''')

    def test_gear_the_class_cannot_use_stays_for_a_quest(self):
        run(BAGS + r'''
        addItem(7101,'Ornate Mithril Pants',100,'gear')
        putBag(0,1,7101,1,'Ornate Mithril Pants')
        AH.unusableGear=function(id) return id==7101 end
        assert(#T.unusableGearList()==1)
        quest(11,'0/1 Ornate Mithril Pants'); now=now+1
        local sale,better=T.unusableGearList()
        assert(#sale==0 and #better==0)''')


class BoxTests(unittest.TestCase):
    def test_a_closed_grey_box_is_not_junk(self):
        run(BAGS + r'''
        bags={item(1,7001,0,{hasLoot=true}),item(2,7002,0)}
        assert(ids(T.junkList())=='7002x5',ids(T.junkList()))
        F.db.routeChoice={['7001']='vendor'}
        assert(ids(T.junkList())=='7001x5 7002x5','the player sends it to a merchant')''')


class WindowTests(unittest.TestCase):
    def test_the_page_names_what_stays_and_why(self):
        run(BAGS + r'''
        bags={item(1,7001,0),item(2,7002,0),item(3,7003,1)}
        quest(11,'0/5 Thing 1','0/5 Thing 3'); sets[2]='Town'
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        local win=UI.merchantWin
        assert(win.junk:GetText()=='Sell junk' and not win.junk:IsEnabled())
        win.page('codex')
        assert(UI.merchantView.refused:GetText()=='3 stay in your bags',UI.merchantView.refused:GetText())
        assert(win.refusedNote=='Left in your bags for a quest or an equipment set:\nThing 1, Thing 2, Thing 3',
            win.refusedNote)
        quests,sets={},{}; now=now+1
        UI.merchant(true)
        assert(UI.merchantView.refused:GetText()=='' and not win.refusedNote)''')

    def test_classic_says_it_under_its_list(self):
        classic().execute(BAGS + r'''
        bags={item(1,7003,1)}
        quest(11,'0/5 Thing 3')
        MerchantFrame:Show(); fire('MERCHANT_SHOW')
        UI.merchantSelect(true)
        UI.merchant(true)
        local note=UI.merchantView.sellNote:GetText() or ''
        assert(note:find('Left in your bags for a quest or an equipment set: Thing 3',1,true),note)''')


if __name__ == '__main__':
    unittest.main()
