-- Auction-house styled window: a top bar, a category list on the left and a
-- results table on the right, action buttons at the bottom. Only templates and atlases of the
-- auction house that are known to exist on WoW Forever are used.
local F = ForeverFlip
local U = F.Util
local L = function(s)
    return F.Locale.text(s)
end
local UI = {}
-- Helpers the Classic window uses from this window's files (Classic.lua keeps the table).
UI.common = { farm = {} } -- farm: UIFarm.lua

-- Rewriting a FontString invalidates its layout even when the value is unchanged.
function UI.common.setRowText(font, value)
    value = value == nil and "" or tostring(value)
    local shown = font:GetText() or ""
    if shown ~= value and not (rawget(font, "ffSource") == value and shown == rawget(font, "ffLabel")) then
        font:SetText(value)
    end
end

function UI.common.setRowIcon(row, texture)
    local same = rawget(row, "ffTexture") == texture
    if texture and F.db and F.db.settings and F.db.settings.dev and F.Log.dev() then
        local at, bound = F.Engine.clock(), rawget(row, "ffIconAt")
        F.Log.cache("row-icons", same, nil, bound and at - bound)
        row.ffIconAt = same and bound or at
        -- The game draws an icon once it has read the file; until then the square is empty.
        if same and bound and row.icon:IsObjectLoaded() == false then
            F.Log.stat("icon.late.ms", (at - bound) * 1000)
        end
    end
    if not same then
        if not texture then
            row.ffIconAt = nil
        end
        row.ffTexture = texture
        row.icon:SetTexture(texture)
    end
end

local function showIfChanged(widget, shown)
    if widget:IsShown() ~= shown then
        widget:SetShown(shown)
    end
end

function UI.common.showRow(row, present, selected)
    if not present and rawget(row, "ffIndex") and row:IsShown() then
        local owner = rawget(row, "iconTip") or row
        if GameTooltip and GameTooltip:IsShown() and (GameTooltip:IsOwned(row) or GameTooltip:IsOwned(owner)) then
            GameTooltip:Hide()
        end
        row.key, row.link, row.tipCount, row.auctionID = nil, nil, nil, nil
        row.dealView, owner.dealView = nil, nil
        row.ffDealKey, row.ffDealReaders, row.ffDealVersion, row.ffDealSelected = nil, nil, nil, nil
        UI.common.setRowIcon(row, nil)
        UI.common.setRowText(row.name, "")
        for _, cell in ipairs(row.cols) do
            cell.ffFittedPrice = nil
            UI.common.setRowText(cell, "")
        end
    end
    showIfChanged(row.selected, present and selected == true)
    showIfChanged(row, present)
end

-- The tooltip keeps the game's item data and text layout.
function UI.tipShow(tip, item)
    if UI.theme then
        F.Engine.try("theme.tooltip", UI.theme.tooltip, tip, item)
    end
    tip:Show()
end

function UI.closeControl(window)
    local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
    close:SetSize(24, 24)
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function()
        window:Hide()
    end)
    if UI.theme and UI.theme.closeButton then
        UI.theme.closeButton(close)
    end
    return close
end

-- A question before something that cannot be taken back. `q`: title, item (icon or glyph, name, detail,
-- value), note, accept and cancel (the buttons), onAccept, onCancel, danger, url (a link to copy) and
-- keep (Escape does not answer it). The Modern window asks in its own style (UIConfirm.lua), Classic
-- with the game's popup. False when neither can be shown.
function UI.common.ask(which, q)
    if UI.askWindow then
        return UI.askWindow(which, q)
    end
    if not StaticPopupDialogs or not StaticPopup_Show then
        return false
    end
    local lines, about = { q.title }, q.item
    if about then
        lines[2] = about.name .. (about.detail and ": " .. about.detail or "")
    end
    lines[#lines + 1] = q.note
    StaticPopupDialogs[which] = {
        text = "%s",
        button1 = L(q.accept or "Close"),
        button2 = q.accept and L(q.cancel or "Cancel") or nil,
        OnAccept = q.onAccept,
        hasEditBox = q.url and 1 or nil,
        editBoxWidth = q.url and 320 or nil,
        OnShow = q.url and function(self, data)
            local box = rawget(self, "editBox") or rawget(self, "EditBox") or (self.GetEditBox and self:GetEditBox())
            if box then
                box:SetText(data or "")
                box:HighlightText()
                box:SetFocus()
            end
        end,
        EditBoxOnEnterPressed = function(self)
            self:GetParent():Hide()
        end,
        EditBoxOnEscapePressed = function(self)
            self:GetParent():Hide()
        end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = not q.keep,
    }
    StaticPopup_Show(which, table.concat(lines, "\n\n"), nil, q.url)
    return true
end

-- Takes a question away unanswered, when what it asks about no longer holds.
function UI.common.unask(which)
    local w = UI.confirmFrame
    if w and w:IsShown() and w.which == which then
        w.answer(false)
    elseif not UI.askWindow and StaticPopup_Hide then
        StaticPopup_Hide(which)
    end
end

-- Call it straight from the player's click, before anything is hidden: the game takes a reload from
-- nowhere else. A refused one raises no error, so a second later the chat says what to type; after
-- a reload that timer is gone.
function UI.common.reload()
    if not ReloadUI then
        return
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(1, function()
            F.Log.add("info", L("The game did not reload. Type /reload in the chat."), { chat = true })
        end)
    end
    ReloadUI()
end

-- Whether the last full scan can be sent to the community now. Not in the first seconds after a scan,
-- while its item records are packed: a reload then packs the rest in one go, with the game frozen.
function UI.common.canSendScan()
    return (F.Raw.fresh ~= nil or F.Raw.unsaved == true) and not F.Scan.busy() and not F.Scan.packing()
end

-- Settings, Scanning: the scan leaves the game only from here, after the player agreed to the reload
-- that writes the file Forever Flip Sync reads.
function UI.common.sendScan()
    local function blocked()
        if UI.common.canSendScan() and not F.Trade.busy() and not F.Mail.job then
            return false
        end
        F.Engine.notify("reload_busy")
        return true
    end
    if blocked() then
        return
    end
    local scan = F.Raw.fresh or F.Raw.saved()[1]
    UI.common.ask("FOREVERFLIP_SEND_SCAN", {
        title = L("Send your full scan to the community?"),
        item = {
            glyph = "upload",
            name = scan.scope,
            detail = UI.common.scanFacts(scan),
        },
        note = L(
            "The interface reloads now. Forever Flip Sync then takes the scan and puts it on GitHub under your account, where everyone can see it. Sync has to be running and signed in to GitHub."
        ),
        accept = "Reload and send",
        onAccept = function()
            if not blocked() and F.Raw.send() then
                UI.common.reload()
            end
        end,
    })
end

function UI.common.scanFacts(scan)
    return string.format(L("%s auctions"), UI.common.grouped(scan.count)) .. " • " .. UI.age(scan.at)
end

-- Imported site plans are refreshed from Sync, so Advisor removals are local hides keyed by the
-- site's stable plan and item IDs. The confirmation keeps a row click from changing the plan by
-- accident and gives both window styles the same cleanup behavior.
local ADVISOR_KINDS = { plan = "Plan", item = "Section of a plan", stock = "Stock", own = "Stock", row = "Row" }
local ADVISOR_NOTES = {
    row = "The row is only hidden. Settings > Data brings it back.",
    own = "These units no longer count as stock in Advisor and Analytics. Sales and the Journal stay. Settings > Data brings them back.",
}
function UI.confirmAdvisorDelete(kind, label, onAccept)
    return UI.common.ask("FOREVERFLIP_ADVISOR_DELETE", {
        title = L(kind == "own" and "Remove from stock?" or "Remove from Advisor?"),
        item = { glyph = "lightbulb", name = tostring(label), detail = L(ADVISOR_KINDS[kind] or "Row") },
        note = L(ADVISOR_NOTES[kind] or "It is only hidden in Advisor. Your stock and Journal stay as they are."),
        accept = "Remove",
        danger = true,
        onAccept = onAccept,
    })
end

-- The last tooltip line of a row Advisor can remove (Advisor.hideRow), or of an item in stock on By item.
function UI.advisorHint(row)
    local hint = rawget(row, "advisorHideTab") and "Right-click to remove this row from Advisor."
        or rawget(row, "statsStock") and "Right-click if you no longer have this item."
    if GameTooltip and hint then
        GameTooltip:AddLine(L(hint), 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end
end

-- By item: a right-click takes the stock of the row off the books, on every character the page shows.
-- A row without stock keeps the price history there.
function UI.common.bindStatsStock(row, s, scope)
    local held = s and s.stock > 0
    row.statsStock, row.advisorOwnStock = held and true or nil, held and s.key or nil
    row.advisorOwnScope, row.advisorStockName = scope, held and UI.shared.nameOf(s.key, nil, s.name) or nil
end

function UI.advisorRightClick(row)
    local plan, item = rawget(row, "advisorPlan"), rawget(row, "advisorItem")
    if plan and item then
        local label = rawget(row, "advisorItemName") or tostring(item.item or item)
        return UI.confirmAdvisorDelete("item", label, function()
            if F.Plans.removeItem(plan, item) then
                F.Advisor.cache.plan = nil
                F.Engine.notify("saved")
                UI.refresh()
            end
        end)
    elseif plan then
        local label = plan.title or plan.id
        return UI.confirmAdvisorDelete("plan", label, function()
            if F.Plans.removePlan(plan) then
                F.Advisor.cache.plan = nil
                F.Engine.notify("saved")
                UI.refresh()
            end
        end)
    elseif rawget(row, "advisorStockScope") and rawget(row, "advisorStockItem") then
        local label = rawget(row, "advisorStockName") or tostring(row.advisorStockItem)
        return UI.confirmAdvisorDelete("stock", label, function()
            if F.Plans.removeStock(row.advisorStockScope, row.advisorStockItem) then
                F.Engine.notify("saved")
                UI.refresh()
            end
        end)
    elseif rawget(row, "advisorHideTab") and rawget(row, "advisorHideRow") then
        local tab, e = row.advisorHideTab, row.advisorHideRow
        local label = row.name and row.name:GetText() or tostring(F.Advisor.rowId(tab, e))
        return UI.confirmAdvisorDelete("row", label, function()
            if F.Advisor.hideRow(tab, e) then
                F.Engine.notify("saved")
                UI.refresh()
            end
        end)
    elseif rawget(row, "advisorOwnStock") then
        -- The player's own stock: items sold or used where the addon did not see them.
        local key, scope = row.advisorOwnStock, rawget(row, "advisorOwnScope")
        local label = rawget(row, "advisorStockName") or key
        return UI.confirmAdvisorDelete("own", label, function()
            if F.Advisor.hideStock(key, scope) then
                F.Engine.notify("saved")
                UI.refresh()
            end
        end)
    end

    return false
end
F.UI = UI

-- The colours of the window, by meaning: every page paints with these, not with raw |cff codes,
-- so one meaning has one shade. good: profit, ready, the auction route; bad: loss, a problem;
-- gold: titles and things in progress; dim: secondary text; soft: indented detail lines; warn:
-- thin data, lost deposits; vendor and purple: the vendor and disenchant routes; info: a price or
-- a check the player asked for; head: a section heading in a tooltip.
UI.C = {
    good = "|cff90D87B",
    bad = "|cffFF9486",
    gold = "|cffB4B1FF",
    dim = "|cffB0B0B0",
    soft = "|cffB0B0B0",
    warn = "|cffFFCA71",
    vendor = "|cffFFCA71",
    purple = "|cffB4B1FF",
    info = "|cffB4B1FF",
    head = "|cffB4B1FF",
    rule = "|cff464646",
    white = "|cffEDEDED",
}
function UI.paint(kind, text)
    return UI.C[kind] .. tostring(text) .. "|r"
end
-- The sign of a loss (UITheme.lua).
function UI.common.minus()
    return UI.theme and UI.theme.minus() or "-"
end
-- The font of `from`. A game font brings a file for every alphabet and GetFont names only the one for the
-- client's language: set by that file, Ukrainian on an English client was drawn as empty squares.
function UI.common.copyFont(to, from)
    local file, size, flags = from:GetFont()
    local object = from:GetFontObject()
    if object then
        local own, height, style = object:GetFont()
        if own == file and math.abs(height - size) < 0.1 and (style or "") == (flags or "") then
            to:SetFontObject(object)
            return true
        end
    end
    return to:SetFont(file, size, flags or "")
end
-- What stands for a figure nobody has.
function UI.common.none()
    return UI.classic and "-" or "—"
end

-- The sell routes, one colour and name each: the Best columns, the item tooltip and Crafting.
UI.ROUTE = {
    auction = { UI.C.good, "AH" },
    vendor = { UI.C.vendor, "Vendor" },
    disenchant = { UI.C.purple, "Disenchant" },
    craft = { UI.C.good, "Craft" },
}

-- Good and bad are green and red, which many players cannot tell apart; Settings > Interface turns
-- them blue and orange. What they mark is always a word, a sign or a figure too, never a colour alone.
UI.common.APART = { good = "63B9FF", bad = "FF8142" }
function UI.common.paintMeanings()
    local C, apart = UI.C, F.db and F.db.settings.safeColors
    C.first = C.first or { good = C.good, bad = C.bad }
    local before = C.good
    for name, plain in pairs(C.first) do
        C[name] = apart and "|cff" .. UI.common.APART[name] or plain
    end
    for _, route in pairs(UI.ROUTE) do
        if route[1] == before then
            route[1] = C.good
        end
    end
    UI.tipCache = nil
end

-- Tooltip blocks that weigh options (the routes of an item, the moves on an own auction): each
-- option a head line, the chosen one marked with ">" and a green word after it, then its detail
-- indented in grey.
function UI.optionHead(best, color, label)
    return (best and "> " or "   ") .. color .. L(label) .. "|r"
end
function UI.optionMark(best, word)
    return best and ("  " .. UI.C.good .. L(word) .. "|r") or ""
end
function UI.optionDetail(s)
    -- Money ends its colour with |r: the grey is taken up again after each amount.
    return "      " .. UI.C.soft .. s:gsub("|r", "|r" .. UI.C.soft) .. "|r"
end

-- Words that can stand inside a sentence ("from scan", "at once") as the start of a line or a cell.
-- The Classic interface keeps them as they are.
function UI.sentence(words)
    if not UI.theme or type(words) ~= "string" then
        return words
    end
    local code = words:match("^|c%x%x%x%x%x%x%x%x") or ""
    local rest = words:sub(#code + 1)
    local first = rest:match("^[%z\1-\127\194-\244][\128-\191]*") or ""
    return code .. UI.theme.caps(first) .. rest:sub(#first + 1)
end

-- A share as a whole percent, rounded half up: one rule for every ROI, Sale chance and return shown.
function UI.pct(x)
    return F.Util.percent(x)
end
local percentages = {}
function UI.pctText(x)
    local n = UI.pct(x)
    if n < 0 or n > 100 then
        return string.format("%d%%", n)
    end
    percentages[n] = percentages[n] or string.format("%d%%", n)
    return percentages[n]
end
UI.common.pctText = UI.pctText

-- The services never reach into UI: they read what the window shows through Engine.screen and
-- select a row through Engine.emit("select", key).
local screen = {}
F.Engine.screenReader = function()
    local f = UI.frame
    screen.frame = f and true or false
    screen.shown = f and f.IsShown and f:IsShown() and true or false
    -- `covers`: our tab stands over the game's pages; the simple window beside them does not.
    screen.covers, screen.simple = screen.shown, false
    screen.allRoute, screen.housePage, screen.dealPointer, screen.onlyDeals = nil, nil, nil, nil
    -- More → another addon's page in our window (UIWindow's "other" view).
    screen.otherPage = UI.win and UI.win.view == "other" and UI.win.frame and UI.win.frame:IsShown() and true or nil
    if not screen.covers and UI.simpleScreen and UI.simpleScreen(screen) then
        return screen
    end
    local win = UI.win
    local page = win and win.view
    if (page == "buy" or page == "sell" or page == "mine") and win.frame and win.frame:IsShown() then
        screen.covers, screen.shown, screen.frame, screen.housePage = true, true, true, page
        screen.section, screen.filter, screen.selected = page, nil, nil
        screen.selectedAt, screen.buyHoverKey, screen.runOrder, screen.order = nil, nil, nil, nil
        screen.pointer = win.frame.IsMouseOver and win.frame:IsMouseOver() or false
        return screen
    end
    screen.allRoute = UI.allRoute
    screen.section, screen.filter, screen.selected = UI.section, UI.filter, UI.selected
    screen.selectedAt, screen.buyHoverKey, screen.runOrder = UI.selectedAt, UI.buyHoverKey, UI.runOrder
    screen.onlyDeals = screen.shown and UI.section == "deals" and UI.common.shownDeals() or nil
    if UI.section == "shop" then
        screen.selected = not UI.shopHidden and UI.shopSelected or nil
        screen.selectedAt, screen.buyHoverKey = UI.shopSelectedAt, nil
    end
    screen.order = UI.order
    -- The pointer over the window, its top bar (40 above) and edge included.
    screen.pointer = screen.shown and f.IsMouseOver and f:IsMouseOver(40, -10, -10, 10) and true or false
    -- The Deals footer (Ignore item ... Buy): a checked deal holds the scans only while the pointer
    -- is there, about to click. Over the list or the chart they go on (D.dealHolding).
    local bar = UI.dealBar
    screen.dealPointer = screen.pointer and bar and bar:IsVisible() and bar:IsMouseOver() and true or false
    return screen
end

-- The scan button of both windows. It stops a scan it started: it reads Stop scan while one runs.
function UI.scanClick()
    if F.Scan.busy() or F.Scan.wanted then
        F.Scan.stop(true)
        UI.refresh()
        return
    end
    if F.Sniper.stopQuick() then
        UI.refresh()
        return
    end
    -- During the full scan's 15-minute wait the button offers a quick scan (UIStatus says so).
    if (F.Scan.cooldown() > 0 or not F.Compat.caps.fullScan) and F.Sniper.startQuick() then
        UI.refresh()
        return
    end
    local ok, why = F.Scan.request()
    if not ok then
        F.Engine.notify(why)
    end
end

UI.common.scanClick = UI.scanClick

-- The scan as the next step of an empty page: its label and its click. Nothing while one runs or
-- cannot start: the scan button above says why. `full`: only a full scan would fill the page.
function UI.scanStep(full)
    if F.Scan.busy() or F.Scan.wanted or F.Scan.rebuilding() or F.Sniper.quick then
        return nil
    end
    if F.Compat.caps.fullScan and F.Scan.cooldown() <= 0 then
        return "Full scan", UI.scanClick
    elseif not full and F.Sniper.canQuick() then
        return "Quick scan", UI.scanClick
    end
end

-- And a page as the next step.
function UI.pageStep(label, page)
    return label, function()
        F.Engine.input()
        UI.show(page)
    end
end

-- Every bulk button (Check all, Post all, Post AH-worthy, Post next bought, Check prices, Answer
-- next, Cancel next undercut) works down its list as the player sorted it, top to bottom. A page's
-- list: the table that shows it, and the keys of one row (an item key; an auction's ID as well, for
-- the buttons that act per auction; a recipe's product and its materials).
local ORDER_TABLES = {
    sell = "sellTable",
    auctions = "auctionTable",
    undercuts = "undercutTable",
    shop = "shopTable",
    bids = "bidTable",
    mybids = "myBidTable",
    levelling = "levelBuyTable",
    crafting = "craftTable",
    journal = "lotTable",
}
local ORDER_KEYS = {
    auctions = function(a)
        return { a.key, a.auctionID }
    end,
    undercuts = function(plan)
        local a = plan.auction or {}
        return { a.key, a.auctionID }
    end,
    crafting = function(e)
        local keys = { e.out and F.AH.keyFor(e.out) }
        for _, m in ipairs(e.reagents or {}) do
            keys[#keys + 1] = F.AH.keyFor(m[1])
        end
        return keys
    end,
}
local orderCache = {}
local function rowID(scope, e)
    if scope == "levelling" then
        return e.item
    end
    if scope == "auctions" or scope == "mybids" then
        return e.auctionID or e.key
    end
    if scope == "undercuts" then
        local a = e.auction or e
        return a.auctionID or a.key
    end
    if scope == "crafting" then
        return e.id
    end
    if scope == "journal" and e.id then
        return tostring(e.owner or "") .. "/" .. e.id
    end
    return e.key
end

local function orderTable(scope)
    if scope == "transfer" then
        return UI.transferState and UI.transferState.table
    elseif scope == "levelling" and UI.levelling.view ~= "buy" then
        return UI.levelTable
    end
    return ORDER_TABLES[scope] and UI[ORDER_TABLES[scope]]
end

function UI.common.checkRows(scope)
    if scope == "deals" then
        return UI.dealSorted
    end
    local t = orderTable(scope)
    return t and t.sorted
end

-- Scrolls the table of a page to the first row `match` accepts.
function UI.common.revealRow(scope, match)
    local t = orderTable(scope)
    for i, e in ipairs(t and t.sorted or {}) do
        if match(e) then
            t.offset = i - 1
            UI.refresh()
            return
        end
    end
end

function UI.captureOrder(batch)
    if not batch or not batch.active then
        return
    end
    local scope = batch.scope
    local t = orderTable(scope)
    if not (t and t.sorted) then
        return
    end
    local rank = {}
    for i, e in ipairs(t.sorted) do
        local id = rowID(scope, e)
        if id and not rank[id] then
            rank[id] = i
        end
    end
    batch.tableOrder = { view = t, rank = rank, index = t.sortIndex, descending = t.descending }
end

function UI.batchRows(list, rank, scope)
    local ordered, extra, n = {}, {}, 0
    for _, e in ipairs(list) do
        local id = rowID(scope, e)
        local pos = id and rank[id]
        if pos and not ordered[pos] then
            ordered[pos] = e
            n = math.max(n, pos)
        else
            extra[#extra + 1] = e
        end
    end
    local used = 0
    for i = 1, n do
        if ordered[i] then
            used = used + 1
            if used ~= i then
                ordered[used], ordered[i] = ordered[i], nil
            end
        end
    end
    for i, e in ipairs(extra) do
        ordered[used + i] = e
    end
    return ordered
end
-- { [key] = row } of the list `name` (deals, sell, auctions, undercuts, shop, bids, crafting,
-- journal) as last drawn; nil before the page was drawn.
function UI.order(name)
    local list = UI.common.checkRows(name)
    if type(list) ~= "table" then
        return nil
    end
    local cached = orderCache[name]
    if cached and cached.list == list then
        return cached.rank
    end
    local rank, n = {}, 0
    local keysOf = ORDER_KEYS[name]
    for _, e in ipairs(list) do
        local keys = keysOf and keysOf(e) or { e.key }
        for i = 1, table.maxn(keys) do
            local k = keys[i]
            if k ~= nil and rank[k] == nil then
                n = n + 1
                rank[k] = n
            end
        end
    end
    orderCache[name] = { list = list, rank = rank }
    return rank
end
F.Engine.listen("select", function(key)
    UI.selected = key
end)

-- Left-aligned columns after the first (Status) stand this far in from their edge, as in the concept.
UI.LEFT_CELL_INSET = 10
-- The height of a button, as in the concept.
UI.BUTTON_HEIGHT = 22

local MESSAGES = {
    nothing_to_post = "Nothing bought for resale is waiting in the bags.",
    keep_point = "Point at an item in your bags or in a list first, then press the key.",
    key_refused = "The game did not take that key. Try another one.",
    click_needs_alt = "Hold Alt and click with the left or right button, or press a key.",
    click_is_the_games = "The left and right mouse buttons cannot be a shortcut here. Press a key or another button.",
    over_limits = "Your selling limits keep the rest in the bags. Approve once on the Selling page posts one anyway.",
    price_unknown = "No price for this item yet: type one, or press Check all.",
    nothing_undercut = "No undercut auction worth reposting. Press Check prices first.",
    bid_placed = "Bid placed. If nobody bids more, the item arrives by mail when the auction ends.",
    bid_won = "Auction won: the item is booked as stock.",
    bid_bought = "Bought out: the item arrives by mail.",
    nothing_to_bid = "That bid is no longer open.",
    hidden = "The item is hidden: it is no longer offered for sale.",
    unhidden = "The item is back in the list for sale.",
    kept = "Kept: merchants and the posting queues leave this item in your bags.",
    share_queued = "Sending the scan...",
    share_sent = "Scan sent.",
    share_declined = "Not sent: the scan is already there, or shared scans are not accepted.",
    share_no_answer = "Not sent: nobody answered. A scan this large needs Forever Flip 0x38 or newer on the other side.",
    share_no_player = "No player with that name is online. In WoW Forever write the surname too.",
    share_writing = "Writing the scan as text. It opens when it is ready.",
    share_reading = "Reading the shared scan. A message says when its prices are in.",
    share_received = "A shared scan was added to the price history.",
    share_invalid = "This text is not a Forever Flip scan.",
    share_too_large = "The scan is too large to share: receivers take at most 5000 parts.",
    other_realm = "The shared scan is from another realm.",
    old = "The shared scan is more than 7 days old.",
    duplicate = "This scan is already in the history.",
    no_guild = "You are not in a guild.",
    no_channel = "Join the realm channel in Scanning and try again.",
    share_name = "Enter a player name. In WoW Forever include the surname.",
    share_changed = "The scan changed. Try again to share the latest prices.",
    no_group = "You are not in a group.",
    no_scan = "Make a full scan first.",
    combat = "Key bindings cannot change in combat.",
    unknown_item = "Unknown item. Shift-click its link, or type its name or item ID at the auction house.",
    looking = "Looking the item up on the auction house...",
    not_listed = "Nobody sells an item of that name now. Shift-click its link, or type its item ID.",
    checking = "Reading the current prices of the items to post (one per second); press again to post the next one.",
    mail_done = "Auction mail taken.",
    mail_closed = "The mailbox was closed.",
    reload_busy = "A scan, a purchase or the mail is still running. Try again when it is done.",
    mail_full = "Nothing was attached: the letter is full, or you hold an item.",
    bags_full = "The bags are full.",
    scan_done = "Full scan processed.",
    scan_empty = "The server answered the full scan with an empty list: it sends one list per 15 minutes, counted from the last call (by this or another addon, or another character of the account), and refuses calls in between. The Full scan button counts down to the next one; Quick scan reads the lowest prices meanwhile.",
    quick_done = "Quick scan done: the lowest prices of the whole house are read and the deals your filters show are checked. The full scan is still needed for quantities and sales.",
    quick_partial = "Quick scan incomplete. Some auction results were unreadable. The prices and deals found are kept.",
    quick_timeout = "The quick scan took over 3 minutes and was stopped: the server answers slowly. What it read is kept.",
    quick_stopped = "Quick scan stopped. What it read is kept.",
    scan_timeout = "The server sent no full scan in 10 minutes (it is busy, or another addon or character of the account used the 15-minute window). The next try waits 5 minutes longer for each call left unanswered: an earlier call would start the server's wait again.",
    scan_unsettled = "The full scan list kept changing for 5 minutes and was not read. Next try 15 minutes after this one.",
    scan_partial = "The server sent only a part of the full scan list and stopped. A part is not used (its missing lots would read as bought): the deals and sales of the last complete scan stay. Next try 15 minutes after this one.",
    scan_refused = "The server refused the full scan (internal auction error). Try again when the 15 minutes are over.",
    scan_dropped = "The server threw the full scan request away (too many requests). Next try in 10 seconds.",
    sync_retry = "Sync paused after a stalled phase. It will retry on the next login.",
    stopped = "Stopped: no check, scan or sale is running now.",
    scan_paused = "The auction house closed while waiting for the full scan: the wait goes on when you open it again.",
    scan_paused_reading = "The auction house closed during the full scan: it is read again when you open it.",
    scan_resumed = "Waiting again for the full scan sent before.",
    scan_other = "Another addon started a full scan, so the next one is possible in 15 minutes. Quick scan works meanwhile.",
    scan_other_read = "Reading the full scan another addon asked for.",
    scan_stopped = "Full scan stopped. The server allows the next one 15 minutes after this one started.",
    quote_ready = "Price confirmed. Press Confirm purchase.",
    price_changed = "The price changed. The deal is checked again.",
    quote_expired = "The price offer expired. Press Buy again.",
    mail_stuck = "The game kept refusing an auction mail, so it stays in the mailbox. The rest is taken.",
    mail_unique = "Auction mail taken, except for items you can't carry any more of.",
    requote = "The price offer was about to expire; a new one was asked. Press Confirm when it arrives.",
    nothing_to_fight = "No undercut auction is worth answering now.",
    fight_gone = "The buy out ended: nobody sells below your price any more.",
    fight_switched = "The other buy out stopped. Nothing more of it is bought.",
    bought = "Purchase recorded.",
    bought_more = "Bought one lot. The resale price counts on the other cheap lots too: press Buy again.",
    buy_failed = "The auction house reported a purchase failure. The deal is checked again.",
    buy_failed_paid = "The auction house reported a failure, but the money is gone. Check your mail before buying again; the purchase waits in the Journal.",
    buy_ambiguous = "The auction house threw a request away, perhaps this purchase. Wait for its answer before buying again.",
    buy_unknown = "No answer from the auction house. Settle the purchase in the Journal.",
    buy_busy = "The auction house takes about two requests a second and is busy with one. You will see here when to press Buy again.",
    buy_recheck = "Another item was searched since this lot was read, and the auction house would not sell it: reading it again. Press Buy once more.",
    buy_no_answer = "No answer to the purchase in 30 seconds (no money spent yet). If the money leaves later it is booked then; check before buying the same lot again.",
    bought_late = "The purchase went through after all: booked now.",
    posted = "Auction created.",
    post_sent = "Posting... waiting for the auction house to confirm.",
    buy_dropped = "The auction house threw the purchase away (too many messages): press Buy again.",
    post_busy = "The auction house takes about two requests a second and is busy with one. You will see here when to press again.",
    way_free = "The auction house is free: press again now.",
    post_dropped = "The auction house threw the post away (too many messages): press again.",
    post_unconfirmed = "The auction house did not confirm the post: check My auctions, then press again.",
    post_partial_unconfirmed = "Only part of the post was confirmed: check My auctions before retrying.",
    post_unavailable = "Posting unavailable. Try the standard auction window.",
    post_rejected = "Post rejected. Check the price and quantity.",
    bag_changed = "The selected bag slot changed. Select the item again before posting.",
    restricted = "The game does not let addons post, buy or cancel right now (combat, a boss, a keystone or a PvP match). Try again once it ends.",
    post_restricted = 'The auction house reported "That action is currently restricted" while posting. Check your auctions before retrying. Type /ff diag for details.',
    craft_nothing = "Nothing to buy: the plan holds no craft, or the bags already hold its materials.",
    open_merchant = "Open a merchant: Forever Flip's button there sells the junk.",
    not_in_bags = "That item is not in your bags (on auction, in the bank or hidden).",
    sell_concealed = "Settings > Selling > Visibility keeps that item out of For sale.",
    materials_bought = "You bought all the missing materials.",
    over_cap = "That is more than the limit you set for this auction on My bids.",
    post_changed = "The price or the quantity of this post changed. Look at it again, then click.",
    bag_locked = "The game is still moving this item. Click again in a moment.",
    bid_changed = "The next bid went up. Look at the new amount, then press again.",
    carry_limit = "You can't carry that many of this item now. The deal is checked again.",
    post_refused = "The auction house refused the post (the game said why). The item is skipped until the auction house is opened again.",
    sold = "Sale recorded.",
    verify_first = "Checking the current price first...",
    no_money = "Not enough money.",
    busy = "Wait for the current action.",
    scan_queued = "The full scan starts as soon as the current check ends.",
    scan_cancelled = "Queued full scan cancelled.",
    scan_ambiguous = "The auction house threw a request away, perhaps the full scan. Waiting for its answer.",
    rebuilding = "Forever Flip is rebuilding its sales statistics from the kept scans: a full scan waits until it ends.",
    closed = "Open the auction house.",
    cooldown = "A full scan is allowed once per 15 minutes.",
    unavailable = "This game client offers no full scan of the auction house.",
    throttled = "The auction house is busy. Try again in a moment.",
    error = "The game refused the action.",
    values = "Check the quantity and the price.",
    not_number = "Nothing was saved: the box marked red holds a value it does not take.",
    settings_imported = "Settings imported.",
    saved_old_scan = "Saved. Prices of the last scan are no longer in memory: run a Full scan to find deals the old limits left out.",
    confirm = "The game asks for a confirmation: press Post again.",
    cancelled = "Auction cancelled. The item comes back by mail; the deposit is lost.",
    spend_limit = "This is over your spending limits. See Settings > Profile > Spending limits.",
    no_deal = "No deal to buy right now.",
    review_only = "Review only",
    run_done = "Buy first: nothing left to buy. Sell the items at any merchant (Sell all there).",
    run_done_disenchant = "Buy first: nothing left to buy. Take the items from the mailbox, then press Disenchant bought under the profession book.",
    run_checking = "Checking the current price first: press again when it is ready.",
    bought_elsewhere = "A purchase made outside Forever Flip was booked from its mail.",
    older_lot = "An older purchase of this item is still open: mark that one first (sales are booked oldest first).",
}

-- Widgets
local function text(parent, font)
    font = font or "GameFontHighlightSmall"
    if UI.theme then
        font = UI.theme.fontName(font)
    end
    local t = parent:CreateFontString(nil, "OVERLAY", font)
    t:SetJustifyH("LEFT")
    return t
end

-- Widens a button whose label does not fit `width`. The game lets a button's text spill past its
-- frame and never cuts it, so a longer translation ran out of a right-anchored button and off the
-- window (the Ukrainian "Sell gear I can't use" needs about 210 px against 180). The text is
-- measured once the button has a font; without one the label's own length is the fallback.
function UI.fitButton(b, width)
    local function fit()
        if b.resetLabel then
            b:resetLabel() -- measured in the normal font, unclipped
        end
        local fs = b.GetFontString and b:GetFontString()
        local caption = (b.GetText and b:GetText()) or ""
        -- GetStringWidth is clipped to the font string's width once one has been set (the frame
        -- grows, the string does not): the unbounded measure is the one that answers the question.
        local need
        if fs and fs.GetUnboundedStringWidth then
            need = fs:GetUnboundedStringWidth()
        elseif fs and fs.GetStringWidth then
            need = fs:GetStringWidth()
        end
        if not need or need <= 0 then
            need = #caption * 7 -- letterfont: about 7 px a character, one line
        end
        local least, pad = rawget(b, "minWidth") or width or 0, rawget(b, "labelPad") or 20
        b:SetSize(math.max(least, math.ceil(need) + pad), b.labelHeight or UI.BUTTON_HEIGHT)
        if b.fitLabel then
            b:fitLabel() -- the label in the grown button: back to the normal font if it fits now
        end
    end
    fit()
    -- A label set later (the counts of the merchant buttons) is measured then.
    b.fitWidth = fit
    return b
end

-- A label set after the button was laid out ("Rebuilding sales statistics...", "Post AH-worthy
-- (24)", "Buy (2 clicks)") cannot widen the button without pushing its neighbours, so it ran past
-- the frame. Every later label is measured against the button's own width: one that does not fit
-- takes the small font, and one that still does not fit is cut with "..." and shown whole on hover.
-- The wrapper sits on our own button only; the game's frames are never touched.
local SMALL = { "GameFontNormalSmall", "GameFontHighlightSmall", "GameFontDisableSmall" }
local NORMAL = { "GameFontNormal", "GameFontHighlight", "GameFontDisable" }
function UI.labelWidth(b)
    local fs = b.GetFontString and b:GetFontString()
    local need = fs and fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()
    if not need or need <= 0 then
        need = fs and fs.GetStringWidth and fs:GetStringWidth()
    end
    if not need or need <= 0 then
        need = #((b.GetText and b:GetText()) or "") * 7
    end
    return need, fs
end
local function fonts(b, set)
    local theme = UI.theme
    local function pick(name)
        return _G[theme and theme.fontName(name) or name]
    end
    local normal, highlight, disabled = pick(set[1]), pick(set[2]), pick(set[3])
    if theme and UI.ffButtonFonts then
        -- A themed button keeps the face of its variant; only the size is the label's to change.
        normal, highlight, disabled = UI.ffButtonFonts(b, normal, highlight, disabled)
    end
    if normal and b.SetNormalFontObject then
        b:SetNormalFontObject(normal)
        b:SetHighlightFontObject(highlight or normal)
        b:SetDisabledFontObject(disabled or normal)
    end
end
function UI.keepLabelInside(b)
    -- b.smallLabel: a button that sits among the game's own (the merchant's) keeps the small font.
    b.resetLabel = function(self)
        fonts(self, rawget(self, "smallLabel") and SMALL or NORMAL)
        local fs = self.GetFontString and self:GetFontString()
        if fs and fs.SetWidth then
            fs:SetWidth(0) -- unbounded again, so the measure is the label's own
        end
        self.labelCut = nil
    end
    b.fitLabel = function(self)
        local width = (self.GetWidth and self:GetWidth()) or 0
        if width <= 0 then
            return
        end
        -- A choice in a tight group says how little stands beside its caption (labelPad).
        local room = width - math.min(14, (rawget(self, "labelPad") or 20) - 2)
        self:resetLabel()
        if UI.labelWidth(self) > room then
            fonts(self, SMALL)
            local need, fs = UI.labelWidth(self)
            if need > room and fs and fs.SetWidth then
                if fs.SetWordWrap then
                    fs:SetWordWrap(false)
                end
                fs:SetWidth(room)
                self.labelCut = (self.GetText and self:GetText()) or ""
            end
        end
        if self.labelCut and not self.labelTip then
            -- The whole label on hover, unless the button already explains itself.
            self.labelTip = true
            self:HookScript("OnEnter", function(own)
                if own.labelCut and not GameTooltip:IsOwned(own) then
                    GameTooltip:SetOwner(own, "ANCHOR_TOP")
                    GameTooltip:SetText(own.labelCut, 1, 1, 1, 1, true)
                    UI.tipShow(GameTooltip)
                end
            end)
            self:HookScript("OnLeave", function(own)
                if GameTooltip:IsOwned(own) then
                    GameTooltip:Hide()
                end
            end)
        end
    end
    local setText = b.SetText
    b.SetText = function(self, value)
        setText(self, value)
        self:fitLabel()
    end
end

local function button(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 110, UI.BUTTON_HEIGHT)
    b:SetText(L(label))
    -- A label longer than the width would run out of the button: with a right-anchored button it
    -- ran off the window (the Ukrainian "Sell gear I can't use" is 30 letters against 180 px). The
    -- button takes the wider of the two, so a translation never overflows.
    UI.fitButton(b, width or 110)
    UI.keepLabelInside(b)
    b:SetScript("OnClick", function(self, ...)
        F.Engine.input()
        return F.Log.action("click " .. tostring(self:GetText() or label), onClick, self, ...)
    end)
    return UI.skin("button", b, nil, label)
end

local function editbox(parent, width)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(width or 80, 20)
    e:SetAutoFocus(false)
    e:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    e:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    UI.padBox(e)
    return UI.skin("editbox", e)
end

-- Compact rows keep the full category tree above the scan summary.
local NAV_WIDTH, NAV_HEIGHT, NAV_STEP = 189, 38.6, 38.6
local NAV_X, NAV_Y = 0, 0

-- A cell of a table row with a tooltip of its own: it takes the hover only, so a click on it still
-- selects the row under it (EnableMouse took the clicks too, and a row could not be picked through
-- its Best or Note cell). Every tooltip region inside a row goes through here.
function UI.hoverOnly(region)
    if region.EnableMouseMotion then
        region:EnableMouseMotion(true)
    elseif region.EnableMouse then
        region:EnableMouse(true)
    end
    if region.SetMouseClickEnabled then
        region:SetMouseClickEnabled(false)
    end
    if region.SetPropagateMouseClicks then
        region:SetPropagateMouseClicks(true)
    end
end

-- A tooltip line of a label and a value. A double line never wraps, so a long one (a long
-- recommendation, Ukrainian text) widened the tooltip past the screen and every wrapped line with
-- it: past UI.TIP_PAIR_MAX letters it becomes one wrapped line, the value after the label.
UI.TIP_PAIR_MAX = 60
-- Letters as shown: colour codes are not shown, and a coin icon (|T...|t) takes about two.
local function letters(s)
    s = tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  ")
    return select(2, s:gsub("[^\128-\191]", ""))
end
function UI.tipPair(tip, left, right, lr, lg, lb, rr, rg, rb)
    right = right or ""
    if letters(left) + letters(right) <= UI.TIP_PAIR_MAX then
        tip:AddDoubleLine(left, right, lr, lg, lb, rr or 1, rg or 1, rb or 1)
    else
        tip:AddLine(left .. (right ~= "" and ("  " .. UI.C.white .. right .. "|r") or ""), lr, lg, lb, true)
    end
end

-- The tooltip of a frame: a gold title and a white body (no title: the body alone), to the right
-- unless `anchor` says otherwise. Every fixed explanation on a button, a box or a column header
-- goes through here, so they all look alike.
-- `title` and `body`: the text, or a function that gives it when the pointer comes.
local function tipText(v)
    return L(type(v) == "function" and v() or v)
end
UI.common.tipText = tipText

function UI.tip(frame, title, body, anchor)
    frame:SetScript("OnEnter", function(self)
        local list = UI.popup -- open on this field, its choices would be under the hint
        if GameTooltip and not (list and list.owner == self and list:IsShown()) then
            GameTooltip:SetOwner(self, anchor or "ANCHOR_RIGHT")
            if title then
                GameTooltip:SetText(tipText(title), 1, 0.82, 0, 1, true)
                GameTooltip:AddLine(tipText(body), 1, 1, 1, true)
            else
                GameTooltip:SetText(tipText(body), 1, 1, 1, 1, true)
            end
            UI.tipShow(GameTooltip)
        end
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

-- A page few have tried yet says so on its entry: NEW beside the caption and, under the pointer, why.
function UI.common.newTip(row)
    row:HookScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L("Farm is new"), 1, 0.82, 0, 1, true)
            GameTooltip:AddLine(
                L("Mistakes are possible here, because much of it has not been tested in the game yet."),
                1,
                1,
                1,
                true
            )
            UI.tipShow(GameTooltip)
        end
    end)
    row:HookScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
end

-- NEW on a plate. In a menu it stands at the right edge, on a tab (`tab`) after the caption, which makes room for it.
function UI.common.newPlate(row, tab)
    local word = text(row, "GameFontHighlightSmall")
    word:SetText(L("NEW"))
    local T = UI.theme
    if T then
        word:SetFontObject(T.mono("ForeverFlipNew", 10, T.rgb.panel) or T.fontObject("GameFontHighlightSmall"))
        T.box(row, "ARTWORK", 3, "badge-on", word, 14, 5)
    else
        local plate = row:CreateTexture(nil, "ARTWORK", nil, 3)
        plate:SetColorTexture(0.1, 0.42, 0.12, 1)
        plate:SetPoint("TOPLEFT", word, "TOPLEFT", -4, 2)
        plate:SetPoint("BOTTOMRIGHT", word, "BOTTOMRIGHT", 4, -2)
    end
    if not tab then
        word:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        return
    end
    local wide = tonumber((word:GetStringWidth())) or 0
    row.extra = (wide > 0 and wide or 24) + 16
    local icon, lift = rawget(row, "icon") and 9.2 or 0, T and T.TEXT_LIFT or 0 -- as UI.viewTab has it
    row.label:SetPoint("CENTER", row, "CENTER", icon - row.extra / 2, lift)
    word:SetPoint("LEFT", row.label, "RIGHT", 10, 0)
end

local function menuRoute(row)
    if rawget(row, "isSub") then
        return row.id
    end
    local group = row.group
    return group.current or group.pages[1][1]
end

local function menuEntered(row)
    local id = menuRoute(row):match("^%a+")
    local page = UI.pages and UI.pages[id]
    if not page or page.ffPageReady or not (C_Timer and C_Timer.After) then
        return
    end
    -- Prepare just the page under the pointer. A pass over the menu must not build every page.
    local request = { row = row }
    UI.hoverPage = request
    C_Timer.After(0.25, function()
        if UI.hoverPage ~= request then
            return
        end
        UI.hoverPage = nil
        if page.ffPageReady or not row:IsVisible() or not row:IsMouseOver() then
            return
        end
        local E = F.Engine
        if
            UI.win.view == "codex"
            and E.frameMs
            and E.frameMs < 18
            and (E.lastUpdateMs or 0) < 2
            and not (UI.pendingMenu or UI.materialRun or UI.capturing or E.interacting() or F.Compat.combatLockdown())
            and not (F.Scan.busy() or F.Raw.job or F.Sniper.quick or F.Sniper.inFlight())
            and not (F.Deals.busy() or F.Deals.search or F.Deals.pending() or F.Trade.busy() or F.Trade.postingNow())
        then
            E.try("prepare page", UI.ensurePage, id)
        end
    end)
end

local function menuLeft(row)
    if UI.hoverPage and UI.hoverPage.row == row then
        UI.hoverPage = nil
    end
end

function UI.cancelNavigation()
    UI.pendingMenu, UI.hoverPage = nil, nil
end
F.Engine.listen("input", UI.cancelNavigation)

-- A hidden search box must not keep typing focus. Leave chat and other addons' boxes alone.
local function releaseFocus()
    local focus = GetCurrentKeyBoardFocus()
    local parent = focus
    while parent and parent ~= UIParent do
        if parent == UI.frame then
            focus:ClearFocus()
            return
        end
        if not parent.GetParent or parent.IsForbidden and parent:IsForbidden() then
            return
        end
        parent = parent:GetParent()
    end
end

function UI.clearPageFocus()
    if GetCurrentKeyBoardFocus then
        -- A foreign edit box may be inaccessible. Its state never blocks our navigation.
        pcall(releaseFocus)
    end
end

-- Only menu clicks can wait for the next frame. A direct UI.show, an open quote or an action
-- that reads the new page immediately must finish in the caller's turn.
local function menuClick(row)
    UI.win.stopTransition()
    UI.hoverPage = nil
    local id = menuRoute(row)
    if not (C_Timer and C_Timer.After) or UI.capturing or UI.materialRun or F.Trade.op or F.Trade.run then
        UI.show(id)
        return
    end
    if UI.pendingMenu then
        UI.pendingMenu.id = id
        return
    end
    local request = { id = id }
    UI.pendingMenu = request
    local function open()
        if UI.pendingMenu ~= request then
            return
        end
        local ready = UI.frame:IsVisible()
            and UI.win.view == "codex"
            and not (UI.capturing or UI.materialRun or F.Trade.busy())
        if ready then
            F.Engine.try("menu", UI.prepare, request, UI.preparePage(request.id), UI.PREPARE_OPEN_MS)
            if request.job then
                C_Timer.After(0, open)
                return
            end
        end
        UI.pendingMenu = nil
        if ready then
            F.Trade.prepared = request.done
            F.Engine.try("menu", UI.show, request.id)
            F.Trade.prepared = nil
        end
    end
    C_Timer.After(0, open)
end

local function category(parent, label, sub)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(NAV_WIDTH, NAV_HEIGHT)
    row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
    row.selected = row:CreateTexture(nil, "ARTWORK")
    row.selected:Hide()
    local t = text(row, "GameFontNormalSmall")
    t:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    t:SetJustifyH("LEFT")
    t:SetText(L(label))
    row.label = t
    row.isSub = sub or nil
    UI.theme.nav(row)
    t:SetPoint("LEFT", row, "LEFT", 12, 0)
    row:SetScript("OnEnter", menuEntered)
    row:SetScript("OnLeave", menuLeft)
    row:SetScript("OnClick", function()
        F.Log.action("menu " .. tostring(label), menuClick, row)
    end)
    return row
end

local function nativeTexture(frame, kind)
    local field = rawget(frame, kind .. "Texture")
    if type(field) == "table" and field.GetTexture then
        return field
    end
    local get = frame["Get" .. kind .. "Texture"]
    if type(get) == "function" then
        local ok, t = pcall(get, frame)
        if ok and type(t) == "table" then
            return t
        end
    end
end

local function nativeCategoryButton()
    local list = AuctionHouseFrame and rawget(AuctionHouseFrame, "CategoriesList")
    if type(list) ~= "table" then
        return nil, nil
    end
    local box = rawget(list, "ScrollBox")
    local target = type(box) == "table" and rawget(box, "ScrollTarget") or nil
    if not target or not target.GetChildren then
        return nil, list
    end
    for _, child in ipairs({ target:GetChildren() }) do
        if nativeTexture(child, "Normal") then
            return child, list
        end
    end
    return nil, list
end

local function describeTexture(t)
    if not t or not t.GetTexture then
        return "none"
    end
    local parts = {}
    local atlas = t.GetAtlas and t:GetAtlas()
    parts[#parts + 1] = atlas and ("atlas " .. tostring(atlas)) or ("file " .. tostring(t:GetTexture()))
    if t.GetTexCoord then
        local c = { t:GetTexCoord() }
        for i, v in ipairs(c) do
            c[i] = string.format("%.3f", tonumber(v) or 0)
        end
        parts[#parts + 1] = "coords " .. table.concat(c, ",")
    end
    if t.GetDrawLayer then
        local layer, sub = t:GetDrawLayer()
        parts[#parts + 1] = "layer " .. tostring(layer) .. ":" .. tostring(sub)
    end
    if t.GetVertexColor then
        local r, g, b, a = t:GetVertexColor()
        parts[#parts + 1] = string.format(
            "color %.2f,%.2f,%.2f,%.2f",
            tonumber(r) or 1,
            tonumber(g) or 1,
            tonumber(b) or 1,
            tonumber(a) or 1
        )
    end
    if t.GetSize then
        local w, h = t:GetSize()
        parts[#parts + 1] = string.format("size %.0fx%.0f", tonumber(w) or 0, tonumber(h) or 0)
    end
    if t.IsShown then
        parts[#parts + 1] = t:IsShown() and "shown" or "hidden"
    end
    return table.concat(parts, "; ")
end

function UI.lookReport()
    local out = {}
    local native, list = nativeCategoryButton()
    out[#out + 1] = "category list: " .. tostring(list ~= nil) .. ", button: " .. tostring(native ~= nil)
    if list and not native then
        local box = rawget(list, "ScrollBox")
        local target = type(box) == "table" and rawget(box, "ScrollTarget") or nil
        local kinds = {}
        local children = target and target.GetChildren and { target:GetChildren() } or {}
        for _, child in ipairs(children) do
            local keys = {}
            for k, v in pairs(child) do
                if type(k) == "string" and type(v) == "table" then
                    keys[#keys + 1] = k
                end
            end
            kinds[#kinds + 1] = tostring(child.GetObjectType and child:GetObjectType())
                .. "{"
                .. table.concat(keys, ",")
                .. "}"
            if #kinds >= 2 then
                break
            end
        end
        out[#out + 1] = "list elements: " .. table.concat(kinds, " ")
    end
    if native then
        local w, h = native:GetSize()
        out[#out + 1] = string.format(
            "button size %.0fx%.0f, type %s",
            w or 0,
            h or 0,
            tostring(native.GetObjectType and native:GetObjectType())
        )
        out[#out + 1] = "normal: " .. describeTexture(nativeTexture(native, "Normal"))
        out[#out + 1] = "highlight: " .. describeTexture(nativeTexture(native, "Highlight"))
        out[#out + 1] = "selected: " .. describeTexture(nativeTexture(native, "Selected"))
        for i, region in ipairs({ native:GetRegions() }) do
            local kind = region.GetObjectType and region:GetObjectType()
            if kind == "Texture" then
                out[#out + 1] = "region "
                    .. i
                    .. " "
                    .. tostring(region.GetDebugName and region:GetDebugName() or "")
                    .. ": "
                    .. describeTexture(region)
            elseif kind == "FontString" then
                local path, size, flags = region:GetFont()
                local r, g, b = region:GetTextColor()
                out[#out + 1] = string.format(
                    "region %d text '%s': font %s %s %s, color %.2f,%.2f,%.2f",
                    i,
                    tostring(region:GetText()),
                    tostring(path),
                    tostring(size),
                    tostring(flags),
                    tonumber(r) or 1,
                    tonumber(g) or 1,
                    tonumber(b) or 1
                )
            end
        end
    end
    local ours = UI.categories and UI.categories[1]
    if ours then
        local w, h = ours:GetSize()
        out[#out + 1] = string.format("Forever Flip button size %.0fx%.0f", tonumber(w) or 0, tonumber(h) or 0)
        out[#out + 1] = "Forever Flip selection: " .. describeTexture(ours.selected)
    end
    return out
end

-- A placeholder while the client is still loading an item texture. Real item
-- artwork always takes precedence over the bundled category glyphs.
local glyphs = {
    { "tooth", "tooth" },
    { "fang", "tooth" },
    { "cloth", "cloth" },
    { "thread", "cloth" },
    { "dust", "dust" },
    { "oil", "oil" },
    { "stone", "stone" },
    { "magnetite", "stone" },
    { "belt", "belt" },
    { "potion", "potion" },
    { "hide", "hide" },
    { "leather", "hide" },
    { "pelt", "hide" },
    { "bar", "bar" },
    { "gloves", "glove" },
    { "leggings", "glove" },
    { "herb", "herb" },
    { "bloom", "herb" },
    { "thistle", "herb" },
    { "sword", "sword" },
    { "hearthstone", "hearth" },
}
local function icon(id)
    local file = F.Compat.itemIcon(id)
    if not id or file and file ~= 0 and file ~= "" and file ~= 134400 then
        return file
    end
    local name = string.lower(U.itemInfo(id) or "")
    local glyph = "ore"
    for _, pair in ipairs(glyphs) do
        if name:find(pair[1], 1, true) then
            glyph = pair[2]
            break
        end
    end
    return "Interface\\AddOns\\ForeverFlip\\Media\\Codex-goods-" .. glyph
end

-- The last name a row showed, per key. While a quick scan checks its finds the client drops items
-- from its cache and loads them again: their names were "item:12047" for a moment, then came back.
UI.shownNames = {}
UI.common.NAME_KEEP = 4000
local nameTables, nameCount = setmetatable({}, { __mode = "k" }), 0
local namesSince

function UI.common.iconCount()
    local count = 0
    for t in pairs(nameTables) do
        for _, row in ipairs(t.rows) do
            if rawget(row, "ffTexture") then
                count = count + 1
            end
        end
    end
    return count
end

-- Sorting by name can visit every item in the house. When the cache fills, keep the names
-- still on screen so a scan cannot turn those rows back into item numbers.
local function keepShownNames()
    local old = UI.shownNames
    namesSince = nil
    UI.shownNames, nameCount = {}, 0
    local function keep(key)
        if old[key] and not UI.shownNames[key] then
            UI.shownNames[key], nameCount = old[key], nameCount + 1
        end
    end
    keep(UI.selected)
    if UI.rowTip and GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(UI.rowTip.owner) then
        keep(UI.rowTip.key)
    end
    if UI.simple then
        nameTables[UI.simple] = true
    end
    for t in pairs(nameTables) do
        for _, row in ipairs(t.rows) do
            local key = rawget(row, "key")
            if old[key] and row:IsVisible() then
                keep(key)
            end
        end
    end
end

local function nameSample(hit)
    local at = F.Engine.clock()
    F.Log.cache("names", hit, nameCount, namesSince and at - namesSince)
    namesSince = namesSince or at
end

function UI.common.cachedName(key)
    local name = UI.shownNames[key]
    if F.db and F.db.settings and F.db.settings.dev and F.Log.dev() then
        nameSample(name ~= nil)
    end
    return name
end

local function rememberName(key, name)
    if not key then
        return name
    end
    local previous = UI.shownNames[key]
    if not previous then
        if nameCount >= UI.common.NAME_KEEP then
            keepShownNames()
        end
        if nameCount >= UI.common.NAME_KEEP then
            return name
        end
        nameCount = nameCount + 1
    end
    if F.db and F.db.settings and F.db.settings.dev and F.Log.dev() then
        nameSample(previous == name)
    end
    UI.shownNames[key] = name
    return name
end
UI.common.rememberName = rememberName

-- The words of a gear row without its own link: the item's name alone drops the ending ("of the Eagle").
-- The key holds the whole name in small letters, and some saved names were taken from it.
local function gearWords(item, name, stored)
    if stored and stored ~= item.name then
        return stored
    end
    local small = U.keyName(name)
    if item.name:sub(1, #small) ~= small then
        return stored or name
    end
    local ending = item.name:sub(#small + 1)
    if ending:find("^ of ") then
        ending = ending:gsub("[a-z]+", function(word)
            return word ~= "of" and word ~= "the" and word:gsub("^%l", string.upper) or word
        end)
    end
    return name .. ending
end

-- Retail sells one piece at many item levels, so its name is followed by the level: "Oilskin Vest (610)".
local function withLevel(key, shown)
    local level = U.levelOf(key)
    if not level or shown:find("(" .. level .. ")", 1, true) then
        return shown
    end
    local words, count = shown:gsub("%]|h", " (" .. level .. ")]|h", 1)
    return count > 0 and words or shown .. " (" .. level .. ")"
end
UI.common.withLevel = withLevel

-- Names come from the client, in its language: a link or a name saved by an earlier session (the
-- journal, the shopping list, recipes) may be in another one, and showed Russian names on an English
-- client. `stored` is used only while the client has not loaded the item.
local function nameOf(key, link, stored)
    -- A stored link is asked again: the client answers with its own words, the suffix kept.
    if U.linkName(link) then
        local _, live = U.itemInfo(link)
        if U.linkName(live) then
            return rememberName(key, withLevel(key, live))
        end
        return rememberName(key, withLevel(key, link))
    end
    local item = U.parseKey(key)
    if item then
        stored = U.realName(stored, key)
        local name, itemLink = U.itemInfo(item.id)
        local found = U.linkName(itemLink) and itemLink or name
        if found and found ~= "" then
            if item.level then
                found = withLevel(key, found)
            elseif item.kind == "gear" then
                local words = gearWords(item, name, stored)
                -- The item's link brings the colour of its quality.
                found = found:gsub("|h%[.-%]|h", function()
                    return "|h[" .. words .. "]|h"
                end)
            end
            return rememberName(key, found)
        end
        -- Not loaded yet (Between houses lists items never seen here): asked for, the next
        -- refresh names it.
        if F.AH.requestItem then
            F.AH.requestItem(item.id, true)
        end
        return UI.common.cachedName(key) or stored or ("item:" .. item.id)
    end
    return stored or key
end

-- The past days of a Retail price pack come from AzerothAuctions, which asks to be named with its address wherever
-- they are shown. Nil when none of the chart's points (Market.rangePrices), from number `first` on, is one of them.
function UI.common.pastCredit(points, first)
    for i = math.max(1, first or 1), #points do
        if points[i].filled then
            return string.format(L("Data: %s"), "AzerothAuctions (azerothauctions.com)")
        end
    end
end

-- The game's tooltip of a row that has no link. An item ID alone shows gear without its ending's bonuses.
function UI.common.itemTip(item)
    local id, level, suffix, required = F.AH.versionOf(item)
    if id then
        GameTooltip:SetItemKey(id, level, suffix, required)
    else
        GameTooltip:SetItemByID(item.id)
    end
end

-- count: the units a row holds (My items), so its tooltip counts the stack as the bag's does.
local function showTooltip(owner, key, link, count)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    UI.tooltipCount = count
    -- A row without a link is shown by the item's ID, which names no ending: its tooltip priced
    -- "other versions" beside a row priced for one of them. The tooltip keeps the row's key.
    local row = U.parseKey(key)
    local view = rawget(owner, "dealView")
    local deal = view and view.deal or not view and row and F.Deals.get(key)
    UI.rowTip = row and not (deal and deal.anyEnding) and { owner = owner, id = row.id, key = key, view = view } or nil
    local ok, err = pcall(function()
        if link then
            GameTooltip:SetHyperlink(link)
        elseif row then
            UI.common.itemTip(row)
        end
    end)
    UI.tooltipCount = nil
    if not ok then
        error(err, 0)
    end
    if UI.common.infoTip then
        UI.common.infoTip(GameTooltip, owner)
    end
    UI.tipShow(GameTooltip, true)
end

UI.showTooltip = showTooltip

-- Scrolling replaces the item under the pointer without another OnEnter.
function UI.bindRowItem(row, key, link, count, view)
    local owner = rawget(row, "iconTip") or row
    if
        rawget(row, "key") == key
        and rawget(row, "link") == link
        and rawget(row, "tipCount") == count
        and rawget(owner, "dealView") == view
    then
        return
    end
    row.key, row.link, row.tipCount = key, link, count
    row.dealView, owner.dealView = view, view
    if owner ~= row and GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(row) then
        owner = row
    end
    if GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(owner) then
        if key and row:IsVisible() then
            showTooltip(owner, key, link, count)
        else
            GameTooltip:Hide()
        end
    end
end

-- Room on the right of a table for its scrollbar, as in the game's own lists (26 px).
local SCROLL_WIDTH = 14

-- An 8 px track with rounded ends, a three-part thumb sized to the share of the list shown,
-- and an arrow above and below, 9 px to the right of the rows. The track and arrows always show; the
-- thumb only when the list is longer than the rows. Dragging the thumb, clicking the track (a
-- page) or an arrow (one row) and the mouse wheel scroll. `onScroll(offset)` gets the new first
-- row; `bar.update(offset, total, visible)` places the thumb.
local ARROW_W, ARROW_H, TRACK_GAP, CAP = 13, 9, 15, 5
local function atlas(texture, name)
    if UI.atlasTexture then
        UI.atlasTexture(texture, name)
    elseif texture.SetAtlas then
        texture:SetAtlas(name)
    end
end
local function scrollPart(frame, name, fallback, part)
    local tex = frame:CreateTexture(nil, "ARTWORK")
    if UI.theme then
        UI.theme.scrollPart(tex, name, part)
    else
        atlas(tex, fallback)
    end
    return tex
end
local function threePart(frame, name, prefix)
    local top = scrollPart(frame, name, prefix .. "top", 1)
    top:SetSize(CAP, CAP)
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    local bottom = scrollPart(frame, name, prefix .. "bottom", 3)
    bottom:SetSize(CAP, CAP)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    local middle = scrollPart(frame, name, prefix .. "middle", 2)
    middle:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 0)
    middle:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT", 0, 0)
    return { top, middle, bottom }
end
function UI.scrollBar(parent, anchor, height, onScroll, wheel)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(CAP, height)
    bar:SetPoint("TOPLEFT", anchor, "BOTTOMRIGHT", 6, 0)
    local track = CreateFrame("Button", nil, bar)
    local trackHeight
    local function fitTrack(h)
        local compact = h <= 2 * TRACK_GAP
        trackHeight = compact and h or h - 2 * TRACK_GAP
        track:ClearAllPoints()
        track:SetPoint("TOP", bar, "TOP", compact and -14 or 0, compact and 0 or -TRACK_GAP)
        track:SetSize(CAP, trackHeight)
    end
    fitTrack(height)
    threePart(track, "scroll-track", "minimal-scrollbar-track-")
    local thumb = CreateFrame("Button", nil, track)
    thumb:SetWidth(CAP)
    thumb:SetPoint("TOP", track, "TOP", 0, 0)
    local thumbParts = threePart(thumb, "scroll-thumb", "minimal-scrollbar-small-thumb-")
    local function shade(part, value)
        if part.SetVertexColor then
            part:SetVertexColor(value, value, value)
        end
    end
    local state = { offset = 0, total = 0, visible = 1, max = 0, thumb = 0 }
    local function light(on)
        for _, part in ipairs(thumbParts) do
            shade(part, on and 1 or 0.62)
        end
    end
    light(false)
    local function scrollTo(offset)
        offset = math.max(0, math.min(state.max, math.floor(offset + 0.5)))
        if offset ~= state.offset then
            onScroll(offset)
        end
    end
    local function arrow(direction)
        local b = CreateFrame("Button", nil, bar)
        b:SetSize(ARROW_W, ARROW_H)
        b:SetPoint(direction, bar, direction, 0, 0)
        local name = direction == "TOP" and "minimal-scrollbar-arrow-top" or "minimal-scrollbar-arrow-bottom"
        local art = direction == "TOP" and "scroll-up" or "scroll-down"
        local tex = scrollPart(b, art, name)
        tex:SetAllPoints()
        local function paint(variant, value)
            if UI.theme then
                shade(tex, b:IsEnabled() and value or 0.35)
            else
                atlas(tex, name .. variant)
            end
        end
        b.ffArrow = function()
            paint("", 0.82)
        end
        b:SetScript("OnEnter", function()
            paint("-over", 1)
        end)
        b:SetScript("OnLeave", b.ffArrow)
        b:SetScript("OnMouseDown", function()
            paint("-down", 0.6)
        end)
        b:SetScript("OnMouseUp", function()
            paint("-over", 1)
        end)
        b:SetScript("OnClick", function()
            scrollTo(state.offset + (direction == "TOP" and -1 or 1))
        end)
        return b
    end
    bar.back, bar.forward = arrow("TOP"), arrow("BOTTOM")
    -- Dragging: the cursor's travel over the free track maps onto the offsets.
    local function cursorY()
        local _, y = GetCursorPosition()
        local scale = bar.GetEffectiveScale and bar:GetEffectiveScale() or 1
        return (y or 0) / ((scale and scale > 0) and scale or 1)
    end
    thumb:SetScript("OnMouseDown", function()
        state.drag = { y = cursorY(), offset = state.offset }
        light(true)
        thumb:SetScript("OnUpdate", function()
            local free = trackHeight - state.thumb
            if not state.drag or free <= 0 then
                return
            end
            local moved = state.drag.y - cursorY()
            scrollTo(state.drag.offset + moved / free * state.max)
        end)
    end)
    thumb:SetScript("OnMouseUp", function()
        state.drag = nil
        thumb:SetScript("OnUpdate", nil)
        light(false)
    end)
    thumb:SetScript("OnEnter", function()
        light(true)
    end)
    thumb:SetScript("OnLeave", function()
        if not state.drag then
            light(false)
        end
    end)
    -- A click on the track pages toward the click.
    track:SetScript("OnMouseDown", function()
        local top = track.GetTop and track:GetTop()
        if not top then
            return
        end
        local y = cursorY()
        local thumbTop = top - (trackHeight - state.thumb) * (state.max > 0 and state.offset / state.max or 0)
        if y > thumbTop then
            scrollTo(state.offset - state.visible)
        elseif y < thumbTop - state.thumb then
            scrollTo(state.offset + state.visible)
        end
    end)
    for _, f in ipairs({ bar, track, thumb, bar.back, bar.forward }) do
        if f.EnableMouseWheel then
            f:EnableMouseWheel(true)
            f:SetScript("OnMouseWheel", wheel)
        end
    end
    function bar.update(offset, total, visible)
        state.offset, state.total, state.visible = offset, total, visible
        state.max = math.max(0, total - visible)
        bar.back:SetEnabled(offset > 0)
        bar.forward:SetEnabled(offset < state.max)
        bar.back.ffArrow()
        bar.forward.ffArrow()
        -- A text block whose lines all fit has no scrollbar at all, as in the concept; a table keeps
        -- its track.
        if bar.autoHide then
            bar:SetShown(state.max > 0)
        end
        if state.max <= 0 then
            thumb:Hide()
            return
        end
        -- The thumb is at least 23 px, but shorter than the track, so it can move: the text boxes'
        -- 22 px track gets a 16 px thumb (its two 8 px caps) with room left to drag and page.
        state.thumb = math.max(math.min(23, trackHeight - 6), math.floor(trackHeight * visible / total))
        thumb:SetHeight(state.thumb)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -math.floor((trackHeight - state.thumb) * offset / state.max + 0.5))
        thumb:Show()
    end
    -- A list whose window grows (the simple window takes the auction house's height) grows its bar.
    function bar.resize(h)
        bar:SetHeight(h)
        fitTrack(h)
    end
    bar.thumb, bar.track = thumb, track
    return bar
end

function UI.common.wrapText(probe)
    -- Does `s` fit one row? Measured by the game's font once the rows have a width; before that
    -- (and in a client without the measure) about WRAP_CHARS letters a row.
    local WRAP_CHARS = 110
    local function fits(s, width)
        if width and probe.GetUnboundedStringWidth then
            probe:SetText(s)
            local w = probe:GetUnboundedStringWidth()
            if w and w > 0 then
                return w <= width
            end
        end
        local plain = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  ")
        local _, letterCount = plain:gsub("[^\128-\191]", "") -- UTF-8: one count per letter
        return letterCount <= WRAP_CHARS
    end
    -- The colour still open at the end of `s` (its last |c code with no |r after it), or nil.
    local function openColour(s)
        local last, at
        for p, code in s:gmatch("()(|c%x%x%x%x%x%x%x%x)") do
            last, at = code, p
        end
        if last and not s:find("|r", at, true) then
            return last
        end
        return nil
    end
    local cache, cached = {}, 0
    local function wrap(line, width)
        local key = tostring(width) .. "\1" .. line
        if cache[key] then
            return cache[key]
        end
        local out = {}
        if fits(line, width) then
            out[1] = line
        else
            local indent = (line:match("^(%s*)") or "") .. "   "
            local current
            -- Only a plain space breaks a line: "%s" takes half of the space inside a price for one too.
            for word in line:gmatch("[^ \t]+") do
                if not current then
                    current = (line:match("^(%s*)") or "") .. word
                elseif fits(current .. " " .. word, width) then
                    current = current .. " " .. word
                else
                    local colour = openColour(current)
                    out[#out + 1] = current .. (colour and "|r" or "")
                    current = indent .. (colour or "") .. word
                end
            end
            out[#out + 1] = current or line
        end
        if cached > 300 then
            cache, cached = {}, 0
        end
        cache[key], cached = out, cached + 1
        return out
    end
    return wrap
end

-- A block of text lines that scrolls like the tables: the same scrollbar on the right, the mouse
-- wheel, one line per step. A line wider than the block goes on in the next rows, indented, its
-- colour carried over; hovering shows the whole block. box.set(lines) replaces them and keeps the
-- place when the text stays alike.
-- A block of text lines that the wheel reads on; the hover has all of them.
function UI.scrollText(parent, rows, top, bottom, height, spacing, inset)
    local LINE = spacing or 14
    inset = inset or 8
    local box = { offset = 0, lines = {}, rows = rows, shown = "" }
    -- One text line per row: a single string that does not wrap shows only its first line in game.
    box.rowTexts = {}
    for i = 1, rows do
        local t = text(parent, "GameFontHighlightSmall")
        t:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -(top or 6) - (i - 1) * LINE)
        t:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -(8 + SCROLL_WIDTH), -(top or 6) - (i - 1) * LINE)
        t:SetJustifyH("LEFT")
        t:SetWordWrap(false)
        box.rowTexts[i] = t
    end
    -- What the rows show now, as one text (the tests and the hover read it).
    box.text = {
        GetText = function()
            return box.shown
        end,
    }
    local anchor = CreateFrame("Frame", nil, parent)
    anchor:SetSize(1, 1)
    anchor:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", -(SCROLL_WIDTH + 4), -(top or 6))
    -- Moves the block's first row to `y` below the parent's top (the rows and the scrollbar with it),
    -- when the line above the block is hidden and its place can be used.
    function box.moveTop(y)
        if box.top == y then
            return
        end
        box.top = y
        for i, t in ipairs(box.rowTexts) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", parent, "TOPLEFT", inset, -y - (i - 1) * LINE)
            t:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -(8 + SCROLL_WIDTH), -y - (i - 1) * LINE)
        end
        anchor:ClearAllPoints()
        anchor:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", -(SCROLL_WIDTH + 4), -y)
    end
    box.top = top or 6
    local probe = box.rowTexts[1]
    local wrap = UI.common.wrapText(probe)
    local function rowsOf(lines)
        local width = probe.GetWidth and probe:GetWidth() or 0
        width = width > 0 and width or nil
        local out = {}
        for _, line in ipairs(lines) do
            for _, piece in ipairs(wrap(line, width)) do
                out[#out + 1] = piece
            end
        end
        return out
    end
    local function render()
        local shown = {}
        for i = 1, rows do
            local line = box.wrapped[box.offset + i]
            box.rowTexts[i]:SetText(line or "")
            shown[#shown + 1] = line
        end
        box.shown = table.concat(shown, "\n")
        box.bar.update(box.offset, #box.wrapped, rows)
    end
    local function scrollTo(offset)
        box.offset = math.max(0, math.min(math.max(0, #box.wrapped - rows), offset))
        render()
    end
    box.wrapped = {}
    local function wheel(_, delta)
        scrollTo(box.offset - (delta or 0))
    end
    local scrollHeight = height or math.max(ARROW_H * 2 + TRACK_GAP * 2, rows * LINE - (bottom or 0))
    box.bar = UI.scrollBar(parent, anchor, scrollHeight, scrollTo, wheel)
    box.bar.autoHide = true
    -- One line has no room for arrows: the wheel reads on and the hover has the whole text.
    if rows == 1 then
        box.bar.update = function() end
        box.bar:Hide()
    end
    if parent.EnableMouseWheel then
        parent:EnableMouseWheel(true)
        parent:SetScript("OnMouseWheel", wheel)
    end
    if parent.EnableMouse then
        parent:EnableMouse(true)
    end
    local hoverText
    local function hideDetail()
        if hoverText and GameTooltip and GameTooltip:IsOwned(parent) then
            GameTooltip:Hide()
        end
        hoverText = nil
    end
    local function showDetail()
        -- `box.card`: the same subject as a tooltip of figures, one to a line (UI.common.showCard).
        local card = GameTooltip and box.card and box.card()
        if card then
            hoverText = card
            UI.common.showCard(parent, card)
            return
        elseif not GameTooltip or #box.wrapped <= rows then
            hideDetail()
            return
        end
        local value = table.concat(box.lines, "\n")
        if hoverText ~= value or not GameTooltip:IsOwned(parent) or not GameTooltip:IsShown() then
            GameTooltip:SetOwner(parent, "ANCHOR_TOP")
            GameTooltip:SetText(value, 1, 1, 1, 1, true)
            UI.tipShow(GameTooltip)
            hoverText = value
        end
    end
    parent:SetScript("OnEnter", showDetail)
    parent:SetScript("OnLeave", hideDetail)
    -- `key` names the subject (the selected auction): another subject starts at the top, the
    -- same one keeps its place while its numbers change.
    function box.set(lines, key)
        key = key or lines[1] or ""
        if key ~= box.key then
            box.key, box.offset = key, 0
        end
        box.lines = lines
        box.wrapped = rowsOf(lines)
        scrollTo(box.offset)
        if hoverText and GameTooltip and GameTooltip:IsOwned(parent) and GameTooltip:IsShown() then
            showDetail()
        end
    end
    function box.full()
        return table.concat(box.lines, "\n")
    end
    return box
end

-- A results table: header buttons and rows. `columns` = { {label, width, align}, ... }; the first
-- column is the item (icon and name) and takes the remaining width.
-- `size` (optional): { row = the row's height, head = the header's } where a page follows the model's
-- larger table (Deals: 35 and 31, the model's 43 and 38 at 0.82).
function UI.listName(value)
    -- Only recolour the visible label. Tooltips keep the original link.
    return (value:gsub("|cff1eff00", "|cff76c74d"):gsub("|cff00ff00", "|cff76c74d"))
end

-- The item tooltip already covers most columns. Add only values the player
-- cannot read in full, including a price shortened to fit its cell.
function UI.common.clippedCells(row, columns)
    local added = false
    for i, cell in ipairs(row.cols) do
        local fitted = rawget(cell, "ffFittedPrice")
        local text = cell:GetText()
        if fitted and fitted.text == text and fitted.exact ~= text then
            text = fitted.exact
        elseif not (cell.IsTruncated and cell:IsTruncated()) then
            text = nil
        end
        if text and text ~= "" and columns[i + 1] then
            UI.tipPair(GameTooltip, L(columns[i + 1][1]), text, 1, 0.82, 0)
            added = true
        end
    end
    return added
end

function UI.common.tableColumns(t, header, columns, onSort, size)
    local PAD = size and (size.pad or UI.theme.metrics.table.pad)
    if not onSort then
        -- Built-in sorting: a header click sorts by that column, a second click reverses it. Names
        -- start A to Z, numbers start with the largest.
        onSort = function(index)
            if t.sortIndex == index then
                t.descending = not t.descending
            else
                t.sortIndex, t.descending = index, index ~= 1
            end
            UI.refresh()
        end
    end
    -- A column's fourth field (optional) explains it in a tooltip over its header.
    local function headerCell(label, width, align, index, tip, padding)
        -- The base of the auction house's own header and an arrow like its: that template itself comes
        -- with the first auction house, and the window also opens without one (UI.openAway).
        local h = CreateFrame("Button", nil, header, "ColumnDisplayButtonShortTemplate")
        h.Arrow = h:CreateTexture(nil, "OVERLAY")
        h.Arrow:SetAtlas("auctionhouse-ui-sortarrow")
        if tip then
            UI.tip(h, label, tip, "ANCHOR_TOP")
        end
        h:SetHeight(size and size.head or 20)
        if width then
            h:SetWidth(width)
        end
        h.columnWidth = width
        h:SetText(L(label))
        local fs = h.GetFontString and h:GetFontString()
        if fs then
            fs:ClearAllPoints()
            -- The arrow of the sorted column stands in the padding at the right of its name. In the
            -- Classic look it takes the right 11 px.
            local pad = PAD and align ~= "LEFT" and PAD or 11
            local inset = PAD and align == "LEFT" and PAD or padding or 2
            local measure = fs.GetUnboundedStringWidth or fs.GetStringWidth
            local labelWidth = measure and (measure(fs) or 0)
            h.labelPad = pad + inset
            fs:SetPoint("LEFT", h, "LEFT", inset, 0)
            fs:SetPoint("RIGHT", h, "RIGHT", -pad, 0)
            fs:SetJustifyH(align or "RIGHT")
            fs:SetWordWrap(false)
            -- A name that still does not fit (a long translation) is cut with "...": the header
            -- then names its column in full when hovered.
            local room = width and width - pad - inset
            if not tip and room and labelWidth and labelWidth > room then
                UI.tip(h, nil, label, "ANCHOR_TOP")
            end
        end
        -- The template's native handler expects a Blizzard owner; use our view instead.
        h:SetScript("OnClick", onSort and function()
            F.Log.action("sort " .. tostring(label), onSort, index)
        end or nil)
        h:SetEnabled(onSort ~= nil)
        if UI.theme then
            -- One continuous header fill already spans these cells.
            UI.theme.header(h, size ~= nil)
        elseif UI.classic then
            UI.skin("header", h)
        end

        h.Arrow:SetSize(8, 8)
        function h.placeArrow()
            h.Arrow:ClearAllPoints()
            if PAD and align == "LEFT" and fs then
                h.Arrow:SetPoint("LEFT", h, "LEFT", PAD + (tonumber((fs:GetStringWidth())) or 0) + 3, 0)
            else
                h.Arrow:SetPoint("RIGHT", h, "RIGHT", PAD and 0 or -3, 0)
            end
        end
        h.placeArrow()
        if UI.theme then
            UI.theme.asset(h.Arrow, "scroll-down")
        end
        h.Arrow:Hide()
        t.headers[index] = h
        return h
    end
    -- Right-aligned fixed columns, laid out from the right edge.
    local cells, x = {}, 0
    for i = #columns, 2, -1 do
        local c = columns[i]
        local h = headerCell(c[1], c[2], c[3], i, c[4], c.inset or UI.LEFT_CELL_INSET)
        h:SetPoint("TOPRIGHT", header, "TOPRIGHT", -x, 0)
        cells[i] = { x = x, width = c[2], align = c[3], inset = c.inset }
        x = x + c[2]
    end
    local first = headerCell(columns[1][1], nil, "LEFT", 1, columns[1][4])
    first:SetPoint("TOPLEFT", header, "TOPLEFT", 0, 0)
    first:SetPoint("TOPRIGHT", header, "TOPRIGHT", -x, 0)
    return cells, x, first
end

function UI.common.tableScroll(t, parent, header, rows, height)
    t.offset, t.size = 0, rows
    t.rowHeight = height
    local function setOffset(offset)
        if offset == t.offset then
            return
        end
        local slot
        if t.rotateRows then
            if GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() and GameTooltip.IsOwned then
                for i, row in ipairs(t.rows) do
                    if GameTooltip:IsOwned(rawget(row, "iconTip") or row) or GameTooltip:IsOwned(row) then
                        slot = i
                        break
                    end
                end
            end
            t.rotateRows(offset - t.offset)
        end
        t.offset = offset
        if not (t.redraw and t.redraw(t)) then
            UI.refresh()
        end
        -- Tooltips belong to the pointer's screen slot, even when its old control moved.
        if slot and GameTooltip:IsShown() then
            local row = t.rows[slot]
            if row:IsVisible() and rawget(row, "key") then
                UI.showTooltip(rawget(row, "iconTip") or row, row.key, rawget(row, "link"), rawget(row, "tipCount"))
            else
                GameTooltip:Hide()
            end
        end
    end
    function t.scroll(steps)
        local offset = math.max(0, (t.offset or 0) + steps * 3)
        if t.total then
            offset = math.min(offset, math.max(0, t.total - t.size))
        end
        if UI.classic and not t.rotateRows then
            t.offset = offset
            UI.refresh()
        else
            setOffset(offset)
        end
    end
    -- A page forward or back.
    function t.turn(step)
        setOffset(UI.pageStart(t.offset or 0, t.size, t.total or 0, step))
    end
    local function wheel(_, delta)
        t.scroll(-delta)
    end
    if header.EnableMouseWheel then
        header:EnableMouseWheel(true)
        header:SetScript("OnMouseWheel", wheel)
    end
    t.wheel = wheel
    local bar = UI.scrollBar(parent, header, rows * height, setOffset, wheel)
    t.bar = bar
    if not UI.classic then
        bar.autoHide = true
    end
    UI.padList(t)
    -- A sorted copy of `list` by the chosen column. `value(entry, column)` returns a number, a
    -- string or nil; nil sorts last in both directions, equal values keep the list's order.
    function t.sort(list, value, defaultColumn)
        local index = t.sortIndex
        t.setSort(index, t.descending)
        local batch = F.Deals.batch
        local order = batch and batch.active and batch.tableOrder
        if order and order.view == t and index == order.index and t.descending == order.descending then
            t.sorted = UI.batchRows(list, order.rank, batch.scope)
            return t.window(t.sorted)
        end
        local descending = index and t.descending
        index = index or defaultColumn
        local version = F.Engine and F.Engine.version or 0
        if
            t.sortSource == list
            and t.sortVersion == version
            and t.sortColumn == index
            and t.sortDescending == descending
            and t.sorted
        then
            F.Log.phase("tableSortReuse")
            return t.window(t.sorted)
        end
        local out = {}
        t.sorted = out -- UI.order keeps this snapshot until the next refresh.
        if not index then
            for i, e in ipairs(list) do
                out[i] = e
            end
            t.sortSource, t.sortVersion = list, version
            t.sortColumn, t.sortDescending = index, descending
            return t.window(out)
        end
        local keys = t.sortKeys or {}
        local permutation = t.permutation or {}
        t.sortKeys, t.permutation = keys, permutation
        for i, e in ipairs(list) do
            local v = value(e, index)
            if type(v) == "string" then
                -- An item link sorts by the name it shows, not by its "|Hitem:<id>:..." text.
                v = U.linkTitle(v) or v
                v = U.fold((v:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
            end
            keys[i] = v
        end
        local function before(a, b)
            local va, vb = keys[a], keys[b]
            if va == nil or vb == nil or type(va) ~= type(vb) or va == vb then
                if (va == nil) ~= (vb == nil) then
                    return vb == nil
                end
                return a < b
            end
            if descending then
                return va > vb
            end
            return va < vb
        end
        -- A fresh quote can replace one row without changing the count.
        -- Compare the whole order against today's values, including ties.
        local ordered = #permutation == #list
        if ordered then
            for i = 2, #permutation do
                if before(permutation[i], permutation[i - 1]) then
                    ordered = false
                    break
                end
            end
        end
        if not ordered then
            for i = #permutation, #list + 1, -1 do
                permutation[i] = nil
            end
            for i = 1, #list do
                permutation[i] = i
            end
            table.sort(permutation, before)
            F.Log.phase("tableSorts")
        end
        for i, pos in ipairs(permutation) do
            out[i], keys[pos] = list[pos], nil
        end
        t.sortSource, t.sortVersion = list, version
        t.sortColumn, t.sortDescending = index, descending
        return t.window(out)
    end
    return bar
end

-- Names and prices of the rows on screen load before items further down the list.
local function preferVisible(rows, first, last)
    local request = F.AH and F.AH.requestItem
    if not request then
        return
    end
    if F.AH.beginVisible then
        F.AH.beginVisible()
    end
    for i = first, last do
        local e = rows[i]
        local key = type(e) == "table" and e.key
        local item = type(key) == "string" and U.parseKey(key)
        local id = item and item.id or type(e) == "table" and tonumber(e.id)
        if id then
            request(id, true)
        end
    end
    if F.AH.endVisible then
        F.AH.endVisible()
    end
end

function UI.common.visibleRows(t, list, title)
    local total, first, bar = #list, t.headers[1], t.bar
    t.total = total
    local label = L(title)
    if total <= t.size then
        t.visibleRows = nil
        t.offset = 0
        UI.common.setRowText(first, label)
        bar.update(0, total, t.size)
        if rawget(t, "foot") then
            bar:Hide()
            t.foot.update(t)
        end
        preferVisible(list, 1, total)
        return list
    end
    t.offset = math.max(0, math.min(t.offset or 0, total - t.size))
    bar.update(t.offset, total, t.size)
    if UI.classic then
        label = string.format("%s " .. UI.C.dim .. "(%d-%d / %d)|r", label, t.offset + 1, t.offset + t.size, total)
    end
    UI.common.setRowText(first, label)
    local out = t.visibleRows or {}
    t.visibleRows = out
    for i = #out, t.size + 1, -1 do
        out[i] = nil
    end
    for i = 1, t.size do
        out[i] = list[t.offset + i]
    end
    if rawget(t, "foot") then
        bar:Hide()
        t.foot.update(t)
    end
    preferVisible(out, 1, t.size)
    return out
end

-- A larger text size or a longer language needs wider columns than the ones the lists were drawn
-- for. The name gives them the room.
function UI.common.fitTables()
    for t in pairs(nameTables) do
        local fit = rawget(t, "fit")
        if fit and t.frame:IsVisible() then
            fit()
        end
    end
end

function UI.common.tableVisibility(t, header)
    nameTables[t] = true
    -- Two tables share one page (the Deals page swaps its columns for the vendor filter): the one
    -- not in use hides every region of its own, header, rows, scrollbar and empty text included.
    t.frame = header
    function t.show(shown)
        header:SetShown(shown)
        for _, r in ipairs(t.rows) do
            showIfChanged(r, shown and rawget(r, "key") ~= nil)
        end
        if not shown then
            t.empty:Hide()
            if t.stepButton then
                t.stepButton:Hide()
            end
        end
        t.bar:SetShown(shown and (UI.classic or not rawget(t, "foot") and (t.total or 0) > t.size))
    end
end

-- The button stops before the scrollbar. Its artwork reaches the one-pixel
-- table border on both sides without taking clicks from the scrollbar.
function UI.common.rowWash(texture, row, gutter)
    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT", row, "TOPLEFT", -3, 0)
    texture:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", gutter + 3, 0)
end

-- Keep selection and hover art wider than the clickable row. This is shared by every pooled table,
-- including tables created by a page after the first window open.
local selectionLayers = { "selected", "hl", "highlight" }
function UI.common.fullWidthSelection(row, gutter)
    if not row then
        return
    end
    gutter = gutter or SCROLL_WIDTH
    for _, field in ipairs(selectionLayers) do
        local texture = rawget(row, field)
        if texture and texture.SetPoint then
            UI.common.rowWash(texture, row, gutter)
        end
    end
end

-- Auction lists bind every action to the row's current item. Move their controls with the
-- item and keep slot-specific geometry, stripes and range clicks tied to the screen position.
function UI.common.poolRows(t)
    local scratch = {}
    local gutter = t.scrollWidth or SCROLL_WIDTH
    for i, row in ipairs(t.rows) do
        row.ffIndex = i
        if UI.classic then
            UI.common.fullWidthSelection(row, gutter)
        end
        if not rawget(row, "stripe") then
            local stripe = row:CreateTexture(nil, "BACKGROUND")
            stripe:SetAtlas("auctionhouse-rowstripe-1")
            UI.common.rowWash(stripe, row, gutter)
            stripe:Hide()
            row.stripe = stripe
        end
    end
    function t.rotateRows(delta)
        local n = t.size
        if delta == 0 or math.abs(delta) >= n or not t.total or t.total <= n then
            return false
        end
        for i = 1, n do
            scratch[i] = t.rows[(i - 1 + delta) % n + 1]
        end
        for i = 1, n do
            local row = scratch[i]
            t.rows[i], row.ffIndex = row, i
            local y = -(i - 1) * t.rowHeight
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", t.frame, "BOTTOMLEFT", 0, y)
            row:SetPoint("TOPRIGHT", t.frame, "BOTTOMRIGHT", 0, y)
            showIfChanged(row.stripe, i % 2 == 0 and not (UI.classic and row.back:IsShown()))
        end
        if t.invalidateRules then
            t.invalidateRules()
        end
        return true
    end
end

local function tableRows(t, parent, columns, rows, onClick, size, cells)
    local theme = UI.theme
    local rgb = theme.rgb
    local small = size.small
    local nameFont = small and theme.text("ForeverFlipTableSmall", 11.4, rgb.white) or theme.tableFont()
    local figures = small and nameFont or theme.numericFont()
    local money = theme.text("ForeverFlipTableMoney", 11.4, rgb.white)
    for i = 1, rows do
        local r = CreateFrame("Button", nil, parent)
        r.keepRow = r -- takes the click that keeps an item (Engine.keepRow)
        r.stripe = theme.rect(r, "BACKGROUND", 0, rgb.rowTint, theme.rowAlpha)
        r.stripe:SetShown(i % 2 == 0)
        -- The line under the row, painted on the screen's own pixels by layoutRules.
        r.rule = theme.rect(r, "BACKGROUND", 2, rgb.rule)
        r.hl = theme.rect(r, "HIGHLIGHT", 0, rgb.goldLine, 0.08)
        r.selected = theme.rect(r, "BACKGROUND", 1, rgb.accentSoft)
        -- The bar at the left end of the selected row comes and goes with its wash.
        local accent = theme.rect(r, "ARTWORK", 1, rgb.blue)
        accent:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
        accent:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
        accent:SetWidth(2.6)
        for _, method in ipairs({ "Show", "Hide", "SetShown" }) do
            local set = r.selected[method]
            r.selected[method] = function(self, ...)
                accent[method](accent, ...)
                return set(self, ...)
            end
        end
        r.selected:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetPoint("LEFT", r, "LEFT", size.pad or theme.metrics.table.pad, 0)
        r.rim = theme.itemRim(r, r.icon)
        r.name = text(r, "GameFontHighlight")
        r.name:SetFontObject(nameFont)
        local setName = r.name.SetText
        r.name.SetText = function(self, value)
            local source = value
            if type(value) == "string" then
                value = value:gsub("|h%[(.-)%]|h", "|h%1|h")
                value = UI.listName(value)
            end
            self.ffSource, self.ffLabel = source, value
            return setName(self, value)
        end
        r.name:SetWordWrap(false)
        r.cols = {}
        for n = 2, #columns do
            local c = text(r, "GameFontHighlight")
            c:SetFontObject(columns[n].money and money or figures)
            c:SetJustifyH(cells[n].align or "RIGHT")
            c:SetWordWrap(false)
            r.cols[n - 1] = c
        end
        if r.RegisterForClicks then
            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        end
        if r.EnableMouseWheel then
            r:EnableMouseWheel(true)
            r:SetScript("OnMouseWheel", t.wheel)
        end
        local function clicked(self, mouse)
            F.Engine.input()
            if F.Engine.keepRow(self, mouse) then
                return
            end
            local key = self.key -- clearing a range may refresh and rebind the row
            if IsModifiedClick and IsModifiedClick("CHATLINK") then
                local item = self.key and U.parseKey(self.key)
                local itemLink = self.link or (item and select(2, U.itemInfo(item.id)))
                if itemLink and F.Compat.insertLink(itemLink) then
                    return -- Shift-click: the item's link into the chat line
                end
            end
            if t.measure and mouse ~= "RightButton" and UI.rangeClick(t, rawget(self, "ffIndex") or i) then
                return
            end
            if mouse == "RightButton" and t.rightClick and t.rightClick(self) then
                return
            end
            if F.historyClick(self, mouse) then
                return
            end
            onClick(self, key)
        end
        r:SetScript("OnClick", function(self, mouse)
            local what = F.Log.dev() and ("row " .. tostring(self.key or self.name:GetText()) .. " " .. tostring(mouse))
                or "row"
            F.Log.action(what, clicked, self, mouse)
        end)
        -- Hovering a row shows the item with Forever Flip's own block, which already says the price,
        -- profit, Est./day and Sale chance: the row's columns are not repeated under it (they were seven
        -- extra lines: Qty, Buy at, Sells at, Profit, Est./day, Sale chance, Status). A row without an item
        -- lists its columns in full, so text cut short in a narrow column can still be read.
        r:SetScript("OnEnter", function(self)
            if not GameTooltip then
                return
            end
            -- A table with a tooltip of its own for its rows (Crafting: UI.craftTooltip).
            if t.rowTooltip and t.rowTooltip(self) then
                UI.advisorHint(self)
                return
            end
            if self.key then
                showTooltip(self, self.key, self.link, t == UI.sellTable and self.item and self.item.count or nil)
                if UI.common.clippedCells(self, columns) then
                    GameTooltip:Show()
                end
                UI.advisorHint(self)
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.name:GetText() or "", 1, 1, 1)
            GameTooltip:AddLine(" ")
            for n = 2, #columns do
                local value = self.cols[n - 1]:GetText()
                if value and value ~= "" then
                    UI.tipPair(GameTooltip, L(columns[n][1]), value, 1, 0.82, 0)
                end
            end
            UI.advisorHint(self)
            UI.tipShow(GameTooltip)
        end)
        r:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        if size and size.iconTip then
            local hotspot = CreateFrame("Button", nil, r)
            r.iconTip, hotspot.keepRow = hotspot, r
            hotspot:SetAllPoints(r.icon)
            hotspot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            hotspot:SetScript("OnEnter", function()
                if r.key then
                    showTooltip(hotspot, r.key, r.link, rawget(r, "tipCount"))
                end
            end)
            hotspot:SetScript("OnLeave", function()
                if GameTooltip then
                    GameTooltip:Hide()
                end
            end)
            hotspot:SetScript("OnClick", function(_, mouse)
                clicked(r, mouse)
            end)
            hotspot:EnableMouseWheel(true)
            hotspot:SetScript("OnMouseWheel", t.wheel)
            r:SetScript("OnEnter", nil)
        end
        r:Hide()
        t.rows[i] = r
    end
end

-- The lists of the pages. `columns` = { {label, width, align, tip, money = true}, ... }: the first is
-- the item (icon and name) and takes the width the others leave, money cells are set a size smaller.
-- `size`: the height of a row and of the headings, the icon's side, and `small` for the lists inside
-- a card. Every list has rows of one height, however few it holds.
-- STRETCH: how far a row may stray from its height, so that whole rows fill the list: what was left
-- under the last one looked like a missing row.
local STRETCH = 0.075
local NAME_ROOM = 170 -- what a widened column leaves the name, its icon included

local function table_(parent, columns, rows, onClick, onSort, size)
    size = size or UI.PAGE_SIZE
    local theme = UI.theme
    local metrics = theme.metrics.table
    local PAD, HEAD, normalHeight = size.pad or metrics.pad, size.head, size.row
    local iconSide = size.icon or metrics.icon
    local ROW, gutter = 0, 0
    local t = { rows = {}, headers = {}, rowHeight = normalHeight }
    if not rawget(parent, "ffBg") then
        theme.panel(parent, theme.rgb.panel, theme.rgb.line)
    end
    local header = CreateFrame("Frame", nil, parent)
    header:SetPoint("TOPLEFT", parent, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1, -1)
    header:SetHeight(HEAD)
    theme.headBand(header, parent, HEAD, size.inner)
    t.headerRule = theme.rect(header, "BACKGROUND", -5, theme.rgb.line)
    local cells, x, first = UI.common.tableColumns(t, header, columns, onSort, size)
    local bar = UI.common.tableScroll(t, parent, header, rows, normalHeight)
    tableRows(t, parent, columns, rows, onClick, size, cells)

    local function alignName(row)
        local lift = theme.TEXT_LIFT + (rawget(row, "nameLift") or 0)
        row.name:SetPoint("LEFT", row.icon, "RIGHT", size.gap or metrics.gap, lift)
        row.name:SetPoint("RIGHT", row, "RIGHT", -x - 4, lift)
    end
    local function alignCell(row, cell)
        local place = rawget(cell, "placeInColumn")
        if place then
            place()
        else
            cell:SetPoint("RIGHT", row, "RIGHT", cell.ffRight, theme.TEXT_LIFT)
            cell:SetWidth(cell.ffWidth)
        end
    end
    -- A row's own marks run on under the scrollbar, where a list has one.
    function t.washRow(row)
        for _, field in ipairs({ "stripe", "hl", "selected" }) do
            local mark = rawget(row, field)
            if mark then
                mark:ClearAllPoints()
                mark:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
                mark:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", gutter, 0)
            end
        end
    end
    local function placeRow(row, i)
        row:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -(i - 1) * ROW)
        row:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -(i - 1) * ROW)
    end
    local ruleOrigin, ruleHeight, ruleCount, ruleGutter
    local function setHeight(height)
        if ROW == height then
            return
        end
        ROW, t.rowHeight, ruleHeight = height, height, nil
        local side = math.min(iconSide, height - 4)
        for i, row in ipairs(t.rows) do
            row:SetHeight(height)
            placeRow(row, i)
            row.icon:SetSize(side, side)
        end
        bar.resize(t.size * height)
    end
    local function wantedRow()
        local compact = F.db and F.db.settings.compactRows and normalHeight >= 28
        return compact and normalHeight - 5 or normalHeight
    end
    -- How many rows fill `room` and how high each is then.
    local function fillRows(room)
        local wanted = wantedRow()
        local count = math.max(1, math.min(rows, math.floor(room / wanted + 0.5)))
        local height = room / count
        if math.abs(height - wanted) <= wanted * STRETCH then
            return count, height
        end
        return math.max(1, math.min(rows, math.floor(room / wanted + 0.01))), wanted
    end
    local function layoutRules(count)
        local win = UI.win and UI.win.frame
        if not win or not win.GetTop or not header.GetBottom then
            return
        end
        local top, bottom = theme.windowTop(header), header:GetBottom()
        if not top or not bottom or top <= bottom then
            return
        end
        local origin = top - bottom
        if ruleOrigin == origin and ruleHeight == ROW and ruleCount == count and ruleGutter == gutter then
            return
        end
        ruleOrigin, ruleHeight, ruleCount, ruleGutter = origin, ROW, count, gutter
        theme.tableRule(t.headerRule, header, origin, 0, 0, gutter)
        for i = 1, count do
            local rule = t.rows[i].rule
            rule:SetShown(i < count)
            if i < count then
                theme.tableRule(rule, header, origin, ROW * i, 1, gutter)
            end
        end
    end
    -- A list without pages under it has a scrollbar once it is longer than its card.
    local function setGutter(width)
        if gutter == width then
            return
        end
        gutter = width
        header:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -1 - width, -1)
        for _, row in ipairs(t.rows) do
            t.washRow(row)
        end
    end
    local emptyLines, stepRoom = 1, 0
    -- How high the card is with `count` rows and nothing under them. With none it holds the
    -- explanation and its button.
    function t.cardHeight(count)
        local body = count > 0 and count * wantedRow() or 62 + 20 * emptyLines + stepRoom
        return HEAD + 2 + body + 0.5 -- a hair over, so rounding never costs a row
    end
    -- A second, smaller line under the name of a row: why the row is there.
    function t.rowNote(row, note)
        local line = rawget(row, "note")
        if not line then
            line = text(row, "GameFontHighlightSmall")
            line:SetFontObject(theme.text("ForeverFlipRowNote", 10.5, theme.rgb.muted))
            line:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -1)
            line:SetPoint("TOPRIGHT", row.name, "BOTTOMRIGHT", 0, -1)
            line:SetWordWrap(false)
            row.note = line
        end
        line:SetText(note or "")
        line:SetShown(note ~= nil)
        local lift = note and 7 or nil
        if rawget(row, "nameLift") ~= lift then
            row.nameLift = lift
            alignName(row)
        end
    end
    -- The part of a sorted list the rows show, from the scroll offset; the first header counts.
    function t.window(list)
        local total = #list
        -- No more rows than the card has room for: the By item page's lists ran past its card and
        -- out of the window. The rows past it stay empty (and hidden by the page's fill).
        local footerHeight = rawget(parent, "footerHeight") or 0
        -- A page that fits its card to the rows gives the new height: the old one is still read
        -- back until the next layout.
        local planned = rawget(parent, "roomHeight")
        local room = planned or tonumber((parent:GetHeight()))
        if not planned and footerHeight > 0 and parent.GetTop and parent.GetBottom then
            -- Opening the market panel moves the top anchor. On the first
            -- refresh GetHeight can still describe the unexpanded list.
            local top, bottom = parent:GetTop(), parent:GetBottom()
            if top and bottom and top > bottom then
                room = top - bottom
            end
        end
        local fit, height = t.size, wantedRow()
        if room and room > 0 then
            local available = room - HEAD - 2 - footerHeight
            if planned then -- the card was made for its rows
                fit = math.max(1, math.min(rows, math.floor(available / height + 0.01)))
            else
                fit, height = fillRows(available)
            end
        end
        local resized = fit ~= t.size
        t.size = fit
        if ROW == height and resized then
            bar.resize(fit * ROW)
        end
        setHeight(height)
        t.total = total
        if total > 0 and t.nextStep then
            t.explain(nil)
        end
        setGutter(total > t.size and not rawget(t, "foot") and SCROLL_WIDTH or 0)
        layoutRules(math.min(total, t.size))
        return UI.common.visibleRows(t, list, columns[1][1])
    end
    function t.setSort(index, descending)
        for i, h in ipairs(t.headers) do
            h.Arrow:SetShown(i == index)
            if i == index then
                -- A cell of the icon sheet cannot be flipped by its corners: each way has its icon.
                theme.asset(h.Arrow, descending and "chevron-down" or "chevron-up")
                h.placeArrow()
            end
        end
    end
    function t.invalidateRules()
        ruleHeight = nil
    end
    local widths, fittedFor = {}, nil
    local function plainWidths()
        for n = 2, #columns do
            widths[n] = cells[n].width
        end
    end
    -- The columns stand from the right edge inwards; the name has what they leave.
    local function placeColumns()
        local right = 0
        for n = #columns, 2, -1 do
            local h, width = t.headers[n], widths[n]
            h:SetPoint("TOPRIGHT", header, "TOPRIGHT", -right, 0)
            h:SetWidth(width)
            h.columnWidth = width
            for _, r in ipairs(t.rows) do
                local c = r.cols[n - 1]
                c.ffRight = -right - PAD
                c.ffWidth = math.max(1, width - PAD - (cells[n].align == "LEFT" and PAD or 4))
                alignCell(r, c)
            end
            right = right + width
        end
        first:SetPoint("TOPRIGHT", header, "TOPRIGHT", -right, 0)
        x = right
        for _, r in ipairs(t.rows) do
            alignName(r)
        end
    end
    local function wide(fs)
        return tonumber((fs:GetUnboundedStringWidth())) or 0
    end
    -- The width of all a cell has to say: a sum shortened to fit counts in full.
    local function cellWidth(cell)
        local fitted, shown = rawget(cell, "ffFittedPrice"), cell:GetText()
        if not fitted or fitted.text ~= shown then
            return shown and shown ~= "" and wide(cell) or 0
        end
        cell:SetText(fitted.exact)
        local whole = wide(cell)
        cell:SetText(shown)
        return whole
    end
    local function columnNeed(n)
        local h, need = t.headers[n], 0
        local label = h.GetFontString and h:GetFontString()
        if label then
            need = wide(label) + h.labelPad
        end
        for _, row in ipairs(t.rows) do
            local cell = row.cols[n - 1]
            if rawget(cell, "placeInColumn") then
                return math.max(need, widths[n] - 2) -- holds a bar or a picture too
            elseif row:IsShown() then
                need = math.max(need, cellWidth(cell) + widths[n] - cell.ffWidth)
            end
        end
        return need
    end
    local function nameNeed()
        local need = 0
        for _, row in ipairs(t.rows) do
            if row:IsShown() then
                need = math.max(need, wide(row.name))
            end
        end
        return math.max(NAME_ROOM, math.min(1.4 * NAME_ROOM, need + PAD + iconSide + (size.gap or metrics.gap) + 5))
    end
    -- Widens the columns whose heading or cells in view are cut, with room from the name and then
    -- from the columns that have more than they need. The widths stay until the text size, the
    -- language or the look of the money changes: scrolling does not move the columns about.
    function t.fit()
        local room = tonumber((header:GetWidth())) or 0
        if room <= NAME_ROOM then
            return -- not laid out yet
        end
        local s = F.db and F.db.settings or {}
        local known =
            table.concat({ tostring(theme.textDelta), tostring(F.Locale.current), tostring(s.moneyStyle) }, " ")
        if fittedFor ~= known then
            fittedFor = known
            plainWidths()
            placeColumns()
        end
        local needs, short, spare, total = {}, 0, 0, 0
        for n = 2, #columns do
            local need = columnNeed(n)
            needs[n] = need > widths[n] + 0.3 and need + 2 or math.min(need + 2, widths[n])
            short = short + math.max(0, needs[n] - widths[n])
            spare = spare + math.max(0, widths[n] - needs[n])
            total = total + widths[n]
        end
        if short < 1 then
            return
        end
        local over = total + short + nameNeed() - room
        local give = spare > 0 and math.max(0, math.min(1, over / spare)) or 0
        local grow = math.max(0, math.min(1, 1 - (over - spare) / short))
        for n = 2, #columns do
            local lacks = needs[n] - widths[n]
            widths[n] = widths[n] + lacks * (lacks > 0 and grow or give)
        end
        placeColumns()
        for _, row in ipairs(t.rows) do
            for _, cell in ipairs(row.cols) do
                local fitted = rawget(cell, "ffFittedPrice")
                if fitted and fitted.text == cell:GetText() and wide(cell) <= cell.ffWidth then
                    cell:SetText(fitted.exact)
                    if wide(cell) <= cell.ffWidth then
                        cell.ffFittedPrice = nil
                    else
                        cell:SetText(fitted.text)
                    end
                end
            end
        end
    end
    setHeight(normalHeight)
    plainWidths()
    placeColumns()
    for _, row in ipairs(t.rows) do
        t.washRow(row)
    end

    t.empty = text(parent, "GameFontHighlight")
    t.empty:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 30, -40)
    t.empty:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -30, -40)
    t.empty:SetJustifyH("CENTER")
    t.empty:SetFontObject(theme.text("ForeverFlipEmptyList", 12.3, theme.rgb.muted))
    t.empty:SetSpacing(4)
    -- Strategy tables fill their explanation after laying out the rows.
    -- Recheck wrapping after a filter, font size or language change.
    function t.showEmpty()
        local fs = t.empty
        fs:Show()
        local lines = fs.GetNumLines and tonumber((fs:GetNumLines())) or 1
        local span = tonumber((fs:GetWidth()))
        if span and span > 0 and fs.GetUnboundedStringWidth then
            local width = tonumber((fs:GetUnboundedStringWidth()))
            if width then
                lines = math.max(lines, math.ceil(width / span))
            end
        end
        local _, breaks = (fs:GetText() or ""):gsub("\n", "")
        emptyLines = math.max(lines, breaks + 1)
    end
    -- Why the list is empty and the one thing to do about it: `label` names a button under the
    -- text that calls `onClick` (opens a page, starts a scan). nil hides both.
    function t.explain(message, label, onClick)
        local b = t.stepButton
        if message and label then
            if not b then
                b = button(parent, label, 120, function()
                    if t.nextStep then
                        t.nextStep()
                    end
                end)
                b:SetHeight(28)
                t.stepButton = b
            elseif t.stepLabel ~= label then
                b:SetText(L(label))
                if b.fitWidth then
                    b.fitWidth()
                end
            end
        end
        t.stepLabel, t.nextStep = message and label or nil, message and onClick or nil
        if b then
            b:SetShown(t.nextStep ~= nil)
        end
        stepRoom = t.nextStep and 40 or 0
        if message then
            t.empty:SetText(message)
            t.showEmpty()
            if t.nextStep then
                -- Under the last line: a text just set still has its old height until the next layout.
                local _, breaks = message:gsub("\n", "")
                local measured = tonumber((t.empty:GetStringHeight())) or 0
                local under = math.max(measured, math.max(emptyLines, breaks + 1) * 16) + 12
                if t.stepUnder ~= under then
                    t.stepUnder = under
                    b:SetPoint("TOP", t.empty, "TOP", 0, -under)
                end
            end
        else
            t.empty:Hide()
        end
    end
    UI.common.tableVisibility(t, header)
    return t
end

-- Main frame
function UI.create(deferPage)
    -- Our pages live in the body of Forever Flip's own window (UIWindow.lua).
    UI.cancelNavigation()
    UI.currentRoute = nil
    local f = CreateFrame("Frame", "ForeverFlipFrame", UI.win.create() and UI.win.body or UIParent)
    UI.frame = f
    local layout, theme = UI.theme.expert, UI.theme
    local body = UI.win.body
    if body then
        f:SetPoint("TOPLEFT", body, "TOPLEFT", layout.inset, -layout.pad)
        f:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -layout.inset, layout.bottom)
    else
        f:SetSize(800, 500)
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    UI.theme.refreshEdges()
    -- The site's layout: the menu runs down the left from the header to the foot; on the right the
    -- scan bar, the chips of the open group's pages and the page under them.
    local toolbar = CreateFrame("Frame", nil, f)
    toolbar:SetPoint("TOPLEFT", f, "TOPLEFT", layout.sidebar + layout.gap, 0)
    toolbar:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    toolbar:SetHeight(layout.toolbar)
    UI.toolbar = toolbar
    -- The chips of the open group's pages, under the scan bar (UI.layoutMenu fills them).
    local chips = CreateFrame("Frame", nil, f)
    chips:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -layout.toolbarGap)
    chips:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -layout.toolbarGap)
    chips:SetHeight(layout.chips)
    UI.chipBar = chips
    f:Hide()
    f:SetScript("OnHide", function()
        UI.forecastJob = nil
        UI.cancelNavigation()
        UI.win.stopTransition()
    end)
    f:SetScript("OnShow", function()
        if UI.openingHouse then
            return
        end
        -- Expert mode is on screen, however it was opened: the simple window leaves.
        if UI.simple then
            UI.simple:Hide()
        end
        F.Engine.changed()
        if not UI.section then
            UI.show(F.db.ui and F.db.ui.section or "deals:all")
        else
            UI.refresh()
        end
    end)

    -- Top bar: scan, sniper and bulk check buttons, status text.
    UI.scanButton = button(toolbar, "Full scan", 144, UI.scanClick)
    UI.scanButton:SetPoint("LEFT", toolbar, "LEFT", 0, 0)
    UI.tip(UI.scanButton, "Full scan", UI.common.scanHint, "ANCHOR_BOTTOM")
    UI.sniperButton = button(toolbar, "Sniper", 112.4, function()
        F.Deals.setSniper(not F.db.settings.sniper)
        UI.refresh()
    end)
    UI.sniperButton:SetPoint("LEFT", UI.scanButton, "RIGHT", 7.9, 0)
    UI.tip(UI.sniperButton, "Sniper", UI.common.sniperHint, "ANCHOR_BOTTOM")
    UI.sniperButton:SetMotionScriptsWhileDisabled(true) -- grey, its tip still says when it works
    UI.bulkButton = button(toolbar, "Check all", 112.4, function()
        if F.Deals.stoppingWork() then
            F.Deals.stopAll()
            UI.refresh()
        else
            UI.checkStatuses()
        end
    end)
    UI.bulkButton:SetPoint("LEFT", UI.sniperButton, "RIGHT", 7.9, 0)
    UI.checkAllTip(UI.bulkButton, "ANCHOR_BOTTOM")
    for _, b in ipairs({ UI.scanButton, UI.sniperButton, UI.bulkButton }) do
        b.labelHeight, b.ffSize, b.labelPad = layout.toolbar, 12.3, 36
        b:SetHeight(b.labelHeight)
    end
    if theme then
        -- The model keeps the scan button violet while it runs (Stop scan) and fills it from the left
        -- with a light layer as far as the scan has come (UI.paintScan).
        theme.variant(UI.scanButton, "primary", true)
        UI.scanFill = theme.progressFill(UI.scanButton)
    end
    if theme and theme.buttonIcon then
        theme.buttonIcon(UI.scanButton, "search")
        theme.buttonIcon(UI.sniperButton, "crosshair")
        theme.buttonIcon(UI.bulkButton, "check")
    end
    -- Keep the full house description available. The visible badge is in the header.
    UI.houseBadge = text(f, "GameFontNormal")
    UI.houseBadge:Hide()
    UI.status = text(toolbar, "GameFontNormal")
    UI.status:SetPoint("LEFT", UI.bulkButton, "RIGHT", 12, 0)
    UI.status:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)
    UI.common.createCrumb(toolbar)
    UI.status:SetWordWrap(false)
    if UI.theme then
        UI.theme.statusBox(UI.status)
    end
    -- The status line is cut to one line: hovering it shows all of it.
    UI.statusHover = CreateFrame("Frame", nil, toolbar)
    UI.statusHover:SetAllPoints(UI.status)
    if UI.statusHover.EnableMouse then
        UI.statusHover:EnableMouse(true)
    end
    UI.statusHover:SetScript("OnEnter", function(self)
        -- The breadcrumb has the state of the scan and the checks in its tip.
        local shown = UI.statusNote or UI.status:GetText()
        if GameTooltip and shown and shown ~= "" then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(shown, 1, 0.82, 0, 1, true)
            if F.Scan.busy() then
                GameTooltip:AddLine(L("The full scan is being processed. Deals appear when it ends."), 1, 1, 1, true)
            end
            if F.Deals.busy() then
                GameTooltip:AddLine(L("Stop ends all running checks, the scan and the merchant sale."), 1, 1, 1, true)
            end
            UI.tipShow(GameTooltip)
        end
    end)
    UI.statusHover:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    -- Left: categories and the last scan in short.
    local left = CreateFrame("Frame", nil, f)
    left:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    left:SetWidth(layout.sidebar)
    UI.leftPanel = left
    UI.categories, UI.menuKids = {}, {}
    local navIcon = theme and theme.navIcon
    for i, group in ipairs(UI.GROUPS) do
        local c = category(left, group.label)
        c:SetPoint("TOPLEFT", left, "TOPLEFT", NAV_X, NAV_Y - (i - 1) * NAV_STEP)
        if navIcon and UI.NAV_ICONS[group.label] then
            navIcon(c, UI.NAV_ICONS[group.label])
        end
        c.group = group
        if group.new then
            UI.common.newTip(c)
        end
        UI.categories[i] = c
        c.subs = {}
        if #group.pages > 1 then
            for index, entry in ipairs(group.pages) do
                local sub = category(chips, entry[2], true)
                sub.navIndex, sub.navGroup = index, group
                sub.id = entry[1]
                UI.menuKids[entry[1]] = sub
                if navIcon and UI.NAV_ICONS[entry[1]] then
                    navIcon(sub, UI.NAV_ICONS[entry[1]])
                end
                if theme then
                    theme.chip(sub)
                end
                sub:Hide()
                c.subs[#c.subs + 1] = sub
                -- A page with views of its own (entry.kids) opens them under its entry.
                sub.kids = {}
                for childIndex, kid in ipairs(entry.kids or {}) do
                    local k = category(chips, kid[2], true)
                    k.navIndex, k.navGroup = childIndex, group
                    if navIcon and UI.NAV_ICONS[kid[1]] then
                        navIcon(k, UI.NAV_ICONS[kid[1]])
                    end
                    theme.chip(k)
                    k.id = kid[1]
                    UI.menuKids[kid[1]] = k
                    k:Hide()
                    sub.kids[#sub.kids + 1] = k
                end
            end
        end
    end
    UI.modeButton = UI.win.mode
    UI.common.createScanCard(left)

    -- Right: one page per category.
    local right = CreateFrame("Frame", nil, f)
    right:SetPoint("TOPLEFT", chips, "BOTTOMLEFT", 0, -layout.chipGap)
    right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    UI.right = right
    UI.pages = {}
    UI.filter, UI.dealPage = "all", 1
    -- The menu needs every anchor. Only the chosen page needs its controls.
    UI.pageBuilders = {
        transfer = UI.createTransfer,
        deals = UI.createDeals,
        shop = UI.createShop,
        bids = UI.createBids,
        mybids = UI.createMyBids,
        sell = UI.createSell,
        auctions = UI.createAuctions,
        undercuts = UI.createUndercuts,
        stats = UI.createStats,
        analytics = UI.createAnalytics,
        crafting = UI.createCrafting,
        levelling = UI.createLevelling,
        journal = UI.createJournal,
        advisor = UI.createAdvisor,
        farm = UI.createFarm,
        settings = UI.createSettings,
    }
    UI.pageBuildCount = 0
    for _, id in ipairs({
        "transfer",
        "deals",
        "shop",
        "mybids",
        "bids",
        "sell",
        "auctions",
        "undercuts",
        "stats",
        "analytics",
        "crafting",
        "levelling",
        "journal",
        "advisor",
        "farm",
        "settings",
    }) do
        local page = CreateFrame("Frame", nil, right)
        page:SetPoint("TOPLEFT", right, "TOPLEFT", 3, -3)
        page:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -3, 3)
        page:Hide()
        page.ffPageReady = false
        UI.pages[id] = page
    end
    if not deferPage then
        UI.show(F.db.ui and F.db.ui.section or "deals:all")
    end
end

function UI.ensurePage(id)
    local page = UI.pages and UI.pages[id]
    if not page or page.ffPageReady then
        return page
    end
    local builder = UI.pageBuilders and UI.pageBuilders[id]
    if not builder then
        return page
    end
    -- An edit box can run its change handler while the page is still being built.
    page.ffPageReady = "building"
    local ok, err = pcall(builder, page)
    page.ffPageReady = ok
    if not ok then
        error(err, 0)
    end
    UI.pageBuildCount = UI.pageBuildCount + 1
    F.Log.phase("pageBuilds")
    return page
end

-- The entries on the left, in the order of the work: buy, farm, plan what to buy, sell, look at the
-- results, set up. Deals go from all of them to each way of buying (resale, vendor, bids); the deals
-- of the shopping list sit with the list. A group of several pages opens them under it. The page ids
-- (UI.show) stay the same. Groups remember the page shown last.
UI.GROUPS = {
    {
        label = "Deals",
        pages = {}, -- All, then the bought strategies of F.STRATEGIES (below)
    },
    -- What to gather, what to buy at merchants for the auction house, and the runs (UIFarm.lua).
    {
        label = "Farm",
        new = true, -- UI.common.newTip
        pages = {
            { "farm:all", "Everything" },
            { "farm:gather", "Gather" },
            { "farm:vendors", "Vendors" },
            { "farm:map", "Map" },
            { "farm:run", "Run" },
            { "farm:runs", "My runs" },
        },
    },
    {
        label = "Shopping list",
        -- Saved intent and the live deals it produces share one view. Keep the old
        -- deals:shop id as a compatibility alias in UI.show, but hide duplicate navigation.
        pages = { { "shop", "My list" }, { "mybids", "My bids" }, { "shop:hidden", "Hidden" } },
    },
    -- The model's menu: Selling holds For sale and Hidden as tabs of their own.
    {
        label = "Selling",
        pages = {
            { "sell:sale", "For sale" },
            { "sell:hidden", "Hidden" },
            { "auctions", "My auctions" },
            { "undercuts", "Undercuts" },
        },
    },
    -- The Advisor: what to do next with the money, the stock and the time (UIAdvisor.lua).
    {
        label = "Advisor",
        pages = {
            { "advisor:plan", "Plan" },
            { "advisor:positions", "Stock review" },
            { "advisor:learn", "To learn" },
            { "advisor:houses", "Houses" },
            { "advisor:rivals", "Rivals" },
            { "advisor:stock", "Warehouse" },
        },
    },
    {
        label = "Analytics",
        pages = {
            { "analytics", "Overview" },
            { "stats", "By item" },
            {
                "journal",
                "Journal and profit",
                kids = {}, -- All, then every strategy of F.STRATEGIES (below)
            },
            { "farm:loot", "Loot" },
        },
    },
    {
        label = "Settings",
        pages = {
            { "settings:presets", "Profile" },
            { "settings", "Buying" },
            { "settings:checks", "Deal checks" },
            { "settings:safety", "Selling" },
            { "settings:scan", "Scanning" },
            { "settings:messages", "Alerts" },
            { "settings:display", "Interface" },
            { "settings:tooltips", "Tooltips" },
            { "settings:farm", "Farm" },
            { "settings:keys", "Shortcuts" },
            { "settings:data", "Data" },
        },
    },
}
-- The line icon of each menu group and page, as the concept draws them (Media/Codex-icon-*.tga).
UI.NAV_ICONS = {
    Deals = "tag",
    ["Shopping list"] = "shopping-cart",
    Selling = "coins",
    Analytics = "chart-no-axes-column-increasing",
    Advisor = "lightbulb",
    Farm = "pickaxe",
    Settings = "settings",
    ["deals:all"] = "layout-grid",
    -- The Journal's chips carry the icons of the Deals tabs of the same strategy, as the model's.
    ["journal:all"] = "layout-grid",
    ["journal:flip"] = "refresh-cw",
    ["journal:median"] = "layers",
    ["journal:bid"] = "gavel",
    ["journal:vendor"] = "shopping-bag",
    ["journal:transfer"] = "house",
    ["journal:disenchant"] = "sparkles",
    ["journal:craft"] = "hammer",
    ["journal:level"] = "trending-up",
    ["deals:flip"] = "refresh-cw",
    ["deals:median"] = "layers",
    bids = "gavel",
    ["deals:vendor"] = "shopping-bag",
    transfer = "house",
    ["deals:disenchant"] = "sparkles",
    crafting = "hammer",
    levelling = "trending-up",
    shop = "book-open",
    ["shop:hidden"] = "eye",
    mybids = "gavel",
    ["sell:sale"] = "coins",
    ["sell:hidden"] = "eye",
    auctions = "clock",
    undercuts = "chevron-down",
    ["advisor:plan"] = "crosshair",
    ["settings:display"] = "layout-grid",
    ["settings:tooltips"] = "book-open",
    ["settings:farm"] = "pickaxe",
    settings = "shopping-cart",
    ["settings:checks"] = "check",
    ["settings:safety"] = "coins",
    ["settings:presets"] = "layers",
    ["settings:messages"] = "bell",
    ["settings:keys"] = "keyboard",
    ["settings:data"] = "database",
    ["settings:scan"] = "search",
    ["advisor:positions"] = "shopping-bag",
    ["advisor:learn"] = "book-open",
    ["advisor:houses"] = "house",
    ["advisor:rivals"] = "tag",
    ["advisor:stock"] = "layers",
    analytics = "chart-no-axes-column-increasing",
    stats = "layers",
    journal = "book-open",
    ["farm:all"] = "layout-grid",
    ["farm:gather"] = "pickaxe",
    ["farm:vendors"] = "shopping-bag",
    ["farm:map"] = "map",
    ["farm:run"] = "crosshair",
    ["farm:runs"] = "clock",
    ["farm:loot"] = "sparkles",
}

-- Deals and Journal list the strategies in the order of F.STRATEGIES: one table, so the two
-- cannot drift apart.
do
    local deals, journal = { { "deals:all", "All" } }, { { "journal:all", "All" } }
    for _, st in ipairs(F.STRATEGIES) do
        if st.page then
            deals[#deals + 1] = { st.page, st.label }
        end
        journal[#journal + 1] = { "journal:" .. st.id, st.label }
    end
    -- As the model: Disenchant, Crafting and Levelling are tabs of Deals (Professions left the menu);
    -- they come from F.STRATEGIES with the others.
    UI.GROUPS[1].pages = deals
    for _, g in ipairs(UI.GROUPS) do
        for _, page in ipairs(g.pages) do
            if page[1] == "journal" then
                page.kids = journal
            end
        end
    end
end

-- The page a page without a chip of its own stands under.
function UI.menuPage(id)
    if id == "settings:developer" then
        return "settings:data"
    end
    local farm = UI.common.farm.menuID -- missing while the game still runs without the files of an update
    return farm and farm(id) or id
end

function UI.groupOf(id)
    id = UI.menuPage(UI.settingTabOf and UI.settingTabOf(id) or id)
    local row = UI.menuKids and UI.menuKids[id]
    if row then
        return row.navGroup
    end
    for _, group in ipairs(UI.GROUPS) do
        for _, entry in ipairs(group.pages) do
            if entry[1] == id then
                return group
            end
            for _, kid in ipairs(entry.kids or {}) do
                if kid[1] == id then
                    return group
                end
            end
        end
    end
    return UI.GROUPS[1]
end

-- Fallback line height and bottom inset for the scan summary.
function UI.layoutMenu(group, id, keepOffset, refreshing)
    F.Log.phase("layoutPasses")
    local left, layout = UI.leftPanel, UI.theme.expert
    local changed = UI.menuGroup ~= group
    id = UI.menuPage(id)
    UI.menuGroup, UI.menuId = group, id
    -- Only groups live in the sidebar. Reuse those rows and let the active
    -- group supply the two chip strips, including the Journal filters.
    local list, active = UI.categories, 1
    local chips = {}
    for i, c in ipairs(list) do
        local selected = c.group == group
        c.open = selected
        if selected then
            c.selected:Show()
            active = i
            UI.activeCategory = c
            for _, sub in ipairs(c.subs) do
                local open = sub.id == id or #sub.kids > 0 and id:sub(1, #sub.id + 1) == sub.id .. ":"
                chips[#chips + 1] = { row = sub, on = open }
                if open then
                    for j, k in ipairs(sub.kids) do
                        chips[#chips + 1] = { row = k, on = k.id == id or (j == 1 and id == sub.id), kid = true }
                    end
                end
            end
        else
            c.selected:Hide()
        end
    end
    local retained = {}
    for _, chip in ipairs(chips) do
        retained[chip.row] = true
    end
    for _, chip in ipairs(UI.chips or {}) do
        if not retained[chip.row] then
            chip.row:Hide()
        end
    end
    UI.chips = chips
    -- Deals, Advisor and Journal measure the counters with the new results in this same call.
    if not refreshing or UI.section ~= "deals" then
        if UI.dealChipCounts then
            UI.dealChipCounts()
        end
        if not refreshing or (UI.section ~= "journal" and UI.section ~= "advisor") then
            UI.layoutChips(chips)
        end
    end
    if not refreshing then
        UI.menuBadges()
    end
    local height = left:GetHeight()
    if not height or height <= 0 then
        height = 410
    end
    local room = height - UI.common.scanCardRoom() - layout.menuTop
    local count = math.max(1, math.floor(room / layout.menuStep))
    local maxOffset = math.max(0, #list - count)
    local offset = changed and 0 or (UI.menuOffset or 0)
    if not keepOffset then
        if active <= offset then
            offset = active - 1
        end
        if active > offset + count then
            offset = active - count
        end
    end
    offset = math.max(0, math.min(maxOffset, offset))
    UI.menuOffset, UI.menuMaxOffset = offset, maxOffset
    for i, row in ipairs(list) do
        if i <= offset or i > offset + count then
            row:Hide()
        end
    end
    -- A hairline in a gap between the trading groups and Settings.
    if not UI.navSep and UI.theme then
        UI.navSep = UI.theme.rect(left, "ARTWORK", 0, UI.theme.rgb.line)
        UI.navSep:SetHeight(1)
    end
    if UI.navSep then
        UI.navSep:Hide()
    end
    local extra = 0
    for i = offset + 1, math.min(#list, offset + count) do
        local row = list[i]
        if UI.navSep and i > offset + 1 and row.group and row.group.label == "Settings" then
            local y = -layout.menuTop - (i - offset - 1) * layout.menuStep - extra
            -- Unlike card dividers, the menu separator lies on the darker window.
            UI.theme.navRule(UI.navSep, left, 8 - y, NAV_X + 4, NAV_X + NAV_WIDTH - layout.sidebar - 4)
            UI.navSep:Show()
            extra = extra + 17
        end
        local x = NAV_X
        local y = -layout.menuTop - (i - offset - 1) * layout.menuStep - extra
        local width = NAV_WIDTH - (maxOffset > 0 and 8 or 0)
        if rawget(row, "navY") ~= y or row.navX ~= x or row.navWidth ~= width then
            row.navX, row.navY, row.navWidth = x, y, width
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", left, "TOPLEFT", x, y)
            row:SetWidth(width)
        end
        if row.open then
            UI.theme.navPosition(row)
        end
        row:Show()
    end
    local function scroll(step)
        local target = math.max(0, math.min(UI.menuMaxOffset or 0, (UI.menuOffset or 0) + step))
        if target == UI.menuOffset then
            return
        end
        UI.menuOffset = target
        UI.layoutMenu(UI.menuGroup, UI.menuId, true)
    end
    if not UI.menuArrows then
        local function arrow(top)
            local b = CreateFrame("Button", nil, left)
            b:SetSize(12, 14)
            if top then
                b:SetPoint("TOPRIGHT", left, "TOPRIGHT", -1, -layout.menuTop)
            else
                b:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -1, UI.common.scanCardRoom())
            end
            UI.theme.glyph(b, top and "scroll-up" or "scroll-down", 10)
            b:SetScript("OnClick", function()
                scroll(top and -1 or 1)
            end)
            return b
        end
        UI.menuArrows = { arrow(true), arrow(false) }
        local function wheel(_, delta)
            scroll(-delta * 2)
        end
        left:EnableMouseWheel(true)
        left:SetScript("OnMouseWheel", wheel)
        for _, c in ipairs(UI.categories) do
            c:EnableMouseWheel(true)
            c:SetScript("OnMouseWheel", wheel)
            for _, sub in ipairs(c.subs) do
                sub:EnableMouseWheel(true)
                sub:SetScript("OnMouseWheel", wheel)
                for _, k in ipairs(sub.kids or {}) do
                    k:EnableMouseWheel(true)
                    k:SetScript("OnMouseWheel", wheel)
                end
            end
        end
    end
    UI.menuArrows[1]:SetShown(maxOffset > 0)
    UI.menuArrows[2]:SetShown(maxOffset > 0)
    UI.menuArrows[1]:SetEnabled(offset > 0)
    UI.menuArrows[2]:SetEnabled(offset < maxOffset)
    UI.common.placeSettingSearch(group, list[math.min(#list, offset + count)])
    UI.common.fitScanCard()
end

-- One row of tabs across the page. The tabs are equal, and one whose caption needs more than its
-- share gets it from the others; the Journal's strategies share out only what their captions leave.
local function tabCells(chips, room, height, byCaption)
    local gap = UI.theme.metrics.chip.between
    local free, open = room - gap * (#chips - 1), #chips
    local widths, natural, total = {}, {}, 0
    -- Every count has a place of three digits, so a scan can change the numbers without moving the
    -- captions. Without the room for that the place is the longest number the tab has shown.
    for _, tight in ipairs({ false, true }) do
        total = 0
        for i, chip in ipairs(chips) do
            UI.theme.chipPlace(chip.row, tight)
            natural[i] = UI.theme.chipWidth(chip.row)
            total = total + natural[i]
        end
        if total <= free then
            break
        end
    end
    local over = total - free
    local changed = over <= 0 and not byCaption
    while changed do
        changed = false
        local share = free / open
        for i = 1, #chips do
            if not widths[i] and natural[i] > share then
                widths[i], free, open, changed = natural[i], free - natural[i], open - 1, true
                break
            end
        end
    end
    local cells, x = {}, 0
    -- Without the room for that, each keeps its caption and they share the space at their sides.
    local m = UI.theme.metrics.chip
    local spare = #chips * 2 * (m.inset - 3 + m.gap - 3)
    for i = 1, #chips do
        local width = widths[i] or free / open
        if over > 0 and over <= spare then
            width = natural[i] - over / #chips
        elseif over > 0 then
            width = natural[i] * free / total
        elseif byCaption then
            width = natural[i] + (free - total) / #chips
        end
        cells[i] = { x, 0, width, height }
        x = x + width + gap
    end
    return cells, height
end

UI.KID_GAP = 7 -- between the Journal's pages and its strategies
-- What the last chip layout was made from. Every redraw of a page with chips laid them out again,
-- though the counts rarely change between two: 17 KB of garbage and nine fittings of the chips on
-- each click on the Deals page. A layout with the same chips, captions, counts, width and scale
-- is skipped; a change of fonts or scale passes force.
local chipsLaid = { captions = {} }
local function sameChips(chips, room, exact, height, bar)
    local laid, captions = chipsLaid, chipsLaid.captions
    local scale = bar.GetEffectiveScale and bar:GetEffectiveScale() or 1
    local delta = UI.theme and UI.theme.textDelta
    local same = laid.chips == chips
        and laid.n == #chips
        and laid.room == room
        and laid.exact == exact
        and laid.height == height
        and laid.scale == scale
        and laid.delta == delta
        and laid.theme == UI.theme
    local at = 0
    for _, chip in ipairs(chips) do
        local row = chip.row
        -- A number that fits the place of its count moves nothing.
        local badge = rawget(row, "ffBadge")
        local count = badge and badge.text:IsShown() and math.max(badge.digits, badge.place) or false
        local label = row.label and row.label:GetText() or false
        local on, kid = chip.on and true or false, chip.kid and true or false
        if
            same
            and (
                captions[at + 1] ~= row
                or captions[at + 2] ~= label
                or captions[at + 3] ~= count
                or captions[at + 4] ~= on
                or captions[at + 5] ~= kid
            )
        then
            same = false
        end
        captions[at + 1], captions[at + 2], captions[at + 3], captions[at + 4], captions[at + 5] =
            row, label, count, on, kid
        at = at + 5
    end
    for i = #captions, at + 1, -1 do
        captions[i] = nil
    end
    laid.chips, laid.n, laid.room, laid.exact, laid.height = chips, #chips, room, exact, height
    laid.scale, laid.delta, laid.theme = scale, delta, UI.theme
    return same
end

function UI.layoutChips(chips, force)
    local bar = UI.chipBar
    if not bar then
        return
    end
    local room = tonumber((bar:GetWidth())) or 0
    if room <= 0 then
        room = 600
    end
    local exact = F.db and F.db.settings.pixelPerfect
    local height = UI.theme and UI.theme.expert.chips or 24
    if sameChips(chips, room, exact, height, bar) and not force then
        UI.chips = chips
        return
    end
    local barHeight = 0
    for _, kid in ipairs({ false, true }) do
        local row = {}
        for _, chip in ipairs(chips) do
            if (chip.kid or false) == kid then
                row[#row + 1] = chip
            end
        end
        if row[1] then
            local top = barHeight > 0 and barHeight + UI.KID_GAP or 0
            local cells, tall = tabCells(row, room, height, kid)
            barHeight = top + tall
            for i, chip in ipairs(row) do
                local left, down, width, cellHeight = unpack(cells[i])
                local r = chip.row
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", bar, "TOPLEFT", left, -top - down)
                r:SetSize(width, cellHeight)
                r.selected:SetShown(chip.on and true or false)
                local paint = rawget(r, "ffPaint")
                if paint then
                    paint(chip.on and true or false)
                end
                if UI.theme then
                    r.ffChipWidth = width
                    UI.theme.fitChip(r, width)
                end
                r:Show()
            end
        end
    end
    barHeight = math.max(1, barHeight)
    if bar:GetHeight() ~= barHeight then
        bar:SetHeight(barHeight)
    end
    bar:SetShown(#chips > 0)
    UI.chips = chips
end

-- The counts at the right of the menu: the deals found, the items of the shopping list at the
-- player's price, and in red the undercut auctions whose advice waits for an answer
-- (Trade.unanswered).
function UI.menuBadges()
    if not (UI.theme and UI.theme.badge) then
        return
    end
    local counts = {
        Deals = { UI.dealCount and UI.dealCount("all") or #F.Deals.shown() },
        ["Shopping list"] = { UI.shoppingMatches and UI.shoppingMatches() or 0 },
        Selling = { F.Trade.unanswered and F.Trade.unanswered() or 0, true },
    }
    for _, c in ipairs(UI.categories or {}) do
        local n = counts[c.group.label] or {}
        UI.theme.badge(c, c.group.new and L("NEW") or n[1], n[2])
    end
end

-- The selected deal leaves the page (ignored, or hidden by the page's filter): a price quote asked
-- for it goes with it, else the Buy button's Confirm would buy an item that is no longer selected.
local function dropSelection()
    F.Deals.clearReview()
    local op = F.Trade.op
    if op and op.key == UI.selected and (op.state == "quote" or op.state == "quoted") then
        F.Trade.cancel()
    end
    UI.selected = nil
end

function UI.show(id, reveal)
    UI.cancelNavigation()
    local start = F.Log.dev() and F.Log.uiStart()
    local previousRoute = UI.currentRoute
    if id == "deals:shop" then
        id = "shop"
    elseif id == "sell" then
        -- Stock review and saved links can open Selling without a view.
        -- Give the menu the same default as the page itself.
        id = "sell:sale"
    elseif id == "advisor" then
        id = "advisor:plan"
    elseif id == "advisor:gather" then
        id = "farm:gather" -- where the page went
    end
    id = UI.settingTabOf(id) or id
    if F.Log.dev() then
        F.Log.trace("show", "%s", tostring(id))
    end
    local page, filter = id:match("^(%a+):?(%a*)$")
    if not page or not UI.pages[page] then
        page, filter, id = "deals", "all", "deals:all"
    end
    UI.win.stopTransition()
    UI.forecastJob = nil
    if previousRoute and previousRoute ~= id then
        UI.clearPageFocus()
    end
    UI.ensurePage(page)
    if page ~= UI.section and UI.materialRun then
        UI.common.clearMaterialRun()
    end
    if F.Trade.op and ((page == "shop") ~= (UI.section == "shop") or page == "shop" and filter == "hidden") then
        F.Trade.cancel()
    end
    if page == "shop" then
        local hidden = filter == "hidden"
        if UI.shopHidden ~= hidden then
            UI.shopSelected = nil
            UI.shopTable.offset = 0
        end
        UI.shopHidden = hidden
    end
    if UI.measurePage ~= id then
        UI.clearMeasures()
        UI.measurePage = id
    end
    UI.section = page
    if page ~= "deals" then
        if UI.selected and F.Deals.review(UI.selected, UI.filter) then
            dropSelection()
        end
        UI.buyHoverKey = nil
    end
    -- Another page: a key capture still waiting ends (in the game the catcher's OnHide does it too).
    if UI.capturing and id ~= "settings:keys" then
        UI.cancelCapture()
    end
    if page == "settings" then
        UI.setSettingsFrame(filter ~= "" and filter or "general")
    end
    if page == "advisor" then
        UI.advisorView = filter ~= "" and filter or "plan"
    end
    if page == "farm" then
        UI.farmView = filter ~= "" and filter or "all"
        F.FarmView.opened(UI.farmView)
    end
    if page == "journal" then
        UI.journalFilter = filter ~= "" and filter or "all"
        if UI.lotTable then
            UI.lotTable.offset = 0
        end
    end
    if page == "sell" then
        -- The view of My items comes with the id; the page itself opens its first view, For sale.
        local view = filter == "hidden" and "hidden" or "sale"
        if view ~= UI.sellView then
            UI.sellView = view
            UI.clearSellSelection()
        end
    end
    if page == "deals" then
        local current = UI.filter
        UI.filter = filter ~= "" and filter or "all"
        if current ~= UI.filter and UI.selected and F.Deals.review(UI.selected, current) then
            dropSelection()
        end
        UI.dealPage = 1
        -- A lot that pays both ways answers with the route of the page shown (Deals.get).
        F.Deals.view = UI.filter
        local d = UI.selected and F.Deals.get(UI.selected, "all")
        local hidden = d and UI.filter == "all" and not F.Trade.op and not UI.matchesAll(d, F.Engine.clock())
        local op = F.Trade.op
        if
            op
            and op.key == UI.selected
            and (op.state == "quote" or op.state == "quoted")
            and not F.Trade.matchesQuote(UI.selected)
        then
            F.Trade.cancel()
        end
        if hidden or (d and not F.Deals.route(d, UI.filter)) then
            dropSelection()
        end
    else
        F.Deals.view = nil
    end
    -- The page the next visit to the auction house opens on: one read away from it is not that.
    F.db.ui = F.db.ui or {}
    if UI.win.away then
        UI.common.keepAwayRoute(id)
    else
        F.db.ui.section = id
    end
    local group = UI.groupOf(id)
    group.current = id
    F.Log.uiTime("prepare", start, page)
    local phase = start and F.Log.uiStart()
    for key, p in pairs(UI.pages) do
        if key == page then
            if rawget(p, "pageAnchor") ~= UI.right then
                p.pageAnchor = UI.right
                p:ClearAllPoints()
                p:SetPoint("TOPLEFT", UI.right, "TOPLEFT", 0, -1)
                p:SetPoint("BOTTOMRIGHT", UI.right, "BOTTOMRIGHT", 0, 0)
            end
            p:Show()
        elseif p:IsShown() then
            p:Hide()
        end
    end
    F.Log.uiTime("frames", phase, page)
    phase = start and F.Log.uiStart()
    local changedGroup = group ~= UI.menuGroup
    UI.layoutMenu(group, id, false, UI.frame:IsVisible())
    F.Log.uiTime("menu", phase, page)
    UI.refresh()
    UI.currentRoute = id
    if previousRoute ~= id then
        UI.navigationRevision = (UI.navigationRevision or 0) + 1
        F.Log.phase("navigation")
    end
    if (previousRoute ~= id or reveal) and UI.win and UI.win.pageChanged then
        UI.win.pageChanged(id, reveal, changedGroup, previousRoute)
    end
    F.Log.uiTime("switch", start, page)
end

-- Bottom bar of a page: explanation text on the left, buttons on the right.
local function footer(page, height, font)
    local bar = CreateFrame("Frame", nil, page)
    bar:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
    bar:SetHeight(height)
    -- An engraved rule, as in the concept: a light line with a dark one above it.
    local line = bar:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.36, 0.36, 0.36, 1)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, 0)
    line:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, 0)
    local shade = bar:CreateTexture(nil, "ARTWORK")
    shade:SetColorTexture(0.02, 0.02, 0.02, 0.9)
    shade:SetHeight(1)
    shade:SetPoint("BOTTOMLEFT", line, "TOPLEFT", 0, 0)
    shade:SetPoint("BOTTOMRIGHT", line, "TOPRIGHT", 0, 0)
    bar.rules = { line, shade }
    bar.text = text(bar, font or "GameFontHighlight")
    bar.text:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, -6)
    bar.text:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -6)
    bar.text:SetSpacing(2)
    return bar
end

-- A limit in gold, or "no limit" where the player set none.
function UI.common.limitMoney(copper, format)
    return U.finite(copper) and (format or U.money)(math.floor(copper)) or L("no limit")
end
local limitMoney = UI.common.limitMoney

local NO_VENDOR = {
    unit = "%d below minimum profit per unit",
    total = "%d below minimum total profit",
    roi = "%d below minimum return",
    leave = "%d left for other buyers",
    blocked = "%d blocked",
    other = "%d excluded for other reasons",
}
local NO_RESALE = {
    no_gap = "%d without a price gap",
    deposit = "%d fell below your limits when the deposit was updated",
    thin = "%d sell, but too few purchases were recorded",
    collecting = "Collecting sales data for %d",
    not_selling = "%d are not bought often enough at the resale price",
    small = "%d would earn less than your minimum",
    budget = "%d over budget",
    enough_stock = "%d with enough stock",
    blocked = NO_VENDOR.blocked,
    other = NO_VENDOR.other,
}
-- Why the Market reset page is empty: off, no sales measured yet, or what the last scan
-- turned its items down for, the most common first, each with what would change it (the old text
-- named the rules but never which one stopped this house's items).
local NO_MEDIAN = {
    deposit = NO_RESALE.deposit,
    no_median = "%d have no known price yet (a full scan gives one)",
    no_gap = "%d have no lot cheap enough: under the usual price after the auction cut",
    small = "%d would earn less than your minimum (%s and %d%% return, Settings)",
    budget = "%d cost more than the money left for this page (%s; per item %s)",
    not_selling = "%d are not bought at their usual price",
    enough_stock = "%d: you already hold as much as may be bought of them",
    too_much = "%d have more units or auctions under the price than a reset may buy (Settings > Deal checks)",
    sources_disagree = "%d: your scans and the community's disagree on the usual price",
    undercut = "%d are undercut too often to hold the price until they sell",
    blocked = "%d are on your ignore list",
}
-- The least profit of a resale as the player set it: an amount, or a share of what the sale brings.
function UI.common.leastProfit(money)
    money = money or U.money
    local s = F.db.settings
    local copper, shown = F.Market.thresholds(s).minProfit, {}
    for _, key in ipairs({ "minProfit", "dealMinProfit" }) do
        if F.Market.unit(s, key) == "percent" and (tonumber(s[key]) or 0) > 0 then
            shown[#shown + 1] = s[key]
        end
    end
    local share = shown[1] and UI.pctText(math.max(unpack(shown)))
    if not share then
        return money(copper)
    end
    return copper > 0 and money(copper) .. " / " .. share or share
end

function UI.common.rejectionReasons(lines, counts, labels, median)
    local s = F.db.settings
    local order = {}
    for reason, n in pairs(counts or {}) do
        if labels[reason] and n > 0 then
            order[#order + 1] = { reason = reason, n = n }
        end
    end
    table.sort(order, function(x, y)
        return x.n > y.n
    end)
    for i = 1, math.min(5, #order) do
        local r = order[i]
        local line
        if r.reason == "small" then
            line = string.format(L(labels.small), r.n, UI.common.leastProfit(), UI.pct(F.Market.thresholds(s).minROI))
        elseif r.reason == "budget" and not median then
            line = string.format(L(labels.budget), r.n, U.money(F.Deals.budget()), limitMoney(F.Deals.itemBudget()))
        elseif r.reason == "budget" then
            line = string.format(
                L(labels.budget),
                r.n,
                U.money(F.Deals.medianRoom()),
                limitMoney(F.Market.goldLimit(s, "medianItemGold", F.Engine.wallet()))
            )
        else
            line = string.format(L(labels[r.reason]), r.n)
        end
        lines[#lines + 1] = "- " .. line
    end
    return order[1] ~= nil
end

function UI.noMedianText(stats)
    if F.Deals.medianOff() then
        -- Classic has the two limits on the page itself.
        return UI.classic and L("Market reset is off. Set Per day and Per reset above zero under the list.")
            or L("Market reset is off. Set Per day and Per reset above zero in Settings > Buying.")
    end
    local lines = {}
    stats = stats or {}
    if (stats.salesReady or 0) == 0 then
        lines[#lines + 1] = L(
            "No sales measured yet. Two full scans at least 5 minutes apart can reveal sales. Until then, only one unit can qualify for a reset."
        )
    end
    lines[#lines + 1] = L("No market reset right now. Why, for the items of the last scan:")
    if not UI.common.rejectionReasons(lines, stats.medianReasons, NO_MEDIAN, true) then
        lines[#lines + 1] = "- " .. L("no full scan has been read yet")
    end
    lines[#lines + 1] = string.format(L("Left to spend on this page today: %s."), U.money(F.Deals.medianRoom()))
    return table.concat(lines, "\n")
end

local function rejectionLines(lines, counts, labels)
    if not counts then
        return
    end
    local order = {}
    for reason, n in pairs(counts) do
        if labels[reason] and n > 0 then
            order[#order + 1] = reason
        end
    end
    table.sort(order, function(a, b)
        return counts[a] > counts[b] or counts[a] == counts[b] and a < b
    end)
    local first = #lines + 1
    for i = 1, math.min(6, #order) do
        local reason = order[i]
        local line = string.format(L(labels[reason]), counts[reason])
        if i % 2 == 0 then
            lines[#lines] = lines[#lines] .. "     •     " .. line
        else
            lines[#lines + 1] = line
        end
    end
    return order[1] and first
end

local function vendorLines(stats)
    stats = stats or {}
    local header = string.format(
        L("Last full scan   •   %s below vendor price   •   %s vendor deals"),
        stats.belowVendor or "—",
        stats.vendorDeals or "—"
    )
    local lines = { UI.paint("white", header) }
    if stats.belowVendor ~= nil and stats.vendorDeals ~= nil then
        lines[#lines + 1] =
            L("Below vendor price counts every cheaper item. Vendor deals are those within your limits at that scan.")
    end
    if not stats.vendorReasons then
        lines[#lines + 1] = L("Run Full scan for a breakdown by strategy.")
    end
    local first = rejectionLines(lines, stats.vendorReasons, NO_VENDOR)
    local s = F.db.settings
    local t = F.Market.thresholds(s)
    -- Set as a share, the least profit per unit differs with every item's vendor price.
    local share = F.Market.unit(s, "vendorMinProfit") == "percent"
    lines[#lines + 1] = string.format(
        L("Current minimums   •   %s per unit   •   %s total   •   %s%% return"),
        share and F.Rules.show("vendorMinProfit", "percent", s.vendorMinProfit)
            or U.plainMoney(math.max(1, t.vendorMinProfit)),
        U.plainMoney(t.vendorMinDeal),
        string.format("%.14g", t.vendorMinROI * 100)
    )
    return lines, first
end

function UI.noVendorText(stats)
    local lines = vendorLines(stats)
    if stats and (stats.vendorDeals or 0) > 0 then
        lines[#lines + 1] = L("None of them is listed now: your limits have changed since, or the lots are gone.")
    end
    return table.concat(lines, "\n")
end

local function resaleLines(stats)
    stats = stats or {}
    local header = string.format(
        L("Last full scan   •   %s with sales data   •   %s resale deals"),
        stats.salesReady or "—",
        stats.resaleDeals or "—"
    )
    local lines = { UI.paint("white", header) }
    if not stats.resaleReasons then
        lines[#lines + 1] = stats.reasons and next(stats.reasons) and L("Rejections across all strategies")
            or L("Run Full scan for a breakdown by strategy.")
    end
    local first = rejectionLines(lines, stats.resaleReasons or stats.reasons, NO_RESALE)
    if (stats.slowGear or 0) > 0 then
        lines[#lines + 1] =
            string.format(L("%d gear items have too little recent demand for a resale estimate."), stats.slowGear)
    end
    if (stats.salesReady or 0) == 0 and stats.resaleReasons and next(stats.resaleReasons) then
        lines[#lines + 1] = L("No sales have been measured yet. Collect two complete scans to qualify resale deals.")
    end
    local onePair = stats.onePair or 0
    if onePair > 0 and onePair * 2 >= (stats.salesReady or 0) then
        lines[#lines + 1] = string.format(
            L("%d items were measured over one pair of scans. Resale is capped at two units for each."),
            onePair
        )
    end
    local t = F.Market.thresholds(F.db.settings)
    lines[#lines + 1] = string.format(
        L("Current minimums   •   %s profit   •   %s%% return"),
        UI.common.leastProfit(U.plainMoney),
        string.format("%.14g", t.minROI * 100)
    )
    lines[#lines + 1] = string.format(
        L("Budget   •   %s per deal   •   %s per item including stock"),
        U.plainMoney(F.Deals.budget()),
        limitMoney(F.Deals.itemBudget(), U.plainMoney)
    )
    return lines, first
end

function UI.noResaleText(stats)
    return table.concat(resaleLines(stats), "\n")
end

function UI.reviewLines(vendor)
    local last = F.Scan.last
    local stats = last and last.scope == F.Engine.scope() and last.stats
    local counts = stats and stats[vendor and "vendorReasons" or "resaleReasons"]
    if not counts or not next(counts) then
        return
    end
    local lines, first = (vendor and vendorLines or resaleLines)(stats)
    if not first then
        return
    end
    local reason = table.remove(lines, first)
    table.insert(
        lines,
        1,
        L("Select an item") .. "  •  " .. UI.paint("white", L("Last full scan")) .. "  •  " .. reason
    )
    return lines
end

-- Every page stands on the same parts from the bottom up: the action bar (PAGE_FOOT high, its buttons
-- PAGE_ROW), the chart (DEAL_DETAIL) and the table, PAGE_GAP apart. Fields and buttons over a table
-- take a PAGE_ROW too.
UI.PAGE_GAP, UI.PAGE_ROW, UI.PAGE_BUTTON = 7, 29.85, 87
UI.PAGE_WIDTH = 940.3 -- the window is one size, and so is the room beside its menu
UI.PAGE_SIZE = { row = 34.25, head = 30.25 }
UI.CRAFT_SIZE = { row = 27.25, head = 26.75, icon = 21, pad = 8.8 }
UI.PART_SIZE = { row = 25.4, head = 20.9, icon = 18.4, pad = 8.8, gap = 6.1, small = true, inner = true }
UI.PAGE_FOOT, UI.POST_CELL = 40.4, 57

-- Units sold a day, as the tables show them: whole from ten up.
function UI.perDay(n, approximate)
    if not n then
        return UI.common.none()
    end
    local shown = n >= 10 and BreakUpLargeNumbers and BreakUpLargeNumbers(math.floor(n + 0.5))
        or n >= 10 and tostring(math.floor(n + 0.5))
        or string.format("%.1f", n)
    return (approximate and "~" or "") .. shown
end

-- The model's .addrow: one field across the page, a grey hint in it while it is empty.
function UI.inputRow(p, hintText)
    local e = editbox(p, 200)
    e:ClearAllPoints()
    e:SetPoint("TOPLEFT", p, "TOPLEFT", 6, 0)
    e:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    e:SetHeight(UI.PAGE_ROW)
    UI.theme.searchControl(e, "item")
    local ghost = e:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    ghost:SetPoint("LEFT", e, "LEFT", 6, 0)
    ghost:SetText(L(hintText))
    if UI.theme and UI.theme.face then
        ghost:SetFontObject(UI.theme.face("ForeverFlipFieldHint", 12, UI.theme.rgb.dim))
    end
    local function paint()
        -- ElvUI or EllesmereUI styles the field instead of us: there is no ffField then.
        local field = rawget(e, "ffField")
        ghost:SetShown((e:GetText() or "") == "" and not (field and field.typing))
    end
    local function changed()
        paint()
        if e.onEntryChanged then
            e:onEntryChanged()
        end
    end
    if e:GetScript("OnTextChanged") then
        e:HookScript("OnTextChanged", changed)
    else
        e:SetScript("OnTextChanged", changed)
    end
    e.ghost = ghost
    paint()
    return e
end

-- The frame of a page's table: under `top` pixels (the input row), over the buttons and, with
-- `detail`, the insight card.
function UI.pageList(p, top, detail, foot)
    local list = CreateFrame("Frame", nil, p)
    local bottom = (foot or UI.PAGE_ROW) + UI.PAGE_GAP + (detail and (UI.DEAL_DETAIL + UI.PAGE_GAP) or 0)
    list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -(top or 0))
    list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, bottom)
    if UI.theme and UI.theme.panel then
        UI.theme.panel(list, UI.theme.rgb.panel, UI.theme.rgb.line)
    end
    return list
end

-- Locals the page files (UI*.lua, loaded after this file) share.
UI.shared = {}
UI.shared.F = F
UI.shared.U = U
UI.shared.L = L
UI.shared.MESSAGES = MESSAGES
UI.common.messages = MESSAGES -- Classic falls back on them (ClassicMain.lua)
UI.shared.text = text
UI.shared.button = button

-- A Duration button's label: its hours on this client (Trade.DURATION_HOURS), or Auto.
-- The model's cells: "2 h", "8 h", "24 h", "Best".
function UI.durationLabel(d)
    return d == 0 and "Best" or string.format(L("%d h"), F.Trade.DURATION_HOURS[d])
end
function UI.setDuration(d)
    if F.db.settings.duration ~= d then
        F.db.settings.duration = d
        F.Advisor.onSettingsChanged()
        F.Engine.changed()
    end
end
UI.common.setDuration = UI.setDuration
UI.shared.editbox = editbox
UI.shared.hint = UI.tip
UI.shared.icon = icon
UI.shared.nameOf = nameOf
UI.common.nameOf = nameOf
UI.shared.atlas = atlas
UI.shared.table_ = table_
UI.shared.dropSelection = dropSelection
UI.shared.footer = footer

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.describeTexture = describeTexture
UI.common.button = button
UI.common.editbox = editbox
UI.common.nativeCategoryButton = nativeCategoryButton
UI.common.nativeTexture = nativeTexture
