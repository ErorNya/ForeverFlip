-- Forever Flip window: our own merchant window.
-- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
-- earlier UI files come through UI.shared.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local text = S.text
local button = S.button
local icon = S.icon

-- Merchant window
-- The merchant's name in the header, as in the game's window, and three tabs: the goods, the buyback
-- list, and the Forever Flip page with what to sell to this merchant (one button sells it all) and what
-- to buy here for the auction house. The window is as tall as the rows of its tab.
local WIDTH, TALL = 496.9, 740
local PAD = UI.DIALOG_PAD
local INNER = WIDTH - 2 * PAD
-- Where a tab's body starts, and what stands under it: the gap, the foot's panel, the edge.
local BODY, UNDER = 98.3, UI.DIALOG_FOOT + PAD
local STOCK_ROW, STOCK_GAP = 43.9, 15.8
-- The line over the goods: the filter, and how many a click on Buy takes.
local CLICK_ROW = 35.1
local SELL_ROW, OFFER_ROW, OFFER_GAP = 36.9, 54.4, 12
local GOODS_PER_PAGE, BUYBACK_ROWS = 10, 12
local MERCHANT_SELL_ROWS, MERCHANT_BUY_ROWS = 6, 3
local MW = {}

-- Sets one line of a buy row: `full` when it fits beside the Buy button, else `short` (a large
-- price ran onto a second line, over the next row).
local function lineWidth(fs)
    return fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth() or 0
end
local function fitLine(fs, full, short)
    fs:SetText(full)
    local room = fs:GetWidth() or 0
    local need = lineWidth(fs)
    if room > 0 and need > room then
        fs:SetText(short)
    end
end

local function line(parent, font, justify)
    local fs = text(parent)
    fs:SetFontObject(font)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- "you have 7 • 3 left": the parts that have something to say.
local function joined(...)
    local shown = {}
    for _, part in ipairs({ ... }) do
        if part ~= "" then
            shown[#shown + 1] = part
        end
    end
    return table.concat(shown, " • ")
end

local function rowPanel(parent, y)
    local T = UI.theme
    local list = CreateFrame("Frame", nil, parent)
    list:SetPoint("TOPLEFT", PAD, y or 0)
    list:SetPoint("TOPRIGHT", -PAD, y or 0)
    T.panel(list, T.rgb.panel, T.rgb.line)
    return list
end

-- A row of a panel with its icon and the hairline over it. `inset` is where the content starts;
-- the line of an offer runs from edge to edge.
local function panelRow(kind, list, i, height, inset, side, top)
    local T = UI.theme
    local r = CreateFrame(kind, nil, list)
    r:SetHeight(height)
    r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * height)
    r:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * height)
    if i > 1 then
        local rule = T.rect(r, "BORDER", 0, T.rgb.rule)
        rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", top and 0 or inset, 0)
        rule:SetPoint("TOPRIGHT", top and 0 or -inset, 0)
    end
    if side then
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(side, side)
        if top then
            r.icon:SetPoint("TOPLEFT", inset, -top)
        else
            r.icon:SetPoint("LEFT", inset, 0)
        end
        T.itemRim(r, r.icon)
    end
    return r
end

-- A button of a row. The pointer over it still belongs to the row, whose item the tooltip shows.
local function rowButton(row, caption, height, width, onClick)
    local b = button(row, caption, width, onClick)
    b.labelHeight, b.labelPad, b.minWidth = height, 24.6, width
    -- "Buy" alone would make each row's button the violet one, which is the window's main action.
    UI.theme.variant(b, "plain", true)
    b:SetHeight(height)
    b.fitWidth()
    return b
end

local function itemTip(row)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if rawget(row, "goods") and GameTooltip.SetMerchantItem then
        GameTooltip:SetMerchantItem(row.goods)
        GameTooltip:AddLine(
            L("Only the Buy button buys. Shift-click it for a full stack. Right-click a bag item to sell it."),
            1,
            1,
            1,
            true
        )
        if F.Compat.dressable(rawget(row, "link")) ~= false then
            GameTooltip:AddLine(L("Ctrl-click the item to preview it."), 1, 1, 1, true)
        end
    elseif rawget(row, "buyback") and GameTooltip.SetBuybackItem then
        GameTooltip:SetBuybackItem(row.buyback)
    elseif rawget(row, "bag") and GameTooltip.SetBagItem then
        GameTooltip:SetBagItem(row.bag, row.slot)
    elseif rawget(row, "index") and GameTooltip.SetMerchantItem then
        GameTooltip:SetMerchantItem(row.index)
    elseif rawget(row, "link") and GameTooltip.SetHyperlink then
        GameTooltip:SetHyperlink(row.link)
    end
    UI.tipShow(GameTooltip, true)
end

local function leaveItem(row)
    if GameTooltip and GameTooltip:IsOwned(row) then
        GameTooltip:Hide()
    end
end

-- The game stands the dressing room beside its own merchant frame. That one waits off screen, so the
-- room opened under our window. It goes beside ours: at the right, or at the left where the screen ends.
local ROOM_GAP = 8
local function dressingRoomBeside()
    local room, win = DressUpFrame, MW.frame
    if not room or not room.IsShown or not room:IsShown() or not UIParent then
        return
    end
    local ours, its, screen = win:GetEffectiveScale(), room:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local left, right, width, edge = win:GetLeft(), win:GetRight(), room:GetWidth(), UIParent:GetRight()
    for _, n in ipairs({ ours or false, its or false, screen or false, left or false, right or false }) do
        if not U.finite(n) then
            return
        end
    end
    if not U.finite(width) or not U.finite(edge) then
        return
    end
    local rightRoom, leftRoom = edge * screen - right * ours, left * ours
    local atRight = rightRoom >= width * its or rightRoom >= leftRoom
    pcall(room.ClearAllPoints, room)
    if atRight then
        pcall(room.SetPoint, room, "TOPLEFT", win, "TOPRIGHT", ROOM_GAP, 0)
    else
        pcall(room.SetPoint, room, "TOPRIGHT", win, "TOPLEFT", -ROOM_GAP, 0)
    end
end

-- A click on an item never buys: that is the button's alone. With a modifier it does what it does in
-- the game's merchant window: Ctrl shows the item in the dressing room, Shift links it in the chat.
local function itemClick(row, mouse)
    if mouse and mouse ~= "LeftButton" and not F.Compat.clickName(mouse) then
        return
    end
    if F.Compat.itemClick(rawget(row, "link"), rawget(row, "bag"), rawget(row, "slot")) then
        dressingRoomBeside()
    end
end

-- A wheel event reuses the button under the mouse without another OnEnter.
local function displayRow(row, item, changed)
    row:SetShown(not not item)
    if GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(row) then
        if not row:IsVisible() then
            GameTooltip:Hide()
        elseif changed then
            itemTip(row)
        end
    end
end

-- The sale goes in paced batches (Trade.stepVendor), which prints what really sold at the end.
local function sellAll()
    F.Trade.sellAllToVendor()
    UI.merchant(true)
end

-- Gear goes the same paced way: the chat says what really sold once the sale ends (Trade).
local function sellGear()
    F.Trade.sellUnusableGear()
    UI.merchant(true)
end

local function sellJunk()
    F.Trade.sellJunk()
    UI.merchant(true)
end

-- The hover of a button that sells a list (`button.sale`): what goes to the merchant and for how
-- much, the dearest first. One line an item, however many slots it lies in. `button.saleWords`: the
-- title, the line without a sale and the note under it, for another list than Sell to vendor's.
local SALE_LINES = 12
local SALE_WORDS = {
    title = "Sell to this merchant",
    empty = "No item in your bags is worth more to a merchant.",
    note = "Only what a merchant pays more for than the auction house. Alt-click an item in your bags to keep it. The last 12 sold can be bought back here.",
}
local JUNK_WORDS = {
    title = "Sell junk",
    empty = "No grey items in your bags.",
    note = "Every grey item in your bags. Alt-click one there to keep it. The last 12 sold can be bought back here.",
}
function UI.common.merchantSaleTip(owner)
    local tip, sale = GameTooltip, rawget(owner, "sale")
    if not tip then
        return
    end
    local words = rawget(owner, "saleWords") or SALE_WORDS
    tip:SetOwner(owner, "ANCHOR_TOP")
    tip:SetText(L(words.title), 1, 1, 1, 1, true)
    local wait = words == SALE_WORDS and UI.common.waitNote("\n")
    if not sale or #sale == 0 then
        tip:AddLine(wait or L(words.empty), 0.8, 0.8, 0.8, true)
        UI.tipShow(tip)
        return
    end
    local goods, of, total = {}, {}, 0
    for _, v in ipairs(sale) do
        local g = of[v.key]
        if not g then
            g = { name = U.linkTitle(v.link), count = 0, price = 0 }
            if not g.name then
                g.name = UI.common.nameOf(v.key, v.link)
            end
            of[v.key], goods[#goods + 1] = g, g
        end
        g.count, g.price, total = g.count + (v.count or 1), g.price + v.price, total + v.price
    end
    table.sort(goods, function(a, b)
        if a.price ~= b.price then
            return a.price > b.price
        end
        return a.name < b.name
    end)
    local shown = #goods > SALE_LINES and SALE_LINES - 1 or #goods
    local rest = total
    for i = 1, shown do
        local g = goods[i]
        rest = rest - g.price
        tip:AddDoubleLine(g.name .. (g.count > 1 and " x" .. g.count or ""), U.money(g.price), 1, 1, 1, 1, 1, 1)
    end
    if shown < #goods then
        tip:AddDoubleLine(string.format(L("and %d more"), #goods - shown), U.money(rest), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    tip:AddLine(" ")
    tip:AddDoubleLine(L("Bag slots emptied"), tostring(#sale), 0.8, 0.8, 0.8, 1, 1, 1)
    tip:AddDoubleLine(L("You receive"), U.money(total), 0.8, 0.8, 0.8, 1, 1, 1)
    tip:AddLine(" ")
    tip:AddLine(L(words.note), 0.8, 0.8, 0.8, true)
    if wait then
        tip:AddLine(" ")
        tip:AddLine(wait, 0.8, 0.8, 0.8, true)
    end
    UI.tipShow(tip)
end
function UI.common.leaveSaleTip(owner)
    if GameTooltip and GameTooltip:IsOwned(owner) then
        GameTooltip:Hide()
    end
end

-- Forever Flip's own merchant window
-- A window of ours on UIParent, as the auction house has: the merchant's goods, the buyback list and
-- the Forever Flip page (what to sell here, what to buy here for the auction house). Nothing is put
-- into the game's stock list. Its frame stays shown, as hiding it ends the talk with the
-- merchant: while our window is open it is see-through and shrunk to a point; the header's Game
-- window button gives it back as it was, with a small button beside it to come back. Every visit
-- opens on our window.
UI.merchantWin = MW
-- The game's frame out of sight, or back as it was. Only the widget API: alpha, scale, mouse, anchor.
local nativeHidden, nativeAlpha, nativeMouse, nativePoints
-- The game sizes the merchant's tabs to their captions. Measured while the frame was shrunk, a
-- caption reads a thousand times too wide: MerchantFrameTab1 came back 14,186 pixels wide, a bar
-- across the screen. The widths read before shrinking go back with the size.
local nativeTabs
local function tabFrames()
    local tabs = {}
    for i = 1, 4 do
        local tab = _G["MerchantFrameTab" .. i]
        if tab and tab.GetWidth and tab.SetWidth then
            tabs[#tabs + 1] = tab
        end
    end
    return tabs
end
local function readTabs()
    local widths = {}
    for _, tab in ipairs(tabFrames()) do
        local ok, width = pcall(tab.GetWidth, tab)
        if ok and type(width) == "number" and width > 0 and width < 1000 then
            widths[tab] = width
        end
    end
    return widths
end
local function restoreTabs(widths)
    for _, tab in ipairs(tabFrames()) do
        local ok, width = pcall(tab.GetWidth, tab)
        local saved = widths and widths[tab]
        if ok and type(width) == "number" and width >= 1000 then
            pcall(tab.SetWidth, tab, saved or 115)
        end
    end
end
-- The game's panel layout anchors its frames with offsets divided by their scale. Laid out again
-- while the frame was shrunk, its offsets grew a thousandfold and Game window showed it far off
-- screen. The anchor read before shrinking goes back with the size.
local function readPoints(m)
    if not (m.GetNumPoints and m.GetPoint) then
        return nil
    end
    local ok, n = pcall(m.GetNumPoints, m)
    if not ok or type(n) ~= "number" or n < 1 then
        return nil
    end
    local points = {}
    for i = 1, n do
        local point, rel, relPoint, x, y = m:GetPoint(i)
        if not point then
            return nil
        end
        points[i] = { point, rel, relPoint, x or 0, y or 0 }
    end
    return points
end
-- Where the game's panel layout puts a left-hand panel such as the merchant's.
local PANEL_SPOT = { "TOPLEFT", nil, "TOPLEFT", 16, -116 }
-- An anchor taken while the frame was shrunk has offsets a thousand times too large: no screen is
-- 5000 pixels away, so such an anchor is not the one the player saw.
local function sanePoints(points)
    for _, p in ipairs(points or {}) do
        if math.abs(p[4] or 0) > 5000 or math.abs(p[5] or 0) > 5000 then
            return nil
        end
    end
    return points
end
-- The frame's edges against the screen's: false only when they are known to lie outside it.
local function onScreen(m)
    local left, top = m.GetLeft and m:GetLeft(), m.GetTop and m:GetTop()
    local width, height =
        UIParent and UIParent.GetWidth and UIParent:GetWidth(), UIParent and UIParent.GetHeight and UIParent:GetHeight()
    if type(left) ~= "number" or type(top) ~= "number" or type(width) ~= "number" or type(height) ~= "number" then
        return true
    end
    return left > -100 and left < width - 50 and top > 50 and top < height + 100
end
local function restorePoints(m, points)
    if not m.ClearAllPoints or not m.SetPoint then
        return
    end
    -- The anchor read when the merchant opened can be missing (the layout had not run yet) or
    -- already shrunk: Game window then hid our window and showed the game's far off screen.
    points = sanePoints(points)
    if points then
        pcall(m.ClearAllPoints, m)
        for _, p in ipairs(points) do
            pcall(m.SetPoint, m, p[1], p[2] or UIParent, p[3] or p[1], p[4], p[5])
        end
    end
    local current = sanePoints(readPoints(m))
    if not points and current and onScreen(m) then
        return
    end
    if not current or not onScreen(m) then
        pcall(m.ClearAllPoints, m)
        pcall(m.SetPoint, m, PANEL_SPOT[1], UIParent, PANEL_SPOT[3], PANEL_SPOT[4], PANEL_SPOT[5])
    end
end
-- Out of sight without shrinking: fully transparent, its mouse off, parked off the left edge of the
-- screen at its own size. A shrunk frame (scale 0.001) had the game measure its tab captions and
-- price lines a thousand times too wide, so Game window showed a bar across the screen, tabs on
-- top of each other and no prices. The panel layout puts the frame back on screen when another
-- panel opens; a frame of ours parks it again on the next frame while ours is in front. A hook on
-- UpdateUIPanelPositions ran our code inside every panel the game opened (the world map too), and
-- the game then named Forever Flip for an action that another addon's change had blocked.
local nativeClamped, parking, parkWatch
local function park(m)
    parking = true
    pcall(m.ClearAllPoints, m)
    pcall(m.SetPoint, m, "TOPRIGHT", UIParent, "TOPLEFT", -4000, 0)
    parking = false
end
local function parked(m)
    local ok, point, _, _, x = pcall(m.GetPoint, m, 1)
    return ok and point == "TOPRIGHT" and x == -4000
end
local function hideNative(hide)
    local m = MerchantFrame
    -- Retail frames may be userdata while the test harness uses tables.  The
    -- widget methods are the contract we need, so do not reject a real frame
    -- solely because of its Lua type.
    if not m or not m.SetAlpha then
        return
    end
    if hide then
        if not nativeHidden then
            nativeAlpha = tonumber((m.GetAlpha and m:GetAlpha())) or 1
            nativeMouse = true
            if m.IsMouseEnabled then
                nativeMouse = m:IsMouseEnabled() ~= false
            end
            nativeClamped = m.IsClampedToScreen and m:IsClampedToScreen() and true or false
            nativePoints = readPoints(m)
            nativeTabs = readTabs()
            nativeHidden = true
        end
        if not parkWatch and CreateFrame then
            parkWatch = CreateFrame("Frame")
            parkWatch:SetScript("OnUpdate", function(self)
                local frame = MerchantFrame
                if not nativeHidden or not frame or not frame:IsShown() then
                    self:Hide()
                elseif not parking and not parked(frame) then
                    park(frame)
                end
            end)
            MW.parkWatch = parkWatch
        end
        if parkWatch then
            parkWatch:Show()
        end
        -- A frame left shrunk by an earlier version of this code gets its size back first.
        if m.GetScale and m.SetScale and (tonumber((m:GetScale())) or 1) < 0.3 then
            m:SetScale(1)
        end
        m:SetAlpha(0)
        if m.EnableMouse then
            pcall(m.EnableMouse, m, false)
        end
        if m.SetClampedToScreen then
            pcall(m.SetClampedToScreen, m, false)
        end
        park(m)
    elseif nativeHidden then
        nativeHidden = nil
        -- A value read while the game's frame faded in would give it back invisible: Game window
        -- then showed nothing. Only a visible alpha returns.
        m:SetAlpha(nativeAlpha and nativeAlpha >= 0.5 and nativeAlpha or 1)
        if m.SetClampedToScreen then
            pcall(m.SetClampedToScreen, m, nativeClamped)
        end
        restorePoints(m, nativePoints)
        nativePoints = nil
        restoreTabs(nativeTabs)
        nativeTabs = nil
        if m.EnableMouse then
            pcall(m.EnableMouse, m, nativeMouse)
        end
    end
end

local function merchantOpen()
    return MerchantFrame and MerchantFrame:IsShown() and true or false
end

-- The quantity picker and purchase prompts live on UIParent, so shrinking
-- MerchantFrame leaves them active. Its own helper checks the picker owner
-- and leaves a bag split alone. Never accept a purchase on the way back.
local function cancelNativeActions()
    if MerchantFrame_CloseStackSplitFrame then
        pcall(MerchantFrame_CloseStackSplitFrame)
    end
    -- Only a prompt that is shown: hiding one runs the game's popup code from ours, which rewrites
    -- the game's list of shown popups, and its guild window reads that list on every rank update.
    if StaticPopup_Hide then
        for _, which in ipairs({
            "CONFIRM_PURCHASE_TOKEN_ITEM",
            "CONFIRM_PURCHASE_NONREFUNDABLE_ITEM",
            "CONFIRM_HIGH_COST_ITEM",
            "CONFIRM_PURCHASE_ITEM_DELAYED",
        }) do
            if not StaticPopup_Visible or StaticPopup_Visible(which) then
                pcall(StaticPopup_Hide, which)
            end
        end
    end
    -- The repair button toggles the mode. Older clients implement its
    -- handler inline, without the global function.
    if not InRepairMode then
        return
    end
    local ok, repairing = pcall(InRepairMode)
    if not ok or not repairing then
        return
    end
    if MerchantRepairItemButton_OnClick then
        pcall(MerchantRepairItemButton_OnClick)
    elseif HideRepairCursor and pcall(HideRepairCursor) and MerchantFrame.UnregisterEvent then
        pcall(MerchantFrame.UnregisterEvent, MerchantFrame, "PLAYER_MONEY")
    end
end

-- What the row's money line and its count read: "7 ×" and the price of one.
local function pricedRow(r, right, gap)
    local T = UI.theme
    r.price = line(r, T.tableFont(), "RIGHT")
    r.price:SetPoint("RIGHT", right, "LEFT", -gap, T.TEXT_LIFT)
    r.times = line(r, T.tableFont(), "RIGHT")
    r.times:SetPoint("RIGHT", r.price, "LEFT", -8.8, 0)
    local function show(fs, value)
        fs:SetText(value or "")
        return tonumber((fs:GetStringWidth())) or 0
    end
    function r.cost(count, money)
        show(r.price, money)
        show(r.times, count and count .. " ×")
    end
end

-- A row of goods or buyback: icon, name in its quality's colour, a line under it with what is held
-- and left, the count and the price, and the button, which alone buys.
local function stockRow(list, index, caption, onBuy, onLeave)
    local T, C = UI.theme, UI.theme.rgb
    local r = panelRow("Button", list, index, STOCK_ROW, 10.5, 22.8)
    local function leave()
        leaveItem(r)
        if onLeave then
            onLeave()
        end
    end
    T.rect(r, "HIGHLIGHT", 0, C.white, 0.03):SetAllPoints()
    r.count = text(r, "NumberFontNormal")
    r.count:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", -1, 1)
    r.buy = rowButton(r, caption, 26.3, 80.8, function()
        onBuy(r)
    end)
    r.buy:SetPoint("RIGHT", -10.5, 0)
    pricedRow(r, r.buy, 14)
    r.name = line(r, T.strong("ForeverFlipGoodsName", 12.3, C.white))
    r.info = line(r, T.text("ForeverFlipGoodsInfo", 10.5, C.muted))
    r:SetScript("OnEnter", itemTip)
    r:SetScript("OnLeave", leave)
    r.buy:HookScript("OnEnter", function()
        itemTip(r)
    end)
    r.buy:HookScript("OnLeave", leave)
    r:SetScript("OnClick", itemClick)
    r:Hide()
    return r
end

local function qualityColor(row, link)
    local id = tonumber(link and link:match("item:(%d+)"))
    local quality = id and select(3, U.itemInfo(id))
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    row.name:SetTextColor(color and color.r or 1, color and color.g or 1, color and color.b or 1)
end

-- How many units a click buys: the typed amount, or all that is left of a limited item.
local function clickAmount(g)
    local qty = math.max(1, math.floor(tonumber(MW.amount and MW.amount:GetText()) or 1))
    return F.Merchant.units(g, g.available > 0 and math.min(qty, g.available) or qty)
end

local function stockText(r, g, buyback)
    local T = UI.theme
    local name = g.name or "?"
    local left = not buyback and g.available >= 0 and string.format(L("%d left"), g.available) or ""
    -- What the bags, bank and mail already hold of it, which the game's window does not say.
    local id = tonumber(g.link and g.link:match("item:(%d+)"))
    local held = not buyback and id and F.Crafting.have(id) or 0
    local currency = not buyback and g.extended and L("special currency") or ""
    local info = joined(held > 0 and string.format(L("you have %d"), held) or "", left, currency)
    r.stock = { name = name }
    r.name:SetText(name)
    r.info:SetText(info)
    r.info:SetShown(info ~= "")
    -- A long name has the row's height for a second line while nothing stands under it.
    r.name:SetWordWrap(info == "")
    if r.name.SetMaxLines then
        r.name:SetMaxLines(info == "" and 2 or 1)
    end
    local bundle = g.stack > 1
    if buyback then
        local each = g.price / g.stack
        local even = each == math.floor(each)
        r.cost(even and g.stack or nil, U.wallet(even and each or g.price))
        -- A price that does not divide is shown for the whole stack, and its count is on the icon.
        r.count:SetText(not even and g.stack or "")
    elseif g.price > 0 or not g.extended then
        -- A bundle has one price for all of it, and its count is on the icon.
        r.cost(not bundle and clickAmount(g) or nil, U.wallet(g.price))
    else
        r.cost(nil, "")
    end
    for fs, y in pairs({ [r.name] = info ~= "" and 8 or 0, [r.info] = -8.3 }) do
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", r, "LEFT", 41.3, y + T.TEXT_LIFT)
        fs:SetPoint("RIGHT", r.times, "LEFT", -10, y)
    end
end

local function canBuyGoods(g)
    -- Merchants report -1 for unlimited stock and 0 for a sold-out item.
    return g and g.purchasable ~= false and g.available ~= 0
end

-- A merchant may reuse a slot or update a price before MERCHANT_UPDATE.
-- Availability can change without changing the offer and is checked live.
local function sameGoods(row, index, item)
    return item
        and rawget(row, "goods") == index
        and rawget(row, "link") == item.link
        and row.stock.name == item.name
        and row.goodsStack == item.stack
        and row.goodsPrice == item.price
        and row.extended == item.extended
end

-- A Shift-click while a chat line is typed links the item there, as everywhere in the game: it must
-- not buy a stack by mistake.
local function linkedInChat(self)
    if IsModifiedClick and IsModifiedClick("CHATLINK") and rawget(self, "link") and F.Compat.typingChat() then
        F.Compat.insertLink(self.link)
        return true
    end
end

-- Buy takes the amount set over the goods; with Shift a full stack.
local function buyGoods(self)
    if linkedInChat(self) then
        return
    end
    local i = rawget(self, "goods")
    if not i or not merchantOpen() then
        return
    end
    local g = i <= F.Compat.merchantCount() and F.Compat.merchantGoods(i)
    if not sameGoods(self, i, g) then
        UI.merchant(true)
        return
    end
    if not canBuyGoods(g) then
        return
    end
    local qty = clickAmount(g)
    if IsShiftKeyDown and IsShiftKeyDown() then
        local id = tonumber(g.link and g.link:match("item:(%d+)"))
        local most = id and select(8, U.itemInfo(id))
        qty = math.max(1, tonumber(most) or 1)
        qty = g.available > 0 and math.min(qty, g.available) or qty
    end
    local wanted = F.Merchant.units(g, qty)
    local bought, why = F.Merchant.purchase(i, g, qty)
    if not bought then
        F.Log.say("Forever Flip: " .. L(S.MESSAGES[why] or why))
    elseif bought < wanted then
        F.Log.say("Forever Flip: " .. string.format(L("The bags have room for %d of %d."), bought, wanted))
    end
end

local function sameBuyback(row, item)
    return item
        and rawget(row, "buyback")
        and rawget(row, "link") == item.link
        and row.stock.name == item.name
        and row.buybackStack == item.stack
        and row.buybackPrice == item.price
end

local function buyBack(self)
    if linkedInChat(self) then
        return
    end
    -- Selling another item shifts the buyback slots even before MERCHANT_UPDATE.
    local i = rawget(self, "buyback")
    if not i or not merchantOpen() then
        return
    end
    if i > F.Compat.buybackCount() or not sameBuyback(self, F.Compat.buybackGoods(i)) then
        UI.merchant(true)
        return
    end
    F.Compat.buyback(i)
end

-- As tall as the shown tab: what its body takes, from under the tabs down to the foot's panel.
local function fitWindow(body)
    local height = BODY + body + UNDER
    if MW.height ~= height then
        MW.height = height
        MW.frame:SetHeight(height)
    end
end

local function stockHeight(list, count)
    local rows = math.max(1, count) * STOCK_ROW + 1.8 + (rawget(list, "footerHeight") or 0)
    list:SetHeight(rows)
    return rows + STOCK_GAP
end

-- What the shown buttons of the foot take, with the gaps between them and at both ends
-- (UI.dialogFoot: 8.8 at the right end, 7 between two).
local function footTaken(list)
    local taken, shown = 8.8, 0
    for _, b in ipairs(list) do
        if b:IsShown() then
            taken, shown = taken + (tonumber((b:GetSize())) or 0), shown + 1
        end
    end
    return taken + 7 * math.max(0, shown - 1)
end

-- The repair button's caption: `short` where the three buttons would not fit side by side.
local function repairCaption(short)
    local cost = MW.repairCost or 0
    MW.repair:SetText(
        cost > 0 and L(short and "Repair" or "Repair all") .. ": " .. U.money(cost) or L("Nothing to repair")
    )
end

-- The foot's panel: its line and the buttons of the shown tab.
local function footLine(message)
    MW.status:SetText(message)
    MW.game:SetShown(MW.view == "codex")
    MW.repair:SetShown(MW.view == "goods" and F.Compat.repairCost() ~= nil)
    MW.junk:SetShown(MW.view == "goods")
    UI.merchantButton:SetShown(MW.view ~= "codex")
    local list = { MW.game, MW.repair, MW.junk, UI.merchantButton }
    MW.foot.buttons(list)
    if MW.repair:IsShown() and footTaken(list) > INNER - 8.8 then
        repairCaption(true)
        MW.foot.buttons(list)
    end
    -- Where the buttons leave room for half a word, the line stays empty: its hover says it all.
    if MW.view ~= "codex" and lineWidth(MW.status) > INNER - 22.3 - footTaken(list) then
        MW.status:SetText("")
    end
    MW.always:SetShown(MW.view == "codex")
    MW.alwaysLabel:SetShown(MW.view == "codex")
    if MW.view == "codex" then
        MW.status:SetPoint("RIGHT", MW.alwaysLabel, "LEFT", -10, 0)
    end
end

function MW.page(key)
    local previous = MW.view
    MW.view = key
    for k, page in pairs(MW.pages) do
        page:SetShown(k == key)
        MW.tabs[k].choose(k == key)
    end
    UI.merchant(true)
    if previous ~= key then
        local tab, prior = MW.tabs[key], MW.tabs[previous]
        UI.common.transition(MW.frame, "tab", MW.pages[key], tab, prior and tab.navIndex < prior.navIndex)
    end
end

-- The window grows downwards from its header, so its corner is what the settings keep.
local function pinTop(win)
    local x, y = win:GetLeft(), win:GetTop()
    if type(x) ~= "number" or type(y) ~= "number" then
        return
    end
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    return x, y
end

local function saleHover(b)
    b:SetMotionScriptsWhileDisabled(true)
    b:SetScript("OnEnter", UI.common.merchantSaleTip)
    b:SetScript("OnLeave", UI.common.leaveSaleTip)
end

-- Settings > Interface > Forever Flip merchant window, on the window it is about: at the foot of the
-- Forever Flip tab, beside the button that opens the game's window.
local function openSwitch(foot)
    local T = UI.theme
    local box = UI.common.switch(foot, true)
    box:SetPoint("RIGHT", MW.game, "LEFT", -10, 0)
    local label = line(foot, T.text("ForeverFlipFootLabel", 11.4, T.rgb.soft), "RIGHT")
    label:SetText(L("Always open"))
    label:SetPoint("RIGHT", box, "LEFT", -8, T.TEXT_LIFT)
    box:SetScript("OnClick", function(self)
        F.Engine.input()
        F.db.settings.merchantWindow = self:GetChecked() and true or false
        F.Engine.changed()
    end)
    UI.tip(
        box,
        "Forever Flip merchant window",
        "Open merchants on Forever Flip's window. Off: the game's own window, with a Forever Flip button beside it.",
        "ANCHOR_TOP"
    )
    MW.always, MW.alwaysLabel = box, label
end

-- The filter over the goods: only what the player can buy now. Its words turn it on and off as well.
local function buyableSwitch(goods)
    local T = UI.theme
    local box = UI.common.switch(goods, false)
    box:SetPoint("LEFT", goods, "TOPLEFT", PAD, -13.2)
    local label = line(goods, T.text("ForeverFlipFootLabel", 11.4, T.rgb.soft))
    label:SetText(L("Only what I can buy"))
    label:SetPoint("LEFT", box, "RIGHT", 8, T.TEXT_LIFT)
    if box.SetHitRectInsets then
        box:SetHitRectInsets(-4, -12 - (tonumber((label:GetStringWidth())) or 0), -4, -4)
    end
    box:SetScript("OnClick", function(self)
        F.Engine.input()
        F.db.settings.merchantBuyable = self:GetChecked() and true or false
        MW.goodsPage, MW.listed = 1, nil
        F.Engine.changed()
        MW.refreshGoods()
    end)
    UI.tip(
        box,
        "Only what I can buy",
        "Hides goods that are sold out or that you cannot pay for. Goods with a red icon stay: you can buy them, but this character cannot use them.",
        "ANCHOR_TOP"
    )
    MW.buyable, MW.buyableLabel = box, label
end

-- The table's foot: the number of goods at the left, the pages in the middle and the gold at the right
-- end, where the game's window has it. A purse too wide for its half moves the pages over.
local function placeFoot()
    local foot = MW.goodsFoot
    local function width(region, fallback)
        return tonumber((region:GetWidth())) or fallback
    end
    local half = width(foot, INNER - 2) / 2
    local pager = (tonumber((foot.pages:GetStringWidth())) or 30) / 2 + 8.8 + width(foot.next, 26.3)
    local over = width(foot.tiles[2], 150) + 12.3 + 8.8 + pager - half
    foot.pages:SetPoint("CENTER", foot, "CENTER", -math.max(0, over), UI.theme.TEXT_LIFT)
end

local function buildWindow()
    local T, C = UI.theme, UI.theme.rgb
    -- Above the native merchant frame. The native frame is faded and parked while this one is open,
    -- but some clients still draw its chrome on the medium strata for one frame after MERCHANT_SHOW.
    local win = UI.dialog("ForeverFlipMerchant", WIDTH, TALL, "Merchant")
    MW.frame, MW.head, MW.name = win, win.head, win.nameText
    -- Whose goods these are, in place of the emblem and the wordmark: the Forever Flip tab has the name.
    win.emblem:Hide()
    win.brand:Hide()
    MW.name:ClearAllPoints()
    MW.name:SetPoint("LEFT", 16.7, T.TEXT_LIFT)
    MW.name:SetPoint("RIGHT", win.close, "LEFT", -10, T.TEXT_LIFT)
    win:ClearAllPoints()
    local at = F.db and F.db.settings and F.db.settings.merchantPos
    if type(at) == "table" and type(at[3]) == "number" and type(at[4]) == "number" then
        win:SetPoint(at[1], UIParent, at[2], at[3], at[4])
        if at[1] ~= "TOPLEFT" then
            pinTop(win)
        end
    else
        win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
    end
    win:Hide()
    -- Escape closes it, and with it the talk with the merchant.
    if type(UISpecialFrames) == "table" then
        table.insert(UISpecialFrames, "ForeverFlipMerchant")
    end
    win:SetScript("OnHide", function()
        -- Alt+Z hides UIParent and triggers this handler on a still-open window.
        if not win:IsShown() and not MW.switching and merchantOpen() then
            F.Compat.closeMerchant()
        end
    end)
    function win.onMoved()
        local x, y = pinTop(win)
        if x and F.db and F.db.settings then
            F.db.settings.merchantPos = { "TOPLEFT", "BOTTOMLEFT", math.floor(x + 0.5), math.floor(y + 0.5) }
        end
    end
    MW.tabs, MW.pages = {}, {}
    local third = (INNER - 7) / 3
    for index, t in ipairs({
        { "goods", "Merchant", "shopping-bag" },
        { "buyback", "Buyback", "refresh-cw" },
        { "codex", "Forever Flip", "layers" },
    }) do
        local key = t[1]
        local b = UI.viewTab(win, third, t[2], t[3])
        b.navIndex = index
        b:SetPoint("TOPLEFT", PAD + (index - 1) * (third + 3.5), -UI.DIALOG_TOP)
        b:SetScript("OnClick", function()
            F.Engine.input()
            MW.page(key)
        end)
        MW.tabs[key] = b
        local page = CreateFrame("Frame", nil, win)
        page:SetPoint("TOPLEFT", 0, -BODY)
        page:SetPoint("BOTTOMRIGHT", 0, UNDER)
        page:Hide()
        MW.pages[key] = page
    end

    MW.close = win.close
    MW.close:SetScript("OnClick", function()
        MW.switching = true
        win:Hide()
        MW.switching = nil
        F.Compat.closeMerchant()
    end)
    -- Switch presentation only. Hiding MerchantFrame itself would end
    -- the conversation and invalidate the merchant item indices.
    MW.back = button(MerchantFrame, "Forever Flip", 128, function()
        if not MW.native or not merchantOpen() then
            return
        end
        cancelNativeActions()
        MW.back:Hide()
        MW.native = nil
        hideNative(true)
        UI.common.showWindow(win)
        UI.merchant(true)
    end)
    MW.back:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 6, -6)
    MW.back:SetClampedToScreen(true)
    MW.back:Hide()

    local foot = UI.dialogFoot(win)
    MW.foot, MW.status = foot, foot.status
    local note = CreateFrame("Frame", nil, foot)
    note:SetAllPoints(foot.status)
    UI.barHover(note, function()
        return MW.note
    end)
    MW.game = UI.dialogButton(button(foot, "Game window", 79, function()
        if not MW.opened or not merchantOpen() then
            return
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
        MW.native, MW.switching = true, true
        win:Hide()
        MW.switching = nil
        hideNative(false)
        MW.back:Show()
    end))
    UI.tip(MW.game, nil, "Game window: the merchant's own window", "ANCHOR_TOP")
    openSwitch(foot)
    MW.repair = UI.dialogButton(button(foot, "Repair all", 79, function()
        F.Compat.repairAll()
        UI.merchant(true)
    end))
    -- The game's Sell All Junk button went out of sight with its window.
    MW.junk = UI.dialogButton(button(foot, "Sell junk", 79, sellJunk))
    MW.junk.saleWords = JUNK_WORDS
    saleHover(MW.junk)
    UI.merchantButton = UI.dialogButton(button(foot, "Sell to vendor", 112, sellAll), true)
    saleHover(UI.merchantButton)
    local function money()
        MW.goodsFoot.tiles[2]:set(U.wallet(GetMoney and GetMoney() or 0))
        placeFoot()
    end
    foot:SetScript("OnShow", money)
    foot:SetScript("OnEvent", F.Engine.merchantMoved)
    if foot.RegisterEvent then
        foot:RegisterEvent("PLAYER_MONEY")
        foot:RegisterEvent("MERCHANT_UPDATE")
    end
    MW.updateMoney = money

    -- The goods, ten to a page as in the game's window.
    local goods = MW.pages.goods
    local list = rowPanel(goods, -CLICK_ROW)
    MW.goodsList, MW.goods, MW.goodsPage = list, {}, 1
    for i = 1, GOODS_PER_PAGE do
        MW.goods[i] = stockRow(list, i, "Buy", buyGoods, MW.releaseGoods)
    end
    MW.goodsEmpty = line(list, T.text("ForeverFlipGoodsEmpty", 11.4, C.muted))
    MW.goodsEmpty:SetPoint("LEFT", list, "TOPLEFT", 11.4, -STOCK_ROW / 2 + T.TEXT_LIFT)
    MW.goodsEmpty:SetPoint("RIGHT", list, "TOPRIGHT", -11.4, -STOCK_ROW / 2 + T.TEXT_LIFT)
    MW.goodsEmpty:SetText(L("You cannot buy anything here now. Turn the filter off to see all the goods."))
    MW.goodsEmpty:Hide()
    local pages = { size = GOODS_PER_PAGE }
    function pages.turn(step)
        MW.goodsPage = math.max(1, MW.goodsPage + step)
        UI.merchant(true)
    end
    MW.goodsTable = pages
    MW.goodsFoot = UI.tableFoot(list, { pages }, { {}, { L("Wallet"), "white" } }, 2)
    MW.prev, MW.next, MW.pageText = MW.goodsFoot.prev, MW.goodsFoot.next, MW.goodsFoot.pages
    MW.money = MW.goodsFoot.tiles[2].value
    MW.pageText:ClearAllPoints()
    MW.prev:ClearAllPoints()
    MW.prev:SetPoint("RIGHT", MW.pageText, "LEFT", -8.8, -T.TEXT_LIFT)
    MW.next:ClearAllPoints()
    MW.next:SetPoint("LEFT", MW.pageText, "RIGHT", 8.8, -T.TEXT_LIFT)
    MW.goodsFoot.tiles[2]:ClearAllPoints()
    MW.goodsFoot.tiles[2]:SetPoint("RIGHT", MW.goodsFoot, "RIGHT", -12.3, 0)
    MW.goodsFoot.note:Hide()
    placeFoot()
    buyableSwitch(goods)
    -- How many a click on Buy takes (the game asks in a picker after a Shift-click); Shift takes a stack.
    MW.amount = UI.fieldBox(goods, 44, 3)
    MW.amount:SetHeight(26.3)
    MW.amount:SetText("1")
    MW.amount:SetPoint("RIGHT", goods, "TOPRIGHT", -PAD, -13.2)
    MW.amountLabel = line(goods, T.text("ForeverFlipFootLabel", 11.4, C.soft), "RIGHT")
    MW.amountLabel:SetText(L("A click buys"))
    MW.amountLabel:SetPoint("RIGHT", MW.amount, "LEFT", -8, T.TEXT_LIFT)
    MW.amount:HookScript("OnTextChanged", function(_, typed)
        if typed then
            MW.refreshGoods()
        end
    end)
    UI.tip(
        MW.amount,
        "A click buys",
        "How many one click on Buy takes. Shift-click Buy for a full stack.",
        "ANCHOR_TOP"
    )
    goods:EnableMouseWheel(true)
    goods:SetScript("OnMouseWheel", function(_, delta)
        pages.turn(-delta)
    end)

    local back = rowPanel(MW.pages.buyback)
    MW.buybackList, MW.buyback = back, {}
    for i = 1, BUYBACK_ROWS do
        MW.buyback[i] = stockRow(back, i, "Buy back", buyBack)
    end
    MW.buybackEmpty = line(back, T.text("ForeverFlipGoodsEmpty", 11.4, C.muted))
    MW.buybackEmpty:SetPoint("LEFT", 11.4, T.TEXT_LIFT)
    MW.buybackEmpty:SetPoint("RIGHT", -11.4, T.TEXT_LIFT)
    MW.buybackEmpty:SetText(L("Items you sell to this merchant can be bought back here."))
end

-- UI.merchantSelect(true) opens the Forever Flip page, (false) the goods.
function UI.merchantSelect(on, closing)
    if not MW.frame then
        return
    end
    if closing then
        return
    end
    MW.page(on and "codex" or "goods")
end

local function sectionTitle(view, words)
    local T = UI.theme
    local fs = line(view, T.caption("ForeverFlipMerchantSection", 9.7, T.rgb.word))
    fs:SetText(T.caps(L(words)))
    return fs
end

-- A row of what to sell here: icon, name, "7 ×" with the price of one, and Keep.
local function sellRow(view, i)
    local T = UI.theme
    local r = panelRow("Frame", view.sellList, i, SELL_ROW, 9.7, 21.1)
    r.altKeeps = true -- the click that keeps an item works here as in the bags (Compat.tooltipSlot)
    r:EnableMouse(true)
    r:SetScript("OnEnter", itemTip)
    r:SetScript("OnLeave", leaveItem)
    r:SetScript("OnMouseUp", itemClick)
    if r.EnableMouseWheel then
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", view.sellWheel)
    end
    -- Keep leaves the item in the bags at every merchant: the same list as Hide on My items,
    -- so Post all and the posting queues skip it too.
    r.keep = rowButton(r, "Keep", 28.1, 50.4, function()
        local key = rawget(r, "key")
        if not key or rawget(r.keep, "toDisenchant") then
            return
        end
        if view.keptMode then
            F.Trade.unhide(key)
            F.Engine.notify("unhidden")
        else
            F.Trade.hide(key, rawget(r, "name") or key)
            F.Engine.notify("kept")
        end
        UI.merchant(true)
    end)
    r.keep:SetPoint("RIGHT", -9.7, 0)
    UI.common.disenchantOnHover(r.keep)
    pricedRow(r, r.keep, 8.8)
    r.text = line(r, T.strong("ForeverFlipGoodsName", 12.3, T.rgb.white))
    r.text:SetPoint("LEFT", 38.6, T.TEXT_LIFT)
    r.text:SetPoint("RIGHT", r.times, "LEFT", -10, 0)
    return r
end

-- An offer: the name over its two prices, what one brings and how many sell a day, and Buy.
local function offerRow(view, i)
    local T, C = UI.theme, UI.theme.rgb
    local r = panelRow("Frame", view.buyList, i, OFFER_ROW, 8.8, 21.1, 8.2)
    r:EnableMouse(true)
    r:SetScript("OnEnter", itemTip)
    r:SetScript("OnLeave", leaveItem)
    r:SetScript("OnMouseUp", itemClick)
    if r.EnableMouseWheel then
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", view.buyWheel)
    end
    r.buy = rowButton(r, "Buy", 28.1, 70.2, function(self)
        local ok, why = F.Merchant.buy(self.offer)
        if not ok and why then
            F.Engine.notify(why)
        end
        UI.merchant(true)
    end)
    r.buy:SetPoint("RIGHT", -8.8, 0)
    local small = T.text("ForeverFlipOfferDetail", 10.5, C.muted)
    r.gain = line(r, T.text("ForeverFlipOfferGain", 11.4, C.green), "RIGHT")
    r.cost = line(r, small, "RIGHT")
    r.text = line(r, T.strong("ForeverFlipGoodsName", 12.3, C.white))
    r.prices = line(r, small)
    r.gain:SetPoint("RIGHT", r.buy, "LEFT", -8.8, 8.7 + T.TEXT_LIFT)
    r.cost:SetPoint("RIGHT", r.buy, "LEFT", -8.8, -9 + T.TEXT_LIFT)
    r.text:SetPoint("LEFT", 37.8, 8.4 + T.TEXT_LIFT)
    r.text:SetPoint("RIGHT", r.gain, "LEFT", -10, -0.3)
    r.prices:SetPoint("LEFT", 8.8, -11.8 + T.TEXT_LIFT)
    r.prices:SetPoint("RIGHT", r.cost, "LEFT", -10, -2.8)
    return r
end

local function createMerchantTab()
    buildWindow()
    local T, C = UI.theme, UI.theme.rgb
    local view = MW.pages.codex
    UI.merchantView = view
    UI.merchantTab = MW.tabs.codex
    UI.offerPanel = view -- the buy rows (UI.offerPanel.rows)

    view.sellTitle = sectionTitle(view, "Sell to this merchant")
    view.sellTitle:SetPoint("LEFT", view, "TOPLEFT", PAD, -14.1)
    -- Kept (N) shows the kept items in the bags, each with Return to sale; For sale goes back.
    view.keptMode = false
    view.keptToggle = rowButton(view, "Kept", 28.1, 40, function()
        view.keptMode = not view.keptMode
        view.sellOffset = 0
        UI.merchant(true)
    end)
    view.keptToggle:SetPoint("TOPRIGHT", -PAD, 0)
    -- Items in the bags no merchant buys: they are not on the list, so the page says how many there are.
    view.refused = line(view, T.text("ForeverFlipDialogStatus", 10.5, C.muted), "RIGHT")
    view.refused:SetPoint("RIGHT", view.keptToggle, "LEFT", -10, T.TEXT_LIFT)
    local reason = CreateFrame("Frame", nil, view)
    reason:SetPoint("TOPLEFT", view.refused, "TOPLEFT", 0, 6)
    reason:SetPoint("BOTTOMRIGHT", view.refused, "BOTTOMRIGHT", 0, -6)
    UI.barHover(reason, function()
        return MW.refusedNote
    end)
    -- The list; the wheel scrolls it. Its last line has the total and the two sales.
    view.sellList = rowPanel(view, -35.2)
    view.sellOffset = 0
    function view.sellWheel(_, delta)
        view.sellOffset = math.max(0, (view.sellOffset or 0) - delta)
        UI.merchant(true)
    end
    view.sellRows = {}
    for i = 1, MERCHANT_SELL_ROWS do
        view.sellRows[i] = sellRow(view, i)
    end
    view.sellThumb = T.rect(view.sellList, "OVERLAY", 3, C.hair)
    view.sellThumb:SetWidth(2.6)
    view.sellNote = line(view.sellList, T.text("ForeverFlipGoodsEmpty", 11.4, C.muted))
    view.sellNote:SetPoint("LEFT", view.sellList, "TOPLEFT", 10.6, -19.3 + T.TEXT_LIFT)
    view.sellNote:SetPoint("RIGHT", view.sellList, "TOPRIGHT", -10.6, -19.3 + T.TEXT_LIFT)
    local total = CreateFrame("Frame", nil, view.sellList)
    total:SetPoint("BOTTOMLEFT", 1, 1)
    total:SetPoint("BOTTOMRIGHT", -1, 1)
    total:SetHeight(SELL_ROW)
    local rule = T.rect(total, "BORDER", 0, C.rule)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 9.7, 0)
    rule:SetPoint("TOPRIGHT", -9.7, 0)
    view.sellFoot, view.sellRule = total, rule
    view.sellTotal = line(total, T.tableFont())
    view.sellAll = rowButton(total, "Sell all", 28.1, 40, sellAll)
    T.variant(view.sellAll, "primary", true)
    view.sellAll:SetPoint("RIGHT", -9.7, 0)
    saleHover(view.sellAll)
    -- Gear the class cannot use: its own button (bound pieces are never on the list above).
    view.sellGear = rowButton(total, "Sell gear I can't use", 28.1, 40, sellGear)
    view.sellGear:SetPoint("RIGHT", view.sellAll, "LEFT", -8.8, 0)
    view.sellTotal:SetPoint("LEFT", 9.7, T.TEXT_LIFT)

    view.buyTitle = sectionTitle(view, "Buy here, sell on the auction house")
    view.buyList = rowPanel(view)
    -- More offers than rows: the mouse wheel over the buy list scrolls it.
    view.buyOffset = 0
    function view.buyWheel(_, delta)
        view.buyOffset = math.max(0, (view.buyOffset or 0) - delta)
        UI.merchant(true)
    end
    view.rows = {}
    for i = 1, MERCHANT_BUY_ROWS do
        view.rows[i] = offerRow(view, i)
    end
    view.buyNote = line(view.buyList, T.text("ForeverFlipGoodsEmpty", 11.4, C.muted))
    view.buyNote:SetPoint("LEFT", 10.6, T.TEXT_LIFT)
    view.buyNote:SetPoint("RIGHT", -10.6, T.TEXT_LIFT)
    view.buyNote:SetText(L("Nothing here sells for more on the auction house."))
    -- The pager at the right of the title: a page of offers back or on.
    view.pager = {}
    for i, name in ipairs({ "chevron-left", "chevron-right" }) do
        view.pager[i] = UI.pagerArrow(view, name, function()
            -- The last page can overlap its predecessor to keep all rows filled.
            -- Go back to the preceding page boundary, even after that short hop.
            local page = view.buyOffset / MERCHANT_BUY_ROWS
            local target = i == 1 and math.ceil(page) - 1 or math.floor(page) + 1
            view.buyOffset = math.max(0, target * MERCHANT_BUY_ROWS)
            UI.merchant(true)
        end)
    end
    view.pages = line(view, T.text("ForeverFlipFootValue", 11.4, C.soft), "RIGHT")
    view.pager[2]:SetPoint("RIGHT", view.buyTitle, "RIGHT", 6, 0)
    view.pages:SetPoint("RIGHT", view.pager[2], "LEFT", -4, T.TEXT_LIFT)
    view.pager[1]:SetPoint("RIGHT", view.pages, "LEFT", -4, -T.TEXT_LIFT)
end

-- The pointer is on a row of goods, its Buy button included.
local function goodsPointed()
    for _, r in ipairs(MW.goods) do
        if r:IsShown() and r:IsMouseOver() == true then
            return true
        end
    end
    return false
end

-- The merchant's own numbers of the goods to list, and how many goods there are. A purchase leaves less
-- money, so filtered goods drop out: with the pointer on a row the list stays as it is, because the next
-- item would move under it and a second click on Buy would buy that one.
local function listGoods()
    local n = F.Compat.merchantCount()
    local only = F.db.settings.merchantBuyable == true
    if only and MW.listed and MW.listedOf == n and goodsPointed() then
        MW.goodsHeld = true
        return MW.listed, n
    end
    local list = {}
    for i = 1, n do
        local g = only and F.Compat.merchantGoods(i)
        if not only or canBuyGoods(g) and F.Compat.merchantAffords(i, g.price) then
            list[#list + 1] = i
        end
    end
    MW.listed, MW.listedOf, MW.goodsHeld = list, n, nil
    return list, n
end

local function refreshGoods()
    local list, all = listGoods()
    local n = #list
    local pages = math.max(1, math.ceil(n / GOODS_PER_PAGE))
    MW.goodsPage = math.max(1, math.min(MW.goodsPage or 1, pages))
    local first = (MW.goodsPage - 1) * GOODS_PER_PAGE
    for i, r in ipairs(MW.goods) do
        local index = list[first + i]
        local g = index and F.Compat.merchantGoods(index)
        local changed = not sameGoods(r, index, g)
        if g then
            r.goods, r.link = index, g.link
            r.goodsStack, r.goodsPrice, r.extended = g.stack, g.price, g.extended
            local id = tonumber(g.link and g.link:match("item:(%d+)"))
            r.icon:SetTexture(g.texture or icon(id or 0))
            if r.icon.SetVertexColor then
                if g.usable then
                    r.icon:SetVertexColor(1, 1, 1)
                else
                    r.icon:SetVertexColor(1, 0.48, 0.48)
                end
            end
            stockText(r, g, false)
            qualityColor(r, g.link)
            r.count:SetText(g.stack > 1 and g.stack or "")
            local qty = clickAmount(g)
            r.buy:SetText(L("Buy") .. ((g.stack == 1 or qty > g.stack) and " " .. qty or ""))
            r.buy.fitWidth()
            r.buy:SetEnabled(canBuyGoods(g))
        else
            r.goods, r.link = nil, nil
            r.goodsStack, r.goodsPrice, r.extended = nil, nil, nil
        end
        displayRow(r, g, changed)
    end
    MW.goodsTable.total, MW.goodsTable.offset = n, first
    MW.goodsFoot.tiles[1]:set(n)
    MW.goodsFoot.update(MW.goodsTable)
    MW.goodsEmpty:SetShown(n == 0 and all > 0)
    local height = stockHeight(MW.goodsList, math.min(GOODS_PER_PAGE, n - first))
    if MW.view == "goods" then
        fitWindow(CLICK_ROW + height)
    end
    placeFoot()
end
MW.refreshGoods = refreshGoods

-- The pointer left the rows: goods that were held for it are filtered again.
function MW.releaseGoods()
    if rawget(MW, "goodsHeld") and MW.frame:IsShown() and merchantOpen() and not goodsPointed() then
        MW.goodsHeld = nil
        refreshGoods()
    end
end

local function refreshBuyback()
    local n = math.min(BUYBACK_ROWS, F.Compat.buybackCount())
    for i, r in ipairs(MW.buyback) do
        local g = i <= n and F.Compat.buybackGoods(i)
        local changed = not sameBuyback(r, g)
        if g then
            r.buyback, r.link = i, g.link
            r.buybackStack, r.buybackPrice = g.stack, g.price
            r.icon:SetTexture(g.link and icon(tonumber(g.link:match("item:(%d+)"))) or g.texture)
            stockText(r, g, true)
            qualityColor(r, g.link)
        else
            r.buyback, r.link = nil, nil
            r.buybackStack, r.buybackPrice = nil, nil
        end
        displayRow(r, g, changed)
    end
    MW.buybackEmpty:SetShown(n == 0)
    local height = stockHeight(MW.buybackList, n)
    if MW.view == "buyback" then
        fitWindow(height)
    end
end

-- The sale list and the offers under it, each as tall as its rows.
local function arrangeView(view, sales, totals, offers)
    local lines = math.max(1, sales) + (totals and sales > 0 and 1 or 0)
    if totals and sales == 0 then
        lines = 1
    end
    local sell = lines * SELL_ROW + 1.7
    view.sellList:SetHeight(sell)
    local top = 35.2 + sell
    view.buyTitle:ClearAllPoints()
    view.buyTitle:SetPoint("LEFT", view, "TOPLEFT", PAD, -top - 13.2)
    view.buyTitle:SetPoint("RIGHT", view, "TOPRIGHT", -PAD, -top - 13.2)
    top = top + 26.5
    view.buyList:SetPoint("TOPLEFT", PAD, -top)
    view.buyList:SetPoint("TOPRIGHT", -PAD, -top)
    local buy = offers > 0 and offers * OFFER_ROW + 1.9 or SELL_ROW + 1.7
    view.buyList:SetHeight(buy)
    if MW.view == "codex" then
        fitWindow(top + buy + OFFER_GAP)
    end
end

function MW.refreshLayout()
    if MW.frame and MW.frame:IsShown() then
        UI.merchant(true)
    end
end

-- What to sell here, or the kept items while they are looked at.
local function refreshSales(view, sale, kept, selling)
    local gear, better = F.Trade.unusableGearList()
    -- One merchant sale at a time: while one goes, the gear button waits for it.
    local function busy(message)
        return selling and L("Selling...") or message
    end
    local list = view.keptMode and kept or sale
    if not view.keptMode and #better > 0 then
        list = {}
        for _, from in ipairs({ sale, better }) do
            for _, v in ipairs(from) do
                list[#list + 1] = v
            end
        end
    end
    -- Present the bags in inventory order without changing sale priority.
    table.sort(list, function(a, b)
        if a.bag ~= b.bag then
            return (a.bag or 0) < (b.bag or 0)
        end
        return (a.slot or 0) < (b.slot or 0)
    end)
    local total = 0
    for _, v in ipairs(sale) do
        total = total + v.price
    end
    view.sellTitle:SetText(UI.theme.caps(L(view.keptMode and "Kept in your bags" or "Sell to this merchant")))
    view.keptToggle:SetText(view.keptMode and L("For sale") or string.format(L("Kept (%d)"), #kept))
    view.keptToggle.fitWidth()
    local shown = math.min(MERCHANT_SELL_ROWS, #list)
    view.sellOffset = math.max(0, math.min(view.sellOffset or 0, #list - shown))
    for i, row in ipairs(view.sellRows) do
        local v = i <= shown and list[i + view.sellOffset]
        local changed = v and (row.bag ~= v.bag or row.slot ~= v.slot or rawget(row, "link") ~= v.link)
        if v then
            row.icon:SetTexture(icon(v.id))
            row.bag, row.slot, row.link = v.bag, v.slot, v.link
            local name = v.link and v.link:gsub("|h%[(.-)%]|h", "|h%1|h") or (v.id and U.itemInfo(v.id)) or v.key
            -- The merchant list uses neutral labels. Keep the original link for hover.
            local label = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            row.key, row.name = v.key, U.linkName(v.link) or label
            row.text:SetText(label)
            local each = v.price / math.max(1, v.count)
            local even = each == math.floor(each)
            local money = v.price > 0 and U.wallet(even and each or math.floor(each + 0.5)) or ""
            row.cost(v.count, v.disenchant and "~" .. U.wallet(v.disenchant) or money)
            row.keep.toDisenchant = v.disenchant and v or nil
            row.keep:SetText(L(view.keptMode and "Return to sale" or v.disenchant and "Disenchant" or "Keep"))
            row.keep.fitWidth()
        end
        displayRow(row, v, changed)
    end
    view.sellThumb:SetShown(#list > shown)
    if #list > shown then
        local track = shown * SELL_ROW - 4
        local long = math.max(16, math.floor(track * shown / #list))
        view.sellThumb:SetHeight(long)
        view.sellThumb:SetPoint("TOPRIGHT", -2, -3 - math.floor((track - long) * view.sellOffset / (#list - shown)))
    end
    view.sellNote:SetText(
        #list > 0 and ""
            or view.keptMode and L("None of the kept items are in your bags. Return them on Selling, My items, Hidden.")
            or #gear > 0 and ""
            or #F.Trade.waitingNames() > 0 and string.format(
                L("Choose AH or vendor on Selling first: %s"),
                table.concat(F.Trade.waitingNames(), ", ")
            )
            or F.Trade.vendorBound and L("Nothing to list. Sell soulbound items by hand.")
            or L("No item in your bags is worth more to a merchant.")
    )
    -- The total stands under the list; with nothing on it the line is there for the gear alone.
    local totals = not view.keptMode and (#sale > 0 or #gear > 0)
    view.sellFoot:SetShown(totals)
    view.sellRule:SetShown(#list > 0)
    -- The number is the bag slots the click sells and empties.
    local function counted(caption)
        return busy(#sale > 0 and L(caption) .. " (" .. #sale .. ")" or L(caption))
    end
    for _, b in ipairs({ view.sellAll, UI.merchantButton }) do
        b.sale = sale
        b:SetText(counted(b == view.sellAll and "Sell all" or "Sell to vendor"))
        b.fitWidth()
        b:SetEnabled(#sale > 0 and not selling)
        if GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(b) then
            UI.common.merchantSaleTip(b)
        end
    end
    view.sellGear:SetText(busy(#gear > 0 and string.format(L("Gear I can't use (%d)"), #gear) or L("No unusable gear")))
    view.sellGear.fitWidth()
    view.sellGear:SetShown(#gear > 0)
    view.sellGear:SetEnabled(#gear > 0 and not selling)
    -- The sum alone where a translation's buttons leave no room for the word before it.
    view.sellTotal:SetPoint("RIGHT", #gear > 0 and view.sellGear or view.sellAll, "LEFT", -8, UI.theme.TEXT_LIFT)
    fitLine(view.sellTotal, L("Total") .. " • " .. U.wallet(total), U.wallet(total))
    return shown, totals
end

-- The title over the offers, and the two lines of a row the shopping list asks for.
function UI.common.offersTitle(offers)
    return offers[1] and offers[1].shop and "Buy here" or "Buy here, sell on the auction house"
end
function UI.common.listOffer(o)
    return L("Vendor") .. " " .. U.money(o.unit) .. " • " .. L("Limit") .. " " .. U.money(o.max),
        L("Cost") .. " " .. U.money(math.ceil(o.unit * o.qty))
end

local function named(title, names, gap)
    if #names == 0 then
        return nil
    end
    local more = #names > 6 and ", …" or ""
    return L(title) .. gap .. table.concat(names, ", ", 1, math.min(6, #names)) .. more
end

-- The items a merchant is not offered until the player chooses a way to sell them (Trade.waitingNames).
function UI.common.waitNote(gap)
    return named("Press Choose AH or Choose vendor on Selling, For sale, for:", F.Trade.waitingNames(), gap)
end

-- What the lists left in the bags and why, as one text, and how many items; nil with nothing left.
function UI.common.heldNote(gap)
    local names = F.Trade.heldNames()
    local held = named("Left in your bags for a quest or an equipment set:", names, gap)
    local wait = UI.common.waitNote(gap)
    return held and wait and held .. gap .. wait or held or wait, #names + #F.Trade.waitingNames()
end

local function refreshOffers(view, offers)
    view.buyTitle:SetText(UI.theme.caps(L(UI.common.offersTitle(offers))))
    view.buyOffset = math.max(0, math.min(view.buyOffset or 0, #offers - MERCHANT_BUY_ROWS))
    for i, row in ipairs(view.rows) do
        local o = offers[view.buyOffset + i]
        local changed = o and (row.index ~= o.index or rawget(row, "link") ~= o.link)
        if o then
            local id = tonumber(o.link and o.link:match("item:(%d+)"))
            row.icon:SetTexture(icon(id or 0))
            row.text:SetText(U.linkTitle(o.link) or o.name or "?")
            if o.shop then
                local prices, cost = UI.common.listOffer(o)
                fitLine(row.prices, prices, U.money(o.unit))
                row.gain:SetText(L("Shopping list"))
                row.cost:SetText(cost)
            else
                local unit, exit = U.noteMoney(o.unit), U.noteMoney(o.exit)
                fitLine(
                    row.prices,
                    L("Vendor") .. " " .. unit .. " • " .. L("AH") .. " " .. exit,
                    unit .. " " .. UI.C.dim .. "->|r " .. exit
                )
                row.gain:SetText("+" .. U.money(math.floor(o.each)) .. " " .. L("each"))
                row.cost:SetText(
                    UI.perDay(o.perDay, true)
                        .. "/"
                        .. L("day")
                        .. " • "
                        .. L("Cost")
                        .. " "
                        .. U.noteMoney(math.ceil(o.unit * o.qty))
                )
            end
            row.buy.offer = o
            row.index, row.link = o.index, o.link
            row.buy:SetText(L("Buy") .. " " .. o.qty)
            row.buy.fitWidth()
        end
        displayRow(row, o, changed)
    end
    view.buyNote:SetShown(#offers == 0)
    local many = #offers > MERCHANT_BUY_ROWS
    view.pager[1]:SetEnabled(view.buyOffset > 0)
    view.pager[2]:SetEnabled(view.buyOffset + MERCHANT_BUY_ROWS < #offers)
    for _, b in ipairs(view.pager) do
        b:SetShown(many)
        b.paint(false)
    end
    view.pages:SetShown(many)
    view.pages:SetText(
        view.buyOffset + 1 .. "–" .. math.min(#offers, view.buyOffset + MERCHANT_BUY_ROWS) .. " / " .. #offers
    )
    return math.min(MERCHANT_BUY_ROWS, #offers)
end

-- What a purchase changes at once: the money, the goods left and how many the player has.
function UI.merchantGoods()
    if MW.opened and not MW.native and MW.frame:IsShown() then
        MW.updateMoney()
        refreshGoods()
    end
end

-- `again`: only the bags or the money moved since the last call (Trade.vendorSellList).
function UI.merchant(open, again)
    if not MerchantFrame then
        return
    end
    if not UI.merchantTab then
        createMerchantTab()
    end
    if not open then
        -- The merchant closed: our window and the way back go, the game's frame is as it was.
        MW.switching = true
        MW.frame:Hide()
        MW.switching = nil
        MW.back:Hide()
        MW.native = nil
        hideNative(false)
        MW.opened = nil
        return
    end
    if MW.native then
        return
    end
    -- Settings > Interface > Forever Flip merchant window off: each visit opens on the game's own
    -- window, with the Forever Flip button beside it for our window (a player asked to turn ours off).
    if not MW.opened and F.db and F.db.settings.merchantWindow == false then
        MW.opened, MW.native = true, true
        MW.switching = true
        MW.frame:Hide()
        MW.switching = nil
        hideNative(false)
        MW.back:Show()
        return
    end
    -- Each visit opens on our window, on the goods.
    if not MW.opened then
        MW.opened = true
        MW.goodsPage, MW.listed = 1, nil
        UI.merchantView.buyOffset, UI.merchantView.sellOffset = 0, 0
        hideNative(true)
        MW.view = "goods"
        UI.common.showWindow(MW.frame)
        if MW.frame.Raise then
            MW.frame:Raise()
        end
        for k, page in pairs(MW.pages) do
            page:SetShown(k == "goods")
            MW.tabs[k].choose(k == "goods")
        end
    end
    MW.name:SetText(F.Compat.npcName() or L("Merchant"))
    MW.updateMoney()
    MW.always:SetChecked(F.db.settings.merchantWindow ~= false)
    MW.buyable:SetChecked(F.db.settings.merchantBuyable == true)
    local cost = F.Compat.repairCost()
    if cost then
        MW.repairCost = cost
        repairCaption()
        MW.repair:SetEnabled(cost > 0 and (not GetMoney or GetMoney() >= cost))
    end
    refreshGoods()
    refreshBuyback()
    local view = UI.merchantView
    local selling = F.Trade.sellingToVendor and F.Trade.sellingToVendor()
    local sale = {}
    local bags = F.AH.merchantItems()
    for i, stack in ipairs(F.Trade.vendorSellList(bags, again)) do
        sale[i] = stack
    end
    local kept = F.Trade.keptInBags(bags)
    local junk = F.Trade.junkList(bags)
    MW.junk.sale = junk
    MW.junk:SetText(L("Sell junk") .. (#junk > 0 and " (" .. #junk .. ")" or ""))
    MW.junk.fitWidth()
    MW.junk:SetEnabled(#junk > 0 and not selling)
    if GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(MW.junk) then
        UI.common.merchantSaleTip(MW.junk)
    end
    local sales, totals = refreshSales(view, sale, kept, selling)
    arrangeView(view, sales, totals, refreshOffers(view, F.Merchant.offers()))
    -- Items a merchant does not buy, though the item data prices them: said on the page, since
    -- they drop out of the list without a word otherwise. Counted by the list's own bag read
    -- (T.vendorRefusedCount), so the merchant page scans the bags once.
    local refused, names = F.Trade.vendorRefusedCount or 0, F.Trade.vendorRefusedNames or {}
    MW.refusedNote = nil
    if refused > 0 then
        MW.refusedNote = string.format(L("No merchant buys %d of your items, so they stay in your bags."), refused)
        if #names > 0 then
            local more = #names > 6 and ", …" or ""
            MW.refusedNote = MW.refusedNote .. "\n" .. table.concat(names, ", ", 1, math.min(6, #names)) .. more
        end
    end
    local note, held = UI.common.heldNote("\n")
    if note then
        MW.refusedNote = (MW.refusedNote and MW.refusedNote .. "\n\n" or "") .. note
    end
    local left = held > 0 and L("%d stay in your bags") or L("%d not sellable")
    view.refused:SetText(refused + held > 0 and not view.keptMode and string.format(left, refused + held) or "")
    if MW.view == "codex" then
        MW.note = L("Profit per unit after the auction cut.")
        footLine(MW.note)
    else
        MW.note = L("Each price is for one item. A bundle has one price for all of it.")
            .. (MW.refusedNote and "\n\n" .. MW.refusedNote or "")
        footLine(L("Prices per unit"))
    end
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.fitLine = fitLine
