local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local text = S.text
local button = S.button
local icon = S.icon
local nameOf = S.nameOf
local table_ = S.table_
local rowMoney = S.rowMoney

-- The strategy chips stand over one card. An unconfirmed purchase asks its question between them.
local JOURNAL_TOP, JOURNAL_ASK = 0, 36.8
-- The foot of the card: the week's sums and a hint, or the chosen purchase over the sums.
local JOURNAL_FOOT, JOURNAL_LOT_FOOT = 89.3, 108.5
-- The widths of the columns after the name.
local LOT_WIDTHS = { 0, 103.1, 49.3, 88.5, 88.5, 50.7, 88.5, 82.9, 86.8 }
local HOUSES = { "Alliance", "Horde", "Neutral", "Server", "Unknown" }
function UI.createJournal(p)
    UI.journalPage = p
    UI.unknownText = text(p, "GameFontHighlightSmall")
    UI.unknownText:SetPoint("TOPLEFT", p, "TOPLEFT", 4, -JOURNAL_TOP - 6)
    UI.unknownText:SetPoint("TOPRIGHT", p, "TOPRIGHT", -290, -JOURNAL_TOP - 6)
    UI.unknownText:SetJustifyH("LEFT")
    UI.unknownText:SetSpacing(2)
    UI.unknownNo = button(p, "Not bought", 130, function()
        if not UI.characterScope then
            F.Trade.settle(1, false)
        end
    end)
    UI.unknownNo:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, -JOURNAL_TOP)
    UI.unknownYes = button(p, "It was bought", 130, function()
        if not UI.characterScope then
            F.Trade.settle(1, true)
        end
    end)
    UI.unknownYes:SetPoint("RIGHT", UI.unknownNo, "LEFT", -UI.PAGE_GAP, 0)
    -- Every purchase and what became of it: what it cost, what its posts lost, what it sold for.
    UI.journalList = CreateFrame("Frame", nil, p)
    p.ffFilterList = UI.journalList
    UI.journalList.footerHeight = JOURNAL_FOOT
    UI.theme.panel(UI.journalList, UI.theme.rgb.panel, UI.theme.rgb.line, p)
    UI.lotTable = table_(
        UI.journalList,
        {
            { "Name" },
            { "Strategy", LOT_WIDTHS[2] },
            { "Sold", LOT_WIDTHS[3] },
            { "Buy at", LOT_WIDTHS[4], money = true },
            { "Cost", LOT_WIDTHS[5], money = true },
            {
                "Lost",
                LOT_WIDTHS[6],
                nil,
                "Lost deposits and cancellation fees. ~ includes estimates or charges without a surviving journal entry.",
                money = true,
            },
            { "Sold for", LOT_WIDTHS[7], money = true },
            {
                "Profit",
                LOT_WIDTHS[8],
                nil,
                "Unconfirmed: some vendor stock is absent from bags, but no sale was recorded. It may be elsewhere; no revenue is invented.",
                money = true,
            },
            { "Character", LOT_WIDTHS[9] },
        },
        16,
        function(r)
            if r.lotID and r.key then
                local pick, owner = UI.journalSelected, rawget(r, "lotOwner")
                -- A second click on the purchase closes it.
                local open = pick and pick.id == r.lotID and pick.key == r.key and pick.owner == owner
                UI.journalSelected = not open and { id = r.lotID, key = r.key, owner = owner } or nil
                UI.refreshJournal()
            end
        end,
        nil,
        UI.LEDGER_SIZE
    )
    -- Some saved lots have only a plain name. A live item link still
    -- supplies its own quality colour when one is available.
    local T = UI.theme
    local green = T.rgb.green
    for _, row in ipairs(UI.lotTable.rows) do
        row.name:SetTextColor(green[1], green[2], green[3])
    end
    local foot = UI.ledgerFoot(p, JOURNAL_FOOT)
    foot:SetPoint("BOTTOMLEFT", UI.journalList, "BOTTOMLEFT", 1, 1)
    foot:SetPoint("BOTTOMRIGHT", UI.journalList, "BOTTOMRIGHT", -1, 1)
    foot:SetFrameLevel((UI.journalList:GetFrameLevel() or 1) + 4)
    UI.journalFoot = foot
    -- The chosen purchase: what became of it in one line, every movement in the line's hover.
    local lot = CreateFrame("Frame", nil, foot)
    lot:SetPoint("TOPLEFT", foot, "TOPLEFT", 10.5, -9.6)
    lot:SetPoint("TOPRIGHT", foot, "TOPRIGHT", -10.5, -9.6)
    lot:SetHeight(35.1)
    lot:EnableMouse(true)
    foot.lot = lot
    local rule = T.rect(lot, "ARTWORK", 0, T.rgb.rule)
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT", lot, "BOTTOMLEFT", 0, 0)
    rule:SetPoint("BOTTOMRIGHT", lot, "BOTTOMRIGHT", 0, 0)
    local clock = lot:CreateTexture(nil, "ARTWORK")
    T.asset(clock, "icon-clock", 14.9, 14.9)
    clock:SetVertexColor(T.rgb.word[1], T.rgb.word[2], T.rgb.word[3])
    clock:SetPoint("LEFT", lot, "TOPLEFT", 0, -13.6)
    lot.name = lot:CreateFontString(nil, "OVERLAY")
    lot.name:SetFontObject(T.strong("ForeverFlipLedgerName", 10.5, T.rgb.word))
    lot.name:SetPoint("LEFT", clock, "RIGHT", 6.2, T.TEXT_LIFT)
    lot.name:SetWordWrap(false)
    lot.close = button(lot, "Close", 101, function()
        UI.journalSelected = nil
        UI.refreshJournal()
    end)
    lot.close.labelHeight, lot.close.labelPad, lot.close.minWidth = UI.LEDGER_ROW, 24.6, 101
    lot.close:SetHeight(UI.LEDGER_ROW)
    lot.close.fitWidth()
    lot.close:SetPoint("TOPRIGHT", lot, "TOPRIGHT", 0, 0)
    lot.about = lot:CreateFontString(nil, "OVERLAY")
    lot.about:SetFontObject(T.text("ForeverFlipLedgerLot", 10.5, T.rgb.bone))
    lot.about:SetPoint("LEFT", lot.name, "RIGHT", 6.2, 0)
    lot.about:SetPoint("RIGHT", lot.close, "LEFT", -UI.LEDGER_ROW - 14, 0)
    lot.about:SetJustifyH("LEFT")
    lot.about:SetWordWrap(false)
    foot.sums = foot.line(T.rgb.soft)
    foot.sums:SetPoint("LEFT", foot, "BOTTOMLEFT", 10.5, 71.1 + T.TEXT_LIFT)
    foot.sums:SetPoint("RIGHT", foot, "BOTTOMRIGHT", -10.5, 71.1 + T.TEXT_LIFT)
    foot.hint = foot.line(T.rgb.muted)
    foot.hint:SetPoint("LEFT", foot, "BOTTOMLEFT", 10.5, 51.1 + T.TEXT_LIFT)
    foot.hint:SetPoint("RIGHT", foot, "BOTTOMRIGHT", -10.5, 51.1 + T.TEXT_LIFT)
    foot.hint:SetText(L("Choose a purchase to see its history."))
    local sums = CreateFrame("Frame", nil, foot)
    sums:SetPoint("TOPLEFT", foot.sums, "TOPLEFT", 0, 4)
    sums:SetPoint("BOTTOMRIGHT", foot.sums, "BOTTOMRIGHT", 0, -4)
    sums:EnableMouse(true)
    -- `lines`: what the hover of the chosen purchase, or of the sums, says.
    UI.journalHistory = {
        lines = {},
        full = function()
            return table.concat(UI.journalHistory.lines, "\n")
        end,
    }
    local function hover(frame, read)
        frame:SetScript("OnEnter", function(self)
            local lines = read()
            if GameTooltip and lines[1] then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(lines[1], 1, 1, 1, 1, true)
                for i = 2, #lines do
                    GameTooltip:AddLine(lines[i], 0.8, 0.8, 0.8, true)
                end
                UI.tipShow(GameTooltip)
            end
        end)
        frame:SetScript("OnLeave", function(self)
            if GameTooltip and GameTooltip:IsOwned(self) then
                GameTooltip:Hide()
            end
        end)
    end
    -- A lot sold off one by one has hundreds of movements: the hover has room for the latest.
    local ROOM = 24
    hover(lot, function()
        local lines, shown = UI.journalHistory.lines, {}
        local first = math.max(2, #lines - ROOM + 1)
        shown[1] = lines[1]
        if first > 2 then
            shown[2] = string.format(L("%d earlier movements are in the CSV."), first - 2)
        end
        for i = first, #lines do
            shown[#shown + 1] = lines[i]
        end
        return shown
    end)
    hover(sums, function()
        return foot.about or {}
    end)
    UI.exportButton = button(foot, "Export CSV", 101, function()
        UI.showExport()
    end)
    T.variant(UI.exportButton, "primary", true)
    UI.journalResolve = {}
    local function resolve(state)
        local pick = UI.journalSelected
        if UI.characterScope or not pick or pick.owner then
            return
        end
        local c = F.Engine.char()
        local lot, older
        for _, candidate in ipairs(F.Data.lots(c)) do
            if candidate.id == pick.id and candidate.key == pick.key then
                lot = candidate
                break
            end
            if candidate.key == pick.key and (candidate.left or 0) > 0 then
                older = candidate
            end
        end
        -- A lot is resolved once: a second Vendor sold would book its units again.
        if not lot or lot.reconciled then
            return
        end
        if state == "vendor" then
            -- The sale is booked on the item's oldest open lots first (F.Data.sale): with an older
            -- purchase still open it would empty that one, not the lot chosen here.
            if older then
                F.Engine.notify("older_lot")
                return
            end
            local item = U.parseKey(lot.key)
            -- What a merchant really paid (buyback list), else the client's price without the
            -- safety margin of deal estimates: the money that came in.
            local price = item and F.AH.vendorPrice(item.id, true)
            if not price or lot.left <= 0 then
                return
            end
            F.Trade.onVendorSale(lot.key, lot.left, price)
        end
        lot.reconciled = state
        F.Engine.changed()
        UI.refreshJournal()
    end
    local left = {}
    for _, spec in ipairs({
        { "Vendor sold", "vendor" },
        { "Still held", "held" },
        { "Sold outside addon", "external" },
    }) do
        local b = button(lot, spec[1], 130, function()
            resolve(spec[2])
        end)
        UI.journalResolve[spec[2]] = b
        left[#left + 1] = b
    end
    UI.journalRemove = button(lot, "Remove purchase", 130, UI.common.removePurchase)
    left[#left + 1] = UI.journalRemove
    -- How a purchase ended that the game never told: rarely needed, so behind the three dots.
    UI.journalMore = UI.barMenu(lot, left)
    UI.journalMore:SetSize(UI.LEDGER_ROW, UI.LEDGER_ROW)
    UI.journalMore:SetPoint("RIGHT", lot.close, "LEFT", -6.2, 0)
    UI.journalScope = UI.characterButton(foot)
    UI.journalCharacter = button(foot, "Next character", 101, UI.nextCharacter)
    UI.journalCharacter.labelHeight, UI.journalCharacter.labelPad, UI.journalCharacter.minWidth =
        UI.LEDGER_ROW, 24.6, 101
    UI.journalCharacter:SetHeight(UI.LEDGER_ROW)
    UI.journalCharacter.fitWidth()
    UI.journalCharacter:SetPoint("BOTTOMLEFT", foot, "BOTTOMLEFT", 10.5, 8.8)
    UI.journalHouseButton = button(foot, "All houses", 101, function()
        local index = 0
        for i, house in ipairs(HOUSES) do
            if UI.journalHouse == house then
                index = i
            end
        end
        UI.journalHouse = HOUSES[index + 1]
        UI.journalSelected = nil
        UI.lotTable.offset = 0
        UI.refresh()
    end)
    foot.buttons(UI.exportButton, UI.journalScope, UI.journalHouseButton)
    UI.placeJournalLines(false)
end

-- Remove purchase asks first: the stock and the profits of the sales since change with it.
function UI.common.removePurchase()
    local pick = UI.journalSelected
    if not pick or UI.characterScope then
        return
    end
    local function purchase()
        for _, lot in ipairs(F.Data.lots(F.Engine.char())) do
            if lot.id == pick.id then
                return lot.qty, lot.cost
            end
        end
    end
    local name, qty, cost = nameOf(pick.key), purchase()
    local detail = qty and string.format(L("Bought %d for %s"), qty, U.money(cost))
    UI.common.ask("FOREVERFLIP_REMOVE_PURCHASE", {
        title = L("Take this purchase out of the journal?"),
        item = { glyph = "book-open", name = U.linkTitle(name) or name, detail = detail },
        note = L("For a purchase you never made. Its units leave your stock, and later sales get their real cost."),
        accept = "Remove",
        danger = true,
        onAccept = function()
            -- One more purchase of the item, answered while the question stood open, joins this row
            -- (D.LOT_MERGE), and the player agreed only to what the question named.
            local units, paid = purchase()
            if units ~= qty or paid ~= cost then
                F.Engine.notify(L("This purchase changed while you were asked, so nothing was removed. Try again."))
            elseif F.Data.removePurchase(F.Engine.char(), pick.id, F.Engine.clock()) then
                UI.journalSelected = nil
                F.Engine.changed()
            else
                F.Engine.notify(
                    L("This purchase cannot be taken out: it is older than the journal, or was used in a craft.")
                )
            end
            UI.refresh()
        end,
    })
end

function UI.placeJournalLines(ask)
    UI.journalList:ClearAllPoints()
    UI.journalList:SetPoint("TOPLEFT", UI.journalPage, "TOPLEFT", 0, -(ask and JOURNAL_ASK or JOURNAL_TOP))
    UI.journalList:SetPoint("BOTTOMRIGHT", UI.journalPage, "BOTTOMRIGHT", 0, 0)
end

-- What a chain made, by name: "" for an enchant, nil for a chain no longer kept.
local function productNames(char, id)
    local chain = type(char.chains) == "table" and char.chains[id]
    if not chain then
        return nil
    end
    local names = {}
    for _, o in ipairs(chain.outputs or {}) do
        local name = nameOf(o.key, nil, o.name)
        names[#names + 1] = U.linkTitle(name) or name
    end
    return table.concat(names, ", ")
end

local MADE = {
    disenchant = "Made by disenchanting",
    craft = "Made by crafting",
    essence = "Made from essences",
}
local CHAIN = { disenchant = "disenchant", essence = "essences" }

-- Each line is one observed movement, with the purchase's original intent kept on the buy.
-- Old aggregate totals are never presented as invented historical transactions.
function UI.lotHistory(lot)
    local lines = { nameOf(lot.key or "", nil, lot.name) }
    if lot.character then
        lines[1] = lot.character .. " • " .. lines[1]
    end
    if lot.historyIncomplete then
        lines[#lines + 1] = L("History incomplete: older movements were not retained; totals may include them.")
    end
    local labels = {
        sell = "Auction sale",
        vendor = "Vendor sale",
        post = "Listed",
        cancel = "Cancelled",
        expired = "Expired",
        ["return"] = "Returned",
        loss = "Holding loss",
        disenchant = "Disenchanted",
        craft = "Used in a craft",
        essence = "Turned into another essence",
    }
    local c = lot.characterData or F.Engine.char()
    local chains = { lot.chain }
    for _, e in ipairs(lot.events or {}) do
        local label = L(labels[e.kind] or "Purchase")
        if e.chain then
            chains[#chains + 1] = e.chain
            local names = productNames(c, e.chain)
            label = (names or "") ~= "" and label .. " (" .. names .. ")" or label
        end
        if e.kind == "buy" and MADE[e.source] then
            label = L(MADE[e.source])
        elseif e.kind == "buy" then
            label = L(e.source == "buyer_invoice" and "Purchase confirmed by mail" or e.bid and "Bid won" or "Buyout")
                .. " • "
                .. L(
                    e.mode == "vendor" and "intended for vendor"
                        or e.mode == "flip" and lot.strategy == "median" and "intended for a market reset"
                        or e.mode == "flip" and lot.strategy == "transfer" and "intended for the other auction house"
                        or e.mode == "flip" and "intended for resale"
                        or e.mode == "disenchant" and "intended for disenchanting"
                        or e.mode == "shop" and "from the shopping list"
                        or "purchase intent unknown"
                )
        end
        local detail = string.format(
            "%s • %s • %d × • %s%s",
            e.at and U.stamp(e.at) or "?",
            label,
            e.qty or 0,
            e.estimated and "~" or "",
            U.money(e.amount or 0)
        )
        if e.kind == "post" and e.deposit then
            detail = detail .. " • " .. string.format(L("deposit %s (held)"), U.money(e.deposit))
        elseif e.kind == "return" and e.accounted then
            detail = detail .. " • " .. L("loss already recorded")
        end
        lines[#lines + 1] = detail
    end
    if lot.reconciled then
        local label = lot.reconciled == "vendor" and "Vendor sold"
            or lot.reconciled == "held" and "Still held"
            or "Sold outside addon"
        lines[#lines + 1] = L(label)
    end
    -- Cloth becomes a bolt and the bolt a bag: the list grows with every later chain it leads to.
    local shown = {}
    for _, id in ipairs(chains) do
        if not shown[id] then
            shown[id] = true
            local line, following = UI.chainSummary(c, id, lot.characterLots)
            lines[#lines + 1] = line
            for _, later in ipairs(following) do
                chains[#chains + 1] = later
            end
        end
    end
    return lines
end

-- One line on a chain purchase -> craft or disenchant -> sale: what the materials cost, what
-- the products brought so far and the profit (final once every product is sold). Then the chains its
-- products were used in.
function UI.chainSummary(char, id, lots)
    local p = F.Data.chainProfit(char, id, lots)
    if not p then
        return L("Chain no longer kept."), {}
    end
    if not p.made then
        return string.format(L("Chain (%s): cost %s, no item to sell"), L("craft"), U.money(p.cost)), {}
    end
    local later = {}
    for _, one in ipairs(p.next) do
        local names = productNames(char, one)
        later[#later + 1] = not names and L("another craft") or names ~= "" and names or L("enchants")
    end
    later = table.concat(later, ", ")
    if p.done and p.received == 0 and p.passed > 0 then
        return string.format(
            L("Chain (%s): cost %s, all of it used for %s"),
            L(CHAIN[p.op] or "craft"),
            U.money(p.cost),
            later
        ),
            p.next
    end
    local line = string.format(
        L(
            p.done and "Chain (%s): cost %s, products brought %s, profit %s"
                or "Chain (%s): cost %s, products brought %s so far, profit %s (%d unsold)"
        ),
        L(CHAIN[p.op] or "craft"),
        U.money(p.cost),
        U.money(p.received - p.lost),
        U.money(p.profit),
        p.left
    )
    if p.passed > 0 then
        line = line .. " • " .. string.format(L("%s went into %s"), U.money(p.passed), later)
    end
    return line, p.next
end

-- Every unit became something else, and that is what is sold.
local function usedUp(lot)
    return lot.left <= 0 and lot.sold <= 0 and (lot.converted or 0) > 0
end

local function lotProfit(lot)
    if usedUp(lot) then
        return 0
    end
    -- Converted units passed their cost to the chain's products.
    if lot.left <= 0 then
        return lot.received + (lot.convertedCost or 0) - lot.cost - (lot.lost or 0)
    end
end

local function unitCost(lot)
    return math.floor(lot.cost / math.max(lot.qty, 1) + 0.5)
end

function UI.lotRow(lot)
    return {
        -- Units used in a craft are no longer for sale.
        sold = string.format("%d/%d", lot.sold, lot.qty - (lot.converted or 0)),
        each = unitCost(lot),
        profit = lotProfit(lot),
        closed = lot.left <= 0,
        used = usedUp(lot),
    }
end

UI.lotKind = F.Analytics.lotKind

-- A purchase may combine fills. Do not assign a mixed lot to a single house.
local function purchaseHouse(lot, houses)
    local side = houses[lot.id]
    for _, event in ipairs(lot.events or {}) do
        if event.kind == "buy" and event.scope then
            local house = F.Analytics.house(event)
            side = side and side ~= house and "Unknown" or house
        end
    end
    return side or "Unknown"
end

-- The house the units of one lot were bought on.
local function lotHouse(lot)
    local houses = {}
    for _, e in ipairs((lot.characterData or F.Engine.char()).journal or {}) do
        if e.kind == "buy" and e.scope then
            local side = F.Analytics.house(e)
            for _, ref in ipairs(e.lots or {}) do
                if ref.id == lot.id then
                    houses[lot.id] = houses[lot.id] and houses[lot.id] ~= side and "Unknown" or side
                end
            end
        end
    end
    return purchaseHouse(lot, houses)
end

-- The chosen purchase in one line: where it was bought, for how much, and what became of it.
function UI.lotLine(lot)
    local parts = {}
    local house = lotHouse(lot)
    if house ~= "Unknown" then
        parts[1] = L(house)
    end
    parts[#parts + 1] =
        string.format(L(lot.chain and "Made %d at a cost of %s" or "Bought %d for %s"), lot.qty, U.money(lot.cost))
    if (lot.lost or 0) > 0 then
        parts[#parts + 1] = string.format(L("Deposits lost %s"), U.money(lot.lost))
    end
    if lot.sold > 0 then
        parts[#parts + 1] = string.format(L("Sold %d for %s"), lot.sold, U.money(lot.received))
    end
    local used, order = {}, {}
    for _, e in ipairs(lot.events or {}) do
        if e.chain then
            local names = productNames(lot.characterData or F.Engine.char(), e.chain) or L("another item")
            if not used[names] then
                order[#order + 1] = names
            end
            used[names] = (used[names] or 0) + (e.qty or 0)
        end
    end
    for _, names in ipairs(order) do
        parts[#parts + 1] = names ~= "" and string.format(L("%d made into %s"), used[names], names)
            or string.format(L("%d used for enchants"), used[names])
    end
    if lot.left > 0 then
        parts[#parts + 1] = lot.left < lot.qty and string.format(L("%d in stock"), lot.left) or L("Still in stock")
    end
    return table.concat(parts, " • ")
end

-- Check all uses the same filter. Only the page needs counts and bag reconciliation.
function UI.journalLots(counts, pending)
    local view = UI.journalFilter or "all"
    local out = {}
    local scope = UI.characterScope
    if counts then
        counts.all = 0
    end
    for _, who in ipairs(F.Analytics.characters(scope)) do
        local c, houses = who.data, {}
        local lots = F.Analytics.lots(c, scope)
        if UI.journalHouse then
            for _, e in ipairs(c.journal or {}) do
                if e.kind == "buy" and e.scope then
                    local side = F.Analytics.house(e)
                    for _, ref in ipairs(e.lots or {}) do
                        local known = houses[ref.id]
                        houses[ref.id] = known and known ~= side and "Unknown" or side
                    end
                end
            end
        end
        for _, lot in ipairs(lots) do
            if not UI.journalHouse or purchaseHouse(lot, houses) == UI.journalHouse then
                local kind = (counts or view ~= "all") and UI.lotKind(lot)
                if counts then
                    counts.all = counts.all + 1
                    counts[kind] = (counts[kind] or 0) + 1
                end
                if not scope and pending and lot.mode == "vendor" and not lot.reconciled then
                    pending[lot.key] = (pending[lot.key] or 0) + lot.left
                end
                if view == "all" or kind == view then
                    if scope then
                        out[#out + 1] = setmetatable({
                            owner = who.owner,
                            character = who.name,
                            characterData = c,
                            characterLots = lots,
                        }, { __index = lot })
                    else
                        out[#out + 1] = lot
                    end
                end
            end
        end
    end
    return out
end

function UI.journalCounts(counts)
    if not counts then
        counts = {}
        UI.journalLots(counts)
    end
    local journal = UI.menuKids and UI.menuKids.journal
    local changed
    if journal and UI.theme and UI.theme.chipCount then
        for _, k in ipairs(journal.kids) do
            local n = counts[k.id:sub(9)] or 0
            if rawget(k, "ffCount") ~= n then
                k.ffCount = n
                changed = true
                UI.theme.chipCount(k, n)
            end
        end
    end
    -- Counts can change the width of the Journal chips. The side menu stays put.
    if UI.chips and UI.section == "journal" and (changed or UI.journalChips ~= UI.chips) then
        UI.journalChips = UI.chips
        UI.layoutChips(UI.chips)
    end
end

local function sortValue(lot, column)
    if column == 1 then
        return nameOf(lot.key or "", nil, lot.name)
    end
    if column == 2 then
        local st = F.STRATEGY[UI.lotKind(lot)]
        return st and st.order or 99
    end
    if column == 3 then
        return lot.sold
    end
    if column == 4 then
        return unitCost(lot)
    end
    if column == 5 then
        return lot.cost
    end
    if column == 6 then
        return lot.lost or 0
    end
    if column == 7 then
        return lot.received
    end
    if column == 8 then
        return lotProfit(lot)
    end
    if column == 9 then
        return lot.character
    end
end

function UI.refreshJournal()
    local scope = UI.characterScope
    UI.journalScope:SetText(UI.scopeLabel())
    UI.journalScope.fitWidth()
    UI.journalCharacter:SetEnabled(#F.Analytics.characters(true) > 1)
    UI.journalHouseButton:SetText(L(UI.journalHouse or "All houses"))
    UI.journalHouseButton.fitWidth()
    local s = F.Analytics.summary(7, scope)
    local summary = string.format(
        L("7 days • Spent %s • Received %s • Profit on closed sales %s • In stock %s"),
        U.noteMoney(s.spent),
        U.noteMoney(s.earned),
        UI.signed(s.profit),
        U.noteMoney(s.held)
    )
    local c = F.Engine.char()
    local u = not scope and c.unknown and c.unknown[1] or nil
    if u then
        UI.unknownText:SetText(
            string.format(
                L('Unconfirmed purchase: %d x %s for %s. Check the chat for "You won an auction".'),
                u.qty,
                u.name,
                U.money(u.cost)
            )
        )
        UI.unknownYes:Show()
        UI.unknownNo:Show()
    else
        UI.unknownText:SetText("")
        UI.unknownYes:Hide()
        UI.unknownNo:Hide()
    end
    UI.placeJournalLines(u ~= nil)
    local counts, held, pending = {}, {}, {}
    local lots = UI.journalLots(counts, pending)
    UI.journalCounts(counts)
    if not scope then
        for _, item in ipairs(F.AH.merchantItems()) do
            held[item.key] = (held[item.key] or 0) + item.count
        end
    end
    local selected
    for _, lot in ipairs(lots) do
        local pick = UI.journalSelected
        if pick and lot.id == pick.id and lot.key == pick.key and pick.owner == lot.owner then
            selected = lot
        end
    end
    if not selected then
        UI.journalSelected = nil
    end
    local foot = UI.journalFoot
    local about = { L("Days and times are local • CSV up to 500 events per character") }
    -- Resolving a purchase is for this character's own, and once.
    local enabled = not scope and selected ~= nil and not selected.reconciled
    for _, b in pairs(UI.journalResolve or {}) do
        b:SetShown(enabled)
        b:SetEnabled(enabled)
    end
    UI.journalRemove:SetShown(not scope and selected ~= nil)
    UI.journalMore.sync()
    table.sort(lots, function(a, b)
        if (a.at or 0) ~= (b.at or 0) then
            return (a.at or 0) > (b.at or 0)
        end
        if a.owner ~= b.owner then
            return a.owner < b.owner
        end
        return a.id > b.id
    end)
    if UI.journalHouse then
        summary = L("Filtered by purchase house. CSV uses the house recorded on each event.")
            .. (
                #lots > 0
                    and " • " .. date("%Y-%m-%d", lots[#lots].at or 0) .. " – " .. date("%Y-%m-%d", lots[1].at or 0)
                or ""
            )
    end
    -- The rows the card has room for depend on its foot.
    foot:SetHeight(selected and JOURNAL_LOT_FOOT or JOURNAL_FOOT)
    UI.theme.panelRule(foot.rule, foot, 0)
    UI.journalList.footerHeight = selected and JOURNAL_LOT_FOOT or JOURNAL_FOOT
    lots = UI.lotTable.sort(lots, sortValue)
    local measured = UI.measure(
        UI.lotTable,
        (UI.journalFilter or "all") .. (UI.journalHouse or ""),
        "Cost",
        -- What was used counts with the item made of it.
        function(lot)
            return lot.qty - (lot.converted or 0), lot.cost - (lot.convertedCost or 0), lot.received
        end,
        "Received"
    )
    foot.sums:SetText(measured or summary)
    foot.about = about
    UI.journalHistory.lines = selected and UI.lotHistory(selected) or { summary, about[1] }
    foot.hint:SetShown(not selected)
    foot.lot:SetShown(selected ~= nil)
    foot.sums:SetPoint("LEFT", foot, "BOTTOMLEFT", 10.5, (selected and 48 or 71.1) + UI.theme.TEXT_LIFT)
    foot.sums:SetPoint("RIGHT", foot, "BOTTOMRIGHT", -10.5, (selected and 48 or 71.1) + UI.theme.TEXT_LIFT)
    if selected then
        local name = nameOf(selected.key or "", nil, selected.name)
        foot.lot.name:SetText(U.linkTitle(name) or name)
        foot.lot.about:SetText(UI.lotLine(selected))
    end
    local keys = {}
    for _, lot in ipairs(lots) do
        if (lot.lost or 0) > 0 then
            local owner = lot.characterData or c
            keys[owner] = keys[owner] or {}
            table.insert(keys[owner], lot.key)
        end
    end
    local losses = {}
    for owner, items in pairs(keys) do
        losses[owner] = F.Data.lossEvidenceFor(owner, items)
    end
    for i, r in ipairs(UI.lotTable.rows) do
        local lot = lots[i]
        if lot then
            local row = UI.lotRow(lot)
            local item = U.parseKey(lot.key or "")
            UI.bindRowItem(r, lot.key, lot.link)
            r.lotID = lot.id
            r.lotOwner = lot.owner
            r.cols[8]:SetText(lot.character or F.Engine.characterName())
            r.icon:SetTexture(icon(item and item.id))
            r.name:SetText(nameOf(lot.key or "", nil, lot.name))
            local st = F.STRATEGY[UI.lotKind(lot)]
            r.cols[1]:SetText(st and L(st.label) or "—")
            r.cols[2]:SetText(row.used and "—" or row.closed and lot.sold > 0 and tostring(lot.sold) or row.sold)
            r.cols[3]:SetText(rowMoney(row.each))
            r.cols[4]:SetText(rowMoney(lot.cost))
            local personal = losses[lot.characterData or c]
            local evidence = personal and personal[lot.key]
            local approximate = evidence and (evidence.estimated > 0 or evidence.unattributed > 0)
            r.cols[5]:SetText(
                (lot.lost or 0) > 0
                        and (UI.C.warn .. (approximate and "~" or "") .. rowMoney(lot.lost, U.money) .. "|r")
                    or "—"
            )
            r.cols[6]:SetText(lot.sold > 0 and rowMoney(lot.received) or "—")
            if row.used then
                r.cols[7]:SetText(UI.C.dim .. L("Used") .. "|r")
            elseif row.profit then
                r.cols[7]:SetText((approximate and (lot.lost or 0) > 0 and "~" or "") .. UI.signed(row.profit))
            elseif lot.reconciled then
                local label = lot.reconciled == "vendor" and "Vendor sold"
                    or lot.reconciled == "held" and "Still held"
                    or "Sold outside addon"
                r.cols[7]:SetText(UI.C.info .. L(label) .. "|r")
            elseif lot.mode == "vendor" and (held[lot.key] or 0) < (pending[lot.key] or 0) then
                r.cols[7]:SetText(UI.C.warn .. L("Unconfirmed") .. "|r")
            else
                r.cols[7]:SetText(UI.C.dim .. string.format(L("%d in stock"), lot.left) .. "|r")
            end
            r.selected:SetShown(selected == lot)
            r:Show()
        else
            UI.bindRowItem(r)
            r.lotID, r.lotOwner = nil, nil
            r:Hide()
        end
    end
    local empty = UI.lotTable.empty
    if #lots == 0 then
        UI.lotTable.explain(
            L("No trades here yet. What you buy is listed with what it cost and brought."),
            UI.pageStep("Open Deals", "deals:all")
        )
    else
        empty:Hide()
    end
end

-- /ff dump: how the auction house window is built, frame by frame: name, type, size, anchors,
-- strata and level, and every texture (atlas or file, coordinates, colour, layer, size, anchors)
-- and text (font, size, colour, justification, anchors). Shown in a box to copy, to rebuild
-- Forever Flip's window with the same sizes, distances, fonts and colours.
local function num(v)
    v = tonumber(v)
    if not v then
        return "?"
    end
    if v == math.floor(v) then
        return tostring(v)
    end
    return string.format("%.2f", v)
end

local function pointsOf(region)
    local out = {}
    if not region.GetNumPoints then
        return ""
    end
    for i = 1, region:GetNumPoints() do
        local ok, point, rel, relPoint, x, y = pcall(region.GetPoint, region, i)
        if ok and point then
            local relName = rel and (rel.GetDebugName and rel:GetDebugName() or rel.GetName and rel:GetName())
                or "parent"
            out[#out + 1] =
                string.format("%s>%s.%s(%s,%s)", point, tostring(relName), tostring(relPoint), num(x), num(y))
        end
    end
    return table.concat(out, " ")
end

local function regionLine(region, indent)
    local kind = region.GetObjectType and region:GetObjectType()
    local name = region.GetDebugName and region:GetDebugName() or "?"
    name = name:gsub("^AuctionHouseFrame%.?", "AH.")
    local w, h = 0, 0
    if region.GetSize then
        w, h = region:GetSize()
    end
    local parts = { indent .. kind .. " " .. name, "size " .. num(w) .. "x" .. num(h) }
    if region.IsShown and not region:IsShown() then
        parts[#parts + 1] = "hidden"
    end
    if kind == "Texture" then
        local atlas = region.GetAtlas and region:GetAtlas()
        parts[#parts + 1] = atlas and ("atlas " .. atlas) or ("file " .. tostring(region:GetTexture()))
        local c = { region:GetTexCoord() }
        for i, v in ipairs(c) do
            c[i] = num(v)
        end
        parts[#parts + 1] = "coords " .. table.concat(c, ",")
        local layer, sub = region:GetDrawLayer()
        parts[#parts + 1] = "layer " .. tostring(layer) .. ":" .. tostring(sub)
        local r, g, b, a = region:GetVertexColor()
        parts[#parts + 1] = "color " .. num(r) .. "," .. num(g) .. "," .. num(b) .. "," .. num(a)
        parts[#parts + 1] = "blend " .. tostring(region:GetBlendMode())
    elseif kind == "FontString" then
        local path, size, flags = region:GetFont()
        local r, g, b, a = region:GetTextColor()
        local object = region.GetFontObject and region:GetFontObject()
        parts[#parts + 1] = string.format("text '%s'", tostring(region:GetText()))
        parts[#parts + 1] = "font "
            .. tostring(object and object.GetName and object:GetName() or "")
            .. " "
            .. tostring(path)
            .. " "
            .. num(size)
            .. " "
            .. tostring(flags)
        parts[#parts + 1] = "color " .. num(r) .. "," .. num(g) .. "," .. num(b) .. "," .. num(a)
        parts[#parts + 1] = "justify " .. tostring(region:GetJustifyH()) .. "/" .. tostring(region:GetJustifyV())
        local layer = region:GetDrawLayer()
        parts[#parts + 1] = "layer " .. tostring(layer)
    end
    parts[#parts + 1] = "at " .. pointsOf(region)
    return table.concat(parts, " | ")
end

local function dumpFrame(frame, depth, out, limit)
    if #out >= limit or depth > 7 then
        return
    end
    local indent = string.rep("  ", depth)
    local w, h = frame:GetSize()
    local name = (frame.GetDebugName and frame:GetDebugName() or "?"):gsub("^AuctionHouseFrame%.?", "AH.")
    out[#out + 1] = string.format(
        "%s%s %s | size %sx%s | %s | strata %s level %s | at %s",
        indent,
        tostring(frame:GetObjectType()),
        name,
        num(w),
        num(h),
        frame:IsShown() and "shown" or "hidden",
        tostring(frame:GetFrameStrata()),
        num(frame:GetFrameLevel()),
        pointsOf(frame)
    )
    if not frame:IsShown() and depth > 1 then
        return -- hidden branches (other tabs) only by their own line
    end
    for _, region in ipairs({ frame:GetRegions() }) do
        if #out >= limit then
            return
        end
        local ok, line = pcall(regionLine, region, indent .. "  ")
        out[#out + 1] = ok and line or (indent .. "  ? " .. tostring(line))
    end
    for _, child in ipairs({ frame:GetChildren() }) do
        dumpFrame(child, depth + 1, out, limit)
    end
end

function UI.dumpAuctionHouse()
    local out = {}
    local root = AuctionHouseFrame
    if type(root) ~= "table" or not root.GetChildren then
        return "The auction house window is not open."
    end
    out[#out + 1] = string.format(
        "Forever Flip %s dump of the auction house window (UI scale %s)",
        F.Util.brand(F.version),
        num(UIParent and UIParent:GetEffectiveScale() or 1)
    )
    local ok, err = pcall(dumpFrame, root, 0, out, 4000)
    if not ok then
        out[#out + 1] = "error: " .. tostring(err)
    end
    if #out >= 4000 then
        out[#out + 1] = "(cut at 4000 lines)"
    end
    return table.concat(out, "\n")
end

function UI.showDump()
    UI.showText(L("Auction house window: press Ctrl+C to copy, then paste it into the message."), UI.dumpAuctionHouse())
end

-- The text window: a text to copy, or a box to paste into. The journal, the bug report and the guide
-- share the row of tabs of the first, the three things that can be read in that of the second; any
-- other text (a trace, a settings package) opens the window with none of them chosen.
local EXPORTS = {
    {
        id = "journal",
        label = "Journal CSV",
        icon = "book-open",
        hint = "Copy this text into a spreadsheet. It contains the current journal rows.",
        open = "showExport",
    },
    {
        id = "report",
        label = "Bug report",
        icon = "info",
        hint = "Copy the report and include it in your message. It contains timings and settings, never your account password.",
        open = "showReport",
    },
    {
        id = "guide",
        label = "Guide",
        icon = "layers",
        hint = "Copy the short guide when you want to keep the rules beside the game.",
        open = "showGuide",
    },
}
local IMPORTS = {
    {
        id = "shopping",
        label = "Shopping list",
        icon = "shopping-cart",
        hint = "Paste one item per line. You can add a quantity and a maximum price in gold.",
        open = "importShopping",
        action = "Review",
        ghost = "Bismuth | 20 | 200\nIronclaw Ore | 10 | 80",
        example = function()
            return "Bismuth | 20 | 200\nIronclaw Ore | 10 | 80\nStorm Dust | 40 | 500"
        end,
    },
    {
        id = "settings",
        label = "Settings package",
        icon = "settings",
        hint = "Paste a settings package. Its values replace the settings you use now.",
        open = "importSettings",
        example = function()
            return F.Rules.export(F.db.settings, UI.currentPreset())
        end,
    },
    {
        id = "scan",
        label = "Shared scan",
        icon = "search",
        hint = "Paste a scan another player sent you. Its prices join your own.",
        open = "importScan",
        ghost = "FF3|…",
    },
}

function UI.showExport()
    UI.showText("journal", F.Analytics.csv(UI.characterScope, UI.journalHouse))
end

function UI.importShopping()
    UI.showText("shopping", "", function(value)
        UI.previewShopping(F.Shopping.preview(value))
        return true
    end)
end

function UI.importScan()
    UI.showText("scan", "", function(value)
        local reading, why = F.Share.import(value)
        F.Engine.notify(reading and "share_reading" or why)
        return reading
    end)
end

function UI.exportScan()
    local message = F.Share.exportText(function(value)
        if not value then
            return F.Engine.notify("no_scan")
        end
        UI.showText(L("Last full scan as text: press Ctrl+A, then Ctrl+C, and send it to a friend."), value)
    end)
    if message then
        F.Engine.notify(message)
    end
end

-- A shared scan is one line of up to 2 MB. The game puts a paste into the box letter by letter and lays
-- the whole text out again, so it stopped answering. A box with no room for text still hears each
-- letter (OnChar), and they are collected here. `done(text)` is called once no more come. Without `done`
-- the box is an ordinary one again, with a limit when it is one to paste into.
local PASTE_PART = 4096
local PASTE_MOST = F.Shopping.IMPORT_CHARS + 2 -- a longer list is refused, so one letter more must fit
local PASTE_LEAST = 10 -- fewer letters are a key pressed by mistake: the shortest scan is longer
function UI.common.collectPaste(box, done, limited)
    box:SetMaxBytes(done and 1 or limited and PASTE_MOST or 0)
    box:SetScript("OnUpdate", nil)
    if not done then
        box:SetScript("OnChar", nil)
        return
    end
    local parts, part, n, count, before = {}, {}, 0, 0, 0
    local function wait(self)
        if count ~= before then
            before = count
            return
        end
        self:SetScript("OnUpdate", nil)
        parts[#parts + 1] = table.concat(part, "", 1, n)
        local pasted = table.concat(parts)
        parts, part, n, count, before = {}, {}, 0, 0, 0
        if #pasted >= PASTE_LEAST then
            done(pasted)
        end
    end
    box:SetScript("OnChar", function(self, letter)
        if count == 0 then
            self:SetScript("OnUpdate", wait)
        end
        n, count = n + 1, count + 1
        part[n] = letter
        if n == PASTE_PART then
            parts[#parts + 1] = table.concat(part)
            n = 0
        end
    end)
end

function UI.common.pastedNote(pasted)
    return string.format(L("%s characters pasted. Press Import."), UI.common.grouped(#pasted))
end

local TEXT_WIDTH, TEXT_HEIGHT = 614.6, 365.2

local function textTabs(w, list)
    local tabs = {}
    for i, kind in ipairs(list) do
        local b = UI.viewTab(w, 192.6, kind.label, kind.icon)
        b:SetPoint("TOPLEFT", UI.DIALOG_PAD + (i - 1) * 196.1, -UI.DIALOG_TOP)
        b.kind = kind
        b:SetScript("OnClick", function()
            F.Engine.input()
            UI[kind.open]()
        end)
        tabs[i] = b
    end
    return tabs
end

local function createTextWindow()
    local T, C = UI.theme, UI.theme.rgb
    local w = UI.dialog("ForeverFlipExport", TEXT_WIDTH, TEXT_HEIGHT, "Export")
    w.exports, w.imports = textTabs(w, EXPORTS), textTabs(w, IMPORTS)
    local hint = CreateFrame("Frame", nil, w)
    hint:SetPoint("TOPLEFT", UI.DIALOG_PAD, -98.3)
    hint:SetPoint("TOPRIGHT", -UI.DIALOG_PAD, -98.3)
    hint:SetHeight(33)
    T.panel(hint, C.panel, C.line)
    w.title = text(hint, "GameFontHighlight")
    w.title:SetFontObject(T.text("ForeverFlipDialogHint", 11.4, C.soft))
    w.title:SetPoint("LEFT", 10.6, T.TEXT_LIFT)
    w.title:SetPoint("RIGHT", -10.6, T.TEXT_LIFT)
    w.title:SetJustifyH("LEFT")
    w.title:SetWordWrap(false)
    UI.hoverOnly(w.title)
    local editor = CreateFrame("Frame", nil, w)
    editor:SetPoint("TOPLEFT", UI.DIALOG_PAD, -138.3)
    editor:SetPoint("BOTTOMRIGHT", -UI.DIALOG_PAD, 61.4)
    T.box(editor, "BACKGROUND", -7, "field")
    editor:EnableMouse(true)
    editor:SetScript("OnMouseDown", function()
        w.box:SetFocus()
    end)
    local scroll = CreateFrame("ScrollFrame", nil, editor, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 11.4, -11.4)
    scroll:SetPoint("BOTTOMRIGHT", -24, 6)
    w.box = CreateFrame("EditBox", nil, scroll)
    w.box:SetMultiLine(true)
    w.box:SetAutoFocus(false)
    w.box:SetFontObject(T.mono("ForeverFlipDialogCode", 11.4, C.white))
    if w.box.SetSpacing then
        w.box:SetSpacing(4)
    end
    w.box:SetWidth(546)
    w.box:SetPoint("TOPLEFT")
    w.box:SetScript("OnEscapePressed", function()
        w:Hide()
    end)
    w.box:SetScript("OnTextChanged", function(self)
        w.ghost:SetShown(self:GetText() == "" and w.ghostText ~= "")
    end)
    scroll:SetScrollChild(w.box)
    UI.skin("scrollbar", rawget(scroll, "ScrollBar"))
    w.ghost = text(editor, "GameFontHighlight")
    w.ghost:SetFontObject(T.mono("ForeverFlipDialogCodeGhost", 11.4, C.muted))
    w.ghost:SetPoint("TOPLEFT", 11.4, -11.4)
    w.ghost:SetJustifyH("LEFT")
    w.ghost:SetSpacing(4)
    w.ghostText = ""
    local foot = UI.dialogFoot(w)
    local mark = foot:CreateTexture(nil, "ARTWORK")
    T.asset(mark, "icon-info", 14.9, 15)
    mark:SetVertexColor(C.word[1], C.word[2], C.word[3])
    mark:SetPoint("LEFT", 12.3, 0)
    w.mark = mark
    w.example = UI.dialogButton(button(foot, "Use example", 90, function()
        w.box:SetText(w.kind.example())
        w.box:SetFocus()
    end))
    w.cancel = UI.dialogButton(button(foot, "Close", 79, function()
        w:Hide()
    end))
    -- The game gives an addon no way to write to the clipboard: the text is selected for Ctrl+C.
    w.copy = UI.dialogButton(
        button(foot, "Copy text", 112, function()
            w.box:SetFocus()
            w.box:HighlightText()
            w.status:SetText(L("Selected. Press Ctrl+C to copy."))
        end),
        true
    )
    w.import = UI.dialogButton(
        button(foot, "Import", 112, function()
            if w.onImport and w.onImport(w.pasted or w.box:GetText()) then
                w:Hide()
            else
                w.status:SetText(L("Check the text or use the example."))
            end
        end),
        true
    )
    -- A copied journal, a dump or a pasted scan is not kept once the window closes. A list or a
    -- package waiting to be imported is kept.
    w:SetScript("OnHide", function()
        w.pasted = false
        if not w.onImport then
            w.box:SetText("")
        end
    end)
    return w
end

-- `title`: the id of one of the tabs above, or the line that says what the text is.
function UI.showText(title, value, onImport)
    local w = UI.exportFrame
    if not w then
        w = createTextWindow()
        UI.exportFrame = w
    end
    local chosen
    for list, used in pairs({ [w.exports] = not onImport, [w.imports] = onImport ~= nil }) do
        for _, b in ipairs(list) do
            local on = used and b.kind.id == title
            b:SetShown(used)
            b.choose(on)
            chosen = on and b.kind or chosen
        end
    end
    w.kind, w.onImport = chosen or false, onImport or false
    w.setName(onImport and "Import" or "Export")
    w.title:SetText(chosen and L(chosen.hint) or title)
    w.ghostText = chosen and onImport and chosen.ghost or ""
    w.ghost:SetText(w.ghostText)
    w.import:SetText(L(chosen and rawget(chosen, "action") or "Import"))
    w.import:SetShown(onImport ~= nil)
    w.example:SetShown(onImport ~= nil and chosen ~= nil and rawget(chosen, "example") ~= nil)
    w.copy:SetShown(not onImport)
    w.cancel:SetText(onImport and L("Cancel") or L("Close"))
    w.mark:SetShown(not onImport)
    w.status:ClearAllPoints()
    w.status:SetPoint("LEFT", onImport and 12.3 or 35.9, UI.theme.TEXT_LIFT)
    w.status:SetText(onImport and L("Paste the text with Ctrl+V.") or L("Copy the text or select the rows you need."))
    w.foot.buttons({ w.example, w.cancel, w.import, w.copy })
    w.pasted = false
    UI.common.collectPaste(w.box, title == "scan" and function(pasted)
        w.pasted = pasted
        w.ghost:SetText((U.cut(pasted, 60):gsub("|", "||")) .. "…")
        w.status:SetText(UI.common.pastedNote(pasted))
    end, onImport)
    w.box:SetText(value or "")
    w.ghost:SetShown(w.box:GetText() == "" and w.ghostText ~= "")
    UI.common.showWindow(w)
    w.box:SetFocus()
    w.box:HighlightText()
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.dumpFrame = dumpFrame
UI.common.num = num
UI.common.pointsOf = pointsOf
UI.common.regionLine = regionLine
