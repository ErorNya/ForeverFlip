import unittest

from test_addon import SETUP, run, runtime
from test_window import HOUSE


OPEN = HOUSE + r'''
    local UI, E, W = F.UI, F.Engine, F.UI.win
    F.db.settings.dev = true
    E.update(.96)
    E.frameMs, E.lastUpdateMs = 16, 1
'''

FADE = OPEN + r'''
    local plays, stops, builds, opacity = 0, 0, 0, 1
    local alpha = {
        SetFromAlpha=function(self, value) assert(value == .82) end,
        SetToAlpha=function(self, value) assert(value == 1) end,
        SetDuration=function(self, value) self.duration=value end,
        SetSmoothing=function(self, value) assert(value == "OUT") end,
    }
    local group = {
        CreateAnimation=function(_, name) assert(name == "Alpha") return alpha end,
        Play=function(self)
            plays = plays + 1
            opacity = .82
            self.painted = F.Log.phases.paintPasses
            if self.fail then error("animation unavailable") end
        end,
        Stop=function() stops = stops + 1 end,
        SetScript=function(self, key, fn) self[key]=fn end,
    }
    local create = CreateFrame
    function CreateFrame(kind, name, ...)
        local frame = create(kind, name, ...)
        if name == "ForeverFlipFrame" then
            function frame:CreateAnimationGroup() builds=builds+1 return group end
            function frame:SetAlpha(value) opacity=value end
        end
        return frame
    end
    local function stopped()
        return opacity == 1 and not W.motion.active and not UI.frame:GetScript("OnUpdate")
               and not W.motion.input:IsShown()
    end
'''


class LazyPageTests(unittest.TestCase):
    def test_only_the_saved_page_builds_on_open_and_a_warm_open_adds_no_widgets(self):
        for route in ('deals:all', 'shop', 'settings:display', 'journal:all', 'crafting', 'advisor:houses'):
            with self.subTest(route=route):
                runtime(False).execute(OPEN + r'''
                    local route = ...
                    F.db.ui = {section=route}
                    fire("AUCTION_HOUSE_SHOW")
                    local p = F.Log.phases
                    assert(UI.currentRoute == route and UI.pageBuildCount == 1)
                    assert(p.attachPasses == 1 and p.layoutPasses == 1 and p.paintPasses == 1)
                    assert(p.pageBuilds == 1 and p.navigation == 1)
                    local n = #widgets
                    fire("AUCTION_HOUSE_CLOSED")
                    fire("AUCTION_HOUSE_SHOW")
                    assert(#widgets == n and UI.pageBuildCount == 1)
                    assert(p.attachPasses == 2 and p.layoutPasses == 1 and p.paintPasses == 2)
                    assert(p.pageBuilds == 1 and p.navigation == 1)
                ''', route)

    def test_every_route_builds_and_paints_once_including_journal_badges(self):
        runtime(False).execute(OPEN + r'''
            fire("AUCTION_HOUSE_SHOW")
            local routes = {"crafting", "levelling", "bids", "settings:general", "transfer", "shop",
                            "mybids", "sell", "auctions", "undercuts", "stats", "analytics", "journal", "advisor"}
            local p = F.Log.phases
            for i, id in ipairs(routes) do
                UI.show(id)
                assert(UI.pages[id:match("^%a+")].ffPageReady == true)
                assert(p.pageBuilds == i+1 and p.layoutPasses == i+1 and p.paintPasses == i+1, id)
            end
            assert(UI.pageBuildCount == 15)
            UI.show("journal:flip")
            assert(p.pageBuilds == 15 and p.layoutPasses == 16 and p.paintPasses == 16)
        ''')

    def test_same_frame_clicks_commit_only_the_last_target(self):
        runtime(False).execute(OPEN + r'''
            fire("AUCTION_HOUSE_SHOW")
            local timers, p = {}, F.Log.phases
            C_Timer = {After=function(delay, fn) if delay == 0 then timers[#timers+1]=fn end end}
            local kids = UI.menuKids
            kids.crafting:Click()
            kids.levelling:Click()
            kids.bids:Click()
            assert(#timers == 1 and UI.currentRoute == "deals:all")
            timers[1]()
            assert(UI.currentRoute == "bids" and UI.navigationRevision == 2)
            assert(p.pageBuilds == 2 and p.layoutPasses == 2 and p.paintPasses == 2)
            assert(not UI.pages.crafting.ffPageReady and not UI.pages.levelling.ffPageReady)

            local function pending()
                kids.crafting:Click()
                assert(UI.pendingMenu)
                return timers[#timers]
            end
            local stale = pending()
            UI.show("deals:all")
            stale()
            assert(UI.currentRoute == "deals:all")
            stale = pending()
            E.input()
            stale()
            assert(UI.currentRoute == "deals:all")
            stale = pending()
            F.Trade.op = {state="quote"}
            stale()
            assert(F.Trade.op.state == "quote" and UI.currentRoute == "deals:all")
            F.Trade.op = nil
            stale = pending()
            W.show("buy")
            stale()
            assert(W.view == "buy" and UI.currentRoute == "deals:all")
            W.show("codex")
            stale = pending()
            fire("AUCTION_HOUSE_CLOSED")
            stale()
            assert(not UI.pages.crafting.ffPageReady and not UI.pendingMenu)
        ''')

    def test_hover_prepares_one_page_only_while_idle_without_a_navigation(self):
        runtime(False).execute(OPEN + r'''
            fire("AUCTION_HOUSE_SHOW")
            local timers = {}
            C_Timer = {After=function(delay, fn) if delay == .25 then timers[#timers+1]=fn end end}
            local row = UI.menuKids.crafting
            local function hover()
                row:GetScript("OnEnter")(row)
                return timers[#timers]
            end
            local stale = hover()
            row:GetScript("OnLeave")(row)
            local current = hover()
            stale()
            assert(not UI.pages.crafting.ffPageReady and stale ~= current)
            E.frameMs = 35
            current()
            E.frameMs = 16
            F.Deals.search = {source="manual"}
            hover()()
            F.Deals.search = nil
            F.Sniper.query = {answered=false}
            hover()()
            F.Sniper.query = nil
            assert(not UI.pages.crafting.ffPageReady)
            hover()()
            assert(UI.pageBuildCount == 2 and UI.pages.crafting.ffPageReady)
            assert(not UI.pages.crafting:IsShown() and UI.currentRoute == "deals:all")
            assert(F.Log.phases.paintPasses == 1 and F.Log.phases.layoutPasses == 1)
            row = UI.menuKids.levelling
            stale = hover()
            fire("AUCTION_HOUSE_CLOSED")
            stale()
            assert(not UI.pages.levelling.ffPageReady)
        ''')

    def test_navigation_only_releases_our_edit_box(self):
        runtime(False).execute(OPEN + r'''
            fire("AUCTION_HOUSE_SHOW")
            local released, holder = 0, UI.frame
            local edit = {
                GetParent=function() return holder end,
                ClearFocus=function() released = released+1 end,
            }
            GetCurrentKeyBoardFocus = function() return edit end
            UI.show("deals:all")
            assert(released == 0)
            UI.show("deals:vendor")
            assert(released == 1)
            holder = UIParent
            UI.show("deals:all")
            holder = {IsForbidden=function() return true end, GetParent=function() error("foreign box") end}
            UI.show("shop")
            assert(released == 1)
            holder = UI.frame
            W.show("buy")
            assert(released == 2)
        ''')

    def test_page_controls_are_built_on_first_route_use(self):
        run(SETUP + r'''
        local UI = ForeverFlip.UI
        -- Recreate the expert shell as the auction-house attach path does before its first route.
        UI.frame = nil
        UI.pages = nil
        UI.create(true)
        assert(UI.pageBuildCount == 0, 'deferred creation builds no page controls')
        assert(not UI.pages.deals.ffPageReady and not UI.pages.settings.ffPageReady)
        UI.show('deals:all')
        assert(UI.pageBuildCount == 1 and UI.pages.deals.ffPageReady, 'the selected page is ready')
        assert(not UI.pages.settings.ffPageReady, 'unselected settings controls stay deferred')
        UI.show('settings:general')
        assert(UI.pageBuildCount == 2 and UI.pages.settings.ffPageReady, 'navigation builds its target')
        UI.show('settings:keys')
        assert(UI.pageBuildCount == 2, 'switching within a page does not rebuild controls')
        ''')

    def test_route_change_notifies_the_window_once_per_target(self):
        run(SETUP + r'''
        local UI = ForeverFlip.UI
        local routes = 0
        UI.win.pageChanged = function(id)
            routes = routes + 1
            UI.testRoute = id
        end
        UI.show('deals:all')
        local first = routes
        UI.show('deals:all')
        assert(routes == first, 'same route does not restart navigation')
        UI.show('settings:general')
        assert(routes == first + 1 and UI.testRoute == 'settings')
        ''')

    def test_one_motion_group_for_open_navigation_and_reopen_after_paint(self):
        runtime(False).execute(FADE + r'''
            fire("AUCTION_HOUSE_SHOW")
            assert(plays == 1 and group.painted == 1 and alpha.duration == .20 and W.motion.active)
            local nativeAlpha = house.alpha
            UI.frame:GetScript("OnUpdate")(UI.frame, .016)
            assert(F.Log.phases.animationFrames == 1)
            group.OnFinished()
            assert(stopped() and stops == 0)
            UI.show("deals:vendor")
            assert(plays == 2 and group.painted == 2 and alpha.duration == .15)
            assert(house.alpha == nativeAlpha)
            fire("AUCTION_HOUSE_CLOSED")
            assert(stopped())
            fire("AUCTION_HOUSE_SHOW")
            assert(plays == 3 and group.painted == 3 and alpha.duration == .20)
            fire("AUCTION_HOUSE_CLOSED")
            F.db.settings.openPage = "shop"
            fire("AUCTION_HOUSE_SHOW")
            assert(plays == 4 and group.painted == 4 and alpha.duration == .20)
            assert(F.Log.phases.animationStarts == 4 and builds == 1 and F.Log.phases.animationGroups == 1)
        ''')

    def test_motion_stops_on_input_trade_combat_slow_frames_and_errors(self):
        runtime(False).execute(FADE + r'''
            fire("AUCTION_HOUSE_SHOW")
            local input = W.motion.input
            for _,script in ipairs({"OnKeyDown", "OnGamePadButtonDown", "OnEvent"}) do
                input:GetScript(script)(input, "GLOBAL_MOUSE_DOWN")
                assert(stopped())
                W.pageChanged()
            end
            E.input()
            assert(stopped())
            W.pageChanged()
            UI.frame:GetScript("OnUpdate")(UI.frame, .05)
            assert(W.motion.active)
            UI.frame:GetScript("OnUpdate")(UI.frame, .05)
            assert(stopped())
            W.pageChanged()
            for i=1,20 do
                local update = UI.frame:GetScript("OnUpdate")
                if update then update(UI.frame, .016) end
            end
            assert(stopped(), "a lost completion event must not leave the watcher running")
            local before = plays
            E.frameMs = 50
            W.pageChanged()
            E.frameMs = 16
            InCombatLockdown = function() return true end
            W.pageChanged()
            InCombatLockdown = nil
            F.Trade.op = {state="awaiting"}
            W.pageChanged()
            F.Trade.op = nil
            assert(plays == before and stopped())
            W.pageChanged()
            W.show("buy")
            assert(stopped())
            W.show("codex")
            group.fail = true
            UI.show("shop")
            assert(stopped() and UI.currentRoute == "shop")
            before = plays
            UI.show("bids")
            assert(plays == before and builds == 1 and stopped())
        ''')

    def test_build_error_keeps_the_current_page_and_unsupported_motion_is_not_retried(self):
        runtime(False).execute(FADE + r'''
            fire("AUCTION_HOUSE_SHOW")
            local build = UI.pageBuilders.shop
            UI.pageBuilders.shop = function() error("bad layout") end
            assert(not pcall(UI.show, "shop"))
            assert(UI.currentRoute == "deals:all" and UI.pages.deals:IsVisible() and stopped())
            assert(not UI.pages.shop.ffPageReady and UI.pageBuildCount == 1)
            UI.pageBuilders.shop = build
            UI.show("shop")
            assert(UI.pages.shop:IsVisible() and UI.pageBuildCount == 2)
            W.stopTransition()
            W.motion = nil
            local attempts = 0
            UI.frame.CreateAnimationGroup = function()
                attempts = attempts + 1
                error("unsupported")
            end
            UI.show("bids")
            UI.show("shop")
            assert(attempts == 1 and opacity == 1 and UI.currentRoute == "shop")
        ''')

    def test_real_reduce_motion_checkbox_and_client_preference(self):
        runtime(False).execute(FADE + r'''
            fire("AUCTION_HOUSE_SHOW")
            UI.show("settings:display")
            local box = UI.reduceMotionBox
            assert(box:IsVisible() and W.motion.active and not F.Compat.reducedMotion())
            box:SetChecked(true)
            box:Click()
            assert(stopped() and F.Compat.reducedMotion())
            local before = plays
            fire("AUCTION_HOUSE_CLOSED")
            fire("AUCTION_HOUSE_SHOW")
            assert(plays == before and not F.Log.phases.animationFrames)
            box:SetChecked(false)
            box:Click()
            assert(not F.Compat.reducedMotion())
            C_CVar = {GetCVarBool=function(name) assert(name == "reduceMotion") return true end}
            UI.show("shop")
            assert(plays == before and stopped())
            C_CVar.GetCVarBool = function() error("unknown CVar") end
            UI.show("bids")
            assert(plays == before + 1 and W.motion.active)
        ''')

