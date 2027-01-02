-- Forever Flip window: the Advisor pages (F.Advisor): Plan, Stock review, Gathering, To learn, Houses,
-- Rivals and Warehouse. One page with seven views (advisor:<view>), each its own table over one chart and one
-- action bar; the figures come from F.Advisor, which never touches the window. Locals of the earlier
-- UI files come through UI.shared.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local button = S.button
local icon = S.icon
local table_ = S.table_
local text = S.text
local nameOf = S.nameOf

UI.advisorView = "plan"
UI.advisorGather = "mining"
UI.advisorStock = "chars"

local VIEWS = {
    plan = {
        { "Name", nil, nil, "What to do now, the most gold a minute first. Click a row to go there." },
        {
            "Gold",
            121,
            nil,
            "What you gain: profit for buying, what the auction house pays above a merchant for posting, the merchant's money for junk.",
            money = true,
        },
        { "Minutes", 74.1, nil, "About how long it takes." },
        { "Per minute", 121, nil, "Gold a minute; for a quick turnover, its return a day.", money = true },
    },
    positions = {
        { "Name", nil, nil, "Stock you bought and have not sold." },
        { "Qty", 61.4, nil, "Units held." },
        { "Cost each", 124.1, nil, "What one unit cost you, lost deposits included.", money = true },
        {
            "Sells at",
            115.9,
            nil,
            "The price My items would post at. Orange: the market is below your minimum, shown is what buyers pay now.",
            money = true,
        },
        { "Result", 168.6, nil, "What all of it brings at that price after the cut, less what it cost.", money = true },
        { "Days", 71.9, nil, "Days the market needs to take all of it (Est./day)." },
        { "Do", 107.9, nil, "Sell now, wait, hold, or take it to a merchant." },
    },
    gather = {
        { "Name", nil, nil, "Materials of the profession chosen below." },
        { "Price", 113.8, nil, "The usual price of one unit.", money = true },
        { "Est./day", 111.6, nil, "Units the market takes a day." },
        {
            "Market a day",
            152.6,
            nil,
            "Gold a day the market pays for it: more than it is worth to gather is not sold.",
            money = true,
        },
        { "You have", 111.6, nil, "Units in your bags, bank and mail." },
        { "Long price", 165.6, nil, "The price over the last weeks (30-day average).", money = true },
    },
    houses = {
        { "Name", nil, nil, "Items cheap in one auction house of the realm that sell in another." },
        { "Buy in", 79.1, nil, "The house to buy in." },
        { "Price", 89.6, nil, "The cheapest price seen there.", money = true },
        { "Sell in", 79.8, nil, "The house to sell in." },
        { "Sells at", 89.6, nil, "The usual price there (its cut is taken off the gain).", money = true },
        { "Gain", 130.3, nil, "What one unit leaves after that house's cut.", money = true },
        { "Est./day", 87.8, nil, "Units the house you sell in takes a day." },
        {
            "Carry",
            63.6,
            nil,
            "The most to take: what that house sells in a day, less what is already listed there.",
        },
        { "Seen", 95.6, nil, "How long ago the buy price was seen. Grey: more than a day ago, it may be gone." },
    },
    rivals = {
        { "Name", nil, nil, "Sellers who were the cheapest when you checked the price of your items." },
        { "Your item", 289.7, nil, "Your item they were last cheapest on; +N: how many more." },
        { "Undercut you", 156, nil, "Times their lot was under your last price in the last 7 days." },
        { "Cheapest", 116.4, nil, "The cheapest price of that item now.", money = true },
        { "Last seen", 124.6, nil, "When they were last the cheapest." },
        { "Advice", 143.9, nil, "Whether to fight them for the price." },
    },
    chars = {
        { "Name", nil, nil, "What your characters of this realm hold, in bags, bank and mail." },
        { "Characters", 285.7, nil, "Which character holds it; with several, how many each." },
        { "Units", 105.8, nil, "All of them together." },
        { "Value", 176.1, nil, "At the usual price.", money = true },
    },
    learn = {
        { "Name", nil, nil, "What a recipe you have not learned makes. Your skill is high enough to learn it now." },
        {
            "Profit",
            121,
            nil,
            "What one craft leaves at the prices now, after the materials and the cut.",
            money = true,
        },
        { "Est./day", 87.8, nil, "Units the market takes a day." },
        { "To learn", 121, nil, "The trainer's price, or the cheapest recipe on sale.", money = true },
        { "From", 220, nil, "Who teaches it, or the recipe to buy." },
        { "Pays back", 110, nil, "Crafts until the profit has paid for learning it." },
    },
    merchants = {
        { "Name", nil, nil, "Items merchants sell only a few of at a time." },
        { "Merchant", 200, nil, "Who sells it." },
        { "Zone", 180, nil, "Where." },
        { "Price", 110, nil, "The merchant's price of one.", money = true },
        { "A visit", 130, nil, "What the most seen at once brings on the auction house after the cut.", money = true },
    },
}

local VERDICT = {
    sell_now = "Sell now",
    vendor = "To a merchant",
    slow = "Slow: price lower",
    wait = "Wait",
    hold = "Hold",
}

local VERDICT_TONE = { sell_now = "good", vendor = "white" }

local ACTION = {
    buy = "Buy the deals found (%d)",
    post = "Post your items (%d)",
    vendor = "Sell junk to a merchant (%d)",
    undercut = "Repost undercut auctions (%d)",
    liquidate = "Sell stock that loses value (%d)",
    winter = "Sell your Winter Veil goods (%d)",
    sniper = "Turn on the sniper",
    scan = "Run a full scan",
    goodday = "Good day to sell (%d)",
    cooldown = "Craft what is off its cooldown (%d)",
    restock = "Restock what you keep (%d)",
    essences = "Turn essences (%d)",
}
local GOTO = {
    buy = "deals:all",
    post = "sell",
    undercut = "undercuts",
    liquidate = "advisor:positions",
    winter = "sell",
    goodday = "sell",
    cooldown = "crafting",
    restock = "crafting",
    total = "deals:all",
    siteplan = "deals:shop",
    siteitem = "deals:shop",
}

-- The picture of each action of the plan.
local ACTION_ICON = {
    buy = "tag",
    post = "coins",
    vendor = "shopping-cart",
    undercut = "chevron-down",
    liquidate = "shopping-bag",
    winter = "clock",
    sniper = "crosshair",
    scan = "search",
    goodday = "trending-up",
    cooldown = "refresh-cw",
    restock = "layers",
    essences = "refresh-cw",
    details = "layers",
}

-- Why an action of the plan is worth doing, in one line: the best of what it is made of, or what is
-- known when nothing of it has a price.
local REASON = {
    buy = { "Best: %s, %s profit.", "They cost less than they usually sell for." },
    post = { "Best: %s, %s more than a merchant pays.", "They are in your bags and not on sale yet." },
    vendor = { "Best: %s, %s from a merchant.", "A merchant pays at least what a sale would leave." },
    undercut = { "Acting should bring %s more than waiting.", "Someone sells cheaper, but waiting pays as much." },
    liquidate = { nil, "They sell slowly or below cost: waiting costs more." },
    winter = { nil, "Winter Veil lasts until 2 January, and few buy them after it." },
    goodday = { "%s sells dearer than usual now: %s.", nil },
    cooldown = { "Best: %s, %s profit.", nil },
    restock = { nil, "You hold fewer than the number you set." },
    essences = { "Buy %d %s for %s, make %d %s and post them at %s.", nil },
    sniper = { nil, "It watches for cheap new lots between full scans." },
    scan = { nil, "No prices here yet: the other advice needs them." },
    details = { nil, "The deals that fit your budget, with what they should bring." },
}

local GROUP = { mining = "Mining", herbalism = "Herbalism", skinning = "Skinning", cloth = "Cloth" }

local function money(c)
    return U.finite(c) and U.money(math.floor(c + 0.5)) or "—"
end

-- What the hover of a plan's line says beside one of its items.
function UI.common.planValue(e)
    if e.left then
        return string.format(L("ready in %s"), UI.duration(e.left))
    end
    return e.note or e.gold and money(e.gold) or e.count and ("x" .. e.count) or ""
end

-- Where a recipe of the To learn view comes from.
function UI.common.learnFrom(e)
    return e.item and nameOf("i:" .. e.item) or e.from or L("trainer")
end

function UI.common.learnEmpty()
    return L(
        F.AH.isRetail() and "The recipe book covers WoW Forever only."
            or "No recipe to learn now brings a profit, or the prices are missing: a full scan gives them."
    )
end

local function signed(c)
    if not U.finite(c) then
        return "—"
    end
    if c < 0 then
        return UI.C.bad .. UI.theme.minus() .. U.money(math.floor(-c + 0.5)) .. "|r"
    end
    return UI.C.good .. U.money(math.floor(c + 0.5)) .. "|r"
end

local function ago(at)
    if not U.finite(at) then
        return "—"
    end
    local s = math.max(0, F.Engine.clock() - at)
    if s < 3600 then
        return string.format(L("%d min ago"), math.floor(s / 60))
    elseif s < 86400 then
        return string.format(L("%d h ago"), math.floor(s / 3600))
    end
    return string.format(L("%d days ago"), math.floor(s / 86400))
end

local function sellsIn(days)
    if not U.finite(days) then
        return "—"
    elseif days <= 0 then
        return UI.sentence(L("at once"))
    elseif days < 1 then
        return string.format(L("%d h"), math.max(1, math.floor(days * 24 + 0.5)))
    end
    return string.format("%.1f %s", days, L("days"))
end

-- Profit against cost: "+35%", and from ten times the money on, "x12".
local function returnText(ratio)
    if ratio >= 9 then
        return "x" .. math.floor(ratio + 1.5)
    end
    return "+" .. UI.pct(ratio) .. "%"
end

local function houseName(scope)
    local side = tostring(scope):match("%-(%a+)$")
    return L(side or tostring(scope))
end

-- Fills the rows of a table from `list` with `fill(row, entry)`; the rest are hidden.
local function reasonOf(a)
    local text = REASON[a.id]
    if not text then
        return nil
    end
    local best = a.items and a.items[1]
    if a.id == "undercut" then
        return (a.gold or 0) > 0 and string.format(L(text[1]), money(a.gold)) or L(text[2])
    elseif a.id == "essences" and best then
        local from, into = U.linkTitle(best.from) or best.from, U.linkTitle(best.into) or best.into
        return string.format(L(text[1]), best.qty, from, money(best.cost), best.makes, into, money(best.sell))
    elseif text[1] and best then
        local value = best.note or (best.gold or 0) > 0 and money(best.gold)
        if value then
            return string.format(L(text[1]), U.linkTitle(best.name) or best.name, value)
        end
    end
    return text[2] and L(text[2]) or nil
end

-- What tells an entry of a view from the others, so that the row chosen stays chosen on a redraw.
local function entryID(e)
    return table.concat({
        tostring(e.key or e.id or e.name),
        tostring(e.from or e.npc or e.siteItem or ""),
        tostring(e.to or e.siteScope or ""),
        e.keys and e.name or "",
    }, "|")
end

local function fillRows(t, list, fill, picked)
    t.count = t.total or #list
    for i, r in ipairs(t.rows) do
        local e = list[i]
        if e then
            r.key, r.link, r.historyID = nil, nil, nil
            r.advisorPlan, r.advisorItem = nil, nil
            r.advisorStockScope, r.advisorStockItem, r.advisorStockName = nil, nil, nil
            r.advisorOwnStock = nil
            r.advisorHideTab, r.advisorHideRow = nil, nil
            r.reason = nil
            r.pick = picked and entryID(e) or nil
            fill(r, e)
            r.selected:SetShown(picked ~= nil and e == picked)
            r:Show()
        else
            r.key = nil
            r:Hide()
        end
    end
end

-- Beside the plan: the gold there is for buying, and the stock.
local SIDE_WIDTH, SIDE_GAP = 259, 7
local function sideCard(p, title, linkText, page)
    local th = UI.theme
    local c = th.rgb
    local card = CreateFrame("Frame", nil, p)
    card:SetWidth(SIDE_WIDTH)
    th.panel(card, c.panel, c.line)
    local head = text(card, "GameFontHighlightSmall")
    head:SetFontObject(th.tracked("ForeverFlipCardHead", 10.1, c.word))
    head:SetPoint("LEFT", card, "TOPLEFT", 13.2, -16.2 + th.TEXT_LIFT)
    head:SetText(th.caps(L(title)))
    local rule = th.rect(card, "ARTWORK", 0, c.line)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", card, "TOPLEFT", 13.2, -28)
    rule:SetPoint("TOPRIGHT", card, "TOPRIGHT", -13.2, -28)
    card.lines = {}
    function card.line(name)
        local y = -41.6 - #card.lines * 21.05 + th.TEXT_LIFT
        local label, value = text(card, "GameFontHighlightSmall"), text(card, "GameFontHighlightSmall")
        label:SetFontObject(th.text("ForeverFlipCardFact", 11.4, c.bone))
        value:SetFontObject(th.strong("ForeverFlipCardFactValue", 11.4, c.bone))
        value:SetPoint("RIGHT", card, "TOPRIGHT", -13.2, y)
        value:SetJustifyH("RIGHT")
        label:SetPoint("LEFT", card, "TOPLEFT", 13.2, y)
        label:SetPoint("RIGHT", value, "LEFT", -8, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        label:SetText(L(name))
        value.label = label
        card.lines[#card.lines + 1] = value
        card:SetHeight(62.4 + #card.lines * 21.05)
        return value
    end
    local link = CreateFrame("Button", nil, card)
    link:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 13.2, 9.7)
    link:SetHeight(19.3)
    local caption = text(link, "GameFontHighlightSmall")
    caption:SetFontObject(th.text("ForeverFlipCardLink", 11.4, c.word))
    caption:SetPoint("LEFT", link, "LEFT", 0, th.TEXT_LIFT)
    caption:SetText(L(linkText))
    local arrow = link:CreateTexture(nil, "OVERLAY")
    th.asset(arrow, "icon-chevron-right", 14.9, 14.9)
    arrow:SetPoint("LEFT", caption, "RIGHT", 4.4, -th.TEXT_LIFT)
    local function ink(color)
        caption:SetTextColor(color[1], color[2], color[3])
        arrow:SetVertexColor(color[1], color[2], color[3])
    end
    ink(c.word)
    link:SetScript("OnEnter", function()
        ink(c.white)
    end)
    link:SetScript("OnLeave", function()
        ink(c.word)
    end)
    link:SetScript("OnClick", function()
        F.Engine.input()
        UI.show(page)
    end)
    function card.fit()
        link:SetWidth((tonumber((caption:GetStringWidth())) or 90) + 20)
    end
    card.fit()
    card.link = link
    return card
end

local function createSide(p)
    local budget = sideCard(p, "Trading budget", "Buying limits", "settings")
    budget:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
    budget.gold = budget.line("Gold on hand")
    budget.visit = budget.line("Visit budget")
    budget.deal = budget.line("Deal cap")
    local stock = sideCard(p, "Stock", "Review stock", "advisor:positions")
    stock:SetPoint("TOPRIGHT", budget, "BOTTOMRIGHT", 0, -SIDE_GAP)
    stock.sale = stock.line("For sale")
    stock.listed = stock.line("Listed")
    stock.undercut = stock.line("Undercut")
    UI.advisorBudget, UI.advisorStockCard = budget, stock
end

-- A limit with the share it stands for: "Visit budget • 80%".
local function limitName(key, name)
    local s = F.db.settings
    local unit = F.Rules.unit(s, key)
    local share = unit == "percent" and tonumber(s[key])
    return share and share >= 0 and L(name) .. " • " .. F.Rules.show(key, unit, share) or L(name)
end

local function refreshSide(shown)
    local budget, stock = UI.advisorBudget, UI.advisorStockCard
    budget:SetShown(shown)
    stock:SetShown(shown)
    if not shown then
        return
    end
    local purse, counts = F.Advisor.purse(), F.Advisor.counts()
    local none = UI.C.dim .. L("no limit") .. "|r"
    budget.gold:SetText(U.money(purse.gold))
    budget.visit.label:SetText(limitName("spendLimit", "Visit budget"))
    budget.visit:SetText(purse.visit and U.money(purse.visit) or none)
    budget.deal.label:SetText(limitName("spendShare", "Deal cap"))
    budget.deal:SetText(purse.deal and U.money(purse.deal) or none)
    stock.sale:SetText(counts.sale)
    stock.listed:SetText(counts.listed)
    stock.undercut:SetText(counts.undercut > 0 and UI.C.bad .. counts.undercut .. "|r" or "0")
    budget.fit()
    stock.fit()
end

-- The plan is a card that ends at its last row, with the two side cards beside it. The other views
-- have the chart of the row chosen and the action bar under their table.
local PLAN_SIZE = { row = 45.7, head = 30, icon = 14.9, gap = 8.8, even = true }
local PAD = 8.8
local RIVAL_SIZE = { row = 34.25, head = 30.25, icon = 1, gap = 0 }
local GO = { houses = { "Between houses", "transfer" }, learn = { "Levelling", "levelling" } }
function UI.createAdvisor(p)
    local list = UI.pageList(p, 0, true, UI.PAGE_FOOT)
    UI.advisorPage, UI.advisorList = p, list
    p.ffFilterList = list
    UI.advisorTables, UI.advisorPick = {}, {}
    local footed = {}
    for name, columns in pairs(VIEWS) do
        local t = table_(list, columns, 13, function(row)
            if name ~= "plan" then
                -- The bar's button acts on the row chosen, and the chart shows its item.
                UI.advisorPick[name] = row.pick
                UI.refresh()
            elseif row.action == "details" or row.action == "header" then
                UI.planExpanded = row.action == "details"
                UI.advisorTables.plan.offset = 0
                UI.refresh()
            elseif GOTO[row.action] then
                UI.show(GOTO[row.action])
            elseif row.action == "essences" then
                UI.openHouseItem(row.items[1].key, row.items[1].qty)
            elseif row.action == "sniper" then
                F.Deals.setSniper(true)
                F.Advisor.cache.plan = nil
                UI.refresh()
            elseif row.action == "scan" then
                if UI.scanStep(true) then
                    UI.scanClick()
                end
            elseif row.action == "vendor" then
                F.Engine.notify("open_merchant")
                UI.refresh()
            elseif row.fastKey then
                local key = row.fastKey
                UI.common.clearDealFilter()
                UI.show("deals:all")
                UI.revealDeal = key -- the list scrolls to it
                UI.selectDeal(key, true)
            end
        end, nil, name == "plan" and PLAN_SIZE or name == "rivals" and RIVAL_SIZE or UI.PAGE_SIZE)
        t.show(false)
        UI.advisorTables[name] = t
        if name ~= "plan" then
            footed[#footed + 1] = t
        end
    end
    UI.advisorFoot = UI.tableFoot(list, footed)
    -- A rival is a name without a picture; the item stands in the next column, with its own.
    for _, r in ipairs(UI.advisorTables.rivals.rows) do
        r.icon:SetAlpha(0)
        r.rim:Hide()
        local cell = r.cols[1]
        r.item = r:CreateTexture(nil, "ARTWORK")
        r.item:SetSize(22.8, 22.8)
        r.itemRim = UI.theme.itemRim(r, r.item)
        cell:SetJustifyH("LEFT")
        function cell.placeInColumn()
            r.item:SetPoint("LEFT", r, "RIGHT", cell.ffRight - cell.ffWidth + PAD - 3, 0)
            cell:SetPoint("RIGHT", r, "RIGHT", cell.ffRight, UI.theme.TEXT_LIFT)
            cell:SetWidth(cell.ffWidth - PAD - 27.7)
        end
        cell.placeInColumn()
    end
    -- A plan row names what it is made of.
    UI.advisorTables.plan.rowTooltip = function(row)
        if row.advisorPlan then
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            GameTooltip:SetText(row.name:GetText() or "", 1, 1, 1)
            GameTooltip:AddLine(
                L(
                    row.advisorItem and "Right-click to remove this section from Advisor."
                        or "Right-click to remove this plan from Advisor."
                ),
                0.7,
                0.7,
                0.7,
                true
            )
            UI.tipShow(GameTooltip)
            return true
        end
        if row.action == "header" then
            GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
            GameTooltip:SetText(L("Click to close the list."), 1, 1, 1)
            UI.tipShow(GameTooltip)
            return true
        end
        local items = type(row.items) == "table" and row.items or {}
        local reason = rawget(row, "reason")
        if not items[1] and not reason then
            return false
        end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.name:GetText() or "", 1, 1, 1)
        if reason then
            GameTooltip:AddLine(reason, 0.7, 0.7, 0.7, true)
        end
        for i = 1, math.min(5, #items) do
            local e = items[i]
            local value = UI.common.planValue(e)
            UI.tipPair(GameTooltip, e.name, value, 1, 0.82, 0)
        end
        if #items > 5 then
            GameTooltip:AddLine(string.format(L("and %d more"), #items - 5), 0.7, 0.7, 0.7)
        end
        UI.tipShow(GameTooltip)
        return true
    end
    UI.advisorTables.plan.rightClick = UI.advisorRightClick
    UI.advisorTables.positions.rightClick = UI.advisorRightClick
    for tab in pairs(F.Advisor.HIDE_TABS) do
        if UI.advisorTables[tab] then
            UI.advisorTables[tab].rightClick = UI.advisorRightClick
        end
    end
    UI.advisorTables.positions.rowTooltip = function(row)
        if not (row.advisorStockScope or rawget(row, "advisorOwnStock")) then
            return false
        end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.name:GetText() or "", 1, 1, 1)
        GameTooltip:AddLine(L("Right-click to remove this stock row from Advisor."), 0.7, 0.7, 0.7, true)
        UI.tipShow(GameTooltip)
        return true
    end
    -- A house row tells what carrying it takes.
    UI.advisorTables.houses.rowTooltip = function(row)
        local e = row.house
        if type(e) ~= "table" then
            return false
        end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetText(row.name:GetText() or "", 1, 1, 1)
        UI.tipPair(GameTooltip, L("Return"), UI.pctText(e.gain), 1, 0.82, 0)
        UI.tipPair(GameTooltip, L("Listed there"), tostring(e.listed or "?"), 1, 0.82, 0)
        if e.carryMost >= 1 then
            local least = e.carry < e.carryMost and e.carry .. "–" or ""
            UI.tipPair(GameTooltip, L("Carry"), least .. e.carryMost, 1, 0.82, 0)
        end
        UI.tipPair(GameTooltip, L("Bag slots for the most"), tostring(e.slots), 1, 0.82, 0)
        UI.tipPair(GameTooltip, L("Cost of the most"), money(e.buy * e.carryMost), 1, 0.82, 0)
        UI.tipShow(GameTooltip)
        return true
    end
    -- A rival's row names every item of yours they sell.
    UI.advisorTables.rivals.rowTooltip = function(row)
        local e = row.rival
        if type(e) ~= "table" then
            return false
        end
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetText(e.name, 1, 1, 1)
        for i = 1, math.min(8, #e.keys) do
            GameTooltip:AddLine(nameOf(e.keys[i]), 1, 1, 1)
        end
        if #e.keys > 8 then
            GameTooltip:AddLine(string.format(L("and %d more"), #e.keys - 8), 0.7, 0.7, 0.7)
        end
        UI.tipPair(GameTooltip, L("Times the cheapest"), tostring(e.cheapest), 1, 0.82, 0)
        UI.tipShow(GameTooltip)
        return true
    end
    createSide(p)
    UI.advisorInsight = UI.buildInsight(p, UI.PAGE_FOOT + UI.PAGE_GAP)
    local bar = UI.actionBar(p)
    UI.advisorBar = bar
    UI.advisorButtons = {}
    UI.advisorButtons.history = button(bar, "Update from history", 155, UI.common.updateFromHistory)
    -- The page where the row chosen is traded.
    UI.advisorGo = button(bar, "For sale", 118, function()
        local go = GO[UI.advisorView]
        local e = UI.advisorPicked
        local key = e and (e.keys and e.keys[1] or e.key)
        if go then
            UI.show(go[2])
        elseif key and F.Trade.bagCount(key) > 0 then
            UI.sellStock(key)
        else
            UI.show("sell:sale")
        end
    end)
    UI.barButton(UI.advisorGo, true)
    UI.advisorButtons.hardcore = button(bar, "Capital guard", 110, function()
        UI.applyPreset("hardcore")
        F.Engine.notify("saved")
        UI.refresh()
    end)
    UI.barButton(UI.advisorButtons.hardcore, true)
    UI.advisorButtons.sellers = button(bar, "Ignore seller", 130, function()
        local names = {}
        for _, rival in ipairs(F.Advisor.rivals()) do
            names[#names + 1] = rival.name
        end
        UI.showSellers(names)
    end)
    UI.advisorMore = UI.barMenu(bar, { UI.advisorButtons.sellers })
    -- What the view lists: the materials of a profession, or whose stock.
    UI.advisorKind = UI.selectField(bar, 118, function()
        if UI.advisorView == "stock" then
            return { { L("Characters"), "chars" }, { L("Merchants"), "merchants" } }, UI.advisorStock
        end
        local items = {}
        for i, g in ipairs(F.Advisor.GATHER_ORDER) do
            items[i] = { L(GROUP[g]), g }
        end
        return items, UI.advisorGather
    end, function(kind)
        if UI.advisorView == "stock" then
            UI.advisorStock = kind
        else
            UI.advisorGather = kind
        end
        UI.refresh()
    end)
    UI.advisorKind:SetHeight(UI.PAGE_ROW)
end

-- What stands under the table of the view shown, and the room the table leaves for it.
local function layoutPage()
    local view, list, page = UI.advisorView, UI.advisorList, UI.advisorPage
    local plan = view == "plan"
    local guard = plan and F.Advisor.hardcore()
    UI.advisorFoot:SetShown(not plan)
    UI.advisorFoot.note:SetText("")
    UI.advisorInsight.frame:SetShown(not plan)
    UI.advisorBar:SetShown(not plan or guard)
    UI.advisorGo:SetShown(not plan)
    UI.advisorGo:SetText(L(GO[view] and GO[view][1] or "For sale"))
    UI.advisorButtons.hardcore:SetShown(guard)
    UI.advisorButtons.history:SetShown(view == "houses")
    UI.advisorButtons.sellers:SetShown(view == "rivals")
    UI.advisorKind:SetShown(view == "gather" or view == "stock")
    if view == "gather" or view == "stock" then
        UI.advisorKind.show()
    end
    UI.barButtons(
        UI.advisorBar,
        { UI.advisorKind, UI.advisorButtons.history },
        { UI.advisorMore, UI.advisorButtons.hardcore, UI.advisorGo }
    )
    list.footerHeight = plan and 0 or UI.TABLE_FOOT
    list.roomHeight = nil
    if not plan then
        list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, UI.PAGE_FOOT + 2 * UI.PAGE_GAP + UI.DEAL_DETAIL)
    end
end

-- The plan's card is as high as its rows: a short plan is a short card.
local function fitPlan(t, count)
    local list, page = UI.advisorList, UI.advisorPage
    local height = tonumber((page:GetHeight())) or 0
    local bottom = F.Advisor.hardcore() and UI.PAGE_FOOT + UI.PAGE_GAP or 0
    if height > bottom then
        list.roomHeight = math.min(t.cardHeight(math.min(count, #t.rows)), height - bottom)
        bottom = height - list.roomHeight
    end
    list:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -SIDE_WIDTH - SIDE_GAP, bottom)
end

-- The rows of a view: sorted, the chosen one marked (the first until the player chooses) and shown
-- on the chart. `note` says in the hover of the count what the page is about.
local function showList(t, name, all, value, fill, note)
    local shown = t.sort(all, value)
    local wanted, picked = UI.advisorPick[name], nil
    for _, e in ipairs(wanted and t.sorted or {}) do
        if entryID(e) == wanted then
            picked = e
            break
        end
    end
    picked = picked or t.sorted and t.sorted[1] or shown[1]
    UI.advisorPicked = picked
    fillRows(t, shown, fill, picked)
    UI.advisorFoot.tiles[1]:set(#all, nil, note)
    local key = picked and (picked.keys and picked.keys[1] or picked.key)
    UI.previewMarket(
        UI.advisorInsight,
        key,
        picked and (picked.exit or picked.sell or picked.usual),
        false,
        picked and not picked.keys and picked.id or nil,
        picked and not picked.keys and picked.name or nil
    )
end

local refresh = {}

function refresh.plan(t)
    local A = F.Advisor
    local rows = {}
    for _, a in ipairs(A.shownPlan()) do
        rows[#rows + 1] = a
    end
    -- The Plan chip counts its actions alone, not the best buys and plans under them.
    UI.advisorPlanCount = #rows
    -- Imported plans and the hardcore controls keep the whole plan in view.
    local plans = F.Plans.list(F.Engine.scope())
    local optional = not (plans[1] or A.hardcore()) and #rows > 0
    t.brief = optional and not UI.planExpanded
    for i = 1, t.brief and #rows or 0 do
        if rows[i].id == "buy" then
            rows[#rows + 1] = { id = "details" }
            break
        end
    end
    local basket = not t.brief and A.shownBasket()
    if basket and basket.deals[1] then
        rows[#rows + 1] = { id = "header" }
        local all = {}
        for i, f in ipairs(basket.deals) do
            if i <= 5 then
                rows[#rows + 1] = { id = "fast", fast = f }
            end
            -- The hover names five of them.
            all[i] = { name = i <= A.PLAN_NAMED and nameOf(f.deal.key, f.deal.link) or nil, gold = f.gain }
        end
        rows[#rows + 1] = { id = "total", items = all, basket = basket }
    end
    -- The site's plans for this auction house (F.Plans), with what is left to buy of each item.
    for _, p in ipairs(plans) do
        rows[#rows + 1] = { id = "siteplan", plan = p }
        for _, row in ipairs(F.Plans.items(p)) do
            if tonumber(row.item) then
                rows[#rows + 1] = { id = "siteitem", plan = p, row = row, left = F.Plans.left(p, row) }
            end
        end
    end
    fitPlan(t, #rows)
    local white, word = UI.theme.rgb.white, UI.theme.rgb.word
    fillRows(t, t.window(rows), function(r, a)
        -- The row may have held an action's icon before the list moved.
        UI.theme.releaseIcon(r.icon)
        r.icon:SetTexture(nil)
        r.icon:SetVertexColor(white[1], white[2], white[3])
        -- An action's glyph is no item: it stands without the frame of an item's picture.
        r.rim.bare = a.id ~= "siteitem" and a.id ~= "fast"
        r.rim:SetShown(not r.rim.bare)
        r.action, r.fastKey, r.items = a.id, nil, a.items
        r.advisorPlan, r.advisorItem = a.plan, a.row
        r.reason = reasonOf(a)
        t.rowNote(r, r.reason)
        if a.id == "header" then
            -- These deals are counted in days and return, not in minutes: their own column names.
            r.name:SetText(UI.C.gold .. L("Best buys for your gold") .. "|r")
            r.cols[1]:SetText(UI.C.gold .. L("Expected") .. "|r")
            r.cols[2]:SetText(UI.C.gold .. L("Sells in") .. "|r")
            r.cols[3]:SetText(UI.C.gold .. L("Return") .. "|r")
        elseif a.id == "siteplan" then
            r.name:SetText(UI.C.gold .. string.format(L("Site plan: %s"), tostring(a.plan.title or a.plan.id)) .. "|r")
            r.cols[1]:SetText(UI.C.gold .. L("Buy up to") .. "|r")
            r.cols[2]:SetText(UI.C.gold .. L("Left") .. "|r")
            r.cols[3]:SetText(UI.C.gold .. L("Sell at") .. "|r")
        elseif a.id == "siteitem" then
            local id, row = tonumber(a.row.item), a.row
            r.historyID = id
            r.icon:SetTexture(icon(id) or 134400)
            r.name:SetText(nameOf("i:" .. id))
            r.cols[1]:SetText(money(tonumber(row.max)))
            local want = tonumber(row.quantity)
            r.cols[2]:SetText(
                a.left == nil and "—"
                    or a.left == 0 and (UI.C.good .. L("done") .. "|r")
                    or string.format("%d / %d", a.left, want)
            )
            r.cols[3]:SetText(row.action == "buy_and_vendor" and L("merchant") or money(tonumber(row.target)))
        elseif a.id == "fast" then
            local d = a.fast.deal
            local item = U.parseKey(d.key)
            r.icon:SetTexture(item and icon(item.id) or 134400)
            r.fastKey = d.key
            r.name:SetText(nameOf(d.key, d.link))
            r.cols[1]:SetText(signed(a.fast.gain))
            r.cols[2]:SetText(sellsIn(a.fast.days))
            r.cols[3]:SetText(returnText(a.fast.gain / d.cost))
        elseif a.id == "total" then
            local b = a.basket
            r.name:SetText(UI.C.gold .. string.format(L("In all: %d deals for %s"), #b.deals, money(b.cost)) .. "|r")
            r.cols[1]:SetText(signed(b.gain))
            r.cols[2]:SetText("")
            r.cols[3]:SetText(returnText(b.gain / b.cost))
        elseif a.id == "details" then
            UI.theme.asset(r.icon, "icon-" .. ACTION_ICON.details)
            r.icon:SetVertexColor(word[1], word[2], word[3])
            r.name:SetText(L("Best buys for your gold"))
            for _, cell in ipairs(r.cols) do
                cell:SetText("—")
            end
        else
            UI.theme.asset(r.icon, "icon-" .. (ACTION_ICON[a.id] or "coins"))
            r.icon:SetVertexColor(word[1], word[2], word[3])
            local label = (a.reviews or 0) > 0
                    and string.format(L("Buy the deals found (%d, %d more to review)"), a.count, a.reviews)
                or string.format(L(ACTION[a.id]), a.count)
            r.name:SetText(label)
            r.cols[1]:SetText(a.gold and money(a.gold) or "—")
            r.cols[2]:SetText(a.minutes < 1 and "<1" or string.format("%.0f", a.minutes))
            r.cols[3]:SetText(a.gold and UI.C.good .. money(a.gold / a.minutes) .. "|r" or "—")
        end
    end)
    if #rows == 0 then
        t.explain(L("Nothing to do right now: scan the auction house or check your items."), UI.scanStep())
    else
        t.empty:Hide()
    end
end

function refresh.positions(t)
    local all = F.Advisor.positions()
    local loss, now = 0, 0
    for _, e in ipairs(all) do
        now = now + (e.net and e.net * e.qty or 0)
        if e.verdict == "sell_now" then
            loss = loss + 1
        end
    end
    local cap = F.Advisor.capital()
    local summary = string.format(
        L("Stock cost %s  •  Estimated net proceeds for priced items %s  •  Sell now %d"),
        money(cap.stock),
        money(now),
        loss
    )
    local advice =
        L("Sell now flags a loss with over 2 days to sell, or stock held 3+ days without a price or sales estimate.")
    showList(t, "positions", all, function(e, column)
        return ({ nameOf(e.key, nil, e.name), e.qty, e.unit, e.exit, e.result, e.days, VERDICT[e.verdict] })[column]
    end, function(r, e)
        local item = U.parseKey(e.key)
        r.key, r.stockKey = e.key, e.key
        r.advisorStockScope, r.advisorStockItem, r.advisorStockName = e.siteScope, e.siteItem, e.name
        r.advisorOwnStock = not e.site and e.key or nil
        r.icon:SetTexture(item and icon(item.id) or 134400)
        r.name:SetText(nameOf(e.key, nil, e.name))
        if e.site then
            r.name:SetText(r.name:GetText() .. "  " .. UI.C.dim .. L("site") .. "|r")
        end
        r.cols[1]:SetText(e.qty)
        r.cols[2]:SetText(money(e.unit))
        r.cols[3]:SetText(e.floored and UI.C.warn .. money(e.exit) .. "|r" or money(e.exit))
        r.cols[4]:SetText(signed(e.result))
        r.cols[5]:SetText(e.days and (UI.perDay(e.days):gsub("%.0$", "")) or "—")
        r.cols[6]:SetText(UI.C[VERDICT_TONE[e.verdict] or "warn"] .. L(VERDICT[e.verdict]) .. "|r")
    end, summary .. "\n" .. advice)
    if #all == 0 then
        t.explain(
            L("No stock bought for resale. What you buy to sell again is reviewed here."),
            UI.pageStep("Open Deals", "deals:all")
        )
    else
        t.empty:Hide()
    end
end

function refresh.gather(t)
    local g = UI.advisorGather
    local all = F.Advisor.visible("gather", F.Advisor.gathering(g))
    local lines = { string.format(L("%s: what the market pays for, most gold a day first."), L(GROUP[g])) }
    for i, p in ipairs(F.Advisor.processing(g)) do
        if i > 3 then
            break
        end
        lines[#lines + 1] = string.format(
            L("%s: %s%d%% against selling the materials (%s)."),
            p.name,
            p.gain >= 0 and "+" or "",
            UI.pct(p.gain),
            L(p.gain > 0.1 and "craft it" or "sell the materials")
        )
    end
    showList(t, "gather", all, function(e, column)
        return ({ column == 1 and nameOf(e.key), e.usual, e.perDay, e.market, e.have, e.long })[column]
    end, function(r, e)
        r.advisorHideTab, r.advisorHideRow = "gather", e
        r.key = e.key
        r.icon:SetTexture(icon(e.id))
        r.name:SetText(nameOf(e.key))
        r.cols[1]:SetText(money(e.usual))
        r.cols[2]:SetText(e.perDay and UI.perDay(e.perDay) or "—")
        r.cols[3]:SetText(money(e.market))
        r.cols[4]:SetText(e.have > 0 and e.have or "—")
        r.cols[5]:SetText(money(e.long))
    end, table.concat(lines, "\n"))
    if #all == 0 then
        t.explain(L("No prices of these materials yet: a full scan gives them."), UI.scanStep(true))
    else
        t.empty:Hide()
    end
end

function refresh.houses(t)
    F.Analytics.opened("houses")
    local all, scopes = F.Advisor.houses("page")
    local status = F.Advisor.housesStatus()
    UI.advisorButtons.history:SetEnabled(not status.working)
    all = F.Advisor.visible("houses", all or {})
    local note = string.format(L("Houses scanned on this realm: %d."), scopes)
        .. "  •  "
        .. UI.common.reportAge(status, "Comparing auction houses…")
        .. "\n"
        .. L(
            "A faction house and the neutral one can be used by one character: buy in one, carry it, post in the other. The neutral house takes 15%, a faction house 5%."
        )
    showList(t, "houses", all, function(e, column)
        return ({
            column == 1 and nameOf(e.key),
            e.from,
            e.buy,
            e.to,
            e.sell,
            e.gain * e.buy,
            e.perDay,
            e.carryMost,
            e.at,
        })[column]
    end, function(r, e)
        r.advisorHideTab, r.advisorHideRow = "houses", e
        local item = U.parseKey(e.key)
        r.key = e.key
        r.icon:SetTexture(item and icon(item.id) or 134400)
        r.name:SetText(nameOf(e.key))
        r.cols[1]:SetText(houseName(e.from))
        r.cols[2]:SetText(e.fresh and money(e.buy) or UI.C.dim .. money(e.buy) .. "|r")
        r.cols[3]:SetText(houseName(e.to))
        r.cols[4]:SetText(money(e.sell))
        r.cols[5]:SetText(signed(e.gain * e.buy))
        r.cols[6]:SetText(UI.perDay(e.perDay))
        r.house = e
        r.cols[7]:SetText(math.max(0, e.carryMost))
        r.cols[8]:SetText(e.fresh and ago(e.at) or UI.C.dim .. ago(e.at) .. "|r")
    end, note)
    UI.advisorFoot.note:SetText(UI.common.reportAge(status, "Comparing auction houses…"))
    if not status.calculated then
        UI.advisorFoot.tiles[1]:set("—", nil, note)
    end
    if #all > 0 then
        t.empty:Hide()
    elseif status.working then
        t.explain(L("Comparing auction houses…"))
    elseif not status.calculated then
        t.explain(L("No market calculation yet. Run a full scan or update from history."))
    else
        t.explain(
            scopes < 2
                    and L(
                        "Only one auction house of this realm is scanned. Scan another (the neutral one in a goblin town) to compare."
                    )
                or L("No item is cheap in one house and selling in another by 20% or more."),
            UI.pageStep("Between houses", "transfer")
        )
    end
end

function refresh.rivals(t)
    local all = F.Advisor.visible("rivals", F.Advisor.rivals())
    local avoid = 0
    for _, e in ipairs(all) do
        avoid = avoid + (e.avoid and 1 or 0)
    end
    local note = string.format(L("Sellers seen: %d, not worth fighting: %d."), #all, avoid)
        .. "\n"
        .. L("Check prices on your items to see who is cheapest. Undercuts count only for items you have posted.")
        .. "\n"
        .. L("5 undercuts in 7 days: reposting only lowers the price. Hold the item or sell another.")
    local prices = {}
    for _, e in ipairs(all) do
        prices[e] = e.keys[1] and F.Advisor.lowest(e.keys[1])
    end
    showList(t, "rivals", all, function(e, column)
        return ({
            e.name,
            e.keys[1] and nameOf(e.keys[1]),
            e.under,
            prices[e],
            e.at,
            e.avoid and 2 or e.under > 0 and 1 or 0,
        })[column]
    end, function(r, e)
        r.advisorHideTab, r.advisorHideRow = "rivals", e
        local key = e.keys[1]
        local item = key and U.parseKey(key)
        r.item:SetTexture(item and icon(item.id) or 134400)
        r.rival = e
        r.name:SetText(e.name)
        local what = key and UI.listName((nameOf(key):gsub("|h%[(.-)%]|h", "|h%1|h"))) or "—"
        r.cols[1]:SetText(e.items > 1 and (what .. " +" .. (e.items - 1)) or what)
        r.cols[2]:SetText(e.under)
        r.cols[3]:SetText(money(prices[e]))
        r.cols[4]:SetText(ago(e.at))
        r.cols[5]:SetText(
            e.avoid and UI.C.bad .. L("Do not fight") .. "|r"
                or e.under > 0 and UI.C.warn .. L("Watch") .. "|r"
                or UI.C.good .. L("Fine") .. "|r"
        )
    end, note)
    if #all == 0 then
        t.explain(
            L("No seller seen yet: Check prices on My items or My auctions names the cheapest seller."),
            UI.pageStep("My auctions", "auctions")
        )
    else
        t.empty:Hide()
    end
    UI.advisorButtons.sellers:SetEnabled(#all > 0)
end

function UI.common.holders(e)
    local names = {}
    for who in pairs(e.owners) do
        names[#names + 1] = who
    end
    table.sort(names)
    if #names > 1 then
        for i, who in ipairs(names) do
            names[i] = who .. " " .. e.owners[who]
        end
    end
    return table.concat(names, ", ")
end

-- Who holds it and how many each: "Lasqa • 16 / Mira • 24".
local function holdersText(e)
    local names = {}
    for who, count in pairs(e.owners) do
        names[#names + 1] = who .. " • " .. count
    end
    table.sort(names)
    return table.concat(names, " / ")
end

local STOCK_NOTE =
    "Characters: every item your characters of this realm hold. Merchants: items sold a few at a time, and what a visit brings on the auction house."

function refresh.chars(t)
    local all = F.Advisor.visible("chars", F.Advisor.warehouse())
    showList(t, "chars", all, function(e, column)
        return ({ column == 1 and nameOf(e.key), holdersText(e), e.total, e.value })[column]
    end, function(r, e)
        r.advisorHideTab, r.advisorHideRow = "chars", e
        r.key = e.key
        r.icon:SetTexture(icon(e.id))
        r.name:SetText(nameOf(e.key))
        r.cols[1]:SetText(holdersText(e))
        r.cols[2]:SetText(e.total)
        r.cols[3]:SetText(money(e.value))
    end, L(STOCK_NOTE))
    if #all == 0 then
        t.explain(
            L(
                "Nothing recorded yet: each character's bags are read as they change, the bank and the mail when they open."
            )
        )
    else
        t.empty:Hide()
    end
end

function refresh.learn(t)
    local all = F.Advisor.visible("learn", F.Advisor.learnable())
    showList(
        t,
        "learn",
        all,
        function(e, column)
            return ({ column == 1 and nameOf(e.key), e.profit, e.perDay, e.cost, UI.common.learnFrom(e), e.crafts })[column]
        end,
        function(r, e)
            r.advisorHideTab, r.advisorHideRow = "learn", e
            r.key = e.key
            r.icon:SetTexture(icon(e.id))
            r.name:SetText(nameOf(e.key))
            r.cols[1]:SetText(signed(e.profit))
            r.cols[2]:SetText(e.perDay and UI.perDay(e.perDay) or "—")
            r.cols[3]:SetText(money(e.cost))
            r.cols[4]:SetText(UI.common.learnFrom(e))
            r.cols[5]:SetText(tostring(e.crafts))
        end,
        L(
            "Recipes your skill already allows, with a profit at the prices now. A trainer you visited shows the real price."
        )
    )
    if #all == 0 then
        t.explain(UI.common.learnEmpty(), UI.scanStep(true))
    else
        t.empty:Hide()
    end
end

function refresh.merchants(t)
    local all = F.Advisor.visible("merchants", F.Advisor.limited())
    showList(t, "merchants", all, function(e, column)
        return ({ e.key and nameOf(e.key, nil, e.name) or e.name, e.npc, e.zone, e.price, e.visit })[column]
    end, function(r, e)
        r.advisorHideTab, r.advisorHideRow = "merchants", e
        r.key, r.historyID = e.key, e.id
        r.icon:SetTexture(icon(e.id))
        r.name:SetText(e.key and nameOf(e.key, nil, e.name) or e.name)
        r.cols[1]:SetText(e.npc or "—")
        r.cols[2]:SetText(e.zone or "—")
        r.cols[3]:SetText(money(e.price))
        r.cols[4]:SetText(signed(e.visit))
    end, L(STOCK_NOTE))
    if #all == 0 then
        t.explain(L("No merchant with limited stock seen yet: open a merchant's window to record it."))
    else
        t.empty:Hide()
    end
end

-- The warning on My items and Undercuts when a seller not worth fighting is the cheapest.
function UI.rivalLine(key)
    local name, under = F.Advisor.rivalOn(key)
    if not name then
        return nil
    end
    return UI.C.bad
        .. string.format(
            L(
                "%s undercut you %d times in 7 days and is the cheapest now: posting again will likely only lower the price."
            ),
            name,
            under
        )
        .. "|r"
end

function UI.refreshAdvisor()
    if not UI.advisorTables then
        return
    end
    local view = UI.advisorView or "plan"
    local name = view
    if view == "stock" then
        name = UI.advisorStock
    end
    for key, t in pairs(UI.advisorTables) do
        t.show(key == name)
    end
    local t = UI.advisorTables[name]
    if not t or not refresh[name] then
        return
    end
    layoutPage()
    refresh[name](t)
    if view == "plan" and t.total == 0 then
        fitPlan(t, 0) -- the explanation is known now, with its lines and its button
    end
    refreshSide(view == "plan")
    -- Populate the other tabs once on entry to a new market. Reuse those
    -- counts on redraws, refreshing each view from its table as it is opened.
    local market = F.Engine.scope()
    if UI.advisorCountScope ~= market or not UI.advisorCounts then
        UI.advisorCounts = {}
        UI.advisorCountScope = market
        local A = F.Advisor
        local sources = {
            plan = A.shownPlan,
            positions = A.positions,
            rivals = A.rivals,
            learn = A.learnable,
            gather = function()
                return A.gathering(UI.advisorGather)
            end,
            stock = UI.advisorStock == "merchants" and A.limited or A.warehouse,
        }
        for tab, read in pairs(sources) do
            if tab ~= view then
                local rows = read()
                UI.advisorCounts[tab] = #rows
            end
        end
    end
    -- Compared in the background: at once it stopped the game for two to three seconds on the first
    -- visit. The count joins the menu once the rows are there (Advisor.housesStep redraws the page).
    if view ~= "houses" then
        local rows = not F.Analytics.due("houses") and F.Advisor.houses("count")
        UI.advisorCounts.houses = rows and #rows or nil
    end
    UI.advisorCounts[view] = view == "plan" and UI.advisorPlanCount or t.count
    if view == "houses" and not F.Advisor.housesStatus().calculated then
        UI.advisorCounts.houses = nil -- still comparing: no count yet, not a count of none
    end
    if UI.theme and UI.theme.chipCount then
        for v, n in pairs(UI.advisorCounts) do
            local row = UI.menuKids and UI.menuKids["advisor:" .. v]
            if row then
                UI.theme.chipCount(row, n)
            end
        end
        if UI.chips and UI.layoutChips then
            UI.layoutChips(UI.chips)
        end
    end
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.ago = ago
UI.common.sellsIn = sellsIn
UI.common.signed = signed
UI.common.returnText = returnText
UI.common.houseName = houseName
