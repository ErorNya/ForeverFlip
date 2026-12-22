"""The Modern price history popup uses the chart's selected time range and source."""

import unittest

from test_addon import run
from test_auctionator import BASE, PRICES
from test_classic_ui import classic, clean
from test_crafting import CRAFT


CHART_ONLY = """
        local function size(view)
            view.spark.GetWidth=function() return 480 end
            view.spark.GetHeight=function() return 90 end
            view.paintView()
        end
"""
CHART = CHART_ONLY + """
        local day,hour=math.floor(now/86400),math.floor(now/3600)
        local market=F.Data.market(F.db,F.Engine.scope())
        local h={}
        market.history['c:10']=h
"""


class ModernHistoryTests(unittest.TestCase):
    def test_product_and_reagent_history_leave_the_plan_selection_untouched(self):
        run(CRAFT + """
        fire('TRADE_SKILL_SHOW')
        local UI=F.UI
        local function open(row,key)
            row.scripts.OnClick(row,'RightButton')
            local w=UI.historyFrame
            assert(w and w:IsShown() and w.key==key, w and w.key)
            w:Hide()
        end
        UI.show('crafting')
        open(UI.craftTable.rows[1],'c:50')
        assert(not UI.craftSelected)
        addItem(2589,'Linen Cloth',10,'commodity')
        F.Levelling.price=function() return 120 end
        F.Levelling.have=function() return 2 end
        UI.show('levelling')
        local state=UI.levelling
        state.line=129
        UI.levelFrom:SetText('1')
        UI.levelTo:SetText('30')
        UI.levelPlan:Click()
        local item=state.plan.steps[1].recipe.item
        addItem(item,'Bandage',10,'commodity')
        open(UI.levelTable.rows[1],'c:'..item)
        assert(not state.step)
        UI.levelTable.rows[1]:Click()
        assert(state.detail.lines.full():find('Net per item', 1, true))
        local material=state.detail.parts.rows[1]
        assert(material:IsShown() and material.historyID==2589)
        open(material, 'c:2589')
        assert(state.step)
        assert(state.detail.lines.full():find('Net per item', 1, true))
        local opened
        UI.shopLink=function(key, link, qty) opened={key=key, qty=qty} end
        material:Click()
        assert(opened.key=='c:2589' and opened.qty==math.max(1,state.step.materials[1][2]-2))
        UI.levelView:Click()
        open(UI.levelBuyTable.rows[1],'c:2589')
        assert(not state.material)
        """)

    def test_recipe_material_opens_the_draft_with_the_quantity_for_that_material(self):
        run(CRAFT + """
        fire('TRADE_SKILL_SHOW')
        local UI=F.UI
        UI.show('crafting')
        UI.craftTable.rows[1]:Click()
        local row=UI.craftDetail.parts.rows[1]
        assert(row:IsShown() and row.key=='c:10' and row.buy==2)
        row:Click()
        assert(UI.section=='shop' and UI.shopDraft.key=='c:10')
        assert(tonumber(UI.shopQty:GetText())==2 and not F.Shopping.saved('c:10'))
        """)

    def test_right_click_in_the_simple_window_keeps_the_purchase_selection(self):
        run(BASE + """
        F.db.settings.mode='simple'
        fullScan()
        UI.showSimple()
        UI.frame:Hide()
        UI.refresh()
        local row=UI.simple.rows[1]
        assert(row:IsShown() and row.key)
        row.scripts.OnClick(row,'RightButton')
        assert(UI.historyFrame:IsShown() and UI.historyFrame.key==row.key and not UI.simpleState.selected)
        checkErrors()
        """)

    def test_classic_dragging_and_hovering_the_same_hour_at_two_prices(self):
        check = """
        local F,UI=ForeverFlip,ForeverFlip.UI
        local h=F.Data.market(F.db,F.Engine.scope()).history
        h['c:10']={scan={at=now,market=240,low=170}}
        UI.showHistory('c:10')
        local w=UI.historyFrame
        local moving
        function w:StartMoving() moving=true end
        function w:StopMovingOrSizing() moving=false end
        w.scripts.OnDragStart(w)
        assert(moving)
        w.scripts.OnDragStop(w)
        assert(moving==false)
        w.ranges.hours:Click()
        local chart=w.chart
        assert(w.bars[24].cheap:IsShown() and #chart.dots==2)
        local yellow,blue=chart.dots[1],chart.dots[2]
        assert(yellow.x==blue.x and yellow.y>blue.y)
        local x,y=blue.x,blue.y
        function GetCursorPosition() return (x+50)*1.5,(y+75)*1.5 end
        function chart:GetEffectiveScale() return 1.5 end
        function chart:GetLeft() return 50 end
        function chart:GetBottom() return 75 end
        chart.scripts.OnEnter(chart)
        chart.scripts.OnUpdate()
        assert(chart.read:GetText():find('Cheapest') and chart.read:GetText():find(F.Util.exactMoney(170),1,true))
        y=yellow.y
        chart.scripts.OnUpdate()
        assert(chart.read:GetText():find('Usual price') and chart.read:GetText():find(F.Util.exactMoney(240),1,true))
        chart.scripts.OnLeave(chart)
        assert(not chart.cross:IsShown() and chart.read:GetText()=='')
        chart.scripts.OnEnter(chart)
        chart.scripts.OnUpdate()
        assert(chart.cross:IsShown())
        local t=math.floor(now/3600)*3600-1800
        local s=F.Market.priceSeries({{d=math.floor(t/3600),m=200,min=100}},{{at=t,unit=100,n=39}},now,24,3600)
        UI.drawPriceChart(w,s)
        local scan=chart.dots[#chart.dots]
        UI.hoverChart(chart,scan.x,scan.y)
        assert(chart.read:GetText():find('39 listed') and chart.read:GetText():find(F.Util.stamp(t),1,true))
        local dots,first,underMouse=chart.dots,chart.dots[1],chart.scripts.OnUpdate
        local textures=#chart.textures
        UI.drawPriceChart(w,s)
        assert(chart.dots==dots and first==dots[1] and #chart.textures==textures)
        chart.scripts.OnHide(chart)
        assert(not chart.scripts.OnUpdate and not chart.cross:IsShown() and chart.read:GetText()=='')
        chart.scripts.OnEnter(chart)
        assert(chart.scripts.OnUpdate==underMouse)
        UI.drawPriceChart(w,{empty=true})
        assert(#dots==0 and not rawget(chart,'series'))
        """
        lua = classic()
        lua.execute(check)
        clean(lua)

    def test_the_window_can_be_moved_and_answers_the_mouse(self):
        run(BASE + CHART + """
        for i=0,3 do h.hr=F.Market.ringPut(h.hr,hour-i*3,100+i*10,24) end
        UI.showHistory('c:10')
        local w,view=UI.historyFrame,UI.historyFrame.view
        local moving
        function w:StartMoving() moving=true end
        function w:StopMovingOrSizing() moving=false end
        w.scripts.OnDragStart(w)
        assert(moving)
        w.scripts.OnDragStop(w)
        assert(moving==false)
        size(view)
        view.ranges[1]:Click()
        assert(#view.drawn==4 and #view.xy==4 and view.dot:IsShown() and not view.empty:IsShown())
        local spark=view.spark
        function GetCursorPosition() return (view.xy[2].x+50)*1.5,0 end
        function spark:GetEffectiveScale() return 1.5 end
        function spark:GetLeft() return 50 end
        spark:GetScript('OnEnter')(spark)
        assert(view.chartTip:IsShown())
        assert(view.chartTipText:GetText():find(UI.slotDay(view.drawn[2].d,3600),1,true))
        assert(view.chartTipText:GetText():find(F.Util.money(view.drawn[2].v),1,true))
        assert(spark:GetScript('OnUpdate'))
        spark:GetScript('OnLeave')(spark)
        assert(not view.chartTip:IsShown() and not spark:GetScript('OnUpdate'))
        for _,b in ipairs(view.tabs) do if b.view=='buy' then b:Click() end end
        size(view); view.paintView()
        assert(view.slots and view.extreme.v==100 and view.summary:IsShown())
        function GetCursorPosition() return (479+50)*1.5,0 end
        spark:GetScript('OnEnter')(spark)
        assert(view.chartTip:IsShown())
        spark:GetScript('OnHide')(spark)
        assert(not view.chartTip:IsShown() and not spark:GetScript('OnUpdate'))
        checkErrors()
        """)

    def test_ranges_switch_observations_without_changing_the_reference(self):
        run(BASE + CHART + """
        local M=F.Market
        h.days={{d=day,min=79,s=7}}
        h.shared={from='community',at=now,m=100}
        market.siteAt=now
        for i=29,0,-1 do h.sharedDays=M.ringPut(h.sharedDays,day-i,100+i,30) end
        for i=23,0,-1 do h.siteHours=M.ringPut(h.siteHours,hour-i,100+i,24) end
        local original=h.sharedDays
        UI.showHistory('c:10',link(10))
        local w,view=UI.historyFrame,UI.historyFrame.view
        size(view)
        local reference=w.reference:GetText()
        -- The window has a choice of its own, a month at first; the pages' charts keep theirs.
        assert(UI.chartChoice.history.range=='month' and #view.drawn==30)
        local function check(i,range,n,unit)
            view.ranges[i]:Click()
            assert(UI.chartChoice.history.range==range and view.ranges[i].range==range)
            assert(view.unit==unit and #view.drawn==n and #view.xy==n,#view.drawn)
            assert(view.coverage:find(n..'/'..n,1,true),view.coverage)
            assert(w.reference:GetText()==reference and w.link==link(10))
        end
        check(3,'month',30,86400)
        check(2,'week',7,86400)
        check(1,'hours',24,3600)
        assert(UI.chartChoice.detail.range=='week' and UI.chartChoice.detail.mode=='history')
        UI.showHistory('c:20')
        assert(UI.chartChoice.history.range=='hours' and #view.drawn==0 and view.empty:IsShown())
        assert(not view.chartTip:IsShown() and not view.dot:IsShown())
        assert(h.sharedDays==original and not h.days[1].m)
        checkErrors()
        """)

    def test_imported_lows_are_daily_only_and_never_fill_missing_hours(self):
        run(PRICES + CHART_ONLY + """
        local key,M='c:10',F.Market
        UI.showHistory(key)
        local w,view=UI.historyFrame,UI.historyFrame.view
        size(view)
        view.ranges[2]:Click()
        assert(#view.drawn==7 and view.source:GetText():find('Auctionator'),view.source:GetText())
        assert(w.figures[1].label:GetText():find('Auctionator'))
        function GetCursorPosition() return view.xy[7].x,0 end
        function view.spark:GetEffectiveScale() return 1 end
        function view.spark:GetLeft() return nil end
        view.spark:GetScript('OnEnter')(view.spark)
        assert(view.chartTipText:GetText():find('Auctionator'))
        view.ranges[1]:Click()
        assert(#view.drawn==0 and view.empty:IsShown() and not history[key])
        local hour=math.floor(now/3600)
        local h={shared={from='community',at=now,m=385},siteHours=M.ringPut(nil,hour-3,328,24)}
        local market=F.Data.market(F.db,F.Engine.scope())
        history[key],market.siteAt=h,now
        UI.showHistory(key)
        assert(#view.drawn==2 and view.drawn[2].v==385 and view.drawn[2].d-view.drawn[1].d==3)
        assert(not h.days)
        checkErrors()
        """)
