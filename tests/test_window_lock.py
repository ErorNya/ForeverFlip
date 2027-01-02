"""Settings, Appearance: a drag moves no Forever Flip window while they are locked; names sort without regard to case."""

import unittest

from test_addon import run, runtime
from test_classic_ui import classic

DRAG = """
local F,UI=ForeverFlip,ForeverFlip.UI
function drag(w,part)
    local moved=false
    function w:StartMoving() moved=true end
    function w:StopMovingOrSizing() end
    function w:GetPoint() return 'TOPLEFT',UIParent,'TOPLEFT',120,-200 end
    part:GetScript('OnDragStart')(part) part:GetScript('OnDragStop')(part)
    return moved
end
function locked(on) F.db.settings.windowLock=on end
"""


class LockTests(unittest.TestCase):
    def test_every_window_stays_where_it_is_while_locked(self):
        for client in (runtime, classic):
            with self.subTest(client.__name__):
                client().execute(DRAG + """
                addItem(10,'Linen Cloth',5,'commodity') fullScan()
                UI.showHistory('c:10')
                local plan=UI.showMaterialPopup('craft',{{key='c:10',id=10,qty=5,max=100,total=500,name='Linen Cloth'}},
                    {quantity=1,title='Buy materials'},function() end)
                local simple=UI.showSimple() or UI.simple
                local parts={{UI.historyFrame,UI.historyFrame},{plan,plan.header},{simple,rawget(simple,'head') or simple}}
                if UI.win then parts[#parts+1]={UI.win.frame,UI.win.head} end
                local s=F.db.settings
                s.materialPopupPos,s.simpleAt=nil,nil
                locked(true)
                for i,p in ipairs(parts) do assert(not drag(p[1],p[2]),'window '..i..' is locked') end
                assert(not s.materialPopupPos and not s.simpleAt,'no place is saved for a window nobody moved')
                locked(false)
                for i,p in ipairs(parts) do assert(drag(p[1],p[2]),'window '..i..' is free') end
                """)

    def test_it_is_off_at_first_and_has_a_switch_in_both_looks(self):
        for client in (runtime, classic):
            with self.subTest(client.__name__):
                client().execute("""
                local F,UI=ForeverFlip,ForeverFlip.UI
                assert(F.db.settings.windowLock==false)
                UI.show('settings:display')
                for _,b in ipairs(UI.settingFrames.display.optionBoxes) do
                    if b.setting=='windowLock' then
                        b:SetChecked(true) b:GetScript('OnClick')(b,'LeftButton')
                    end
                end
                assert(F.db.settings.windowLock==true)
                """)


class NameOrderTests(unittest.TestCase):
    def test_capitals_do_not_split_the_list(self):
        run("""
        local U=ForeverFlip.Util
        local names={'bolt of Silk','Arcane Dust','apple','Äther','Bolt of Linen','ähre'}
        table.sort(names,U.nameBefore)
        assert(table.concat(names,', ')=='apple, Arcane Dust, Bolt of Linen, bolt of Silk, ähre, Äther',table.concat(names,', '))
        assert(not U.nameBefore('a','a') and U.nameBefore('A','a') and not U.nameBefore('a','A'),'one order for two spellings')
        """)

    def test_the_tables_of_the_auction_house_use_it(self):
        run("""
        local rows={}
        for _,name in ipairs({'bolt','Axe','Club'}) do rows[#rows+1]={title=name,values={name,1}} end
        local function shown() local t={} for _,r in ipairs(rows) do t[#t+1]=r.title end return table.concat(t,' ') end
        local sort=ForeverFlip.UI.common.house.sort
        sort(rows,1,false) assert(shown()=='Axe bolt Club',shown())
        sort(rows,1,true) assert(shown()=='Club bolt Axe',shown())
        sort(rows,2,false) assert(shown()=='Axe bolt Club','equal ones go by name: '..shown())
        """)


if __name__ == "__main__":
    unittest.main()
