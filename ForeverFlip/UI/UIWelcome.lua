-- The setup window: five steps on the first opening, after an update and from Settings. Everything
-- chosen here is a draft, a copy of the settings, until Apply settings on the last step. Skip setup,
-- Keep settings, Cancel and the close button leave the settings as they were. Nothing here buys or
-- posts. A player who has not answered the starting settings of Data.START yet has them in the draft,
-- and the window lists what of theirs that changes before Apply settings changes it.
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L, text, button, editbox = S.F, S.U, S.L, S.text, S.button, S.editbox
local R, D = F.Rules, F.Data
local T = UI.theme
local C = T.rgb
local Form = UI.common.form

local WIDTH, HEIGHT, HEAD, RAIL, FOOT = 860.4, 570.7, 58.8, 192.3, 58.8
-- The page right of the rail: its left edge, its top and its size.
local LEFT, TOP, SPAN, DEEP = 212.5, 76.4, 626.9, 417.9
local INSET, RIM = 14.9, 0.9
local LIFT = T.TEXT_LIFT

local STEPS = {
    { "Profile", "Buying and selling", "Trading profile" },
    { "Interface", "Layout and scale", "Interface" },
    { "Limits", "Budgets and prices", "Trading limits" },
    { "Scanning", "Background searches", "Scanning" },
    { "Review", "Check your settings", "Review settings" },
}
-- How the window was opened: the word in its header and the button that leaves without applying.
local MODES = {
    first = { "First setup", "Skip setup" },
    update = { "After update", "Keep settings" },
    manual = { "Setup", "Cancel" },
}
-- The limits of the third step, five for buying and three for selling. For the ones that cap
-- something, 0 allows any amount. `of` is what a percentage is taken of, in the fewest words.
local LIMITS = {
    { "spendShare", cap = true, of = "Of wallet" },
    { "itemShare", cap = true, of = "Incl. stock" },
    { "allMinSure" },
    { "allMaxGold", cap = true, of = "In All" },
    { "spendLimit", cap = true, of = "Starting gold" },
    { "sellMinReturn" },
    { "minPricePercent" },
    { "listingCap", cap = true },
}
local LIMIT = {}
for _, limit in ipairs(LIMITS) do
    LIMIT[limit[1]] = limit
end

-- The settings of Data.START by the page of Settings that has them, called what the page calls them.
-- The ones without a name here have it in Form.SWITCHES or in their number field.
local START_PAGES = {
    {
        "Scanning",
        { "autoScan" },
        { "sniper" },
        { "sniperNoGear" },
        { "learnBrowsing" },
        { "backgroundSearch" },
        { "autoVerify" },
        { "rawScans" },
        { "shareReceive" },
        { "shareAuto" },
        { "shareChannel" },
    },
    {
        "Alerts",
        { "tellAuctions", "Chat lines about my auctions" },
        { "alerts", "Deal notifications" },
        { "alertSound", "Deal sound" },
        { "alertFlash", "Flash the taskbar" },
        { "alertPosition", "Position" },
        { "alertDuration" },
        { "alertRepeatMinutes" },
        { "echo.error", "Errors", "Chat channels" },
        { "echo.deal", "Deals", "Chat channels" },
        { "echo.trade", "Trade", "Chat channels" },
        { "echo.scan", "Scan", "Chat channels" },
        { "soundSold", "Sound for a sale" },
        { "soundOutbid", "Sound when outbid" },
        { "logSound", "Sound for errors" },
    },
    {
        "Interface",
        { "openSimple", "Start in" },
        { "startTab", "Expert starting tab" },
        { "openPage", "Start page" },
    },
    {
        "Tooltips",
        { "tooltipMode", "Forever Flip lines" },
        { "tooltipSelling", "Selling" },
        { "tooltipRecommendation", "Recommendation" },
        { "tooltipDemand", "Demand" },
        { "tooltipChart", "Price history line" },
        { "tooltipHeading", "Faction heading" },
        { "tooltipTimes", "Best and worst time" },
        { "tooltipReferences", "References" },
        { "tooltipWarnings", "Warnings" },
        { "tooltipStock", "Your stock" },
    },
    {
        "Data",
        { "trace", "Trace searches, checks and slow moments" },
        { "dev", "DEV mode" },
    },
}
local START_VALUES = {
    -- "Left" is already the word for what is left of something in the translations.
    alertPosition = { LEFT = "Left side", TOP = "Top", BOTTOM = "Bottom", RIGHT = "Right", MANUAL = "Manual" },
    openSimple = { [true] = "Simple", [false] = "Expert" },
    startTab = { buy = "Buy", codex = "Forever Flip" },
    openPage = { last = "Last", ["deals:all"] = "Deals", shop = "Shopping list", ["sell:sale"] = "Selling" },
    tooltipMode = { off = "Off", shift = "Only with Shift", always = "Always" },
}

local TINT = { 0.137, 0.136, 0.21 }
local DONE = { fill = { 0.137, 0.188, 0.145 }, line = { 0.263, 0.337, 0.271 } }
local DANGER = {
    fill = { 0.145, 0.098, 0.118 },
    line = { 0.51, 0.227, 0.294 },
    ink = { 1, 0.584, 0.651 },
    onFill = { 0.251, 0.122, 0.161 },
    onLine = { 1, 0.451, 0.545 },
    onMark = { 0.643, 0.192, 0.271 },
}
local EMPTY_MARK = { 0.337, 0.333, 0.376 }
local SEGMENT = { inset = 3.5, height = 25.1, gap = 1.9, pad = 21, frame = 32.2, size = 11.4 }
local UNIT = { inset = 2.6, height = 21.1, gap = 0.9, pad = 15.8, frame = 26.3, size = 10.5 }

local w -- the window, once it is made
-- Its text is set while it is built, so each language has a window of its own, made when it is first
-- asked for. `switching` tells a window that gives way to the other language from one that closes.
local windows, switching = {}, false
local speak

-- Words -------------------------------------------------------------------------------------
local function words(owner, font, value, justify)
    local fs = text(owner, "GameFontHighlightSmall")
    fs:SetFontObject(font)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    fs:SetText(value or "")
    return fs
end
local function nameFont()
    return T.text("ForeverFlipSetupName", 12.3, C.white)
end
local function noteFont()
    return T.text("ForeverFlipSetupNote", 10.5, C.muted)
end
local function lineFont()
    return T.text("ForeverFlipSetupLine", 11.4, C.soft)
end
local function linkFont()
    return T.text("ForeverFlipSetupLink", 11.4, C.word)
end
local function headFont()
    return T.heading("ForeverFlipCardHead", 10.1, C.word)
end

local function ink(fs, color)
    fs:SetTextColor(color[1], color[2], color[3])
end
local function tint(texture, color)
    texture:SetVertexColor(color[1], color[2], color[3])
end

local function icon(owner, name, side, color)
    local t = owner:CreateTexture(nil, "ARTWORK")
    t.ff = true
    T.asset(t, "icon-" .. name, side, math.floor(side + 0.5))
    tint(t, color or C.white)
    return t
end

local function width(fs)
    return tonumber((fs:GetStringWidth())) or 0
end

-- Violet words that lead somewhere, a chevron after them or, with `spread`, at the button's right end.
local function link(parent, caption, spread, click, bold)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(24.6)
    local label = words(b, bold and T.strong("ForeverFlipSetupEdit", 11.4, C.word) or linkFont(), L(caption))
    label:SetPoint("LEFT", 0, LIFT)
    local mark = icon(b, "chevron-right", 13.2, C.word)
    if spread then
        mark:SetPoint("RIGHT", 0, 0)
    else
        mark:SetPoint("LEFT", label, "RIGHT", 4.4, -LIFT)
    end
    function b.say(value)
        label:SetText(value)
        if not spread then
            b:SetWidth(width(label) + 17.6)
        end
    end
    b.say(L(caption))
    local function light(on)
        ink(label, on and C.white or C.word)
        tint(mark, on and C.white or C.word)
    end
    b:SetScript("OnEnter", function()
        light(true)
    end)
    b:SetScript("OnLeave", function()
        light(false)
    end)
    b:SetScript("OnClick", function()
        F.Engine.input()
        click()
    end)
    return b
end

-- The draft ---------------------------------------------------------------------------------
-- What a limit says: the caps that are off let any amount through, the other limits do nothing.
local function shown(key, unit, value)
    local f = R.field(key)
    if value == 0 or f.none ~= nil and value == f.none then
        return L(LIMIT[key] and LIMIT[key].cap and "Unlimited" or "Off")
    end
    return R.show(key, unit, value)
end
local function drafted(key)
    return shown(key, R.unit(w.draft, key), w.draft[key])
end

-- The profile whose numbers the limits start from, and one of its limits.
local function defaults()
    return Form.preset(w.choice.plan or "balanced")
end
local function changed(key)
    local values, units = defaults()
    return not R.matches(w.draft, { [key] = values[key] }, units)
end
local function limitsChanged()
    for _, limit in ipairs(LIMITS) do
        if changed(limit[1]) then
            return true
        end
    end
    return false
end

local function choosePlan(name)
    if w.choice.plan == name and not limitsChanged() then
        return
    end
    local values, units = Form.preset(name)
    R.apply(w.draft, values, units)
    w.draft.profileLimits = values.profileLimits == nil and true or values.profileLimits
    w.choice.plan = name
    w.loadBoxes()
    w.refreshPage()
end

local function restoreLimits()
    local values, units = defaults()
    local own = {}
    for _, limit in ipairs(LIMITS) do
        own[limit[1]] = values[limit[1]]
    end
    R.apply(w.draft, own, units)
    w.loadBoxes()
    w.refreshPage()
end

-- What of the player's own settings Apply would bring to the new defaults, as the draft stands now.
local function startChanges()
    return w.choice.offered and D.startChanges(F.db.settings, w.draft) or {}
end

local function startWord(key, value)
    if R.FIELDS[key] then
        return R.show(key, "exact", value)
    end
    local list = START_VALUES[key]
    return L(list and list[value] or type(value) == "string" and value or value and "On" or "Off")
end

-- Panels and rows ---------------------------------------------------------------------------
-- A panel across the page, `top` under the window's edge: a heading `tall` high and rows of `row`.
local function panel(page, title, symbol, top, tall, row)
    local p = CreateFrame("Frame", nil, page)
    p:SetPoint("TOPLEFT", w, "TOPLEFT", LEFT, -top)
    p:SetWidth(SPAN)
    T.panel(p, C.panel, C.line)
    p.symbol = icon(p, symbol, 14, C.word)
    p.symbol:SetPoint("LEFT", p, "TOPLEFT", INSET, -(RIM + tall / 2))
    p.title = words(p, headFont(), T.caps(L(title)))
    p.title:SetPoint("LEFT", p, "TOPLEFT", 36.8, -(RIM + tall / 2) + LIFT)
    local depth = RIM + tall
    p:SetHeight(depth + RIM)
    -- The next row, a hairline over it; its height and what stands at its right end are the caller's.
    function p.line(height, left, right)
        local rule = T.rect(p, "ARTWORK", 0, C.rule)
        rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", left or INSET, -depth)
        rule:SetPoint("TOPRIGHT", right or -INSET, -depth)
        local mid = -(depth + height / 2 + RIM / 2)
        depth = depth + height
        p:SetHeight(depth + RIM)
        return mid
    end
    function p.row(label, note)
        local r = { mid = p.line(row), label = label }
        r.name = words(p, nameFont(), L(label))
        r.note = note and words(p, noteFont(), L(note))
        local spread = row < 40 and { 7, -8.4 } or { 7.9, -9.3 }
        -- `last`: the leftmost control, which the words end before.
        function r.fit(last)
            for i, fs in pairs({ r.name, r.note }) do
                local y = r.note and spread[i] or 0
                fs:ClearAllPoints()
                fs:SetPoint("LEFT", p, "TOPLEFT", INSET, r.mid + y + LIFT)
                fs:SetPoint("RIGHT", last, "LEFT", -10, y)
            end
        end
        function r.say(value, color)
            r.note:SetText(value)
            ink(r.note, color or C.muted)
        end
        return r
    end
    return p
end

-- Choices of one drafted setting: { caption, value }. `read` and `write` where it is not one key.
local function choiceRow(p, label, note, items, key, read, write)
    local r = p.row(label, note)
    local g
    g = UI.common.segments(p, items, function(value)
        if g.value == value then
            return
        end
        if write then
            write(value)
        else
            w.draft[key] = value
        end
        w.refreshPage()
    end, SEGMENT)
    g:SetPoint("RIGHT", p, "TOPRIGHT", -INSET, r.mid)
    r.fit(g)
    w.syncs[#w.syncs + 1] = function()
        g.show(read())
    end
    return g
end

-- A switch of one drafted setting. The ones that need the background search pause without it.
local function switchRow(p, key, label, note, paused)
    local r = p.row(label, note)
    local box = UI.common.switch(p, false)
    box:SetPoint("RIGHT", p, "TOPRIGHT", -INSET - 0.9, r.mid)
    r.fit(box)
    box.setting, box.row = key, r
    box:SetScript("OnClick", function(self)
        F.Engine.input()
        w.draft[key] = self:GetChecked() and true or false
        w.refreshPage()
    end)
    w.switches[key] = box
    w.syncs[#w.syncs + 1] = function()
        local off = paused and not w.draft.backgroundSearch
        box:SetChecked(w.draft[key] and true or false)
        box:SetEnabled(not off)
        ink(r.name, off and C.muted or C.white)
        r.say(L(off and "Paused while background search is off" or note))
    end
    return box
end

-- A number of the draft: its unit, percent or exact, and the box.
local function field(p, key)
    local limit = LIMIT[key]
    local r = p.row(R.field(key).label, "")
    local e = editbox(p, 115.9)
    e:SetSize(115.9, 27.2)
    local surface = rawget(e, "ffField")
    if surface then
        surface.m:ClearAllPoints()
        surface.m:SetAllPoints(e)
    end
    e:SetFontObject(T.mono("ForeverFlipSettingValue", 11.4, C.word))
    e:SetJustifyH("RIGHT")
    if e.SetTextInsets then
        e:SetTextInsets(6, 7, 0, 0)
    end
    e:SetPoint("RIGHT", p, "TOPRIGHT", -INSET, r.mid)
    e.field, e.draft = { key, R.field(key).label }, w.draft
    local default = limit and words(p, T.text("ForeverFlipSetupDefault", 10.5, C.word), "", "RIGHT")

    local function hintText()
        local value = w.draft[key]
        if limit and (value == 0 or value == R.field(key).none) then
            return L(limit.cap and "No limit" or "Off")
        elseif not limit then
            local most = UI.uiScaleLimit()
            return e.unit == "percent" and string.format("70–%d%%", most) or string.format("0.7–%.1f×", most / 100)
        end
        local worth = limit.of and e.unit == "percent" and Form.worth(e)
        if worth then
            return L(limit.of) .. " · " .. worth
        end
        return (Form.note(e):gsub(" · .*$", ""))
    end
    local function say(bad)
        r.say(bad and R.range(key, e.unit) or hintText(), bad and C.red or C.muted)
        if default then
            local values, units = defaults()
            local moved = not bad and changed(key)
            default:SetText(
                moved and L("Default") .. " · " .. shown(key, units and units[key] or R.field(key).native, values[key])
                    or ""
            )
        end
    end
    -- Takes over what is typed: a number that cannot be read leaves the last good one in the draft.
    local function take()
        local state, value = Form.read(e)
        e.wrong = state == "bad"
        if state == "same" then
            value = e.savedValue
        end
        if value ~= nil and not e.wrong then
            local unit = state == "same" and e.savedUnit or e.unit
            if limit then
                R.apply(w.draft, { [key] = value }, { [key] = unit })
            else
                w.draft[key] = value
                w.draft.settingsUnits[key] = unit
            end
        end
        T.fieldOutline(e, e.wrong and C.red or nil)
        ink(e, e.wrong and C.red or C.word)
        say(e.wrong)
        w.limitStatus()
    end
    e.changed = take
    e:SetScript("OnTextChanged", function()
        e.paintUnit()
        take()
    end)
    local group, units = UI.common.unitGroup(p, e, UNIT)
    group:SetPoint("RIGHT", e, "LEFT", -5.3, 0)
    if default then
        default:SetPoint("RIGHT", group, "LEFT", -12, LIFT)
        r.fit(default)
    else
        r.fit(group)
    end
    function e.pause(on)
        e:SetEnabled(not on)
        e:SetAlpha(on and 0.5 or 1)
        units.percent:SetEnabled(not on)
        units.exact:SetEnabled(not on)
        ink(r.name, on and C.muted or C.white)
        if on then
            r.say(L("Set by Pixel Perfect"))
        else
            say(e.wrong)
        end
    end
    function e.reload()
        e.draft = w.draft
        Form.load(e)
        take()
    end
    -- Tab walks the numbers of the step, Shift-Tab back.
    e:SetScript("OnTabPressed", function()
        local step = IsShiftKeyDown and IsShiftKeyDown() and -1 or 1
        local at = 0
        for i, other in ipairs(w.boxes) do
            at = other == e and i or at
        end
        for i = 1, #w.boxes - 1 do
            local other = w.boxes[(at - 1 + step * i) % #w.boxes + 1]
            if other:IsVisible() then
                other:SetFocus()
                other:HighlightText()
                return
            end
        end
    end)
    e.row = r
    w.boxes[#w.boxes + 1], w.boxOf[key] = e, e
    return e
end

-- Steps -------------------------------------------------------------------------------------
-- The mark of a profile card: an empty ring, and a filled one with a tick when it is chosen.
local function roundMark(owner)
    local fill = T.dot(owner, 15.8, C.blueA)
    fill:SetPoint("CENTER", owner, "RIGHT", -22.1, 0)
    local ring = icon(owner, "circle", 17.2)
    ring:SetDrawLayer("OVERLAY", 1)
    ring:SetPoint("CENTER", fill)
    local tick = icon(owner, "check", 11.4, C.white)
    tick:SetDrawLayer("OVERLAY", 2)
    tick:SetPoint("CENTER", fill)
    return function(on, ground, line)
        fill:SetShown(on)
        tick:SetShown(on)
        fill:SetVertexColor(ground[1], ground[2], ground[3])
        tint(ring, on and line or EMPTY_MARK)
    end
end

-- The chosen card darkens to its right end. The strip at the end stops over the cut corner and three
-- short steps follow the cut.
local function fade(owner, wide)
    local parts = {}
    local tail = 8 / wide
    for i = 1, 2 do
        local t = T.rect(owner, "BACKGROUND", 3, TINT)
        t:SetPoint("TOPLEFT", owner, i == 1 and "TOPLEFT" or "TOPRIGHT", i == 1 and 8 or -8, -1)
        t:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", i == 1 and -8 or -1, i == 1 and 1 or 9)
        local from, to = i == 1 and 0 or 1 - tail, i == 1 and 1 - tail or 1
        if t.SetGradient and CreateColor then
            t:SetColorTexture(1, 1, 1, 1)
            t:SetGradient(
                "HORIZONTAL",
                CreateColor(TINT[1], TINT[2], TINT[3], from),
                CreateColor(TINT[1], TINT[2], TINT[3], to)
            )
        else
            t:SetAlpha(0)
        end
        parts[i] = t
    end
    for step = 1, 3 do
        local t = T.rect(owner, "BACKGROUND", 3, TINT)
        t:SetPoint("BOTTOMLEFT", owner, "BOTTOMRIGHT", -8, 1 + 2 * step)
        t:SetSize(2 * step, 2)
        parts[2 + step] = t
    end
    return function(on)
        for _, t in ipairs(parts) do
            t:SetShown(on)
        end
    end
end

local function profileCard(page, name)
    local spec, danger = Form.PRESETS[name], name == "allDeals"
    local b = CreateFrame("Button", nil, page)
    b.preset = name
    if b.RegisterForClicks then
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    local plate = T.box(b, "BACKGROUND", 0, "panel")
    local shade = not danger and fade(b, 313.5)
    local hover = T.rect(b, "HIGHLIGHT", 0, C.white, 0.04)
    hover:SetPoint("TOPLEFT", 6, -1)
    hover:SetPoint("BOTTOMRIGHT", -6, 1)
    local symbol = icon(b, spec.icon, 20.2)
    symbol:SetPoint("LEFT", 18.4, 0)
    local label = words(b, T.strong("ForeverFlipSetupProfile", 14, C.white), L(UI.PRESET_LABELS[name]))
    label:SetPoint("LEFT", 52.6, 9.5 + LIFT)
    local about = words(b, T.text("ForeverFlipSetupAbout", 11.4, C.muted), L(spec.about))
    about:SetPoint("LEFT", 52.6, -10.8 + LIFT)
    about:SetPoint("RIGHT", -39, -10.8 + LIFT)
    if name == "balanced" then
        local first = words(b, T.text("ForeverFlipSetupFirst", 9.7, C.word), L("Default"))
        first:SetPoint("LEFT", label, "RIGHT", 8.8, -0.3)
    end
    local mark = roundMark(b)
    function b.select(on)
        plate:set(on and "card-on" or "panel")
        if shade then
            shade(on and not T.warcraft)
        end
        if danger then
            local fill, line = on and DANGER.onFill or DANGER.fill, on and DANGER.onLine or DANGER.line
            plate:tone(fill, line)
        end
        tint(symbol, danger and DANGER.ink or on and C.word or C.soft)
        ink(label, danger and DANGER.ink or C.white)
        ink(about, danger and DANGER.ink or on and C.white or C.muted)
        mark(on, danger and DANGER.onMark or C.blueA, danger and DANGER.onLine or C.blue)
        b.selected = on
    end
    b:SetScript("OnClick", function(_, mouse)
        F.Engine.input()
        if mouse == "RightButton" then
            UI.showWhy(name)
        else
            choosePlan(name)
        end
    end)
    b:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L(UI.PRESET_LABELS[name]), 1, 0.82, 0, 1, true)
            GameTooltip:AddLine(UI.presetTip(name), 1, 1, 1, true)
            UI.tipShow(GameTooltip)
        end
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return b
end

-- What the chosen profile sets, beside the cards. Its eleven rows share the panel's height.
local SUMMARY = {
    { "Buying", "shopping-cart" },
    { "Resale return", key = "minROI" },
    { "Minimum Sure", key = "allMinSure" },
    { "Deal cap", key = "allMaxGold" },
    { "Visit budget", key = "spendLimit" },
    { "Selling", "coins" },
    { "Min. profit", key = "sellMinReturn" },
    { "Price floor", key = "minPricePercent" },
    { "Listing cap", key = "listingCap" },
}
local function summaryPanel(page)
    local p = CreateFrame("Frame", nil, page)
    p:SetPoint("BOTTOMRIGHT", w, "TOPLEFT", LEFT + SPAN, -(TOP + DEEP))
    p:SetWidth(295.8)
    T.panel(p, C.panel, C.line)
    local symbol = icon(p, "layers", 16.7, C.word)
    p.title = words(p, T.strong("ForeverFlipSetupSummary", 14.9, C.white))
    local rows, rules = {}, {}
    for i = 1, 3 do
        rules[i] = T.rect(p, "ARTWORK", 0, C.rule)
        rules[i]:SetHeight(1)
    end
    for i, spec in ipairs(SUMMARY) do
        local r = { spec = spec }
        if spec.key then
            r.name = words(p, lineFont(), L(spec[1]))
            r.value = words(p, T.figure("ForeverFlipSetupNumber", 11.4, C.white), "", "RIGHT")
        else
            r.symbol = icon(p, spec[2], 14, C.word)
            r.name = words(p, headFont(), T.caps(L(spec[1])))
        end
        rows[i] = r
    end
    p.edit = link(p, "Edit limits", true, function()
        w.go(3)
    end)
    function p.layout(height)
        p:SetHeight(height)
        local unit = (height - 2 * RIM) / 11.5
        local function rule(i, depth)
            rules[i]:SetPoint("TOPLEFT", 16.7, -depth)
            rules[i]:SetPoint("TOPRIGHT", -16.7, -depth)
        end
        local depth = RIM + 1.35 * unit
        symbol:SetPoint("LEFT", p, "TOPLEFT", 16.7, -(RIM + 0.675 * unit))
        p.title:SetPoint("LEFT", p, "TOPLEFT", 41.3, -(RIM + 0.675 * unit) + LIFT)
        p.title:SetPoint("RIGHT", p, "TOPRIGHT", -16.7, -(RIM + 0.675 * unit) + LIFT)
        rule(1, depth)
        for i, r in ipairs(rows) do
            local mid = -(depth + unit / 2)
            if r.symbol then
                r.symbol:SetPoint("LEFT", p, "TOPLEFT", 16.7, mid)
                r.name:SetPoint("LEFT", p, "TOPLEFT", 38.7, mid + LIFT)
                if i > 1 then
                    rule(2, depth)
                end
            else
                r.value:SetPoint("RIGHT", p, "TOPRIGHT", -16.7, mid + LIFT)
                r.name:SetPoint("LEFT", p, "TOPLEFT", 16.7, mid + LIFT)
                r.name:SetPoint("RIGHT", r.value, "LEFT", -8, 0)
            end
            depth = depth + unit
        end
        rule(3, depth)
        p.edit:SetPoint("LEFT", p, "TOPLEFT", 16.7, -(depth + 0.575 * unit))
        p.edit:SetPoint("RIGHT", p, "TOPRIGHT", -16.7, -(depth + 0.575 * unit))
    end
    function p.refresh()
        local custom = w.choice.plan and limitsChanged()
        local spec = w.choice.plan and Form.PRESETS[w.choice.plan]
        T.asset(symbol, "icon-" .. (spec and spec.icon or "settings"), 16.7, 17)
        tint(symbol, C.word)
        p.title:SetText(
            custom and L("Custom limits") or w.choice.plan and Form.presetName(w.choice.plan) or L("Current settings")
        )
        for _, r in ipairs(rows) do
            if r.value then
                r.value:SetText(drafted(r.spec.key))
            end
        end
    end
    return p
end

local function profileStep(page)
    w.presetCards = {}
    for i, name in ipairs(UI.PRESET_ORDER) do
        w.presetCards[i] = profileCard(page, name)
    end
    w.summary = summaryPanel(page)
    -- One line across the page; a click opens all of it.
    local function headline(symbol, caption, open)
        local b = CreateFrame("Button", nil, page)
        b:SetSize(SPAN, 33)
        local ground = T.rect(b, "BACKGROUND", 0, T.warcraft and C.panel2 or TINT)
        ground:SetAllPoints()
        local bar = T.rect(b, "BORDER", 0, C.blue)
        bar:SetPoint("TOPLEFT")
        bar:SetPoint("BOTTOMLEFT")
        bar:SetWidth(1.8)
        icon(b, symbol, 14.9, C.word):SetPoint("LEFT", 12.3, 0)
        b.more = link(b, caption, false, open)
        b.more:SetPoint("RIGHT", -11, 0)
        b.line = words(b, T.text("ForeverFlipSetupNews", 11.4, C.white))
        b.line:SetPoint("LEFT", 36, LIFT)
        b.line:SetPoint("RIGHT", b.more, "LEFT", -14, LIFT)
        b:SetScript("OnClick", function()
            F.Engine.input()
            open()
        end)
        return b
    end
    local news = headline("sparkles", "What's new", function()
        w.showNotes(true)
    end)
    local change = headline("settings", "See what changes", function()
        w.showChanges(true)
    end)
    w.news, w.newsButton, w.changeNote, w.changeButton = news, news.more, change, change.more
    function page.layout()
        local count = #startChanges()
        change:SetShown(count > 0)
        change.line:SetText(string.format(L("New default settings: %d of yours will change"), count))
        local top = TOP
        for _, b in ipairs({ news, change }) do
            if b:IsShown() then
                b:SetPoint("TOPLEFT", w, "TOPLEFT", LEFT, -top)
                top = top + 40
            end
        end
        top = top > TOP and top + 5.2 or top
        local height = TOP + DEEP - top
        local tall = (height - 4 * 7) / 5
        for i, card in ipairs(w.presetCards) do
            card:SetSize(313.5, tall)
            card:SetPoint("TOPLEFT", w, "TOPLEFT", LEFT, -(top + (i - 1) * (tall + 7)))
        end
        w.summary.layout(height)
    end
    function page.refresh()
        page.layout()
        for _, card in ipairs(w.presetCards) do
            card.select(card.preset == w.choice.plan)
        end
        w.summary.refresh()
    end
end

local function interfaceStep(page)
    local look = panel(page, "Appearance", "layout-grid", TOP, 34.2, 41.5)
    local style = choiceRow(
        look,
        "Interface",
        "Applies after /reload",
        { { "Modern", "modern" }, { "Warcraft", "warcraft" }, { "Classic 3.5", "classic" } },
        nil,
        function()
            return w.choice.style or UI.common.interfaceStyle()
        end,
        function(value)
            w.choice.style = value
        end
    )
    w.modernChoice, w.warcraftChoice, w.classicChoice = style.buttons[1], style.buttons[2], style.buttons[3]
    local space = choiceRow(
        look,
        "Workspace",
        "Simple shows deals and one Buy button beside the auction house",
        { { "Expert", "expert" }, { "Simple", "simple" } },
        nil,
        function()
            return w.draft.openSimple and "simple" or "expert"
        end,
        function(value)
            w.draft.openSimple = value == "simple"
        end
    )
    w.expertChoice, w.simpleChoice = space.buttons[1], space.buttons[2]
    w.moneyChoice = choiceRow(
        look,
        "Money",
        nil,
        { { "Coins", "coins" }, { "Letters", "letters" }, { "Short", "short" } },
        "moneyStyle",
        function()
            return w.draft.moneyStyle or "coins"
        end
    )
    switchRow(look, "compactRows", "Compact rows", "Smaller icons and less space between items")

    local scale = panel(page, "UI scale", "monitor", TOP + 214.3, 34.2, 41.5)
    w.scaleMode = choiceRow(
        scale,
        "Scale mode",
        nil,
        { { "Manual", false }, { "Pixel Perfect", true } },
        "pixelPerfect",
        function()
            return w.draft.pixelPerfect == true
        end
    )
    local box = field(scale, "uiScalePercent")
    w.syncs[#w.syncs + 1] = function()
        box.pause(w.draft.pixelPerfect == true)
    end
    w.textChoice = choiceRow(
        scale,
        "Text size",
        nil,
        { { "Small", "small" }, { "Normal", "normal" }, { "Large", "large" } },
        "textSize",
        function()
            return w.draft.textSize or "normal"
        end
    )
    switchRow(scale, "reduceMotion", "Reduce motion", "Turn off interface animations")
end

local function limitStep(page)
    local mid = -83.4
    local symbol = icon(page, "layers", 13.2, C.word)
    symbol:SetPoint("LEFT", w, "TOPLEFT", LEFT, mid)
    local name = words(page, T.strong("ForeverFlipSetupPlan", 12.3, C.white))
    name:SetPoint("LEFT", w, "TOPLEFT", 233.5, mid + LIFT)
    local status = words(page, T.text("ForeverFlipSetupStatus", 11.4, C.white))
    status:SetPoint("LEFT", name, "RIGHT", 7.9, 0)
    local reset = button(page, "Restore defaults", 60, restoreLimits)
    reset.ffSize, reset.labelHeight, reset.labelPad = 10.5, 24.6, 43.9
    T.variant(reset, "plain", true)
    T.buttonIcon(reset, "refresh-cw", C.word)
    reset.ffIcon:SetSize(13.2, 13.2)
    reset.fitWidth()
    reset:SetPoint("RIGHT", w, "TOPLEFT", LEFT + SPAN, mid)
    w.resetLimits, w.limitName, w.limitState = reset, name, status

    local buy = panel(page, "Buying", "shopping-cart", 104.5, 29.9, 39.5)
    local wallet = words(buy, noteFont(), "", "RIGHT")
    wallet:SetPoint("RIGHT", buy, "TOPRIGHT", -INSET, -15.8 + LIFT)
    local sell = panel(page, "Selling", "coins", 342.4, 29.9, 39.5)
    for i, limit in ipairs(LIMITS) do
        field(i <= 5 and buy or sell, limit[1])
    end
    -- Written on every typed letter as well, so it does not wait for the page.
    function w.limitStatus()
        local plan = w.choice.plan or "balanced"
        local spec, custom = Form.PRESETS[plan], limitsChanged()
        T.asset(symbol, "icon-" .. (spec and spec.icon or "layers"), 13.2, 13)
        tint(symbol, C.word)
        name:SetText(Form.presetName(plan))
        ink(name, plan == "allDeals" and DANGER.ink or C.white)
        status:SetText("· " .. L(custom and "Custom limits" or "Defaults"))
    end
    function page.refresh()
        wallet:SetText(L("Wallet") .. " · " .. Form.noteMoney(F.Engine.wallet()))
        w.limitStatus()
    end
end

local function scanStep(page)
    local work = panel(page, "Background work", "refresh-cw", 72.9, 29.9, 43)
    switchRow(work, "backgroundSearch", "Search in the background", "Turn off to search only when you click")
    switchRow(work, "autoVerify", "Check deals automatically", "One search per second", true)
    switchRow(
        work,
        "autoScan",
        "Repeat full scans while the auction house is open",
        "Refresh prices between visits to Deals",
        true
    )
    switchRow(work, "sniper", "Sniper between scans", "Recheck items close to a deal", true)
    local history = panel(page, "Price history", "database", 285.3, 29.9, 43)
    switchRow(history, "learnBrowsing", "Learn from my searches", "Use manual Buy-tab searches to update prices")
    switchRow(history, "rawScans", "Keep scans for Forever Flip Sync", "Keep full scans for community data")
    local notices = panel(page, "Auction notices", "bell", 411.8, 29.9, 43)
    switchRow(notices, "alerts", "Deal notifications", "Banner, sound and chat entry")
end

local MONEY_WORDS = { coins = "Coins", letters = "Letters", short = "Short" }
local SIZE_WORDS = { small = "Small", normal = "Normal", large = "Large" }
local LOOK_WORDS = { modern = "Modern", warcraft = "Warcraft", classic = "Classic 3.5" }
local function reviewStep(page)
    local readers = {}
    -- Pairs of a name and its value, two to a line.
    local function review(title, symbol, top, edit, step, pairsOf)
        local p = panel(page, title, symbol, top, 30.7, 26.3)
        local b = link(p, edit, false, function()
            w.go(step)
        end, true)
        b:SetPoint("RIGHT", p, "TOPRIGHT", -INSET, -16.3)
        local mid
        for i, pair in ipairs(pairsOf) do
            local second = i % 2 == 0
            local from, to = second and 328.3 or INSET, second and SPAN - INSET or 298.5
            if second then
                local rule = T.rect(p, "ARTWORK", 0, C.rule)
                rule:SetHeight(1)
                rule:SetPoint("TOPLEFT", from, mid + 26.3 / 2 + RIM / 2)
                rule:SetPoint("TOPRIGHT", -INSET, mid + 26.3 / 2 + RIM / 2)
            else
                mid = p.line(26.3, from, to - SPAN)
            end
            local value = words(p, T.strong("ForeverFlipSetupValue", 11.4, C.white), "", "RIGHT")
            value:SetPoint("RIGHT", p, "TOPLEFT", to, mid + LIFT)
            local label = words(p, lineFont(), L(pair[1]))
            label:SetPoint("LEFT", p, "TOPLEFT", from, mid + LIFT)
            label:SetPoint("RIGHT", value, "LEFT", -7, 0)
            readers[#readers + 1] = function()
                value:SetText(pair[2]())
            end
        end
        return p
    end
    local function limit(label, key)
        return {
            label,
            function()
                return drafted(key)
            end,
        }
    end
    local function switched(label, key, needsBackground)
        return {
            label,
            function()
                if needsBackground and not w.draft.backgroundSearch then
                    return L("Paused")
                end
                return L(w.draft[key] and "On" or "Off")
            end,
        }
    end
    local function chosen(label, key, list, default)
        return {
            label,
            function()
                return L(list[w.draft[key] or default] or "Custom")
            end,
        }
    end
    local trade = review("Balanced", "layers", TOP, "Edit limits", 3, {
        limit("One deal", "spendShare"),
        limit("One item", "itemShare"),
        limit("Deal cap in All", "allMaxGold"),
        limit("Visit budget", "spendLimit"),
        limit("Minimum Sure", "allMinSure"),
        limit("Listing cap", "listingCap"),
        limit("Min. profit", "sellMinReturn"),
        limit("Price floor", "minPricePercent"),
    })
    review("Interface", "layout-grid", 226.5, "Edit", 2, {
        {
            "Layout",
            function()
                local space = w.draft.openSimple and "Simple" or "Expert"
                return L(LOOK_WORDS[w.choice.style or UI.common.interfaceStyle()]) .. " · " .. L(space)
            end,
        },
        chosen("Money", "moneyStyle", MONEY_WORDS, "coins"),
        {
            "Scale",
            function()
                if w.draft.pixelPerfect == true then
                    return L("Pixel Perfect")
                end
                return R.show(
                    "uiScalePercent",
                    R.unit(w.draft, "uiScalePercent"),
                    tonumber(w.draft.uiScalePercent) or 100
                )
            end,
        },
        chosen("Text size", "textSize", SIZE_WORDS, "normal"),
        switched("Compact rows", "compactRows"),
        switched("Reduce motion", "reduceMotion"),
    })
    review("Scanning", "search", 350.3, "Edit", 4, {
        switched("Background", "backgroundSearch"),
        switched("Deal checks", "autoVerify", true),
        switched("Repeat scans", "autoScan", true),
        switched("Sniper", "sniper", true),
        switched("Learn prices", "learnBrowsing"),
        switched("Keep scans", "rawScans"),
        switched("Deal alerts", "alerts"),
    })
    w.reviewTitle = trade.title
    function page.refresh()
        local title = w.choice.plan and Form.presetName(w.choice.plan) or L("Custom")
        if w.choice.plan and limitsChanged() then
            title = title .. " · " .. L("Custom")
        end
        trade.title:SetText(T.caps(title))
        for _, read in ipairs(readers) do
            read()
        end
    end
end

-- A page over the step that opened it, with a link back to the step.
local function overPage(symbol, caption)
    local p = CreateFrame("Frame", nil, w)
    p:SetPoint("TOPLEFT", LEFT, -TOP)
    p:SetSize(SPAN, DEEP)
    p:Hide()
    T.panel(p, C.panel, C.line)
    icon(p, symbol, 14, C.word):SetPoint("LEFT", p, "TOPLEFT", INSET, -18)
    local title = words(p, headFont(), T.caps(L(caption)))
    title:SetPoint("LEFT", p, "TOPLEFT", 36.8, -18 + LIFT)
    p.back = link(p, "Back to setup", false, function()
        w.showOver()
    end)
    p.back:SetPoint("RIGHT", p, "TOPRIGHT", -INSET, -18)
    local rule = T.rect(p, "ARTWORK", 0, C.rule)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", INSET, -35)
    rule:SetPoint("TOPRIGHT", -INSET, -35)
    return p
end

-- The settings Apply brings to the new defaults: the page of Settings, the name, what the player has
-- and what it becomes. A dozen lines take the whole width, more of them two columns.
local function changesPage()
    local p = overPage("settings", "Your settings that will change")
    local about = words(p, T.text("ForeverFlipSetupNews", 11.4, C.white))
    about:SetWordWrap(true)
    about:SetJustifyV("TOP")
    about:SetSpacing(3)
    about:SetWidth(SPAN - 2 * INSET)
    about:SetPoint("TOPLEFT", INSET, -45)
    local FIRST, ROOM = 84, DEEP - 84 - 8
    local names = {}
    for _, page in ipairs(START_PAGES) do
        for i = 2, #page do
            local key, name, card = unpack(page[i])
            name = name or Form.SWITCHES[key] and Form.SWITCHES[key][1] or R.field(key).label
            names[key] = card and L(card) .. " · " .. L(name) or L(name)
        end
    end
    w.changes, w.changeLines = p, {}
    local function lineAt(i)
        local line = w.changeLines[i]
        if not line then
            line = { rule = T.rect(p, "ARTWORK", 0, C.rule), mark = icon(p, "chevron-right", 11.4, C.muted) }
            line.name = words(p, lineFont())
            line.now = words(p, noteFont(), "", "RIGHT")
            line.after = words(p, T.strong("ForeverFlipSetupValue", 11.4, C.white), "", "RIGHT")
            line.rule:SetHeight(1)
            line.mark:SetPoint("RIGHT", line.after, "LEFT", -4, -LIFT)
            line.now:SetPoint("RIGHT", line.mark, "LEFT", -4, LIFT)
            w.changeLines[i] = line
        end
        return line
    end
    local function fill()
        local found, total = {}, 0
        for _, change in ipairs(startChanges()) do
            found[change[1]], total = change, total + 1
        end
        local rows, pages = {}, 0
        for _, page in ipairs(START_PAGES) do
            local head = false
            for i = 2, #page do
                local change = found[page[i][1]]
                if change then
                    pages = pages + (head and 0 or 1)
                    head = true
                    rows[#rows + 1] = { page = page[1], change = change }
                end
            end
        end
        -- The lines of each column, a page's name before its first one and again after the break.
        local wide = total + pages <= 12
        local most = wide and 12 or math.ceil((total + pages + 1) / 2)
        local columns, at, last = { {}, {} }, 1, nil
        for _, row in ipairs(rows) do
            local need = row.page == last and 1 or 2
            if at == 1 and #columns[1] + need > most then
                at, last = 2, nil
            end
            local column = columns[at]
            if row.page ~= last then
                column[#column + 1], last = { head = row.page }, row.page
            end
            column[#column + 1] = row
        end
        local tall = math.min(24, ROOM / math.max(1, #columns[1], #columns[2]))
        local index = 0
        for c, column in ipairs(columns) do
            local from, to = c == 1 and INSET or 328.3, (wide or c == 2) and SPAN - INSET or 298.5
            for i, row in ipairs(column) do
                index = index + 1
                local line, mid = lineAt(index), -(FIRST + (i - 0.5) * tall)
                line.name:SetFontObject(row.head and headFont() or lineFont())
                line.name:SetText(row.head and T.caps(L(row.head)) or names[row.change[1]])
                line.now:SetText(row.change and startWord(row.change[1], row.change[2]) or "")
                line.after:SetText(row.change and startWord(row.change[1], row.change[3]) or "")
                line.after:ClearAllPoints()
                line.after:SetPoint("RIGHT", p, "TOPLEFT", to, mid + LIFT)
                line.name:ClearAllPoints()
                line.name:SetPoint("LEFT", p, "TOPLEFT", from, mid + LIFT)
                line.name:SetPoint("RIGHT", line.now, "LEFT", -8, 0)
                line.rule:ClearAllPoints()
                line.rule:SetPoint("TOPLEFT", from, mid - tall / 2)
                line.rule:SetPoint("TOPRIGHT", to - SPAN, mid - tall / 2)
                for name, piece in pairs(line) do
                    piece:SetShown(name == "name" or name == "rule" or row.change ~= nil)
                end
            end
        end
        for i = index + 1, #w.changeLines do
            for _, piece in pairs(w.changeLines[i]) do
                piece:Hide()
            end
        end
        about:SetText(
            string.format(
                L(
                    "This version has new default settings. Apply settings changes the ones below, %s leaves them as they are. You can change each one back in Settings."
                ),
                L(MODES[w.mode][2])
            )
        )
    end
    function w.showChanges(on)
        if on then
            w.choice.told = true
            fill()
        end
        w.showOver(on and p)
    end
end

-- The release notes, over the step that opened them.
local function notesPage()
    local p = overPage("sparkles", "What's new")
    w.notes, w.notesBack, w.noteLines = p, p.back, {}
    function w.fillNotes(entries)
        for _, line in ipairs(w.noteLines) do
            line:Hide()
        end
        local index, last = 0, nil
        local function add(font, value, gap)
            index = index + 1
            local line = w.noteLines[index]
            if not line then
                line = words(p, font)
                line:SetWordWrap(true)
                line:SetJustifyV("TOP")
                line:SetSpacing(3)
                line:SetWidth(SPAN - 2 * INSET)
                w.noteLines[index] = line
            end
            line:SetFontObject(font)
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", last or p, last and "BOTTOMLEFT" or "TOPLEFT", last and 0 or INSET, -gap)
            line:SetText(value)
            line:Show()
            last = line
        end
        for n, entry in ipairs(entries) do
            add(
                T.strong("ForeverFlipSetupPlan", 12.3, C.white),
                string.format(L("What's new in %s"), U.brand(entry.version)),
                n > 1 and 18 or 48
            )
            for _, item in ipairs(entry.lines) do
                add(T.text("ForeverFlipSetupNews", 11.4, C.white), "•  " .. L(item), 8)
            end
        end
    end
    function w.showNotes(on)
        w.showOver(on and p)
    end
end

-- The rail ----------------------------------------------------------------------------------
local function stepButton(rail, i)
    local b = CreateFrame("Button", nil, rail)
    b:SetSize(169.4, 50.5)
    b:SetPoint("TOPLEFT", w, "TOPLEFT", 11.4, -(TOP + 55.73 * (i - 1)))
    local plate = T.box(b, "BACKGROUND", 0, "card-on")
    local hover = T.rect(b, "HIGHLIGHT", 0, C.white, 0.035)
    hover:SetPoint("TOPLEFT", 6, -1)
    hover:SetPoint("BOTTOMRIGHT", -6, 1)
    local slot = CreateFrame("Frame", nil, b)
    slot:SetSize(26.3, 26.3)
    slot:SetPoint("LEFT", 9.7, 0)
    local edge = T.box(slot, "BACKGROUND", 0, "key")
    local number = words(slot, T.figure("ForeverFlipSetupStep", 10.5, C.soft), string.format("%02d", i), "CENTER")
    number:SetPoint("CENTER", 0, LIFT)
    local tick = icon(slot, "check", 14.9, C.green)
    tick:SetPoint("CENTER")
    local name = words(b, T.strong("ForeverFlipSetupRail", 12.3, C.soft), L(STEPS[i][1]))
    name:SetPoint("LEFT", 47.4, 8.2 + LIFT)
    name:SetPoint("RIGHT", -4, 8.2 + LIFT)
    local about = words(b, noteFont(), L(STEPS[i][2]))
    about:SetPoint("LEFT", 47.4, -9.6 + LIFT)
    about:SetPoint("RIGHT", -4, -9.6 + LIFT)
    function b.select(on, visited)
        visited = visited and not on
        plate:show(on)
        edge:set(on and not T.warcraft and "btn-blue" or "key")
        if on and T.warcraft then
            edge.m:SetVertexColor(C.accentSoft[1], C.accentSoft[2], C.accentSoft[3])
            edge:outline(C.blue)
        elseif visited then
            edge.m:SetVertexColor(DONE.fill[1], DONE.fill[2], DONE.fill[3])
            edge:outline(DONE.line)
        end
        number:SetShown(not visited)
        tick:SetShown(visited)
        ink(number, on and C.white or C.soft)
        ink(name, on and C.white or C.soft)
        ink(about, on and C.white or C.muted)
        b.selected, b.visited = on, visited
    end
    b:SetScript("OnClick", function()
        F.Engine.input()
        w.go(i)
    end)
    return b
end

local function railLink(rail, top, name, color, title, about, which)
    local b = CreateFrame("Button", nil, rail)
    b:SetSize(169.4, 51)
    b:SetPoint("TOPLEFT", w, "TOPLEFT", 11.4, -top)
    local hover = T.rect(b, "HIGHLIGHT", 0, C.white, 0.035)
    hover:SetAllPoints()
    icon(b, name, 21.1, color):SetPoint("LEFT", 10.5, 0)
    local arrow = icon(b, "arrow-up-right", 14.9, { 0.6, 0.59, 0.663 })
    arrow:SetPoint("LEFT", 147.5, 0)
    local label = words(b, T.strong("ForeverFlipSetupLinkName", 11.4, C.soft), L(title))
    label:SetPoint("LEFT", 42.2, 8.1 + LIFT)
    label:SetPoint("RIGHT", arrow, "LEFT", -4, 8.1)
    local line = words(b, noteFont(), L(about))
    line:SetPoint("LEFT", 42.2, -9 + LIFT)
    line:SetPoint("RIGHT", arrow, "LEFT", -4, -9)
    b:SetScript("OnClick", function()
        F.Engine.input()
        UI.common.showLink(which)
    end)
    return b
end

local function buildRail()
    local rail = CreateFrame("Frame", nil, w)
    rail:SetPoint("TOPLEFT", RIM, -HEAD)
    rail:SetPoint("BOTTOMLEFT", RIM, FOOT)
    rail:SetWidth(RAIL - RIM)
    local shade = T.rect(rail, "BACKGROUND", 0, C.panel)
    shade:SetPoint("TOPLEFT")
    shade:SetPoint("TOPRIGHT")
    shade:SetHeight(277.4)
    T.gradient(shade, T.warcraft and C.panel or TINT, C.panel)
    local ground = T.rect(rail, "BACKGROUND", 0, C.panel)
    ground:SetPoint("TOPLEFT", shade, "BOTTOMLEFT")
    ground:SetPoint("BOTTOMRIGHT")
    local edge = T.rect(rail, "BORDER", 0, C.line)
    edge:SetPoint("TOPRIGHT")
    edge:SetPoint("BOTTOMRIGHT")
    edge:SetWidth(1)
    w.stepButtons = {}
    for i = 1, #STEPS do
        w.stepButtons[i] = stepButton(rail, i)
    end
    local rule = T.rect(rail, "ARTWORK", 0, C.rule)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", w, "TOPLEFT", 19.3, -385.6)
    rule:SetPoint("TOPRIGHT", w, "TOPLEFT", 172.9, -385.6)
    w.discordButton =
        railLink(rail, 394.8, "discord", { 0.62, 0.604, 1 }, "Join Discord", "Ask other players", "discord")
    w.githubButton =
        railLink(rail, 448.5, "github", { 0.863, 0.855, 0.91 }, "Sync on GitHub", "Get realm prices", "github")
end

-- The header and the foot -------------------------------------------------------------------
local function buildHeader()
    local head = w.head
    w.emblem:SetSize(29.9, 29.9)
    w.emblem:SetPoint("LEFT", 17.1, 0)
    w.brand:SetPoint("LEFT", 53.1, 0)
    w.nameText:SetFontObject(T.strong("ForeverFlipSetupTitle", 17.6, C.white))
    w.nameText:ClearAllPoints()
    w.nameText:SetPoint("LEFT", 212.5, LIFT)
    w.close:SetSize(29.9, 29.9)
    if rawget(w.close, "ffCross") then
        T.asset(w.close.ffCross, "control-close", 14.9, 15)
    end
    w.close:SetPoint("RIGHT", -14, 0)
    w.count = words(head, T.mono("ForeverFlipSetupCount", 11.4, C.word))
    w.count:SetPoint("LEFT", 769, LIFT)
    local bar = T.rect(head, "ARTWORK", 0, { 0.259, 0.255, 0.282 })
    bar:SetSize(1, 13.2)
    bar:SetPoint("LEFT", 754.1, 0)
    w.context = words(head, T.text("ForeverFlipSetupContext", 11.4, { 0.725, 0.722, 0.761 }), "", "RIGHT")
    w.context:SetPoint("RIGHT", head, "LEFT", 740.1, LIFT)
    -- The one choice here that shows at once: the window comes back in the other language.
    local languages = UI.common.languages("This window changes at once, the other windows after a reload.")
    w.languageChoice = UI.common.segments(head, languages, function(language)
        speak(language)
    end, UNIT)
    w.languageChoice:SetPoint("RIGHT", w.context, "LEFT", -14, -LIFT)
    w.nameText:SetPoint("RIGHT", w.languageChoice, "LEFT", -12, 0)
end

-- A small tick box and its caption, the whole line one button to press.
local function updateBox(foot)
    local box = CreateFrame("CheckButton", nil, foot)
    box:SetSize(14, 14)
    box:SetPoint("LEFT", 20.2, 0)
    T.rect(box, "BACKGROUND", 0, C.hair):SetAllPoints()
    local ground = T.rect(box, "BORDER", 0, C.panel2)
    ground:SetPoint("TOPLEFT", 1, -1)
    ground:SetPoint("BOTTOMRIGHT", -1, 1)
    local tick = icon(box, "check", 11.4, C.white)
    tick:SetPoint("CENTER")
    local caption = CreateFrame("Button", nil, foot)
    caption:SetPoint("LEFT", box, "RIGHT", 0, 0)
    caption:SetHeight(28)
    local label = words(caption, lineFont(), L("Don't show setup after updates"))
    label:SetPoint("LEFT", 7.9, LIFT)
    local function paint()
        local on = F.db.hideWelcomeAfterUpdate == true
        box:SetChecked(on)
        tick:SetShown(on)
        local fill = on and C.blueA or C.panel2
        ground:SetColorTexture(fill[1], fill[2], fill[3], 1)
        caption:SetWidth(width(label) + 12)
    end
    local function toggle()
        F.Engine.input()
        F.db.hideWelcomeAfterUpdate = not F.db.hideWelcomeAfterUpdate or nil
        paint()
        if UI.setupBox then
            UI.setupBox:SetChecked(not F.db.hideWelcomeAfterUpdate)
        end
    end
    for _, b in ipairs({ box, caption }) do
        b:SetScript("OnClick", toggle)
        b:SetScript("OnEnter", function()
            ink(label, C.white)
        end)
        b:SetScript("OnLeave", function()
            ink(label, C.soft)
        end)
    end
    w.hideAfterUpdate, w.paintUpdateBox = box, paint
end

local function buildFoot()
    local foot = CreateFrame("Frame", nil, w)
    foot:SetPoint("BOTTOMLEFT", RIM, RIM)
    foot:SetPoint("BOTTOMRIGHT", -RIM, RIM)
    foot:SetHeight(FOOT - RIM)
    -- The window's bottom right corner is cut, so the ground stops short of it and a piece of the
    -- window's own shape fills the rest.
    local ground = T.rect(foot, "BACKGROUND", 0, C.panel)
    ground:SetPoint("TOPLEFT")
    ground:SetPoint("BOTTOMRIGHT", -15, 0)
    local side = T.rect(foot, "BACKGROUND", 0, C.panel)
    side:SetPoint("TOPRIGHT")
    side:SetPoint("BOTTOMLEFT", foot, "BOTTOMRIGHT", -15, 15)
    local edge = T.rect(foot, "BORDER", 0, C.line)
    edge:SetHeight(1)
    edge:SetPoint("TOPLEFT")
    edge:SetPoint("TOPRIGHT")
    updateBox(foot)

    local go = button(foot, "Continue", 107.1, function()
        if w.step < #STEPS then
            w.go(w.step + 1)
        elseif not w.stopAtWrong() then
            -- Nobody's settings change without the list of them on the screen first.
            if not w.choice.told and startChanges()[1] then
                w.showChanges(true)
            else
                w.finish()
            end
        end
    end)
    go.labelHeight, go.labelPad, go.minWidth = 31.6, 57, 107.1
    T.variant(go, "primary", true)
    local chevron, tick = icon(go, "chevron-right", 14.9, C.white), icon(go, "check", 14.9, C.white)
    chevron:SetDrawLayer("OVERLAY", 2)
    tick:SetDrawLayer("OVERLAY", 2)
    go:SetPoint("RIGHT", foot, "LEFT", LEFT + SPAN - RIM, 0)
    function go.show(last)
        go.labelPad = last and 45.6 or 57
        go:SetText(L(last and "Apply settings" or "Continue"))
        go.fitWidth()
        local fs = go:GetFontString()
        chevron:SetShown(not last)
        tick:SetShown(last)
        if fs then
            fs:ClearAllPoints()
            fs:SetPoint("CENTER", last and 10.5 or -10.5, LIFT)
            chevron:SetPoint("LEFT", fs, "RIGHT", 6.1, -LIFT)
            tick:SetPoint("RIGHT", fs, "LEFT", -6.1, -LIFT)
        end
    end
    local back = button(foot, "Back", 75.5, function()
        if w.changes:IsShown() then
            w.showChanges(false)
        else
            w.go(w.step - 1)
        end
    end)
    back.labelHeight, back.labelPad, back.minWidth = 31.6, 24, 75.5
    T.variant(back, "plain", true)
    back.fitWidth()
    back:SetPoint("RIGHT", go, "LEFT", -7.9, 0)
    local skip = CreateFrame("Button", nil, foot)
    skip:SetHeight(31.2)
    local label = words(skip, lineFont(), "", "CENTER")
    label:SetPoint("CENTER", 0, LIFT)
    function skip.say(value)
        label:SetText(value)
        skip:SetWidth(width(label) + 22.8)
    end
    function skip.GetText()
        return label:GetText()
    end
    skip:SetScript("OnEnter", function()
        ink(label, C.white)
    end)
    skip:SetScript("OnLeave", function()
        ink(label, C.soft)
    end)
    skip:SetScript("OnClick", function()
        F.Engine.input()
        if w.mode ~= "manual" then
            F.db.startSet = D.START_SET -- the answer to the new defaults: they are not offered again
        end
        w.leave()
    end)
    w.nextButton, w.back, w.skip = go, back, skip
end

-- Applying ----------------------------------------------------------------------------------
-- The limits, units and switches of the draft that differ from the settings, as a profile has them.
local function changedRules()
    local s, d, values, units, any = F.db.settings, w.draft, {}, {}, false
    for key in pairs(R.FIELDS) do
        if d[key] ~= nil and (d[key] ~= s[key] or R.unit(d, key) ~= R.unit(s, key)) then
            values[key], units[key], any = d[key], R.unit(d, key), true
        end
    end
    local function switches(key)
        if d[key] ~= nil and d[key] ~= s[key] then
            values[key], any = d[key], true
        end
    end
    for _, key in ipairs(R.SWITCHES) do
        switches(key)
    end
    for _, strategy in ipairs(R.STRATEGIES) do
        switches(strategy[1])
    end
    switches("profileLimits")
    return any and values, units
end

local function applyRules()
    local values, units = changedRules()
    if not values then
        return
    end
    local priced, vendor = R.apply(F.db.settings, values, units)
    if priced or values.profileLimits ~= nil then
        -- Weigh the deals of the last scan again now, as the Profile page does.
        F.Scan.onSettings(not vendor, true)
    end
    UI.loadSettings(values)
end

local function applyScale()
    local s, d = F.db.settings, w.draft
    s.settingsUnits = type(s.settingsUnits) == "table" and s.settingsUnits or R.nativeUnits()
    s.settingsUnits.uiScalePercent = R.unit(d, "uiScalePercent")
    local exact = d.pixelPerfect == true
    if exact ~= (s.pixelPerfect == true) or d.uiScalePercent ~= s.uiScalePercent then
        if exact then
            UI.setPixelPerfect(true)
        else
            UI.setUIScale(d.uiScalePercent or 100)
        end
    end
end

-- The rest of the new defaults: the ones no step of the setup has a control for.
local function applyStart()
    local changes = startChanges()
    for _, change in ipairs(changes) do
        local key, value = change[1], change[3]
        if key == "trace" then
            F.Log.setTracing(value)
        elseif key == "dev" then
            F.Log.setDev(value)
        elseif type(value) == "boolean" and not key:find("^echo%.") then
            UI.optionSet(key, value)
        else
            D.setStart(F.db.settings, key, value)
        end
    end
    F.db.startSet = D.START_SET
    if changes[1] then
        UI.tipCache = nil
    end
end

local SWITCHES = { "backgroundSearch", "autoVerify", "autoScan", "sniper", "learnBrowsing", "rawScans", "alerts" }
local function applyDraft()
    local s, d = F.db.settings, w.draft
    applyRules()
    for _, key in ipairs(SWITCHES) do
        local on = d[key] and true or false
        if on ~= (s[key] and true or false) then
            UI.optionSet(key, on)
        end
    end
    applyStart()
    s.compactRows, s.reduceMotion = d.compactRows, d.reduceMotion
    if s.reduceMotion and UI.win and UI.win.stopTransition then
        UI.win.stopTransition()
    end
    if d.moneyStyle ~= s.moneyStyle then
        s.moneyStyle = d.moneyStyle
        UI.tipCache = nil
        T.refreshUnits()
        F.Engine.emit("inventoryChanged")
    end
    if d.textSize ~= s.textSize then
        s.textSize = d.textSize
        T.applyPreferences()
        UI.refreshSettingPixels()
    end
    applyScale()
    s.openSimple = d.openSimple
    if UI.syncAppearance then
        UI.syncAppearance()
    end
    if UI.refreshGeneralSettings and UI.settingFrames then
        UI.refreshGeneralSettings()
    end
end

-- The window --------------------------------------------------------------------------------
local function navigation()
    function w.loadBoxes()
        for _, e in ipairs(w.boxes) do
            e.reload()
        end
    end
    -- `over`: the page shown in place of the open step, or nil for the step.
    function w.showOver(over)
        w.notes:SetShown(over == w.notes)
        w.changes:SetShown(over == w.changes)
        w.pages[w.step]:SetShown(not over)
    end
    -- The first box of the open step whose number cannot be read, or nil.
    function w.wrongBox()
        for _, e in ipairs(w.boxes) do
            if rawget(e, "wrong") and e:IsVisible() then
                return e
            end
        end
    end
    -- A number that cannot be read keeps its step open, with the number ready to be typed again.
    function w.stopAtWrong()
        local e = w.wrongBox()
        if e then
            e:SetFocus()
            e:HighlightText()
        end
        return e ~= nil
    end
    function w.refreshPage()
        for i, b in ipairs(w.stepButtons) do
            b.select(i == w.step, w.visited[i])
        end
        for i, page in ipairs(w.pages) do
            page:SetShown(i == w.step)
        end
        w.notes:Hide()
        w.changes:Hide()
        for _, sync in ipairs(w.syncs) do
            sync()
        end
        local refresh = rawget(w.pages[w.step], "refresh")
        if refresh then
            refresh()
        end
        w.languageChoice.show(F.Locale.current == "uk" and "uk" or "en")
        w.setName(STEPS[w.step][3])
        w.count:SetText(w.step .. " / " .. #STEPS)
        w.back:SetShown(w.step > 1)
        w.nextButton.show(w.step == #STEPS)
        w.skip:ClearAllPoints()
        w.skip:SetPoint("RIGHT", w.step > 1 and w.back or w.nextButton, "LEFT", -7.9, 0)
        w.paintUpdateBox()
    end
    function w.go(i)
        local previous = rawget(w, "step")
        if previous and w.stopAtWrong() then
            return
        end
        w.step = math.max(1, math.min(#STEPS, i))
        if previous then
            w.visited[previous] = true
        end
        w.refreshPage()
        if previous and previous ~= w.step and w:IsVisible() then
            UI.common.transition(w, "tab", w.pages[w.step], w.stepButtons[w.step], w.step < previous)
        end
    end
    -- The language picked here, once: it is kept however the window closes.
    local function language()
        local picked = rawget(w.choice, "language")
        w.choice.language = nil
        return UI.common.settleLanguage(picked)
    end
    -- Apply settings: the workspace opens now, a new interface or language after the reload question.
    function w.finish()
        local s = F.db.settings
        local spoken = language() -- first, so what is drawn again below has the words of the other windows
        local simple = s.openSimple and true or false
        applyDraft()
        F.db.introSeen = true
        local first = UI.win and UI.win.veiled
        w:Hide()
        w.release() -- the window the setup kept hidden opens in the chosen workspace
        if not first and simple ~= (s.openSimple and true or false) then
            UI.setMode(s.openSimple and "simple" or "expert")
        end
        if w.choice.style and w.choice.style ~= UI.common.interfaceStyle() then
            UI.common.setInterface(w.choice.style, spoken)
        elseif spoken then
            UI.common.askReload(spoken)
        end
        F.Engine.notify("saved")
        UI.refresh()
    end
    function w.leave()
        w:Hide()
        w.release()
    end
    -- The end of the setup, however the window closed: the auction window it kept hidden opens as a
    -- later visit would. The auction house closing first (UI.auctionHouseClosed, `cutShort`) leaves
    -- the setup to come again.
    function w.release()
        if switching then
            return
        end
        local spoken = language()
        if not rawget(w, "cutShort") then
            F.db.seenVersion = F.version
        end
        if UI.win and UI.win.veiled then
            UI.win.veiled = nil
            F.db.introSeen = true
            if F.AH.isOpen() then
                UI.auctionHouseShown()
            end
        end
        if spoken then
            UI.common.askReload(spoken)
        end
    end
    w:HookScript("OnHide", w.release)
    w.close:SetScript("OnClick", w.leave)
end

local function build()
    local name = "ForeverFlipWelcome" .. (next(windows) and F.Locale.current or "")
    w = UI.dialog(name, WIDTH, HEIGHT, nil, nil, HEAD)
    w.draft, w.syncs, w.switches, w.boxes, w.boxOf, w.pages = U.copy(F.db.settings), {}, {}, {}, {}, {}
    w.visited, w.choice = {}, {}
    buildHeader()
    buildRail()
    buildFoot()
    navigation()
    for i, make in ipairs({ profileStep, interfaceStep, limitStep, scanStep, reviewStep }) do
        local page = CreateFrame("Frame", nil, w)
        page:SetPoint("TOPLEFT", RAIL, -HEAD)
        page:SetPoint("BOTTOMRIGHT", -RIM, FOOT)
        page:Hide()
        w.pages[i] = page
        make(page)
    end
    notesPage()
    changesPage()
end

-- The window in the language of the moment, in place of the other one.
local function pick()
    local old = w
    w = windows[F.Locale.current]
    if not w then
        build()
        windows[F.Locale.current] = w
    end
    UI.welcomeFrame = w
    if old and old ~= w then
        switching = true
        old:Hide()
        switching = false
    end
end

-- What the window says and shows for its mode, before a step opens.
local function fill(mode)
    w.mode = mode
    w.context:SetText(L(MODES[mode][1]))
    w.skip.say(L(MODES[mode][2]))
    local entries = F.changesSince(mode == "update" and F.db.seenVersion or nil, 2)
    local first = entries[1] and entries[1].lines[1]
    w.news:SetShown(mode ~= "first" and first ~= nil)
    w.news.line:SetText(first and U.brand(F.version) .. " · " .. L(first) or "")
    w.fillNotes(entries)
    w.pages[1].layout()
    w.step = nil
    w.loadBoxes()
end

-- The same step, draft and place in the other language.
function speak(language)
    if language == F.Locale.current then
        return
    end
    local old, notes, changes = w, w.notes:IsShown(), w.changes:IsShown()
    local at = { old:GetPoint(1) }
    UI.common.previewLanguage(language)
    pick()
    w.draft, w.choice = old.draft, old.choice
    w.choice.language = language ~= w.choice.opened and language or nil
    fill(old.mode)
    w.visited = old.visited
    if at[1] then
        w:ClearAllPoints()
        w:SetPoint(unpack(at))
    end
    w.go(old.step)
    if notes then
        w.showNotes(true)
    elseif changes then
        w.showChanges(true)
    end
    w.ffOpened = true -- it was open already: no opening animation
    w:Show()
end

-- `mode`: "update" is the window an update opens; the first setup is told by the profile that has not
-- finished one. Without either it is the player who opened it.
function UI.showWelcome(mode)
    local opened = UI.common.savedLanguage()
    pick()
    mode = mode == "update" and "update" or not F.db.introSeen and "first" or "manual"
    w.draft, w.choice = U.copy(F.db.settings), { opened = opened }
    w.draft.settingsUnits = type(w.draft.settingsUnits) == "table" and w.draft.settingsUnits or R.nativeUnits()
    if F.db.startSet ~= D.START_SET then
        w.choice.offered = true
        D.start(w.draft)
    end
    w.choice.plan = UI.currentPreset()
    if w.choice.plan and not Form.PRESETS[w.choice.plan] then
        -- One of My profiles, or the profile of old installs: no card of its own.
        w.choice.plan = nil
    end
    fill(mode)
    w.visited = {}
    w.go(1)
    UI.common.showWindow(w)
end
