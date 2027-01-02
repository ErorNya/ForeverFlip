-- A small WoW client with a simulated WoW Forever auction house.
FOREVERFLIP_SIMULATION = true
now = 1800000000
function time()
    return math.floor(now)
end
-- Seconds since the computer started, as in the game: never the same number as time(). While both
-- gave one number, a due time set on one clock and read on the other passed every test, and the
-- login tasks never ran in the game.
uptimeFrom = 1700000000
-- The corner of the screen: a test that hovers sets its own.
function GetCursorPosition()
    return 0, 0
end
mouseDown = false -- the left button, for a test that drags
function IsMouseButtonDown()
    return mouseDown
end
function GetTime()
    return now - uptimeFrom
end
function date(fmt, t)
    return os.date(fmt, t)
end
money = 1000000
function GetMoney()
    return money
end
function GetRealmName()
    return "Realm"
end
function UnitGUID()
    return "Player-1"
end
function UnitName()
    return "Me"
end
function UnitFactionGroup()
    return "Alliance"
end
function GetLocale()
    return "enUS"
end
printed = {}
function print(...)
    printed[#printed + 1] = table.concat({ tostring(select(1, ...)) }, " ")
end
ERR_AUCTION_WON_S = "You won an auction for %s"
ERR_AUCTION_SOLD_S = "A buyer has been found for your auction of %s."
-- ForeverExperiencePreset tells the WoW Forever client (Compat.caps.forever) and its faction houses.
Enum = { AuctionHouseSortOrder = { Price = 0 }, ForeverExperiencePreset = { Classic = 0, Enhanced = 1 } }
SlashCmdList = {}
sounds, flashes, screen = 0, 0, {}
SOUNDKIT = { AUCTION_WINDOW_OPEN = 5274 }
function PlaySound()
    sounds = sounds + 1
end
function FlashClientIcon()
    flashes = flashes + 1
end
UIErrorsFrame = {
    AddMessage = function(_, msg)
        screen[#screen + 1] = msg
    end,
}

-- Widgets
local methods = {}
-- A name the game's widgets do not have is nil here too, so a misspelt method fails in a test and not
-- first in the game. widgetMethods is tests/widget_methods.lua, from the documentation of both clients.
-- Names in lower case are the addon's own fields: many tests still expect a function there.
local function missing(w, k)
    local known = widgetMethods and widgetMethods[rawget(w, "kind")]
    return known and type(k) == "string" and k:find("^%u") and not known:find(" " .. k .. " ", 1, true)
end
local meta = {
    __index = function(w, k)
        if methods[k] then
            return methods[k] -- on every widget: tests look a text up over all of them
        end
        if not missing(w, k) then
            return function() end
        end
    end,
}
widgets = {}
local function widget(kind, parent)
    local w =
        setmetatable({ kind = kind, parent = parent, scripts = {}, shown = true, enabled = true, text = "" }, meta)
    widgets[#widgets + 1] = w
    return w
end
function methods:SetScript(k, fn)
    self.scripts[k] = fn
end
function methods:GetScript(k)
    return self.scripts[k]
end
-- Text widths: without a client font there is no measure (nil, as before). A test that checks
-- whether texts fit sets `measureText = true`: a letter is then CHAR_WIDTH pixels (the small font
-- the tables use is about 6 px a letter, Cyrillic as Latin), colour codes and icons left out.
CHAR_WIDTH = 6
measureText = false
local function textWidth(self)
    if not measureText then
        return nil
    end
    local plain = tostring(rawget(self, "text") or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    plain = plain:gsub("|T.-|t", "  ")
    local _, letters = plain:gsub("[^\128-\191]", "")
    return letters * CHAR_WIDTH
end
methods.GetUnboundedStringWidth = textWidth
methods.GetStringWidth = textWidth
-- The game always answers with a font. Without one here the code that measures and shrinks texts was
-- skipped, and its crash in Classic was only seen in game.
function methods:GetFont()
    local font = rawget(self, "font")
    if font then
        return font[1], font[2], font[3]
    end
    return "Fonts\\FRIZQT__.TTF", 12, ""
end
function methods:SetFont(file, size, flags)
    self.font = { file, size, flags or "" }
    return true
end
function methods:Show()
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then
        self.scripts.OnShow(self)
    end
end
function methods:Hide()
    self.shown = false
end
-- The pointer is over the addon's window unless a test says it is away.
function methods:IsMouseOver()
    return not pointerAway
end
function methods:IsShown()
    return self.shown
end
function methods:GetParent()
    return rawget(self, "parent")
end
function methods:SetParent(parent)
    self.parent = parent
end
-- As in the game: shown by its own flag and every parent's (IsShown is the frame's own flag only).
-- A parent that is not a widget of this file counts as shown.
function methods:IsVisible()
    local f = self
    while type(f) == "table" do
        if rawget(f, "shown") == false then
            return false
        end
        f = rawget(f, "parent")
    end
    return true
end
function methods:SetShown(on)
    if on then
        self:Show()
    else
        self:Hide()
    end
end
-- Setting an edit box's text runs its OnTextChanged (userInput false). The game does so on the next
-- frame, once SetText and the code around it are long done (its own MoneyInputFrame counts on that);
-- here it runs at once, unless a test sets `deferText` and calls nextFrame().
local lateText = {}
function methods:SetText(v)
    self.text = tostring(v or "")
    if self.kind == "EditBox" and self.scripts.OnTextChanged then
        if deferText then
            lateText[#lateText + 1] = self
        else
            self.scripts.OnTextChanged(self, false)
        end
    end
end
function nextFrame()
    local boxes, seen = lateText, {}
    lateText = {}
    for _, box in ipairs(boxes) do
        if not seen[box] then
            seen[box] = true
            box.scripts.OnTextChanged(box, false)
        end
    end
end
-- The game gives nil for an empty font string, though its documentation promises a text. Here only when a
-- test sets `emptyIsNil`, because many tests compare such a text with "".
function methods:GetText()
    if emptyIsNil and self.kind == "FontString" and self.text == "" then
        return nil
    end
    return self.text
end
function methods:SetEnabled(v)
    self.enabled = not not v
end
function methods:Enable()
    self.enabled = true
end
function methods:Disable()
    self.enabled = false
end
function methods:IsEnabled()
    return self.enabled
end
-- Anchors, as far as the game refuses them: a region anchored to one that depends on it raises
-- "Cannot anchor to a region dependent on it". The Buy materials window shipped with such a
-- circle and stayed blank in the game while every test passed.
local function dependsOn(region, target, seen)
    if region == target then
        return true
    end
    seen = seen or {}
    if type(region) ~= "table" or seen[region] then
        return false
    end
    seen[region] = true
    for _, rel in ipairs(rawget(region, "anchors") or {}) do
        if dependsOn(rel, target, seen) then
            return true
        end
    end
    return false
end
local function anchor(self, rel)
    if type(rel) ~= "table" or rawget(rel, "scripts") == nil then
        return
    end
    if dependsOn(rel, self) then
        error("Action[SetPoint] failed because[Cannot anchor to a region dependent on it]", 3)
    end
    local list = rawget(self, "anchors") or {}
    list[#list + 1] = rel
    rawset(self, "anchors", list)
end
function methods:SetPoint(_, rel)
    anchor(self, rel)
end
function methods:SetAllPoints(rel)
    anchor(self, rel)
end
function methods:ClearAllPoints()
    rawset(self, "anchors", nil)
end
function methods:SetAlpha(alpha)
    self.alpha = alpha
end
function methods:GetAlpha()
    return rawget(self, "alpha") or 1
end
function methods:SetChecked(v)
    self.checked = v
end
function methods:GetChecked()
    return self.checked
end
function methods:CreateFontString()
    return widget("FontString", self)
end
function methods:CreateTexture()
    return widget("Texture", self)
end
function methods:CreateLine()
    return widget("Line", self)
end
function methods:SetSize(width, height)
    self.width, self.height = width, height
end
-- A font string's width as set (0: unbounded again, as in the game).
function methods:SetWidth(width)
    self.width = width
end
function methods:GetSize()
    return self.width or 0, self.height or 0
end
function methods:SetAtlas(atlas)
    self.atlas = atlas
end
function methods:GetAtlas()
    return self.atlas
end
function methods:HookScript(e, fn)
    local old = self.scripts[e]
    self.scripts[e] = old and function(...)
        old(...)
        fn(...)
    end or fn
end
function methods:RegisterEvent(e)
    self.events = rawget(self, "events") or {}
    self.events[e] = true
end
function methods:IsEventRegistered(e)
    local events = rawget(self, "events")
    return events ~= nil and events[e] == true
end
function methods:UnregisterEvent(e)
    if rawget(self, "events") then
        self.events[e] = nil
    end
end
-- As in the game, the button must be passed: b.GetFontString() without self is an error there.
function methods:GetFontString()
    assert(type(self) == "table" and rawget(self, "kind"), "Usage: button:GetFontString()")
    self.fontString = rawget(self, "fontString") or widget("FontString", self)
    return self.fontString
end
-- Secure buttons: the attributes the game's secure click reads.
function methods:SetAttribute(name, value)
    self.attributes = rawget(self, "attributes") or {}
    self.attributes[name] = value
end
-- Which mouse presses reach OnClick: none until it is called, as in the game.
function methods:RegisterForClicks(...)
    self.clicks = { ... }
end
function methods:GetAttribute(name)
    local a = rawget(self, "attributes")
    return a and a[name]
end
function methods:Click()
    if deferText then
        nextFrame() -- a click comes on a later frame than the text before it
    end
    if self.enabled and self.scripts.OnClick then
        self.scripts.OnClick(self)
    end
end
function CreateFrame(kind, name, parent, template)
    local w = widget(kind, parent)
    w.template = template
    -- These come with Blizzard_AuctionHouseUI, which the game loads at the first auction house only.
    if
        type(template) == "string"
        and template:find("AuctionHouse", 1, true)
        and AuctionHouseFrame == nil
        and houseLoads
    then
        error("Couldn't find inherited node: " .. template, 2)
    end
    if template == "ColumnDisplayButtonShortTemplate" then
        w.Text = widget("FontString", w)
        w.GetFontString = function(self)
            return self.Text
        end
    end
    if name then
        _G[name] = w
    end
    return w
end
UIParent = CreateFrame("Frame")
-- The game's own registry of interface events: a callback gets its owner, then what was sent.
EventRegistry = { callbacks = {} }
function EventRegistry:RegisterCallback(event, func, owner)
    self.callbacks[event] = self.callbacks[event] or {}
    self.callbacks[event][owner] = func
end
function EventRegistry:TriggerEvent(event, ...)
    for owner, func in pairs(self.callbacks[event] or {}) do
        func(owner, ...)
    end
end
AuctionHouseFrame = CreateFrame("Frame")
AuctionHouseFrame.Tabs = { CreateFrame("Button") }
AuctionHouseFrame.SetTitle = function() end -- from PortraitFrameTemplate
MerchantFrame = CreateFrame("Frame")
function hooksecurefunc() end
-- enableHooks() makes hooksecurefunc a real post-hook (after the hooked function, same arguments).
-- Tests that need it call it, then install the hooks again (e.g. AH.hookBrowse).
function enableHooks()
    hooksecurefunc = function(t, name, fn)
        if type(t) == "string" then
            t, name, fn = _G, t, name
        end
        local orig = t[name]
        t[name] = function(...)
            local a, b, c = orig(...)
            fn(...)
            return a, b, c
        end
    end
end
GameTooltip = CreateFrame("GameTooltip")

-- Items
items = {} -- id -> { name, vendor, commodity, equipment, cached }
function addItem(id, name, vendor, kind)
    items[id] = {
        name = name,
        vendor = vendor or 0,
        commodity = kind == "commodity",
        equipment = kind == "gear",
        cached = true,
    }
end
function link(id, name)
    return "|cff1eff00|Hitem:"
        .. id
        .. "::::::::22:1484::1:1:12743:1:28:7000:::::|h["
        .. (name or items[id].name)
        .. "]|h|r"
end
local function GetItemInfo(id)
    local it = items[id]
    if not it or not it.cached then
        return nil
    end
    return it.name, link(id), 2, 20, 20, "", "", it.commodity and 200 or 1, "", 134400, it.vendor
end
requestedItems = {}
C_Item = {
    IsItemDataCachedByID = function(id)
        return items[id] and items[id].cached or false
    end,
    RequestLoadItemDataByID = function(id)
        requestedItems[#requestedItems + 1] = id
    end,
    GetItemIconByID = function()
        return 134400
    end,
    GetItemInfo = function(id)
        return GetItemInfo(id)
    end,
}

-- Auction house
-- auctions: { id, item, count, buyout, owner, name (full name for gear), incomplete }
auctions = {}
local nextAuction = 1
function addAuction(item, unit, count, owner, name)
    local a = {
        id = nextAuction,
        item = item,
        count = count or 1,
        buyout = unit * (count or 1),
        owner = owner or "Seller",
        name = name or items[item].name,
    }
    nextAuction = nextAuction + 1
    auctions[#auctions + 1] = a
    return a
end
calls = {}
local function call(name, ...)
    calls[#calls + 1] = { name, ... }
end
function lastCall(name)
    for i = #calls, 1, -1 do
        if calls[i][1] == name then
            return calls[i]
        end
    end
end
local replicated = {}
function replicateAnswer()
    replicated = {}
    for i, a in ipairs(auctions) do
        replicated[i - 1] = a
    end
    replicatedCount = #auctions
end
throttleReady = true
C_AuctionHouse = {
    -- WoW Forever takes copper commodity prices; Retail answers false.
    SupportsCopperValues = function()
        return true
    end,
    IsThrottledMessageSystemReady = function()
        return throttleReady
    end,
    GetItemKeyInfo = function(key)
        local it = items[key.itemID]
        if not it or not it.cached then
            return nil
        end
        return { itemID = key.itemID, itemName = it.name, isCommodity = it.commodity, isEquipment = it.equipment }
    end,
    ReplicateItems = function()
        call("ReplicateItems")
        if replicateIgnored or replicateDeferred then
            return
        end
        replicateAnswer()
        if replicateEventInside then
            fire("REPLICATE_ITEM_LIST_UPDATE")
        end
    end,
    GetNumReplicateItems = function()
        return replicatedCount or 0
    end,
    GetReplicateItemInfo = function(i)
        local a = replicated[i]
        if not a then
            return nil
        end
        local cached = items[a.item].cached
        return a.name,
            1,
            a.count,
            2,
            true,
            20,
            "",
            a.minBid or 0,
            a.increment or 0,
            a.buyout,
            a.bid or 0,
            nil,
            nil,
            a.owner,
            a.owner,
            0,
            a.item,
            cached
    end,
    GetReplicateItemLink = function(i)
        local a = replicated[i]
        return a and link(a.item, a.name)
    end,
    SendSearchQuery = function(key)
        call("SendSearchQuery", key.itemID)
    end,
    SendSellSearchQuery = function(key)
        call("SendSellSearchQuery", key.itemID)
    end,
    HasFullCommoditySearchResults = function()
        return true
    end,
    HasFullItemSearchResults = function()
        return true
    end,
    GetNumCommoditySearchResults = function(id)
        return #commodityRows(id)
    end,
    GetCommoditySearchResultInfo = function(id, i)
        return commodityRows(id)[i]
    end,
    GetNumItemSearchResults = function(key)
        return #itemRows(key.itemID)
    end,
    GetItemSearchResultInfo = function(key, i)
        return itemRows(key.itemID)[i]
    end,
    StartCommoditiesPurchase = function(id, qty)
        call("StartCommoditiesPurchase", id, qty)
    end,
    ConfirmCommoditiesPurchase = function(id, qty)
        call("ConfirmCommoditiesPurchase", id, qty)
    end,
    CancelCommoditiesPurchase = function()
        call("CancelCommoditiesPurchase")
    end,
    PlaceBid = function(id, price)
        call("PlaceBid", id, price)
    end,
    QueryBids = function()
        call("QueryBids")
    end,
    GetNumBids = function()
        return #myBids
    end,
    GetBidInfo = function(i)
        return myBids[i]
    end,
    PostItem = function(loc, duration, qty, bid, buyout)
        call("PostItem", loc, duration, qty, bid, buyout)
        return postNeedsConfirm
    end,
    ConfirmPostItem = function(loc, duration, qty, bid, buyout)
        call("ConfirmPostItem", loc, duration, qty, bid, buyout)
    end,
    PostCommodity = function(loc, duration, qty, price)
        call("PostCommodity", loc, duration, qty, price)
        return postNeedsConfirm
    end,
    CalculateItemDeposit = function()
        return 100
    end,
    CalculateCommodityDeposit = function()
        return 100
    end,
    CancelAuction = function(id)
        call("CancelAuction", id)
    end,
    GetCancelCost = function()
        return 0
    end,
    QueryOwnedAuctions = function()
        call("QueryOwnedAuctions")
    end,
    GetNumOwnedAuctions = function()
        return #owned
    end,
    GetOwnedAuctionInfo = function(i)
        return owned[i]
    end,
}
owned = {}
myBids = {} -- the game's Bids list: { auctionID, itemKey, itemLink, minBid, bidAmount, buyoutAmount, timeLeft, bidder }

-- Commodity tiers: one row per price, own units counted apart.
function commodityRows(id)
    local tiers, out = {}, {}
    for _, a in ipairs(auctions) do
        if a.item == id then
            local unit = a.buyout / a.count
            local t = tiers[unit]
            if not t then
                t = {
                    itemID = id,
                    unitPrice = unit,
                    quantity = 0,
                    numOwnerItems = 0,
                    auctionID = a.id,
                    owners = { a.owner },
                }
                tiers[unit] = t
                out[#out + 1] = t
            end
            t.quantity = t.quantity + a.count
            if a.owner == "Me" then
                t.numOwnerItems = t.numOwnerItems + a.count
            end
        end
    end
    table.sort(out, function(x, y)
        return x.unitPrice < y.unitPrice
    end)
    return out
end

-- Item rows: a bucket of identical auctions (same name and price), price per item.
function itemRows(id)
    local buckets, out = {}, {}
    for _, a in ipairs(auctions) do
        if a.item == id then
            local k = a.name .. "|" .. a.buyout .. "|" .. a.owner .. "|" .. tostring(a.minBid)
            local b = buckets[k]
            if not b then
                b = {
                    itemKey = { itemID = id, itemLevel = 18, itemSuffix = 14320 },
                    itemLink = link(id, a.name),
                    quantity = 0,
                    buyoutAmount = a.buyout,
                    auctionID = a.id,
                    containsOwnerItem = a.owner == "Me",
                    minBid = a.minBid,
                    owners = { a.owner },
                }
                buckets[k] = b
                out[#out + 1] = b
            end
            b.quantity = b.quantity + 1
        end
    end
    table.sort(out, function(x, y)
        return x.buyoutAmount < y.buyoutAmount
    end)
    return out
end

-- Bags
bags = {} -- [bag] = { [slot] = { itemID, count, link } }
function putBag(bag, slot, id, count, name)
    bags[bag] = bags[bag] or {}
    bags[bag][slot] = { itemID = id, stackCount = count or 1, hyperlink = link(id, name) }
end
soldToVendor = {}
-- Item IDs a merchant does not buy: UseContainerItem leaves them in their slot, as the client does
-- for an item its merchant refuses (the poison).
merchantWontBuy = {}
C_Container = {
    GetContainerNumSlots = function(bag)
        return bags[bag] and 16 or 0
    end,
    GetContainerItemInfo = function(bag, slot)
        return bags[bag] and bags[bag][slot]
    end,
    UseContainerItem = function(bag, slot)
        local item = bags[bag] and bags[bag][slot]
        if item and merchantWontBuy[item.itemID] then
            return
        end
        soldToVendor[#soldToVendor + 1] = item
        bags[bag][slot] = nil
    end,
}
ItemLocation = {
    CreateFromBagAndSlot = function(_, bag, slot)
        return { bag = bag, slot = slot }
    end,
}

function fire(event, ...)
    ForeverFlip.Engine.handle(event, ...)
end
-- Runs the addon for `seconds` of game time, one update per 0.05 s.
function run(seconds)
    for _ = 1, math.floor((seconds or 1) / 0.05) do
        now = now + 0.05
        ForeverFlip.Engine.update(0.05)
    end
end
-- Full scan through the fake auction house until it is processed.
function fullScan()
    local ok, why = ForeverFlip.Scan.start()
    -- The player waits for on-the-wire work before a full scan. A clock jump in a simulated
    -- session does not deliver its pending responses or run the addon's timeout by itself.
    local hold, tries = ForeverFlip.Deals.holdUntil, 0
    while not ok and why == "busy" do
        ForeverFlip.Deals.holdUntil = now + 1
        if ForeverFlip.Deals.search then
            answer()
        end
        if browsePendingNow and browsePendingNow() then
            browseAnswer()
        end
        run(0.05)
        tries = tries + 1
        assert(tries < 1000, "connection never freed for full scan")
        ok, why = ForeverFlip.Scan.start()
    end
    ForeverFlip.Deals.holdUntil = hold
    assert(ok, why)
    fire("REPLICATE_ITEM_LIST_UPDATE")
    local n = 0
    while ForeverFlip.Scan.busy() do
        run(0.05)
        n = n + 1
        assert(n < 100000, "scan never ends")
    end
end
-- Answers the pending exact search.
function answer()
    local s = ForeverFlip.Deals.search
    assert(s, "no search in flight")
    if s.item.kind == "commodity" then
        fire("COMMODITY_SEARCH_RESULTS_UPDATED", s.item.id)
    elseif s.phase then
        -- Gear: the browse for its versions (page by page), then one search per version.
        local guard = 0
        while ForeverFlip.Deals.search == s and s.phase == "browse" do
            browseAnswer()
            guard = guard + 1
            assert(guard < 50, "gear browse never ends")
        end
        while ForeverFlip.Deals.search == s and s.phase == "keys" do
            if s.waitKey then
                return
            end -- no response exists for a version not sent yet
            fire("ITEM_SEARCH_RESULTS_UPDATED", s.keys[s.keyIndex])
            guard = guard + 1
            assert(guard < 50, "gear versions never end")
        end
    else
        fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = s.item.id })
    end
end

-- Mailbox
MailFrame = CreateFrame("Frame")
InboxFrame = CreateFrame("Frame", nil, MailFrame)
AUCTION_WON_MAIL_SUBJECT = "Auction won: %s"
AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
inbox = {} -- { sender, subject, money, cod, items, invoice }
freeBagSlots = 20
function GetInboxNumItems()
    return #inbox
end
function GetInboxHeaderInfo(i)
    local m = inbox[i]
    return nil, nil, m.sender, m.subject, m.money or 0, m.cod or 0, m.days, (m.items or 0) > 0 and m.items or nil
end
-- invoice: a type string, or { kind, item, bid, deposit, cut, count } for a full invoice.
-- m.attach = { { itemID, count }, ... }: the items of a mail by attachment slot.
function GetInboxItem(i, slot)
    local a = inbox[i] and inbox[i].attach and inbox[i].attach[slot]
    if a then
        return "item", a[1], 134400, a[2]
    end
end
function GetInboxInvoiceInfo(i)
    local inv = inbox[i] and inbox[i].invoice
    if type(inv) == "table" then
        -- the game's order: ..., money delay, eta hour, eta minute, count
        return inv.kind,
            inv.item,
            inv.player or "Buyer",
            inv.bid,
            inv.buyout or inv.bid,
            inv.deposit or 0,
            inv.cut or 0,
            0,
            0,
            0,
            inv.count or 1
    end
    return inv
end
AUCTION_REMOVED_MAIL_SUBJECT = "Auction cancelled: %s"
mailTaken = {}
local function dropEmpty(i)
    local m = inbox[i]
    if (m.money or 0) == 0 and (m.items or 0) == 0 then
        table.remove(inbox, i)
        if fire and mailEvents then
            fire("MAIL_INBOX_UPDATE")
        end
    end
end
function TakeInboxMoney(i)
    mailTaken[#mailTaken + 1] = { "money", inbox[i].subject, inbox[i].money }
    inbox[i].money = 0
    dropEmpty(i)
end
function AutoLootMailItem(i)
    mailTaken[#mailTaken + 1] = { "item", inbox[i].subject }
    inbox[i].items = 0
    freeBagSlots = freeBagSlots - 1
    dropEmpty(i)
end
C_Container.GetContainerNumFreeSlots = function(bag)
    return bag == 0 and freeBagSlots or 0
end

-- The bound lines of an item tooltip (GlobalStrings).
ITEM_SOULBOUND = "Soulbound"
ITEM_ACCOUNTBOUND = "Warbound"
ITEM_BNETACCOUNTBOUND = "Warbound"

-- Tooltips
Enum.TooltipDataType = { Item = 0 }
tooltipCalls = {}
TooltipDataProcessor = {
    AddTooltipPostCall = function(_, fn)
        tooltipCalls[#tooltipCalls + 1] = fn
    end,
}
tooltipLines = {}
function GameTooltip:AddLine(text)
    tooltipLines[#tooltipLines + 1] = text
end
function GameTooltip:AddDoubleLine(left, right)
    tooltipLines[#tooltipLines + 1] = left .. " = " .. right
end
function GameTooltip:GetItem()
    return self.itemName, self.itemLink
end

-- Merchant
merchantItems = {} -- { id, price, quantity, available, extended, late = no link yet, blank = nothing known yet }
merchantBought = {}
-- Units of merchant purchases that reached the bags, by item; merchantRefuses: the merchant takes
-- no call (no room, sold out).
merchantReceived, merchantRefuses = {}, false
function GetMerchantNumItems()
    return #merchantItems
end
C_MerchantFrame = {
    GetItemInfo = function(i)
        local m = merchantItems[i]
        return m
            and not m.blank
            and {
                name = items[m.id].name,
                price = m.price,
                stackCount = m.quantity or 1,
                numAvailable = m.available or -1,
                isPurchasable = true,
                hasExtendedCost = m.extended or false,
            }
    end,
}
function GetMerchantItemLink(i)
    return not merchantItems[i].late and link(merchantItems[i].id) or nil
end
function GetMerchantItemID(i)
    return merchantItems[i] and merchantItems[i].id
end
LE_LOOT_FILTER_ALL, LE_LOOT_FILTER_CLASS, LE_LOOT_FILTER_BOE = 1, 2, 7
merchantFilter = LE_LOOT_FILTER_CLASS
function GetMerchantFilter()
    return merchantFilter
end
function BuyMerchantItem(i, qty)
    merchantBought[#merchantBought + 1] = { i, qty }
    local m = merchantItems[i]
    if m and not merchantRefuses then
        merchantReceived[m.id] = (merchantReceived[m.id] or 0) + qty
    end
end
function GetItemCount(id)
    local n = merchantReceived[id] or 0
    for _, bag in pairs(bags) do
        for _, v in pairs(bag) do
            if v.itemID == id then
                n = n + (v.stackCount or 1)
            end
        end
    end
    return n
end

-- Browse and key queries (fast sniper)
-- enableBrowse(pageSize) installs the browse API. Queries are answered by browseAnswer(), one page
-- per call, like the server: the lowest price and total quantity of each item, cheapest first.
browseShown = {}
local browseRows, browseFull, browsePending, browseQuery = {}, true, false, nil
local function browseAll(ids, search)
    local byItem, out = {}, {}
    search = search and string.lower(search) or ""
    for _, a in ipairs(auctions) do
        local named = search == "" or string.lower(a.name or items[a.item].name):find(search, 1, true)
        if (not ids or ids[a.item]) and named then
            local unit = a.buyout / a.count
            local r = byItem[a.item]
            if not r then
                r = { itemKey = { itemID = a.item, itemLevel = 0, itemSuffix = 0 }, minPrice = unit, totalQuantity = 0 }
                byItem[a.item] = r
                out[#out + 1] = r
            end
            r.minPrice = math.min(r.minPrice, unit)
            r.totalQuantity = r.totalQuantity + a.count
            -- The player's own lots count in the lowest price and quantity too; the row tells the item has one.
            r.containsOwnerItem = r.containsOwnerItem or a.owner == "Me"
        end
    end
    table.sort(out, function(x, y)
        return x.minPrice < y.minPrice
    end)
    return out
end
function enableBrowse(pageSize)
    pageSize = pageSize or 1000
    C_AuctionHouse.SendBrowseQuery = function(query)
        call("SendBrowseQuery", query)
        browseQuery, browseShown, browsePending = browseAll(nil, query and query.searchString), {}, true
    end
    C_AuctionHouse.SearchForItemKeys = function(keys)
        local ids = {}
        for _, k in ipairs(keys) do
            ids[k.itemID] = true
        end
        call("SearchForItemKeys", #keys)
        browseQuery, browseShown, browsePending = browseAll(ids), {}, true
    end
    C_AuctionHouse.RequestMoreBrowseResults = function()
        call("RequestMoreBrowseResults")
        browsePending = true
    end
    C_AuctionHouse.GetBrowseResults = function()
        return browseShown
    end
    C_AuctionHouse.HasFullBrowseResults = function()
        return #browseShown >= #(browseQuery or {})
    end
    function browseAnswer()
        assert(browsePending, "no browse request pending")
        browsePending = false
        local first = #browseShown == 0
        local added = {}
        for _ = 1, pageSize do
            local r = browseQuery[#browseShown + 1]
            if not r then
                break
            end
            browseShown[#browseShown + 1] = r
            added[#added + 1] = r
        end
        -- As the client: ADDED carries the rows it added (addedBrowseResults), UPDATED nothing.
        if first then
            fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
        else
            fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", added)
        end
    end
    function browsePendingNow()
        return browsePending
    end
end

-- Time left of full-scan rows (lot-by-lot sales tracking): auction.timeLeft 1..4, default 4.
function enableTimeLeft()
    C_AuctionHouse.GetReplicateItemTimeLeft = function(i)
        local a = replicated[i]
        return a and (a.timeLeft or 4)
    end
end

-- The open world: maps, riding, veins and enemies (Farm). enableWorld() puts the player in Elwynn Forest.
-- world.maps[id] = { name, kind (3 a zone, 5 a cave), parent, wide, high, c, n, w (its north-west corner in yards of
-- its continent), low, top }. world.points[map] = flight points.
function enableWorld()
    world = {
        map = 1429,
        x = 0.5,
        y = 0.5,
        facing = 0,
        speed = 0,
        maps = {
            [947] = { name = "Azeroth", kind = 1 },
            [1415] = {
                name = "Eastern Kingdoms",
                kind = 2,
                parent = 947,
                wide = 40000,
                high = 26667,
                c = 0,
                n = 10000,
                w = 20000,
                on947 = { 0.55, 0.95, 0.1, 0.9 },
            },
            [1429] = {
                name = "Elwynn Forest",
                kind = 3,
                parent = 1415,
                wide = 3470,
                high = 2314,
                c = 0,
                n = -7939,
                w = 1535,
            },
            [1436] = {
                name = "Westfall",
                kind = 3,
                parent = 1415,
                wide = 3500,
                high = 2333,
                c = 0,
                n = -9400,
                w = 3016,
            },
            [1453] = {
                name = "Stormwind City",
                kind = 3,
                parent = 1415,
                wide = 1737,
                high = 1159,
                c = 0,
                n = -7995,
                w = 1722,
            },
            [1440] = {
                name = "Ashenvale",
                kind = 3,
                parent = 1415,
                wide = 5767,
                high = 3844,
                c = 1,
                n = 4672,
                w = 1700,
            },
            [1500] = {
                name = "Fargodeep Mine",
                kind = 5,
                parent = 1429,
                wide = 200,
                high = 133,
                c = 0,
                n = -9800,
                w = 200,
            },
        },
        points = {},
        loot = {},
        tracking = {},
    }
    CreateVector2D = function(x, y)
        return { x = x, y = y }
    end
    local function map(id)
        return world.maps[id]
    end
    C_Map = C_Map or {}
    C_Map.GetBestMapForUnit = function()
        return world.map
    end
    C_Map.GetPlayerMapPosition = function(id)
        local here, there = map(world.map), map(id)
        if not here or not here.wide or not there or not there.wide or here.c ~= there.c then
            return nil
        end
        local n, w = here.n - world.y * here.high, here.w - world.x * here.wide
        local x, y = (there.w - w) / there.wide, (there.n - n) / there.high
        return x >= 0 and x <= 1 and y >= 0 and y <= 1 and { x = x, y = y } or nil
    end
    C_Map.GetMapInfo = function(id)
        local m = map(id)
        return m and { mapID = id, name = m.name, mapType = m.kind, parentMapID = m.parent or 0 }
    end
    C_Map.GetMapWorldSize = function(id)
        local m = map(id)
        return m and m.wide or 0, m and m.high or 0
    end
    -- Where a map lies on another one: by yards of the continent, or as the map says (`on947`).
    C_Map.GetMapRectOnMap = function(id, top)
        local m, over = map(id), map(top)
        local said = m and m["on" .. top]
        if said then
            return said[1], said[2], said[3], said[4]
        elseif m and over and m.wide and over.wide and m.c == over.c then
            local left, high = (over.w - m.w) / over.wide, (over.n - m.n) / over.high
            return left, left + m.wide / over.wide, high, high + m.high / over.high
        end
        return 0, 0, 0, 0
    end
    C_Map.GetMapChildrenInfo = function(id)
        local out = {}
        for kid, m in pairs(world.maps) do
            if m.parent == id then
                out[#out + 1] = C_Map.GetMapInfo(kid)
            end
        end
        table.sort(out, function(a, b)
            return a.mapID < b.mapID
        end)
        return out
    end
    C_Map.GetMapInfoAtPosition = function(id, x, y)
        for _, kid in ipairs(C_Map.GetMapChildrenInfo(id)) do
            local left, right, high, low = C_Map.GetMapRectOnMap(kid.mapID, id)
            if kid.mapType <= 3 and x >= left and x <= right and y >= high and y <= low then
                return kid
            end
        end
        return C_Map.GetMapInfo(id)
    end
    C_Map.GetMapHighlightInfoAtPosition = function(id, x, y)
        local at = C_Map.GetMapInfoAtPosition(id, x, y)
        if at and at.mapID ~= id then
            local left, right, high, low = C_Map.GetMapRectOnMap(at.mapID, id)
            return 77, nil, 1, 1, right - left, low - high, left, high
        end
    end
    C_Map.GetFallbackWorldMapID = function()
        return 947
    end
    C_Map.GetMapArtLayers = function(id)
        return map(id) and { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } }
    end
    C_Map.GetMapArtLayerTextures = function()
        return { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 }
    end
    C_MapExplorationInfo = {
        GetExploredMapTextures = function()
            return {
                { textureWidth = 300, textureHeight = 200, offsetX = 40, offsetY = 60, fileDataIDs = { 21, 22 } },
            }
        end,
    }
    C_Map.GetMapLevels = function(id)
        local m = map(id)
        return m and m.low or 0, m and m.top or 0
    end
    C_Map.GetWorldPosFromMapPos = function(id, at)
        local m = map(id)
        if m and m.wide then
            return m.c, { x = m.n - at.y * m.high, y = m.w - at.x * m.wide }
        end
    end
    waypoints = {}
    C_Map.CanSetUserWaypointOnMap = function()
        return true
    end
    C_Map.SetUserWaypoint = function(point)
        waypoints[#waypoints + 1] = point
    end
    C_Map.OpenWorldMap = function(id)
        world.opened = id
    end
    C_TaxiMap = {
        GetTaxiNodesForMap = function(id)
            return world.points[id] or {}
        end,
    }
    C_Minimap = {
        GetViewRadius = function()
            return world.radius or 200
        end,
        GetNumTrackingTypes = function()
            return #world.tracking
        end,
        GetTrackingInfo = function(i)
            return world.tracking[i]
        end,
        SetTracking = function(i, on)
            world.tracking[i].active = on
        end,
    }
    C_FriendList = {
        SetWhoToUi = function() end,
        SendWho = function(text)
            world.who = text
        end,
        GetNumWhoResults = function()
            return world.count or 0, world.count or 0
        end,
    }
    GetPlayerFacing = function()
        return world.facing
    end
    GetUnitSpeed = function()
        return world.speed, 7
    end
    UnitOnTaxi = function()
        return world.taxi == true
    end
    UnitIsAFK = function()
        return world.afk == true
    end
    UnitLevel = function()
        return world.level or 60
    end
    IsInInstance = function()
        return world.dungeon ~= nil, world.dungeon and "party" or "none"
    end
    GetInstanceInfo = function()
        return world.dungeon
    end
    IsFishingLoot = function()
        return world.fishing == true
    end
    GetNumLootItems = function()
        return #world.loot
    end
    GetLootSlotLink = function(i)
        return world.loot[i].id and link(world.loot[i].id)
    end
    GetLootSourceInfo = function(i)
        return world.loot[i].from, world.loot[i].count
    end
    ForeverFlip.FarmTrip.reset()
    ForeverFlip.FarmPlan.reset()
    fire("PLAYER_ENTERING_WORLD", false, true)
    fire("BAG_UPDATE", 0)
    fire("BAG_UPDATE_DELAYED")
end
-- Opens a loot window with { { id, count }, ... } from an object ("GameObject"), an enemy ("Creature") or a thing in
-- the bags ("Item") of that number, and takes it all into the bags.
local spawned = 0
function loot(kind, number, list)
    spawned = spawned + 1
    local guid = kind and string.format("%s-0-3110-0-47-%d-%010X", kind, number, spawned)
    if kind == "Item" then
        guid = "Item-3110-0-4000000000000001"
    end
    world.loot = {}
    for i, e in ipairs(list) do
        world.loot[i] = { id = e[1], count = e[2] or 1, from = guid }
    end
    fire("LOOT_READY", true)
    fire("LOOT_OPENED", true)
    for _, e in ipairs(list) do
        gain(e[1], e[2])
    end
    fire("BAG_UPDATE_DELAYED")
    world.loot = {}
end
-- Things come into the bags: onto their own stack, or into a free slot of the first bag.
function gain(id, count)
    bags[0] = bags[0] or {}
    local free
    for slot = 1, 16 do
        local item = bags[0][slot]
        if item and item.itemID == id then
            item.stackCount = item.stackCount + (count or 1)
            free = nil
            fire("BAG_UPDATE", 0)
            return
        elseif not item then
            free = free or slot
        end
    end
    putBag(0, free, id, count)
    fire("BAG_UPDATE", 0)
end
-- Moves the player to a spot of a map (0 to 1) at `speed` yards a second, a tenth of a second at a time.
function ride(map, x, y, speed)
    speed = speed or 11.2
    world.speed = speed
    local m = world.maps[map]
    assert(world.map == map, "ride inside one map")
    for _ = 1, 100000 do
        local dx, dy = (x - world.x) * m.wide, (y - world.y) * m.high
        local far = math.sqrt(dx * dx + dy * dy)
        if far <= speed * 0.1 then
            break
        end
        world.facing = math.atan2(-dx, -dy) % (2 * math.pi)
        world.x, world.y = world.x + dx / far * speed * 0.1 / m.wide, world.y + dy / far * speed * 0.1 / m.high
        run(0.1)
    end
    world.x, world.y, world.speed = x, y, 0
    run(0.1)
end
