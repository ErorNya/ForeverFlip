"""Settings keep their interactive controls when the physical UI scale changes."""
import sys
import unittest

from test_addon import HERE, run, runtime


PIXELS = """
local F, UI = ForeverFlip, ForeverFlip.UI
-- Assign the test scale to the controls after their first visit.
UI.show("settings:display")
local ratio = 1
GetPhysicalScreenSize = function() return 1920, 1080 end
UIParent.GetHeight = function() return 960 end
for _, w in ipairs(widgets) do
    w.GetEffectiveScale = function() return .8 * ratio * 960 / 1080 end
end
UIParent.GetEffectiveScale = function() return .8 end
local function scale(value)
    ratio = value
    UI.theme.refreshEdges()
end
local function near(a, b) return math.abs(a - b) < .001 end
-- A switch or a segment of a choice, by its caption.
local function captioned(kind, label)
    for _, w in ipairs(widgets) do
        if w.kind == "FontString" and w:GetText() == label then
            if w.parent.kind == kind then return w.parent end
            for _, box in ipairs(widgets) do
                if box.kind == kind and rawget(box, "label") == w then return box end
            end
        end
    end
    error("missing " .. kind .. " " .. label)
end
"""


class SettingsPixelTests(unittest.TestCase):
    def test_check_and_unit_keep_their_state_and_draft(self):
        run(PIXELS + """
            local check = captioned("CheckButton", "Compact rows")
            local draft = UI.common.form.byKey.minProfit
            local saved = F.db.settings.minProfit
            draft.units.percent:Click()
            draft:SetText("9.75")
            local count = #widgets
            for i, size in ipairs({1, 1.098, .75, 1}) do
                check:SetChecked(i % 2 == 1)
                scale(size)
                assert(check:GetChecked() == (i % 2 == 1))
                assert(draft:GetText() == "9.75" and draft.unit == "percent")
                assert(F.db.settings.minProfit == saved and F.db.settings.settingsUnits.minProfit == "exact")
            end
            assert(#widgets == count, "a scale change builds nothing")
        """)

    def test_choices_and_swatches_stay_live_at_every_scale(self):
        run(PIXELS + """
            local letters, simple = UI.moneyChoice.buttons[2], UI.startMode.buttons[2]
            letters:Click()
            simple:Click()
            UI.accentSwatches.emerald:Click()
            assert(F.db.settings.moneyStyle == "letters" and F.db.settings.openSimple)
            assert(F.db.settings.accent == "emerald" and UI.theme.customAccent)
            local count = #widgets
            for _, size in ipairs({.75, 1.464, 1, 1.098}) do
                scale(size)
                assert(UI.moneyChoice.value == "letters" and UI.startMode.value == true)
                assert(UI.accentSwatches.emerald.ring:IsShown() and not UI.accentSwatches.violet.ring:IsShown())
                assert(near(UI.accentSwatches.emerald.ring.ffEdge.width * size, 1), "one pixel of the screen")
            end
            assert(#widgets == count)
        """)

    def test_localized_choices_keep_live_widths_at_both_scales(self):
        runtime(open_ah=False).execute("""
            ForeverFlip.Locale.apply("uk")
            measureText = true
            fire("AUCTION_HOUSE_SHOW")
        """ + PIXELS + """
            local b = UI.moneyChoice.buttons[1]
            assert(b:GetText() == F.Locale.text("Coins"))
            local width = b.width
            for _, size in ipairs({1, 1.098, 1}) do
                scale(size)
                assert(b.width == width and width >= #b:GetText() * CHAR_WIDTH / 2)
            end
        """)

    def test_pixel_perfect_paints_lines_one_pixel_high_and_keeps_the_draft(self):
        run(PIXELS + """
            local host = CreateFrame("Frame", nil, UI.win.frame)
            host.GetEffectiveScale = UI.win.frame.GetEffectiveScale
            local rule, divider = host:CreateTexture(), host:CreateTexture()
            function rule:SetHeight(h) self.h = h end
            function divider:SetHeight(h) self.h = h end
            UI.theme.tableRule(divider, host, 25, 30, 2, 0)
            local draft = UI.common.form.byKey.minProfit
            draft:SetText("13s")
            for _, size in ipairs({1, 1.25, .8}) do
                scale(size)
                for _, on in ipairs({false, true, false}) do
                    UI.setPixelPerfect(on)
                    UI.syncUIScale()
                    UI.theme.panelRule(rule, host, 36)
                    assert(near(rule.h * size, 1) and near(divider.h * size, 1))
                    assert(UI.scaleMode.value == on)
                    assert(draft:GetText() == "13s")
                end
            end
        """)

    def test_exact_mode_uses_readable_sizes_and_restores_manual_fonts(self):
        run(PIXELS + """
            local T = UI.theme
            GameFontHighlight = { GetFont = function() return "font", 12, "" end }
            GameFontHighlightSmall = GameFontHighlight
            function CreateFont(key)
                local f = {}
                function f:CopyFontObject() self.shadow = 1 end
                function f:SetShadowOffset(x, y) self.shadow = x + y end
                function f:SetFont(file, size) self.file, self.size = file, size end
                function f:SetTextColor() end
                _G[key] = f
                return f
            end
            local label = T.text("ForeverFlipSettingLabel", 12)
            local strong = T.strong("ForeverFlipSettingShare", 12)
            local mono = T.tracked("ForeverFlipSettingTab", 9.7)
            local fonts, manual = {label, strong, mono}, {}
            assert(label.file ~= "font" and strong.file == T.INTER_BOLD)
            F.db.settings.pixelPerfect = false
            T.refreshFonts()
            for i, f in ipairs(fonts) do manual[i] = {f.file, f.size} end
            for _, on in ipairs({true, false, true, false}) do
                F.db.settings.pixelPerfect = on
                T.refreshFonts()
                for i, f in ipairs(fonts) do
                    assert(f.shadow == 0 and f.file == (on and f == label and T.INTER or manual[i][1]))
                    assert(on and near(f.size, math.floor(f.size + .5)) or not on and f.size == manual[i][2])
                end
                assert(not on or label.size >= manual[1][2], "no smaller than by hand")
            end
            F.db.settings.pixelPerfect = true
            scale(.81)
            assert(near(label.size * .81, math.floor(label.size * .81 + .5)), "whole pixels of the screen")
            GetLocale = function() return "koKR" end
            local fallback = T.text("ForeverFlipSettingFallback", 12)
            assert(fallback.file ~= T.INTER and fallback.file ~= T.INTER_BOLD)
        """)

    def test_icons_are_cut_from_their_own_place_on_each_toggle(self):
        run(PIXELS + """
            local T = UI.theme
            local icon = UI.win.frame:CreateTexture()
            function icon:SetTexCoord(l, r, t, b) self.coord = table.concat({l, r, t, b}, " ") end
            T.asset(icon, "icon-check", 13.2, 16)
            local first = icon.coord
            for _, on in ipairs({true, false, true, false}) do
                UI.setPixelPerfect(on)
                T.refreshIcons()
                assert(icon.width == (on and 16 or 13.2) and icon.height == icon.width)
                assert(T.scaledIcons[icon] == "icon-check")
            end
            assert(icon.coord == first)
            T.asset(icon, "chart-bar")
            assert(not T.scaledIcons[icon], "a bar is no icon")
        """)

    def test_switching_remeasures_translated_window_tabs(self):
        run(PIXELS + """
            local buy, sell = UI.win.tabs.buy, UI.win.tabs.sell
            buy.label:SetText("КУПІВЛЯ")
            function buy.label:GetStringWidth() return F.db.settings.pixelPerfect and 56.3 or 50.7 end
            function sell:SetPoint(_, _, _, x) self.x = x end
            local m = UI.theme.metrics.header
            for _, on in ipairs({true, false, true, false}) do
                UI.setPixelPerfect(on)
                local width = on and 111 or 50.7 + 2 * m.pad + m.icon + m.space
                assert(near(buy.width, width), tostring(buy.width))
                assert(near(sell.x, (on and 249 or m.start + m.gap) + width), tostring(sell.x))
            end
        """)

    def test_window_tabs_are_as_wide_as_their_captions_are_drawn(self):
        run(PIXELS + """
            local tab, right = UI.win.tabs.mine, UI.win.tabs.codex
            local drawn = 62.9
            function tab.label:GetStringWidth() return drawn end
            function right:SetPoint(_, _, _, x) self.x = x end
            local m = UI.theme.metrics.header
            for _, percent in ipairs({100, 115, 80}) do
                drawn = drawn + 1.5
                UI.setUIScale(percent)
                assert(near(tab.width, drawn + 2 * m.pad + m.icon + m.space), tostring(tab.width))
            end
            local x = right.x
            drawn = drawn + 8
            UI.theme.applyPreferences()
            assert(near(right.x, x + 8), "a larger text size moves the next tab")
        """)

    def test_strategy_tabs_stand_in_one_row_with_whole_captions(self):
        run(PIXELS + """
            local room = 913
            function UI.chipBar:GetWidth() return room end
            function UI.chipBar:SetHeight(height) self.height = height end
            function UI.chipBar:GetHeight() return self.height end
            measureText = true
            for _, exact in ipairs({false, true}) do
                UI.setPixelPerfect(exact)
                UI.show("journal:vendor")
                local rows = {}
                for _, chip in ipairs(UI.chips) do
                    if chip.kid then
                        local row = chip.row
                        rows[#rows + 1] = row
                        function row:SetPoint(_, _, _, x) self.x = x end
                    end
                end
                assert(#rows == 9, #rows)
                for _, width in ipairs({913, 1300, 913}) do
                    room = width
                    for _, counts in ipairs({{116, 7, 111, 3, 392, 1, 0, 11, 0}, {0, 0, 0, 0, 0, 0, 0, 0, 0}}) do
                        for i, row in ipairs(rows) do
                            UI.theme.chipCount(row, counts[i])
                        end
                        UI.layoutChips(UI.chips)
                        local right = 0
                        for i, row in ipairs(rows) do
                            local count = row.ffBadge.text
                            assert(count:GetText() == tostring(counts[i]) and count:IsShown())
                            assert(row.width >= row.label:GetStringWidth() + count:GetStringWidth(), row.label:GetText())
                            assert(i == 1 and row.x == 0 or row.x > right)
                            right = row.x + row.width
                        end
                        assert(right <= room + .001, right)
                    end
                end
            end
        """)


class SettingsFitTests(unittest.TestCase):
    """Nothing on the pages overlaps or leaves the window, measured by the renderer's layout."""

    PAGES = (
        "presets",
        "general",
        "checks",
        "safety",
        "scan",
        "messages",
        "display",
        "tooltips",
        "farm",
        "keys",
        "data",
        "developer",
    )

    def problems(self, classic, language, changes):
        sys.path.insert(0, str(HERE.parent / "tools" / "render"))
        import overlaps
        import render

        lua = render.load(classic=classic)
        lua.execute("ForeverFlip.Locale.apply('%s')" % language)
        render.build(lua, "%s:settings:presets" % ("classic" if classic else "expert"))
        if classic:
            # The menu cuts the scan summary under it to the room it measures; the mock measures none.
            _, top, _, bottom = render.Layout(lua).rect(lua.eval("ForeverFlip.UI.leftPanel"))
            lua.execute("ForeverFlip.UI.leftPanel.GetHeight = function() return %r end" % (bottom - top))
        found = []
        for change in changes:
            lua.execute(change)
            for page in self.PAGES:
                lua.execute("ForeverFlip.UI.show('settings%s')" % ("" if page == "general" else ":" + page))
                found += ["%s %s: %s" % (page, change, line) for line in overlaps.check(lua)]
        return found

    def test_modern_pages_fit_at_every_scale(self):
        scales = ["ForeverFlip.UI.setPixelPerfect(false) ForeverFlip.UI.setUIScale(%d)" % n
                  for n in (70, 100, 130)]
        for language in ("en", "uk"):
            with self.subTest(language=language):
                self.assertEqual(self.problems(False, language, scales + [
                    "ForeverFlip.UI.setPixelPerfect(true)",
                    "ForeverFlip.db.settings.compactRows = true ForeverFlip.db.settings.reduceMotion = true"]), [])

    def test_every_page_ends_above_the_save_bar(self):
        sys.path.insert(0, str(HERE.parent / "tools" / "render"))
        import render

        lua = render.load(classic=False)
        render.build(lua, "expert:settings:presets")
        ui = lua.globals().ForeverFlip.UI
        for page in ui.SETTING_PAGES.values():
            with self.subTest(page=page):
                lua.execute("ForeverFlip.UI.show(...)", "settings:" + page)
                render.settle(lua)
                layout = render.Layout(lua)
                cards = render.get(ui.settingFrames[page], "settingsCards")
                self.assertLessEqual(max(layout.rect(card)[3] for card in cards.values()),
                                     layout.rect(ui.settingsBar)[1])

    def test_no_grey_line_is_cut_with_large_text_and_exact_pixels(self):
        """The game draws these fonts up to a fifth wider than the renderer: "Chance that the resale
        sells. 0 = off" took 85% of its room here and lost its end in the client."""
        sys.path.insert(0, str(HERE.parent / "tools" / "render"))
        import render

        for language in ("en", "uk"):
            lua = render.load(classic=False)
            lua.execute("ForeverFlip.Locale.apply('%s')" % language)
            render.build(lua, "expert:settings:presets")
            lua.execute("""local F = ForeverFlip
                F.db.settings.textSize = 'large'
                F.UI.setPixelPerfect(true)
                F.UI.theme.refreshFonts()""")
            words = lua.eval("ForeverFlip.UI.shared.L")
            for unit in ("percent", "exact"):
                with self.subTest(language=language, unit=unit):
                    cut = []
                    for page in self.PAGES:
                        lua.execute("""local F = ForeverFlip
                            F.UI.show('settings%s')
                            for _, e in pairs(F.UI.common.form.byKey) do e.units.%s:Click() end"""
                                    % ("" if page == "general" else ":" + page, unit))
                        layout = render.Layout(lua)
                        for label in self.lines(lua, layout):
                            x0, _, x1, _ = layout.rect(label)
                            wide = layout.text_width(label) * 1.18
                            if x1 - x0 > 200 and wide > x1 - x0 + 2 and "|T" not in render.get(label, "text"):
                                cut.append("%s: %s" % (page, render.strip_codes(render.get(label, "text"))))
                    self.assertEqual(cut, [])
            # An empty box says how long the old limit holds instead of its hint, so measure every hint.
            room = 226 if language == "uk" else 230
            font = layout.pil_font("Interface\\AddOns\\ForeverFlip\\Media\\Codex-Regular.ttf", 12)
            hints = [words(field[unit].hint) for field in lua.eval("ForeverFlip.Rules.FIELDS").values()
                     for unit in ("percent", "exact")]
            self.assertEqual([hint for hint in hints if font.getlength(hint) * 1.18 > room], [])

    @staticmethod
    def lines(lua, layout):
        """Every visible label under the window that is kept on one line."""
        import render

        shown = lua.eval("function(w) return not w.IsVisible or w:IsVisible() end")
        out, seen, queue = [], set(), [lua.eval("ForeverFlip.UI.frame")]
        while queue:
            widget = queue.pop()
            key = layout.ident(widget)
            if key in seen or not shown(widget):
                continue
            seen.add(key)
            if (render.get(widget, "kind") == "FontString" and render.get(widget, "wordWrap") is False
                    and render.get(widget, "text")):
                out.append(widget)
            for group in ("children", "regions"):
                kids = render.get(widget, group)
                if render.lupa.lua_type(kids) == "table":
                    queue.extend(kids.values())
        return out

    def test_classic_pages_fit(self):
        for language in ("en", "uk"):
            with self.subTest(language=language):
                # The window's own row of scan buttons and the house's name stand outside its body, and
                # the game's 26 px check boxes stand on rows of 24 px.
                self.assertEqual([line for line in self.problems(True, language, ["", "ForeverFlip.Log.setDev(true)"])
                                  if "outside the window" not in line and "26x2: CheckButton" not in line], [])
