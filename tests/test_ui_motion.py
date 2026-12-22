"""Native animation contracts on the simulated client. No wall-clock sleeps."""

import unittest

from test_addon import runtime
from test_buy_navigation import ORE
from test_classic_ui import classic, clean
from test_sides import RETAIL
from test_ui_lazy import OPEN


# Keep the rest of the mock unchanged, including its fallback for a client
# without AnimationGroup. Record both targets and the light's direction.
ANIMATIONS = r"""
local groups = {}
local methods = {}
function methods:GetParent() return rawget(self, "parent") end
function methods:GetFrameLevel() return 1 end
function methods:GetFrameStrata() return "MEDIUM" end
function methods:CreateAnimationGroup()
    local group = {owner=self, plays=0}
    groups[#groups + 1] = group
    function group:CreateAnimation(kind)
        local a = {target=self.owner}
        self[kind] = a
        function a:SetTarget(target) self.target=target return true end
        function a:SetDuration(duration) self.duration=duration end
        function a:SetSmoothing(smoothing) self.curve=smoothing end
        function a:SetFromAlpha(from) self.from=from end
        function a:SetToAlpha(to) self.to=to end
        function a:SetScaleFrom(x, y) self.x, self.y=x, y end
        function a:SetScaleTo(x, y) assert(x == 1 and y == 1) end
        function a:SetOrigin(origin) self.origin=origin end
        return a
    end
    function group:SetScript(event, run) self[event]=run end
    function group:Play() self.playing=true self.plays=self.plays+1 end
    function group:Stop() self.playing=false end
    return group
end
local meta = getmetatable(CreateFrame("Frame"))
local base = meta.__index
meta.__index = function(t, key) return methods[key] or base(t, key) end
local function active(target)
    for _,g in ipairs(groups) do
        if g.Alpha and g.Alpha.target == target and g.playing then return g end
    end
end
local function finish(g)
    g.playing=false
    g.OnFinished()
    assert(not g.owner:GetScript("OnUpdate"))
end
"""


class MotionTests(unittest.TestCase):
    def test_one_late_frame_does_not_cut_a_native_fade_short(self):
        runtime(False).execute(OPEN + ANIMATIONS + r"""
            fire("AUCTION_HOUSE_SHOW")
            local fade = assert(active(W.frame))
            local watch = UI.frame:GetScript("OnUpdate")
            E.frameMs = 31
            watch(UI.frame,.036)
            assert(fade.playing and E.transitioning and E.workSlice(8) == 1)
            UI.show("deals:vendor")
            assert(fade.playing and fade.Alpha.duration == .15)
            watch(UI.frame,.032)
            watch(UI.frame,.016)
            assert(fade.playing)
            finish(fade)
            assert(not E.transitioning and E.workSlice(8) == 8)
            E.frameMs = 55
            UI.show("shop")
            assert(not fade.playing and not E.transitioning)
        """)

    def test_background_reports_wait_for_motion_but_urgent_work_runs(self):
        runtime(False).execute(OPEN + ANIMATIONS + r"""
            fire("AUCTION_HOUSE_SHOW")
            local fade = assert(active(W.frame))
            local reports, houses, trades, memory = 0,0,0,0
            F.Analytics.stepDue = function() return true end
            F.Analytics.step = function() reports=reports+1 end
            F.Advisor.housesJob = {}
            F.Advisor.housesStep = function() houses=houses+1 end
            F.Trade.step = function() trades=trades+1 end
            E.update(.016)
            assert(reports==0 and houses==0 and trades==1)
            finish(fade)
            E.update(.016)
            assert(reports==1 and houses==1 and trades==2)
            F.Advisor.housesJob = nil
            UpdateAddOnMemoryUsage = function() memory=memory+1 end
            GetAddOnMemoryUsage = function() return 32000 end
            F.Log.loadAt=nil
            F.Log.sampleLoad(1000,true)
            assert(memory==0 and F.Log.lastLoad.kb==32000)
            F.Log.load()
            assert(memory==1)
        """)

    def test_hidden_market_does_no_work_and_settings_build_once(self):
        runtime(False).execute(OPEN + ANIMATIONS + r"""
            fire("AUCTION_HOUSE_SHOW")
            local calls, market = 0, F.Analytics.market
            F.Analytics.market=function(...) calls=calls+1 return market(...) end
            UI.show("analytics")
            UI.periodButtons[30]:Click()
            UI.refresh()
            assert(not UI.marketPanel and not UI.chart and calls==0)
            UI.show("stats")
            assert(UI.marketPanel and not UI.marketPanel:IsVisible() and calls==0)
            UI.setMarketPanel(true)
            UI.refresh()
            assert(calls==1 and UI.marketPanel:IsVisible())
            UI.show("analytics")
            assert(calls==1 and not UI.marketPanel:IsVisible())
            UI.show("settings:presets")
            assert(not UI.keyButtons and not UI.settingFrames.data:IsShown(), 'a page without fields waits for its visit')
            UI.show("settings:keys")
            local control, n = assert(UI.keyButtons), #widgets
            UI.show("settings:display")
            UI.show("settings:presets")
            UI.show("settings:keys")
            assert(control==UI.keyButtons and #widgets==n)
        """)

    def test_large_forecast_paints_only_the_final_total_and_discards_old_routes(self):
        runtime(False).execute(OPEN + ANIMATIONS + r"""
            local D = F.Deals
            local reads = 0
            function UI.dealSure(d, at)
                reads = reads + 1
                return .5, true
            end
            for i=1,252 do
                D.list[i]={key="c:"..i, id=i, mode="flip", strategy="median", qty=1,
                    exit=23000, cost=2600, profit=18700, risk=200, roi=7.1, kind="commodity"}
            end
            E.changed()
            fire("AUCTION_HOUSE_SHOW")
            assert(#UI.dealSorted==252 and UI.forecastJob and reads<=#UI.dealTable.rows+1,reads)
            local dealTile = UI.kpis.tiles[4]
            assert(dealTile.value:GetText()=="…")
            local prior = reads
            E.update(.016)
            assert(reads>prior and reads-prior<=16 and UI.forecastJob)
            UI.show("shop")
            assert(not UI.forecastJob)
            UI.show("analytics")
            local tile=UI.analyticsKpis.tiles[4]
            assert(UI.forecastJob and tile.value:GetText()=="…")
            local paints=F.Log.phases.paintPasses
            while UI.forecastJob do UI.forecastStep() end
            assert(F.Log.phases.paintPasses==paints)
            assert(dealTile.value:GetText()=="…" and tile.value:GetText()~="…")
            local function expected()
                return F.Util.tileMoney(math.floor(UI.dealTotals(D.list,now).expected+.5))
            end
            assert(tile.value:GetText()==expected())
            UI.show("deals:all")
            assert(not UI.forecastJob and dealTile.value:GetText()==expected())
            E.changed()
            UI.refresh()
            assert(not UI.forecastJob and dealTile.value:GetText()==expected(), 'a change elsewhere keeps recent estimates')
            D.list[1].profit=187000
            E.changed()
            UI.refresh()
            assert(UI.forecastJob and dealTile.value:GetText()=="…" and #UI.forecastJob.rows==1)
            E.changed()
            UI.forecastStep()
            assert(not UI.forecastJob and dealTile.value:GetText()==expected(), 'a scan step does not drop the estimate')
            E.changed()
            UI.refresh()
            fire("AUCTION_HOUSE_CLOSED")
            assert(not UI.forecastJob and not E.transitioning)
            assert(not F.db.errors or #F.db.errors == 0)
        """)


    def test_fast_navigation_on_both_clients_reuses_the_same_groups(self):
        for client, setup in (("Forever", ""), ("Retail", RETAIL)):
            with self.subTest(client=client):
                runtime(False).execute(setup + OPEN + ANIMATIONS + r"""
                    fire("AUCTION_HOUSE_SHOW")
                    local fade = assert(active(W.frame))
                    local count = #groups
                    local function visit(id)
                        if id == UI.currentRoute then return end
                        UI.show(id)
                        assert(fade.playing and fade.Alpha.target:IsVisible(),id)
                        assert(fade.Alpha.target~=UI.right and fade.Alpha.target~=UI.frame,id)
                        assert(#groups==count and UI.currentRoute==id,id)
                    end
                    for _,group in ipairs(UI.GROUPS) do
                        for _,page in ipairs(group.pages) do
                            visit(page[1])
                            for _,kid in ipairs(page.kids or {}) do visit(kid[1]) end
                        end
                    end
                    F.Trade.lastPost={ids={},auctions=1,at=E.clock()}
                    UI.frame:GetScript("OnUpdate")(UI.frame,.016)
                    assert(not fade.playing and not UI.frame:GetScript("OnUpdate"))
                    UI.common.transition(UI.frame,"open")
                    assert(not fade.playing and not W.motion.input:IsShown())
                    assert(not F.db.errors or #F.db.errors == 0)
                """)

    def test_only_the_new_contents_and_selected_edge_animate(self):
        for look in ("modern", "warcraft"):
            with self.subTest(look=look):
                runtime(False).execute(OPEN + ANIMATIONS + r"""
                    F.db.settings.look = ...
                    fire("AUCTION_HOUSE_SHOW")
                    local fade = assert(active(W.frame))
                    local light = groups[#groups]
                    assert(light.Scale and light.playing and light.owner:IsVisible())
                    assert(light.Scale.duration == fade.Alpha.duration)
                    assert(fade.Alpha.from < 0.6 and fade.Alpha.to == 1)
                    finish(fade)
                    assert(not light.playing and not light.owner:IsVisible())
                    UI.show("shop")
                    assert(active(UI.pages.shop.ffFilterList)==fade and light.Scale.y<1 and light.Scale.x==1)
                    local section = fade.Alpha.duration
                    UI.show("shop:hidden")
                    assert(active(UI.shopTable.frame:GetParent())==fade and fade.Alpha.duration<section)
                    assert(light.Scale.x<1 and light.Scale.y==1 and light.Scale.origin=="LEFT")
                    UI.show("shop")
                    assert(light.Scale.origin=="RIGHT")
                    UI.show("journal:all")
                    UI.show("journal:vendor")
                    assert(active(UI.journalList)==fade and light.Scale.origin=="LEFT")
                    local n, starts, count = #groups, fade.plays, #widgets
                    local badge = UI.menuKids["journal:vendor"].ffBadge.text
                    local writes, original = 0, badge.SetText
                    function badge:SetText(value)
                        writes = writes + 1
                        original(self,value)
                    end
                    UI.refresh()
                    UI.show("journal:vendor")
                    assert(fade.plays==starts and writes==0)
                    for i=1,20 do
                        UI.show("shop:hidden")
                        UI.show("shop")
                        finish(fade)
                        assert(not W.motion.input:IsShown())
                    end
                    assert(#groups==n and #widgets==count)
                    assert(not F.db.errors or #F.db.errors == 0)
                """, look)

    def test_chart_controls_target_the_plot_and_keep_the_same_selection_still(self):
        runtime(False).execute(OPEN + ANIMATIONS + r"""
            fire("AUCTION_HOUSE_SHOW")
            local f = assert(active(W.frame))
            local chart = UI.dealInsight
            chart.tabs[2]:Click()
            assert(active(chart.spark)==f and groups[#groups].Scale.origin=="LEFT")
            chart.tabs[1]:Click()
            assert(active(chart.spark)==f and groups[#groups].Scale.origin=="RIGHT")
            chart.ranges[3]:Click()
            assert(active(chart.spark)==f)
            finish(f)
            chart.ranges[3]:Click()
            assert(not f.playing)
            UI.show("analytics")
            UI.periodButtons[30]:Click()
            local o=UI.overview
            assert(active(o.plot)==f)
            o.realized:Click()
            local bars=o.zero:GetParent()
            assert(active(bars)==f and bars~=o.strategyCard)
            o.projections:Click()
            assert(active(bars)==f and groups[#groups].Scale.origin=="RIGHT")
            assert(not F.db.errors or #F.db.errors == 0)
        """)

    def test_buy_list_and_details_animate_only_on_navigation(self):
        runtime(False).execute(OPEN + ANIMATIONS + 'fire("AUCTION_HOUSE_SHOW")\n' + ORE + r"""
            openRow("Copper Ore")
            local detail = W.motion.target
            assert(active(detail) and detail:IsVisible() and rows:IsVisible())
            local starts = W.motion.group.plays
            answer()
            assert(W.motion.group.plays == starts, 'the reply does not play it again')
            local cross
            for _, w in ipairs(widgets) do
                if rawget(w, 'ffCross') and w:IsVisible() and w.parent.parent == detail then cross = w end
            end
            assert(cross):Click()
            assert(not detail:IsVisible() and rows:IsVisible())
            assert(not F.db.errors or #F.db.errors == 0)
        """)

    def test_header_simple_history_and_merchant_share_one_active_observer(self):
        runtime(False).execute(OPEN + ANIMATIONS + r"""
            fire("AUCTION_HOUSE_SHOW")
            local expert = assert(active(W.frame))
            local select, paints = W.tabs.codex.select, 0
            function W.tabs.codex:select(on)
                paints = paints + 1
                select(self,on)
            end
            fire("AUCTION_HOUSE_CLOSED")
            fire("AUCTION_HOUSE_SHOW")
            assert(paints==0 and active(UI.pages.deals.ffFilterList)==expert)
            W.show("buy")
            assert(paints==1)
            local buy = W.motion.target
            local tabs = assert(active(buy))
            assert(buy~=W.body and buy:IsVisible())
            assert(groups[#groups].Scale.origin=="RIGHT")
            assert(not expert.playing and not UI.frame:GetScript("OnUpdate"))
            W.show("sell")
            assert(not buy:IsVisible() and active(W.motion.target)==tabs and W.motion.target~=W.body)
            assert(groups[#groups].Scale.origin=="LEFT")
            W.show("mine")
            assert(not buy:IsVisible() and active(W.motion.target)==tabs and W.motion.target~=W.body)
            W.show("codex")
            assert(active(UI.pages.deals.ffFilterList)==expert and not tabs.playing)
            UI.setMode("simple")
            local simple = assert(active(UI.simple))
            UI.simple.tabs.sell:Click()
            assert(simple.playing and simple.Alpha.target==UI.simple.list and simple.plays==2)
            assert(UI.simple.scan:GetParent()==UI.simple)
            UI.simple.tabs.sell:Click()
            assert(not simple.playing and simple.plays==2)
            UI.showHistory("c:71")
            local history = assert(active(UI.historyFrame))
            UI.historyFrame.view.ranges[2]:Click()
            assert(active(UI.historyFrame.view.spark)==history)
            assert(groups[#groups].Scale.origin=="RIGHT")
            fire("AUCTION_HOUSE_CLOSED")
            MerchantFrame:Show()
            fire("MERCHANT_SHOW")
            local m = UI.merchantWin
            local merchant = assert(active(m.frame))
            assert(not active(MerchantFrame))
            UI.merchantPage("buyback")
            assert(active(m.pages.buyback)==merchant)
            UI.merchant(true)
            assert(merchant.plays==2)
            UI.merchantPage("goods")
            assert(active(m.pages.goods)==merchant and groups[#groups].Scale.origin=="RIGHT")
            E.input()
            assert(not merchant.playing and not m.frame:GetScript("OnUpdate"))
            assert(not F.db.errors or #F.db.errors == 0)
        """)

    def test_native_fallbacks_reduced_motion_and_early_hide(self):
        runtime(False).execute(OPEN + ANIMATIONS + r"""
            F.db.settings.reduceMotion=true
            fire("AUCTION_HOUSE_SHOW")
            UI.show("shop")
            UI.showHistory("c:71")
            UI.setMode("simple")
            UI.simple.tabs.sell:Click()
            UI.setMode("expert")
            assert(not W.motion)
            F.db.settings.reduceMotion=false
            UI.show("shop:hidden")
            local fade = assert(active(UI.shopTable.frame:GetParent()))
            local observer = W.motion.input
            observer:GetScript("OnHide")(observer)
            assert(not W.motion.active and not UI.frame:GetScript("OnUpdate"))
            fade.Alpha.SetTarget=function(self,target)
                if target ~= UI.frame then return false end
                self.target=target
                return true
            end
            UI.common.transition(UI.frame, "open", W.frame)
            assert(active(UI.frame)==fade)
            F.db.settings.reduceMotion=true
            UI.frame:GetScript("OnUpdate")(UI.frame,.016)
            assert(not fade.playing and not observer:IsShown())
            F.db.settings.reduceMotion=false
            local update=function() end
            UI.frame:SetScript("OnUpdate",update)
            UI.show("shop")
            assert(not fade.playing and UI.frame:GetScript("OnUpdate")==update)
        """)

    def test_settings_and_profession_views_animate_the_visible_pane(self):
        runtime(False).execute(OPEN + ANIMATIONS + r"""
            fire("AUCTION_HOUSE_SHOW")
            UI.show("settings:"..UI.SETTING_PAGES[#UI.SETTING_PAGES])
            local f=assert(active(UI.settingFrames[UI.settingsTab]))
            for _,id in ipairs(UI.SETTING_PAGES) do
                UI.show("settings:"..id)
                assert(active(UI.settingFrames[id])==f and f.Alpha.target:IsVisible(),id)
                finish(f)
            end
            UI.show("crafting")
            assert(active(UI.pages.crafting)==f)
            UI.show("levelling")
            assert(active(UI.pages.levelling)==f)
            local state=UI.levelling
            state.line=129
            UI.levelFrom:SetText("1")
            UI.levelTo:SetText("30")
            UI.levelPlan:Click()
            UI.levelView:Click()
            assert(active(state.buyFrame)==f and state.buyFrame:IsVisible())
            UI.levelView:Click()
            assert(active(state.routeFrame)==f and state.routeFrame:IsVisible())
            assert(not F.db.errors or #F.db.errors == 0)
        """)

    def test_first_visit_and_classic(self):
        runtime(False).execute(OPEN + ANIMATIONS + r"""
            F.db.introSeen=nil
            fire("AUCTION_HOUSE_SHOW")
            local w=UI.welcomeFrame
            local intro=assert(active(w))
            w.go(2)
            assert(active(w.pages[2])==intro)
            w.go(2)
            assert(intro.plays==2)
        """)
        lua = classic()
        lua.execute(ANIMATIONS + r"""
            F.Engine.frameMs=16
            UI.show("shop")
            local f=assert(active(UI.pages.shop))
            local duration=f.Alpha.duration
            local light=groups[#groups]
            assert(light.playing and light.Scale.y<1)
            UI.show("mybids")
            assert(active(UI.pages.mybids)==f and f.Alpha.duration<duration)
            assert(light.playing and light.Scale.x<1)
            F.Engine.input()
            assert(not f.playing and not light.playing)
            UI.show("deals:all")
            assert(active(UI.pages.deals)==f and f.Alpha.duration==duration)
            finish(f)
            UI.show("sell:hidden")
            assert(UI.menuId=="sell:hidden")
            local starts=f.plays
            UI.layoutMenu(UI.menuGroup,UI.menuId)
            UI.refresh()
            assert(f.plays==starts)
            UI.setMode("simple")
            local simple=assert(active(UI.simple))
            UI.simple.tabs.sell:Click()
            assert(active(UI.simple.list)==simple)
            UI.simple.tabs.buy:Click()
            assert(groups[#groups].Scale.origin=="RIGHT")
            UI.showHistory("c:71")
            local chart=assert(active(UI.historyFrame))
            UI.historyFrame.ranges.week:Click()
            assert(active(UI.historyFrame.chart)==chart)
        """)
        clean(lua)
