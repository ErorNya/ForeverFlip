local F = ForeverFlip
local UI = F.UI
local U = F.Util

local T = {}
UI.theme = T

-- The colours of the approved preview (docs/assets/Forever-Flip-Preview.html): near-black greys, a
-- violet accent, green, red and amber for what a value means.
local function hex(s)
    return { tonumber(s:sub(2, 3), 16) / 255, tonumber(s:sub(4, 5), 16) / 255, tonumber(s:sub(6, 7), 16) / 255 }
end
local C = {
    ink = hex("#101010"),
    plate = hex("#141414"),
    plateHi = hex("#1B1B1B"),
    panel = hex("#191919"),
    panel2 = hex("#232323"),
    head = hex("#232323"),
    hair = hex("#464646"),
    line = hex("#313131"),
    rule = hex("#2E2E2E"), -- between the rows of a table and the facts of a card
    onEdge = hex("#638D55"), -- the edge of a button whose job is running
    frame = hex("#4B4959"), -- a window's own edge
    danger = hex("#FF9C99"), -- the caption of a button that cancels or deletes
    edge = hex("#101010"),
    grayA = hex("#252525"),
    grayB = hex("#1E1E1E"),
    white = hex("#EDEDED"),
    bone = hex("#EDEDED"),
    alert = hex("#FF5946"),
    alertLine = hex("#EF6453"),
    advised = hex("#6689DD"),
    goldPart = hex("#EEB321"),
    undercutPart = hex("#FF7166"),
    muted = hex("#B0B0B0"),
    soft = hex("#CECECE"),
    off = hex("#7D7D7D"),
    dim = hex("#7D7D7D"),
    gold = hex("#B4B1FF"),
    goldLine = hex("#827FFF"),
    goldFill = hex("#2B2944"),
    goldDeep = hex("#141414"),
    accentSoft = hex("#2B2944"),
    amber = hex("#FFCA71"),
    coin = hex("#E6B84D"),
    blue = hex("#827FFF"),
    word = hex("#B4B1FF"),
    chart = hex("#6D6BCF"), -- the bars of a chart
    sales = hex("#1F9E96"), -- the units sold on a chart, and the best of them
    salesTop = hex("#5CD6CC"),
    subA = hex("#252525"),
    subB = hex("#1E1E1E"),
    blueA = hex("#574ED1"),
    blueB = hex("#574ED1"),
    blueEdge = hex("#827FFF"),
    redA = hex("#FF9486"),
    redB = hex("#331E24"),
    redEdge = hex("#82434A"),
    red = hex("#FF9486"),
    green = hex("#90D87B"),
    info = hex("#9BC0FA"),
}
T.rgb = C
-- The greens and reds that mean good and bad, as they are without the setting of safe colours.
local APART = {
    good = { green = hex("#90D87B"), onEdge = hex("#638D55") },
    bad = {
        red = hex("#FF9486"),
        redA = hex("#FF9486"),
        danger = hex("#FF9C99"),
        alert = hex("#FF5946"),
        alertLine = hex("#EF6453"),
        undercutPart = hex("#FF7166"),
    },
}
-- The Warcraft look of the Modern window (Settings -> Interface): the same pages in the warm stone,
-- bronze and gold of the game's own frames, with the game's fonts. Its neutrals replace the
-- greys above in place (T.applyPreferences), so every table that holds a colour follows.
local CODEX, WARCRAFT =
    {}, {
        ink = hex("#0F0B07"),
        plate = hex("#17110B"),
        plateHi = hex("#1B140D"),
        panel = hex("#1E170F"),
        panel2 = hex("#2B2115"),
        head = hex("#251C12"),
        hair = hex("#6E5835"),
        line = hex("#3D2F1C"),
        rule = hex("#33271A"),
        frame = hex("#6E5835"),
        edge = hex("#0F0B07"),
        grayA = hex("#2B2115"),
        grayB = hex("#221A10"),
        white = hex("#F2E8D5"),
        bone = hex("#F2E8D5"),
        muted = hex("#B9A98B"),
        soft = hex("#DDD0B5"),
        off = hex("#8B7B5F"),
        dim = hex("#8B7B5F"),
        goldDeep = hex("#17110B"),
        subA = hex("#2B2115"),
        subB = hex("#221A10"),
    }
for name in pairs(WARCRAFT) do
    CODEX[name] = { C[name][1], C[name][2], C[name][3] }
end
-- The preview draws its window 1344 pixels wide; ours is 1180 units. Every measure below is the
-- preview's own, times this.
local K = 1180 / 1344
T.K = K
T.metrics = {
    header = { start = 227.4, pad = 14.05, gap = 3.5, icon = 14.9, mark = 18.03, space = 7 },
    nav = { icon = 16.7, inset = 10.5, gap = 11.4, bar = 2.63, trim = 7 },
    -- A page tab: the icon, the caption and the count stand together in the middle of the tab.
    chip = { icon = 13.2, inset = 4.4, gap = 5.3, tight = 3.5, between = 3.5, endPad = 4 },
    tile = { gap = 8.8, inset = 11.4, square = 26.3, icon = 14.9, text = 47.4 },
    -- The icon measurement includes the one-pixel item rim at both edges.
    table = { header = 30, row = 39 * K, icon = 22.8, rim = 1, gap = 7.9, pad = 8.8 },
}
T.expert = {
    top = 57,
    pad = 14, -- from the window's header to the pages
    bottom = 15,
    inset = 17,
    toolbar = 33.4,
    toolbarGap = 10.5, -- from the toolbar to the chips
    chips = 27.2,
    chipGap = 6.2, -- from the chips to the page
    strategyRow = 24.6, -- one of the two rows of strategies, when they do not fit one
    strategyAll = 95, -- the All button's width beside two rows
    strategyGap = 5,
    sidebar = 189,
    gap = 17,
    card = 174.7, -- the scan card, over the Discord and Sync row
    community = 28,
    cardGap = 7,
    menuStep = 38.6,
    menuTop = 0,
}

local function code(c)
    return string.format("|cff%02x%02x%02x", c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5)
end
T.code = {
    gold = code(C.gold),
    bone = code(C.bone),
    muted = code(C.muted),
    dim = code(C.dim),
    red = code(C.red),
    blue = code(C.blue),
    word = code(C.word),
    white = code(C.white),
}

-- The one place a font file is given to a font string of ours: the page modules name the string
-- and the size, never the call. Returns what SetFont does (nil in the client, false on failure).
function T.useFont(fs, file, size, flags)
    return fs:SetFont(file, size, flags or "")
end
local function try(fn, ...)
    local ok, err = pcall(fn, ...)
    return ok, err
end

-- Typography: inherit the client's localized game fonts, including shadows and outlines.
-- Never replace global Blizzard FontObjects; only tint our own copies.
local FONT_MAP = {
    GameFontNormal = { "ForeverFlipGold", C.gold },
    GameFontNormalSmall = { "ForeverFlipGoldSmall", C.gold },
    GameFontNormalLarge = { "ForeverFlipGoldLarge", C.gold },
    GameFontHighlight = { "ForeverFlipText", C.white },
    GameFontHighlightSmall = { "ForeverFlipTextSmall", C.white },
    GameFontHighlightLarge = { "ForeverFlipTextLarge", C.white },
    GameFontDisable = { "ForeverFlipOff", C.muted },
    GameFontDisableSmall = { "ForeverFlipOffSmall", C.muted },
    GameFontDisableLarge = { "ForeverFlipOffLarge", C.muted },
}
-- The concept's text is Inter (SIL OFL, Media/Codex-Regular and SemiBold.ttf, Latin and Cyrillic): Regular for text and
-- numbers, SemiBold for the violet headings and labels. A client whose language needs other letters
-- keeps the game's fonts.
local INTER = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Regular.ttf"
local INTER_BOLD = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-SemiBold.ttf"
-- Labels, column names and tab captions are monospaced, as on the site: Cascadia Mono (SIL OFL,
-- Media/CascadiaMono.ttf, Latin and Cyrillic).
local MONO = "Interface\\AddOns\\ForeverFlip\\Media\\CascadiaMono.ttf"
local TRACKED = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Mono.ttf"
-- The Warcraft look is set in the game's font, a file with the letters of the client's language only: on an
-- English client every Ukrainian letter came out as an empty square. Ukrainian, and the names of the
-- languages wherever they are listed (a key with Own), are set in the addon's own letters.
local function gameLetters(key)
    return T.warcraft and F.Locale.current ~= "uk" and not (key and key:find("^ForeverFlipOwn")) and true or false
end
-- The sign of a loss. The game's own font draws only the hyphen.
function T.minus()
    return gameLetters() and "-" or "−"
end
local HEADING = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Heading.ttf"
local CAPTION = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Caption.ttf"
local MONO_BOLD = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-MonoBold.ttf"
local BODY = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-Body.ttf"
local LATIN = { enUS = 1, enGB = 1, deDE = 1, esES = 1, esMX = 1, frFR = 1, itIT = 1, ptBR = 1, ruRU = 1, ukUA = 1 }
local function ownFace(color, key)
    if gameLetters(key) or type(GetLocale) ~= "function" or not LATIN[GetLocale()] then
        return nil
    end
    return color == C.gold and INTER_BOLD or BODY
end
-- Sizes in this file are the preview's, set in Segoe UI. Inter's letters are taller and wider at the
-- same size, so it is drawn a little smaller to take the same room.
local INTER_SCALE = { [BODY] = 0.945, [INTER] = 0.93, [INTER_BOLD] = 0.925 }
local function ownMono()
    if T.warcraft or type(GetLocale) ~= "function" or not LATIN[GetLocale()] then
        return nil
    end
    return MONO
end
T.INTER, T.INTER_BOLD, T.MONO = INTER, INTER_BOLD, MONO
local fontSpecs, surfaces = {}, setmetatable({}, { __mode = "k" })
local fontLooks = setmetatable({}, { __mode = "k" })
local checkPaint = setmetatable({}, { __mode = "k" })

-- A named FontObject is shared by all its strings. Only snap roles
-- confined to one coordinate system. In particular leave the common
-- controls, game fonts, tooltips and dialogs independent of the auction zoom.
local fontRatios = {}
local function fontGroup(key)
    if
        key:find("^ForeverFlipMerchant")
        or key:find("^ForeverFlipGoods")
        or key:find("^ForeverFlipOffer")
        or key == "ForeverFlipBuybackNote"
        or key == "ForeverFlipSellStack"
        or key == "ForeverFlipSellNote"
    then
        return "merchant"
    end
    if
        key:find("^ForeverFlipSimple")
        or key == "ForeverFlipSegment"
        or key == "ForeverFlipHeadTab"
        or key == "ForeverFlipFaction"
        or key == "ForeverFlipFactionCut"
        or key == "ForeverFlipPurseLabel"
    then
        return "window"
    end
    if
        key:find("^ForeverFlipSetting")
        or key:find("^ForeverFlipCard")
        or key:find("^ForeverFlipKpi")
        or key:find("^ForeverFlipInsight")
        or key:find("^ForeverFlipCategory")
        or key:find("^ForeverFlipSummary")
        or key == "ForeverFlipPageTab"
        or key == "ForeverFlipCompactTab"
        or key == "ForeverFlipStrategyHint"
        or key == "ForeverFlipChipCount"
        or key == "ForeverFlipKeyBinding"
        or key == "ForeverFlipPreference"
        or key == "ForeverFlipTable"
        or key == "ForeverFlipRowNote"
        or key == "ForeverFlipNumeric"
        or key == "ForeverFlipMono"
        or key == "ForeverFlipMonoAccent"
        or key == "ForeverFlipSubCategory"
        or key == "ForeverFlipSidebar"
        or key == "ForeverFlipSidebarOn"
        or key == "ForeverFlipPageTabOn"
        or key:find("^ForeverFlipScan")
        or key:find("^ForeverFlipCrumb")
    then
        return "page"
    end
end

local pixelSizes = {
    ForeverFlipCardHead = 11,
    ForeverFlipCardNote = 11,
    ForeverFlipPreference = 12,
    ForeverFlipSettingDescription = 12,
    ForeverFlipHeadTab = 11,
    ForeverFlipPurseLabel = 11,
    ForeverFlipSummaryCaption = 11,
    ForeverFlipSummaryLabel = 11,
    ForeverFlipKpiLabel = 10,
    ForeverFlipChipCount = 10,
    ForeverFlipCompactTab = 11,
}

local function fontHeight(key, size, scale)
    if not size then
        return
    end
    scale = scale or 1
    local ratio = fontRatios[fontGroup(key)]
    if fontRatios.exact then
        if key == "ForeverFlipSettingLabel" or key == "ForeverFlipSidebar" or key == "ForeverFlipPageTab" then
            size = size + 1
        else
            size = pixelSizes[key] or size
        end
        size = size * scale
        ratio = ratio or 1
        return math.max(1, math.floor(size * ratio + 0.5)) / ratio
    end
    size = size * scale
    if not ratio or math.abs(ratio - 1) < 0.001 then
        return size
    end
    local physical = size * ratio
    local pixels = math.floor(physical + 0.5)
    -- Give short settings captions one extra pixel when there is room.
    -- Keep long descriptions and numbers within their column widths.
    if key == "ForeverFlipPreference" or key == "ForeverFlipCardHead" then
        pixels = math.max(pixels, math.min(12, math.floor(physical * 1.10)))
    end
    if pixels < 1 or math.abs(pixels - physical) > physical * 0.101 then
        return size
    end
    return pixels / ratio
end

local function nativeFont(key, base, color, size, flags, fontFile, mono)
    if not base then
        return _G[key]
    end
    fontSpecs[key] = { base, color, size, flags, fontFile, mono }
    if size and size >= 10 and size <= 16 then
        size = size + (T.textDelta or 0)
    end
    -- The game's font is wider than Inter: button captions measured for Inter ran into the
    -- panel button's caps.
    if gameLetters(key) and size and key:find("^ForeverFlipBtn") then
        size = size - 1
    end
    local f = _G[key]
    if not f and CreateFont then
        local ok, made = pcall(CreateFont, key)
        if ok then
            f = made or _G[key]
        end
    end
    if not f then
        return base
    end
    local file = (
        fontRatios.exact
        and size
        and (mono == "text" or key == "ForeverFlipBtnPrimary")
        and ownFace(color, key)
        and INTER
    )
        or (mono == "caption" and ownMono() and CAPTION)
        or (mono == "tracked" and ownMono() and TRACKED)
        or (mono == "bold" and ownFace(color, key) and INTER_BOLD)
        or (mono == "figure" and ownMono() and MONO_BOLD)
        or (mono == "heading" and ownMono() and HEADING)
        or (mono == true and ownMono())
        or ownFace(color, key)
        or fontFile
        or (base.GetFont and base:GetFont())
        or "Fonts\\FRIZQT__.TTF"
    -- Set up once per look: copying the game's font back and setting Inter again on every call
    -- made the game redraw each string of that font, which reset their alpha, so the summary's
    -- hidden source text showed under its own lines.
    local height = fontHeight(key, size, INTER_SCALE[file])
    local crisp = fontRatios.exact and size ~= nil or false
    local look = table.concat({
        tostring(base),
        tostring(color),
        tostring(size),
        tostring(height),
        tostring(crisp),
        tostring(flags),
        file,
        tostring(T.warcraft),
    }, "|")
    if fontLooks[f] == look then
        return f
    end
    local ok = try(function()
        if f.CopyFontObject then
            f:CopyFontObject(base)
        end
        local _, baseSize, inheritedFlags = base:GetFont()
        f:SetFont(file, height or baseSize or 12, flags or inheritedFlags or "")
        -- The game's fonts bring a shadow of their own, which the Modern look does not draw.
        if (crisp or not T.warcraft) and f.SetShadowOffset then
            f:SetShadowOffset(0, 0)
        end
        local ink = crisp and color == C.dim and not key:find("Off$") and C.muted or color
        f:SetTextColor(ink[1], ink[2], ink[3])
    end)
    if ok then
        fontLooks[f] = look
    end
    return ok and f or base
end
function T.fontName(name)
    local entry = FONT_MAP[name]
    if not entry or not _G[name] then
        return name
    end
    local f = nativeFont(entry[1], _G[name], entry[2])
    return f and f == _G[entry[1]] and entry[1] or name
end
function T.fontObject(name)
    return _G[T.fontName(name)] or _G[name]
end
local function face(key, size, color, flags)
    local base = size <= 11 and GameFontHighlightSmall or (size >= 14 and GameFontHighlightLarge or GameFontHighlight)
    return nativeFont(key, base or GameFontNormal, color, size, flags)
end
T.face = face
function T.text(key, size, color)
    return nativeFont(key, GameFontHighlight, color or C.white, size, "", nil, "text")
end
-- Tracked Cascadia for the navigation and chart selectors. Keep the
-- existing Merchant face and its tab metrics independent of the auction house.
function T.tracked(key, size, color)
    return nativeFont(key, GameFontHighlightSmall, color or C.muted, size, "", nil, "tracked")
end
-- A card's heading in Settings: the same letters set further apart.
function T.heading(key, size, color)
    return nativeFont(key, GameFontHighlightSmall, color or C.word, size, "", nil, "heading")
end
function T.caption(key, size, color)
    return nativeFont(key, GameFontHighlightSmall, color or C.muted, size, "", nil, "caption")
end
function T.strong(key, size, color)
    return nativeFont(key, GameFontHighlight, color or C.white, size, "", nil, "bold")
end

function T.tableFont()
    return T.text("ForeverFlipTable", 12.3, C.white)
end
function T.numericFont()
    return T.text("ForeverFlipNumeric", 12.3, C.white)
end
function T.bodyFont()
    return face("ForeverFlipBody", 12, C.white)
end
-- Column names and small labels: monospaced and muted, as the site's table heads.
function T.monoFont(color)
    local key = color and "ForeverFlipMonoAccent" or "ForeverFlipMono"
    return T.tracked(key, 9.3, color)
end

function T.mono(key, size, color)
    return nativeFont(key, GameFontHighlightSmall, color or C.muted, size or 10, "", nil, true)
end

function T.figure(key, size, color)
    return nativeFont(key, GameFontHighlightSmall, color or C.white, size or 16.7, "", nil, "figure")
end

-- A field's gold label beside its box (Sell at): the concept sets it in the regular weight.
function T.labelFont()
    return nativeFont("ForeverFlipLabel", GameFontHighlightSmall, C.gold, 11, "", nil, true)
end

-- Textures
-- A flat rectangle that is ours: the game never owns it, so a strip pass leaves it alone.
function T.rect(frame, layer, sub, color, alpha)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t.ff = true
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return t
end

-- The accent over a button or row under the pointer. The game draws this layer over the caption and
-- the icons, so the colour is added to them: a solid one left an empty box.
function T.hoverWash(frame)
    local t = T.rect(frame, "HIGHLIGHT", 0, C.accentSoft, 0.6)
    t:SetBlendMode("ADD")
    t:SetAllPoints()
    return t
end

-- A vertical gradient (top to bottom) on one of our textures; flat in the middle colour where the
-- client has no gradients.
local function gradient(tex, top, bottom)
    tex:SetColorTexture(1, 1, 1, 1)
    local ok = false
    if tex.SetGradient and CreateColor then
        ok = pcall(
            tex.SetGradient,
            tex,
            "VERTICAL",
            CreateColor(bottom[1], bottom[2], bottom[3], 1),
            CreateColor(top[1], top[2], top[3], 1)
        )
    end
    if not ok then
        tex:SetColorTexture((top[1] + bottom[1]) / 2, (top[2] + bottom[2]) / 2, (top[3] + bottom[3]) / 2, 1)
    end
end
T.gradient = gradient

-- WoW reports bounds in the local units of the region being queried.
-- The pages have their own user scale, independent of the window chrome.
local function effectiveScale(region)
    local s = region and region.GetEffectiveScale and region:GetEffectiveScale()
    if type(s) == "number" and s > 0 then
        return s
    end
    -- Some clients only expose GetEffectiveScale on a texture's frame.
    local owner = region and region.GetParent and region:GetParent()
    s = owner and owner.GetEffectiveScale and owner:GetEffectiveScale()
    if type(s) == "number" and s > 0 then
        return s
    end
end

function T.windowTop(target)
    local win = UI.win and UI.win.frame
    local top = win and win.GetTop and win:GetTop()
    if not top then
        return nil, 1
    end
    local outer, inner = effectiveScale(win), effectiveScale(target)
    local factor = outer and inner and outer / inner or 1
    return top * factor, factor
end

-- Use the actual display height, not the user's UI scale alone. If the
-- client cannot report a physical resolution retain the logical material.
function T.pixelRatio(frame)
    if not GetPhysicalScreenSize or not UIParent or not UIParent.GetHeight then
        return
    end
    local _, height = GetPhysicalScreenSize()
    local logical = UIParent:GetHeight()
    local outer, inner = effectiveScale(UIParent), effectiveScale(frame)
    if type(height) == "number" and height > 0 and type(logical) == "number" and logical > 0 and outer and inner then
        return height / logical * inner / outer
    end
end

function T.refreshFonts()
    local win = UI.win and UI.win.frame
    local page = UI.frame or win
    local merchant = UI.merchantWin and UI.merchantWin.frame
    local a, b, c = T.pixelRatio(win), T.pixelRatio(page), T.pixelRatio(merchant)
    local exact = F.db and F.db.settings.pixelPerfect
    if fontRatios.window == a and fontRatios.page == b and fontRatios.merchant == c and fontRatios.exact == exact then
        return
    end
    local changedMode = fontRatios.exact ~= exact
    fontRatios.window, fontRatios.page, fontRatios.merchant, fontRatios.exact = a, b, c, exact
    for key, spec in pairs(fontSpecs) do
        if fontGroup(key) or (changedMode and spec[3]) then
            nativeFont(key, spec[1], spec[2], spec[3], spec[4], spec[5], spec[6])
        end
    end
    if changedMode and UI.fitDealActions then
        UI.fitDealActions()
    end
    if UI.fitCommunity then
        UI.fitCommunity()
    end
end

-- Only hard contours use grid snapping. Glows, gradient washes and
-- cropped atlas artwork keep their own texture coordinates.
local function snapContour(t)
    if t.SetRoundLayoutToNearestPixel then
        t:SetRoundLayoutToNearestPixel(true)
    end
    if t.SetSnapToPixelGrid then
        t:SetSnapToPixelGrid(true)
    end
    if t.SetTexelSnappingBias then
        t:SetTexelSnappingBias(0.5)
    end
end

-- A one pixel border around `target` (a frame, or a region of `owner`), `pad` pixels out.
local edgeOwners = setmetatable({}, { __mode = "k" })
local function sizeEdges(owner, edge)
    local width = 1 / (T.pixelRatio(owner) or 1)
    if edge.width == width then
        return
    end
    edge.width = width
    edge[1]:SetHeight(width)
    edge[2]:SetHeight(width)
    edge[3]:SetWidth(width)
    edge[4]:SetWidth(width)
end

function T.refreshEdges()
    T.refreshFonts()
    T.refreshTableRules()
    for owner in pairs(edgeOwners) do
        local edge = rawget(owner, "ffEdge")
        if edge and edge.target then
            sizeEdges(owner, edge)
        end
    end
    for box in pairs(surfaces) do
        if box.art then
            box:show(box.on)
        end
    end
    if T.refreshIcons then
        T.refreshIcons()
    end
    for paint in pairs(checkPaint) do
        paint()
    end
    if UI.refreshSettingPixels then
        UI.refreshSettingPixels()
    end
end

function T.edges(owner, target, color, alpha, pad)
    local edge = rawget(owner, "ffEdge")
    pad = pad or 0
    if not edge or rawget(edge, "target") ~= target then
        edge = { target = target }
        local function line(a, b)
            local t = owner:CreateTexture(nil, "BORDER")
            t.ff = true
            snapContour(t)
            t:SetPoint(a, target, a, a:find("LEFT") and -pad or pad, a:find("TOP") and pad or -pad)
            t:SetPoint(b, target, b, b:find("LEFT") and -pad or pad, b:find("TOP") and pad or -pad)
            edge[#edge + 1] = t
        end
        line("TOPLEFT", "TOPRIGHT")
        line("BOTTOMLEFT", "BOTTOMRIGHT")
        line("TOPLEFT", "BOTTOMLEFT")
        line("TOPRIGHT", "BOTTOMRIGHT")
        owner.ffEdge = edge
        edgeOwners[owner] = true
        sizeEdges(owner, edge)
    end
    for _, t in ipairs(edge) do
        t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    end
end
-- A panel with no fill and no outline: the model's page and side list sit on the window itself.
function T.bare(frame)
    local bg = rawget(frame, "ffBg")
    if bg and bg.SetAlpha then
        bg:SetAlpha(0)
    end
    for _, t in ipairs(rawget(frame, "ffEdge") or {}) do
        t:SetAlpha(0)
    end
end
function T.border(frame, color, alpha)
    T.edges(frame, frame, color, alpha, 0)
end

-- One anchored surface, rather than nine separately placed image regions.
function T.surface(frame, color, edge)
    local bg = rawget(frame, "ffBg")
    if not bg then
        bg = T.rect(frame, "BACKGROUND", -7, color or C.plate)
        bg:SetAllPoints(frame)
        frame.ffBg = bg
    end
    T.border(frame, edge or C.hair)
    return bg
end

-- The whole look is cut from four files (tools/make_kit.py, tools/icons/render.mjs): Codex-round (a
-- white rounded square), Codex-ring (its 1 px outline), Codex-glow (a soft line) and Codex-icons (every
-- line icon in one sheet). The client slices the rounded ones (SetTextureSliceMargins), so a rounded
-- block of any size is one texture, and SetVertexColor gives it its colour. The emblem is Media/Logo.
local PATH = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-"
T.PATH = PATH
local ICONS = UI.ICONS or {}
local ICON_SHEET = 512

-- Round 45% opacity to the nearest byte for both edit boxes and selectors.
T.fieldDisabledAlpha = 115 / 255

-- What each block of the look is: its fill, and the colour of its outline (none when absent).
-- A fifth field "frame" cuts the block from the windows' deeper corner (Codex-frame*).
local STYLE = {
    window = { C.plate, 1, C.frame, 1, "frame" },
    modal = { C.plate, 1, C.frame, 1, "frame" },
    popup = { C.panel, 1, { 75 / 255, 73 / 255, 89 / 255 }, 1, "frame" },
    panel = { C.panel, 1, C.line, 1 },
    editor = { C.ink, 1, C.line, 1 },
    tooltip = { C.ink, 0.97, C.hair, 1 },
    tile = { C.panel, 1, C.line, 1 },
    thead = { C.head, 1, nil },
    status = { C.panel, 1, C.line, 1 },
    field = { C.ink, 1, C.hair, 1 },
    ["field-off"] = { C.ink, T.fieldDisabledAlpha, C.hair, T.fieldDisabledAlpha },
    keycap = { C.ink, 1, C.hair, 1 },
    ["field-focus"] = { C.ink, 1, C.word, 1 },
    money = { C.ink, 1, C.line, 1 },
    ["btn-gray"] = { C.grayA, 1, C.hair, 1 },
    ["btn-off"] = { C.grayB, 0.5, C.hair, 0.5 },
    ["btn-blue"] = { C.blueA, 1, C.blueEdge, 1 },
    ["btn-blue-off"] = { C.blueB, 0.5, C.blueEdge, 0.5 },
    ["btn-red"] = { C.redB, 1, C.redEdge, 1 },
    -- .btn.on (the sniper running): the plain fill in a green edge; .btn.warnb (Stop): an amber one.
    ["btn-on"] = { C.grayA, 1, C.onEdge, 1 },
    ["btn-warn"] = { C.grayA, 1, C.amber, 1 },
    ["btn-light"] = { C.white, 0.04, nil },
    -- .btn:hover: the edge turns the accent.
    ["btn-hover"] = { nil, 0, C.blue, 1 },
    -- The post bar's cells (.cell): the field's black in a grey edge; the chosen one (.cell.on) the
    -- accent's soft fill in its edge.
    ["cell"] = { C.ink, 1, C.hair, 1 },
    ["cell-on"] = { C.accentSoft, 1, C.blue, 1 },
    ["tick-on"] = { C.blueA, 1, C.blue, 1 },
    ["key"] = { C.ink, 1, C.hair, 1 },
    -- A choice inside a card (a period of the overview): black in the card's own quiet edge.
    ["slot"] = { C.ink, 1, C.line, 1 },
    -- An open choice of a settings row: only its caption, in the black field it shares with the others.
    ["seg"] = { C.ink, 0, nil },
    ["seg-on"] = { C.accentSoft, 1, C.blue, 1 },
    ["seg-group"] = { C.ink, 1, C.line, 1 },
    ["btn-pressed"] = { { 0, 0, 0 }, 0.3, nil },
    ["tab-idle"] = { C.panel, 1, C.line, 1 },
    ["tab-active"] = { C.panel, 1, C.blue, 1 },
    ["tab-flat"] = { C.white, 0.03, nil },
    chip = { C.panel, 1, C.line, 1 },
    ["chip-on"] = { C.accentSoft, 1, C.blue, 1 },
    -- The chosen one of a set of cards (a profile, a step of Setup): as tall as what it says.
    ["card-on"] = { C.accentSoft, 1, C.blue, 1 },
    ["badge"] = { C.panel2, 1, nil },
    ["tile-icon"] = { C.accentSoft, 1, nil },
    ["badge-on"] = { C.blue, 1, nil },
    ["badge-red"] = { C.red, 1, nil },
    ["nav-select"] = { C.accentSoft, 1, nil },
    ["merchant-slot"] = { C.panel, 1, nil },
    ["merchant-item"] = { C.panel2, 1, nil },
    ["item-rim"] = { nil, 0, C.hair, 1 },
    ["scroll-track"] = { C.white, 0.04, nil },
    ["scroll-thumb"] = { C.hair, 1, nil },
    ["chart-bar"] = { C.white, 1, nil },
}
T.STYLE = STYLE

-- These textures have their own vertical colour ramps in tools/make_kit.py.
local FILL = {
    ["btn-gray"] = "btn",
    ["btn-on"] = "btn",
    ["btn-warn"] = "btn",
    ["btn-off"] = "btn",
}
T.FILL = FILL

-- Old picture names of the controls and steps, and the icon that now draws each.
local ICON_ALIAS = {
    ["control-close"] = "x",
    ["control-favorite"] = "star",
    ["control-left"] = "chevron-left",
    ["control-right"] = "chevron-right",
    ["control-min"] = "minus",
    ["control-refresh"] = "refresh-cw",
    ["scroll-up"] = "chevron-up",
    ["scroll-down"] = "chevron-down",
    ["guide-scan"] = "scan-search",
    ["guide-coins"] = "coins",
    ["guide-bag"] = "shopping-bag",
    ["guide-post"] = "upload",
    ["guide-clock"] = "clock",
    ["guide-craft"] = "hammer",
    ["guide-target"] = "crosshair",
    ["target"] = "crosshair",
    ["guide-calendar"] = "calendar-days",
    ["chart-dot"] = "dot",
}

-- Pick a mask close to the rendered pixel size. A widget may be created
-- before it has a width. refreshIcons repeats the choice after layout.
function T.iconCoord(name, texture, size)
    name = ICON_ALIAS[name] or (type(name) == "string" and name:gsub("^icon%-", "")) or name
    -- The preview's own shapes are on the marks sheet and win over the older sheet's.
    local n, mark = ICONS[name], UI.MARKS[name]
    if not n and not mark then
        return nil
    end
    if texture then
        local width = texture.GetWidth and texture:GetWidth()
        local ratio = T.pixelRatio(texture) or 1
        if type(width) == "number" and width > 0 then
            size = width * ratio
        else
            size = 16 * ratio
        end
    end
    if mark then
        local x, y, side = UI.markPixels(mark, size or 16)
        return x / ICON_SHEET, (x + side) / ICON_SHEET, y / ICON_SHEET, (y + side) / ICON_SHEET, "marks"
    end
    local x, y, side = UI.iconPixels(n, size or 16)
    return x / ICON_SHEET, (x + side) / ICON_SHEET, y / ICON_SHEET, (y + side) / ICON_SHEET
end

-- An icon inline in a text, as the game's |T escape: `size` pixels, tinted `color` (0-1 each).
function T.iconText(name, size, color, offsetY, pixels)
    local l, r, t, b, sheet = T.iconCoord(name, nil, pixels or size)
    if not l then
        return ""
    end
    local c = color or C.white
    return ("|T%s%s:%d:%d:0:%d:512:512:%d:%d:%d:%d:%d:%d:%d|t"):format(
        PATH,
        sheet or "icons",
        size,
        size,
        offsetY or 0,
        l * ICON_SHEET,
        r * ICON_SHEET,
        t * ICON_SHEET,
        b * ICON_SHEET,
        math.floor(c[1] * 255 + 0.5),
        math.floor(c[2] * 255 + 0.5),
        math.floor(c[3] * 255 + 0.5)
    )
end

-- The inline icons and the three editable price boxes share one full-colour sheet.
-- Keep the game textures in Util as a fallback when the UI is not loaded.
local denominations = { "coin-gold", "coin-silver", "coin-copper" }
local untinted = { 1, 1, 1 }
local function moneyIcons(size, font, ratio)
    local pixels = ratio and size * math.floor(font * ratio + 0.5) / 12
    return {
        g = T.iconText(denominations[1], size, untinted, 1, pixels),
        s = T.iconText(denominations[2], size, untinted, 1, pixels),
        c = T.iconText(denominations[3], size, untinted, 1, pixels),
    }
end
local coinPage, coinWindow, coinDelta
local function refreshMoneyIcons()
    if not ICONS["coin-copper"] then
        return
    end
    local window = T.pixelRatio(UI.win and UI.win.frame or UIParent)
    local page = UI.frame and T.pixelRatio(UI.frame) or window
    local delta = T.textDelta or 0
    if page == coinPage and window == coinWindow and delta == coinDelta then
        return
    end
    coinPage, coinWindow, coinDelta = page, window, delta
    U.noteMoneyIcons = moneyIcons(9, 10, page)
    U.moneyIcons = moneyIcons(10, 11 + delta, page)
    U.rowMoneyIcons = U.moneyIcons
    U.tileMoneyIcons = moneyIcons(14, 16 + delta, page)
    U.insightMoneyIcons = moneyIcons(16, 18.8, page)
    U.largeMoneyIcons = moneyIcons(11, 12 + delta, window)
end
refreshMoneyIcons()

function T.priceCoin(texture, index)
    T.asset(texture, denominations[index])
end

-- Every space of the monospaced face is as wide as a digit, too wide around a coin. So a sum set in it
-- has a region for each figure and each coin. `money` is the line of text the sum is written to: it
-- still answers GetText, and shows a sum in letters or a short one itself. `spec`: font, coin (its
-- side), near (figure to coin), between (coin to figure), side ("LEFT" or "RIGHT"), icons() (the
-- coins the text uses) and resized(width).
local UNITS = { "g", "s", "c" }
function T.sum(owner, money, spec)
    local parts, set, wide, written = {}, money.SetText, 0, nil
    for i, name in ipairs(denominations) do
        local figure = owner:CreateFontString(nil, "OVERLAY")
        figure:SetFontObject(spec.font)
        local coin = owner:CreateTexture(nil, "OVERLAY")
        coin.ff = true
        T.asset(coin, "icon-" .. name, spec.coin)
        coin:Hide()
        parts[i] = { figure = figure, coin = coin }
    end
    local left = spec.side == "LEFT"
    local function layout()
        local at, dir = 0, left and 1 or -1
        for n = 1, 3 do
            local part = parts[left and n or 4 - n]
            if part.coin:IsShown() then
                local figure = tonumber((part.figure:GetStringWidth())) or 0
                local first, second = left and part.figure or part.coin, left and part.coin or part.figure
                first:ClearAllPoints()
                first:SetPoint(spec.side, money, spec.side, dir * at, 0)
                at = at + (left and figure or spec.coin) + spec.near
                second:ClearAllPoints()
                second:SetPoint(spec.side, money, spec.side, dir * at, 0)
                at = at + (left and spec.coin or figure) + spec.between
            end
        end
        wide = at > 0 and at - spec.between or tonumber((money:GetStringWidth())) or 0
        if spec.resized then
            spec.resized(wide)
        end
    end
    money.SetText = function(self, value)
        local shown, icons = 0, spec.icons()
        written = value
        for _, part in ipairs(parts) do
            part.figure:SetText("")
            part.figure:Hide()
            part.coin:Hide()
        end
        for figure, coin in tostring(value or ""):gmatch("([%-%d,]+)[^|%d]*|T([^|]+)|t") do
            for i, unit in ipairs(UNITS) do
                if icons and icons[unit]:find(coin, 1, true) then
                    parts[i].figure:SetText(figure)
                    parts[i].figure:Show()
                    parts[i].coin:Show()
                    shown = shown + 1
                end
            end
        end
        set(self, shown == 0 and value or "")
        layout()
    end
    money.GetText = function()
        return written
    end
    local paint = money.SetTextColor
    money.SetTextColor = function(self, r, g, b, a)
        paint(self, r, g, b, a)
        for _, part in ipairs(parts) do
            part.figure:SetTextColor(r, g, b, a)
        end
    end
    return layout
end

-- A posting field always edits one denomination, even with short money.
-- Only change its unit when preferences change, never the number or focus.
local unitFields = setmetatable({}, { __mode = "k" })
local unitColors = { C.coin, hex("#A7BAC9"), hex("#D2874D") }
local function showUnit(box)
    local settings = F.db and F.db.settings
    local coins = U.coins and (not settings or (settings.moneyStyle or "coins") == "coins")
    box.unitCoin:SetShown(coins)
    box.unitLabel:SetShown(not coins)
end

function T.postUnit(box, index, inset)
    local coin = box:CreateTexture(nil, "OVERLAY")
    coin:SetSize(12, 12)
    T.priceCoin(coin, index)
    coin:SetPoint("RIGHT", box, "RIGHT", -inset, 0)
    local letter = box:CreateFontString(nil, "OVERLAY")
    letter:SetFontObject(T.strong("ForeverFlipPriceUnit" .. index, 10, unitColors[index]))
    letter:SetPoint("CENTER", coin, "CENTER", 0, 0)
    letter:SetText(("gsc"):sub(index, index))
    box.unitCoin, box.unitLabel = coin, letter
    unitFields[box] = true
    showUnit(box)
end

-- Slice margins of the pictures: the windows' cut is 18 px of a 64 px picture, the cards' 7 px of 32;
-- the window's light keeps its cut corners and the shadow its soft edge.
local MARGIN = { ["window-light"] = 20, shadow = 48 }
local function sliced(texture, file)
    texture:SetTexture(PATH .. file)
    texture:SetTexCoord(0, 1, 0, 1)
    if texture.SetTextureSliceMargins then
        local m = MARGIN[file] or (file:find("^frame") and 20 or 8)
        try(texture.SetTextureSliceMargins, texture, m, m, m, m)
    end
    if texture.SetTextureSliceMode then
        try(texture.SetTextureSliceMode, texture, 0)
    end
end

-- The dark layer over the window while a page's own window is open, cut to the window's corners.
function T.shade(owner, alpha)
    local shade = owner:CreateTexture(nil, "BACKGROUND")
    shade.ff = true
    sliced(shade, "frame")
    shade:SetAllPoints(owner)
    shade:SetVertexColor(5 / 255, 5 / 255, 8 / 255, alpha)
    return shade
end

-- The model's .btn .fill: a light layer over the button from its left edge as far as the work has
-- come, cut to the button's own shape. A plain rectangle stood out over the button's cut corner, so
-- the layer is the button's picture tinted white, shown through a frame that clips it to the width.
function T.progressFill(button)
    local clip = CreateFrame("Frame", nil, button)
    clip:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    clip:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
    clip:SetWidth(1)
    if clip.SetClipsChildren then
        clip:SetClipsChildren(true)
    end
    local inner = CreateFrame("Frame", nil, clip)
    inner:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
    inner:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
    local tex = inner:CreateTexture(nil, "ARTWORK")
    tex.ff = true
    sliced(tex, "btn")
    tex:SetAllPoints(inner)
    tex:SetVertexColor(1, 1, 1, 0.18)
    clip:Hide()
    return clip
end

-- Reuse each widget's texture and tint. Header and sidebar art take
-- ownership of the same regions at 1:1, so stop tracking those explicitly.
T.scaledIcons = setmetatable({}, { __mode = "k" })
local iconSizes = setmetatable({}, { __mode = "k" })
-- The cut of the sheet goes with the icon: a picture set next would show only that corner of itself.
function T.releaseIcon(texture)
    if T.scaledIcons[texture] then
        texture:SetTexCoord(0, 1, 0, 1)
    end
    T.scaledIcons[texture], iconSizes[texture] = nil, nil
end

local function sizeIcon(texture, sizes)
    local side = fontRatios.exact and sizes[2] or sizes[1]
    texture:SetSize(side, side)
end

function T.refreshIcons()
    refreshMoneyIcons()
    for texture, name in pairs(T.scaledIcons) do
        if iconSizes[texture] then
            sizeIcon(texture, iconSizes[texture])
        end
        local l, r, t, b = T.iconCoord(name, texture)
        texture:SetTexCoord(l, r, t, b)
    end
    for brand in pairs(T.brands) do
        brand.refresh()
    end
end

-- Paints one texture as a named piece of the look: an icon, a rounded fill, a bar.
function T.asset(texture, name, side, pixels)
    local sizes = side and { side, pixels or side }
    iconSizes[texture] = sizes
    if sizes then
        sizeIcon(texture, sizes)
    end
    local l, r, t, b, sheet = T.iconCoord(name, texture)
    if l then
        T.scaledIcons[texture] = name
        snapContour(texture)
        texture:SetTexture(PATH .. (sheet or "icons"), nil, nil, "LINEAR")
        texture:SetTexCoord(l, r, t, b)
        return
    end
    T.releaseIcon(texture)
    if name == "chart-bar" or name == "progress" then
        texture:SetColorTexture(1, 1, 1, 1)
        return
    end
    local s = STYLE[name]
    if FILL[name] then
        sliced(texture, FILL[name])
        texture:SetVertexColor(1, 1, 1, s and s[2] or 1)
        return
    end
    if s and s[1] == nil then
        sliced(texture, "ring")
        texture:SetVertexColor(s[3][1], s[3][2], s[3][3], s[4] or 1)
        return
    end
    sliced(texture, "round")
    if s then
        texture:SetVertexColor(s[1][1], s[1][2], s[1][3], s[2])
    end
end

-- The wordmark as a picture: a font cannot give the logotype's own letters. `width` is of the
-- whole line; the word Flip takes the accent when the player has chosen one.
local WORD_SIDE, WORD_TALL, WORD_CUT = 218, 22, 148
local BRAND = { { 0.965, 0.961, 0.949 }, { 1, 0.824, 0.467 } }
function T.brand(owner, width)
    local f = CreateFrame("Frame", nil, owner)
    local height = width * WORD_TALL / WORD_SIDE
    f:SetSize(width, height)
    f.words = {}
    for i = 1, 2 do
        local word = f:CreateTexture(nil, "OVERLAY")
        word.ff = true
        word:SetTexture(PATH .. "marks", nil, nil, "LINEAR")
        word:SetPoint("LEFT", f, "LEFT", i == 1 and 0 or width * WORD_CUT / WORD_SIDE, 0)
        word:SetSize(width * (i == 1 and WORD_CUT or WORD_SIDE - WORD_CUT) / WORD_SIDE, height)
        f.words[i] = word
    end
    function f.refresh()
        local pixels = width * (T.pixelRatio(f) or 1)
        local slot = UI.WORDMARKS[#UI.WORDMARKS]
        for _, candidate in ipairs(UI.WORDMARKS) do
            if candidate[1] >= pixels - 1 then
                slot = candidate
                break
            end
        end
        local side, x, y = slot[1], slot[2], slot[3]
        local cut, low = x + side * WORD_CUT / WORD_SIDE, y + side * WORD_TALL / WORD_SIDE
        f.words[1]:SetTexCoord(x / ICON_SHEET, cut / ICON_SHEET, y / ICON_SHEET, low / ICON_SHEET)
        f.words[2]:SetTexCoord(cut / ICON_SHEET, (x + side) / ICON_SHEET, y / ICON_SHEET, low / ICON_SHEET)
        local bone, accent = BRAND[1], T.customAccent and C.word or BRAND[2]
        f.words[1]:SetVertexColor(bone[1], bone[2], bone[3])
        f.words[2]:SetVertexColor(accent[1], accent[2], accent[3])
    end
    f.refresh()
    T.brands[f] = true
    return f
end
T.brands = setmetatable({}, { __mode = "k" })

local function picture(owner, layer, sub, name, side)
    local t = owner:CreateTexture(nil, layer, nil, sub)
    t.ff = true
    if side then
        t:SetSize(side, side)
    end
    T.asset(t, name)
    return t
end

-- The Warcraft look draws some blocks with the game's own art instead of the Codex shapes: the
-- window on the rock of the game's frames inside its metal border, panels as the auction house's
-- dark lists, buttons as the game's red and stone panel buttons, the menu and its pages as the
-- auction house's category buttons. Nothing here touches a frame of the game: every texture is ours.
local WC_KIND = {
    window = "frame",
    modal = "frame",
    popup = "frame",
    panel = "inset",
    tile = "inset",
    ["btn-gray"] = "stone",
    ["btn-on"] = "stone",
    ["btn-warn"] = "stone",
    ["btn-red"] = "red",
    ["btn-blue"] = "red",
    ["btn-off"] = "off",
    ["btn-blue-off"] = "off",
    ["btn-hover"] = "lit",
    ["btn-light"] = "none",
    ["tab-idle"] = "stone",
    ["tab-active"] = "chosen",
    chip = "sub",
    ["chip-on"] = "subOn",
    ["card-on"] = "card",
}
T.WC_KIND = WC_KIND
local ROCK = "Interface\\FrameGeneral\\UI-Background-Rock"
local PANEL_BUTTON = "Interface\\Buttons\\UI-Panel-Button-"

local function atlas(texture, name, size)
    if texture.SetAtlas then
        return try(texture.SetAtlas, texture, name, size and true or false) ~= false
    end
end

-- One texture of the dress, kept in the dress's list so it shows and hides with it.
local function dressPiece(dress, owner, layer, sub)
    local t = owner:CreateTexture(nil, layer, nil, math.max(-8, math.min(7, sub)))
    t.ff = true
    dress[#dress + 1] = t
    return t
end

-- The game's panel button in three pieces (Interface\Buttons\UI-Panel-Button-*): the file's
-- caps are 12 of its 80 pixels, the art 22 of its 32 rows.
local function buttonDress(owner, layer, sub, target)
    local d = {}
    local l, m, r = dressPiece(d, owner, layer, sub), dressPiece(d, owner, layer, sub), dressPiece(d, owner, layer, sub)
    l:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
    l:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", 0, 0)
    l:SetWidth(12)
    r:SetPoint("TOPRIGHT", target, "TOPRIGHT", 0, 0)
    r:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
    r:SetWidth(12)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0)
    m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
    function d.paint(file, tint, add)
        for i, piece in ipairs({ l, m, r }) do
            piece:SetTexture(PANEL_BUTTON .. file)
            local a, b = ({ 0, 0.09375, 0.53125 })[i], ({ 0.09375, 0.53125, 0.625 })[i]
            piece:SetTexCoord(a, b, 0, 0.6875)
            if piece.SetDesaturated then
                piece:SetDesaturated(tint ~= nil)
            end
            local c = tint or { 1, 1, 1 }
            piece:SetVertexColor(c[1], c[2], c[3], 1)
            if piece.SetBlendMode then
                piece:SetBlendMode(add and "ADD" or "BLEND")
            end
        end
    end
    return d
end

-- The window: the rock of the game's frames, a shade under the header, and the metal border
-- (ButtonFrameTemplateNoPortrait's pieces) drawn under the window's own artwork.
local function frameDress(owner, target)
    local d = {}
    local rock = dressPiece(d, owner, "BACKGROUND", -8)
    rock:SetTexture(ROCK, "REPEAT", "REPEAT")
    if rock.SetHorizTile then
        rock:SetHorizTile(true)
        rock:SetVertTile(true)
    end
    rock:SetAllPoints(target)
    rock:SetVertexColor(0.62, 0.56, 0.5, 1)
    local shade = dressPiece(d, owner, "BACKGROUND", -7)
    shade:SetColorTexture(1, 1, 1, 1)
    shade:SetPoint("TOPLEFT", target, "TOPLEFT", 0, -T.expert.top)
    shade:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
    shade:SetColorTexture(0, 0, 0, 0.3)
    local band = dressPiece(d, owner, "BACKGROUND", -7)
    band:SetColorTexture(0, 0, 0, 0.35)
    band:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
    band:SetPoint("TOPRIGHT", target, "TOPRIGHT", 0, 0)
    band:SetHeight(T.expert.top)
    local function corner(name, point, x, y)
        local t = dressPiece(d, owner, "BORDER", 2)
        if atlas(t, name, true) then
            t:SetPoint(point, target, point, x, y)
        end
        return t
    end
    -- The game's top edge carries a title bar about 20 pixels deep, where its windows put their
    -- name. This window's header has the wordmark, the tabs and the gold there, which sat on that
    -- bar, so the top is the bottom edge turned over: a thin rim like the other three sides.
    local function flip(t)
        if t.GetTexCoord then
            local ulx, uly, llx, lly, urx, ury, lrx, lry = t:GetTexCoord()
            if ulx then
                t:SetTexCoord(llx, lly, ulx, uly, lrx, lry, urx, ury)
            end
        end
        return t
    end
    -- WoW Forever's frame art sits further out than Retail's (Blizzard_SharedXML's Camelot
    -- NineSliceLayoutOverrides moves its bottom corners to -8): with Retail's offsets the rock
    -- showed 5 to 6 pixels outside the rim on the left, top and bottom in the game.
    local forever = F.Compat and F.Compat.caps and F.Compat.caps.forever
    local x, y = forever and -14 or -8, forever and 8 or 3
    local tl = flip(corner("UI-Frame-Metal-CornerBottomLeft", "TOPLEFT", x, y))
    local tr = flip(corner("UI-Frame-Metal-CornerBottomRight", "TOPRIGHT", 4, y))
    local bl = corner("UI-Frame-Metal-CornerBottomLeft", "BOTTOMLEFT", x, -y)
    local br = corner("UI-Frame-Metal-CornerBottomRight", "BOTTOMRIGHT", 4, -y)
    -- Each edge keeps its art's thickness and runs between two corners, as in NineSliceUtil.
    local function edge(name, a, ap, ar, b, bp, br2)
        local t = dressPiece(d, owner, "BORDER", 1)
        atlas(t, name, true)
        t:SetPoint(ap, a, ar, 0, 0)
        t:SetPoint(bp, b, br2, 0, 0)
        return t
    end
    -- The top rim is the bottom edge turned over. Its picture is a tile with the rim at its foot:
    -- not turned, that rim crossed the window under the toolbar. A "_" atlas tiles only as
    -- the client sets it, so the turned one repeats its own file by hand where the atlas has one.
    local top = edge("_UI-Frame-Metal-EdgeBottom", tl, "TOPLEFT", "TOPRIGHT", tr, "TOPRIGHT", "TOPLEFT")
    local info = C_Texture
        and C_Texture.GetAtlasInfo
        and select(2, pcall(C_Texture.GetAtlasInfo, "_UI-Frame-Metal-EdgeBottom"))
    if
        type(info) == "table"
        and info.file
        and info.width
        and info.width > 0
        and info.leftTexCoord == 0
        and info.rightTexCoord == 1
    then
        top:SetTexture(info.file, "REPEAT", "CLAMP")
        top:SetHeight(info.height)
        local function tile()
            local w = tonumber((top:GetWidth())) or 0
            top:SetTexCoord(0, math.max(1, w) / info.width, info.bottomTexCoord, info.topTexCoord)
        end
        tile()
        if target.HookScript then
            target:HookScript("OnSizeChanged", tile)
        end
    else
        flip(top)
    end
    edge("_UI-Frame-Metal-EdgeBottom", bl, "BOTTOMLEFT", "BOTTOMRIGHT", br, "BOTTOMRIGHT", "BOTTOMLEFT")
    edge("!UI-Frame-Metal-EdgeLeft", tl, "TOPLEFT", "BOTTOMLEFT", bl, "BOTTOMLEFT", "TOPLEFT")
    edge("!UI-Frame-Metal-EdgeRight", tr, "TOPRIGHT", "BOTTOMRIGHT", br, "BOTTOMRIGHT", "TOPRIGHT")
    return d
end

-- A panel: the auction house's dark list background inside the game's inset border.
local function insetDress(owner, layer, sub, target)
    local d = {}
    local bg = dressPiece(d, owner, layer, sub)
    bg:SetAllPoints(target)
    if not atlas(bg, "auctionhouse-background-index") then
        bg:SetColorTexture(0, 0, 0, 0.6)
    end
    local function piece(name, point, rel)
        local t = dressPiece(d, owner, layer, sub + 1)
        atlas(t, name, true)
        t:SetPoint(point, target, rel or point, 0, 0)
        return t
    end
    local tl = piece("UI-Frame-InnerTopLeft", "TOPLEFT")
    local tr = piece("UI-Frame-InnerTopRight", "TOPRIGHT")
    local bl = piece("UI-Frame-InnerBotLeftCorner", "BOTTOMLEFT")
    local br = piece("UI-Frame-InnerBotRight", "BOTTOMRIGHT")
    local function span(name, a, ap, ar, b, bp, br2)
        local t = dressPiece(d, owner, layer, sub + 1)
        atlas(t, name, true)
        t:SetPoint(ap, a, ar, 0, 0)
        t:SetPoint(bp, b, br2, 0, 0)
    end
    span("_UI-Frame-InnerTopTile", tl, "TOPLEFT", "TOPRIGHT", tr, "TOPRIGHT", "TOPLEFT")
    span("_UI-Frame-InnerBotTile", bl, "BOTTOMLEFT", "BOTTOMRIGHT", br, "BOTTOMRIGHT", "BOTTOMLEFT")
    span("!UI-Frame-InnerLeftTile", tl, "TOPLEFT", "BOTTOMLEFT", bl, "BOTTOMLEFT", "TOPLEFT")
    span("!UI-Frame-InnerRightTile", tr, "TOPRIGHT", "BOTTOMRIGHT", br, "BOTTOMRIGHT", "TOPRIGHT")
    return d
end

-- The chosen card: the same panel in the accent's colour. The category art of a chip has one height,
-- and over a card with two lines it was a bar across the words.
local function cardDress(owner, layer, sub, target)
    local d = insetDress(owner, layer, sub, target)
    local wash = dressPiece(d, owner, layer, sub + 2)
    wash:SetPoint("TOPLEFT", target, "TOPLEFT", 3, -3)
    wash:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", -3, 3)
    local edges = {}
    for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = dressPiece(d, owner, layer, sub + 3)
        local across = i < 3
        t:SetPoint(across and side .. "LEFT" or "TOP" .. side, wash, across and side .. "LEFT" or "TOP" .. side)
        t:SetPoint(across and side .. "RIGHT" or "BOTTOM" .. side, wash, across and side .. "RIGHT" or "BOTTOM" .. side)
        if across then
            t:SetHeight(1)
        else
            t:SetWidth(1)
        end
        edges[i] = t
    end
    function d.tone(fill, line)
        fill, line = fill or C.accentSoft, line or C.blue
        wash:SetColorTexture(fill[1], fill[2], fill[3], 0.72)
        for _, t in ipairs(edges) do
            t:SetColorTexture(line[1], line[2], line[3], 0.9)
        end
    end
    return d
end

-- The auction house lights its open category with a glow meant for a 136 pixel list; over the
-- wider menu and the chips at full strength it read as a yellow lamp.
local SELECT_GLOW = 0.4

local function cropLeft(texture, share)
    if texture.GetTexCoord then
        local ulx, uly, llx, lly, urx, ury, lrx, lry = texture:GetTexCoord()
        if ulx and urx then
            local cut = (urx - ulx) * share
            texture:SetTexCoord(ulx + cut, uly, llx + cut, lly, urx, ury, lrx, lry)
        end
    end
end

-- The auction house's category art is 21 pixels of button in a 32 pixel picture (Classic 3.5 places
-- it so, ClassicMain styleEntry). Stretched over a taller row its glow ran far past the label, so
-- the picture keeps its height and its button part sits in the middle of the row. `left` and
-- `right` are the picture's margins beside the button part.
local function band(texture, target, height, left, right)
    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT", target, "LEFT", -(left or 0), 10.5)
    texture:SetPoint("TOPRIGHT", target, "RIGHT", right or 0, 10.5)
    texture:SetHeight(height)
end

-- A page of a menu group: the auction house's secondary category button (One-Handed under
-- Weapons), lit while open. Its picture is 133 wide around a 122 pixel button that starts 9 in.
local function subDress(owner, layer, sub, target)
    local d = {}
    local normal = dressPiece(d, owner, layer, sub)
    atlas(normal, "auctionhouse-nav-button-secondary")
    -- Its first 9 pixels are the tree's guide lines to the parent entry: a chip stands alone,
    -- so they are cut off and the button part fills the chip.
    cropLeft(normal, 9 / 133)
    band(normal, target, 32, 0, 2)
    local lit = dressPiece(d, owner, layer, sub + 1)
    atlas(lit, "auctionhouse-nav-button-secondary-select")
    band(lit, target, 21)
    lit:SetAlpha(SELECT_GLOW)
    if lit.SetBlendMode then
        lit:SetBlendMode("ADD")
    end
    d.lit = lit
    return d
end

-- Shows the Warcraft dress for `style` (making it on first use) and says whether one is shown.
local function warcraftDress(s, owner, layer, sub, target, style)
    local kind = T.warcraft and WC_KIND[style] or nil
    s.wcKind = kind
    local group = kind
    if kind == "stone" or kind == "red" or kind == "off" or kind == "lit" or kind == "chosen" then
        group = "button"
    elseif kind == "subOn" then
        group = "sub"
    end
    s.wc = s.wc or {}
    if group and group ~= "none" and not s.wc[group] then
        if group == "frame" then
            s.wc[group] = frameDress(owner, target)
        elseif group == "inset" then
            s.wc[group] = insetDress(owner, layer, sub, target)
        elseif group == "card" then
            s.wc[group] = cardDress(owner, layer, sub, target)
        elseif group == "sub" then
            s.wc[group] = subDress(owner, layer, sub, target)
        else
            s.wc[group] = buttonDress(owner, layer, sub, target)
        end
    end
    local dress = s.wc[group]
    if dress and dress.tone then
        dress.tone()
    end
    if dress and dress.paint then
        if kind == "red" then
            dress.paint("Up")
        elseif kind == "off" then
            dress.paint("Disabled")
        elseif kind == "lit" then
            dress.paint("Highlight", nil, true)
        elseif kind == "chosen" then
            -- The chosen one of a set (7 days, Current deals, Warcraft): the stone button pressed in.
            dress.paint("Down", { 0.75, 0.66, 0.5 })
        else
            dress.paint("Up", { 0.62, 0.55, 0.46 })
        end
    end
    s.wcGroup = group
    return kind ~= nil
end

-- The light layers of a box, shown with it. One list for every box: :show runs for each box on each
-- redraw, and a new list each time was garbage on every page.
local BOX_LIGHTS = { "shadow", "light", "sheen", "sheenEnd" }
-- The cut corner of a window.
local CORNER = 15

local function showDress(s)
    for group, dress in pairs(s.wc or {}) do
        local on = s.on and s.wcKind ~= nil and group == s.wcGroup
        for _, t in ipairs(dress) do
            t:SetShown(on)
        end
        if on and dress.lit then
            dress.lit:SetShown(s.wcKind == "subOn")
        end
    end
end

-- A rounded block: one sliced fill and one sliced outline over `target` (the owner by default),
-- `outset` pixels out at the sides. With `h` it is that tall and centred on the target; without, it
-- covers the target. `.m` (also `.mid`) is the fill; :set(name) gives it another STYLE.
function T.box(owner, layer, sub, name, target, h, outset)
    target = target or owner
    outset = outset or 0
    local s = {}
    local function piece(file, level)
        local t = owner:CreateTexture(nil, layer, nil, level)
        t.ff = true
        sliced(t, file)
        if h then
            t:SetHeight(h)
            t:SetPoint("LEFT", target, "LEFT", -outset, 0)
            t:SetPoint("RIGHT", target, "RIGHT", outset, 0)
        elseif outset ~= 0 then
            t:SetPoint("TOPLEFT", target, "TOPLEFT", -outset, outset)
            t:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", outset, -outset)
        else
            t:SetAllPoints(target)
        end
        return t
    end
    local shape = (STYLE[name] or {})[5] == "frame" and "frame" or nil
    -- A page's own window is a plain card in the window's shape: no shadow, hatch or light.
    local plain = name == "popup"
    if shape and not plain then
        -- The window is the web model's stack of layers, bottom to top: the drop shadow outside it,
        -- the fill, the fine hatch, the light (glows, lit top edge, inner shade), the header's
        -- sheen, the outline and the two lit corners.
        local shadow = owner:CreateTexture(nil, layer, nil, sub)
        shadow.ff = true
        sliced(shadow, "shadow")
        -- 0 20px 60px rgba(0,0,0,.45): the picture's solid middle starts 48 px in, so it is the
        -- window's size 20 px lower.
        shadow:SetVertexColor(1, 1, 1, 0.45)
        shadow:SetPoint("TOPLEFT", target, "TOPLEFT", -48, 28)
        shadow:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 48, -68)
        s.shadow = shadow
        sub = sub + 1
    end
    s.m = piece(shape or "round", sub)
    local function outlineFile(style)
        if shape then
            return "frame-ring"
        end
        if
            style == "tile"
            or style == "panel"
            or style == "chip-on"
            or style == "card-on"
            or style == "key"
            or (style and style:match("^btn%-"))
        then
            return "clip-ring"
        end
        return "ring"
    end
    s.ring = piece(outlineFile(name), math.min(7, sub + (shape and 4 or 1)))
    snapContour(s.ring)
    if shape then
        -- Tile in UI units. Cropping the two trailing edges keeps the pitch constant at different
        -- window sizes and avoids a stretched last tile. One period is 14 of the preview's pixels
        -- along the diagonal, and the texture has 22.
        local pitch = 22 * 14 * math.sqrt(2) * T.K
        local tiles = {}
        local function tile(i)
            if not tiles[i] then
                local part = owner:CreateTexture(nil, layer, nil, sub + 1)
                part.ff = true
                part:SetTexture(PATH .. "hatch")
                part:SetVertexColor(1, 1, 1, 0.012)
                tiles[i] = part
            end
            return tiles[i]
        end
        s.hatch = not plain and tile(1) or nil
        local function arrange()
            local w = (tonumber((target:GetWidth())) or 0) - 2
            local height = (tonumber((target:GetHeight())) or 0) - 2
            local count = 0
            local function band(left, top, right, bottom)
                for y = math.floor(top / pitch) * pitch, bottom - 0.001, pitch do
                    local y1, y2 = math.max(top, y), math.min(bottom, y + pitch)
                    for x = 0, right - 0.001, pitch do
                        count = count + 1
                        local part = tile(count)
                        local x1, x2 = math.max(left, x), math.min(right, x + pitch)
                        part:ClearAllPoints()
                        part:SetPoint("TOPLEFT", target, "TOPLEFT", x1 + 1, -y1 - 1)
                        part:SetSize(x2 - x1, y2 - y1)
                        part:SetTexCoord((x1 - x) / pitch, (x2 - x) / pitch, (y1 - y) / pitch, (y2 - y) / pitch)
                        part:Show()
                    end
                end
            end
            if s.on and s.codexOn ~= false and w > 2 * CORNER and height > 2 * CORNER then
                band(CORNER, 0, w, CORNER)
                band(0, CORNER, w, height - CORNER)
                band(0, height - CORNER, w - CORNER, height)
            end
            for i = count + 1, #tiles do
                tiles[i]:Hide()
            end
        end
        s.arrange = not plain and arrange or nil
        if s.arrange and target.HookScript then
            target:HookScript("OnSizeChanged", arrange)
        end
        -- The accent's glow from the top left corner, and the header's own shade over it.
        s.light = not plain and piece("window-light", sub + 2) or nil
        local top = rawget(target, "headHeight") or T.expert.top
        if top > 0 then
            local function shade(x, y, height)
                local t = owner:CreateTexture(nil, layer, nil, sub + 3)
                t.ff = true
                t:SetPoint("TOPLEFT", target, "TOPLEFT", x, -y)
                t:SetHeight(height)
                local a, b = (27 - 6 * y / top) / 255, (27 - 6 * (y + height) / top) / 255
                gradient(t, { a, a, a }, { b, b, b })
                return t
            end
            s.sheen = shade(CORNER, 1, top - 1)
            s.sheen:SetPoint("RIGHT", target, "RIGHT", -1, 0)
            s.sheenEnd = shade(1, CORNER, top - CORNER)
            s.sheenEnd:SetWidth(CORNER - 1)
        end
    end
    s.mid, s.l, s.r = s.m, s.m, s.m
    s.on = true
    function s:set(style)
        if self.name == style then
            return
        end
        self.name = style
        local st = STYLE[style] or STYLE.panel
        local fill = FILL[style]
        local square = style == "chip"
            or style == "field"
            or style == "field-focus"
            or style == "field-off"
            or style == "seg-on"
            or style == "seg-group"
            or style == "keycap"
            or style == "tick-on"
        local tab = square and "square"
        local file = fill or tab or (shape and "frame" or "round")
        local outline = tab and tab .. "-ring" or outlineFile(style)
        if self.outlineFile ~= outline then
            self.outlineFile = outline
            sliced(self.ring, outline)
        end
        if self.file ~= file then
            self.file = file
            sliced(self.m, file)
        end
        if fill then
            self.m:SetVertexColor(1, 1, 1, st[2])
        elseif st[1] then
            self.m:SetVertexColor(st[1][1], st[1][2], st[1][3], st[2])
        end
        self.hasFill = st[1] ~= nil
        warcraftDress(self, owner, layer, sub, target, style)
        -- Preferences rebuild the palette even while the user is typing.
        local mark = self.control and (self.starred and C.coin or self.typing and C.word or rawget(owner, "ffRest"))
        local edge = mark or st[3]
        self.hasRing = edge ~= nil
        if self.light then
            self.light:SetVertexColor(C.accentSoft[1], C.accentSoft[2], C.accentSoft[3], 0.48)
        end
        if edge then
            self.ring:SetVertexColor(edge[1], edge[2], edge[3], mark and 1 or st[4] or 1)
        end
        self:show(self.on)
    end
    -- The outline in another colour (a field that marks a typed price red), until the next :set.
    function s:outline(color, alpha)
        self.hasRing = color ~= nil
        if color then
            self.ring:SetVertexColor(color[1], color[2], color[3], alpha or 1)
        end
        self:show(self.on)
    end
    -- A card in a colour of its own (the profile with the most risk), until the next :set.
    function s:tone(fill, line)
        self.m:SetVertexColor(fill[1], fill[2], fill[3])
        self:outline(line)
        local dress = self.wc and self.wc[self.wcGroup]
        if dress and dress.tone then
            dress.tone(fill, line)
        end
    end
    function s:show(on)
        self.on = on
        -- The Warcraft dress takes the place of every Codex layer.
        local dressed = self.wcKind ~= nil
        self.m:SetShown(on and not dressed and self.hasFill ~= false)
        self.ring:SetShown(on and not dressed and self.hasRing)
        self.codexOn = on and not dressed
        if self.arrange then
            self.arrange()
        end
        for _, key in ipairs(BOX_LIGHTS) do
            if self[key] then
                self[key]:SetShown(on and not dressed)
            end
        end
        showDress(self)
    end
    s:set(name)
    surfaces[s] = true
    return s
end

-- The old shapes, on the box: three pieces of `h` pixels and a nine-piece surface were pictures.
function T.slice3(owner, layer, sub, h, file, target, outset)
    return T.box(owner, layer, sub, file, target, h, outset)
end
function T.slice9(owner, layer, sub, file)
    return T.box(owner, layer, sub, file)
end

-- Ours or already hidden textures are left; every other texture region of a frame is made clear.
local function hideRegions(frame)
    if type(frame) ~= "table" or not frame.GetRegions then
        return
    end
    for _, r in ipairs({ frame:GetRegions() }) do
        if
            type(r) == "table"
            and not rawget(r, "ff")
            and r.SetAlpha
            and r.IsObjectType
            and r:IsObjectType("Texture")
        then
            r:SetAlpha(0)
        end
    end
end
T.hideRegions = hideRegions

local function clear(region)
    if type(region) == "table" and region.SetAlpha then
        region:SetAlpha(0)
    end
end

-- The alternate row is white at 1.5% opacity over the panel. Use a
-- whole alpha step so the same colour survives the client's byte conversion.
C.rowTint = { 1, 1, 1 }
T.rowAlpha = 4 / 255

-- Cascadia and Inter stand a hair higher in their line than the preview's face.
T.TEXT_LIFT = -0.5

-- The band behind the headings of a list, cut at the card's corner. `inner`: a list under another
-- block of its card has nothing to cut.
function T.headBand(header, card, height, inner)
    local corner = inner and 0 or 8
    local top = T.rect(header, "BACKGROUND", -7, C.head)
    top:SetPoint("TOPLEFT", card, "TOPLEFT", 1 + corner, -1)
    top:SetPoint("BOTTOMRIGHT", card, "TOPRIGHT", -1, -1 - height)
    if inner then
        return
    end
    local side = T.rect(header, "BACKGROUND", -7, C.head)
    side:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1 - corner)
    side:SetSize(corner, height - corner)
    local cut = header:CreateTexture(nil, "BACKGROUND", nil, -7)
    cut.ff = true
    cut:SetTexture(PATH .. "round")
    cut:SetTexCoord(0, corner / 32, 0, corner / 32)
    cut:SetVertexColor(C.head[1], C.head[2], C.head[3])
    cut:SetSize(corner, corner)
    cut:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
end

-- The list caches its logical row positions. A display change can move the line alone, with no change
-- in data or hit targets, so each line keeps what it was painted from.
local tableRules = setmetatable({}, { __mode = "k" })
local function paintTableRule(rule, spec)
    local ratio = T.pixelRatio(spec.header) or 1
    spec.ratio, spec.exact = ratio, fontRatios.exact
    local c = spec.style == 0 and C.line or C.rule
    snapContour(rule)
    rule:SetColorTexture(c[1], c[2], c[3], 1)
    rule:SetHeight(1 / ratio)
    -- The last row of the screen's pixels above `depth`, measured from the window so that scrolling
    -- never blurs it.
    local offset = spec.origin - (math.floor((spec.origin + spec.depth) * ratio + 0.5) - 1) / ratio
    rule:ClearAllPoints()
    rule:SetPoint("TOPLEFT", spec.header, "BOTTOMLEFT", 0, offset)
    rule:SetPoint("TOPRIGHT", spec.header, "BOTTOMRIGHT", spec.gutter, offset)
    return 1 / ratio - offset
end

function T.tableRule(rule, header, origin, depth, style, gutter)
    local spec = tableRules[rule] or {}
    tableRules[rule] = spec
    spec.header, spec.origin, spec.style, spec.gutter, spec.depth = header, origin, style, gutter, depth
    return paintTableRule(rule, spec)
end

function T.refreshTableRules()
    for rule, spec in pairs(tableRules) do
        if spec.exact ~= fontRatios.exact or spec.ratio ~= (T.pixelRatio(spec.header) or 1) then
            paintTableRule(rule, spec)
        end
    end
end

-- A flat separator, one row of the screen's pixels high.
function T.panelRule(rule, anchor, depth, left, right, color)
    local ratio = T.pixelRatio(anchor) or 1
    color = color or C.line
    snapContour(rule)
    rule:SetColorTexture(color[1], color[2], color[3], 1)
    rule:SetHeight(1 / ratio)
    local offset = -math.floor(depth * ratio + 0.5) / ratio
    rule:ClearAllPoints()
    rule:SetPoint("TOPLEFT", anchor, "TOPLEFT", left or 0, offset)
    rule:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", right or 0, offset)
end

-- Atlases of the game's chrome, painted flat; the rest stay art.
local ATLAS = {
    ["auctionhouse-rowstripe-1"] = { C.rowTint, T.rowAlpha },
    ["auctionhouse-rowstripe-2"] = { C.rowTint, T.rowAlpha },
    ["auctionhouse-ui-row-highlight"] = { C.goldLine, 0.10 },
    ["auctionhouse-ui-row-select"] = { C.blue, 0.22 },
}
-- The scrollbar keeps the game's shapes (a thin track, a thumb, small arrows), drained of colour.
local SCROLL = {
    { "minimal-scrollbar-track", 0.22 },
    { "!minimal-scrollbar-track", 0.22 },
    { "minimal-scrollbar-small-thumb", 0.42 },
    { "minimal-scrollbar-arrow", 0.9 },
}
-- Paints a texture with an atlas of the game's, or flat where the look has a colour for it.
function UI.atlasTexture(texture, name)
    local flat = ATLAS[name]
    if flat then
        texture:SetColorTexture(flat[1][1], flat[1][2], flat[1][3], flat[2])
        texture.atlas = name
        return
    end
    texture:SetAtlas(name)
    for _, p in ipairs(SCROLL) do
        if name:sub(1, #p[1]) == p[1] then
            if texture.SetDesaturated then
                texture:SetDesaturated(true)
            end
            if texture.SetVertexColor then
                texture:SetVertexColor(p[2], p[2], p[2])
            end
            break
        end
    end
end

-- Buttons
local FACES = {
    normal = { "ForeverFlipBtn", C.white },
    off = { "ForeverFlipBtnOff", C.white },
    -- The open tab: the same face in gold, so the game's switch to the disabled font colours it.
    tab = { "ForeverFlipTabOpen", C.gold },
    primary = { "ForeverFlipBtnPrimary", C.white },
}
local function buttonFont(kind)
    local entry = FACES[kind] or FACES.normal
    return T.strong(entry[1], 11.4, entry[2])
end

-- A lighter red than the prices': it has to read on the button's own dark red.
local DANGER_TEXT = { 1, 156 / 255, 153 / 255 }

local function inactiveCaption(variant, small)
    if variant == "filter" then
        return T.text(small and "ForeverFlipFilterSmall" or "ForeverFlipFilter", small and 10 or 12, C.word)
    end
    return small and face("ForeverFlipBtnSmallOff", 10, C.dim) or buttonFont("off")
end

-- The captions that carry a colour: the scan buttons are red, the one action a page is about blue.
local DANGER = { "Reset all", "Delete", "Cancel auction" }
-- The model's Stop (Check all while checks run) is the plain button in an amber edge (.warnb), and
-- Sniper: ON the plain one in a green edge (.on), not a coloured fill.
local WARN = { "Stop" }
local ON = { "Sniper: ON" }
local PRIMARY = {
    "Search",
    "Create Auction",
    "Full scan",
    "Quick scan",
    "Buy",
    "Post all",
    "Post AH-worthy",
    "Continue",
    "Sync now",
}
-- Captions that start like a primary one but are one choice among equals: Buy out on Undercuts and
-- My bids sits beside Wait, Raise or Bid again, so the model draws it plain.
local PLAIN = { "Buy out" }
local function variantFor(text)
    text = tostring(text or "")
    local function matches(key)
        local translated = F.Locale.text(key)
        return text:sub(1, #key) == key or (translated and text:sub(1, #translated) == translated)
    end
    for _, k in ipairs(PLAIN) do
        if matches(k) then
            return nil
        end
    end
    for _, k in ipairs(PRIMARY) do
        if matches(k) then
            return "primary"
        end
    end
    for _, k in ipairs(ON) do
        if matches(k) then
            return "on"
        end
    end
    for _, k in ipairs(WARN) do
        if matches(k) then
            return "warn"
        end
    end
    for _, k in ipairs(DANGER) do
        if matches(k) then
            return "danger"
        end
    end
end

function T.spinIcon(button, active)
    local icon = rawget(button, "ffIcon")
    local spin = icon and rawget(icon, "ffSpin")
    if not spin then
        return
    end
    active = active and not F.Compat.reducedMotion() and not F.Compat.combatLockdown() and (F.Engine.frameMs or 0) <= 25
    if rawget(icon, "ffTurning") == active then
        return
    end
    icon.ffTurning = active
    if active then
        spin:Play()
    else
        spin:Stop()
    end
end

-- The caption's font, lit and off: the variant's, or the size the button has of its own (b.ffSize; a
-- small choice inside a card is set in the regular weight, b.ffPlain). Measuring the caption
-- (UI.fitButton) and drawing it use the same one.
local function captionFonts(b, variant, small)
    local size = rawget(b, "ffSize")
    if size then
        local plain = rawget(b, "ffPlain")
        size = small and size - 1 or size
        local own = rawget(b, "ffOwn") and "ForeverFlipOwn" or "ForeverFlipBtn"
        local key = own .. (plain and "Plain" or "") .. math.floor(size * 10 + 0.5)
        local set = plain and T.text or T.strong
        return set(key, size, C.white), set(key .. "Off", size, C.white)
    elseif variant == "help" then
        local font = T.caption("ForeverFlipHelpMark", 14, C.word)
        return font, font
    end
    local off = inactiveCaption(variant, small)
    if variant == "key" then
        return T.mono("ForeverFlipKeyBinding", small and 10.4 or 11.4, C.white), off
    end
    return small and face("ForeverFlipBtnSmall", 10, C.white) or buttonFont(
        variant == "primary" and "primary" or "normal"
    ),
        off
end

local function look(b)
    local slice = rawget(b, "ffSlice")
    if not slice then
        return
    end
    local enabled = not b.IsEnabled or b:IsEnabled()
    local variant = rawget(b, "ffVariant")
    local name = "btn-gray"
    if variant == "seg" or variant == "seg-on" then
        name = variant
    elseif variant == "select" then
        name = enabled and "field" or "field-off"
    elseif variant == "filter" then
        -- The current filter is selected and has no click action.
        name = enabled and "chip" or "tab-active"
    elseif not enabled and T.warcraft and (rawget(b, "ffChosen") or variant == "cell-on" or variant == "option-on") then
        -- A set's chosen button is disabled, as it does nothing: in the Warcraft look it reads as
        -- pressed in, not as unavailable.
        name = "tab-active"
    elseif not enabled then
        name = variant == "primary" and "btn-blue-off" or "btn-off"
    elseif variant == "primary" then
        name = "btn-blue"
    elseif variant == "danger" then
        name = "btn-red"
    elseif variant == "alert" then
        name = "btn-gray"
    elseif variant == "on" then
        name = "btn-on"
    elseif variant == "warn" then
        name = "btn-warn"
    elseif variant == "key" then
        name = T.warcraft and "btn-gray" or "key" -- the key a player sets is a button in the field's black
    elseif variant == "cell" then
        name = "cell"
    elseif variant == "slot" then
        name = T.warcraft and "btn-gray" or "slot"
    elseif variant == "view" or variant == "view-on" then
        name = variant == "view" and "chip" or "chip-on"
    elseif variant == "cell-on" or variant == "option-on" then
        -- The preview's chosen button has the chosen chip's shape: only its lower right corner is cut.
        -- The Warcraft look presses the chosen one in, like the game's own buttons.
        name = T.warcraft and "tab-active" or "chip-on"
    end
    slice:set(name)
    -- The icon in front of the caption: green while the sniper runs (.btn.on svg), dimmed with the
    -- rest of a disabled button (.btn:disabled at 42%).
    local glyph = rawget(b, "ffIcon")
    if glyph then
        local c = variant == "on" and enabled and C.green or C.white
        glyph:SetVertexColor(c[1], c[2], c[3], enabled and 1 or 0.5)
        if b ~= UI.scanButton then
            T.spinIcon(b, variant == "on" and enabled)
        end
    end
    if not enabled then
        b.ffPressed:show(false)
    end
    -- A label the fit pass set in the small font (UI.ffButtonFonts) keeps it: in the normal size
    -- it no longer fits the width it was measured for.
    local small = rawget(b, "ffSmall")
    local font, off = captionFonts(b, variant, small)
    if not enabled then
        font = off
    end
    if font and b.SetNormalFontObject then
        b:SetNormalFontObject(font)
        b:SetHighlightFontObject(font)
        b:SetDisabledFontObject(off)
    end
    local fs = b.GetFontString and b:GetFontString()
    if fs and fs.SetTextColor then
        local c = (variant == "help" or variant == "option-on" or variant == "view-on" or variant == "seg-on")
                and C.word
            or variant == "seg" and C.soft
            or variant == "alert" and C.red
            or variant == "danger" and DANGER_TEXT
            or enabled and ((variant == "cell" or variant == "slot") and C.muted or variant == "view" and C.soft or C.white)
            or (variant == "filter" and C.word or C.white)
        -- The game's panel buttons have gold captions; the pressed one is white.
        if T.warcraft and slice.name == "tab-active" then
            c = C.white
        elseif T.warcraft and enabled and WC_KIND[slice.name] and variant ~= "cell" and variant ~= "view" then
            c = C.gold
        end
        fs:SetTextColor(c[1], c[2], c[3], enabled and 1 or 0.5)
    end
end

function T.button(b, label)
    if rawget(b, "ffSlice") then
        return b
    end
    for _, key in ipairs({ "Left", "Middle", "Right", "Center", "LeftDisabled", "MiddleDisabled", "RightDisabled" }) do
        clear(rawget(b, key))
    end
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
        if b[getter] then
            local ok, tex = pcall(b[getter], b)
            if ok then
                clear(tex)
            end
        end
    end
    b.ffSlice = T.slice3(b, "BACKGROUND", -6, nil, "btn-gray")
    T.slice3(b, "HIGHLIGHT", 0, nil, "btn-light")
    T.slice3(b, "HIGHLIGHT", 1, nil, "btn-hover")
    local pressed = T.slice3(b, "BACKGROUND", -4, nil, "btn-pressed")
    b.ffPressed = pressed
    pressed:show(false)
    if b.HookScript then
        try(b.HookScript, b, "OnMouseDown", function(self, mouse)
            pressed:show(mouse == "LeftButton" and (not self.IsEnabled or self:IsEnabled()))
        end)
        local function release()
            pressed:show(false)
        end
        try(b.HookScript, b, "OnMouseUp", release)
        try(b.HookScript, b, "OnHide", release)
    end
    b.ffVariant = variantFor(label)
    look(b)
    if hooksecurefunc then
        for _, name in ipairs({ "SetEnabled", "Enable", "Disable" }) do
            try(hooksecurefunc, b, name, look)
        end
        -- A caption that changes (Sniper: OFF / ON, Full scan / Stop) changes the colour with it.
        try(hooksecurefunc, b, "SetText", function(self, text)
            local v = rawget(self, "ffFixed") or variantFor(text)
            if v ~= rawget(self, "ffVariant") then
                self.ffVariant = v
                look(self)
            end
        end)
    end
    return b
end

-- One button of a set whose chosen member is disabled (the Analytics periods): the Warcraft look
-- draws that one pressed in.
function T.chosen(b)
    b.ffChosen = true
    look(b)
    return b
end

-- A button given its variant afterwards ("primary", "danger", nil for the plain one); `fixed` keeps
-- it whatever the caption becomes (a page's last button is its primary one, whatever it reads).
function T.variant(b, variant, fixed)
    b.ffVariant = variant
    if fixed then
        b.ffFixed = variant
    end
    look(b)
end

-- Edit boxes and check boxes
-- A field or button of the auction house forms: the outline follows the typing, a starred search and
-- the colour the form gives a field at rest (ffRest). For the star it returns its switch.
function T.searchControl(owner, role)
    local s = rawget(owner, "ffField") or rawget(owner, "ffSlice")
    if not s then
        return
    end
    s.control = true
    if role == "star" then
        return function(active)
            if active ~= s.starred then
                s.starred = active
                s:outline(active and C.coin or C.hair)
            end
        end
    end
    if not rawget(owner, "ffField") then
        return
    end
    -- The input template's cap stands left of the box; our field has the box's own bounds.
    s.m:ClearAllPoints()
    s.m:SetAllPoints(owner)
    local function focus(typing)
        s.typing = typing
        s:outline(typing and C.word or rawget(owner, "ffRest") or C.hair)
        local hint = rawget(owner, "ghost")
        if hint and type(role) ~= "number" then
            hint:SetShown(not typing and (owner:GetText() or "") == "")
        end
    end
    for event, typing in pairs({ OnEditFocusGained = true, OnEditFocusLost = false }) do
        local function changed()
            focus(typing)
        end
        if owner:GetScript(event) then
            owner:HookScript(event, changed)
        else
            owner:SetScript(event, changed)
        end
    end
end

-- Keep native input box and check button art, checked/disabled states and hit areas.
function T.editbox(e)
    if rawget(e, "ffBg") then
        return e
    end
    -- The template's gold-edged field (InputBoxTemplate's Left, Middle, Right) under ours showed as
    -- a black box with a brown frame: our own edit box, so its pieces are emptied.
    for _, key in ipairs({ "Left", "Middle", "Right", "LeftDisabled", "MiddleDisabled", "RightDisabled" }) do
        local piece = rawget(e, key)
        if type(piece) == "table" and piece.SetAlpha then
            piece:SetAlpha(0)
        end
    end
    -- A dark field with square edges; the outline turns violet while typing and back to its rest colour after.
    local box = T.box(e, "BACKGROUND", -7, "field", e, nil, 0)
    box.m:ClearAllPoints()
    box.m:SetPoint("TOPLEFT", e, "TOPLEFT", -6, -1)
    box.m:SetPoint("BOTTOMRIGHT", e, "BOTTOMRIGHT", 2, 1)
    box.ring:ClearAllPoints()
    box.ring:SetAllPoints(box.m)
    e.ffBg, e.ffField = box.m, box
    if e.HookScript then
        try(e.HookScript, e, "OnEditFocusGained", function()
            if not box.fitControl then
                box:outline(C.blueA)
            end
        end)
        try(e.HookScript, e, "OnEditFocusLost", function()
            if not box.fitControl then
                box:outline(rawget(e, "ffRest") or C.hair)
            end
        end)
    end
    return e
end

-- The outline a field keeps while it is not being typed in (Sell at marks its field red).
function T.fieldOutline(e, color)
    local box = rawget(e, "ffField")
    if box then
        e.ffRest = color
        box:outline(color or C.hair)
    end
end

-- A switch: a round track with a round knob, violet with the knob at the right when on, grey with it
-- at the left when off. Its three shapes are white in Codex-switch (tools/make_kit.py), 2 px a unit of
-- the preview. The template's own textures are emptied (this is our own button).
local SWITCH = {
    track = { 2, 2, 78, 44 },
    edge = { 84, 2, 78, 44 },
    knob = { 166, 2, 28, 28 },
    scale = K / 2,
    off = hex("#303030"),
    offEdge = hex("#616161"),
}
-- A small filled circle, `size` units across: the switch's knob in another colour.
function T.dot(owner, size, color)
    local x, y, width, height = SWITCH.knob[1], SWITCH.knob[2], SWITCH.knob[3], SWITCH.knob[4]
    local tex = owner:CreateTexture(nil, "OVERLAY")
    tex.ff = true
    tex:SetTexture(PATH .. "switch", nil, nil, "LINEAR")
    tex:SetTexCoord(x / 256, (x + width) / 256, y / 64, (y + height) / 64)
    tex:SetSize(size, size)
    tex:SetVertexColor(color[1], color[2], color[3])
    return tex
end

function T.check(box)
    -- The disabled check too: the game's grey tick, stretched over the 40 px switch, showed on every
    -- switched-off row of Buy materials while it bought.
    for _, get in ipairs({
        "GetNormalTexture",
        "GetPushedTexture",
        "GetHighlightTexture",
        "GetCheckedTexture",
        "GetDisabledTexture",
        "GetDisabledCheckedTexture",
    }) do
        local t = box[get] and box[get](box)
        if t then
            t:SetAlpha(0)
        end
    end
    local rgb = T.rgb
    local function piece(name, layer)
        local spec = SWITCH[name]
        local x, y, width, height = spec[1], spec[2], spec[3], spec[4]
        local tex = box:CreateTexture(nil, layer)
        tex.ff = true
        tex:SetTexture(PATH .. "switch", nil, nil, "LINEAR")
        tex:SetTexCoord(x / 256, (x + width) / 256, y / 64, (y + height) / 64)
        tex:SetSize(width * SWITCH.scale, height * SWITCH.scale)
        return tex
    end
    local track, edge, knob = piece("track", "BORDER"), piece("edge", "ARTWORK"), piece("knob", "ARTWORK")
    -- A box with its own caption (the game's Buyout Mode) keeps the caption clear: the track,
    -- wider than the box, ends 4 px before the box's right edge and grows to the left.
    if rawget(box, "Text") then
        track:SetPoint("RIGHT", box, "RIGHT", -4, 0)
    else
        track:SetPoint("CENTER", box, "CENTER", 0, 0)
    end
    edge:SetAllPoints(track)
    local function show()
        local on = box:GetChecked() and true or false
        -- A switch that cannot be changed now is dimmed, as the buttons are.
        box:SetAlpha(box.IsEnabled and box:IsEnabled() == false and 0.5 or 1)
        local fill, line = on and rgb.blueA or SWITCH.off, on and rgb.blue or SWITCH.offEdge
        track:SetVertexColor(fill[1], fill[2], fill[3])
        edge:SetVertexColor(line[1], line[2], line[3])
        local shade = on and 1 or 0.776
        knob:SetVertexColor(shade, shade, shade)
        knob:ClearAllPoints()
        knob:SetPoint("LEFT", track, "LEFT", on and 18.4 or 3.5, 0)
    end
    local set = box.SetChecked
    box.SetChecked = function(self, on)
        set(self, on)
        show()
    end
    for _, name in ipairs({ "SetEnabled", "Enable", "Disable" }) do
        local original = box[name]
        if original then
            box[name] = function(self, ...)
                original(self, ...)
                show()
            end
        end
    end
    box:SetScript("PostClick", show)

    checkPaint[show] = true
    show()
    return box
end

-- A tick of a list: a square of `side`, filled with the accent and ticked while it is on.
function T.tick(parent, side)
    local b = CreateFrame("CheckButton", nil, parent)
    b:SetSize(side, side)
    local cell = T.box(b, "BACKGROUND", 0, "field")
    local mark = b:CreateTexture(nil, "ARTWORK")
    T.asset(mark, "icon-check", side * 0.72, 12)
    mark:SetPoint("CENTER")
    mark:SetVertexColor(1, 1, 1)
    local function show()
        local on = b:GetChecked() and true or false
        cell:set(on and "tick-on" or "field")
        mark:SetShown(on)
        b:SetAlpha(b:IsEnabled() == false and 0.5 or 1)
    end
    for _, name in ipairs({ "SetChecked", "SetEnabled" }) do
        local original = b[name]
        b[name] = function(self, on)
            original(self, on)
            show()
        end
    end
    b:SetScript("PostClick", show)
    b.mark = mark
    show()
    return b
end

-- Windows
local CHROME = {
    "NineSlice",
    "Bg",
    "Background",
    "TopTileStreaks",
    "Inset",
    "InsetBorderTop",
    "InsetBorderBottom",
    "InsetBorderLeft",
    "InsetBorderRight",
    "Border",
    "TitleBg",
    "PortraitFrame",
    "TopLeftCorner",
    "TopRightCorner",
    "BotLeftCorner",
    "BotRightCorner",
    "TopBorder",
    "BottomBorder",
    "LeftBorder",
    "RightBorder",
    "Shadows",
}
local function stripChrome(frame)
    for _, key in ipairs(CHROME) do
        clear(rawget(frame, key))
    end
    hideRegions(frame)
end

-- The close button, a thin cross. The Warcraft look keeps the game's own: red with the gold cross.
function T.closeButton(b)
    if rawget(b, "ffBg") then
        return b
    end
    if T.warcraft then
        b.ffBg = true
        return b
    end
    -- Use the standard button hit area and a visible close glyph on the branded shell.
    for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }) do
        if b[getter] then
            local ok, tex = pcall(b[getter], b)
            if ok then
                clear(tex)
            end
        end
    end
    b.ffBg = true
    local x = picture(b, "OVERLAY", 0, "control-close")
    T.asset(x, "control-close", 15)
    x:SetPoint("CENTER", b, "CENTER", 0, 0)
    b.ffCross = x
    x:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    local hover = T.rect(b, "HIGHLIGHT", 0, C.red, 0.25)
    hover:SetAllPoints()
    return b
end

-- The art of a list or table panel: a rounded panel in place of the flat plate.
function T.panelArt(frame, art)
    if art and art.SetAlpha then
        art:SetAlpha(0)
    end
    if not rawget(frame, "ffBg") then
        T.surface(frame, C.plate, C.hair)
    end
end

-- A card shared with a fixed footer can keep its backdrop on the page
-- while the table on top changes opacity.
function T.panel(frame, color, line, backdropOwner)
    if type(frame) ~= "table" then
        return frame
    end
    stripChrome(frame)
    local bg = rawget(frame, "ffBg")
    local c = color or C.plate
    local card = (not color and line == nil) or (color == C.panel and line == C.line)
    local previousCard = rawget(frame, "ffCard")
    if previousCard then
        -- Re-applying the panel must not replace its cut texture with
        -- a solid rectangle or allocate four new straight edges.
        local fill = card and C.panel or c
        previousCard.m:SetAlpha(1)
        previousCard.m:SetVertexColor(fill[1], fill[2], fill[3], 1)
        previousCard.ring:SetAlpha(1)
        previousCard:outline(line ~= false and (line or C.line) or nil, card and 0.8 or 1)
        return frame
    end
    if not bg and card then
        local panel = T.box(backdropOwner or frame, "BACKGROUND", -7, "panel", frame)
        frame.ffCard = panel
        frame.ffBg, frame.ffEdge = panel.m, { panel.ring }
        return frame
    end
    if not bg then
        bg = T.rect(frame, "BACKGROUND", -7, c)
        bg:SetAllPoints()
        frame.ffBg = bg
    else
        bg:SetColorTexture(c[1], c[2], c[3], 1)
    end
    if line ~= false then
        T.border(frame, line or C.line)
    end
    return frame
end

-- The hairline between the trading groups and Settings, at the menu's live depth.
function T.navRule(rule, anchor, depth, left, right)
    T.panelRule(rule, anchor, depth, left, right)
end

function T.navPosition(row)
    local selected, bar = row.selected, rawget(row, "ffBar")
    if not bar then
        return
    end
    bar:SetWidth(fontRatios.exact and 3 or T.metrics.nav.bar)
    selected:ClearAllPoints()
    selected:SetTexture(PATH .. "fade")
    selected:SetTexCoord(0, 1, 0, 1)
    selected:SetVertexColor(C.accentSoft[1], C.accentSoft[2], C.accentSoft[3], 1)
    selected:SetAllPoints(row)
    bar:SetColorTexture(C.blue[1], C.blue[2], C.blue[3], 1)
    bar:SetShown(not (T.warcraft and rawget(row, "ffWcNav")) and selected:IsShown())
    if T.warcraft and rawget(row, "ffWcNav") then
        selected:SetColorTexture(0, 0, 0, 0)
    end
end

local function chipCountTint(badge, on)
    if not badge then
        return
    end
    local c = on and C.word or C.muted
    badge.text:SetTextColor(c[1], c[2], c[3])
end

local function navInk(icon, on)
    local c = on and C.word or C.muted
    icon:SetVertexColor(c[1], c[2], c[3])
end

function T.refreshChipInk()
    for _, chip in ipairs(UI.chips or {}) do
        local paint = rawget(chip.row, "ffPaint")
        if paint then
            paint(chip.on)
        end
    end
end

-- A single light follows the selection. Only its texture grows, so text
-- stays on the pixel grid even when the tab strip wraps to a second line.
function UI.common.motionMark(layer)
    local light = layer:CreateTexture(nil, "OVERLAY", nil, 1)
    light:Hide()
    local group = light:CreateAnimationGroup()
    local stretch = group:CreateAnimation("Scale")
    stretch:SetScaleTo(1, 1)
    stretch:SetSmoothing("OUT")
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetSmoothing("IN")
    local mark = {}
    function mark:play(control, vertical, reverse, duration)
        if not control:IsVisible() then
            return
        end
        layer:SetFrameStrata(control:GetFrameStrata())
        layer:SetFrameLevel(control:GetFrameLevel() + 1)
        light:ClearAllPoints()
        if UI.classic then
            light:SetColorTexture(1, 0.82, 0, 1)
        else
            light:SetColorTexture(C.word[1], C.word[2], C.word[3], 1)
        end
        if vertical then
            local nav = UI.theme and UI.theme.metrics.nav
            local trim = nav and nav.trim or 2
            light:SetWidth(nav and nav.bar or 2)
            light:SetPoint("TOPLEFT", control, "TOPLEFT", 0, -trim)
            light:SetPoint("BOTTOMLEFT", control, "BOTTOMLEFT", 0, trim)
            stretch:SetOrigin("CENTER", 0, 0)
            stretch:SetScaleFrom(1, 0.15)
        else
            light:SetHeight(2)
            light:SetPoint("BOTTOMLEFT", control, "BOTTOMLEFT", 1, 0)
            light:SetPoint("BOTTOMRIGHT", control, "BOTTOMRIGHT", -1, 0)
            stretch:SetOrigin(reverse and "RIGHT" or "LEFT", 0, 0)
            stretch:SetScaleFrom(0.12, 1)
        end
        stretch:SetDuration(duration)
        fade:SetDuration(duration)
        light:Show()
        group:Play()
    end
    function mark:stop()
        light:Hide()
        pcall(group.Stop, group)
    end
    return mark
end

-- The open page has a violet wash fading to the right and a 3 px accent
-- bar on its left edge. Other pages have muted text and a faint hover.
function T.nav(row)
    -- A translucent highlight follows the open page and its icon.
    local selected, highlight = row.selected, row.highlight
    local function paint(on)
        local bar = rawget(row, "ffBar")
        local dress = T.warcraft and rawget(row, "ffWcNav")
        if bar then
            bar:SetShown(on and not dress and not rawget(row, "ffChip"))
        end
        if dress then
            -- The auction house's category button: gold caption, white and lit while open. The
            -- Codex wash under it goes: navPosition and the page change set its picture again.
            selected:SetAlpha(0)
            selected:SetColorTexture(0, 0, 0, 0)
            dress.lit:SetShown(on)
        end
        if row.label then
            local t = on and C.white or C.muted
            if rawget(row, "ffChip") then
                t = on and C.word or C.soft
            end
            if T.warcraft and rawget(row, "ffChip") then
                t = on and C.white or C.soft
            elseif dress then
                t = on and C.white or C.gold
            end
            local font = rawget(row, "ffChip")
                    and (on and T.strong("ForeverFlipPageTabOn", 10.54, C.word) or T.text(
                        "ForeverFlipPageTab",
                        10.54,
                        C.soft
                    ))
                or (
                    on and T.strong("ForeverFlipSidebarOn", 13.2, C.white)
                    or T.text("ForeverFlipSidebar", 13.2, C.muted)
                )
            row.label:SetFontObject(font or T.fontObject("GameFontHighlightSmall"))
            row.label:SetTextColor(t[1], t[2], t[3])
        end
        local box = rawget(row, "ffChipBox")
        if box then
            box:set(on and "chip-on" or "chip")
            chipCountTint(rawget(row, "ffBadge"), on)
        end
        local icon = rawget(row, "ffNavIcon")
        if icon then
            navInk(icon, on)
        end
    end
    if not rawget(row, "ffBox") then
        selected:ClearAllPoints()
        selected:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        selected:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
        -- Use a tintable alpha ramp so the wash fades along the x axis.
        local a = C.accentSoft
        selected:SetTexture(PATH .. "fade")
        selected:SetVertexColor(a[1], a[2], a[3])
        local bar = T.rect(row, "ARTWORK", 1, C.blue)
        local trim = rawget(row, "ffChip") and 0 or T.metrics.nav.trim
        bar:SetWidth(T.metrics.nav.bar)
        bar:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -trim)
        bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, trim)
        row.ffBar = bar
        highlight:ClearAllPoints()
        highlight:SetAllPoints(row)
        T.asset(highlight, "btn-light")
        local show, hide = selected.Show, selected.Hide
        selected.Show = function(self, ...)
            paint(true)
            return show(self, ...)
        end
        selected.Hide = function(self, ...)
            paint(false)
            return hide(self, ...)
        end
        row.ffPaint = paint
        row.ffBox = true
        if T.warcraft and not rawget(row, "ffChip") then
            -- Weapons, Armor ... of the Buy tab: a 136 pixel picture around a 132 pixel button.
            local normal = row:CreateTexture(nil, "BACKGROUND", nil, -2)
            normal.ff = true
            atlas(normal, "auctionhouse-nav-button")
            band(normal, row, 32, 2, 2)
            local lit = row:CreateTexture(nil, "ARTWORK", nil, -1)
            lit.ff = true
            atlas(lit, "auctionhouse-nav-button-select")
            band(lit, row, 21)
            lit:SetAlpha(SELECT_GLOW)
            -- The Buy tab's categories stand close together: 24 pixel rows (UI.layoutMenu steps
            -- by T.expert.menuStep, set in applyPreferences).
            row:SetHeight(24)
            if lit.SetBlendMode then
                lit:SetBlendMode("ADD")
            end
            atlas(highlight, "auctionhouse-nav-button-highlight")
            band(highlight, row, 21)
            highlight:SetVertexColor(1, 1, 1, 1)
            row.ffWcNav = { normal = normal, lit = lit }
        end
    end
    paint(selected.IsShown and selected:IsShown() and true or false)
end

-- The line icon in front of a menu entry (Media/Codex-icon-*.tga, drawn by tools/icons from Lucide):
-- grey, and violet while its page is open. The label moves right to make room.
function T.navIcon(row, name)
    if rawget(row, "ffNavIcon") then
        return row.ffNavIcon
    end
    local icon = row:CreateTexture(nil, "ARTWORK", nil, 2)
    icon.ff = true
    T.asset(icon, "icon-" .. name, T.metrics.nav.icon, 18)
    icon:SetPoint("LEFT", row, "LEFT", T.metrics.nav.inset, 0)
    local selected = row.selected
    local on = selected and selected.IsShown and selected:IsShown()
    local c = on and C.word or C.muted
    icon:SetVertexColor(c[1], c[2], c[3])
    row.ffNavIcon, row.ffNavName = icon, name
    if row.label then
        row.label:ClearAllPoints()
        local m = T.metrics.nav
        row.label:SetPoint("LEFT", row, "LEFT", m.inset + m.icon + m.gap, 0)
        row.label:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    end
    return icon
end

-- A page of the open menu group as a tab: a square cell on the panel with a thin outline; the open
-- one takes the accent's fill and edge, with the cut corners of a button. The row keeps its menu
-- parts (selected, label, icon), so whatever shows or hides `selected` also paints the tab.
function T.chip(row)
    if rawget(row, "ffChip") then
        return row
    end
    row.ffChip = true
    T.nav(row)
    row.selected:SetAlpha(0)
    -- Keep tab text on one line. The final inset absorbs rounding in hinted
    -- fonts for labels without counters, including the longer Settings titles.
    row.label:SetWordWrap(false)
    row.ffChipBox = T.box(row, "BACKGROUND", -2, "chip")
    if T.warcraft and row.highlight then
        atlas(row.highlight, "auctionhouse-nav-button-secondary-highlight")
        band(row.highlight, row, 21)
        row.highlight:SetVertexColor(1, 1, 1, 1)
    end
    local bar = rawget(row, "ffBar")
    if bar then
        bar:Hide()
    end
    local icon = rawget(row, "ffNavIcon")
    if icon then
        icon:ClearAllPoints()
        T.asset(icon, "icon-" .. row.ffNavName, T.metrics.chip.icon, 14)
    end
    T.fitChip(row, tonumber((row:GetWidth())) or 0)
    local paint = rawget(row, "ffPaint")
    if paint then
        paint(row.selected:IsShown() and true or false)
    end
    return row
end

-- How many entries a tab's page has, beside the caption. A missing count hides it.
function T.chipCount(row, value)
    local b = rawget(row, "ffBadge")
    if not b then
        local fs = row:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(T.mono("ForeverFlipChipCount", 9.7, C.muted) or T.fontObject("GameFontHighlightSmall"))
        b = { text = fs, digits = 0, place = 0, most = 0 }
        row.ffBadge = b
    end
    local n = tonumber(value)
    row.count = n
    local shown = n ~= nil and n >= 0
    local digits = shown and #tostring(n) or 0
    -- The counts change every few seconds during a scan. Inside its place a new number moves nothing.
    local kept = digits > 0 and b.digits > 0 and digits <= b.place
    b.text:SetText(shown and tostring(n) or "")
    b.text:SetShown(shown)
    b.digits = digits
    if not kept then
        -- The width the layout gave: the client's own is rounded, and a tab exactly as wide as its
        -- text closed its gaps with one redraw and opened them with the next.
        T.fitChip(row, rawget(row, "ffChipWidth") or tonumber((row:GetWidth())) or 0)
    end
    local on = row.selected and row.selected.IsShown and row.selected:IsShown()
    chipCountTint(b, on)
end

-- The advances of the printable ASCII letters in Codex-Body.ttf (2048 to the em). Adding up rounded
-- GetStringWidth results across a row of nine tabs moved the last ones by several pixels. Other
-- scripts, the open tab's bold caption and larger text use the client's own measure.
-- stylua: ignore
local advances = {
    602, 616, 954, 1281, 1169, 1774, 1735, 499, 654, 654, 904, 1483, 590, 867, 470, 845,
    1169, 1169, 1169, 1169, 1169, 1169, 1169, 1169, 1169, 1169, 590, 618, 1483, 1483, 1483, 972,
    2070, 1398, 1243, 1342, 1520, 1097, 1058, 1487, 1539, 577, 1169, 1257, 1020, 1946, 1622, 1634,
    1214, 1634, 1297, 1152, 1136, 1489, 1346, 2025, 1279, 1198, 1236, 654, 821, 654, 965, 900,
    661, 1103, 1274, 1001, 1284, 1134, 678, 1284, 1227, 496, 496, 1078, 655, 1867, 1227, 1270,
    1274, 1284, 754, 920, 735, 1227, 1038, 1567, 995, 1049, 980, 654, 519, 654, 1483,
}
local function chipTextWidth(fs, size)
    local text = fs:GetText() or ""
    local units = 0
    if (T.textDelta or 0) == 0 and text:match("^[ -~]+$") and ownFace(C.muted) then
        for i = 1, #text do
            units = units + advances[text:byte(i) - 31]
        end
    end
    local measure = fs.GetUnboundedStringWidth or fs.GetStringWidth
    local actual = tonumber((measure(fs))) or 0
    if units > 0 then
        return math.max(units / 2048 * size, actual)
    end
    return actual > 0 and actual or #text * 6
end

-- The width a tab needs for its icon, caption and count. The count has a place of so many digits.
local function chipParts(row)
    local badge = rawget(row, "ffBadge")
    local count = badge and badge.text:IsShown() and math.max(badge.digits, badge.place) * 5.7 or 0
    return chipTextWidth(row.label, 10), count
end

-- The digits a tab's count has room for: three from the start, more once a longer number was shown.
-- `tight`: only as many as it has shown.
function T.chipPlace(row, tight)
    local b = rawget(row, "ffBadge")
    if b and b.digits > 0 then
        b.most = math.max(b.most, b.digits)
        b.place = tight and b.most or math.max(b.most, 3)
    end
end
-- The strategies of the Journal stand closer to their icon and count than a page's own tabs.
local function chipGap(row)
    local m = T.metrics.chip
    return tostring(rawget(row, "id") or ""):find("^journal:") and m.tight or m.gap
end
function T.chipWidth(row)
    local m, gap = T.metrics.chip, chipGap(row)
    local label, count = chipParts(row)
    return label + 2 * m.inset + (rawget(row, "ffNavIcon") and m.icon + gap or 0) + (count > 0 and count + gap or 0)
end

-- Centres the icon, the caption and the count of a tab as one group. A tab narrower than its text
-- first closes the gaps, then drops the icon, and only then cuts the caption.
function T.fitChip(row, width)
    local m = T.metrics.chip
    local icon = rawget(row, "ffNavIcon")
    local badge = rawget(row, "ffBadge")
    local label, count = chipParts(row)
    local gap, inset = chipGap(row), m.inset
    local function total()
        return (icon and m.icon + gap or 0) + label + (count > 0 and count + gap or 0)
    end
    -- Half a pixel is the rounding of a width that was made to fit.
    local function over()
        return width > 0 and total() > width - 2 * inset + 0.5
    end
    if over() then
        gap, inset = 3, 3
    end
    if icon then
        local fits = not over()
        icon:SetShown(fits)
        if not fits then
            icon = nil
        end
    end
    local left = math.max(inset, math.floor((width - total()) / 2 + 0.5))
    if icon then
        icon:ClearAllPoints()
        icon:SetPoint("LEFT", row, "LEFT", left, 0)
        left = left + m.icon + gap
    end
    row.label:ClearAllPoints()
    row.label:SetPoint("LEFT", row, "LEFT", left, 0)
    if count > 0 then
        local at = math.min(left + label + gap, width > 0 and width - inset - count or math.huge)
        badge.text:ClearAllPoints()
        badge.text:SetPoint("LEFT", row, "LEFT", at, 0)
        row.label:SetPoint("RIGHT", row, "LEFT", at - 1, 0)
    else
        row.label:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    end
end

-- The count at the right of a menu entry (the site's .b): grey, violet on the open entry, red when
-- it asks for action. Nil or zero hides it.
function T.badge(row, value, red)
    local b = rawget(row, "ffBadge")
    if not b then
        b = { text = row:CreateFontString(nil, "OVERLAY") }
        b.text:SetFontObject(T.mono("ForeverFlipBadge", 10, C.muted) or T.fontObject("GameFontHighlightSmall"))
        b.text:SetPoint("RIGHT", row, "RIGHT", -10, 0)
        b.box = T.box(row, "ARTWORK", 3, "badge", b.text, 14, 6)
        row.ffBadge = b
    end
    local n = tonumber(value)
    local shown = n ~= nil and n > 0
    b.text:SetText(shown and tostring(n) or "")
    b.text:SetShown(shown)
    local on = row.selected and row.selected.IsShown and row.selected:IsShown()
    b.box:set(red and "badge-red" or on and "badge-on" or "badge")
    b.box:show(shown)
    local c = (red or on) and C.white or C.muted
    b.text:SetTextColor(c[1], c[2], c[3])
    return b
end

-- The figures over the overview: a row of equal cards, each with its icon in a tinted square, the
-- caption, the figure and one line about it. `specs`: { icon, caption, colour }.
function T.kpis(parent, specs, h)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(h)
    local m = T.metrics.tile
    local tiles, lastWidth = {}, nil
    local function place()
        local left, right = row.GetLeft and row:GetLeft(), row.GetRight and row:GetRight()
        local w = left and right and right - left or tonumber((row:GetWidth())) or 0
        if w <= 0 then
            w = UI.PAGE_WIDTH
        end
        if w == lastWidth then
            return
        end
        lastWidth = w
        local each = (w - m.gap * (#tiles - 1)) / #tiles
        for i, tile in ipairs(tiles) do
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", row, "TOPLEFT", (i - 1) * (each + m.gap), 0)
            tile:SetSize(each, h)
        end
    end
    for i, spec in ipairs(specs) do
        local tile = CreateFrame("Frame", nil, row)
        T.panel(tile, C.panel, C.line)
        local tone = C[spec[3] or "word"]
        -- The light in the upper right corner: Codex-halo fades out from its middle, of which the
        -- card shows the lower left part.
        local halo = tile:CreateTexture(nil, "BACKGROUND", nil, 5)
        halo.ff = true
        halo:SetTexture(PATH .. "halo")
        halo:SetTexCoord(0, 0.504, 0.43, 1)
        halo:SetSize(167, 48.5)
        halo:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -1, -1)
        halo:SetVertexColor(tone[1], tone[2], tone[3], 0.09)
        -- The game's panels have no coloured light in their corner.
        halo:SetShown(not T.warcraft)
        tile.halo = halo
        local square = T.rect(tile, "BACKGROUND", 6, tone, 0.12)
        square:SetSize(m.square, m.square)
        square:SetPoint("LEFT", tile, "LEFT", m.inset, 0)
        local icon = tile:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("CENTER", square, "CENTER", 0, 0)
        T.asset(icon, "icon-" .. spec[1], m.icon, m.icon)
        icon:SetVertexColor(tone[1], tone[2], tone[3])
        local function line(font, y)
            local fs = tile:CreateFontString(nil, "OVERLAY")
            fs:SetFontObject(font)
            fs:SetPoint("LEFT", tile, "TOPLEFT", m.text, -y + T.TEXT_LIFT)
            fs:SetPoint("RIGHT", tile, "TOPRIGHT", -6, -y + T.TEXT_LIFT)
            fs:SetJustifyH("LEFT")
            fs:SetWordWrap(false)
            return fs
        end
        tile.label = line(T.tracked("ForeverFlipKpiLabel", 8.8, C.muted), 15.5)
        tile.label:SetText(T.caps(tostring(spec[2] or "")))
        local figures = T.figure("ForeverFlipKpiValue", 16.7, C.white)
        tile.value = line(figures, 30.8)
        T.sum(tile, tile.value, {
            font = figures,
            coin = 12.7,
            near = 3.6,
            between = 5.2,
            side = "LEFT",
            icons = function()
                return U.tileMoneyIcons
            end,
        })
        tile.sub = line(T.text("ForeverFlipKpiSub", 9.7, C.muted), 47.8)
        function tile:set(text, color, note)
            local c = color or C.white
            self.value:SetText(text or "")
            self.value:SetTextColor(c[1], c[2], c[3])
            self.sub:SetText(note or "")
        end
        tile:set("—")
        tiles[i] = tile
    end
    row:SetScript("OnSizeChanged", place)
    row:SetScript("OnShow", place)
    row.place, row.tiles = place, tiles
    place()
    return row
end

-- A column of a chart with round upper corners: its cap keeps its shape while the body under it
-- grows. `T.column(owner)` gives set(x, width, height, top, bottom) over a baseline.
local COLUMN_CAP = 7
function T.column(owner)
    local cap, body = owner:CreateTexture(nil, "ARTWORK"), owner:CreateTexture(nil, "ARTWORK")
    cap.ff, body.ff = true, true
    local column = {}
    local function paint(texture, top, bottom)
        local ok = texture.SetGradient
            and CreateColor
            and pcall(
                texture.SetGradient,
                texture,
                "VERTICAL",
                CreateColor(bottom[1], bottom[2], bottom[3], 1),
                CreateColor(top[1], top[2], top[3], 1)
            )
        if not ok then
            texture:SetVertexColor(top[1], top[2], top[3])
        end
    end
    local function mix(a, b, share)
        return { a[1] + (b[1] - a[1]) * share, a[2] + (b[2] - a[2]) * share, a[3] + (b[3] - a[3]) * share }
    end
    -- `down`: the column hangs under the baseline (a loss).
    function column.set(x, y, width, height, top, bottom, down)
        local first = math.min(COLUMN_CAP, height)
        local side, away = down and "TOP" or "BOTTOM", down and -1 or 1
        cap:SetTexture(PATH .. "column")
        body:SetColorTexture(1, 1, 1, 1)
        cap:SetTexCoord(0, 1, down and first / COLUMN_CAP or 0, down and 0 or first / COLUMN_CAP)
        cap:SetSize(width, first)
        body:SetSize(width, math.max(0.01, height - first))
        body:SetShown(height > first)
        cap:ClearAllPoints()
        body:ClearAllPoints()
        body:SetPoint(side, owner, "BOTTOMLEFT", x, y)
        cap:SetPoint(side, owner, "BOTTOMLEFT", x, y + away * (height - first))
        local edge = mix(top, bottom, first / height)
        paint(cap, down and edge or top, down and top or edge)
        paint(body, down and bottom or edge, down and edge or bottom)
        cap:Show()
    end
    column.cap, column.body = cap, body
    return column
end

-- The two ends of a chart's colour ramp: the colour lit by a third of white over the colour a little
-- darkened.
function T.ramp(color)
    local light, dark = {}, {}
    for i = 1, 3 do
        light[i], dark[i] = color[i] * 0.65 + 0.35, color[i] * 0.84
    end
    return light, dark
end

-- A line icon on the left of a text button (Full scan, Sniper, Check all), the text moved right of it.
function T.buttonIcon(button, name, color, offset)
    if rawget(button, "ffIcon") then
        return button.ffIcon
    end
    local icon = picture(button, "OVERLAY", 2, "icon-" .. name, 14.9)
    local c = color or C.white
    icon:SetVertexColor(c[1], c[2], c[3])
    local fs = button.GetFontString and button:GetFontString()
    if fs then
        fs:ClearAllPoints()
        fs:SetPoint("CENTER", button, "CENTER", 10.5 + (offset or 0), 0)
        icon:SetPoint("RIGHT", fs, "LEFT", -6.1, 0)
    else
        icon:SetPoint("LEFT", button, "LEFT", 9, 0)
    end
    if (button == UI.scanButton or button == UI.sniperButton) and icon.CreateAnimationGroup then
        local ok, group = pcall(icon.CreateAnimationGroup, icon)
        if ok and group and group.CreateAnimation then
            local turn = group:CreateAnimation("Rotation")
            if turn and turn.SetDegrees then
                turn:SetDegrees(-360)
                turn:SetDuration(3)
                group:SetLooping("REPEAT")
                icon.ffSpin = group
            end
        end
    end
    button.ffIcon = icon
    look(button)
    return icon
end

-- Lua 5.1's string.upper uses the host locale on each byte, including UTF-8 continuation bytes.
-- The capitals of the languages the addon speaks: the ASCII letters and the Cyrillic ones.
local capitals = {}
for byte = string.byte("a"), string.byte("z") do
    capitals[string.char(byte)] = string.char(byte - 32)
end
for i = 0, 31 do
    -- U+0430..U+044F over U+0410..U+042F.
    local small = i < 16 and string.char(208, 176 + i) or string.char(209, 112 + i)
    capitals[small] = string.char(208, 144 + i)
end
for small, capital in pairs({ ["і"] = "І", ["ї"] = "Ї", ["є"] = "Є", ["ґ"] = "Ґ" }) do
    capitals[small] = capital
end
local function raised(text)
    return (text:gsub("[a-z]", capitals):gsub("[\208-\210][\128-\191]", capitals))
end
function T.caps(text)
    if type(text) ~= "string" or not text:find("[a-z\208-\210]") then
        return text
    end
    if not text:find("|", 1, true) then
        return raised(text)
    end
    local keep = {}
    local function hold(x)
        keep[#keep + 1] = x
        return "\1" .. #keep .. "\2"
    end
    text = text:gsub("|T.-|t", hold):gsub("|A.-|a", hold):gsub("|H.-|h", hold)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", hold):gsub("|cn[%w_]+:", hold):gsub("|[rhn]", hold)
    text = raised(text)
    return (text:gsub("\1(%d+)\2", function(i)
        return keep[tonumber(i)]
    end))
end

-- A column header of a results table: monospaced muted text on the head grey, as on the site.
function T.header(h, sharedBand)
    -- The model's headers are in capitals (thead th: uppercase).
    if not rawget(h, "ffCaps") and h.SetText then
        h.ffCaps = true
        -- GetText still answers the header's own words (the sort and the tests find columns by them).
        local setText, getText = h.SetText, h.GetText
        h.SetText = function(self, value)
            self.ffWords = value
            return setText(self, T.caps(value))
        end
        if getText then
            h.GetText = function(self)
                local words = rawget(self, "ffWords")
                if words ~= nil then
                    return words
                end
                return getText(self)
            end
        end
        local shown = getText and getText(h)
        if shown then
            h:SetText(shown)
        end
    end
    for _, key in ipairs({ "Left", "Middle", "Right" }) do
        clear(rawget(h, key))
    end
    hideRegions(h)
    local font = T.monoFont() or T.fontObject("GameFontHighlightSmall")
    if font and h.SetNormalFontObject then
        h:SetNormalFontObject(font)
        h:SetHighlightFontObject(font)
        h:SetDisabledFontObject(font)
    end
    local fs = h.GetFontString and h:GetFontString()
    if fs and fs.SetFontObject and font then
        fs:SetFontObject(font)
    end
    if fs and fs.SetTextColor then
        fs:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
    end
    if not sharedBand and not rawget(h, "ffTile") then
        h.ffTile = T.rect(h, "BACKGROUND", -6, C.head)
        h.ffTile:SetAllPoints(h)
    end
end

-- The progress strip.
function T.progress(bar)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(C.word[1], C.word[2], C.word[3])
end

-- The track and thumb of our scroll bars are flat strips (the three parts the game's art has join
-- into one); the arrows are chevrons from the icon sheet.
function T.scrollPart(texture, name)
    local s = STYLE[name]
    if s and not T.iconCoord(name) then
        texture:SetColorTexture(s[1][1], s[1][2], s[1][3], s[2])
        return
    end
    T.asset(texture, name)
end

local BUTTON_TEXTURES = { "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture", "GetHighlightTexture" }

-- Existing Button click handlers and native hit areas stay in place.
function T.glyph(button, name, size)
    for _, getter in ipairs(BUTTON_TEXTURES) do
        if button[getter] then
            clear(button[getter](button))
        end
    end
    local glyph = picture(button, "ARTWORK", 0, name, size)
    glyph:SetPoint("CENTER", button, "CENTER", 0, 0)
    local hover = picture(button, "HIGHLIGHT", 0, "btn-light")
    hover:SetAllPoints()
    if hooksecurefunc then
        local function tint(b)
            local shade = (not b.IsEnabled or b:IsEnabled()) and 1 or 0.4
            glyph:SetVertexColor(shade, shade, shade)
        end
        for _, method in ipairs({ "SetEnabled", "Enable", "Disable" }) do
            try(hooksecurefunc, button, method, tint)
        end
        tint(button)
    end
    return glyph
end

-- The preview's item icon: a dark square with a white hairline over its edge.
function T.itemRim(owner, icon)
    snapContour(icon)
    local rim = owner:CreateTexture(nil, "OVERLAY", nil, 1)
    rim.ff = true
    sliced(rim, "square-ring")
    rim:SetVertexColor(1, 1, 1, 0.23)
    rim:SetAllPoints(icon)
    if hooksecurefunc then
        rim:Hide()
        try(hooksecurefunc, icon, "SetTexture", function(_, asset)
            if not F.Compat.secret(asset) then
                rim:SetShown(asset ~= nil and not rawget(rim, "bare"))
            end
        end)
    end
    return rim
end

function T.tab(tab, selected, flat)
    local plate = rawget(tab, "ffTabPlate")
    if not plate then
        for _, field in ipairs({
            "Left",
            "Middle",
            "Right",
            "LeftActive",
            "MiddleActive",
            "RightActive",
            "LeftDisabled",
            "MiddleDisabled",
            "RightDisabled",
            "HighlightTexture",
        }) do
            clear(rawget(tab, field))
        end
        hideRegions(tab)
        plate = T.slice3(tab, "BACKGROUND", -6, flat and 26 or 21, flat and "tab-flat" or "tab-idle")
        tab.ffTabPlate = plate
        T.slice3(tab, "HIGHLIGHT", 0, flat and 26 or 21, "btn-light")
        if flat then
            -- The site's open tab: a violet line under the label.
            local line = T.rect(tab, "ARTWORK", 2, C.blue)
            line:SetHeight(2)
            line:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 12, 3)
            line:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", -12, 3)
            tab.ffTabLine = line
        end
    end
    if flat then
        plate:set("tab-flat")
        plate:show(selected and true or false)
        local line = rawget(tab, "ffTabLine")
        if line then
            line:SetShown(selected and true or false)
        end
        return plate
    end
    plate:set(selected and "tab-active" or "tab-idle")
    return plate
end

-- The scroll track and thumb are too thin for a rounded corner: a flat strip, 4 px wide.
local function verticalSlice(bar, name)
    local s = STYLE[name]
    local strip = T.rect(bar, "BACKGROUND", -5, s[1], s[2])
    strip:SetWidth(4)
    strip:SetPoint("TOP", bar, "TOP", 0, 0)
    strip:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
end

local sliders = setmetatable({}, { __mode = "k" })
function T.scrollbar(bar)
    if sliders[bar] then
        return
    end
    local thumb = rawget(bar, "ThumbTexture")
    if thumb then
        sliders[bar] = true
        thumb:SetTexCoord(0, 1, 0, 1)
        local s = STYLE["scroll-thumb"]
        thumb:SetColorTexture(s[1][1], s[1][2], s[1][3], s[2])
        thumb:SetSize(4, 24)
        verticalSlice(bar, "scroll-track")
        for _, direction in ipairs({ "Up", "Down" }) do
            local arrow = rawget(bar, "Scroll" .. direction .. "Button")
            if arrow then
                T.glyph(arrow, direction == "Up" and "scroll-up" or "scroll-down", 16)
            end
        end
        return
    end
    local track = rawget(bar, "Track")
    thumb = track and rawget(track, "Thumb")
    if not thumb then
        return
    end
    sliders[bar] = true
    hideRegions(bar)
    hideRegions(track)
    hideRegions(thumb)
    clear(rawget(bar, "Background"))
    verticalSlice(track, "scroll-track")
    verticalSlice(thumb, "scroll-thumb")
    for _, direction in ipairs({ "Up", "Down" }) do
        local arrow = rawget(bar, direction == "Up" and "Back" or "Forward")
        if arrow then
            clear(rawget(arrow, "Texture"))
            clear(rawget(arrow, "Overlay"))
            T.glyph(arrow, direction == "Up" and "scroll-up" or "scroll-down", 16)
        end
    end
end

-- Tooltips are shared with the game. Keep their original visual state per use.
local function mute(region, hidden)
    if region and region.GetAlpha and region.SetAlpha and hidden[region] == nil then
        hidden[region] = region:GetAlpha() or 1
        region:SetAlpha(0)
    end
end

local function scopedSurface(frame, file, clearOnTooltip)
    local surface = rawget(frame, "ffSurface")
    if surface then
        return surface
    end
    if not frame.HookScript then
        return
    end
    local art = T.slice9(frame, "BACKGROUND", -5, file)
    local hidden = {}
    local function restore()
        art:show(false)
        for _, piece in ipairs(surface and surface.extra or {}) do
            piece:Hide()
        end
        for widget, alpha in pairs(hidden) do
            widget:SetAlpha(alpha)
            hidden[widget] = nil
        end
    end
    if not try(frame.HookScript, frame, "OnHide", restore) then
        restore()
        return
    end
    if clearOnTooltip and not try(frame.HookScript, frame, "OnTooltipCleared", restore) then
        restore()
        return
    end
    surface = { art = art, hidden = hidden }
    frame.ffSurface = surface
    return surface
end

function T.tooltip(tip, item)
    if tip.IsForbidden and tip:IsForbidden() then
        return
    end
    local surface = scopedSurface(tip, "tooltip", true)
    if surface then
        for _, key in ipairs({ "NineSlice", "TopOverlay", "BottomOverlay" }) do
            mute(rawget(tip, key), surface.hidden)
        end
        surface.art:show(true)
        -- GameTooltip can retain GetItem() across SetOwner/SetText.
        -- Hide both regions even if the next item lookup is restricted.
        for _, piece in ipairs(surface.extra or {}) do
            piece:Hide()
        end
        if item then
            try(T.tooltipIcon, tip, surface)
        end
    end
end

-- The item's large icon beside an item tooltip, as in the concept: our own texture on the tooltip's
-- outer left edge; the game's lines are not moved. It goes when the tooltip is cleared or hidden.
function T.tooltipIcon(tip, surface)
    local link = tip.GetItem and select(2, tip:GetItem())
    if F.Compat.secret(link) or type(link) ~= "string" then
        return
    end
    local id = tonumber(link:match("item:(%d+)"))
    local file = id and F.Compat.itemIcon(id)
    if not file then
        return
    end
    local icon = rawget(tip, "ffIcon")
    if not icon then
        icon = tip:CreateTexture(nil, "ARTWORK")
        icon:SetSize(40, 40)
        icon:SetPoint("TOPRIGHT", tip, "TOPLEFT", -3, -1)
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        local rim = picture(tip, "OVERLAY", 1, "item-rim")
        rim:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
        rim:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
        tip.ffIcon, tip.ffIconRim = icon, rim
        surface.extra = { icon, rim }
    end
    icon:SetTexture(file)
    icon:Show()
    tip.ffIconRim:Show()
end

function T.editor(frame)
    return T.slice9(frame, "BACKGROUND", -7, "editor")
end

-- A thin pale-gold line that fades out at both ends, the rule of the 10 December build.
T.TIP_RULE = PATH .. "tooltip-rule"
function T.tipRule(width)
    return ("|T%s:2:%d|t"):format(T.TIP_RULE, math.max(1, math.floor(width + 0.5)))
end

-- The status line: gold text in a box of its own with a dark border.
function T.statusBox(label)
    if type(label) ~= "table" or rawget(label, "ffBox") then
        return
    end
    -- The model's .statusline: plain text at the right of the toolbar, no box, in the soft grey.
    label.ffBox = true
    local font = T.text("ForeverFlipStatus", 11.4, C.muted)
    if font and label.SetFontObject then
        label:SetFontObject(font)
    end
    if label.SetJustifyH then
        label:SetJustifyH("RIGHT")
    end
end

-- UI.skin falls back here when no other interface add-on restyles our widgets.
function T.skin(kind, frame, _, label)
    if kind == "button" then
        T.button(frame, label)
    elseif kind == "editbox" then
        T.editbox(frame)
    elseif kind == "check" then
        T.check(frame)
    elseif kind == "scrollbar" then
        T.scrollbar(frame)
    end
end

-- Retain the native font size chosen by the label-fit pass, including small labels.
function UI.ffButtonFonts(b, normal, highlight, disabled)
    if not rawget(b, "ffSlice") then
        return normal, highlight, disabled
    end
    local small = normal == T.fontObject("GameFontNormalSmall")
    b.ffSmall = small -- for look(), which sets the fonts again on every enable and disable
    local variant = rawget(b, "ffVariant")
    local f, off = captionFonts(b, variant, small)
    return f or normal, f or highlight, off or disabled
end

-- Keep the colour tables shared with STYLE and the chart, including after a
-- preference change. Font objects are shared by all rows with the same role.
local palettes = {
    violet = { "#827fff", "#b4b1ff", "#2b2944", "#574ed1", "#574ed1" },
    emerald = { "#45c89b", "#8be7bf", "#133a2d", "#087453", "#087453" },
    amber = { "#eeae45", "#ffce7e", "#412e15", "#94540f", "#94540f" },
    cyan = { "#49c7da", "#80e6fc", "#17373f", "#096879", "#096879" },
    rose = { "#ed77a6", "#ffa3c6", "#422036", "#a03866", "#a03866" },
    -- The Warcraft look's accent: the game's heading gold over bronze.
    gold = { "#c9a23f", "#ffd100", "#3a2e12", "#a8832a", "#8a6a1f" },
}
function T.swatch(name)
    return hex(palettes[name][1])
end
function T.refreshUnits()
    for box in pairs(unitFields) do
        showUnit(box)
    end
end

local MENU_STEP = T.expert.menuStep
function T.applyPreferences()
    local s = F.db and F.db.settings or {}
    T.warcraft = s.look == "warcraft" and not UI.classic or nil
    T.expert.menuStep = T.warcraft and 27 or MENU_STEP
    for name, c in pairs(T.warcraft and WARCRAFT or CODEX) do
        for j = 1, 3 do
            C[name][j] = c[j]
        end
    end
    for name, group in pairs(APART) do
        for shade, plain in pairs(group) do
            local c = s.safeColors and hex("#" .. UI.common.APART[name]) or plain
            for j = 1, 3 do
                C[shade][j] = c[j]
            end
        end
    end
    UI.common.paintMeanings()
    for name in pairs(T.code) do
        if C[name] then
            T.code[name] = code(C[name])
        end
    end
    local palette = T.warcraft and palettes.gold or palettes[s.accent] or palettes.violet
    T.customAccent = palette ~= palettes.violet
    local previousDelta = T.textDelta
    T.textDelta = s.textSize == "large" and 1 or s.textSize == "small" and -1 or 0
    refreshMoneyIcons()
    local shades = {
        blue = 1,
        goldLine = 1,
        word = 2,
        gold = 2,
        goldFill = 3,
        accentSoft = 3,
        blueA = 4,
        blueEdge = 4,
        blueB = 5,
    }
    for name, i in pairs(shades) do
        local c = hex(palette[i])
        for j = 1, 3 do
            C[name][j] = c[j]
        end
        if T.code[name] then
            T.code[name] = code(c)
        end
    end
    for key, spec in pairs(fontSpecs) do
        if _G[key] then
            fontLooks[_G[key]] = nil
        end
        nativeFont(key, spec[1], spec[2], spec[3], spec[4], spec[5], spec[6])
    end
    for box in pairs(surfaces) do
        local style = box.name
        box.name = nil
        box:set(style)
    end
    for paint in pairs(checkPaint) do
        paint()
    end
    if previousDelta ~= T.textDelta and UI.fitDealActions then
        UI.fitDealActions()
    end
    T.refreshUnits()
    if UI.scanCard then
        UI.common.paintScanLinks()
    end
    if UI.merchantWin and UI.merchantWin.refreshLayout then
        UI.merchantWin.refreshLayout()
    end
    if previousDelta ~= T.textDelta and UI.chipBar and UI.chips then
        UI.layoutChips(UI.chips, true)
    else
        T.refreshChipInk()
    end
    if UI.win and UI.win.refreshMark then
        UI.win.refreshMark()
    end
    for brand in pairs(T.brands) do
        brand.refresh()
    end
    if UI.win and UI.win.tabs then
        for key, tab in pairs(UI.win.tabs) do
            tab:select(key == UI.win.view)
        end
        UI.win.more:select(UI.win.view == "other")
        -- Another text size or font changes how wide the captions are.
        UI.win.placeTabs()
    end
end
