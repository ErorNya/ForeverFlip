-- Forever Flip's simple mode: a small window beside the auction house with the everyday jobs (buy,
-- sell, my auctions, farm) and one main button for each. Expert mode is the Forever Flip tab.
-- The buttons do what the tab's buttons do (F.Trade, F.Deals).
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local MESSAGES = S.MESSAGES
local U = S.U
local L = S.L
local icon = S.icon
local nameOf = S.nameOf
local button = S.button
local text = S.text

-- The window is as tall as its rows: the header, the tabs, the tools with the progress line, the
-- list, the total and the panel with the buttons. MIN_ROWS keeps the room for a message.
local WIDTH, ROW = 396.8, 38.6
local MIN_ROWS, MAX_ROWS = 3, 13
local LIST_TOP, UNDER = 143.1, 88.7
local HOUSE_GAP = 8
local PAD = 14.9
local INNER = WIDTH - 2 * PAD
-- The Sell tab's fields: Sale, then Price per unit beside Quantity, then Duration, each a line of
-- cells under its caption.
local CELL_H, CAPTION, GAP, LINE_GAP = 29.9, 16, 4.4, 8
local POST_H = 3 * (CELL_H + CAPTION) + 2 * LINE_GAP + 7
-- The Farm tab: its own tabs stand where the tools of the others are, nine rows on every page of it.
local FARM_ROWS, FARM_TOP, FARM_UNDER = 9, 98.3, 65
local FARM = { tab = 28.1, under = 54, facts = 27, say = 41, line = 28.1, gap = 4.4 }
local FARM_H = FARM.tab + FARM_ROWS * ROW + 1.8 + FARM.under + FARM.facts + FARM.say + FARM.line + 5 * FARM.gap

local function place(w)
    local at = F.db.settings[w.remember]
    w:ClearAllPoints()
    local win = UI.win and UI.win.frame
    w.dockWidth = 0
    if type(at) == "table" then
        w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at.x, at.y)
    elseif win and win:IsShown() then
        w.dockWidth = WIDTH + HOUSE_GAP
        w:SetPoint("TOPLEFT", win, "TOPRIGHT", HOUSE_GAP, 0)
    elseif AuctionHouseFrame then
        w:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", HOUSE_GAP, 0)
    else
        w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

-- A button of the game's, that redraws the window after its click.
local function action(parent, caption, width, onClick)
    return button(parent, caption, width, function(self)
        onClick(self)
        UI.refresh()
    end)
end

-- Modes
local function hideSimple()
    if UI.simple then
        UI.simple:Hide()
        if UI.common.releaseSimpleRows then
            UI.common.releaseSimpleRows()
        end
        UI.win.shiftFor(0)
        UI.win.refreshMode()
    end
end

function UI.simpleMode()
    return F.db.settings.mode ~= "expert"
end

-- As the model: Simple mode keeps our window on its Buy tab (the game's Buy page inside it, never
-- the game's own window) and opens the small window beside it; Expert mode closes the small one
-- and goes back to Forever Flip's page.
function UI.setMode(mode)
    F.db.settings.mode = mode == "expert" and "expert" or "simple"
    if UI.simpleMode() then
        -- Away from the auction house the choice is only kept: the window comes with the house.
        if F.AH.isOpen() then
            UI.win.show("buy")
            UI.showSimple(true)
        end
        return
    end
    hideSimple()
    if UI.common.releaseDealView then
        UI.common.releaseDealView()
    end
    if F.AH.isOpen() then
        UI.win.show("codex")
    end
end

-- The setup comes on the first visit and on the first one after an update (unless update notices are
-- off; Options opens it either way).
local function setupMode()
    if not F.db.introSeen then
        return "first"
    elseif not F.db.hideWelcomeAfterUpdate and F.db.seenVersion ~= F.version then
        return "update"
    end
end

function UI.auctionHouseShown()
    UI.leaveAway()
    local setup = setupMode()
    local s = F.db.settings
    if not setup and (s.openSimple or s.startTab == "buy") then
        -- Buy draws its results in housePage as soon as the window opens.
        F.Engine.urgent, F.Engine.dirty = false, false
    end
    if not setup and s.openSimple then
        UI.setMode("simple")
        return
    end
    s.mode = "expert"
    hideSimple()
    if not setup and s.startTab == "buy" then
        UI.win.show("buy")
        return
    end
    -- Measure the table after both frames are visible. OnShow would otherwise
    -- draw the old page just before we switch to the one chosen in Settings.
    UI.win.show("codex", nil, true)
    if UI.frame then
        if s.openPage or not UI.section then
            UI.show(s.openPage or F.db.ui and F.db.ui.section or "deals:all", true)
        else
            UI.refresh()
            UI.win.pageChanged(UI.currentRoute, true)
        end
    end
    if setup then
        -- Until the setup is done only the setup shows (UI.win.veil); its end opens the window.
        UI.win.veil()
        UI.showWelcome(setup)
    end
end

function UI.auctionHouseClosed()
    UI.common.stopTabChecks()
    UI.common.clearMaterialRun()
    UI.awaitingHouse = nil
    local setup = UI.win.veiled and UI.welcomeFrame
    UI.win.hide()
    hideSimple()
    if setup then
        -- Walked away in the middle of the setup: it comes again with the next visit.
        setup.cutShort = true
        setup:Hide()
        setup.cutShort = nil
    elseif UI.welcomeFrame then
        UI.welcomeFrame:Hide()
    end
end

-- The simple window
local state = { tab = "buy", offset = 0 }
UI.simpleState = state

local function dealRow(d)
    local profit = U.finite(d.profit) and d.profit or nil
    local detail = UI.dealStateText and UI.dealStateText(d)
        or string.format(L("Buy %d for %s"), d.qty or 1, U.largeMoney(d.cost or 0))
    if detail == UI.C.white .. L("from scan") .. "|r" then
        detail = L("from scan")
    end
    local value = profit and ((profit < 0 and UI.theme.minus() or "") .. U.largeMoney(math.abs(profit)))
        or U.largeMoney(d.cost or 0)
    return d.qty or 1, detail, value, profit == nil or profit >= 0
end

local function sellRow(item, counts, manual, qty)
    local count = counts[item.key] or 0
    local price = manual or F.Trade.clickPrice(item, nil, qty or count)
    local quote = not price and F.Trade.quote(item.key, item.id)
    local guess = quote and U.finite(quote.post) and quote.post > 0 and "~ " .. U.largeMoney(quote.post)
    local vendor = F.Trade.sellWay(item.key, item.id, count) == "vendor"
    local detail = vendor and (UI.C.warn .. L("Vendor") .. "|r") or (UI.C.good .. L("AH") .. "|r")
    return count, detail, price and U.largeMoney(price) or guess or L("price not checked")
end

local STATUS = {
    sold = "sold",
    undercut = "undercut",
    cheapest = "cheapest",
    alone = "only yours",
    no_answer = "no answer",
}

-- The status of an own auction in a word, and whether a scan or a search told it.
function UI.common.ownedWord(a)
    local status, _, _, silent = F.Trade.ownedStatus(a)
    if silent then
        return "only yours?", false
    end
    if status == "cheapest" and UI.common.samePrice(a) then
        return "same price", false
    end
    return STATUS[status] or "not checked", status ~= "undercut" and status ~= "no_answer"
end

local function auctionRow(a)
    local word, listedFirst = UI.common.ownedWord(a)
    local color = listedFirst and UI.C.good or word == "undercut" and UI.C.bad or UI.C.gold
    local detail = color .. L(word) .. "|r"
    return a.qty, detail, U.largeMoney(a.price or 0)
end

local TABS = {
    {
        id = "buy",
        label = "Buy",
        icon = "shopping-cart",
        format = dealRow,
        empty = "No deals yet. Scan the auction house.",
        count = function(n)
            return n == 1 and L("1 deal") or string.format(L("%d deals"), n)
        end,
    },
    {
        id = "sell",
        label = "Sell",
        icon = "tag",
        empty = "Nothing in your bags to post.",
        count = function(n)
            return string.format(L("%d ready to post"), n)
        end,
    },
    {
        id = "auctions",
        label = "My auctions",
        icon = "gavel",
        format = auctionRow,
        empty = "You have no auctions.",
        count = function(n)
            return n == 1 and L("1 auction") or string.format(L("%d auctions"), n)
        end,
    },
    { id = "farm", label = "Farm", icon = "pickaxe", new = true },
}
-- What the services see while this window is the one in use (Engine.screen).
function UI.simpleScreen(screen)
    local current = UI.simpleState
    local w = UI.simple
    if not (w and w:IsShown()) then
        return false
    end
    screen.frame, screen.shown, screen.simple = true, true, true
    screen.section = ({ buy = "deals", sell = "sell", farm = "farm" })[current.tab] or "auctions"
    screen.filter, screen.selected, screen.selectedAt = "all", current.selected, current.selectedAt
    screen.buyHoverKey, screen.vendorOrder, screen.order = current.hover, nil, nil
    screen.allRoute = current.tab == "buy" and UI.common.simpleRoute or nil
    screen.pointer = w.IsMouseOver and w:IsMouseOver() and true or false
    return true
end

-- What the Buy list has chosen, for the filters of Settings, Buying (DealAll.rules). The page of Expert
-- mode has a choice of its own (UI.common.allView), so a row clicked here was not kept during its check.
local simpleView = { page = "all", trips = true }
local function buyView()
    local current = UI.simpleState
    simpleView.selected, simpleView.chosen = current.selected, current.selected
    simpleView.direction = UI.transferState and UI.transferState.direction
    return simpleView
end

-- The rows of the Buy list, and what each filter hides with the deals that only wait for a check. `tick`: a
-- second passed and nothing else happened (UI.refreshTimers), so the list drawn last still stands. It is
-- filtered again after LIST_KEEP seconds, because a Sale chance runs out by itself. An offer ready to buy
-- depends on the way to the server, and a purchase moves on without a change: both are asked every second.
local LIST_KEEP = 10
function UI.common.simpleDeals(tick)
    local current, now = UI.simpleState, F.Engine.clock()
    local kept = tick and current.deals
    if
        not kept
        or kept.version ~= F.Engine.version
        or kept.selected ~= current.selected
        or now < kept.at
        or now - kept.at >= LIST_KEEP
        or F.DealAll.readyOnly()
        or F.Trade.op
        or F.Trade.run
    then
        kept = { version = F.Engine.version, selected = current.selected, at = now, counts = {} }
        kept.rows = F.DealAll.list(buyView(), "all", nil, true, kept.counts)
        current.deals = kept
    end
    return kept.rows, kept.counts
end

-- The route a row shows (Engine.screen's allRoute), so Buy and the Buy next key buy what the list says.
function UI.common.simpleRoute(d, now, score, ignoreSelection)
    return F.DealAll.route(F.DealAll.rules(buyView()), d, now, score, ignoreSelection)
end

-- Why the Buy list is empty: nothing was found, or the filters hide it all.
function UI.common.simpleEmptyText(tab, counts)
    if not counts or #F.Deals.list == 0 then
        return L(tab.empty)
    elseif not F.DealAll.anyShown() then
        return L("Every strategy is off for All. Turn one on in Settings > Buying.")
    end
    return UI.common.filteredText(counts.hidden)
        or L("No deals match the filters for All. Choose a strategy or adjust Settings.")
end

function UI.common.simpleControls(tabs, selection)
    local function tabOf(id)
        for _, t in ipairs(tabs) do
            if t.id == id then
                return t
            end
        end
        return tabs[1]
    end

    local function select_(key)
        local op = F.Trade.op
        if op and (op.state == "quote" or op.state == "quoted") and not F.Trade.matchesQuote(key, "all") then
            F.Trade.cancel() -- Confirm must never buy an item other than the selected one
        end
        selection.selected, selection.selectedAt = key, F.Engine.clock()
        if selection.tab == "buy" and key then
            F.Trade.checkSelection(key)
        end
    end

    -- A deal picked for the player (the buy keys) is highlighted here too.
    F.Engine.listen("select", function(key)
        local w = UI.simple
        if w and w:IsShown() and selection.tab == "buy" then
            selection.selected, selection.selectedAt = key, F.Engine.clock()
        end
    end)

    local function readSellPrices(list)
        if not list or not F.AH.isOpen() then
            selection.asked = nil
            return
        end
        selection.asked = selection.asked or {}
        local now, due = F.Engine.clock(), {}
        for _, item in ipairs(list) do
            if now - (selection.asked[item.key] or -1000) > 300 then
                selection.asked[item.key] = now
                due[#due + 1] = item
            end
        end
        if #due > 0 then
            F.Trade.readPrices(due)
        end
    end
    local function bindTab(b, id, index)
        b.navIndex = index
        b:SetScript("OnClick", function()
            F.Engine.input()
            local w, previous = UI.simple, selection.tab
            selection.tab, selection.offset = id, 0
            F.Engine.message = nil
            select_(nil)
            UI.refresh()
            if previous ~= id then
                local content = id == "farm" and w.farm.frame or w.list
                UI.common.transition(w, "tab", content, b, index < w.tabs[previous].navIndex)
            end
        end)
    end
    return tabOf, select_, readSellPrices, bindTab
end

-- Check all only needs stable keys, and they outlive the offers they came from (UI.common.simpleDeals
-- drops those with the Buy list).
-- An auction the game has not named yet is told by its ID, as on the Auctions page: a key made up from it
-- is wrong for a commodity or gear, and its price was kept where the auction never looks.
-- `unready`: the deals "Only deals ready to buy" hides until their check, which this check is.
function UI.common.simpleKeys(rows, unready)
    local keys = {}
    for _, row in ipairs(rows or {}) do
        local key = row.key or row.id
        if key and not row.sold then
            keys[#keys + 1] = key
        end
    end
    for _, d in ipairs(unready or {}) do
        keys[#keys + 1] = d.key
    end
    return keys
end

local tabOf, select_, readSellPrices, bindTab = UI.common.simpleControls(TABS, state)

local function say(why)
    if why then
        F.Engine.notify(why)
    end
end

-- The item Post acts on: the selected one, else the next of the list (the model's .next row). When
-- only the player's selling limits keep the rest in the bags, the next of those, with its limits
-- as a third value: { item, qty, price, text }.
local function sellTarget(list, kept)
    if not list then
        list, kept = F.Trade.toPostAll(true)
    end
    for _, part in ipairs({ list, kept }) do
        for _, item in ipairs(part) do
            if item.key == state.selected then
                return item, true
            end
        end
    end
    local approve = UI.common.approvePost(list, kept)
    if approve then
        return approve.item, false, approve
    end
    return list[1], false
end

-- The units a click posts of the item when no quantity is typed. What a recipe takes stays in the bags.
local function stackOf(item)
    local held = F.Trade.bagCount(item.key) or 0
    return F.Trade.approvedQuantity(item, held - (item.forCraft or 0), held, true)
end

-- What the post bar's boxes hold: the price typed in the coin boxes and the quantity, or nil.
local function typed(w)
    local post = w and w.post
    if not post then
        return nil, nil
    end
    local g, any = {}, false
    for i, box in ipairs(post.coins) do
        g[i] = tonumber(box:GetText())
        any = any or g[i] ~= nil
    end
    local price = any and U.joinMoney(g[1], g[2], g[3]) or nil
    return price and price > 0 and price or nil, tonumber(post.qty:GetText())
end

local function clearTyped(w)
    if w and w.post then
        for _, box in ipairs(w.post.coins) do
            box:SetText("")
        end
        w.post.qty:SetText("")
    end
end

-- The auction Cancel auction acts on: the selected one, else the first that is undercut.
local function cancelTarget()
    for _, a in ipairs(F.Trade.owned or {}) do
        if not a.sold and (a.key or ("i:" .. a.id)) == state.selected then
            return a
        end
    end
end

local function primary()
    if state.tab == "farm" then
        UI.simple.farm.press()
        return
    end
    if state.tab == "buy" then
        if state.selected then
            UI.buyDeal(state.selected, "all")
        end
    elseif state.tab == "sell" then
        local w = UI.simple
        local price, qty = typed(w)
        local item, chosen, approve = sellTarget()
        if item and (chosen or price or qty) then
            -- A chosen item or a typed price or quantity: this one item, as the player set it.
            qty = qty or stackOf(item)
            price = price or F.Trade.clickPrice(item, true, qty)
            if not price then
                if F.Trade.priceRead(item.key) then
                    say("price_unknown")
                else
                    F.Trade.readPrices({ item })
                    say("run_checking")
                end
                return
            end
            local ok, why = F.Trade.post(item, qty, price, F.Trade.durationFor(item.key, qty, price))
            say(why)
            if ok then
                clearTyped(w)
                select_(nil)
            end
            return
        end
        -- Past the limits only what the button named: it read "Approve once" for this item.
        local shown = rawget(w, "approve")
        local named = shown and approve and shown.item.key == approve.item.key
        local _, why = F.Trade.postAll(true, named and shown or nil)
        say(why)
    else
        local a = cancelTarget()
        if a then
            local ok, why = F.Trade.cancelClick(a)
            say(why)
            -- A busy way or a fee to agree to keeps the auction selected, so the next click cancels
            -- it, not the next undercut.
            if ok or not why then
                select_(nil)
            end
            return
        end
        local _, why = F.Trade.cancelNextUndercut()
        say(why)
    end
end

function UI.common.checkSimple(state)
    if F.Deals.stoppingWork() then
        F.Deals.stopAll()
        UI.refresh()
        return
    end
    -- startBatch takes a snapshot synchronously, so the key-only view can be
    -- passed directly without another list allocation.
    local keys = state.visible or {}
    if #keys > 0 then
        local scope = state.tab == "buy" and "deals:all" or state.tab
        UI.checkBatch(scope, keys, state.tab == "buy")
        F.Engine.changed()
        UI.refresh()
    end
end

local function secondary()
    UI.common.checkSimple(state)
end

-- Shift-click, as on the game's own items: into the chat line while one is typed, else the item's
-- name goes into the auction house's search box and the Buy tab searches for it.
local function lookUp(key, link)
    local item = U.parseKey(key)
    local itemLink = link or (item and select(2, U.itemInfo(item.id)))
    if F.Compat.typingChat() then
        if itemLink then
            F.Compat.insertLink(itemLink)
        end
        return
    end
    local name = U.linkName(itemLink) or (item and U.itemInfo(item.id))
    if not name or not F.AH.isOpen() then
        return
    end
    UI.win.show("buy")
    local bar = AuctionHouseFrame and rawget(AuctionHouseFrame, "SearchBar")
    local box = bar and rawget(bar, "SearchBox")
    if box then
        box:SetText(name)
    end
    -- The visible Buy page owns the query and its replies. Keep the native
    -- search available on clients without the addon's full browse API.
    if not UI.searchHouseItem or not UI.searchHouseItem(name) then
        F.AH.playerBrowse(name)
    end
end

-- The name takes what the figures at the right leave: they are as long as the price, and a fixed
-- width ran the name under a price in gold.
local NAME_LEFT = 39.5
local function drawnWidth(fs)
    local wide = fs.GetUnboundedStringWidth and tonumber((fs:GetUnboundedStringWidth()))
    return wide and wide > 0 and wide or tonumber((fs:GetStringWidth())) or 0
end
-- `top`: how far under the row's top edge they stand, where another line follows.
local function fitName(r, top)
    local figures = math.max(drawnWidth(r.value), drawnWidth(r.detail))
    local count = drawnWidth(r.qty)
    local room = INNER - 2 - NAME_LEFT - 8.8 - figures - 10 - (count > 0 and count + 6 or 0)
    local point, y = "LEFT", UI.theme.TEXT_LIFT
    if top then
        point, y = "TOPLEFT", top + UI.theme.TEXT_LIFT
        r.name:ClearAllPoints()
        r.name:SetPoint("LEFT", r, point, NAME_LEFT, y)
        r.qty:ClearAllPoints()
    end
    room = math.max(40, room)
    r.name:SetWidth(room)
    r.qty:SetPoint("LEFT", r, point, NAME_LEFT + math.min(room, math.ceil(drawnWidth(r.name))) + 6, y)
end

local function createRow(page, i)
    local th = UI.theme
    local C = th.rgb
    local r = CreateFrame("Button", nil, page)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", page, "TOPLEFT", 1, -1 - (i - 1) * ROW)
    r:SetPoint("TOPRIGHT", page, "TOPRIGHT", -1, -1 - (i - 1) * ROW)
    th.rect(r, "HIGHLIGHT", 0, C.white, 0.04):SetAllPoints(r)
    -- Drawn on the row itself: a child frame's fill lay over the row's name and figures and hid them.
    local fill = th.rect(r, "BACKGROUND", 1, C.accentSoft)
    fill:SetAllPoints(r)
    local bar = th.rect(r, "ARTWORK", 1, C.blue)
    bar:SetWidth(2.6)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    fill:Hide()
    bar:Hide()
    r.mark = {
        SetShown = function(_, on)
            fill:SetShown(on)
            bar:SetShown(on)
        end,
        IsShown = function()
            return fill:IsShown()
        end,
    }
    -- The row Post next takes while nothing is selected: a grey bar at its left.
    r.nextMark = th.rect(r, "ARTWORK", 0, C.hair)
    r.nextMark:SetWidth(2.6)
    r.nextMark:SetPoint("TOPLEFT")
    r.nextMark:SetPoint("BOTTOMLEFT")
    r.nextMark:Hide()
    if i > 1 then
        local rule = th.rect(r, "BORDER", 0, C.rule)
        rule:SetHeight(1)
        rule:SetPoint("TOPLEFT")
        rule:SetPoint("TOPRIGHT")
    end
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(22.8, 22.8)
    r.icon:SetPoint("LEFT", 8.8, 0)
    th.itemRim(r, r.icon)
    r.value = text(r, "GameFontHighlight")
    r.value:SetFontObject(th.strong("ForeverFlipSimpleValue", 12.3, C.white))
    r.value:SetPoint("RIGHT", r, "TOPRIGHT", -8.8, -12.2 + th.TEXT_LIFT)
    r.value:SetJustifyH("RIGHT")
    r.detail = text(r, "GameFontHighlightSmall")
    r.detail:SetFontObject(th.text("ForeverFlipSimpleDetail", 10.5, C.muted))
    r.detail:SetPoint("RIGHT", r, "TOPRIGHT", -8.8, -27.6 + th.TEXT_LIFT)
    r.detail:SetJustifyH("RIGHT")
    r.detail:SetWordWrap(false)
    r.name = text(r, "GameFontHighlight")
    r.name:SetFontObject(th.strong("ForeverFlipSimpleName", 11.4, C.white))
    r.name:SetPoint("LEFT", NAME_LEFT, th.TEXT_LIFT)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    -- Its own text, so that a long name is cut before it and not together with it.
    r.qty = text(r, "GameFontHighlight")
    r.qty:SetFontObject(th.strong("ForeverFlipSimpleName", 11.4, C.white))
    r.qty:SetPoint("LEFT", NAME_LEFT, th.TEXT_LIFT)
    r.qty:SetWordWrap(false)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.keepRow = r -- takes the click that keeps an item (Engine.keepRow)
    r:SetScript("OnClick", function(self, mouse)
        F.Engine.input()
        if F.Engine.keepRow(self, mouse) or F.historyClick(self, mouse) then
            return
        end
        if self.key and IsModifiedClick and IsModifiedClick("CHATLINK") then
            lookUp(self.key, self.link)
            return
        end
        select_(self.key)
        UI.refresh()
    end)
    r:SetScript("OnEnter", function(self)
        if self.key then
            UI.showTooltip(self, self.key, self.link)
        end
    end)
    r:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return r
end

-- The line under the tools: the work that runs, or the wait for the next full scan. Its words are in
-- its hover.
local function progressBar(w)
    local th = UI.theme
    local back = CreateFrame("Frame", nil, w)
    back:SetPoint("TOPLEFT", PAD, -129.5)
    back:SetPoint("TOPRIGHT", -PAD, -129.5)
    back:SetHeight(10.6)
    local bar = CreateFrame("StatusBar", nil, back)
    bar:SetPoint("LEFT", 0, 0)
    bar:SetPoint("RIGHT", 0, 0)
    bar:SetHeight(2.6)
    th.rect(bar, "BACKGROUND", 0, th.rgb.line):SetAllPoints()
    if bar.SetStatusBarTexture then
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    end
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar.text = text(bar, "GameFontHighlightSmall")
    bar.text:Hide()
    UI.barHover(back, function()
        return bar.text:GetText()
    end)
    bar.back = back
    return bar
end

-- The game takes one post for each press of a button or key, never several. A notch of the wheel
-- over the button counts as a press, so while the mouse is there rolling posts item after item. The
-- binding is a temporary one of our own frame: nothing in the player's key bindings changes.
local function wheelPost(w)
    local press = CreateFrame("Button", "ForeverFlipWheelPost", w)
    press:RegisterForClicks("AnyDown")
    press:SetScript("OnClick", function()
        -- A turn of the wheel posts within the limits only: Approve once takes a click of its own.
        if not rawget(w, "limits") then
            w.main:Click()
        end
    end)
    local function fighting()
        return InCombatLockdown and InCombatLockdown()
    end
    function w.holdWheel()
        if state.tab ~= "sell" or fighting() or not SetOverrideBindingClick then
            return
        end
        w:EnableMouseWheel(false) -- or the window would take the wheel to scroll its list
        for _, key in ipairs({ "MOUSEWHEELUP", "MOUSEWHEELDOWN" }) do
            SetOverrideBindingClick(press, true, key, "ForeverFlipWheelPost", "LeftButton")
        end
        if GameTooltip then
            GameTooltip:SetOwner(w.main, "ANCHOR_TOP")
            local wheel = L("Roll the mouse wheel here: one item is posted per notch.")
            GameTooltip:SetText(rawget(w, "limits") or wheel, 1, 1, 1, 1, true)
            UI.tipShow(GameTooltip)
        end
    end
    function w.releaseWheel()
        w:EnableMouseWheel(true)
        if ClearOverrideBindings and not fighting() then
            ClearOverrideBindings(press)
        end
        if GameTooltip then
            GameTooltip:Hide()
        end
    end
    -- Bindings cannot be cleared once combat locks them: this event comes just before.
    press:SetScript("OnEvent", function()
        w.releaseWheel()
    end)
    press:RegisterEvent("PLAYER_REGEN_DISABLED")
    w.wheelPress = press
end

local function createPostBar(w)
    local th = UI.theme
    local C = th.rgb
    local bar = CreateFrame("Frame", nil, w)
    bar:SetSize(INNER, POST_H - 7)
    local STEP = CELL_H + CAPTION + LINE_GAP
    local captions = th.tracked("ForeverFlipPostCaption", 9.7, C.muted)
    local function caption(row, words, x)
        local t = text(bar, "GameFontHighlightSmall")
        t:SetFontObject(captions)
        t:SetPoint("LEFT", bar, "TOPLEFT", x or 0, -(row - 1) * STEP - 6)
        t:SetText(th.caps(L(words)))
        return t
    end
    local function stand(control, row, x, width)
        control:ClearAllPoints()
        control:SetPoint("TOPLEFT", x, -(row - 1) * STEP - CAPTION)
        control:SetSize(width, CELL_H)
        if control.fitLabel then
            control:fitLabel()
        end
    end
    local function cell(words, onClick)
        local b = button(bar, words, 40, function()
            F.Engine.input()
            onClick()
            F.Engine.changed()
            UI.refresh()
        end)
        b.fitWidth, b.labelHeight, b.labelPad = nil, CELL_H, 8
        return b
    end
    -- Sale: Best, Quick and Patient across the width (Quick and Patient keep the first two places
    -- of the list).
    bar.modes = {}
    local third = (INNER - 2 * GAP) / 3
    for i, mode in ipairs({ { "quick", "Quick" }, { "patient", "Patient" }, { "auto", "Best" } }) do
        local b = cell(mode[2], function()
            F.db.settings.saleMode = mode[1]
            for _, box in ipairs(bar.coins) do
                box:SetText("")
            end
        end)
        b.mode = mode[1]
        stand(b, 1, (i % 3) * (third + GAP), third)
        bar.modes[i] = b
        UI.tip(b, mode[2], function()
            return UI.common.modeTip(mode[1], bar.item, bar.item and (select(2, typed(w)) or stackOf(bar.item)))
        end, "ANCHOR_TOP")
    end
    caption(1, "Sale")
    -- Price per unit in gold, silver and copper, then Quantity: what is typed posts the item; the
    -- grey hints say what Post would post without it.
    local figures = th.mono("ForeverFlipPostField", 12.3, C.white)
    local function box(row, x, width, digits, inset)
        local e = UI.fieldBox(bar, width, digits)
        stand(e, row, x, width)
        e:SetFontObject(figures)
        e:SetTextInsets(4, inset, 0, 0)
        local ghost = e:CreateFontString(nil, "OVERLAY")
        ghost:SetFontObject(th.mono("ForeverFlipCoinHint", 12.3, C.dim))
        ghost:SetJustifyH("RIGHT")
        ghost:SetPoint("RIGHT", -inset, 0)
        e.ghost = ghost
        e:HookScript("OnTextChanged", function(self, userInput)
            ghost:SetShown((self:GetText() or "") == "")
            if userInput then
                F.Engine.changed()
            end
        end)
        return e
    end
    local quarter = (INNER - 3 * GAP) / 4
    bar.coins = {}
    for i = 1, 3 do
        local e = box(2, (i - 1) * (quarter + GAP), quarter, i == 1 and 7 or 2, 22)
        th.postUnit(e, i, 6.1)
        bar.coins[i] = e
    end
    caption(2, "Price per unit")
    bar.qty = box(2, 3 * (quarter + GAP), quarter, 4, 8)
    caption(2, "Quantity", 3 * (quarter + GAP))
    -- Duration: 2 h, 8 h, 24 h and Best, as the settings' choice.
    bar.durations = {}
    for i, value in ipairs({ 1, 2, 3, 0 }) do
        local b = cell(UI.durationLabel(value), function()
            UI.setDuration(value)
        end)
        b.value = value
        stand(b, 3, (i - 1) * (quarter + GAP), quarter)
        bar.durations[i] = b
    end
    UI.common.autoDurationTip(bar.durations[4], function()
        local price, qty = typed(w)
        local item, selected = sellTarget()
        if item and (selected or price or qty) then
            qty = qty or stackOf(item)
            return item, qty, price or F.Trade.clickPrice(item, true, qty)
        end
        for _, candidate in ipairs(U.inOrder(F.Trade.toPostAll(true), UI.order("sell"))) do
            if not F.Trade.held[candidate.key] then
                local count = math.min(F.AH.postCount(candidate), stackOf(candidate))
                local unit = F.Trade.clickPrice(candidate, nil, count)
                if unit and count >= 1 then
                    return candidate, count, unit
                end
            end
        end
    end)
    caption(3, "Duration")
    bar:Hide()
    return bar
end

-- The post bar's cells and hints for the item Post acts on.
local function refreshPostBar(w, list, kept)
    local bar = w.post
    if not bar then
        return
    end
    bar:SetShown(state.tab == "sell")
    if state.tab ~= "sell" then
        return
    end
    local th = UI.theme
    local chosen = tonumber(F.db.settings.duration) or 0
    for _, b in ipairs(bar.durations) do
        b:SetText(L(UI.durationLabel(b.value)))
        th.variant(b, chosen == b.value and "option-on" or nil, true)
    end
    local item = sellTarget(list, kept)
    bar.item = item
    -- Another item: what was typed for the last one goes, as the model's bar forgets it.
    local key = item and item.key
    if bar.typedFor ~= key then
        bar.typedFor = key
        for _, box in ipairs(bar.coins) do
            box:SetText("")
        end
        bar.qty:SetText("")
    end
    local manual, qty = typed(w)
    for _, b in ipairs(bar.modes) do
        th.variant(b, not manual and UI.saleMode() == b.mode and "option-on" or nil, true)
    end
    local stack = item and stackOf(item) or 0
    local price = manual or item and F.Trade.clickPrice(item, true, qty or stack)
    local copper = U.finite(price) and price > 0 and price or 0
    local parts = { U.splitMoney(copper) }
    for i, box in ipairs(bar.coins) do
        box.ghost:SetText(copper > 0 and (i == 1 and tostring(parts[1]) or string.format("%02d", parts[i])) or "0")
        box.ghost:SetShown((box:GetText() or "") == "")
    end
    -- The ghost is what a click posts: the reserve and the units per post count.
    bar.qty.ghost:SetText(stack > 0 and tostring(stack) or "")
    bar.qty.ghost:SetShown((bar.qty:GetText() or "") == "")
end

-- The Farm tab (UI.common.farmSheet): the rows of this window with the place under the name.
local function farmList(area, sheet)
    local th = UI.theme
    local page = CreateFrame("Frame", nil, area)
    page:SetAllPoints()
    th.panel(page, th.rgb.panel, th.rgb.line)
    local rows, offset, shown = {}, 0, nil
    for i = 1, FARM_ROWS do
        local r = createRow(page, i)
        r.keepRow = nil
        r.place = text(r, "GameFontHighlightSmall")
        r.place:SetFontObject(th.text("ForeverFlipSimpleDetail", 10.5, th.rgb.muted))
        r.place:SetPoint("LEFT", r, "TOPLEFT", NAME_LEFT, -27.6 + th.TEXT_LIFT)
        r.place:SetPoint("RIGHT", r.detail, "LEFT", -8, 0)
        r.place:SetJustifyH("LEFT")
        r.place:SetWordWrap(false)
        r:SetScript("OnClick", function(self)
            F.Engine.input()
            F.FarmView.choose(shown.view, self.id)
            UI.refresh()
        end)
        rows[i] = r
    end
    local empty = text(page, "GameFontHighlight")
    empty:SetFontObject(th.text("ForeverFlipSimpleEmpty", 11.4, th.rgb.soft))
    empty:SetPoint("LEFT", 20, 0)
    empty:SetPoint("RIGHT", -20, 0)
    empty:SetJustifyH("CENTER")
    empty:SetWordWrap(true)
    local thumb = th.rect(page, "OVERLAY", 3, th.rgb.hair)
    thumb:SetWidth(2.6)
    function sheet.wheel(delta)
        offset = offset - delta
        UI.refresh()
    end
    sheet.rows, sheet.empty = rows, empty
    return function(content)
        if not shown or shown.view ~= content.view then
            offset = 0
        end
        shown = content
        local list = content.rows
        offset = math.max(0, math.min(offset, #list - FARM_ROWS))
        for i, r in ipairs(rows) do
            local e = list[i + offset]
            r:SetShown(e ~= nil)
            r.key = e and e.key or nil
            if e then
                UI.common.farm.shortRow(r, e, content.on)
                r.qty:SetText(UI.C.good .. r.units .. "|r")
                fitName(r, -12.2)
            end
        end
        thumb:SetShown(#list > FARM_ROWS)
        if #list > FARM_ROWS then
            local track = FARM_ROWS * ROW - 4
            local long = math.max(16, math.floor(track * FARM_ROWS / #list))
            thumb:SetHeight(long)
            local down = math.floor((track - long) * offset / (#list - FARM_ROWS))
            thumb:SetPoint("TOPRIGHT", page, "TOPRIGHT", -2, -3 - down)
        end
        empty:SetText(content.empty or "")
        empty:SetShown(#list == 0)
    end
end

local function createFarm(w)
    local th = UI.theme
    local frame = CreateFrame("Frame", nil, w)
    frame:SetPoint("TOPLEFT", PAD, -FARM_TOP)
    frame:SetSize(INNER, FARM_H)
    frame:Hide()
    local kinds = {
        strong = th.strong("ForeverFlipSimpleTotal", 12.3, th.rgb.white),
        text = th.text("ForeverFlipFarmSmallText", 11.4, th.rgb.white),
        small = th.text("ForeverFlipSimpleStatus", 10.5, th.rgb.muted),
    }
    local function chip(parent, words, click)
        local b = UI.viewTab(parent, 60, "Farm")
        b.label:SetText(words)
        b:SetScript("OnClick", click)
        function b.say(caption)
            b.label:SetText(caption)
        end
        return b
    end
    local sheet = UI.common.farm.sheet({
        frame = frame,
        width = INNER,
        height = FARM_H,
        views = { "all", "gather", "vendors", "map", "run", "runs" },
        tab = FARM.tab,
        under = FARM.under,
        facts = FARM.facts,
        say = FARM.say,
        line = FARM.line,
        gap = FARM.gap,
        short = true,
        text = function(parent, kind)
            local fs = text(parent, "GameFontHighlightSmall")
            fs:SetFontObject(kinds[kind])
            return fs
        end,
        button = function(parent, words, click)
            local b = button(parent, words, 87, click)
            b:SetHeight(FARM.line)
            th.variant(b, nil, true)
            return b
        end,
        tab_ = chip,
        chip = chip,
        check = function(parent, click)
            local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
            box:SetSize(40, 24)
            UI.skin("check", box)
            box:SetScript("OnClick", click)
            return box
        end,
        list = farmList,
        sell = function()
            state.tab, state.offset = "sell", 0
            UI.refresh()
        end,
        setMain = function(spec)
            w.main:SetText(spec and spec.label or L("Start run"))
            w.main.fitWidth()
            w.main:SetEnabled(spec ~= nil and not spec.off)
        end,
    })
    return sheet
end

-- The Farm tab has tabs of its own in place of the scan button, and its sentence and figures in place of the total.
local function showFarm(w, on)
    if on and not rawget(w, "farm") then
        w.farm = createFarm(w)
    elseif not rawget(w, "farm") then
        return
    end
    w.farm.frame:SetShown(on)
    for _, part in ipairs({ w.scan, w.second, w.list, w.progress:GetParent(), w.say }) do
        part:SetShown(not on)
    end
    if on then
        w.total:Hide()
        w.totalName:Hide()
        w.post:Hide()
    end
end

local function refreshFarm(w)
    showFarm(w, true)
    w.shownTab = "farm"
    local tall = FARM_TOP + FARM_H + FARM_UNDER
    if math.abs((tonumber((w:GetHeight())) or 0) - tall) > 0.5 then
        w:SetHeight(tall)
    end
    for _, t in ipairs(TABS) do
        w.tabs[t.id].choose(t.id == "farm")
    end
    w.main.gate(nil)
    UI.theme.variant(w.main, "primary", true)
    w.farm.refresh()
    local message, at = F.Engine.message, F.Engine.messageAt or 0
    if message and message ~= "scan_done" and F.Engine.clock() - at < 20 then
        F.Engine.wakeAt(math.floor(at + 20) + 1)
        w.farm.say:SetText(L(MESSAGES[message] or message))
    end
    w.amount:SetText("")
    local last = F.Scan.last
    w.age:SetText(last and UI.age(last.at, true) or "")
end

-- A page of Farm in this window (UI.common.farm.openAt). False while the window is not the one in use.
function UI.common.openSimpleFarm(view)
    local w = UI.simple
    if not (w and w:IsShown()) then
        return false
    end
    showFarm(w, true)
    state.tab, state.offset, w.farm.view = "farm", 0, view
    UI.refresh()
    return true
end

local function createSimple()
    local th = UI.theme
    local C = th.rgb
    local w = UI.dialog("ForeverFlipSimple", WIDTH, 426.7, "Simple", true)
    -- Over the auction house window, whose search row covered its header.
    w.remember = "simpleAt"
    function w.onMoved()
        local x, y = w:GetLeft(), w:GetTop()
        if x and y then
            F.db.settings.simpleAt = { x = x, y = y }
        end
    end
    -- Gone (expert mode, the house closed, its close button): our window moves back.
    w:HookScript("OnHide", function()
        UI.win.shiftFor(0)
    end)
    w.tabs = {}
    local tabs = {}
    for i, t in ipairs(TABS) do
        local b = UI.viewTab(w, 80, t.label, t.icon)
        bindTab(b, t.id, i)
        if t.new then
            UI.common.newPlate(b, true)
            UI.common.newTip(b)
        end
        w.tabs[t.id], tabs[i] = b, b
    end
    -- My auctions is twice as long as Buy, so each takes the room its words need.
    local bar = CreateFrame("Frame", nil, w)
    bar:SetPoint("TOPLEFT", PAD, -UI.DIALOG_TOP)
    bar:SetSize(INNER, 27.2)
    UI.common.farm.spread(tabs, bar, 0, 0, INNER, 3.5, 30)
    local function tool(caption, glyph, onClick)
        local b = action(w, caption, 60, onClick)
        th.buttonIcon(b, glyph)
        b.labelHeight, b.labelPad, b.minWidth = 28.1, 38.6, (INNER - 7) / 2
        b:SetHeight(28.1)
        b.fitWidth()
        return b
    end
    w.scan = tool("Full scan", "search", function()
        UI.scanClick()
    end)
    th.variant(w.scan, "primary", true)
    w.scan:SetPoint("TOPLEFT", PAD, -98.3)
    UI.tip(w.scan, "Full scan", UI.common.scanHint, "ANCHOR_BOTTOM")
    w.second = tool("Check all", "check", secondary)
    UI.checkAllTip(w.second, "ANCHOR_TOP")
    w.second:SetPoint("LEFT", w.scan, "RIGHT", 7, 0)
    -- How much the tab lists, and how old the scan behind it is: in the header, where no caption of
    -- the buttons reaches it.
    w.age = text(w.head, "GameFontHighlightSmall")
    w.age:SetFontObject(th.text("ForeverFlipSimpleAge", 10.5, C.muted))
    w.age:SetPoint("RIGHT", w.close, "LEFT", -12, th.TEXT_LIFT)
    w.age:SetWordWrap(false)
    w.amount = text(w.head, "GameFontHighlightSmall")
    w.amount:SetFontObject(th.strong("ForeverFlipSimpleCount", 10.5, C.white))
    w.amount:SetPoint("RIGHT", w.age, "LEFT", 0, 0)
    w.amount:SetWordWrap(false)
    w.progress = progressBar(w)

    local page = CreateFrame("Frame", nil, w)
    page:SetPoint("TOPLEFT", PAD, -LIST_TOP)
    page:SetPoint("TOPRIGHT", -PAD, -LIST_TOP)
    page:SetHeight(5 * ROW + 1.8)
    th.panel(page, C.panel, C.line)
    w.list = page
    w.rows = {}
    -- Where the list stands, while it is longer than the window.
    w.thumb = th.rect(page, "OVERLAY", 3, C.hair)
    w.thumb:SetWidth(2.6)
    w:EnableMouseWheel(true)
    w:SetScript("OnMouseWheel", function(_, delta)
        if state.tab == "farm" then
            w.farm.wheel(delta)
            return
        end
        state.offset = math.max(0, state.offset - delta)
        UI.refresh()
    end)
    w.empty = text(page, "GameFontHighlight")
    w.empty:SetFontObject(th.text("ForeverFlipSimpleEmpty", 11.4, C.soft))
    w.empty:SetPoint("LEFT", 20, 0)
    w.empty:SetPoint("RIGHT", -20, 0)
    w.empty:SetJustifyH("CENTER")
    w.empty:SetWordWrap(true)

    w.post = createPostBar(w)
    w.post:SetPoint("BOTTOMLEFT", PAD, UNDER)
    -- Under the list: one price or what to do next, and the total of what the button would do.
    w.total = text(w, "GameFontHighlight")
    w.total:SetFontObject(th.strong("ForeverFlipSimpleTotal", 12.3, C.amber))
    w.total:SetPoint("RIGHT", w, "BOTTOMRIGHT", -PAD, 73.5 + th.TEXT_LIFT)
    w.totalName = text(w, "GameFontHighlight")
    w.totalName:SetFontObject(th.tableFont())
    w.totalName:SetPoint("RIGHT", w.total, "LEFT", -8.8, 0)
    w.totalName:SetText(L("Total"))
    w.say = text(w, "GameFontHighlightSmall")
    w.say:SetFontObject(th.text("ForeverFlipSimpleStatus", 10.5, C.muted))
    w.say:SetPoint("LEFT", w, "BOTTOMLEFT", PAD, 73.5 + th.TEXT_LIFT)
    w.say:SetHeight(28)
    w.say:SetJustifyH("LEFT")
    w.say:SetJustifyV("MIDDLE")
    w.say:SetWordWrap(true)
    local sayHover = CreateFrame("Frame", nil, w)
    sayHover:SetAllPoints(w.say)
    UI.barHover(sayHover, function()
        return w.about
    end)

    local foot = CreateFrame("Frame", nil, w)
    foot:SetPoint("BOTTOMLEFT", PAD, PAD)
    foot:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    foot:SetHeight(UI.DIALOG_FOOT)
    th.panel(foot, C.panel, C.line)
    w.expert = action(foot, "Expert mode", 100, function()
        UI.setMode("expert")
    end)
    th.buttonIcon(w.expert, "layout-grid")
    w.expert.labelPad = 43.8
    UI.dialogButton(w.expert)
    w.expert.labelPad = 43.8
    w.expert.fitWidth()
    w.expert:SetPoint("LEFT", 12.3, 0)
    UI.tip(w.expert, nil, "Expert mode: the full Forever Flip tab", "ANCHOR_TOP")
    w.main = action(foot, "Buy", 122, primary)
    UI.dialogButton(w.main, true, 122)
    w.main:SetPoint("RIGHT", -8.8, 0)
    wheelPost(w)
    UI.common.gatePost(w.main)
    -- The button is greyed while a post is on its way: the wheel must still be held and released.
    if w.main.SetMotionScriptsWhileDisabled then
        w.main:SetMotionScriptsWhileDisabled(true)
    end
    w.main:SetScript("OnEnter", function()
        w.holdWheel()
        if state.tab == "buy" and state.selected then
            state.hover = state.selected
            F.Trade.prepareBuy(state.selected, "all")
        end
    end)
    w.main:SetScript("OnLeave", function()
        w.releaseWheel()
        state.hover = nil
    end)
    w:HookScript("OnHide", function()
        w.releaseWheel()
        state.hover, state.asked = nil, nil
        if UI.common.releaseSimpleRows then
            UI.common.releaseSimpleRows()
        else
            state.visible = nil
        end
        select_(nil)
        UI.win.fitSimple()
        UI.win.refreshMode()
    end)
    UI.simple = w
    return w
end

function UI.showSimple(houseDrawn)
    local w = UI.simple or createSimple()
    place(w)
    UI.win.shiftFor(w.dockWidth)
    UI.common.showWindow(w, UI.win.fitSimple)
    UI.win.refreshMode()
    if UI.houseBags and UI.win and UI.win.frame:IsShown() then
        UI.houseBags()
    end
    if houseDrawn then
        UI.refreshSimple()
    else
        UI.refresh()
    end
end

-- The last message, for 20 seconds. The toolbar's status line is not drawn while this window stands
-- beside the Buy tab, so its text is used only while Forever Flip's page is on the screen.
local function notice()
    local message, at = F.Engine.message, F.Engine.messageAt or 0
    if message and message ~= "scan_done" and F.Engine.clock() - at < 20 then
        F.Engine.wakeAt(math.floor(at + 20) + 1)
        return L(MESSAGES[message] or message)
    end
    local status = UI.frame and UI.frame:IsVisible() and UI.status and UI.status:GetText()
    return status and status ~= "" and status ~= rawget(UI, "statusIdle") and status or nil
end

local function advice(rows)
    local last = F.Scan.last
    if F.Scan.busy() then
        return L("Scanning the auction house...")
    elseif not last then
        return L("Start with a full scan.")
    elseif rows == 0 then
        -- With deals waiting for a check the list itself says to press Check all.
        return not state.visible[1] and L("Nothing to do here right now.") or nil
    elseif state.tab == "buy" then
        return state.selected and L("Press Buy when it is ready.") or L("Pick a deal in the list.")
    elseif state.tab == "sell" then
        return L("One item per click or wheel notch.")
    end
    if state.selected then
        return L("Cancel auction takes the selected one off the auction house.")
    end
    return L("Each click cancels one undercut auction.")
end

local function refreshProgress(w)
    local line, share = UI.runningWork()
    local running = line ~= nil
    if not line then
        local cooldown = math.floor(F.Scan.cooldown())
        local last = F.Scan.last
        line = last and string.format(L("Last full scan: %s"), UI.age(last.at)) or L("No full scan yet.")
        if cooldown > 0 then
            share = math.max(0, 1 - cooldown / F.Scan.window())
            line = line
                .. "  •  "
                .. string.format(L("Full scan in %d:%02d"), math.floor(cooldown / 60), cooldown % 60)
        end
    end
    if not UI.classic then
        local c = UI.theme.rgb[running and "green" or "hair"]
        w.progress:SetStatusBarColor(c[1], c[2], c[3])
    elseif running then
        w.progress:SetStatusBarColor(0.8, 0.6, 0.05)
    else
        w.progress:SetStatusBarColor(0.15, 0.3, 0.45)
    end
    w.progress:SetValue(share or 0)
    w.progress.text:SetText(line)
end

-- As many rows as the tab has, between what a message needs and what stands beside the auction
-- house. The window keeps its size while the pointer is on its button, so that the button never
-- moves away from a click.
local function fitRows(w, count)
    local under = UNDER + (state.tab == "sell" and POST_H or 0)
    local most = math.min(MAX_ROWS, math.floor((748 - LIST_TOP - under) / ROW))
    local shown = math.max(MIN_ROWS, math.min(most, count))
    local held = w.main.IsMouseOver and w.main:IsMouseOver() == true and w.shownTab == state.tab
    if w.shownRows ~= shown and not held or w.shownTab ~= state.tab then
        w.shownRows, w.shownTab = shown, state.tab
        w.list:SetHeight(shown * ROW + 1.8)
        w:SetHeight(LIST_TOP + shown * ROW + 1.8 + under)
    end
    return w.shownRows
end

-- The line under the list: `each` and `total` in money, or a sentence on its own.
local function footLine(w, each, total, sentence_)
    w.total:SetShown(total ~= nil)
    w.totalName:SetShown(total ~= nil)
    if total then
        w.total:SetText(U.exactMoney(total))
    end
    if total then
        w.say:SetPoint("RIGHT", w.totalName, "LEFT", -8, 0)
    else
        w.say:SetPoint("RIGHT", w, "BOTTOMRIGHT", -PAD, 73.5 + UI.theme.TEXT_LIFT)
    end
    w.say:SetText(sentence_ or each and L("Each") .. " " .. U.exactMoney(each) or "")
end

-- `tick`: only the clock moved since the last redraw.
function UI.refreshSimple(tick)
    local w = UI.simple
    if not (w and w:IsShown()) then
        return
    end
    if state.tab == "farm" then
        state.visible, state.deals = {}, nil
        refreshFarm(w)
        return
    end
    showFarm(w, false)
    -- Check prices and selection against the whole list. Only format visible rows.
    -- Items only the selling limits keep back stand after the others: a click on one can post it.
    local list, kept
    if state.tab == "sell" then
        list, kept = F.Trade.toPostAll(true)
    end
    readSellPrices(list)
    local tab = tabOf(state.tab)
    -- Simple Buy must use the same Buying filters as Expert's All page.  Reading
    -- Deals.shown() here bypassed Sale chance, cost, profile and ready-only
    -- settings and left every scan result in the temporary view.
    local offers, buying
    if tab.id == "buy" then
        offers, buying = UI.common.simpleDeals(tick)
    else
        state.deals = nil
    end
    local rows = list or offers or F.Trade.owned or {}
    local batch = F.Deals.batch
    if
        batch
        and batch.active
        and batch.keySet
        and batch.scope == (tab.id == "buy" and "deals:all" or tab.id)
        and tab.id ~= "auctions"
    then
        rows = UI.batchRows(rows, batch.keySet)
        if list then
            list = rows
        end
    end
    if kept and kept[1] then
        rows = {}
        for _, part in ipairs({ list, kept }) do
            for _, item in ipairs(part) do
                rows[#rows + 1] = item
            end
        end
    end
    state.visible = UI.common.simpleKeys(rows, buying and buying.unready)
    local counts = list and F.Trade.bagCounts()
    local visibleRows = fitRows(w, #rows)
    state.offset = math.max(0, math.min(state.offset, #rows - visibleRows))
    if state.selected then
        local found = false
        for _, e in ipairs(rows) do
            if (e.key or ("i:" .. e.id)) == state.selected then
                found = true
                break
            end
        end
        if not found then
            select_(nil)
        end
    end
    refreshProgress(w)
    -- The expert toolbar's caption (UI.scanCaption): "Quick scan (full 5:19)" only when a quick scan
    -- can run, else "Full scan in 5:19".
    local function name(b, words)
        if b:GetText() ~= words then
            b:SetText(words)
            b.fitWidth()
        end
    end
    name(w.scan, UI.scanCaption and UI.scanCaption() or L("Full scan"))
    -- A long caption widens the scan button; Check all gives up the room for it.
    local share = INNER - 7 - math.max((INNER - 7) / 2, tonumber((w.scan:GetWidth())) or 0)
    if w.second.minWidth ~= share then
        w.second.minWidth = share
        w.second.fitWidth()
    end
    w.scan:SetEnabled(UI.scanReady())
    for _, t in ipairs(TABS) do
        w.tabs[t.id].choose(t.id == state.tab)
    end
    local target, chosen, approve = nil, false, nil
    if state.tab == "sell" then
        target, chosen, approve = sellTarget(list, kept)
    end
    w.approve = approve
    local next_ = target and not chosen and target.key or nil
    for i = 1, math.max(visibleRows, #w.rows) do
        local r = w.rows[i]
        local e = i <= visibleRows and rows[i + state.offset]
        if e and not r then
            r = createRow(w.list, i)
            w.rows[i] = r
        end
        if e then
            local key = e.key or ("i:" .. e.id)
            local item = U.parseKey(key)
            if state.tab == "buy" then
                local chance, approx, parts = UI.dealSaleChance(e, F.Engine.clock())
                UI.bindDeal(r, e, nil, chance, approx, nil, nil, parts)
            else
                UI.bindRowItem(r, key, e.link)
            end
            r.icon:SetTexture(icon(item.id))
            local title = nameOf(key, e.link):gsub("|h%[(.-)%]|h", "|h%1|h")
            local qty, detail, value, good
            if list then
                local manual, units
                if target == e and w.post and w.post.typedFor == key then
                    manual, units = typed(w)
                    units = units or stackOf(e)
                end
                qty, detail, value, good = sellRow(e, counts, manual, units)
            else
                qty, detail, value, good = tab.format(e)
            end
            r.name:SetText(UI.listName(title))
            r.qty:SetText(qty and UI.C.good .. "×" .. qty .. "|r" or "")
            r.detail:SetText(UI.sentence(detail))
            local color = UI.theme.rgb[good and "green" or "white"]
            r.value:SetTextColor(color[1], color[2], color[3])
            r.value:SetText(value)
            fitName(r)
            r.mark:SetShown(key == state.selected)
            r.nextMark:SetShown(next_ ~= nil and key == next_)
            r:Show()
        elseif r then
            UI.bindRowItem(r)
            r.nextMark:Hide()
            r:Hide()
        end
    end
    refreshPostBar(w, list, kept)
    w.thumb:SetShown(#rows > visibleRows)
    if #rows > visibleRows then
        local track = visibleRows * ROW - 4
        local long = math.max(16, math.floor(track * visibleRows / #rows))
        w.thumb:SetHeight(long)
        w.thumb:SetPoint(
            "TOPRIGHT",
            w.list,
            "TOPRIGHT",
            -2,
            -3 - math.floor((track - long) * state.offset / (#rows - visibleRows))
        )
    end
    w.amount:SetText(tab.count(#(list or rows)))
    local last = F.Scan.last
    w.age:SetText(last and " • " .. UI.age(last.at, true) or "")
    w.empty:SetText(UI.common.simpleEmptyText(tab, buying))
    w.empty:SetShown(#rows == 0)

    local stop = F.Deals.stoppingWork()
    UI.checkAllCaption(w.second, stop)
    w.second:SetEnabled(
        stop and true
            or #state.visible > 0 and F.AH.isOpen() and not F.Trade.busy() and not F.Scan.blocking() and true
            or false
    )
    -- The figures of what the button would do; the last message (notice) goes before them,
    -- and what to do next stands there while nothing is chosen.
    local status = notice()
    local each, total, about
    if state.tab ~= "sell" then
        w.main.gate(nil)
    end
    if state.tab == "buy" then
        local deal = state.selected and F.Deals.forPurchase(state.selected, "all")
        local caption, ready = UI.buyState(deal)
        local op = F.Trade.op
        local summary, _, previous, war = UI.purchaseSummary(deal, op)
        if summary and (ready or previous) then
            local quoted = op and op.state == "quoted" and op.cost
            total = quoted or deal.cost
            each = total / math.max(1, quoted and op.qty or deal.qty or 1)
            about = summary .. (previous and "\n" .. previous or "") .. (war and "\n" .. war or "")
            if war or previous then
                status = nil
            end
        end
        name(w.main, caption)
        w.main:SetEnabled(ready)
    elseif state.tab == "sell" then
        -- Post for the chosen item, Post next for the next one.
        local price, qty = typed(w)
        each = target and (price or F.Trade.clickPrice(target, true, qty or stackOf(target))) or nil
        local caption
        local posts = UI.common.nextPosts(approve, list)
        w.limits = nil
        if chosen or price or qty then
            local over
            posts = each ~= nil
            caption, over = UI.common.postCaption(target, qty or target and stackOf(target), each)
            w.limits = over and UI.common.limitText(over, each)
            if target and not each and not F.Trade.priceRead(target.key) then
                caption, w.limits = L("Check price"), nil
            end
        elseif approve then
            caption, w.limits = L("Approve once"), approve.text
        end
        name(w.main, caption or posts and L("Post next") or L("Check prices, then post"))
        w.main.gate(#rows > 0 and not F.Trade.posting, posts)
        if each then
            total = each * (qty or stackOf(target))
        end
        total = total and total > 0 and total or nil
    else
        local a = cancelTarget()
        local asked = a or F.Trade.undercutList()[1]
        name(w.main, L(asked and F.Trade.cancelAsked(asked.auctionID) and "Confirm" or "Cancel auction"))
        w.main:SetEnabled(a ~= nil or #F.Trade.undercutList() > 0)
        each = a and a.price
        total = each and each * (a.qty or 1)
    end
    UI.theme.variant(w.main, state.tab == "auctions" and "danger" or "primary", true)
    w.about = about
    footLine(w, each, not status and total or nil, status or not total and advice(#rows) or nil)
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.refreshProgress = refreshProgress
