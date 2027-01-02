-- One Farm page in the room of a small window or of the Classic one: the list, the line under it, the facts of the
-- chosen row, the sentence and the buttons, or a zone with its words. The Modern page (UI/UIFarm.lua) has a chart and
-- is laid out there. The window brings its own controls in `o`, so its look stays its own.
local UI = ForeverFlip.UI
local S = UI.shared
local F, L = S.F, S.L
local V = F.FarmView
local C = UI.common.farm

local function widthOf(control)
    local fs = rawget(control, "label") or control.GetFontString and control:GetFontString() or control
    local wide = fs.GetUnboundedStringWidth and tonumber((fs:GetUnboundedStringWidth()))
    if not wide or wide <= 0 then
        wide = fs.GetStringWidth and tonumber((fs:GetStringWidth()))
    end
    if not wide or wide <= 0 then
        wide = #(fs.GetText and fs:GetText() or "") * 6
    end
    return wide + (rawget(control, "extra") or 0)
end

-- Shares the room between the controls that show, each at least as wide as its words.
function C.spread(list, parent, x, y, whole, gap, pad)
    local need, shown = 0, {}
    for _, b in ipairs(list) do
        if b:IsShown() then
            shown[#shown + 1] = b
            b.share = widthOf(b) + (pad or 26)
            need = need + b.share
        end
    end
    gap = gap or 4
    local room = whole - gap * (#shown - 1)
    local spare, squeeze = math.max(0, room - need) / math.max(1, #shown), math.min(1, room / math.max(1, need))
    for _, b in ipairs(shown) do
        local wide = b.share * squeeze + spare
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, y)
        b:SetWidth(wide)
        x = x + wide + gap
    end
end

local TABS = {
    all = "Everything",
    gather = "Gather",
    vendors = "Vendors",
    map = "Map",
    run = "Run",
    runs = "My runs",
    loot = "Loot",
    results = "My results",
}

-- `o`:
--   frame, width, height   the room; the size is known before the window is drawn
--   views                  the pages with a tab at the top, or nil where the window's menu has them
--   tabLeft                where the tabs start, beside the window's portrait
--   page(view)             the content of a page, else FarmView's
--   tab, under, facts, say, line, gap    heights: the tabs, the line under the list, the facts, the sentence,
--                          the buttons, and the space between them
--   side                   the width of the words beside a zone; without it they stand under the zone
--   text(parent, kind)     a text; kind = "strong", "text" or "small"
--   button(parent, words, click), tab_(parent, words, click), chip(parent, words, click), check(parent, click)
--   list(area, sheet)      builds the list, returns fill(page, look)
--   main                   the window's own main button, or nil for one of the sheet
--   setMain(spec)          tells the window's main button what to say, when it is the window's own
function C.sheet(o)
    local frame, width = o.frame, o.width
    local s = { view = o.views and o.views[1] or "all", frame = frame }
    local gap = o.gap or 4
    local foot = o.line + gap + o.say
    local top = o.views and o.tab + gap or 0

    local look = {
        go = o.go or function(view)
            V.opened(view)
            s.view = view
            C.refresh()
        end,
        sell = o.sell,
    }
    s.look = look

    s.tabs = {}
    for i, view in ipairs(o.views or {}) do
        local b = o.tab_(frame, L(TABS[view]), function()
            F.Engine.input()
            look.go(view)
        end)
        b.view = view
        s.tabs[i] = b
    end

    local area = CreateFrame("Frame", nil, frame)
    area:SetPoint("TOPLEFT", 0, -top)
    area:SetPoint("BOTTOMRIGHT", 0, foot + o.facts + o.under + 2 * gap)
    s.area = area
    local fill = o.list(area, s)

    -- Under the list: how many, what they cost and bring; the switch and the Time or the Days. Under a zone, which has
    -- no facts, it stands that much lower.
    local under = CreateFrame("Frame", nil, frame)
    under:SetSize(width, o.under)
    s.under = under
    s.sum = o.text(under, "text")
    s.sum:SetJustifyH("LEFT")
    s.sum:SetWordWrap(false)
    s.gold = o.check(under, function(self)
        C.flip(s.page, self:GetChecked())
    end)
    C.switchTip(s.gold, function()
        return s.page
    end)
    s.goldLabel = o.text(under, "small")
    s.goldLabel:SetWordWrap(false)
    s.spans = {}
    for i = 1, 4 do
        s.spans[i] = o.chip(under, "", function()
            F.Engine.input()
            C.setSpan(s.page, s.spans[i].value)
        end)
    end

    s.facts = o.text(frame, "small")
    s.facts:SetPoint("BOTTOMLEFT", 6, foot + gap)
    s.facts:SetSize(width - 12, o.facts)
    s.facts:SetJustifyH("LEFT")
    s.facts:SetJustifyV("MIDDLE")
    s.facts:SetWordWrap(true)
    local hover = CreateFrame("Frame", nil, frame)
    hover:SetAllPoints(s.facts)
    hover:EnableMouse(true)
    hover:SetScript("OnEnter", function(self)
        if s.about then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(s.about, 1, 1, 1, 1, true)
            UI.tipShow(GameTooltip)
        end
    end)
    hover:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    s.say = o.text(frame, "text")
    s.say:SetPoint("BOTTOMLEFT", 6, o.line + gap)
    s.say:SetSize(width - 12, o.say)
    s.say:SetJustifyH("LEFT")
    s.say:SetJustifyV("MIDDLE")
    s.say:SetWordWrap(true)
    local all = CreateFrame("Frame", nil, frame)
    all:SetAllPoints(s.say)
    all:EnableMouse(true)
    all:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(C.words(s.page), 1, 1, 1, 1, true)
        UI.tipShow(GameTooltip)
    end)
    all:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    s.buttons = {}
    for i = 1, 4 do
        s.buttons[i] = o.button(frame, "Map", function()
            C.press(s.page.buttons[i], s.page, look)
        end)
    end
    -- With no rows the main button is the one thing that brings some.
    function s.main()
        local page = s.page
        if #page.rows == 0 and page.step == "scan" then
            local label, click = UI.scanStep(true)
            return { label = L(label or "Full scan"), off = not label or not F.AH.isOpen(), click = click }
        elseif #page.rows == 0 and page.step == "farm" then
            return {
                label = L("Gather"),
                click = function()
                    look.go("gather")
                end,
            }
        end
        return page.main
    end
    function s.press()
        local spec = s.main()
        if spec and spec.click then
            F.Engine.input()
            spec.click()
            C.refresh()
        else
            C.press(spec, s.page, look)
        end
    end
    if not o.setMain then
        s.mainButton = o.button(frame, "Start run", s.press, true)
    end

    -- A zone in place of the list, with its words beside it or under it.
    local map = UI.common.farmMap.panel(frame, UI.shared.text)
    map:SetPoint("TOPLEFT", 0, -top)
    s.map = map
    map.name = o.text(map.over, "strong")
    map.name:SetPoint("TOPLEFT", 8, -6)
    s.side = {}
    local function high(fs)
        return (tonumber((fs:GetStringHeight())) or 12) + 2
    end
    local function fillMap(page)
        local room = o.height - top - foot - o.under - 2 * gap
        local column = o.side or (width - 12) / 2 - 6
        local tall, starts, total = {}, {}, 0
        for i, line in ipairs(page.side) do
            local fs = s.side[i]
            if not fs then
                fs = o.text(frame, "small")
                fs:SetJustifyH("LEFT")
                fs:SetWordWrap(true)
                s.side[i] = fs
            end
            local kind = line[1]
            fs:SetWidth(column)
            local colour = kind == "h" and "soft" or kind == "b" and "white" or kind ~= "" and kind or nil
            fs:SetText(kind == "gap" and "" or C.sideText(line, colour))
            fs:SetAlpha(line.dim and 0.5 or 1)
            C.sideLine(frame, fs, line, page, look)
            tall[i] = kind == "gap" and 6 or high(fs)
            starts[i] = kind == "h" or kind == "b"
            total = total + tall[i]
        end
        -- Under a zone the words stand in two columns, parted where both come out about as long.
        local half, longest = #tall, total
        if not o.side then
            local sum = 0
            for i = 1, #tall - 1 do
                sum = sum + tall[i]
                if starts[i + 1] and math.max(sum, total - sum) < longest then
                    half, longest = i, math.max(sum, total - sum)
                end
            end
        end
        map.show(page.map, o.side and width - o.side - 10 or width, o.side and room or room - longest - 8)
        map.name:SetText(page.title or "")
        map:ClearAllPoints()
        local out = o.side and 0 or math.floor((width - (tonumber((map:GetWidth())) or width)) / 2)
        map:SetPoint("TOPLEFT", out, -top)
        local y = 0
        for i = 1, #tall do
            local fs = s.side[i]
            if i == half + 1 then
                y = 0
            end
            fs:ClearAllPoints()
            if o.side then
                fs:SetPoint("TOPLEFT", map, "TOPRIGHT", 10, -2 - y)
            else
                fs:SetPoint("TOPLEFT", map, "BOTTOMLEFT", (i > half and column + 18 or 6) - out, -6 - y)
            end
            fs:Show()
            y = y + tall[i]
        end
        for i = #tall + 1, #s.side do
            s.side[i]:Hide()
            C.sideLine(frame, s.side[i])
        end
    end

    local function fillUnder(page)
        local sums = { page.count or "" }
        if page.cost then
            sums[#sums + 1] = L("Cost") .. " " .. C.money(page.cost)
        end
        if page.profit then
            local tone = page.profit < 0 and UI.C.bad or UI.C.good
            sums[#sums + 1] = L("Profit") .. " " .. tone .. C.money(page.profit) .. "|r"
        end
        s.sum:SetText(table.concat(sums, "  •  "))
        local list, now = {}, nil
        if page.span then
            list, now = C.spans(page)
        end
        local right = width - 4
        local lower = o.under >= 40 and -(o.under / 2) or 0
        for i = #s.spans, 1, -1 do
            local b, e = s.spans[i], list[i]
            b:SetShown(e ~= nil)
            if e then
                b.value = e[2]
                b.say(e[1])
                b.choose(e[2] == now)
                local wide = widthOf(b) + 20
                b:SetWidth(wide)
                b:ClearAllPoints()
                b:SetPoint("RIGHT", under, "TOPLEFT", right, lower - (lower == 0 and o.under / 2 or o.under / 4))
                right = right - wide - 3
            end
        end
        local switch = C.switch(page)
        s.gold:SetShown(switch ~= nil)
        s.goldLabel:SetShown(switch ~= nil)
        s.sum:ClearAllPoints()
        s.sum:SetPoint("LEFT", under, "TOPLEFT", 6, -(lower == 0 and o.under / 2 or o.under / 4))
        if switch then
            s.gold:SetChecked(switch.on)
            s.goldLabel:SetText((o.wholeGold or lower ~= 0 and page.can) and switch.label or switch.short)
            s.gold:ClearAllPoints()
            s.goldLabel:ClearAllPoints()
            if lower == 0 then
                -- All on one line: the long name only where it fits.
                if widthOf(s.sum) + widthOf(s.goldLabel) + 60 > right then
                    s.goldLabel:SetText(switch.short)
                end
                s.goldLabel:SetPoint("RIGHT", under, "TOPLEFT", right - 10, -o.under / 2)
                s.gold:SetPoint("RIGHT", s.goldLabel, "LEFT", 0, 0)
            else
                if widthOf(s.goldLabel) + 46 > right then
                    s.goldLabel:SetText(switch.short)
                end
                s.gold:SetPoint("LEFT", under, "TOPLEFT", 2, lower - o.under / 4)
                s.goldLabel:SetPoint("LEFT", s.gold, "RIGHT", 0, 0)
            end
        end
    end

    -- The facts of the chosen row on a line, or what stands beside the zones and the servers.
    local function fillFacts(page)
        local out, whole = {}, nil
        -- Those pages have no Time and no gold switch, so their words take that line too.
        local tall = page.box ~= nil and o.under >= 40
        s.facts:SetHeight(o.facts + (tall and o.under / 2 or 0))
        if page.box then
            out[1] = UI.C.white .. page.box.head .. "|r"
            for _, pair in ipairs(page.box.pairs) do
                out[#out + 1] = pair[1] .. ": " .. C.paint(pair[2], pair[3])
            end
            for _, words in ipairs(page.box.lines) do
                out[#out + 1] = words
            end
            whole = table.concat(out, "\n")
        elseif page.on then
            local e = page.on
            if o.place and e.sub and e.sub ~= "" then
                out[1] = e.sub
            end
            if o.short and not e.facts then
                out[#out + 1] = L("Sells at") .. ": " .. C.money(e.ask)
                out[#out + 1] = L("Est./day") .. ": " .. UI.perDay(e.day)
                out[#out + 1] = L("Sale chance") .. ": " .. UI.saleChanceText(e.chance)
            else
                for _, fact in ipairs(page.facts) do
                    out[#out + 1] = fact[1] .. ": " .. C.paint(tostring(fact[2]), fact[3])
                end
            end
        end
        s.about = whole or #out > 0 and table.concat(out, "\n") or nil
        if tall and #out > 3 and o.short then
            table.remove(out, 1) -- the heading stays in the hover
        end
        for i = #out, tall and 5 or #out + 1, -1 do
            out[i] = nil
        end
        s.facts:SetText(table.concat(out, tall and "\n" or "  •  "))
    end

    function s.refresh()
        local page = (o.page or V.page)(s.view)
        s.page = page
        local parent = V.PARENT[s.view] or s.view
        for _, b in ipairs(s.tabs) do
            b.choose(b.view == parent)
        end
        local left = o.tabLeft or 0
        C.spread(s.tabs, frame, left, o.height - (o.tab or 0), width - left, 3, 14)
        local zone = page.map ~= nil
        area:SetShown(not zone)
        under:SetPoint("BOTTOMLEFT", 0, foot + (zone and gap or o.facts + 2 * gap))
        s.facts:SetShown(not zone)
        map:SetShown(zone)
        fillUnder(page)
        if zone then
            fillMap(page)
        else
            for _, fs in ipairs(s.side) do
                fs:Hide()
                C.sideLine(frame, fs)
            end
            fill(page, look)
            fillFacts(page)
        end
        s.say:SetText(page.say)
        local list = {}
        for i, b in ipairs(s.buttons) do
            local spec = page.buttons[i]
            b:SetShown(spec ~= nil)
            if spec then
                b:SetText(spec.label)
                b:SetEnabled(not spec.off)
                list[#list + 1] = b
            end
        end
        local main = s.main()
        if o.setMain then
            o.setMain(main)
        else
            s.mainButton:SetShown(main ~= nil)
            if main then
                s.mainButton:SetText(main.label)
                s.mainButton:SetEnabled(not main.off)
                list[#list + 1] = s.mainButton
            end
        end
        C.spread(list, frame, 0, 0, width, gap)
    end
    return s
end

-- The rows of the Farm tab in the small windows: { name, place, profit, status } of each, the best on top.
function C.shortRow(r, e, on)
    r.id = e.id
    r.icon:SetTexture(C.icon(e))
    r.icon:SetAlpha(e.dim and 0.5 or 1)
    r.mark:SetShown(e == on)
    r.name:SetText(e.name)
    r.place:SetText(e.sub or "")
    if e.kind == "server" then
        r.value:SetText(C.money(e.there))
        r.detail:SetText(e.house or "")
    elseif e.kind == "zone" and not e.profit then
        r.value:SetText(e.best or "")
        r.detail:SetText(C.status(e))
    else
        r.value:SetText(C.profit(e))
        r.detail:SetText(e.status and C.status(e) or "")
    end
    r.units = e.qty and "×" .. C.qty(e) or ""
end
C.widthOf = widthOf
