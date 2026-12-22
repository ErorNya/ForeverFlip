"""The drawn details of the window: text and lines on whole pixels, the wordmark and the state inks."""

import unittest

from test_addon import run


class HeaderGlyphTests(unittest.TestCase):
    def test_fractional_fonts_use_whole_pixels_and_independent_parents(self):
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            local T = UI.theme
            local ratio = 1296/1180
            GetPhysicalScreenSize = function() return 1920, 1080 end
            UIParent.GetHeight = function() return 1080 end
            UIParent.GetEffectiveScale = function() return 1 end
            UI.frame.GetEffectiveScale = function() return ratio end
            UI.win.frame.GetEffectiveScale = function() return 1 end
            UI.merchantWin.frame = CreateFrame("Frame", nil, UIParent)
            UI.merchantWin.frame.GetEffectiveScale = function() return .75 end
            GameFontHighlight = { GetFont = function() return "base", 12, "" end }
            function CreateFont(key)
                local f = {}
                function f:SetFont(file, size) self.size = size end
                function f:SetTextColor() end
                _G[key] = f
                return f
            end
            T.refreshFonts()
            local label = T.text("ForeverFlipSettingTest", 12)
            local goods = T.text("ForeverFlipGoodsTest", 13)
            local common = T.text("ForeverFlipTipTest", 9)
            local function whole(x) return math.abs(x - math.floor(x + .5)) < .00001 end
            assert(whole(label.size * ratio) and whole(goods.size * .75))
            local asked = common.size
            local small = goods.size
            for _, value in ipairs({1, 1.464, .75, 1, 1296/1180, 1}) do
                ratio = value
                T.refreshFonts()
                assert(ratio == 1 or whole(label.size * ratio), ratio)
                assert(goods.size == small and common.size == asked, "a font of no one window keeps its size")
            end
            F.db.settings.pixelPerfect = true
            T.refreshFonts()
            for _, value in ipairs({1.1, .83, 1}) do
                ratio = value
                T.refreshFonts()
                assert(whole(label.size * ratio) and whole(goods.size * .75), ratio)
            end
        """)

    def test_rules_are_one_pixel_at_every_scale(self):
        run("""
            local T = ForeverFlip.UI.theme
            local owner, ratio = CreateFrame("Frame", nil, UIParent), 1
            GetPhysicalScreenSize = function() return 1920, 1080 end
            UIParent.GetHeight = function() return 1080 end
            UIParent.GetEffectiveScale = function() return .8 end
            owner.GetEffectiveScale = function() return .8 * ratio end
            local under, across = owner:CreateTexture(), owner:CreateTexture()
            for _, rule in ipairs({under, across}) do
                function rule:SetHeight(h) self.h = h end
                function rule:SetSnapToPixelGrid(snap) self.snap = snap end
            end
            T.tableRule(under, owner, 25, 30, 2, 0)
            for _, r in ipairs({1, .75, 1296/1180, 1.464, 1}) do
                ratio = r
                T.refreshEdges()
                T.panelRule(across, owner, 27.5)
                assert(math.abs(under.h * r - 1) < .00001, r)
                assert(across.snap and math.abs(across.h * r - 1) < .00001, r)
            end
        """)

    def test_one_pixel_rules_follow_physical_height_and_page_scale(self):
        run("""
            local T = ForeverFlip.UI.theme
            local f, scale = CreateFrame("Frame", nil, UIParent), .8
            local height = 1200
            function GetPhysicalScreenSize() return 1920, height end
            function UIParent:GetHeight() return 960 end
            function UIParent:GetEffectiveScale() return .8 end
            function f:GetEffectiveScale() return scale end
            T.edges(f, f, T.rgb.line)
            local edges = f.ffEdge
            assert(math.abs(edges[3].width - .8) < .001)
            scale = .64
            T.refreshEdges()
            assert(math.abs(edges[4].width - 1) < .001)
            height = 600
            T.refreshEdges()
            assert(math.abs(edges[3].width - 2) < .001)
            height = 0
            T.refreshEdges()
            assert(edges[3].width == 1)
        """)

    def test_the_open_menu_entry_has_the_wash_the_bar_and_the_accents_icon(self):
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            local T = UI.theme
            UI.show("deals:all")
            assert(#UI.categories > 5)
            for _, row in ipairs(UI.categories) do
                local icon, ink = row.ffNavIcon
                function icon:SetVertexColor(r) ink = r end
                row.selected:Hide()
                assert(ink == T.rgb.muted[1] and not row.ffBar:IsShown())
                row.selected:Show()
                assert(ink == T.rgb.word[1] and row.ffBar:IsShown())
                T.navPosition(row)
                assert(row.ffBar:IsShown() and icon.width == T.metrics.nav.icon)
                row.selected:Hide()
            end
            local row, ink = UI.categories[1]
            local violet = T.rgb.word[1]
            function row.ffNavIcon:SetVertexColor(r) ink = r end
            F.db.settings.accent = "emerald"
            T.applyPreferences()
            UI.show("deals:all")
            assert(ink == T.rgb.word[1] and ink ~= violet)
            assert(UI.menuKids["deals:all"].ffNavIcon.width == T.metrics.chip.icon)
        """)

    def test_the_open_page_tab_is_filled_and_lights_its_icon(self):
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            local T = UI.theme
            UI.show("deals:all")
            local row = UI.chips[1].row
            local ink, fill
            function row.ffNavIcon:SetVertexColor(r) ink = r end
            local box = row.ffChipBox
            local set = box.set
            function box:set(name) fill = name; return set(self, name) end
            row.ffPaint(true)
            assert(ink == T.rgb.word[1] and fill == "chip-on")
            row.ffPaint(false)
            assert(ink == T.rgb.muted[1] and fill == "chip")
            assert(not row.ffBar:IsShown(), "the bar is the menu's, not a tab's")
        """)

    def test_window_tabs_change_ink_with_the_selection_and_the_accent(self):
        run("""
            local F = ForeverFlip
            local W, T = F.UI.win, F.UI.theme
            local pressed = false
            local b = W.headerTab(W.head, "buy", "Buy", function() pressed = true end)
            local icon, ink = b.icon
            function icon:SetVertexColor(r) ink = r end
            assert(b.label:GetText() == "BUY" and icon.width == T.metrics.header.icon)
            b:select(true)
            assert(ink == T.rgb.white[1])
            b:select(false)
            assert(ink == T.rgb.muted[1])
            local ours = W.headerTab(W.head, "codex", "Forever Flip", function() end, true)
            assert(ours.icon.width == T.metrics.header.icon)
            b:GetScript("OnClick")(b)
            assert(pressed)
        """)

    def test_the_wordmark_picks_a_sharp_size_and_follows_the_accent(self):
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            local T = UI.theme
            local mark, ratio = T.brand(UI.win.head, 120), 1
            local pixelRatio = T.pixelRatio
            T.pixelRatio = function(frame)
                if frame == mark then return ratio end
                return pixelRatio(frame)
            end
            local coords, tint = {}
            for i, word in ipairs(mark.words) do
                function word:SetTexCoord(l, r) coords[i] = {l, r} end
                function word:SetVertexColor(r) tint = r end
            end
            local widths = {}
            for _, r in ipairs({.7, 1, 1.5}) do
                ratio = r
                mark.refresh()
                assert(coords[1][2] == coords[2][1], "both halves meet")
                widths[#widths + 1] = coords[2][2] - coords[1][1]
            end
            assert(widths[1] < widths[3], "a larger window takes the larger drawing")
            local violet = tint
            F.db.settings.accent = "emerald"
            T.applyPreferences()
            assert(tint ~= violet and tint == T.rgb.word[1])
        """)

    def test_the_snipers_icon_turns_only_while_it_watches(self):
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            local T = UI.theme
            local icon = UI.sniperButton.ffIcon
            icon.ffSpin = {
                Play = function(self) self.playing = true end,
                Stop = function(self) self.playing = false end,
            }
            T.spinIcon(UI.sniperButton, true)
            assert(icon.ffSpin.playing)
            T.spinIcon(UI.sniperButton, false)
            assert(not icon.ffSpin.playing)
            F.Compat.reducedMotion = function() return true end
            T.spinIcon(UI.sniperButton, true)
            assert(not icon.ffSpin.playing)
        """)


if __name__ == "__main__":
    unittest.main()
