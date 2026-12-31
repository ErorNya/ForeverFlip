-- Forever Flip's own window, as other auction addons have it: a frame of ours on UIParent that the
-- player drags by its header, the web model's header on top (the emblem and wordmark, the house's
-- tabs Buy, Sell and Auctions, ours, the house, the gold, the mode and close buttons) and the pages
-- under it.
--
-- The game opens its auction house frame itself (the event is routed inside the client, not through
-- UIParent), and hiding that frame closes the auction house. So it stays shown, only out of sight:
-- while our pages are open it is transparent and off screen; while one of
-- another addon's tabs is open through More, it is drawn in our window's body,
-- its own header hidden. Only the widget API is used on it: its alpha, scale, strata and anchors, and
-- :Click() on its tabs.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L

local W = {}
UI.win = W

W.HEAD = 57 -- the header row's height, with the line under it
W.HEAD_RULE_GAP = 15.8 -- from the gold and from the buttons to the hairline between them
-- The line icon before each header tab's name (the model's 14 px svg, 7 before the caption); the
-- addon's own tab has the emblem.
local TAB_ICON = { buy = "shopping-cart", sell = "tag", mine = "gavel", codex = "layers", more = "chevron-down" }
local DEFAULT_SPOT = { "TOPLEFT", "TOPLEFT", 40, -90 }
-- What stays between the screen's edge and the pair of windows in Simple mode.
local EDGE = 8

local function T()
    return UI.theme
end

local function rgb()
    return T().rgb
end

-- Where the player left the window, saved in the settings.
local function spot()
    local s = F.db and F.db.settings and F.db.settings.windowPos
    if type(s) ~= "table" or type(s[3]) ~= "number" or type(s[4]) ~= "number" then
        return DEFAULT_SPOT
    end
    return s
end

-- The spot is kept without the shift of simple mode (W.shiftFor), so the window comes back to it.
local function savePlace(win)
    local point, _, relPoint, x, y = win:GetPoint(1)
    if point and x and y and F.db and F.db.settings then
        x = x + (W.simpleShift or 0)
        F.db.settings.windowPos = { point, relPoint or point, math.floor(x + 0.5), math.floor(y + 0.5) }
    end
end

-- How far left the pair goes: half the small window, so it is centred where ours alone was, but
-- never past the screen's edge. A window kept at the left side lost its search box and first
-- column off screen when Simple mode opened.
local function pairShift(win, dock)
    local want = dock / 2
    local pw = UIParent and tonumber((UIParent:GetWidth()))
    local left, right = win:GetLeft(), win:GetRight()
    if not (U.finite(pw) and pw > 0 and U.finite(left) and U.finite(right)) then
        return want -- not laid out yet: nothing to measure
    end
    local own, parent = win:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local ratio = U.finite(own) and U.finite(parent) and parent > 0 and own > 0 and own / parent or 1
    local moved = W.simpleShift or 0
    local past = right + moved + dock - (pw / ratio - EDGE)
    return math.min(math.max(want, past), left + moved - EDGE)
end

-- Simple mode's window docks at the right of ours (`dock` wide, in our window's units), so ours
-- moves to make room for it. 0 moves it back.
function W.shiftFor(dock)
    local win = W.frame
    if not win then
        return
    end
    local want = (dock or 0) > 0 and pairShift(win, dock) or 0
    local shift = want - (W.simpleShift or 0)
    if math.abs(shift) < 0.01 then
        return
    end
    local point, rel, relPoint, x, y = win:GetPoint(1)
    if not point then
        return
    end
    win:ClearAllPoints()
    win:SetPoint(point, rel or UIParent, relPoint or point, (x or 0) - shift, y or 0)
    W.simpleShift = want
end

local function edgeDockEnabled()
    return F.db and F.db.settings and F.db.settings.windowEdgeDock ~= false
end

function W.recoverPosition()
    if not W.frame then
        return
    end
    W.frame:ClearAllPoints()
    W.frame:SetPoint(DEFAULT_SPOT[1], UIParent, DEFAULT_SPOT[2], DEFAULT_SPOT[3], DEFAULT_SPOT[4])
    W.frame:SetClampedToScreen(true)
    savePlace(W.frame)
    W.frame:SetClampedToScreen(not edgeDockEnabled())
end

function W.setEdgeDock(enabled)
    enabled = enabled == true
    if F.db and F.db.settings then
        F.db.settings.windowEdgeDock = enabled
    end
    if W.frame then
        W.frame:SetClampedToScreen(not enabled)
    end
end

-- The game's frame
local function houseTabs(house)
    local list = {}
    for _, tab in ipairs(type(house.Tabs) == "table" and house.Tabs or {}) do
        list[#list + 1] = tab
    end
    local lib = UI.tabLib
    local state = type(lib) == "table" and lib.internalState
    for _, tab in ipairs(type(state) == "table" and type(state.Tabs) == "table" and state.Tabs or {}) do
        list[#list + 1] = tab
    end
    if type(UI.tab) == "table" and UI.tab.GetObjectType and UI.tab ~= lib then
        list[#list + 1] = UI.tab
    end
    return list
end

local function houseHeader(house, shown)
    if shown then
        for widget, state in pairs(W.headerStates or {}) do
            widget:SetAlpha(state.alpha)
            if state.mouse ~= nil and widget.EnableMouse then
                pcall(widget.EnableMouse, widget, state.mouse)
            end
        end
        W.headerStates = nil
        W.headerFrame = nil
        return
    end
    if W.headerFrame and W.headerFrame ~= house then
        houseHeader(W.headerFrame, true)
    end
    W.headerStates = W.headerStates or {}
    local list = houseTabs(house)
    -- More embeds the page below our own title bar. Native controls vary by client.
    for _, key in ipairs({
        "CloseButton",
        "TitleContainer",
        "TitleText",
        "PortraitContainer",
    }) do
        local widget = rawget(house, key)
        if widget then
            list[#list + 1] = widget
        end
    end
    for _, widget in ipairs(list) do
        if type(widget) == "table" and widget.SetAlpha then
            if not W.headerStates[widget] then
                local state = { alpha = widget.GetAlpha and widget:GetAlpha() or 1 }
                if widget.IsMouseEnabled then
                    state.mouse = widget:IsMouseEnabled()
                end
                W.headerStates[widget] = state
            end
            widget:SetAlpha(0)
            if W.headerStates[widget].mouse ~= nil and widget.EnableMouse then
                pcall(widget.EnableMouse, widget, false)
            end
        end
    end
    W.headerFrame = house
end

-- The game's tab that shows `key` (buy, sell, mine), or another addon's tab by its index in More.
local HOUSE_TAB = { buy = "BuyTab", sell = "SellTab", mine = "AuctionsTab" }
local HOUSE_INDEX = { buy = 1, sell = 2, mine = 3 }
local function houseTab(house, key)
    local tab = rawget(house, HOUSE_TAB[key] or "")
    if type(tab) == "table" then
        return tab
    end
    return type(house.Tabs) == "table" and house.Tabs[HOUSE_INDEX[key] or 0] or nil
end

function W.placeHouse()
    local house, win = AuctionHouseFrame, W.frame
    if type(house) ~= "table" or not win or W.placing or W.away then
        return
    end
    W.placing = true
    local ok, err = pcall(function()
        if not win:IsShown() and not W.veiled then
            local saved = W.nativeHouse
            if saved and saved.frame == house then
                house:SetAlpha(saved.alpha)
                house:SetScale(saved.scale)
                house:SetFrameStrata(saved.strata)
                house:ClearAllPoints()
                house:SetSize(saved.width, saved.height)
                for _, point in ipairs(saved.points) do
                    house:SetPoint(unpack(point, 1, 5))
                end
                if saved.clamped then
                    house:SetClampedToScreen(true)
                end
                houseHeader(house, true)
                W.nativeHouse = nil
            end
            W.houseSpot = nil
            return
        end
        if not W.nativeHouse or W.nativeHouse.frame ~= house then
            local points = {}
            for i = 1, house.GetNumPoints and house:GetNumPoints() or 0 do
                points[i] = { house:GetPoint(i) }
            end
            local width, height = house:GetWidth(), house:GetHeight()
            W.nativeHouse = {
                frame = house,
                points = points,
                alpha = house.GetAlpha and house:GetAlpha() or 1,
                scale = house:GetScale() or 1,
                clamped = house.IsClampedToScreen and house:IsClampedToScreen(),
                strata = house.GetFrameStrata and house:GetFrameStrata() or "MEDIUM",
                width = width and width > 0 and width or UI.HOUSE_W,
                height = height and height > 0 and height or UI.HOUSE_H,
            }
        end
        F.Log.phase("housePlacements")
        house:ClearAllPoints()
        if W.nativeHouse.clamped then
            house:SetClampedToScreen(W.view == "other")
        end
        if W.view ~= "other" then
            -- Auctionator waits for a scale of at least 0.5 before creating its tabs.
            -- Move the whole frame off screen so its invisible children cannot intercept clicks.
            house:SetAlpha(0)
            house:SetFrameStrata(W.nativeHouse.strata)
            house:SetScale(math.max(0.5, W.nativeHouse.scale))
            house:SetPoint("TOPLEFT", UIParent, "TOPRIGHT", W.nativeHouse.width, 0)
            house:SetSize(W.nativeHouse.width, W.nativeHouse.height)
        else
            -- In our body, over our window (a higher strata), its own header hidden.
            local body = W.body
            house:SetScale(1)
            house:SetAlpha(1)
            house:SetFrameStrata("HIGH")
            house:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
            house:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
            houseHeader(house, false)
        end
        local point, relative, relativePoint, x, y = house:GetPoint(1)
        W.houseSpot = {
            point,
            relative,
            relativePoint,
            x,
            y,
            alpha = house.GetAlpha and house:GetAlpha() or 1,
        }
        W.watchHouse()
    end)
    W.placing = nil
    if not ok then
        F.Engine.report("AH window: " .. tostring(err))
    end
    return ok
end

-- Header
local function headerEmblem(icon)
    icon:SetTexCoord(0, 1, 0, 1)
    UI.common.coin(icon)
end

local function headerTab(parent, key, label, onClick, merchant)
    local th, C = T(), rgb()
    local b = CreateFrame("Button", nil, parent)
    b.key = key
    b:SetHeight(W.HEAD)
    local fs = b:CreateFontString(nil, "OVERLAY")
    local m = th.metrics.header
    local titleFont = merchant and th.strong("ForeverFlipMerchantTab", 11, C.muted)
        or th.tracked("ForeverFlipHeadTab", 10.3, C.muted)
    fs:SetFontObject(titleFont or GameFontHighlight)
    fs:SetText(th.caps(L(label)))
    local icon = b:CreateTexture(nil, "OVERLAY")
    icon.ff = true
    -- Only the auction house's tabs and ours have an icon (the merchant's own tabs have none).
    local size = TAB_ICON[key] and m.icon
    local iw = size and size + m.space or 0
    if not size then
        icon:Hide()
    end
    local original
    local function paintIcon(color)
        if not size then
            return
        end
        icon:SetVertexColor(color[1], color[2], color[3])
        -- More places its arrow after the label once the tab is built.
        local exact = key ~= "more" and F.db and F.db.settings.pixelPerfect
        local source = exact and "pixel" or "icon"
        if original == source then
            return
        end
        original = source
        icon:ClearAllPoints()
        local side = exact and 14 or size
        icon:SetSize(side, side)
        th.asset(icon, "icon-" .. TAB_ICON[key])
        if exact and not merchant then
            icon:SetPoint("LEFT", b, "LEFT", 16, 0)
        else
            icon:SetPoint("RIGHT", fs, "LEFT", -m.space, 0)
        end
    end
    b.label, b.icon = fs, icon
    -- The client rounds every letter's advance up to whole pixels, so the caption is wider than the
    -- font's own figures: the tab takes the drawn width, and those figures only before it is known.
    function b.place(left)
        local exact = not merchant and F.db and F.db.settings.pixelPerfect
        local pad = exact and 16 or m.pad
        local indent = exact and 22 or iw
        fs:SetPoint("LEFT", b, "LEFT", pad + indent, merchant and 1 or 0)
        local words = fs:GetText() or ""
        local measured = tonumber((fs:GetStringWidth())) or 0
        if not merchant and words:match("^[A-Z ]+$") and measured <= 0 then
            measured = #words * (exact and 8 or 6.745)
        end
        local width = (measured > 0 and measured or 60) + pad * 2 + indent + (key == "more" and 16 or 0)
        width = exact and math.ceil(width) or width
        b:SetWidth(width)
        if left then
            b:SetPoint("TOPLEFT", parent, "TOPLEFT", left, 0)
        end
        return width
    end
    b.place()
    -- The open tab: white text over the accent's wash, which rises from an accent line at the foot.
    local glow = th.rect(b, "BACKGROUND", 0, C.white, merchant and 0.04 or 0.02)
    glow:SetAllPoints()
    local function paintGlow()
        if merchant then
            return
        end
        local a = C.accentSoft
        glow:SetColorTexture(1, 1, 1, 1)
        local ok = glow.SetGradient
            and CreateColor
            and pcall(
                glow.SetGradient,
                glow,
                "VERTICAL",
                CreateColor(a[1], a[2], a[3], 1),
                CreateColor(a[1], a[2], a[3], 0)
            )
        if not ok then
            glow:SetColorTexture(a[1], a[2], a[3], 0.6)
        end
    end
    paintGlow()
    local line = th.rect(b, "ARTWORK", 0, C.blue)
    line:SetHeight(2)
    line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    local hover = th.rect(b, "HIGHLIGHT", 0, C.white, 0.05)
    hover:SetAllPoints()
    function b:select(on)
        glow:SetShown(on)
        line:SetShown(on)
        if on then
            paintGlow()
            line:SetColorTexture(C.blue[1], C.blue[2], C.blue[3], 1)
            -- Two pixels of the screen at every window scale, as the art at the design scale has.
            line:SetHeight(2 / (th.pixelRatio(b) or 1))
        end
        local c = on and C.white or C.muted
        fs:SetTextColor(c[1], c[2], c[3])
        paintIcon(c)
    end
    b:select(false)
    b:SetScript("OnClick", onClick)
    return b
end

local function squareButton(parent, glyph, tip, onClick, bare)
    local th, C = T(), rgb()
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(34, 34)
    if not bare then
        th.box(b, "BACKGROUND", 0, "chip")
    end
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon.ff = true
    icon:SetSize(16, 16)
    th.asset(icon, glyph)
    icon:SetPoint("CENTER")
    icon:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    b.icon = icon
    local hover = th.rect(b, "HIGHLIGHT", 0, C.white, 0.06)
    hover:SetAllPoints()
    b:SetScript("OnClick", onClick)
    if tip then
        UI.tip(b, nil, tip, "ANCHOR_BOTTOM")
    end
    return b
end

-- The merchant window (UIMerchant) has the same header pieces.
W.headerTab, W.squareButton = headerTab, squareButton

local function tabLabel(tab)
    local fs = tab.GetFontString and tab:GetFontString()
    local name = fs and fs:GetText()
    if type(name) ~= "string" or name == "" then
        name = tab.GetText and tab:GetText()
    end
    return type(name) == "string" and name ~= "" and name ~= "Forever Flip" and name or nil
end

-- Other addons' tabs on the game's frame, behind More: the tabs of LibAHTab (Auctionator, TSM and
-- the like use it) but ours, and a tab another addon put in the frame's own list. The game's own
-- tabs (named AuctionHouseFrame...) never are: More shows only when such an addon is running.
local function otherTabs()
    local house, list = AuctionHouseFrame, {}
    if type(house) ~= "table" or W.away then
        return list
    end
    local lib = UI.tabLib
    local ours = type(lib) == "table"
        and type(lib.GetButton) == "function"
        and select(2, pcall(lib.GetButton, lib, "ForeverFlip"))
    local seen = {}
    local function add(tab)
        if type(tab) ~= "table" or seen[tab] or tab == ours or tab == UI.tabButton or not tab.Click then
            return
        end
        if tab.IsShown and not tab:IsShown() then
            return
        end
        local own = tab.GetName and tab:GetName()
        if type(own) == "string" and own:find("^AuctionHouseFrame") then
            return
        end
        local name = tabLabel(tab)
        if name then
            seen[tab] = true
            list[#list + 1] = { name = name, tab = tab }
        end
    end
    local state = type(lib) == "table" and lib.internalState
    for _, tab in ipairs(type(state) == "table" and type(state.Tabs) == "table" and state.Tabs or {}) do
        add(tab)
    end
    local mine = {}
    for _, key in pairs(HOUSE_TAB) do
        mine[houseTab(house, key) or false] = true
    end
    for _, tab in ipairs(type(house.Tabs) == "table" and house.Tabs or {}) do
        if not mine[tab] then
            add(tab)
        end
    end
    -- Some pages hide or detach their tab on activation. Keep that page reachable
    -- on the way back to Forever Flip, until the tab reappears or the visit ends.
    if W.otherTab and not seen[W.otherTab] then
        local name = tabLabel(W.otherTab) or W.otherTabName
        if name and W.otherTab.Click then
            list[#list + 1] = { name = name, tab = W.otherTab }
        end
    end
    return list
end
W.otherTabs = otherTabs

local function sameTabs(left, right)
    if left == right then
        return true
    end
    if type(left) ~= "table" or type(right) ~= "table" or #left ~= #right then
        return false
    end
    for i, item in ipairs(left) do
        local old = right[i]
        if not old or old.tab ~= item.tab or old.name ~= item.name then
            return false
        end
    end
    return true
end

local function chooseOtherTab(row)
    if not W.menu:IsVisible() or not row:IsShown() then
        return
    end
    -- A tab can be removed or replaced while the pointer is over the open menu.
    -- Keep the new choices on screen and let the player choose again.
    local index = row.tabIndex
    local choice = W.moreList and W.moreList[index]
    W.refreshMore()
    if choice and W.moreList and W.moreList[index] == choice then
        W.menu:Hide()
        W.show("other", choice.tab)
    end
end

local function showMoreMenu(list)
    local menu = W.menu
    if not menu then
        -- Own the popup outside both top-level windows. Raising either auction
        -- window must not move the popup or its rows behind the selected page.
        menu = CreateFrame("Frame", nil, UIParent)
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetToplevel(true)
        menu:SetClampedToScreen(true)
        menu:EnableMouse(true)
        menu:SetScript("OnEvent", function(self)
            if self:IsShown() and not self:IsMouseOver() and not W.more:IsMouseOver() then
                self:Hide()
            end
        end)
        menu:SetScript("OnShow", function(self)
            -- Without GLOBAL_MOUSE_DOWN on this client the menu still closes from its own buttons.
            pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
        end)
        menu:SetScript("OnHide", function(self)
            self:UnregisterAllEvents()
        end)
        T().box(menu, "BACKGROUND", 0, "panel")
        menu.rows = {}
        menu:Hide()
        W.menu = menu
    end
    local scale = W.frame:GetScale()
    if scale and scale > 0 then
        menu:SetScale(scale)
    end
    for _, row in ipairs(menu.rows) do
        row:Hide()
    end
    local width = 180
    for i, item in ipairs(list) do
        local row = menu.rows[i]
        if not row then
            row = CreateFrame("Button", nil, menu)
            row:SetHeight(26)
            row:EnableMouse(true)
            row.tabIndex = i
            row:SetScript("OnClick", chooseOtherTab)
            row:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -4 - (i - 1) * 26)
            row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -4, -4 - (i - 1) * 26)
            local fs = row:CreateFontString(nil, "OVERLAY")
            fs:SetFontObject(T().bodyFont() or GameFontHighlight)
            fs:SetPoint("LEFT", row, "LEFT", 12, 0)
            fs:SetJustifyH("LEFT")
            row.label = fs
            local hover = T().rect(row, "HIGHLIGHT", 0, rgb().white, 0.06)
            hover:SetAllPoints()
            menu.rows[i] = row
        end
        row.label:SetText(item.name)
        width = math.max(width, math.ceil(tonumber((row.label:GetStringWidth())) or 0) + 30)
        row:Show()
    end
    menu:SetSize(width, 8 + #list * 26)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", W.more, "BOTTOMLEFT", 0, -2)
    UI.common.showWindow(menu)
    if menu.Raise then
        menu:Raise()
    end
end

-- Other addons can register tabs after the window or even the menu is already open.
function W.refreshMore(open)
    if not W.more or not W.frame:IsShown() then
        return
    end
    local list = W.otherTabs()
    local changed = not sameTabs(list, W.moreList)
    if changed then
        W.moreList = list
    else
        list = W.moreList or list
    end
    local hasOther = #list > 0
    W.more:SetShown(hasOther)
    if #list == 0 then
        if W.menu then
            W.menu:Hide()
        end
    elseif open or (changed and W.menu and W.menu:IsShown()) then
        -- Rebuild an open menu only when its tab set changed. This preserves the open state and
        -- avoids resetting row anchors and labels during repeated auction-house redraws.
        showMoreMenu(list)
    end
    if W.view == "other" and AuctionHouseFrame then
        houseHeader(AuctionHouseFrame, false)
    end
end

local function buildHeader(win)
    local th, C = T(), rgb()
    local head = CreateFrame("Frame", nil, win)
    -- Set this before creating the tabs. Switching strata on a live header
    -- can reset its level below the window artwork when leaving More.
    head:SetFrameStrata("DIALOG")
    if head.SetFixedFrameStrata then
        head:SetFixedFrameStrata(true)
    end
    head:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
    head:SetHeight(W.HEAD)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function()
        if W.menu then
            W.menu:Hide()
        end
        win:StartMoving()
    end)
    head:SetScript("OnDragStop", function()
        win:StopMovingOrSizing()
        if not W.keepReachable() then
            savePlace(win)
        end
    end)
    head:SetScript("OnMouseUp", function(_, mouseButton)
        if mouseButton == "RightButton" then
            W.recoverPosition()
        end
    end)
    W.head = head
    local rule = th.rect(head, "ARTWORK", 0, C.line)
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 1, 0)
    rule:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", -1, 0)

    -- The brand: emblem and wordmark.
    local emblem = head:CreateTexture(nil, "OVERLAY")
    emblem.ff = true
    headerEmblem(emblem)
    emblem:SetPoint("LEFT", head, "LEFT", 18.4, 0)
    local mark = th.brand(head, 151.9)
    mark:SetPoint("LEFT", head, "LEFT", 59.7, 0)
    function W.refreshMark()
        local side = F.db and F.db.settings.pixelPerfect and 34 or 33.4
        emblem:SetSize(side, side)
        mark.refresh()
    end
    W.refreshMark()
    W.mark = mark
    -- In the gap between the tabs and the house.
    UI.common.flakes(head, {
        { -304, 13, 9 },
        { -338, -9, 15 },
        { -379, 11, 11 },
        { -421, -14, 8 },
        { -458, 7, 17 },
        { -503, -11, 11 },
        { -536, 14, 8 },
    })

    -- The house's tabs and ours.
    W.tabs = {}
    local tabs = {}
    for index, t in ipairs({
        { "buy", "Buy" },
        { "sell", "Sell" },
        { "mine", "Auctions" },
        { "codex", "Forever Flip" },
    }) do
        local key = t[1]
        local b = headerTab(head, key, t[2], function()
            W.show(key)
        end)
        b.navIndex = index
        tabs[index] = b
        W.tabs[key] = b
    end
    local more = headerTab(head, "more", "More", function()
        if W.menu and W.menu:IsShown() then
            W.menu:Hide()
        else
            W.refreshMore(true)
        end
    end)
    -- Keep the dropdown arrow after the caption, with an ellipsis in the icon slot.
    more.icon:ClearAllPoints()
    more.icon:SetPoint("LEFT", more.label, "RIGHT", 6, 0)
    more.icon:SetSize(10, 10)
    for i = 0, 2 do
        local dot = th.rect(more, "ARTWORK", 0, C.muted)
        dot:SetSize(3, 3)
        dot:SetPoint("RIGHT", more.label, "LEFT", -8 - i * 4, 0)
    end
    W.more = more

    -- The right side, from the edge in: close, mode, the gold, the house.
    local close
    if th.warcraft then
        close = UI.closeControl(head) -- the game's red button with the gold cross
        close:ClearAllPoints()
        close:SetScript("OnClick", W.closeClicked)
    else
        close = squareButton(head, "control-close", nil, W.closeClicked, true)
    end
    close:SetSize(24.6, 24.6)
    close:SetPoint("RIGHT", head, "RIGHT", -12.3, 0)
    -- The split-pane glyph opens Simple mode; while that is open the button leads back to Expert mode.
    local mode = squareButton(head, "control-min", nil, function()
        UI.setMode(UI.simple and UI.simple:IsShown() and "expert" or "simple")
    end, true)
    function W.refreshMode()
        local open = UI.simple and UI.simple:IsShown()
        th.asset(mode.icon, open and "layout-grid" or "control-min")
        mode.icon:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
        UI.tip(
            mode,
            nil,
            open and "Expert mode: the full Forever Flip tab"
                or "Simple mode: the small window with the three everyday jobs, beside the auction house",
            "ANCHOR_BOTTOM"
        )
        -- Under the pointer that just clicked it: its hover says the new thing at once.
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(mode) then
            mode:GetScript("OnEnter")(mode)
        end
    end
    W.refreshMode()
    mode:SetSize(24.6, 24.6)
    mode:SetPoint("RIGHT", close, "LEFT", -15.8, 0)
    th.border(mode, C.line)
    W.close, W.mode = close, mode

    local purse = CreateFrame("Frame", nil, head)
    purse:SetSize(112, 28)
    purse:SetPoint("RIGHT", mode, "LEFT", -2 * W.HEAD_RULE_GAP, 0)
    local money = purse:CreateFontString(nil, "OVERLAY")
    money:SetFontObject(th.mono("ForeverFlipPurse", 12.3, C.white) or GameFontHighlightLarge)
    money:SetPoint("RIGHT", purse, "RIGHT", 0, 0)
    money:SetJustifyH("RIGHT")
    local layoutPurse = th.sum(purse, money, {
        font = th.mono("ForeverFlipPurse", 12.3, C.white) or GameFontHighlight,
        coin = 11.4,
        near = 4.4,
        between = 7,
        side = "RIGHT",
        icons = function()
            return U.largeMoneyIcons
        end,
        resized = function(wide)
            purse:SetWidth(wide > 0 and wide or 112)
        end,
    })
    local balance
    local function update()
        local value = U.wallet(GetMoney and GetMoney() or 0)
        if value == balance then
            return
        end
        balance = value
        money:SetText(value)
        layoutPurse()
    end
    W.refreshPurse = update
    purse:SetScript("OnShow", update)
    purse:SetScript("OnEvent", function()
        if win:IsShown() then
            update()
        end
    end)
    if purse.RegisterEvent then
        purse:RegisterEvent("PLAYER_MONEY")
    end
    update()
    W.purse, W.money = purse, money
    -- The same hairline on either side of the gold: before the house, and before Simple and Close.
    local line = th.rect(head, "ARTWORK", 0, C.line)
    line:SetPoint("RIGHT", purse, "LEFT", -W.HEAD_RULE_GAP, 0)
    local modeLine = th.rect(head, "ARTWORK", 0, C.line)
    modeLine:SetPoint("RIGHT", mode, "LEFT", -W.HEAD_RULE_GAP, 0)
    W.headRules = { line, modeLine }
    -- Away from the auction house (W.away) there is no Simple mode beside it: the gold moves up to Close.
    function W.placePurse()
        local beside = W.away and close or mode
        mode:SetShown(not W.away)
        purse:ClearAllPoints()
        purse:SetPoint("RIGHT", beside, "LEFT", -2 * W.HEAD_RULE_GAP, 0)
        modeLine:ClearAllPoints()
        modeLine:SetPoint("RIGHT", beside, "LEFT", -W.HEAD_RULE_GAP, 0)
    end
    W.placePurse()
    -- The tabs follow the width their captions are drawn at, which changes with the window's scale.
    function W.placeTabs()
        local exact = F.db and F.db.settings.pixelPerfect or false
        local x = exact and 246 or th.metrics.header.start
        for _, b in ipairs(tabs) do
            local here = not W.away or b.key == "codex"
            b:SetShown(here)
            if here then
                x = x + b.place(x) + (exact and 3 or th.metrics.header.gap)
            end
            b:select(b.key == W.view)
        end
        more.place(x)
    end
    function W.refreshHeaderScale()
        for _, rule in ipairs(W.headRules) do
            rule:SetSize(1 / (th.pixelRatio(head) or 1), 16)
        end
        W.placeTabs()
        mode.icon:SetSize(14.05, 14.05)
        local cross = rawget(close, "icon")
        th.asset(mode.icon, "icon-split")
        if cross then
            cross:SetSize(14.9, 14.9)
            th.asset(cross, "control-close")
        end
        for _, b in ipairs({ mode, cross and close }) do
            b.icon:SetVertexColor(C.soft[1], C.soft[2], C.soft[3])
            b.icon:ClearAllPoints()
            b.icon:SetPoint("CENTER", b, "CENTER", 0, 0)
        end
    end
    W.refreshHeaderScale()

    -- The open house on one line: a house and its name in the side's colour. Its cut is in the tip,
    -- because it only changes at a neutral house.
    local faction = head:CreateFontString(nil, "OVERLAY")
    faction:SetFontObject(th.tracked("ForeverFlipFaction", 10.3, C.white) or GameFontHighlight)
    faction:SetPoint("RIGHT", line, "LEFT", -W.HEAD_RULE_GAP, 0)
    faction:SetJustifyH("RIGHT")
    local icon = head:CreateTexture(nil, "OVERLAY")
    icon.ff = true
    th.asset(icon, "icon-house", 14.9)
    icon:SetPoint("RIGHT", faction, "LEFT", -5.3, 0)
    local hover = CreateFrame("Frame", nil, head)
    hover:SetPoint("TOPLEFT", icon, "TOPLEFT", -4, 6)
    hover:SetPoint("BOTTOMRIGHT", faction, "BOTTOMRIGHT", 4, -6)
    hover:SetScript("OnEnter", function(self)
        if GameTooltip then
            local _, share = UI.houseShort()
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(faction.house or "", 1, 0.82, 0, 1, true)
            GameTooltip:AddLine(string.format(L("%d%% cut"), share), 1, 1, 1, true)
            UI.tipShow(GameTooltip)
        end
    end)
    hover:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    W.faction, W.factionIcon, W.factionHover = faction, icon, hover
end

function W.refreshHouse()
    if not W.faction then
        return
    end
    if W.refreshPurse then
        W.refreshPurse()
    end
    local _, color = UI.houseName()
    local name, cut = UI.houseShort()
    if W.lastFaction == W.faction and W.lastHouse == name and W.lastCut == cut and W.lastTint == color then
        return
    end
    W.lastFaction, W.lastHouse, W.lastCut, W.lastTint = W.faction, name, cut, color
    W.faction.house = name
    W.faction:SetText(T().caps(name))
    local r, g, b = tonumber(color:sub(1, 2), 16), tonumber(color:sub(3, 4), 16), tonumber(color:sub(5, 6), 16)
    W.faction:SetTextColor(r / 255, g / 255, b / 255)
    W.factionIcon:SetVertexColor(r / 255, g / 255, b / 255, 1)
end

-- The window
function W.size()
    return UI.WINDOW_W, UI.WINDOW_H
end

-- Scale our windows from the size players already have. Never multiply
-- the current frame scale: docking or reopening must not compound it.
function UI.uiScalePercent()
    local settings = F.db and F.db.settings
    local percent = settings and tonumber(settings.uiScalePercent)
    if not percent or percent ~= percent then
        return 100
    end
    return math.max(70, math.min(130, math.floor(percent + 0.5)))
end

local function room()
    local pw = UIParent and tonumber((UIParent:GetWidth())) or 0
    local ph = UIParent and tonumber((UIParent:GetHeight())) or 0
    if pw > 24 and ph > 52 then
        return pw, ph
    end
end

-- Edge dock lets the window tuck behind a screen edge, but this much of its header stays on screen
-- (in UIParent's units) so it can be dragged back. A player found no auction house at all: the
-- game's frame waits off screen behind ours, and ours had been left past the edge, where its header,
-- the only way to move it or reset its place, could not be reached.
W.REACH = 120
function W.reachable(win)
    win = win or W.frame
    local pw, ph = room()
    local left, right, top = win and win:GetLeft(), win and win:GetRight(), win and win:GetTop()
    if not (pw and U.finite(left) and U.finite(right) and U.finite(top)) then
        return true -- not laid out yet: nothing to judge
    end
    local own, parent = win:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local ratio = U.finite(own) and U.finite(parent) and parent > 0 and own / parent or 1
    left, right, top = left * ratio, right * ratio, top * ratio
    local head = W.HEAD * ratio
    local wide = math.min(right, pw) - math.max(left, 0)
    local high = math.min(top, ph) - math.max(top - head, 0)
    return wide >= W.REACH and high >= head / 2
end

-- Back to the default place when the header cannot be reached; true when it moved.
function W.keepReachable()
    local win = W.frame
    if not win or not win:IsShown() or W.reachable(win) then
        return false
    end
    W.recoverPosition()
    return true
end

local function scaleBounds(w, h, dock)
    local pw, ph = room()
    if not pw then
        return 1, 130, 1.3
    end
    -- Preserve the original bag allowance at 100%. Larger sizes may
    -- use the remaining space, keeping the dock and close button in reach.
    local base = math.min(1440 / w, (pw - 24) / (w + math.max(346, dock)), (ph - 52) / (h + 20))
    local fit = math.min((pw - 16) / (w + dock), (ph - 16) / h)
    return base, math.min(130, 5 * math.floor(fit * 20 / base)), fit
end

function UI.uiScaleLimit()
    local w, h = W.size()
    local dock = UI.simple and UI.simple:IsShown() and UI.simple.dockWidth or 0
    local _, limit = scaleBounds(w, h, dock)
    return limit
end

-- A manual percentage is relative to the old auto-fit, whereas one
-- physical pixel is relative to UIParent. Never derive it from a window
-- that has already been scaled, or apply the manual 5% steps to it.
local function displayScale(manual, fit)
    if F.db and F.db.settings.pixelPerfect then
        local ratio = T().pixelRatio(UIParent)
        if ratio then
            local exact = 1 / ratio
            return math.min(exact, fit), exact > fit and "Fitted to screen" or "One pixel per screen pixel"
        end
        return manual, "Screen size unavailable"
    end
    return manual
end

local function windowScale(w, h, dock)
    local base, limit, fit = scaleBounds(w, h, dock)
    local scale, mode = displayScale(base * (math.min(UI.uiScalePercent(), limit) / 100), fit)
    return scale, mode, scale / base * 100
end

function UI.displayScalePercent()
    local w, h = W.size()
    local dock = UI.simple and UI.simple:IsShown() and UI.simple.dockWidth or 0
    local scale, mode, percent = windowScale(w, h, dock)
    local ratio = T().pixelRatio(UIParent)
    return mode and percent or math.min(UI.uiScalePercent(), UI.uiScaleLimit()), mode, ratio and scale * ratio
end

-- These windows are direct children of UIParent. The native merchant,
-- game tooltips and containers must keep their own scales.
local windows = {}
function UI.scaleWindow(frame, width, height)
    local function fit(_, event)
        local pw, ph = room()
        local limit = pw and math.min((pw - 16) / width, (ph - 16) / height) or 1.3
        local factor = displayScale(math.min(UI.uiScalePercent() / 100, limit), limit)
        frame:SetScale(factor)
        if UI.merchantWin and UI.merchantWin.frame == frame then
            T().refreshFonts()
        end
        local repaint = rawget(frame, "ffScaleChanged")
        if repaint then
            repaint()
        end
        if event and frame:IsShown() then
            T().refreshEdges()
        end
    end
    windows[frame] = fit
    if frame.SetRoundLayoutToNearestPixel then
        frame:SetRoundLayoutToNearestPixel(true)
    end
    frame:SetClampedToScreen(true)
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    if frame:GetScript("OnEvent") then
        frame:HookScript("OnEvent", fit)
    else
        frame:SetScript("OnEvent", fit)
    end
    fit()
end

local function fitWindow(win, event)
    local w, h = W.size()
    local simple = UI.simple and UI.simple:IsShown() and UI.simple
    local dock = simple and simple.dockWidth or 0
    local scale = windowScale(w, h, dock)
    if event then
        W.stopTransition()
    elseif
        W.fitFrame == win
        and W.fitWidth == w
        and W.fitHeight == h
        and W.fitScale == scale
        and W.fitDock == dock
        and W.fitSimpleFrame == simple
    then
        return
    end
    F.Log.phase("windowFits")
    W.paintedView = nil
    W.fitFrame, W.fitWidth, W.fitHeight = win, w, h
    W.fitScale, W.fitDock, W.fitSimpleFrame = scale, dock, simple
    win:SetSize(w, h)
    if win.SetRoundLayoutToNearestPixel then
        win:SetRoundLayoutToNearestPixel(true)
    end
    win:SetScale(scale)
    if win.SetClampRectInsets then
        win:SetClampRectInsets(0, dock, 0, 0)
    end
    -- Both windows are children of UIParent and share the same scale.
    if simple then
        if simple.SetRoundLayoutToNearestPixel then
            simple:SetRoundLayoutToNearestPixel(true)
        end
        simple:SetScale(scale)
        if simple.refreshScaleMark then
            simple.refreshScaleMark()
        end
        if event then
            W.shiftFor(dock) -- measured again: the pair can be drawn smaller than our window alone
        end
    end
    T().refreshFonts()
    if W.refreshMark then
        W.refreshMark()
    end
    if W.placeTabs then
        W.placeTabs()
    end
    if event then
        if win:IsShown() then
            W.keepReachable() -- a smaller screen or a larger scale can leave the header outside
        end
        if UI.syncUIScale then
            UI.syncUIScale()
        end
        T().refreshEdges()
        if UI.menuGroup and UI.menuId then
            UI.layoutMenu(UI.menuGroup, UI.menuId, true)
        elseif UI.chips then
            UI.layoutChips(UI.chips, true)
        end
        if W.refreshHeaderScale then
            W.refreshHeaderScale()
        end
    end
end

function UI.applyUIScale()
    for _, fit in pairs(windows) do
        fit()
    end
    if W.frame then
        fitWindow(W.frame, true)
    else
        T().refreshEdges()
    end
end

function UI.setPixelPerfect(enabled)
    F.db.settings.pixelPerfect = enabled == true
    UI.applyUIScale()
end

function UI.setUIScale(percent)
    percent = tonumber(percent)
    if not percent or percent ~= percent then
        return
    end
    F.db.settings.pixelPerfect = false
    F.db.settings.uiScalePercent = math.max(70, math.min(UI.uiScaleLimit(), math.floor(percent + 0.5)))
    UI.applyUIScale()
end

function W.fitSimple()
    if W.frame and W.frame:IsShown() then
        fitWindow(W.frame, true)
    end
end

-- A window owns one reusable fade. At most one window observes input, and only
-- while playing. Never move a hit box, delay a click or redraw a page for motion.
local function finishTransition(motion)
    if not motion.active then
        return
    end
    motion.active = nil
    F.Engine.transitioning = nil
    motion.input:Hide()
    motion.input:UnregisterAllEvents()
    if motion.body:GetScript("OnUpdate") == motion.watch then
        motion.body:SetScript("OnUpdate", nil)
    end
    if motion.mark then
        motion.mark:stop()
    end
    motion.target:SetAlpha(1)
end

local function stopTransition()
    local motion = W.motion
    if motion and motion.active then
        pcall(motion.group.Stop, motion.group)
        finishTransition(motion)
    end
end

local function motionAllowed(body)
    if not body or not body:IsVisible() then
        return false
    end
    if UI.capturing or UI.materialRun or F.Trade.busy() or F.Trade.postingNow() then
        return false
    end
    return not F.Compat.combatLockdown() and not F.Compat.reducedMotion()
end

local function buildTransition(body)
    local group = body:CreateAnimationGroup()
    if not group or not (group.Stop and group.Play and group.SetScript) then
        return
    end
    local alpha = group:CreateAnimation("Alpha")
    alpha:SetFromAlpha(0.82)
    alpha:SetToAlpha(1)
    if alpha.SetSmoothing then
        alpha:SetSmoothing("OUT")
    end
    local input = CreateFrame("Frame", nil, body)
    input:Hide()
    input:SetScript("OnEvent", stopTransition)
    if input.SetPropagateKeyboardInput then
        input:SetPropagateKeyboardInput(true)
        input:SetScript("OnKeyDown", stopTransition)
        if input.EnableKeyboard then
            input:EnableKeyboard(true)
        end
        if input.EnableGamePadButton and pcall(input.SetScript, input, "OnGamePadButtonDown", stopTransition) then
            input:EnableGamePadButton(true)
        end
    end
    local motion = { body = body, group = group, alpha = alpha, input = input, target = body }
    input:SetScript("OnHide", function()
        if motion.active then
            stopTransition()
        end
    end)
    function motion.watch(_, elapsed)
        F.Log.phase("animationFrames")
        -- A hidden parent or interrupted native group can lose OnFinished.
        motion.remaining = motion.remaining - elapsed
        -- One late frame after opening a page must not cut the fade short.
        local late = elapsed >= 0.05
        if motion.remaining <= 0 or late and motion.late or not motionAllowed(body) then
            stopTransition()
        end
        motion.late = late
    end
    group:SetScript("OnFinished", function()
        finishTransition(motion)
    end)
    F.Log.phase("animationGroups")
    return motion
end

-- Open the shell once. On navigation only the changing content fades. The
-- active control stays crisp and traces the edge in the direction of travel.
local function playTransition(motion, kind, target, control, reverse)
    local duration = kind == "open" and 0.20 or kind == "section" and 0.18 or 0.15
    local alpha = motion.alpha
    target = target or motion.body
    if alpha.SetTarget then
        if motion.target ~= target and alpha:SetTarget(target) == false then
            target = motion.body
            if motion.target ~= target and alpha:SetTarget(target) == false then
                return
            end
        end
        motion.target = target
        if motion.kind ~= kind then
            alpha:SetFromAlpha(kind == "open" and 0.48 or kind == "section" and 0.65 or 0.78)
        end
    end
    if motion.kind ~= kind then
        alpha:SetDuration(duration)
        motion.kind = kind
    end
    motion.remaining, motion.late = duration + 0.05, false
    motion.active = true
    F.Engine.transitioning = true
    motion.body:SetScript("OnUpdate", motion.watch)
    pcall(motion.input.RegisterEvent, motion.input, "GLOBAL_MOUSE_DOWN")
    motion.input:Show()
    motion.group:Play()
    if control and motion.mark ~= false then
        if not motion.mark then
            local ok, mark = pcall(UI.common.motionMark, motion.input)
            motion.mark = ok and mark or false
        end
        if motion.mark and not pcall(motion.mark.play, motion.mark, control, kind == "section", reverse, duration) then
            motion.mark:stop()
            motion.mark = false
        end
    end
    F.Log.phase("animationStarts")
end

function UI.common.transition(body, kind, target, control, reverse)
    stopTransition()
    if (F.Engine.frameMs or 0) > 42 or not motionAllowed(body) or body:GetScript("OnUpdate") then
        return
    end
    local start = F.Log.dev() and F.Log.uiStart()
    local create = body.CreateAnimationGroup
    local motion = rawget(body, "ffMotion")
    if not create or (motion and motion.disabled and motion.create == create) then
        return
    end
    if not motion or motion.create ~= create then
        local ok, built = pcall(buildTransition, body)
        if not ok or not built then
            body.ffMotion = { create = create, disabled = true }
            return
        end
        motion = built
        motion.create = create
        body.ffMotion = motion
    end
    W.motion = motion
    if not pcall(playTransition, motion, kind, target, control, reverse) then
        stopTransition()
        motion.disabled = true
    end
    F.Log.uiTime("transition", start, UI.section)
end

function UI.common.showWindow(window, fit)
    local opening = not window:IsShown() or not rawget(window, "ffOpened")
    window:Show()
    if fit then
        fit()
    end
    if opening then
        window.ffOpened = true
        UI.common.transition(window, "open")
    end
end

-- The right pane owns every page visited since login. Restrict native
-- animations to the visible branch as the rest of the window fills up.
local function activeContent()
    local page = UI.pages and UI.pages[UI.section]
    local list = page and rawget(page, "ffFilterList")
    return list and list:IsVisible() and list or page or UI.frame
end

function W.pageChanged(id, reveal, changedGroup, previous)
    if W.view ~= "codex" or not F.db.introSeen then
        return
    end
    local content = activeContent()
    if reveal then
        local first = not W.revealed
        W.revealed = true
        UI.common.transition(UI.frame, "open", first and W.frame or content, W.tabs.codex)
    elseif changedGroup then
        UI.common.transition(UI.frame, "section", content, UI.activeCategory)
    else
        local nextRow, prior = UI.menuKids[id], UI.menuKids[previous]
        local back = nextRow and prior and nextRow.navIndex < prior.navIndex
        UI.common.transition(UI.frame, "tab", content, nextRow, back)
    end
end

W.stopTransition = stopTransition
UI.common.stopTransition = stopTransition
F.Engine.listen("input", stopTransition)

function W.create()
    if W.frame then
        return W.frame
    end
    T().applyPreferences()
    local win = CreateFrame("Frame", "ForeverFlipWindow", UIParent)
    W.frame = win
    win:RegisterEvent("UI_SCALE_CHANGED")
    win:RegisterEvent("DISPLAY_SIZE_CHANGED")
    win:SetScript("OnEvent", fitWindow)
    win:SetFrameStrata("MEDIUM")
    if win.SetToplevel then
        win:SetToplevel(true)
    end
    win:SetMovable(true)
    if win.SetRoundLayoutToNearestPixel then
        win:SetRoundLayoutToNearestPixel(true)
    end
    win:SetClampedToScreen(not edgeDockEnabled())
    win:EnableMouse(true)
    fitWindow(win)
    local s = spot()
    win:SetPoint(s[1], UIParent, s[2], s[3], s[4])
    T().box(win, "BACKGROUND", -8, "window")
    local body = CreateFrame("Frame", nil, win)
    body:SetPoint("TOPLEFT", win, "TOPLEFT", 0, -W.HEAD)
    body:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 0)
    W.body = body
    buildHeader(win)
    win:Hide()
    win:SetScript("OnHide", function()
        UI.cancelNavigation()
        stopTransition()
        if W.menu then
            W.menu:Hide()
        end
    end)
    return win
end

-- Tab handlers can restore title controls even without raising the native frame.
local function restoreOtherHeader()
    if W.view == "other" and AuctionHouseFrame then
        if AuctionHouseFrame:GetFrameStrata() ~= "HIGH" then
            W.placeHouse()
        else
            houseHeader(AuctionHouseFrame, false)
        end
    end
end

-- Away from the auction house (UI.openAway) the window holds our pages alone: the house's tabs, More
-- and Simple mode leave its header, and the game's frame is not touched. Escape reaches the window
-- through a frame of its own in UISpecialFrames, shown only meanwhile, because at the auction house
-- the game closes its own frame first and the window follows.
function W.setAway(on)
    on = on and true or nil
    if W.away == on then
        return
    end
    W.away = on
    local catcher = W.awayCatcher
    if on and not catcher then
        catcher = CreateFrame("Frame", "ForeverFlipAway", UIParent)
        catcher:Hide()
        catcher:SetScript("OnHide", function(self)
            -- A hidden interface (Alt+Z) hides its children too, but they stay shown.
            if W.away and not self:IsShown() then
                W.hide()
            end
        end)
        if type(UISpecialFrames) == "table" then
            table.insert(UISpecialFrames, "ForeverFlipAway")
        end
        W.awayCatcher = catcher
    end
    if catcher then
        catcher:SetShown(on == true)
    end
    if W.head then
        W.placePurse()
        W.placeTabs()
        W.moreList = nil
    end
end

function W.closeClicked()
    if W.away then
        W.hide()
    else
        F.AH.close()
    end
end

-- Which page the window shows: "codex" (ours), "buy", "sell", "mine" (the game's), or "other" with
-- another addon's tab to click.
W.view = "codex"
function W.show(view, tab, opening)
    UI.cancelNavigation()
    stopTransition()
    F.Log.phase("windowShows")
    W.veiled = nil
    local win = W.create()
    local target = view or W.view or "codex"
    local showing = not win:IsShown()
    local previous = W.view
    local changed = previous ~= target or showing
    if W.view == "codex" and target ~= W.view then
        UI.clearPageFocus()
        if UI.common.releaseDealView then
            UI.common.releaseDealView()
        end
    end
    if target == "other" and type(tab) == "table" and tab.Click then
        W.otherTabName = tabLabel(tab) or (tab == W.otherTab and W.otherTabName)
        W.otherTab = tab
    elseif W.otherTab and (not W.otherTab.IsShown or W.otherTab:IsShown()) then
        W.otherTab, W.otherTabName = nil, nil
    end
    W.view = target
    if W.view ~= "codex" and UI.materialRun then
        UI.common.clearMaterialRun()
    end
    if W.view ~= "codex" and F.Trade.op and (F.Trade.op.state == "quote" or F.Trade.op.state == "quoted") then
        F.Trade.cancel()
    end
    fitWindow(win)
    -- Showing a parent can fire OnShow on its children. Hide the previous
    -- expert page before bringing Buy or Simple mode back on screen.
    if UI.frame and W.view ~= "codex" then
        UI.frame:Hide()
    end
    UI.openingHouse = opening
    win:Show()
    W.keepReachable()
    if UI.frame and W.view == "codex" then
        UI.frame:Show()
    end
    UI.openingHouse = nil
    -- Scale changes invalidate the header above. Palette changes repaint it
    -- in applyPreferences. A warm reopen can keep the glyphs and anchors.
    if W.paintedView ~= W.view then
        for key, b in pairs(W.tabs) do
            b:select(key == W.view)
        end
        W.more:select(W.view == "other")
        W.paintedView = W.view
    end
    if W.menu then
        W.menu:Hide()
    end
    W.refreshMore()
    local houseContent = UI.housePage and UI.housePage(W.view)
    if UI.houseBags then
        UI.houseBags()
    end
    -- Addons measure their page and position attached windows in their click handlers.
    W.placeHouse()
    if W.view == "other" and type(tab) == "table" and tab.Click then
        -- The other addon can close the house, switch tabs or fail on this click.
        local ok = pcall(tab.Click, tab)
        if not win:IsShown() or W.view ~= "other" or W.otherTab ~= tab then
            return
        end
        if not ok then
            W.otherTab, W.otherTabName = nil, nil
            return W.show("codex")
        end
        restoreOtherHeader()
    end
    if not opening or not UI.frame then
        W.refreshHouse()
    end
    W.raiseHeader()
    -- On opening, UI.auctionHouseShown starts the reveal after the selected page is painted.
    if changed and not opening and W.view == target and not (W.motion and W.motion.active) then
        local current, prior = W.tabs[target], W.tabs[previous]
        local body = target == "codex" and UI.frame or W.body
        local ready = not UI.simpleMode() or (UI.simple and UI.simple:IsShown())
        if current and ready and (target ~= "codex" or F.db.introSeen) then
            local back = not showing and prior and current.navIndex < prior.navIndex
            local content = target == "codex" and activeContent() or houseContent
            UI.common.transition(body, showing and "open" or "tab", content or body, current, back)
        end
    end
    -- Some addons raise their page a moment after its tab is clicked; check once more on the next frame.
    if W.view == "other" and C_Timer and C_Timer.After and not W.deferredPlace then
        -- Several tab handlers can call W.show in one frame. One deferred pass is enough and
        -- reads the latest view, while avoiding a burst of place/raise work.
        local function recheck()
            if W.deferredPlace ~= recheck then
                return
            end
            W.deferredPlace = nil
            if W.view == "other" and W.frame and W.frame:IsShown() then
                restoreOtherHeader()
                W.raiseHeader()
            end
        end
        W.deferredPlace = recheck
        C_Timer.After(0, recheck)
    end
end

-- The header stays over everything in the window, an embedded addon page included (More): its own
-- strata, a frame level no page of another addon reaches, shown at full alpha. Leaving More once left
-- it under the window's artwork, the whole header blank.
W.HEADER_LEVEL = 5000
function W.raiseHeader()
    local head = W.head
    if not head then
        return
    end
    head:SetFrameStrata("DIALOG")
    if head.SetFrameLevel and (head.GetFrameLevel and head:GetFrameLevel() or 0) < W.HEADER_LEVEL then
        head:SetFrameLevel(W.HEADER_LEVEL)
    end
    head:SetAlpha(1)
    head:Show()
end

-- The setup (UI.showWelcome) hides the window until it is done: the window is laid out and
-- the game's frame kept off screen as when it shows, but only the setup is on screen.
function W.veil()
    stopTransition()
    UI.cancelNavigation()
    local win = W.frame
    if win and win:IsShown() then
        W.veiled = true
        win:Hide()
    end
end

function W.hide()
    UI.forecastJob = nil
    UI.cancelNavigation()
    UI.clearPageFocus()
    if UI.common.releaseDealView then
        UI.common.releaseDealView()
    end
    stopTransition()
    W.veiled = nil
    if W.menu then
        W.menu:Hide()
    end
    if W.view == "standard" then
        W.view = "codex"
    end
    W.otherTab = nil
    W.otherTabName = nil
    W.moreList = nil
    W.deferredPlace = nil
    if UI.housePage then
        UI.housePage(nil)
    end
    if W.frame then
        W.frame:Hide()
    end
    W.setAway(false)
    return W.placeHouse()
end

local function addonTabShown()
    if UI.tabPage and UI.tabPage:IsShown() then
        return true
    end
    local state = UI.tabLib and UI.tabLib.internalState
    if not state or type(state.Tabs) ~= "table" then
        return false
    end
    for _, tab in ipairs(state.Tabs) do
        local page = rawget(tab, "frameRef")
        if page and page:IsShown() then
            return true
        end
    end
    return false
end

function UI.canShowStandardAuction()
    if
        W.view ~= "codex"
        or not W.frame
        or not W.frame:IsShown()
        or not F.AH.isOpen()
        or (W.nativeHouse and W.nativeHouse.frame ~= AuctionHouseFrame)
        or (InCombatLockdown and InCombatLockdown())
        or (F.Trade.op and F.Trade.op.state == "awaiting")
        or F.Trade.postingNow()
    then
        return false
    end
    if addonTabShown() then
        local buy = houseTab(AuctionHouseFrame, "buy")
        return type(buy) == "table" and type(buy.Click) == "function" and (not buy.IsEnabled or buy:IsEnabled())
    end
    return true
end

function UI.showStandardAuction()
    if not UI.canShowStandardAuction() then
        return false
    end
    local buy = addonTabShown() and houseTab(AuctionHouseFrame, "buy")
    F.Trade.cancel()
    UI.frame:Hide()
    if not W.hide() or (buy and (not pcall(buy.Click, buy) or addonTabShown())) then
        W.show("codex")
        return false
    end
    if F.Trade.pendingPost then
        F.Trade.dismissPostWarning()
    end
    if UI.welcomeFrame then
        UI.welcomeFrame:Hide()
    end
    W.view = "standard"
    return true
end

-- The panel manager anchors the game's frame again each time a panel opens or closes, and the game
-- shows it again on each open: our place is set after it each time. It is checked from a frame of
-- our own on the next frame, never from a hook on UpdateUIPanelPositions or the frame's OnShow:
-- those ran our code inside every panel the game opened (the world map too), and the game then named
-- Forever Flip for an action that another addon's change had blocked.
local hooked
local function houseMoved(house)
    local spot = W.houseSpot
    if not spot or house:IsShown() ~= true then
        return false
    end
    local ok, point, relative, relativePoint, x, y = pcall(house.GetPoint, house, 1)
    return not ok
        or point ~= spot[1]
        or relative ~= spot[2]
        or relativePoint ~= spot[3]
        or x ~= spot[4]
        or y ~= spot[5]
        or (house.GetAlpha and house:GetAlpha() or 1) ~= spot.alpha
end

function W.watchHouse()
    local watch = W.houseWatch
    if not watch then
        watch = CreateFrame("Frame")
        watch:Hide()
        watch:SetScript("OnUpdate", function(self)
            local house = AuctionHouseFrame
            if type(house) ~= "table" or not house:IsShown() or not W.houseSpot then
                self:Hide()
            elseif not W.placing and houseMoved(house) then
                W.placeHouse()
            end
        end)
        W.houseWatch = watch
    end
    watch:Show()
end

function W.hook()
    local house = AuctionHouseFrame
    if hooked or type(house) ~= "table" then
        return
    end
    hooked = true
    -- An embedded page that moves the game's frame up a strata would cover the header and More.
    if hooksecurefunc and type(house.SetFrameStrata) == "function" then
        pcall(hooksecurefunc, house, "SetFrameStrata", function(_, strata)
            if W.view == "other" and strata ~= "HIGH" and not W.placing and W.frame and W.frame:IsShown() then
                W.placeHouse()
                W.raiseHeader()
            end
        end)
    end
end
