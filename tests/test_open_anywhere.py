"""The minimap button, the add-on compartment entry and /ff show open the window away from the auction
house, on the statistics. What needs the auction house stays off until it opens."""

import unittest

from test_addon import EXISTING, HERE, load_lua, lupa, toc_files

HELPERS = """
F, UI = ForeverFlip, ForeverFlip.UI
W = UI.win
UISpecialFrames = {}
function click(mouse) ForeverFlip_OnCompartmentClick('ForeverFlip', mouse or 'LeftButton') end
function enter()
    AuctionHouseFrame = AuctionHouseFrame or house
    AuctionHouseFrame:Show()
    fire('AUCTION_HOUSE_SHOW')
end
function leave() AuctionHouseFrame:Hide() fire('AUCTION_HOUSE_CLOSED') end
function shown() return W.frame ~= nil and W.frame:IsShown() and true or false end
"""


def away(settings="", intro=True, loaded=False):
    """The addon after a login, before any visit. `loaded`: the game has built its auction house."""
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    load_lua(lua, HERE / "mock.lua")
    for path in toc_files():
        load_lua(lua, path)
    lua.execute("ForeverFlipData = {settings = {%s}}" % settings)
    lua.execute("AuctionHouseFrame:Hide()")
    if not loaded:
        lua.execute("house, AuctionHouseFrame, houseLoads = AuctionHouseFrame, nil, true")
    lua.execute("fire('ADDON_LOADED','ForeverFlip')")
    lua.execute("local ask=ForeverFlip.UI.confirmFrame if ask then ask:Hide() end")
    lua.execute(EXISTING)
    lua.execute("local s=ForeverFlip.db.settings;s.sniper=false;s.mode='expert';s.openSimple=false")
    if intro:
        lua.execute("ForeverFlip.db.introSeen=true ForeverFlip.db.seenVersion=ForeverFlip.version")
    lua.execute(HELPERS)
    return lua


class OpenAnywhereTests(unittest.TestCase):
    def test_a_click_opens_the_statistics_and_another_closes_them(self):
        for loaded in (False, True):
            with self.subTest(loaded=loaded):
                away(loaded=loaded).execute("""
                click()
                assert(shown() and UI.frame:IsVisible() and UI.section == 'analytics', tostring(UI.section))
                assert(not F.AH.isOpen())
                click()
                assert(not shown())
                click()
                assert(shown())
                """)

    def test_the_command_opens_it_too(self):
        away().execute("""
        SlashCmdList.FOREVERFLIP('show')
        assert(shown() and UI.section == 'analytics')
        SlashCmdList.FOREVERFLIP('show')
        assert(not shown())
        """)

    def test_a_right_click_still_opens_the_launcher(self):
        away().execute("""
        click('RightButton')
        assert(UI.launcher:IsShown() and not shown())
        """)

    def test_only_what_works_there_is_in_the_header(self):
        away().execute("""
        click()
        for _, key in ipairs({ 'buy', 'sell', 'mine' }) do assert(not W.tabs[key]:IsShown(), key) end
        assert(W.tabs.codex:IsShown() and not W.mode:IsShown() and not W.more:IsShown())
        enter()
        for _, key in ipairs({ 'buy', 'sell', 'mine', 'codex' }) do assert(W.tabs[key]:IsShown(), key) end
        assert(W.mode:IsShown())
        leave()
        assert(not shown())
        click()
        assert(shown() and not W.tabs.buy:IsShown() and not W.mode:IsShown())
        """)

    def test_close_and_escape_close_it(self):
        away().execute("""
        local function escape()
            local closed = false
            for _, name in ipairs(UISpecialFrames) do
                local f = _G[name]
                if f and f:IsShown() then f:Hide() f.scripts.OnHide(f) closed = true end
            end
            return closed
        end
        click()
        W.close:Click()
        assert(not shown())
        click()
        assert(escape() and not shown(), 'Escape')
        assert(not escape(), 'and then it is free for the game menu')
        click()
        assert(shown())
        enter()
        assert(shown() and not escape() and shown(), 'at the auction house the game closes its own frame')
        """)

    def test_the_auction_house_opens_where_the_last_visit_ended(self):
        away().execute("""
        enter()
        UI.show('deals:vendor')
        leave()
        click()
        assert(UI.section == 'analytics')
        UI.show('stats')
        assert(F.db.ui.section == 'deals:vendor', 'the page of the visit is kept')
        W.close:Click()
        click()
        assert(UI.section == 'stats', 'and so is the page read away from it')
        enter()
        assert(shown() and UI.section == 'deals' and UI.filter == 'vendor', tostring(UI.section))
        """)

    def test_the_game_frame_is_left_alone_away_from_the_house(self):
        away(loaded=True).execute("""
        enter() leave()
        local touched = 0
        for _, name in ipairs({ 'SetPoint', 'SetAlpha', 'SetScale', 'ClearAllPoints', 'SetFrameStrata' }) do
            local old = AuctionHouseFrame[name]
            AuctionHouseFrame[name] = function(...) touched = touched + 1 return old(...) end
        end
        click()
        UI.show('journal') run(1)
        W.close:Click()
        assert(touched == 0, touched)
        """)

    def test_simple_mode_opens_the_same_window(self):
        away().execute("""
        F.db.settings.mode, F.db.settings.openSimple = 'simple', true
        click()
        assert(shown() and UI.section == 'analytics' and not (UI.simple and UI.simple:IsShown()))
        assert(F.db.settings.mode == 'simple', 'the mode is the player\\'s')
        enter()
        assert(UI.simple:IsShown() and W.view == 'buy')
        """)

    def test_before_the_setup_it_is_the_launcher(self):
        away(intro=False).execute("""
        click()
        assert(not shown() and UI.launcher:IsShown())
        """)

    def test_every_page_opens_before_the_game_has_loaded_its_auction_house(self):
        # Its templates (Blizzard_AuctionHouseUI) come with the first visit.
        away().execute("""
        click()
        for _, group in ipairs(UI.GROUPS) do
            for _, page in ipairs(group.pages) do UI.show(page[1]) UI.refresh() run(0.2) end
        end
        enter()
        for _, page in ipairs({ 'buy', 'sell', 'mine', 'codex' }) do W.show(page) UI.refresh() end
        """)

    def test_no_page_asks_the_auction_house_for_anything(self):
        lua = away()
        lua.execute("""
        enter() leave()
        click()
        run(2)
        calls = {}
        local skip = { [W.close] = true }
        local pressed = 0
        local function press()
            local list = {}
            for _, w in ipairs(widgets) do
                rawset(w, 'GetEffectiveScale', function() return 1 end)
                if w.kind == 'Button' and not skip[w] and w.scripts.OnClick and w:IsVisible() and w:IsEnabled() then
                    list[#list + 1] = w
                end
            end
            for _, w in ipairs(list) do
                if not skip[w] and w:IsVisible() and w:IsEnabled() then
                    skip[w] = true
                    pressed = pressed + 1
                    w:Click()
                    run(0.1)
                end
            end
        end
        for _, group in ipairs(UI.GROUPS) do
            for _, page in ipairs(group.pages) do
                if not shown() then click() end
                UI.show(page[1]) run(0.2)
                press()
            end
        end
        run(5)
        assert(pressed > 50, pressed)
        local names = {}
        for _, c in ipairs(calls) do names[#names + 1] = tostring(c[1]) end
        assert(#calls == 0, table.concat(names, ' '))
        """)


if __name__ == "__main__":
    unittest.main()
