import unittest

from test_addon import run
from test_status_ui import SETUP


WAR = SETUP + """
local M = F.Market
local h, t, key = {}, F.Engine.clock(), 'c:10'
F.Data.market(F.db, F.Engine.scope()).history[key]=h
local function observe(at,cuts)
    M.recordSales(h,{[100]=12},900,at,{},cuts)
end
"""


class PriceWar(unittest.TestCase):
    def test_repeat_interval_and_independent_taskbar_flash(self):
        run(SETUP + """
        local s = F.db.settings
        local sound, flash = 0, 0
        function F.Log.sound() sound = sound + 1 end
        function FlashClientIcon() flash = flash + 1 end
        s.alertMinProfit, s.alerts, s.alertFlash, s.alertSound = 0, true, true, false
        s.alertRepeatMinutes = 5
        local d = deal(10)
        assert(D.alert(d) and sound == 0 and flash == 1)
        now = now + 299
        assert(not D.alert(d))
        s.alertFlash, s.alertSound = false, true
        now = now + 1
        assert(D.alert(d) and sound == 1 and flash == 1)
        s.alertRepeatMinutes = 30
        now = now + 1799
        assert(not D.alert(d))
        now = now + 1
        assert(D.alert(d))
        d.profit = d.profit * 1.21
        assert(D.alert(d))
        """)

    def test_only_recent_repeated_undercuts_or_own_responses_predict_a_war(self):
        run(WAR + """
        observe(t-36000,15)
        assert(not M.priceWar(h,t-36000))
        observe(t-900,5)
        assert(not M.priceWar(h,t-900))
        observe(t-900,5)
        assert(not M.priceWar(h,t-900))
        observe(t,4)
        assert(M.priceWar(h,t)>0)
        assert(not M.priceWar(h,t+M.WAR_WINDOW+1))
        assert(not M.priceWar(h,t-10))
        observe(t+M.WAR_WINDOW+1,0)
        assert(not M.priceWar(h,t+M.WAR_WINDOW+1))
        assert(not M.priceWar({},t,2) and M.priceWar({},t,3)>0)
        """)

    def test_a_price_war_is_shown_without_changing_sale_chance(self):
        run(WAR + """
        observe(t-900,7)
        observe(t,6)
        local d=deal(10,"flip")
        local saleChance,_,parts=D.dealSaleChance(d,t)
        assert(parts.war)
        assert(UI.saleChanceSentence(d,t):find("Price war") and UI.warNote(parts)=="Price war")
        local lo,hi=M.chanceLimits(saleChance,parts)
        assert(lo<=saleChance and hi>=saleChance and lo>=0 and hi<=1)
        local v=deal(10,"vendor")
        assert(D.dealSaleChance(v,t)==1 and not UI.warNote(select(3,D.dealSaleChance(v,t))))
        assert(D.saleChanceAt(key,d.exit,t)==saleChance)
        local _,_,_,war=UI.purchaseSummary(d)
        assert(war=="Price war")
        h.sales.priorCutAt=0
        local calm,_,still=D.dealSaleChance(d,t)
        assert(not still.war and calm==saleChance)
        """)

    def test_fight_history_marks_and_clears_the_war_at_once(self):
        run(WAR + """
        observe(t-900,0)
        observe(t,0)
        local before=D.saleChanceAt(key,100,t)
        F.db.fights={[key]={t-86401,t-86400,t-1800,t-900,t+600}}
        assert(F.Trade.rounds(key,t)==3)
        local saleChance,parts=D.saleChanceAt(key,100,t)
        assert(saleChance==before and parts.war)
        local _,clear=D.saleChanceAt(key,100,t+1)
        assert(not clear.war)
        """)

    def test_no_alert_leaks_from_chat_only_and_no_alert_repeats(self):
        run(SETUP + """
        local s=F.db.settings
        local say,sound,flash=0,0,0
        F.Log.setEcho("deal",true)
        function print() say=say+1 end
        function F.Log.sound() sound=sound+1 end
        function FlashClientIcon() flash=flash+1 end
        local d=deal(10)
        s.alertMinProfit=100
        assert(not D.alert(d))
        s.alertMinProfit,s.alerts=0,false
        local n=#F.Log.history
        assert(D.alert(d))
        assert(#F.Log.history==n+1 and F.Log.history[n+1].category=="deal")
        assert(say==0 and sound==0 and flash==0 and not UI.dealNotice)
        s.alerts,s.alertSound,s.alertFlash=true,false,false
        assert(not D.alert(d))
        d.profit=120
        s.alertDuration,s.alertPosition=8,"LEFT"
        assert(D.alert(d) and say==1 and sound==0 and flash==0)
        local frame=UI.dealNotice
        assert(frame:IsShown() and frame.remaining==8 and frame.caption:GetText():find('Item 10',1,true))
        function frame:IsMouseOver() return true end
        frame:GetScript("OnUpdate")(frame,8.1)
        assert(frame:IsShown(),'it waits while the pointer is on it')
        function frame:IsMouseOver() return false end
        frame:GetScript("OnUpdate")(frame,8.1)
        assert(not frame:IsShown())
        s.alertSound,s.alertFlash=true,true
        assert(D.alert(deal(20)) and flash==1 and sound==1)
        s.alerts=false
        frame:GetScript("OnUpdate")(frame,0.01)
        assert(not frame:IsShown())
        """)

    def test_a_notice_can_be_dragged_to_a_place_of_the_players_own(self):
        run(SETUP + """
        local F, UI = ForeverFlip, ForeverFlip.UI
        local s = F.db.settings
        s.alerts, s.alertPosition = true, 'MANUAL'
        UI.common.placeDealNotice()
        local w = UI.dealNotice
        assert(w:IsShown() and w.placing and w.hide:GetText() == 'Done' and not w.open:IsShown())
        w:GetScript('OnUpdate')(w, 100)
        assert(w:IsShown(), 'it waits for Done')
        UI.showDealNotice('Copper Ore', 500, 'c:71')
        assert(w.placing and w.key == false, 'a deal does not take the strip out of the hand')
        function w:GetCenter() return 700, 200 end
        local at
        function w:SetPoint(point, _, _, x, y) at = { point, x, y } end
        function UIParent:GetCenter() return 960, 540 end
        w:GetScript('OnMouseDown')(w)
        w:GetScript('OnDragStart')(w); w:GetScript('OnDragStop')(w)
        assert(s.alertPlace[1] == -260 and s.alertPlace[2] == -340, s.alertPlace[1])
        w.hide:Click()
        assert(not w:IsShown())
        UI.showDealNotice('Copper Ore', 500, 'c:71')
        assert(w:IsShown() and not w.placing and w.open:IsShown())
        assert(at[1] == 'CENTER' and at[2] == -260 and at[3] == -340, 'the notices stand there')
        -- Its own places are for the other choices.
        s.alertPosition = 'TOP'; UI.showDealNotice('Copper Ore', 500, 'c:71')
        local before = s.alertPlace[1]
        w:GetScript('OnMouseDown')(w); w:GetScript('OnDragStart')(w)
        assert(not w.dragged and s.alertPlace[1] == before)
        """)
