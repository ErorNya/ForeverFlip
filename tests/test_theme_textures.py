"""The theme's pictures: the path in UITheme.lua is the addon's folder, and every picture it names exists."""

import pathlib
import re
import struct
import unittest
from test_addon import media_tga, run

ADDON = pathlib.Path(__file__).resolve().parent.parent / "ForeverFlip"
THEME = (ADDON / "UI" / "UITheme.lua").read_text(encoding="utf-8")
UI = "\n".join(path.read_text(encoding="utf-8") for path in (ADDON / "UI").glob("*.lua"))


class ThemeTextureTests(unittest.TestCase):
    def test_the_path_points_into_the_addon_media_folder(self):
        bs = chr(92) * 2
        self.assertIn(f'local PATH = "Interface{bs}AddOns{bs}ForeverFlip{bs}Media{bs}Codex-"', THEME)

    def test_the_kit_is_its_pictures_and_the_logo(self):
        # The whole look is drawn from these: the fills and outlines of cards, windows and fields,
        # the sheets of icons, marks and switches, the window's light, hatch and
        # shadow, the buttons' gradient, the chart's column, stroke and halo, a dot, the arrow of a run and the
        # marks of the Map page.
        pictures = sorted(p.name for p in (ADDON / "Media").glob("*.tga"))
        self.assertEqual(
            pictures,
            [
                "Codex-arrow.tga",
                "Codex-btn.tga",
                "Codex-clip-ring.tga",
                "Codex-column.tga",
                "Codex-dot.tga",
                "Codex-fade.tga",
                "Codex-frame-ring.tga",
                "Codex-frame.tga",
                *["Codex-goods-" + name + ".tga" for name in (
                    "bar", "belt", "cloth", "dust", "glove", "hearth", "herb", "hide",
                    "oil", "ore", "potion", "stone", "sword", "tooth",
                )],
                "Codex-halo.tga",
                "Codex-hatch.tga",
                "Codex-icons.tga",
                "Codex-mapmarks.tga",
                "Codex-marks.tga",
                "Codex-ring.tga",
                "Codex-round.tga",
                "Codex-shadow.tga",
                "Codex-square-ring.tga",
                "Codex-square.tga",
                "Codex-stroke.tga",
                "Codex-switch.tga",
                "Codex-tooltip-rule.tga",
                "Codex-window-light.tga",
                "Logo-winter.tga",
                "Logo.tga",
                "Snowflake.tga",
            ],
        )
        for name in pictures:
            data = (ADDON / "Media" / name).read_bytes()
            width, height, depth, flags = struct.unpack_from("<HHBB", data, 12)
            # Run-length encoded (tools/tga.py): the client reads it, and the file is a fraction of the size.
            self.assertEqual((data[2], depth, flags), (2 if name == "Logo.tga" else 10, 32, 0x28), name)
            for size in (width, height):
                self.assertGreater(size, 0, name)
                self.assertEqual(size & (size - 1), 0, name)

    def test_cut_card_has_only_straight_border_strokes(self):
        data = media_tga("Codex-clip-ring.tga")
        width, height = struct.unpack_from("<HH", data, 12)
        def alpha(x, y):
            return data[18 + 4 * (y * width + x) + 3]
        self.assertEqual(alpha(0, 0), 0)
        self.assertEqual(alpha(width - 1, height - 1), 0)
        self.assertEqual(alpha(4, 4), 0)
        for x, y in ((12, 0), (12, height - 1), (0, 12), (width - 1, 12)):
            self.assertEqual(alpha(x, y), 255)

    def test_every_named_style_or_icon_is_known(self):
        names = set(re.findall(r'(?:\.(?:asset|slice3|slice9|box|scrollPart)|picture)\([^)]*?"([a-z][a-z-]*)"', UI))
        names.update(re.findall(r'iconText\("([a-z-]+)"', UI))
        self.assertTrue(names)
        known = run("""
            local T, out = ForeverFlip.UI.theme, {}
            for k in pairs(T.STYLE) do out[#out + 1] = k end
            for k in pairs(ForeverFlip.UI.ICONS) do out[#out + 1] = k end
            for k in pairs(ForeverFlip.UI.MARKS) do out[#out + 1] = k end
            return table.concat(out, " ")
        """).split()
        aliases = set(re.findall(r'\["([a-z-]+)"\] = "[a-z-]+"', THEME))
        for name in (n for n in names if not n.endswith("-")):
            plain = name[5:] if name.startswith("icon-") else name
            self.assertTrue(
                plain in known or plain in aliases or plain in ("progress", "round", "ring"),
                name,
            )

    def test_the_copy_of_the_game_font_is_kept_although_set_font_returns_nothing(self):
        # The client's SetFont has no result; a check of it once made every text Arial Narrow.
        run("""
        local fonts = {}
        CreateFont = function(name)
            local f = { name = name }
            function f:SetFont(file, size, flags) self.file, self.size = file, size end
            function f:GetFont() return self.file, self.size, "" end
            function f:SetTextColor(r, g, b) self.color = { r, g, b } end
            function f:CopyFontObject(base) self.file, self.size = base:GetFont() end
            _G[name] = f
            fonts[name] = f
            return f
        end
        local function gameFont(size)
            return { GetFont = function() return "Fonts\\\\FRIZQT__.TTF", size, "" end }
        end
        GameFontDisableLarge, GameFontHighlight, GameFontNormalSmall = gameFont(16), gameFont(12), gameFont(10)
        ForeverFlipOffLarge, ForeverFlipTestFace, ForeverFlipGoldSmall = nil, nil, nil
        local theme = ForeverFlip.UI.theme
        local name = theme.fontName("GameFontDisableLarge")
        assert(name == "ForeverFlipOffLarge", tostring(name))
        local f = fonts[name]
        -- An English client gets the addon's Inter in the game font's size.
        local body = "Interface\\\\AddOns\\\\ForeverFlip\\\\Media\\\\Codex-Body.ttf"
        assert(f.file == body and f.size == 16, "Inter in the game's size: " .. tostring(f.file))
        assert(f.color, "in the theme's colour")
        local sized = theme.face("ForeverFlipTestFace", 13, { 1, 1, 1 })
        assert(sized == fonts.ForeverFlipTestFace and sized.file == body)
        assert(sized.size < 13 and sized.size > 12, "a little smaller, as Inter's letters are larger")
        -- A client whose letters Inter lacks keeps the game's face.
        local locale = GetLocale
        GetLocale = function() return "zhCN" end
        ForeverFlipTestFace = nil
        local native = theme.face("ForeverFlipTestFace", 13, { 1, 1, 1 })
        GetLocale = locale
        assert(native.file == "Fonts\\\\FRIZQT__.TTF", tostring(native.file))
        -- Asked again, the copy is left as it is: setting it again made the game redraw every string
        -- in that font and give hidden text its alpha back.
        local calls = 0
        local setFont = f.SetFont
        f.SetFont = function(self, ...) calls = calls + 1 return setFont(self, ...) end
        theme.fontName("GameFontDisableLarge")
        assert(calls == 0, "the font was set again " .. calls .. " times")
        CreateFont = function() error("no fonts in this client") end
        assert(theme.fontName("GameFontNormalSmall") == "GameFontNormalSmall", "without a copy the game's font")
        """)

    def test_text_tooltips_never_inherit_an_item_or_an_empty_rim(self):
        run("""
        local UI = ForeverFlip.UI
        local tip = CreateFrame("GameTooltip")
        tip.HookScript = tip.SetScript
        local reads = 0
        function tip:GetItem() reads=reads+1; return "Item", "item:71" end
        UI.tipShow(tip)
        assert(reads==0 and not rawget(tip,"ffIcon"))
        UI.tipShow(tip, true)
        assert(tip.ffIcon:IsShown() and tip.ffIconRim:IsShown())
        -- No OnHide or OnTooltipCleared when a new owner takes over.
        UI.tipShow(tip)
        assert(reads==1 and not tip.ffIcon:IsShown() and not tip.ffIconRim:IsShown())
        UI.tipShow(tip, true)
        assert(tip.ffIcon:IsShown())
        function tip:GetItem() error("restricted") end
        UI.tipShow(tip, true)
        assert(not tip.ffIcon:IsShown() and not tip.ffIconRim:IsShown())
        """)

    def test_the_icon_of_a_tooltip_beside_a_row_leaves_the_table_clear(self):
        run("""
        local UI = ForeverFlip.UI
        local tip = CreateFrame("GameTooltip")
        tip.HookScript = tip.SetScript
        local anchor
        function tip:GetItem() return "Item", "item:71" end
        function tip:GetAnchorType() return anchor end
        local function corner(kind)
            anchor = kind
            UI.tipShow(tip, true) -- the first one makes the icon
            local points = {}
            function tip.ffIcon:ClearAllPoints() points = {} end
            function tip.ffIcon:SetPoint(point, to, other)
                assert(to == tip)
                points[#points + 1] = point .. " " .. other
            end
            UI.tipShow(tip, true)
            assert(tip.ffIcon:IsShown())
            return table.concat(points, ", ")
        end
        -- The tooltip starts where the row ends: left of it is the table's last column.
        for _, kind in ipairs({ "ANCHOR_RIGHT", "ANCHOR_BOTTOMRIGHT", "ANCHOR_RIGHT" }) do
            assert(corner(kind) == "BOTTOMLEFT TOPLEFT", corner(kind))
        end
        for _, kind in ipairs({ "ANCHOR_LEFT", "ANCHOR_NONE", "ANCHOR_TOP" }) do
            assert(corner(kind) == "TOPRIGHT TOPLEFT", corner(kind))
        end
        """)

    def test_shared_tooltip_restores_the_game_art_after_use(self):
        run("""
        local theme = ForeverFlip.UI.theme
        local function native(frame, key, initial)
            local region = frame:CreateTexture()
            region.GetAlpha = function(self) return self.alpha end
            region.SetAlpha = function(self, alpha) self.alpha = alpha end
            region:SetAlpha(initial)
            frame[key] = region
            return region
        end
        local tip = CreateFrame("GameTooltip")
        tip.HookScript = tip.SetScript
        local border = native(tip, "NineSlice", 0.7)
        theme.tooltip(tip)
        assert(border:GetAlpha() == 0 and tip.ffSurface.art.mid:IsShown())
        theme.tooltip(tip)  -- a refresh may redraw the same item
        tip.scripts.OnTooltipCleared(tip)
        assert(border:GetAlpha() == 0.7 and not tip.ffSurface.art.mid:IsShown())
        theme.tooltip(tip)
        tip.scripts.OnHide(tip)
        assert(border:GetAlpha() == 0.7 and not tip.ffSurface.art.mid:IsShown())
        """)

    def test_native_auction_house_keeps_its_art_money_and_layout_after_reset(self):
        run("""
        local F, UI, house = ForeverFlip, ForeverFlip.UI, AuctionHouseFrame
        UI.auctionHouseClosed()
        F.db.introSeen = nil
        local money = CreateFrame("Frame", nil, house)
        local chrome = house:CreateTexture()
        house.MoneyFrameBorder = {MoneyFrame = money}
        house.NineSlice = chrome
        local alpha, scale, strata = .92, .85, "MEDIUM"
        local points = {{"TOPLEFT", UIParent, "TOPLEFT", 44, -80}}
        local width, height = 910, 550
        function house:SetAlpha(v) alpha=v end
        function house:SetScale(v) scale=v end
        function house:GetAlpha() return alpha end
        function house:GetScale() return scale end
        function house:SetFrameStrata(v) strata=v end
        function house:GetFrameStrata() return strata end
        function house:GetNumPoints() return #points end
        function house:GetPoint(i) return unpack(points[i]) end
        function house:ClearAllPoints() points={} end
        function house:SetPoint(...) points[#points+1]={...} end
        function house:GetWidth() return width end
        function house:GetHeight() return height end
        function house:SetSize(w,h) width,height=w,h end
        local styled
        local function changed() styled=true end
        money.SetAlpha,chrome.Hide,chrome.SetAlpha = changed,changed,changed
        house.SearchBar = {ClearAllPoints = changed, SetPoint = changed}
        local tab = house.Tabs[1]
        tab.SetDisabledFontObject, tab.SetPoint = changed, changed
        fire("AUCTION_HOUSE_SHOW")
        assert(not UI.win.frame:IsShown() and UI.win.veiled and UI.welcomeFrame:IsShown())
        assert(UI.win.view=="codex" and alpha==0 and scale==.85, 'the game frame stays hidden behind the setup')
        assert(#points==1 and points[1][1]=="TOPLEFT" and points[1][2]==UIParent
            and points[1][3]=="TOPRIGHT" and points[1][4] > 0)
        assert(not rawget(house,"ffBg") and not rawget(house,"ffMoney") and not styled)
        assert(not rawget(tab,"ffTabPlate") and not rawget(tab,"ffUp"))
        UI.welcomeFrame.close:Click()
        assert(UI.frame:IsShown() and UI.win.frame:IsShown() and not UI.welcomeFrame:IsShown())
        assert(UI.summary:GetText():find("Not scanned") and UI.summary:GetText():find("Auctions: 0"))
        assert(UI.sniperDot:IsShown() and UI.scanCard:IsShown() and UI.scanCard.age:GetText() == "Not scanned")
        assert(UI.scanCard.figures[1]:GetText() == "0")
        fire("AUCTION_HOUSE_CLOSED")
        assert(not styled and alpha == .92 and scale == .85 and strata == "MEDIUM")
        assert(#points==1 and points[1][4]==44 and points[1][5]==-80 and width==910 and height==550)
        """)

    def test_the_wallet_keeps_all_three_denominations_in_letter_mode(self):
        run("""
        local U=ForeverFlip.Util
        U.coins=false
        assert(U.wallet(108290)=="|cffffd10010g|r |cffc7c7cf82s|r |cffeda55f90c|r")
        """)

    def test_reapplying_a_card_preserves_both_slices(self):
        run("""
            local T = ForeverFlip.UI.theme
            local f = CreateFrame("Frame")
            T.panel(f, T.rgb.panel, T.rgb.line)
            local bg, edge = f.ffBg, f.ffEdge[1]
            for _, region in ipairs({bg, edge}) do
                function region:SetAlpha(a) self.alpha = a end
                function region:GetAlpha() return self.alpha end
            end
            T.bare(f)
            assert(bg:GetAlpha() == 0 and edge:GetAlpha() == 0)
            T.panel(f)
            assert(f.ffBg == bg and f.ffEdge[1] == edge and #f.ffEdge == 1)
            assert(bg:GetAlpha() == 1 and edge:GetAlpha() == 1)
            T.panel(f, T.rgb.panel2, false)
            assert(not edge:IsShown())
            T.panel(f)
            assert(edge:IsShown())
        """)

    def test_tab_counts_follow_the_selection_and_palette(self):
        run("""
            local F = ForeverFlip
            local UI, T = F.UI, F.UI.theme
            UI.show("journal:vendor")
            local row
            for _, chip in ipairs(UI.chips) do row = chip.kid and chip.row or row end
            T.chipCount(row, 12)
            local count = row.ffBadge.text
            assert(count:IsShown() and count:GetText() == "12")
            function count:SetTextColor(r) self.red = r end
            row.ffPaint(true)
            assert(count.red == T.rgb.word[1])
            row.ffPaint(false)
            assert(count.red == T.rgb.muted[1])
            local violet = T.rgb.word[1]
            F.db.settings.accent = "emerald"
            T.applyPreferences()
            row.ffPaint(true)
            assert(count.red == T.rgb.word[1] and count.red ~= violet, "the accent of the settings")
            T.chipCount(row, nil)
            assert(not count:IsShown())
        """)

    def test_buttons_follow_their_state_and_the_accent(self):
        run("""
            local UI = ForeverFlip.UI
            local T = UI.theme
            local s = T.box(CreateFrame("Button"), "BACKGROUND", 0, "btn-blue")
            local ink
            function s.m:SetVertexColor(r, g, b) ink = {r, g, b} end
            s:set("btn-gray")
            assert(s.m:IsShown() and ink[1] == 1 and ink[3] == 1, "its own gradient, untinted")
            s:set("btn-blue")
            local violet = ink[1]
            assert(s.m:IsShown() and ink[1] ~= 1)
            ForeverFlip.db.settings.accent = "emerald"
            T.applyPreferences()
            s:set("btn-gray")
            s:set("btn-blue")
            assert(ink[1] ~= violet, "the accent of the settings")
            s:show(false)
            assert(not s.m:IsShown() and not s.ring:IsShown())
            s:show(true)
            assert(s.m:IsShown())
        """)

    def test_settings_switches_follow_the_live_check_and_accent(self):
        sheet = (ADDON / "Media" / "Codex-switch.tga").read_bytes()
        self.assertEqual(struct.unpack_from("<HH", sheet, 12), (256, 64))
        run("""
            local F, UI = ForeverFlip, ForeverFlip.UI
            local T = UI.theme
            local box = CreateFrame("CheckButton", nil, UIParent)
            local pieces = {}
            local create = box.CreateTexture
            box.CreateTexture = function(...)
                local t = create(...)
                function t:SetVertexColor(r) self.red = r end
                function t:SetPoint(_, _, _, x) self.x = x end
                pieces[#pieces + 1] = t
                return t
            end
            box:SetChecked(false)
            T.check(box)
            local track, knob
            for _, t in ipairs(pieces) do
                if t.x then knob = t end
                if t.red and not track then track = t end
            end
            assert(knob.x == 3.5, tostring(knob.x))
            local off = track.red
            box:SetChecked(true)
            assert(box:GetChecked() and track.red == T.rgb.blueA[1] and knob.x == 18.4)
            F.db.settings.accent = "emerald"
            T.applyPreferences()
            assert(track.red == T.rgb.blueA[1], "a switch that is on follows the accent")
            box:SetChecked(false)
            assert(track.red == off and knob.x == 3.5)
            UI.show("settings:safety")
            assert(UI.settingFrames.safety:IsVisible() and UI.settingsBar:IsVisible())
        """)

    def test_the_window_is_the_css_layers_in_order(self):
        # Shadow under the fill, then the hatch, the light, the header's sheen and the outline; the
        # buttons' fill is its gradient picture, untinted.
        out = run("""
            local T = ForeverFlip.UI.theme
            local f = CreateFrame("Frame")
            local create = f.CreateTexture
            f.CreateTexture = function(self, name, layer, inherits, sub)
                local t = create(self)
                t.sub = sub
                t.SetTexture = function(tex, file) tex.file = file end
                return t
            end
            local w = T.box(f, "BACKGROUND", -8, "window")
            local b = T.box(f, "BACKGROUND", 0, "btn-gray")
            local order = {}
            for _, k in ipairs({ "shadow", "m", "hatch", "light", "sheen", "ring" }) do
                order[#order + 1] = tostring(w[k].sub)
            end
            return table.concat(order, " ") .. "|" .. tostring(w.light.file) .. "|" .. tostring(b.m.file)
        """)
        subs, light, button = out.split("|")
        numbers = [int(n) for n in subs.split()]
        self.assertEqual(numbers, sorted(numbers), subs)
        self.assertEqual(len(set(numbers)), len(numbers), subs)
        self.assertTrue(light.endswith("Codex-window-light"), light)
        self.assertTrue(button.endswith("Codex-btn"), button)


if __name__ == "__main__":
    unittest.main()
