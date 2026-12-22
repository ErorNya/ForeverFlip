"""Every button takes the mouse: a hover text on a button once turned its clicks off in the game, where
Buy, Check price and Post then did nothing. The mock's Click() calls the script whatever the mouse may
do, so these tests record what the addon tells the client about the mouse."""
import unittest

from test_addon import EXISTING, HERE, SETUP, lupa, load_lua, toc_files

RECORD = """
do
    local create = CreateFrame
    function CreateFrame(kind, ...)
        local f = create(kind, ...)
        rawset(f, 'IsObjectType', function(self, name)
            return self.kind == name or name == 'Frame' or name == 'Button' and self.kind == 'CheckButton'
        end)
        rawset(f, 'SetMouseClickEnabled', function(self, on) rawset(self, 'deaf', not on) end)
        rawset(f, 'EnableMouse', function(self, on) rawset(self, 'deaf', not on) end)
        rawset(f, 'EnableMouseMotion', function(self, on) end)
        local texture = f.CreateTexture
        rawset(f, 'CreateTexture', function(self, name, layer, ...)
            local t = texture(self, name, layer, ...)
            rawset(t, 'layer', layer)
            rawset(t, 'SetColorTexture', function(self, r, g, b, a) rawset(self, 'solid', a or 1) end)
            rawset(t, 'SetBlendMode', function(self, mode) rawset(self, 'blend', mode) end)
            return t
        end)
        return f
    end
    function deafButtons()
        local list = {}
        for _, w in ipairs(widgets) do
            if (w.kind == 'Button' or w.kind == 'CheckButton') and rawget(w, 'deaf') and w.scripts.OnClick then
                list[#list + 1] = tostring(w:GetText() or w.kind)
            end
        end
        return table.concat(list, ', ')
    end
    -- The client draws the HIGHLIGHT layer over a button's text and icons while the pointer is on it.
    -- A solid colour there leaves an empty box, unless it is added to what is under it.
    function coveringHovers()
        local n = 0
        for _, w in ipairs(widgets) do
            if rawget(w, 'layer') == 'HIGHLIGHT' and (rawget(w, 'solid') or 0) > 0.5 and rawget(w, 'blend') ~= 'ADD' then
                n = n + 1
            end
        end
        return n
    end
end
"""


def recorded(settings=""):
    lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    load_lua(lua, HERE / "mock.lua")
    lua.execute(RECORD)
    for path in toc_files():
        load_lua(lua, path)
    lua.execute("ForeverFlipData = {settings = {%s}}" % settings)
    lua.execute("fire('ADDON_LOADED','ForeverFlip')")
    lua.execute("local ask=ForeverFlip.UI.confirmFrame if ask then ask:Hide() end")
    lua.execute(EXISTING)
    lua.execute("local s=ForeverFlip.db.settings;s.sniper=false;s.mode='expert'")
    lua.execute("ForeverFlip.db.introSeen=true ForeverFlip.db.seenVersion=ForeverFlip.version")
    lua.execute("fire('AUCTION_HOUSE_SHOW');ForeverFlip.UI.frame:Show()")
    lua.execute(SETUP)
    return lua


class ButtonClickTests(unittest.TestCase):
    def test_no_page_has_a_button_the_mouse_cannot_press(self):
        lua = recorded()
        lua.execute("""
        local UI = ForeverFlip.UI
        for _, group in ipairs(UI.GROUPS) do
            for _, page in ipairs(group.pages) do UI.show(page[1]) UI.refresh() end
        end
        for _, page in ipairs({ 'buy', 'sell', 'mine', 'codex' }) do UI.win.show(page) UI.refresh() end
        assert(UI.buyButton and UI.checkButton and UI.postButton and UI.shopBuy and UI.bidButton)
        assert(deafButtons() == '', deafButtons())
        UI.setMode('simple')
        UI.refresh()
        assert(deafButtons() == '', deafButtons())
        assert(coveringHovers() == 0, coveringHovers() .. ' hovers cover what they are on')
        """)

    def test_no_window_has_a_button_the_mouse_cannot_press(self):
        lua = recorded()
        lua.execute("""
        local UI = ForeverFlip.UI
        UI.showWelcome()
        for i = 1, 5 do UI.welcomeFrame.go(i) end
        if UI.showLauncher then UI.showLauncher() end
        UI.showDealNotice('Bismuth', 1500, 'c:10')
        UI.showGuide()
        UI.confirmReset()
        UI.showHistory('c:10')
        assert(deafButtons() == '', deafButtons())
        assert(coveringHovers() == 0, coveringHovers() .. ' hovers cover what they are on')
        """)


if __name__ == "__main__":
    unittest.main()
