-- The numbers of the Settings pages: which unit each is typed in, its limits, how it is read and
-- shown, and the text a player copies out (Settings, Data, Export settings). No game API, no
-- window: the Modern and the Classic pages both build from this list.
--
-- A field is one saved number and one unit, "percent" or "exact" (settings.settingsUnits). The two
-- are never saved side by side: 50g stays 50g when the wallet grows, and 80% stays 80%.
--   fixed    both units are the same saved number (a return, a confidence, seconds of a default):
--            the unit is only how it is shown, and changing it changes nothing else
--   gold     the gold a share is taken of (Deals.goldBase): the number is converted at the gold
--            there is when the player switches
--   neither  a share of each item's own price or stock: there is no one amount to convert to, so
--            the other unit starts empty
--   none     what "no limit" is saved as: 0, or Market.NO_LIMIT where 0 already means "nothing"
--   view     does not change which deals there are or their prices: no new evaluation
local F = ForeverFlip
local U, M = F.Util, F.Market
local R = {}
F.Rules = R

local text = F.Locale.text
local NONE = M.NO_LIMIT
local HUGE = 1e10 -- copper: a million gold, more than the game lets a character hold

local function number(value)
    -- Four decimals of a percent are enough to read; the saved number keeps the rest.
    return (string.format("%.14g", math.floor(value * 10000 + 0.5) / 10000))
end

-- Copper as it can be typed back: "2g 5s 3c", without the parts that are 0.
local function coins(copper)
    copper = math.floor(copper + 0.5)
    local out = {}
    for _, coin in ipairs({ { 10000, "g" }, { 100, "s" }, { 1, "c" } }) do
        local n = math.floor(copper / coin[1])
        copper = copper - n * coin[1]
        if n > 0 then
            out[#out + 1] = string.format("%.0f", n) .. coin[2]
        end
    end
    return out[1] and table.concat(out, " ") or "0c"
end

-- Lower case for the Latin letters alone: the client's own lower() goes byte by byte with the
-- system's code page, which broke the two bytes of "×", "с" and "хв", so a box refused the very
-- text it showed.
local function lower(input)
    return (input:gsub("[A-Z]", string.lower))
end

-- A plain number with an allowed unit after it.
local function plain(input, ...)
    local digits, unit = input:gsub(",", "."):match("^%s*(%d*%.?%d*)%s*(.-)%s*$")
    local value = tonumber(digits)
    if not value then
        return nil
    end
    if unit ~= "" then
        local known = false
        for i = 1, select("#", ...) do
            known = known or unit == select(i, ...)
        end
        if not known then
            return nil
        end
    end
    return value
end

local function money(input, bare)
    -- The Cyrillic letter on the key of "c" looks the same.
    input = input:gsub("с", "c")
    if input:match("^%s*[%d%.,]+%s*$") then
        input = input .. bare
    end
    return U.parseMoney(input, true)
end

-- How each kind of number is shown and read. `f`: the field's unit, for the kinds with a base.
local KINDS = {
    percent = {
        show = function(v)
            return number(v * 100) .. "%"
        end,
        read = function(input)
            local n = plain(input, "%")
            return n and n / 100
        end,
    },
    -- vendorMargin has always been saved as a whole percent (20, not 0.2).
    whole = {
        show = function(v)
            return number(v) .. "%"
        end,
        read = function(input)
            return plain(input, "%")
        end,
    },
    -- A percent of a fixed default: 100% of 4 seconds. `whole`: of a count, so 33% of 40 is 13.
    share = {
        show = function(v, f)
            return number(v / f.base * 100) .. "%"
        end,
        read = function(input, f)
            local n = plain(input, "%")
            n = n and n / 100 * f.base
            return n and f.whole and math.floor(n + 0.5) or n
        end,
    },
    points = {
        show = function(v)
            return number(v * 100)
        end,
        read = function(input)
            local n = plain(input, "%")
            return n and n / 100
        end,
    },
    -- A plain number that need not be whole: 0.5 sales a day.
    count = {
        show = number,
        read = function(input)
            return plain(input)
        end,
    },
    units = {
        whole = true,
        show = function(v)
            return string.format("%.0f", v)
        end,
        read = function(input)
            return plain(input)
        end,
    },
    seconds = {
        show = function(v)
            return number(v) .. " " .. text("s")
        end,
        read = function(input)
            return plain(input, "s", "sec", text("s"), text("sec"))
        end,
    },
    minutes = {
        show = function(v)
            return number(v) .. " " .. text("min")
        end,
        read = function(input)
            return plain(input, "m", "min", text("min"))
        end,
    },
    -- Copper. A bare number is silver, as in every money box of the addon.
    money = {
        show = coins,
        read = function(input)
            return money(input, "s")
        end,
    },
    -- Copper of a budget: a bare number is gold.
    budget = {
        show = coins,
        read = function(input)
            return money(input, "g")
        end,
    },
    -- The same budget where it has always been saved in gold.
    gold = {
        show = function(v)
            return coins(v * 10000)
        end,
        read = function(input)
            local copper = money(input, "g")
            return copper and copper / 10000
        end,
    },
    -- The windows' scale, saved as a whole percent: 85% is 0.85×.
    factor = {
        show = function(v)
            return number(v / 100) .. "×"
        end,
        read = function(input)
            local n = plain(input, "×", "x", "х", "Х") -- the last two are Cyrillic
            return n and n * 100
        end,
    },
    -- A return as the profit of each gold spent: 35% is 35s.
    rate = {
        show = function(v)
            return coins(v * 10000)
        end,
        read = function(input)
            local copper = money(input, "s")
            return copper and copper / 10000
        end,
    },
}

local function unit(kind, max, hint, min, base, whole)
    return { kind = kind, min = min or 0, max = max, hint = hint, base = base, whole = whole }
end

-- Label, the unit the number was always saved in, both units. The hints name what a share is taken
-- of; the range is added on hover (R.range).
local function field(label, native, percent, exact, more)
    local f = more or {}
    f.label, f.native, f.percent, f.exact = label, native, percent, exact
    return f
end

R.FIELDS = {
    dealMinProfit = field(
        "Minimum profit",
        "exact",
        unit("percent", 0.95, "Of net sale proceeds • 0 off"),
        unit("money", HUGE, "Per deal after fees • 0 off")
    ),
    dealMinROI = field(
        "Return on cost",
        "percent",
        unit("percent", 10, "Of purchase cost"),
        unit("rate", 10, "Profit per 1g spent • 0 off"),
        { fixed = true }
    ),
    minProfit = field(
        "Resale profit",
        "exact",
        unit("percent", 0.95, "Of net sale proceeds"),
        unit("money", HUGE, "After fees and lost deposits")
    ),
    minROI = field(
        "Resale return",
        "percent",
        unit("percent", 10, "Of purchase cost"),
        unit("rate", 10, "Profit per 1g spent"),
        { fixed = true }
    ),
    disenchantMaxLoss = field(
        "Disenchant risk",
        "percent",
        unit("percent", 1, "Highest chance of a loss"),
        unit("points", 1, "Chances of a loss out of 100"),
        { fixed = true, none = 1 }
    ),
    vendorMinProfit = field(
        "Profit per unit",
        "exact",
        unit("percent", 0.95, "Of the vendor price per unit"),
        unit("money", HUGE, "For each unit sold")
    ),
    vendorMinDeal = field(
        "Total profit",
        "exact",
        unit("percent", 0.95, "Of the total vendor payout"),
        unit("money", HUGE, "All units in the deal")
    ),
    vendorMinROI = field(
        "Vendor return",
        "percent",
        unit("percent", 10, "Of purchase cost"),
        unit("rate", 10, "Profit per 1g spent"),
        { fixed = true }
    ),
    spendShare = field(
        "One deal",
        "percent",
        unit("percent", 1, "Of wallet"),
        unit("budget", HUGE, "Per purchase in gold"),
        { gold = "wallet", none = NONE }
    ),
    itemShare = field(
        "One item",
        "percent",
        unit("percent", 1, "Of wallet incl. stock"),
        unit("budget", HUGE, "Gold including current stock"),
        { gold = "wallet", none = NONE }
    ),
    alertMinProfit = field(
        "Profit for an alert",
        "exact",
        unit("percent", 10, "Of the deal cost"),
        unit("money", HUGE, "Per deal in chat and banners"),
        { view = true }
    ),
    allMinSaleChance = field(
        "Minimum sale chance",
        "percent",
        unit("percent", 0.9, "Confidence in the resale"),
        unit("points", 0.9, "Confidence points out of 100"),
        { fixed = true, view = true }
    ),
    allMaxGold = field(
        "Maximum deal cost",
        "exact",
        unit("percent", 1, "Of wallet • 0 unlimited"),
        unit("gold", 1e6, "Gold per deal • 0 unlimited"),
        { gold = "wallet", none = 0, view = true }
    ),
    spendLimit = field(
        "Visit budget",
        "exact",
        unit("percent", 1, "Of starting gold • 0 unlimited"),
        unit("gold", 1e6, "Gold per visit • 0 unlimited"),
        { gold = "visit", none = 0 }
    ),
    medianItemGold = field(
        "Per item",
        "exact",
        unit("percent", 1, "Of wallet per item type"),
        unit("gold", 1e6, "Gold for one item type"),
        { gold = "wallet", none = NONE }
    ),
    medianDayGold = field(
        "Per day",
        "exact",
        unit("percent", 1, "Of starting gold • 0 off"),
        unit("gold", 1e6, "Daily gold limit • 0 off"),
        { gold = "day", none = NONE }
    ),
    medianShare = field(
        "Per reset",
        "percent",
        unit("percent", 1, "Of remaining gold • 0 off"),
        unit("budget", HUGE, "Gold per reset • 0 off"),
        { gold = "wallet", none = NONE }
    ),
    vendorMargin = field(
        "Vendor price margin",
        "percent",
        unit("whole", 90, "Deduct from the vendor price"),
        unit("money", HUGE, "Deduct per unit")
    ),
    leaveLots = field(
        "Leave for others",
        "exact",
        unit("percent", 0.95, "Of the available units"),
        unit("units", 100000, "Units to leave listed")
    ),
    sellMinReturn = field(
        "Minimum profit",
        "percent",
        unit("percent", 10, "Of cost, net of fees"),
        unit("money", HUGE, "Net profit per unit")
    ),
    minPricePercent = field(
        "Price floor",
        "percent",
        unit("percent", 10, "Of usual price • 0 off"),
        unit("money", HUGE, "Minimum per unit • 0 off")
    ),
    reserveShare = field(
        "Keep in bags",
        "percent",
        unit("percent", 1, "Of each item in your bags"),
        unit("units", 100000, "Units of each item"),
        { view = true }
    ),
    stackShare = field(
        "Stack size",
        "percent",
        unit("percent", 1, "Of the units you hold", 0.01),
        unit("units", 100000, "Units per stack, up to its limit", 1),
        { view = true }
    ),
    listingCap = field(
        "Active listing cap",
        "exact",
        unit("percent", 1, "Of sellable lots • 0 unlimited"),
        unit("units", 100000, "Lots per item • 0 unlimited"),
        { none = 0, view = true }
    ),
    relistGain = field(
        "Gain to relist",
        "percent",
        unit("percent", 10, "Of current price after fees"),
        unit("money", HUGE, "Extra profit per unit"),
        { view = true }
    ),
    undercutPercent = field(
        "Undercut by",
        "percent",
        unit("percent", 1, "Of lowest price • 0 for 1c"),
        unit("money", HUGE, "Per unit • 0 for 1c")
    ),
    maxPricePercent = field(
        "Ignore prices above",
        "percent",
        unit("percent", 10, "Of usual price • 0 off"),
        unit("money", HUGE, "Maximum per unit • 0 off")
    ),
    sniperMinPrice = field(
        "Lowest unit price",
        "exact",
        unit("percent", 1, "Of wallet • 0 off"),
        unit("money", HUGE, "Per unit • 0 off"),
        { gold = "wallet", none = 0, view = true }
    ),
    sniperMaxPrice = field(
        "Highest unit price",
        "exact",
        unit("percent", 1, "Of wallet • 0 unlimited"),
        unit("money", HUGE, "Per unit • 0 unlimited"),
        { gold = "wallet", none = 0, view = true }
    ),
    sniperMinUnits = field(
        "Least units on sale",
        "exact",
        unit("percent", 10, "Of a full stack • 0 off"),
        unit("units", 100000, "Units on sale now • 0 off"),
        { view = true }
    ),
    alertDuration = field(
        "Banner duration",
        "exact",
        unit("share", 60, "Of the default 4 seconds", 1, 4),
        unit("seconds", 60, "Seconds on screen", 1),
        { fixed = true, view = true }
    ),
    alertRepeatMinutes = field(
        "Repeat after",
        "exact",
        unit("share", 1440, "Of the default 10 minutes", 0, 10),
        unit("minutes", 1440, "Minutes before the next alert"),
        { fixed = true, view = true }
    ),
    -- What a found offer must pass (Market.CHECKS).
    resaleMinSales = field(
        "Sales a day",
        "exact",
        unit("percent", 100, "Of one sale a day • 0 off"),
        unit("count", 100, "Least at the resale price • 0 off"),
        { fixed = true }
    ),
    resaleDays = field(
        "Days of sales to buy",
        "exact",
        unit("percent", 30, "Of one day's sales", 0.1),
        unit("count", 30, "Most units, in days of sales", 0.1),
        { fixed = true, none = NONE }
    ),
    resaleNewUnits = field(
        "Units of a new item",
        "exact",
        unit("share", 1000, "Of the default 2 units", 0, 2, true),
        unit("units", 1000, "Units after one pair of scans"),
        { fixed = true, none = NONE }
    ),
    resetDays = field(
        "Days of sales to buy",
        "exact",
        unit("share", 30, "Of the default 3 days", 0.3, 3),
        unit("count", 30, "Most units, in days of sales", 0.3),
        { fixed = true, none = NONE }
    ),
    resetMinSaleChance = field(
        "Least sale chance",
        "percent",
        unit("percent", 0.9, "That the whole reset sells • 0 off"),
        unit("points", 0.9, "Points out of 100 • 0 off"),
        { fixed = true }
    ),
    resetMaxLots = field(
        "Auctions to buy",
        "exact",
        unit("share", 1000, "Of the default 40 auctions", 1, 40, true),
        unit("units", 1000, "Most auctions of one reset", 1),
        { fixed = true, none = NONE }
    ),
    resetMaxCuts = field(
        "Undercuts expected",
        "exact",
        unit("percent", 100, "Of one undercut before it sells"),
        unit("count", 100, "Most before its units sell"),
        { fixed = true, none = NONE }
    ),
    bidMinSales = field(
        "Sales a day",
        "exact",
        unit("percent", 100, "Of one sale a day • 0 off"),
        unit("count", 100, "Else at the vendor price • 0 off"),
        { fixed = true }
    ),
    bidsKept = field(
        "Bids kept",
        "exact",
        unit("share", 1000, "Of the default 100 bids", 1, 100, true),
        unit("units", 1000, "Best bids of a full scan", 1),
        { fixed = true }
    ),
    tripMinReturn = field(
        "Return of a trip",
        "percent",
        unit("percent", 10, "Of purchase cost • 0 off"),
        unit("rate", 10, "Profit per 1g spent • 0 off"),
        { fixed = true }
    ),
    scanRows = field(
        "Lots kept",
        "exact",
        unit("share", 200, "Of the default 40 lots", 5, 40, true),
        unit("units", 200, "Cheapest ones, for each item", 5),
        { fixed = true }
    ),
}

-- The windows' scale is typed like the numbers above, but it is not one of them: no profile sets it,
-- and a settings package carries it as an option (R.OPTIONS).
local SCALE = field(
    "Window scale",
    "percent",
    unit("whole", 130, "Of default size • 70–130%", 70),
    unit("factor", 130, "Scale factor • 0.7–1.3×", 70),
    { fixed = true, view = true }
)
local function fieldOf(key)
    return R.FIELDS[key] or key == "uiScalePercent" and SCALE or nil
end
R.field = fieldOf

-- What a trading profile sets. The first eight are the limits a profile had before Buying and
-- Selling joined it: a profile saved then holds only these.
R.CORE = {
    "minROI",
    "minProfit",
    "vendorMinProfit",
    "vendorMinDeal",
    "vendorMinROI",
    "spendShare",
    "itemShare",
    "alertMinProfit",
}
R.PROFILE = {
    "dealMinProfit",
    "dealMinROI",
    "disenchantMaxLoss",
    "minROI",
    "minProfit",
    "vendorMinProfit",
    "vendorMinDeal",
    "vendorMinROI",
    "spendShare",
    "itemShare",
    "alertMinProfit",
    "allMinSaleChance",
    "allMaxGold",
    "spendLimit",
    "medianItemGold",
    "medianDayGold",
    "medianShare",
    "vendorMargin",
    "leaveLots",
    "sellMinReturn",
    "minPricePercent",
    "reserveShare",
    "stackShare",
    "listingCap",
    "relistGain",
    "undercutPercent",
    "maxPricePercent",
    "resaleMinSales",
    "resaleDays",
    "resaleNewUnits",
    "resetDays",
    "resetMinSaleChance",
    "resetMaxLots",
    "resetMaxCuts",
    "bidMinSales",
    "bidsKept",
    "tripMinReturn",
    "scanRows",
}
-- Switches, and the one check with a list to choose from (bidTime).
R.SWITCHES = {
    "profileLimits",
    "allReadyOnly",
    "allHideWeak",
    "belowMin",
    "matchLowest",
    "sellHideNoHistory",
    "sellHideBelowFloor",
    "resaleSeenOnly",
    "resaleNeedsData",
    "skipNeverSold",
    "resetNeedsGain",
    "hideOverGold",
    "countHeld",
    "bidTime",
    "capUsual",
    "capPaid",
    "capGap",
    "capSources",
    "lowerUnsold",
    "carryLimit",
    "disenchantKnown",
    "reviewLeads",
    "flagStale",
    "matchPrice",
    "skipOwn",
    "adaptivePrice",
}
-- The checks every profile keeps, All Deals too, because without them the profit shown is not real or
-- the offer cannot be used. Settings marks them, and only the player turns one off.
R.EXCLUSIVE = {
    resetNeedsGain = true,
    capUsual = true,
    capPaid = true,
    capGap = true,
    capSources = true,
    lowerUnsold = true,
    carryLimit = true,
    disenchantKnown = true,
}
-- The strategies of Deals, All, in the order of their switches: setting, name, route (DealAll.lua).
R.STRATEGIES = {
    { "allFlip", "Resale", "flip" },
    { "allMedian", "Market reset", "median" },
    { "allBids", "Bids", "bids" },
    { "allVendor", "To vendor", "vendor" },
    { "allTransfer", "Between houses", "transfer" },
    { "allShop", "Shopping list", "shop" },
    { "allDisenchant", "Disenchant", "disenchant" },
}
for _, strategy in ipairs(R.STRATEGIES) do
    R.SWITCHES[#R.SWITCHES + 1] = strategy[1]
end

function R.nativeUnits()
    local out = {}
    for key, f in pairs(R.FIELDS) do
        out[key] = f.native
    end
    return out
end

function R.unit(s, key)
    local f = fieldOf(key)
    local chosen = M.unit(s, key)
    return (chosen == "percent" or chosen == "exact") and chosen or f and f.native
end

function R.valid(key, chosen, value)
    local f = fieldOf(key)
    local spec = f and (chosen == "percent" or chosen == "exact") and f[chosen]
    if not spec or not U.finite(value) then
        return false
    end
    if value == NONE then
        return f.none == NONE
    end
    -- A number typed at the limit is not refused for the last bit of a division.
    if value < spec.min - 1e-9 or value > spec.max * (1 + 1e-9) then
        return false
    end
    local kind = KINDS[spec.kind]
    return not (kind.whole or spec.whole or spec.kind == "money" or spec.kind == "budget") or value % 1 == 0
end

function R.show(key, chosen, value)
    local f = fieldOf(key)
    if not U.finite(value) then
        return ""
    end
    if f.none ~= nil and value == f.none then
        return text("no limit")
    end
    local spec = f[chosen]
    return KINDS[spec.kind].show(value, spec)
end

-- The number in a box, or nil when it is not one this field takes. Nothing is rounded or cut to
-- fit: a number out of range is the player's to correct.
function R.read(key, chosen, input)
    local f = fieldOf(key)
    input = tostring(input or ""):match("^%s*(.-)%s*$")
    local none = text("no limit")
    if f.none ~= nil and (input == "-" or input:lower() == none:lower() or lower(input) == "no limit") then
        return f.none
    end
    input = lower(input)
    local spec = f[chosen]
    local value = KINDS[spec.kind].read(input, spec)
    if not value or value == NONE or not R.valid(key, chosen, value) then
        return nil
    end
    return value
end

-- The number in the other unit with the same worth now, or nil when there is none: `gold` is the
-- copper a share of this field is taken of. 0 and "no limit" mean the same in both.
function R.convert(key, value, to, gold)
    local f = fieldOf(key)
    if f.fixed or value == NONE then
        return value
    end
    local spec = f[to]
    if value == 0 then
        return spec.min <= 0 and 0 or nil
    end
    if not f.gold or not U.finite(gold) or gold <= 0 then
        return nil
    end
    local scale = f.exact.kind == "gold" and 10000 or 1
    if to == "exact" then
        return math.max(1, math.floor(gold * value + 1e-6)) / scale
    end
    -- More than there is allows as much as all of it.
    return math.min(spec.max, value * scale / gold)
end

function R.hint(key, chosen)
    return text(fieldOf(key)[chosen].hint)
end

function R.range(key, chosen)
    local f = fieldOf(key)
    local spec = f[chosen]
    local kind = spec.kind
    if kind == "money" or kind == "rate" then
        return text("Type silver, or an amount like 1g 20s 5c.")
    elseif kind == "budget" or kind == "gold" then
        return f.none ~= nil and text("Type gold, an amount like 1g 20s 5c, or no limit.")
            or text("Type gold, or an amount like 1g 20s 5c.")
    elseif kind == "units" then
        return string.format(text("Type a whole number from %d."), spec.min)
    end
    return string.format(text("Type %s to %s."), KINDS[kind].show(spec.min, spec), KINDS[kind].show(spec.max, spec))
end

-- The unit of a field is part of its value only when the number means something else in the other.
local function sameUnit(key, a, b)
    return a == b or R.FIELDS[key].fixed or false
end

-- Writes `values` (settings by key) with their units. Returns what changed: any calculation, a
-- vendor one, anything at all.
function R.apply(s, values, units)
    local priced, vendor, any = false, false, false
    s.settingsUnits = type(s.settingsUnits) == "table" and s.settingsUnits or R.nativeUnits()
    for key, value in pairs(values) do
        local f = R.FIELDS[key]
        if f then
            local chosen = units and units[key] or f.native
            local before = R.unit(s, key)
            local moved = s[key] ~= value or value ~= 0 and value ~= NONE and not sameUnit(key, before, chosen)
            s.settingsUnits[key] = chosen
            s[key] = value
            any = any or moved
            if moved and not f.view then
                priced = true
                vendor = vendor or key:match("^vendor") ~= nil or key:match("^deal") ~= nil
                vendor = vendor or key == "leaveLots" or key == "spendLimit"
            end
        elseif key ~= "units" and s[key] ~= value then
            s[key], any = value, true
            priced = priced or M.CHECKS[key] ~= nil
        end
    end
    return priced, vendor, any
end

function R.matches(s, values, units)
    for key, value in pairs(values) do
        if key ~= "units" then
            if s[key] ~= value then
                return false
            end
            local f = R.FIELDS[key]
            if
                f
                and value ~= 0
                and value ~= NONE
                and not sameUnit(key, R.unit(s, key), units and units[key] or f.native)
            then
                return false
            end
        end
    end
    return true
end

local function validSwitch(key, value)
    if key == "belowMin" then
        return value == "hold" or value == "min"
    elseif key == "bidTime" then
        return value == 0 or value == 1 or value == 2 or value == 3
    end
    return type(value) == "boolean"
end

-- Gives settings, a saved profile or a package of a version before Market.CHECKS had settings the
-- checks they ran with. All Deals promises no limits, so what equals it gets the values it has now. An
-- older saved profile lacks some of the switches, so a value that is not there is not compared.
function R.fillChecks(values, units)
    local from = F.Data.PRESETS.allDeals
    for key, value in pairs(from) do
        if M.CHECKS[key] == nil and values[key] ~= nil and values[key] ~= value then
            from = M.CHECKS
            break
        end
    end
    for key in pairs(M.CHECKS) do
        values[key] = from[key]
        if units and R.FIELDS[key] then
            units[key] = R.FIELDS[key].native
        end
    end
end

-- What three of the cards set up to 3.7.0. The others set the same as now.
-- stylua: ignore
local EARLIER, EARLIER_NAMES = {
    --                    Opportunity  Capital guard  Vendor hunter
    minProfit          = { 50,          500,           500 },
    minROI             = { 0.1,         0.4,           0.35 },
    vendorMinDeal      = { 5,           1000,          5 },
    vendorMinProfit    = { 5,           15,            5 },
    vendorMinROI       = { 0,           0.05,          0 },
    spendShare         = { 0.85,        0.25,          0.5 },
    itemShare          = { 0.4,         0.1,           0.15 },
    alertMinProfit     = { 20,          100,           100 },
    allReadyOnly       = { false,       true,          true },
    allHideWeak        = { false,       true,          true },
    allMinSaleChance         = { 0.45,        0.8,           0.9 },
    allMaxGold         = { 0.5,         0.15,          25 },
    profileLimits      = { true,        true,          true },
    medianItemGold     = { 0.4,         0.1,           0.15 },
    medianDayGold      = { 0.85,        0.25,          0.35 },
    medianShare        = { 0.8,         0.25,          0.5 },
    spendLimit         = { 1,           0.25,          0.5 },
    vendorMargin       = { 0,           10,            0 },
    leaveLots          = { 0,           2,             1 },
    sellMinReturn      = { 0.08,        0.25,          0.15 },
    minPricePercent    = { 0.85,        0.95,          0.9 },
    belowMin           = { "min",       "hold",        "hold" },
    reserveShare       = { 0,           0.25,          0.15 },
    stackShare         = { 1,           0.5,           1 },
    listingCap         = { 8,           2,             3 },
    relistGain         = { 0.02,        0.12,          0.05 },
    undercutPercent    = { 0.005,       0,             0 },
    maxPricePercent    = { 2.5,         1.5,           1.8 },
    matchLowest        = { true,        false,         true },
    sellHideNoHistory  = { false,       true,          true },
    sellHideBelowFloor = { false,       true,          true },
}, { "aggressive", "hardcore", "vendorHunter" }

-- Settings still equal to one of those cards get what the card sets now, or the page would call them
-- Custom and All would stay as empty as it was. A setting that card did not have moves only from its
-- start value. Returns the profile's name, nil for numbers of the player's own.
function R.renewProfile(s)
    for column, name in ipairs(EARLIER_NAMES) do
        local old, units = {}, { medianItemGold = "percent", medianDayGold = "percent", spendLimit = "percent" }
        units.allMaxGold = name ~= "vendorHunter" and "percent" or nil
        for key, row in pairs(EARLIER) do
            old[key] = row[column]
        end
        if R.matches(s, old, units) then
            local new = {}
            for key, value in pairs(F.Data.PRESETS[name]) do
                if old[key] ~= nil or s[key] == F.Data.DEFAULTS[key] then
                    new[key] = value
                end
            end
            R.apply(s, new, F.Data.PRESET_UNITS[name])
            return name
        end
    end
end

-- The current numbers and switches as a profile of the player's own.
function R.capture(s)
    local out = { units = {} }
    for _, key in ipairs(R.PROFILE) do
        out[key], out.units[key] = s[key], R.unit(s, key)
    end
    for _, key in ipairs(R.SWITCHES) do
        if key == "belowMin" then
            out[key] = s[key] == "hold" and "hold" or "min"
        elseif M.CHECKS[key] ~= nil then
            out[key] = M.check(s, key)
        elseif s[key] == nil then
            out[key] = F.Data.DEFAULTS[key]
        else
            out[key] = s[key] and true or false
        end
    end
    return out
end

-- Keep in bags had a switch of its own (protectStock) in earlier versions; a reserve switched off is
-- a reserve of 0. For the saves and the settings packages those versions wrote.
function R.foldReserve(values)
    if values.protectStock == false then
        values.reserveShare = 0
    end
    values.protectStock = nil
end

-- A saved profile read back: its values and units, or nil when one of the eight limits every
-- profile has is missing or a number is out of range.
function R.profile(source)
    if type(source) ~= "table" then
        return nil
    end
    local values, units = {}, {}
    local saved = type(source.units) == "table" and source.units or {}
    for _, key in ipairs(R.PROFILE) do
        local value = source[key]
        if value ~= nil then
            local chosen = saved[key] or R.FIELDS[key].native
            if not R.valid(key, chosen, value) then
                return nil
            end
            values[key], units[key] = value, chosen
        end
    end
    for _, key in ipairs(R.CORE) do
        if values[key] == nil then
            return nil
        end
    end
    for _, key in ipairs(R.SWITCHES) do
        if validSwitch(key, source[key]) then
            values[key] = source[key]
        end
    end
    return values, units
end

-- Settings package -----------------------------------------------------------------------------
-- Plain lines, so a player can read what they paste: "set KEY VALUE [UNIT]" for a setting, "mine",
-- "mine2" and "mine3" for one of My profiles, "name 2 TEXT" for what the player called it, "end COUNT"
-- last, which tells a text cut short. The reader compares words
-- with the lists below and never runs any of it.
-- Where My profiles are saved, by the word that names each in a package. An earlier version has the
-- first one only and counts the others as lines it does not know.
R.SLOTS = { "mine", "mine2", "mine3" }
R.SLOT_KEYS = { mine = "myProfile", mine2 = "myProfile2", mine3 = "myProfile3" }
R.NAME_LETTERS = 24

-- A profile's name as it may be saved and drawn: one line, no colour codes, 24 letters at most.
function R.profileName(value)
    value = tostring(value or ""):gsub("[%c|]", ""):match("^%s*(.-)%s*$")
    local letters, out = 0, {}
    for letter in value:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        letters = letters + 1
        if letters > R.NAME_LETTERS then
            break
        end
        out[letters] = letter
    end
    return out[1] and table.concat(out) or nil
end

R.PACKAGE = "ForeverFlipSettings"
R.PACKAGE_VERSION = 1

local BOOLEAN = "boolean"
-- Settings that are not numbers with units: true/false, or one of the listed values. Left out on
-- purpose: the language and look (they need a reload), window places, and what is shared with other
-- players, which a pasted text must not turn on.
R.OPTIONS = {
    profileLimits = BOOLEAN,
    reviewLeads = BOOLEAN,
    allReadyOnly = BOOLEAN,
    allHideWeak = BOOLEAN,
    resaleSeenOnly = BOOLEAN,
    resaleNeedsData = BOOLEAN,
    skipNeverSold = BOOLEAN,
    resetNeedsGain = BOOLEAN,
    hideOverGold = BOOLEAN,
    countHeld = BOOLEAN,
    bidTime = { 0, 1, 2, 3 },
    capUsual = BOOLEAN,
    capPaid = BOOLEAN,
    capGap = BOOLEAN,
    capSources = BOOLEAN,
    lowerUnsold = BOOLEAN,
    carryLimit = BOOLEAN,
    disenchantKnown = BOOLEAN,
    matchLowest = BOOLEAN,
    matchPrice = BOOLEAN,
    skipOwn = BOOLEAN,
    flagStale = BOOLEAN,
    adaptivePrice = BOOLEAN,
    sellHideNoHistory = BOOLEAN,
    sellHideBelowFloor = BOOLEAN,
    hideUnlearned = BOOLEAN,
    craftProfitOnly = BOOLEAN,
    craftHideCooldown = BOOLEAN,
    merchantCompare = BOOLEAN,
    belowMin = { "min", "hold" },
    saleMode = { "auto", "quick", "patient" },
    duration = { 0, 1, 2, 3 },
    clearDeals = BOOLEAN,
    clearDealsMinutes = { min = 1, max = 999999 },
    clearDealsOnQuit = BOOLEAN,
    clearDealsOnSwitch = BOOLEAN,
    backgroundSearch = BOOLEAN,
    autoVerify = BOOLEAN,
    sniper = BOOLEAN,
    sniperNoGear = BOOLEAN,
    professionPanel = BOOLEAN,
    professionLowest = BOOLEAN,
    sniperNoMaterials = BOOLEAN,
    sniperNoConsumables = BOOLEAN,
    sniperNoRecipes = BOOLEAN,
    sniperNoOther = BOOLEAN,
    learnBrowsing = BOOLEAN,
    readOtherScans = BOOLEAN,
    alerts = BOOLEAN,
    alertSound = BOOLEAN,
    alertFlash = BOOLEAN,
    alertPosition = { "LEFT", "TOP", "BOTTOM", "RIGHT", "MANUAL" },
    tellAuctions = BOOLEAN,
    soundSold = BOOLEAN,
    soundOutbid = BOOLEAN,
    soundUndercut = BOOLEAN,
    soundExpired = BOOLEAN,
    logSound = BOOLEAN,
    accent = { "violet", "emerald", "amber", "cyan", "rose" },
    moneyStyle = { "coins", "letters", "short" },
    compactRows = BOOLEAN,
    textSize = { "small", "normal", "large" },
    pixelPerfect = BOOLEAN,
    uiScalePercent = { min = 70, max = 130 },
    reduceMotion = BOOLEAN,
    safeColors = BOOLEAN,
    openSimple = BOOLEAN,
    startTab = { "codex", "buy" },
    openPage = { "last", "deals:all", "shop", "sell:sale" },
    highlight = BOOLEAN,
    merchantWindow = BOOLEAN,
    merchantBuyable = BOOLEAN,
    mailWindow = BOOLEAN,
    minimapButton = BOOLEAN,
    windowEdgeDock = BOOLEAN,
    windowLock = BOOLEAN,
    tooltipPrices = BOOLEAN,
    tooltipShift = BOOLEAN,
    tooltipHeading = BOOLEAN,
    tooltipSelling = BOOLEAN,
    tooltipTimes = BOOLEAN,
    tooltipRecommendation = BOOLEAN,
    tooltipDemand = BOOLEAN,
    tooltipReferences = BOOLEAN,
    tooltipChart = BOOLEAN,
    tooltipStock = BOOLEAN,
    tooltipWarnings = BOOLEAN,
    tooltipLevelling = BOOLEAN,
    farmTime = { min = 0, max = 999 },
    farmGold = BOOLEAN,
    farmPanel = BOOLEAN,
    farmSmall = BOOLEAN,
    farmLock = BOOLEAN,
    farmCombat = BOOLEAN,
    farmWorld = { "both", "ore", "herb", "shop", "run", "off" },
    farmDots = { "run", "ore", "herb", "both", "off" },
    farmCan = BOOLEAN,
    farmTip = BOOLEAN,
    farmSkip = BOOLEAN,
    farmCrowded = BOOLEAN,
    farmAddons = BOOLEAN,
}
for _, strategy in ipairs(R.STRATEGIES) do
    R.OPTIONS[strategy[1]] = BOOLEAN
end

local function word(value)
    if type(value) == "number" then
        local short = string.format("%.14g", value)
        return tonumber(short) == value and short or string.format("%.17g", value)
    end
    return tostring(value)
end

-- A value of R.OPTIONS from its word; second value: whether the word was one of them.
local function option(key, given)
    local spec = R.OPTIONS[key]
    if spec == BOOLEAN then
        return given == "true", given == "true" or given == "false"
    end
    if spec.min then
        local n = tonumber(given)
        return n, U.finite(n) and n % 1 == 0 and n >= spec.min and n <= spec.max or false
    end
    for _, value in ipairs(spec) do
        if tostring(value) == given then
            -- "last" stands for the saved nil of "the page open last".
            return not (key == "openPage" and value == "last") and value or nil, true
        end
    end
    return nil, false
end

local function sorted(list)
    local keys = {}
    for key in pairs(list) do
        keys[#keys + 1] = key
    end
    table.sort(keys)
    return keys
end

-- `profile`: the stable key of the card the settings match now and its name, for the reader.
function R.export(s, profile, label)
    local out = { R.PACKAGE .. " " .. R.PACKAGE_VERSION, "addon " .. tostring(F.version) }
    if profile then
        out[#out + 1] = "profile " .. profile .. " " .. tostring(label or profile)
    end
    for _, key in ipairs(sorted(R.FIELDS)) do
        local chosen = R.unit(s, key)
        if R.valid(key, chosen, s[key]) then
            out[#out + 1] = "set " .. key .. " " .. word(s[key]) .. " " .. chosen
        end
    end
    for _, key in ipairs(sorted(R.OPTIONS)) do
        local value = s[key]
        if key == "openPage" and value == nil then
            value = "last"
        elseif key == "openSimple" and value == nil then
            -- Never chosen: where it starts now, because a new install that reads this starts in Simple.
            value = s.mode == "simple"
        end
        if value ~= nil and select(2, option(key, word(value))) then
            out[#out + 1] = "set " .. key .. " " .. word(value)
        end
    end
    for i, slot in ipairs(R.SLOTS) do
        local values, units = R.profile(s[R.SLOT_KEYS[slot]])
        for _, key in ipairs(sorted(values or {})) do
            out[#out + 1] = slot .. " " .. key .. " " .. word(values[key]) .. (units[key] and " " .. units[key] or "")
        end
        local name = values and type(s.profileNames) == "table" and R.profileName(s.profileNames[i])
        if name then
            out[#out + 1] = "name " .. i .. " " .. name
        end
    end
    out[#out + 1] = "end " .. #out
    return table.concat(out, "\n")
end

-- Whole settings or a whole profile written before the checks were settings. A few lines typed by hand
-- are neither and change only what they name.
local function older(values)
    for _, key in ipairs(R.CORE) do
        if values[key] == nil then
            return false
        end
    end
    return values.resaleMinSales == nil
end

-- Reads a package: { version, profile, settings, units, mine (and mine2, mine3), names, unknown = settings this version does
-- not have }, or nil and why: "format" (not a package), "version" (made by a newer addon), "cut"
-- (the text is not whole) or "value" with the line. Nothing is changed here.
function R.import(input)
    local lines = {}
    for line in tostring(input or ""):gmatch("[^\r\n]+") do
        line = line:match("^%s*(.-)%s*$")
        if line ~= "" then
            lines[#lines + 1] = line
        end
    end
    local name, version = (lines[1] or ""):match("^(%S+) (%d+)$")
    if name ~= R.PACKAGE then
        return nil, "format"
    end
    version = tonumber(version)
    -- "%d" also takes bytes of Cyrillic letters, which are no number.
    if not version or version < 1 then
        return nil, "format"
    elseif version > R.PACKAGE_VERSION then
        return nil, "version"
    end
    if tonumber(lines[#lines]:match("^end (%d+)$")) ~= #lines - 1 then
        return nil, "cut"
    end
    local pack = { version = version, settings = {}, units = {}, names = {}, unknown = 0 }
    for i = 2, #lines - 1 do
        local line = lines[i]
        local what, key, value, chosen = line:match("^(%S+) (%S+) ?(%S*) ?(%S*)")
        if what == "profile" then
            pack.profile = key
        elseif what == "name" and R.SLOTS[tonumber(key)] then
            pack.names[tonumber(key)] = R.profileName(line:match("^name %d (.+)$"))
        elseif what == "set" or R.SLOT_KEYS[what] then
            key = F.Release38.setting(key)
            local mine
            if what ~= "set" then
                mine = pack[what] or { units = {} }
                pack[what] = mine
            end
            local f = R.FIELDS[key]
            if f then
                local n = tonumber(value)
                if not R.valid(key, chosen, n) then
                    return nil, "value", line
                end
                if what == "set" then
                    pack.settings[key], pack.units[key] = n, chosen
                else
                    mine[key], mine.units[key] = n, chosen
                end
            elseif R.OPTIONS[key] then
                local parsed, known = option(key, value)
                if not known then
                    return nil, "value", line
                end
                if mine then
                    mine[key] = parsed
                elseif key == "openPage" and parsed == nil then
                    pack.openLast = true
                else
                    pack.settings[key] = parsed
                end
            elseif key == "protectStock" and (value == "true" or value == "false") then
                (mine or pack.settings).protectStock = value == "true"
            elseif key ~= "autoScan" then -- the automatic scan of 0x38 and before is gone
                pack.unknown = pack.unknown + 1
            end
        elseif what ~= "addon" then
            pack.unknown = pack.unknown + 1
        end
    end
    R.foldReserve(pack.settings)
    if older(pack.settings) then
        R.fillChecks(pack.settings, pack.units)
    end
    for _, slot in ipairs(R.SLOTS) do
        if pack[slot] then
            R.foldReserve(pack[slot])
            if older(pack[slot]) then
                R.fillChecks(pack[slot], pack[slot].units)
            end
            if not R.profile(pack[slot]) then
                return nil, "value", slot
            end
        end
    end
    if next(pack.settings) == nil then
        return nil, "format"
    end
    return pack
end

-- Takes over a package read by R.import; the results are R.apply's.
function R.applyPackage(s, pack)
    if pack.openLast then
        s.openPage = nil
    end
    for i, slot in ipairs(R.SLOTS) do
        if pack[slot] then
            s[R.SLOT_KEYS[slot]] = pack[slot]
            local names = type(s.profileNames) == "table" and s.profileNames or {}
            names[i] = pack.names[i]
            s.profileNames = next(names) and names or nil
        end
    end
    return R.apply(s, pack.settings, pack.units)
end
