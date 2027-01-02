-- What the Settings pages of the Modern and the Classic window share: which settings there are and
-- what they are called, the number boxes with their percent and exact units, Save, the trading
-- profiles, and the settings package. Each window draws its own cards from these lists; the numbers
-- themselves (limits, reading, conversion) are Core/Rules.lua.
local F = ForeverFlip
local UI = F.UI
local S = UI.shared
local U, L = S.U, S.L
local R = F.Rules

local Form = { boxes = {}, byKey = {} }
UI.common.form = Form

-- 402427 as 402,427.
local function grouped(n)
    local digits = string.format("%d", n)
    local head = #digits % 3
    local out = digits:sub(head + 1):gsub("(%d%d%d)", ",%1")
    return head > 0 and digits:sub(1, head) .. out or out:sub(2)
end

UI.common.grouped = grouped

-- The number boxes of each card, in the order they stand.
Form.FIELDS = {
    every = { "dealMinProfit", "dealMinROI" },
    resale = { "minProfit", "minROI", "disenchantMaxLoss" },
    vendor = { "vendorMinDeal", "vendorMinProfit", "vendorMinROI" },
    spending = { "spendShare", "itemShare" },
    alerts = { "alertMinProfit" },
    filters = { "allMinSaleChance", "allMaxGold" },
    reset = { "medianItemGold", "medianDayGold", "medianShare" },
    purchase = { "spendLimit" },
    safeguards = { "vendorMargin", "leaveLots" },
    price = { "sellMinReturn", "minPricePercent" },
    reserve = { "reserveShare", "stackShare" },
    listings = { "listingCap", "relistGain" },
    undercuts = { "undercutPercent" },
    market = { "maxPricePercent" },
    sniper = { "sniperMinPrice", "sniperMaxPrice", "sniperMinUnits" },
    resaleChecks = { "resaleMinSales", "resaleDays", "resaleNewUnits" },
    resetChecks = { "resetDays", "resetMinSaleChance", "resetMaxLots", "resetMaxCuts" },
    bidChecks = { "bidMinSales", "bidsKept" },
    otherChecks = { "tripMinReturn" },
    scan = { "scanRows" },
}

-- More than the grey line under a number says, shown first in its tooltip.
Form.HELP = {
    dealMinProfit = "Every deal, whatever its kind, must bring at least this much in all. It raises the resale, vendor, disenchant and bid limits that are lower.",
    dealMinROI = "Every deal must return at least this share of its cost. It raises the resale and vendor returns that are lower.",
    minProfit = "Also used for Disenchant and Bids.",
    disenchantMaxLoss = "The highest chance that a disenchant deal gives materials worth less than you pay. A deal stops before the lot that breaks it, and an item over it is only listed for review.",
    itemShare = "Counts the stock you already hold and the new purchase together.",
    allMinSaleChance = "Hides resales, market resets, bids and Between houses goods below this chance. Market reset has its own Least sale chance in Deal checks.",
    allMaxGold = "Hides dearer deals, bids and Between houses goods on every page of Deals.",
    spendLimit = "Buying stops when the deals of one auction house visit reach it.",
    vendorMargin = "Vendor prices of deals count less by this safety margin.",
    leaveLots = "The dearest of the cheap units stay on the auction house for other buyers.",
    sellMinReturn = "The least a sale brings over the price paid for the item. Deposits lost on reposts do not raise it. Posts never go below it.",
    minPricePercent = "The lowest price of a post, whatever others ask. 0 = only the cost of your stock limits it.",
    reserveShare = "The suggested quantity, Post next and Post all leave these units in your bags. Units on auction count as held. A quantity you type yourself is posted as typed.",
    stackShare = "One click posts at most this many units of an item. The next click posts the rest.",
    listingCap = "Post next and Post all skip an item that already has this many auctions.",
    relistGain = "An undercut auction is offered for cancelling only if a new post would bring at least this much more, after the lost deposit.",
    sniperMinPrice = "The sniper and the quick scan leave out what costs less a unit. The shopping list keeps its own prices.",
    sniperMaxPrice = "The sniper and the quick scan leave out what costs more a unit. The shopping list keeps its own prices.",
    sniperMinUnits = "Goods that stack need at least this many units on sale, so a single cheap herb does not take a check. Weapons, armor and other single items are not counted.",
    undercutPercent = "How far below the cheapest other seller your posts go. Used when you post and when Undercuts reposts. 0 = one price step.",
    maxPricePercent = "When the cheapest seller asks more than this, post at the usual price instead of just under them. A percentage never leaves out a seller who asks no more than buyers paid lately. 0 = only when they ask over 3 times the usual price.",
    alertRepeatMinutes = "The same deal is told again only after this time.",
    resaleMinSales = "An item that sells less often than this at the resale price is left out. The sniper uses it too.",
    resaleDays = "One resale buys at most the units that sell in this many days. One unit is always possible.",
    resaleNewUnits = "Only one pair of scans has measured the item so far, so its sales are a guess. 0 waits for the second pair.",
    resetDays = "A reset buys every auction under its price or none, so all its units must sell within this many days. With few sales data it is one day at most.",
    resetMinSaleChance = "A reset is left out if the sale chance for the whole purchase falls below this limit. A ~ marks an estimate from similar items or site data.",
    resetMaxLots = "Every auction is a purchase and a confirmation, so a larger reset is left out. A full scan keeps only the cheapest auctions of an item (Settings > Scanning).",
    resetMaxCuts = "How many times others may be expected to post under your price before the units sell, by how often your scans saw it happen.",
    bidMinSales = "An item that sells less often counts only at its vendor price, so the bid must be below that.",
    bidsKept = "How many bids the Bids page keeps, the best first. The next full scan uses it.",
    tripMinReturn = "The least a trip between your faction's auction house and the neutral one returns on its cost. The neutral house has few buyers.",
    scanRows = "How many of the cheapest auctions of each item a full scan keeps for finding deals. More of them find larger resets and take more memory. The next full scan uses it.",
}

-- The checks no profile turns off (Rules.EXCLUSIVE): the mark after the name and what it means.
Form.EXCLUSIVE_TIP =
    "Exclusive: every profile turns this on, All Deals too, because without it the profit is not real or you could not use the purchase. Only you can turn it off, here."
function Form.exclusive(key)
    return R.EXCLUSIVE[key] and " • " .. UI.C.gold .. L("Exclusive") .. "|r" or ""
end

-- The tooltip of a setting with the exclusive note under it, in the player's language.
function Form.body(key, text)
    return R.EXCLUSIVE[key] and L(text) .. "\n\n" .. L(Form.EXCLUSIVE_TIP) or text
end

-- The longest time left of a bid (setting bidTime).
Form.BID_TIMES = { { "30 min", 0 }, { "2 h", 1 }, { "12 h", 2 }, { "Any", 3 } }
Form.BID_TIME = {
    "Time left",
    "Longest, for a bid to be listed",
    "The next full scan keeps the auctions with a bid that end within this time. The longer it is, the more others can bid over you.",
}
function Form.bidTime(value)
    for _, item in ipairs(Form.BID_TIMES) do
        if item[2] == value then
            return L(item[1])
        end
    end
end
function Form.setBidTime(value)
    F.db.settings.bidTime = value
    UI.refreshGeneralSettings()
    UI.refresh()
end

-- Switches: name, grey line, tooltip.
Form.SWITCHES = {
    allReadyOnly = {
        "Only deals ready to buy",
        "Hide deals that still need a check",
        "Check all on a strategy page or on Bids also checks the offers this hides, and they appear once they are ready. Between houses ignores this switch, because nothing is checked before a trip starts.",
    },
    allHideWeak = {
        "Hide resales with limited data",
        "Require two measured sales intervals",
        "Hides resales, market resets and bids on items with fewer than two measured sales intervals.",
    },
    profileLimits = {
        "Only deals within profile limits",
        "Hide offers below the selected profile",
        "Hides offers below the profit and return limits of the Profile page. Turn this off to review them.",
    },
    reviewLeads = {
        "Show leads for review",
        "Include unconfirmed resale and vendor opportunities",
        "Separate rows in Resale and To vendor. Check the price before a deal can qualify. Review rows cannot be bought.",
    },
    belowMin = {
        "Wait for a better price",
        "Skip an item when the market falls below your floor",
        "On: such items stay in your bags. Off: they are posted at your floor.",
    },
    flagStale = {
        "Flag auctions below the floor",
        "Review each auction before you cancel it",
        "My auctions marks an auction that asks less than the item's floor now. Nothing is cancelled without your click.",
    },
    matchLowest = {
        "Match at the floor",
        "Match the lowest price if going lower breaks your floor",
        "Off: when the undercut would go below your floor, the item is handled as one below its floor.",
    },
    matchPrice = {
        "Match instead of undercutting",
        "Post at the lowest price, not under it",
        "Players report that at an equal price the newest auction sells first. Your post then still goes ahead of the others without pushing the price down. Undercut by is not used while this is on.",
    },
    skipOwn = {
        "Skip my own auctions",
        "Compare prices with other sellers only",
        "Off: your own cheapest auction counts too. A new post then matches it, so you do not undercut yourself.",
    },
    adaptivePrice = {
        "Post higher when nearly all sold",
        "Up to 10% above the cheapest seller",
        "When 9 of 10 of at least 5 posts of an item sold, post the next up to 10% above the cheapest other seller, never above the usual price",
    },
    sellHideNoHistory = {
        "Hide items without price history",
        "Show items once you have a usual price",
        "For sale, Post next and Post all leave out items that have no usual price yet.",
    },
    sellHideBelowFloor = {
        "Hide items below the floor",
        "Leave them out of For sale until prices recover",
        "For sale, Post next and Post all leave out items whose market price is below your floor.",
    },
    sniper = {
        "Sniper between scans",
        "Recheck items close to a deal",
        "Sniper: between scans, re-read the items most often near a deal",
    },
    sniperNoGear = {
        "Skip weapons and armor",
        "The shopping list still includes them",
        "Deals, the sniper and the quick scan leave out weapons and armor, except those on the shopping list. The Disenchant page still lists them.",
    },
    professionPanel = {
        "Panel beside the profession window",
        "Cost, price, profit and what is missing",
        "Shows what the recipe chosen in the game's profession window costs and leaves, and puts missing materials on the shopping list when you click",
    },
    sniperNoMaterials = {
        "Skip materials",
        "Cloth, ore, herbs, gems, reagents",
        "Deals, the sniper and the quick scan leave out trade goods, gems and reagents, except those on the shopping list",
    },
    sniperNoConsumables = {
        "Skip consumables",
        "Potions, food, scrolls, ammunition",
        "Deals, the sniper and the quick scan leave out consumables and ammunition, except those on the shopping list",
    },
    sniperNoRecipes = {
        "Skip recipes",
        "Patterns, plans, formulas",
        "Deals, the sniper and the quick scan leave out recipes, except those on the shopping list",
    },
    sniperNoOther = {
        "Skip everything else",
        "Bags, quest items and the rest",
        "Deals, the sniper and the quick scan leave out what is in none of the kinds above, except what is on the shopping list",
    },
    learnBrowsing = {
        "Learn from my searches",
        "Use manual Buy-tab searches to update prices",
        "Learn prices and deals from my own searches in the Buy tab",
    },
    readOtherScans = {
        "Read other addons' full scans",
        "Use the list Auctionator or TSM asked for",
        "When another addon starts a full scan, its list also updates prices, sales and deals here. Nothing is scanned or shared without your click.",
    },
    backgroundSearch = {
        "Search in the background",
        "Turn off to search only when you click",
        "Turn off to pause Sniper.",
    },
    clearDeals = {
        "Clear deals after closing",
        "The timer starts when the auction house closes",
        "Reopen the same auction house in time to keep offers in Deals, including Bids. My bids and price history stay.",
    },
    clearDealsOnQuit = {
        "Clear deals on exit",
        "Only when you quit the game",
        "Changing characters or reloading the interface keeps the timer running.",
    },
    clearDealsOnSwitch = {
        "Clear deals when switching houses",
        "Remove the previous house’s offers",
        "Switching auction houses clears the previous list immediately, even if the timer is off.",
    },
    shareReceive = {
        "Accept scans from other players",
        "Their history fills the days you missed",
        "Accept scans from your guild, group and whispers. Join the realm channel to receive scans there too.",
    },
    shareChannel = {
        "Join the realm channel",
        "Use the hidden Forever Flip channel",
        "Click Server to offer your scan once. Joining the channel alone sends no scans.",
    },
    resaleSeenOnly = {
        "No more than buyers took",
        "Units seen sold at the resale price",
        "A resale buys no more units than your scans ever saw bought at its price, because a daily rate made of one or two sales promises nothing.",
    },
    resaleNeedsData = {
        "Skip items without sales data",
        "No pair of scans has measured them",
        "Such an item has no Est./day and no sale chance yet. Off: it is listed, up to the units of a new item.",
    },
    skipNeverSold = {
        "Skip items nobody buys",
        "An hour of scans without a sale",
        "Your scans watched the item for an hour or more and saw nobody buy it, so what sellers ask is no price to resell at. Counts for resales and market resets.",
    },
    resetNeedsGain = {
        "Skip resets that lose gold",
        "On average, weighed with Sale chance",
        "A reset can show a profit and still lose on average, because units that do not sell are worth less than you paid.",
    },
    hideOverGold = {
        "Hide what you cannot afford",
        "Over your gold or spending limits",
        "Off: resales and market resets over your gold or your limits are listed too, so you see what they would take. Buy refuses them until the gold is there.",
    },
    countHeld = {
        "Count the stock you hold",
        "Towards the days of sales to buy",
        "Units you hold take their part of the days of sales to buy. Off: only the new purchase counts.",
    },
    capUsual = {
        "Usual price until a sale is seen",
        "Resale: the next lot is only an offer",
        "Until your scans see a sale, the resale price stays at the usual price of the last days, however much the next auction asks.",
    },
    capPaid = {
        "Never above what buyers paid",
        "Resale and Market reset",
        "The price to sell at stays within what buyers were seen paying. A profit at a price nobody paid is only on paper.",
    },
    capGap = {
        "Stay under a price jump",
        "Market reset",
        "Auctions above a jump in the listed prices are only asking prices. A reset sells below the jump, unless buyers paid more.",
    },
    capSources = {
        "Price sources must agree",
        "Your scans and shared ones",
        "No reset when your scans and shared scans put the usual price more than a quarter apart, because one of them is wrong.",
    },
    lowerUnsold = {
        "Unsold stock lowers Est./day",
        "When your own units do not sell",
        "Units you have held for a day without a sale halve the item's Est./day, after three days it is a quarter. Your unsold auctions lower it too.",
    },
    carryLimit = {
        "Keep to the carry limit",
        "Items you can own only a few of",
        "A deal holds no more of a unique item than this character can still carry. The rest could not be taken out of the mail.",
    },
    windowLock = {
        "Lock the windows",
        "A drag does not move them",
        "Forever Flip's windows stay where you put them. The Farm run card has its own lock in Settings > Farm.",
    },
    farmPanel = {
        "Show the run card",
        "On the screen while a run is on",
        "An arrow to the next stop, your loot and the gold an hour. Off: the run is counted all the same, on the Run page.",
    },
    farmSmall = {
        "Small card",
        "One line: arrow, distance, worth",
        "The buttons and the last stops are left out. The card's own button switches it too.",
    },
    farmLock = {
        "Lock the card",
        "It cannot be dragged by accident",
        "Off: drag the card by any part of it. On: clicks go through it to the world.",
    },
    farmCombat = {
        "Hide the card in combat",
        "It comes back after the fight",
        "The run goes on and counts your loot while the card is hidden.",
    },
    farmSkip = {
        "Leave empty stops by itself",
        "After a few seconds with nothing there",
        "No addon can read the dots of the minimap. So the card counts down where you stand and gather nothing: 4 seconds with Find Minerals or Find Herbs on, 10 without, never in a fight.",
    },
    farmCrowded = {
        "Ask when stops are empty",
        "Several in a row, more than usual",
        "Someone may farm the same way. The card then names a quiet zone and you choose whether to go there.",
    },
    farmTip = {
        "Price on veins and plants",
        "In their tooltip in the world",
        "The price of the material and what you gather of it in an hour in this zone.",
    },
    farmCan = {
        "Only what I can gather",
        "Hides what your skill is too low for",
        "Counts for the dots of ore and herbs on the world map and the minimap.",
    },
    farmAddons = {
        "Use other addons' places",
        "GatherMate2, GatherLite and Questie",
        "While they are installed, places and merchants our own list does not have are added from them. Nothing of theirs is saved or sent.",
    },
    farmShare = {
        "Share runs and stock",
        "See where it is crowded",
        "Forever Flip users of your server see which zone you farm, and you see theirs. Turning it on first shows what is sent.",
    },
    disenchantKnown = {
        "Only if I can disenchant",
        "Disenchant deals on this character",
        "Off: every character looks for items to disenchant, to buy them for your enchanter.",
    },
}
Form.SNIPER_KINDS = { "sniperNoGear", "sniperNoMaterials", "sniperNoConsumables", "sniperNoRecipes", "sniperNoOther" }
Form.STRATEGY_TIP = "Shows or hides these rows in All. The strategy's own page always stays."
Form.STRATEGY_NOTE = "Turn a strategy off to hide its rows from All. Its dedicated page stays available."

function Form.strategyCount()
    local on = 0
    for _, strategy in ipairs(R.STRATEGIES) do
        on = on + (F.db.settings[strategy[1]] ~= false and 1 or 0)
    end
    return string.format(L("%d of %d shown"), on, #R.STRATEGIES)
end

-- A switch of one saved setting: whether it is on, and what else follows a change of it.
function UI.optionChecked(setting)
    if setting == "belowMin" then
        return F.db.settings.belowMin == "hold"
    end
    if setting == "minimapButton" then
        return UI.minimapWanted and UI.minimapWanted() or false
    end
    return F.db.settings[setting] and true or false
end

function UI.optionSet(setting, on)
    if setting == "sniper" then
        F.Deals.setSniper(on)
    elseif setting == "farmShare" and on then
        UI.common.farm.askShare() -- the player reads what is sent before anything is
    elseif setting == "farmShare" then
        UI.common.farm.share(false)
    elseif setting == "belowMin" then
        F.db.settings.belowMin = on and "hold" or "min"
    else
        F.db.settings[setting] = on
        if setting == "clearDeals" then
            F.Engine.offerTimers()
        end
        if setting == "shareChannel" then
            F.Share[on and "join" or "leave"]()
        end
        if setting == "windowEdgeDock" and UI.win and UI.win.setEdgeDock then
            UI.win.setEdgeDock(on)
        end
        if setting == "farmAddons" then
            F.FarmAddons.reset()
        end
        if setting:sub(1, 4) == "farm" then
            F.Engine.emit("farmWay")
        end
        if setting == "minimapButton" and UI.updateMinimap then
            UI.updateMinimap()
        end
        if setting == "winterLook" then
            UI.common.paintCoins()
        end
        if setting == "safeColors" then
            (UI.theme and UI.theme.applyPreferences or UI.common.paintMeanings)()
        end
        if setting:sub(1, 8) == "sniperNo" then
            F.Sniper.dropSkipped()
            F.Engine.changed() -- the lists of Deals leave the kind out, or show it again
        end
        -- A check decides which offers of the last scan are deals: they are weighed again now.
        if F.Market.CHECKS[setting] ~= nil then
            F.Scan.onSettings(setting ~= "carryLimit", true)
            if not F.Scan.canReprice() then
                F.Engine.notify("saved_old_scan")
            end
        end
    end
end

-- Number boxes ------------------------------------------------------------------------------
-- A box is a draft of one setting: the unit shown, its text, and the exact number behind the text
-- the addon put there (80.123456% reads 80.1235%). Only Save writes it. A draft in the unit the
-- setting is not saved in starts empty where no conversion exists: nothing typed changes nothing.

local function put(e, unit, value, shown)
    e.unit, e.value = unit, value
    e.shown = shown or value and R.show(e.field[1], unit, value) or ""
    e:SetText(e.shown)
    if rawget(e, "paintUnit") then
        e.paintUnit()
    end
end

-- A box of the setup window belongs to that window's own copy of the settings (`draft`) and tells it
-- of a change (`changed`). The boxes of Settings wait for Save.
local function touched(e)
    local own = rawget(e, "changed")
    if own then
        own(e)
    else
        UI.updateSave()
    end
end

function Form.load(e)
    local s, key = rawget(e, "draft") or F.db.settings, e.field[1]
    e.savedUnit, e.savedValue = R.unit(s, key), tonumber(s[key]) or 0
    e.origin, e.refused = false, false
    put(e, e.savedUnit, e.savedValue)
    e.saved = e.shown
end

-- "same", "changed" or "bad"; the number, nil when nothing is typed in the other unit; and whether
-- the player only switched the unit, which leaves the limit worth what it was.
function Form.read(e)
    local key, input, home = e.field[1], e:GetText() or "", e.unit == e.savedUnit
    if home and input == e.saved then
        return "same", e.savedValue
    elseif not home and input:match("^%s*$") then
        return "same", nil
    end
    local value
    if input == e.shown then
        value = e.value
    else
        value = R.read(key, e.unit, input)
    end
    if value == nil then
        return "bad"
    elseif home and value == e.savedValue then
        return "same", value
    end
    local origin = e.origin
    return "changed", value, origin and origin.saved and input == e.shown or false
end

-- Shows the draft in the other unit. Back again without typing gives the first text to the letter.
function Form.setUnit(e, unit)
    if unit == e.unit then
        return
    end
    local key, input, origin = e.field[1], e:GetText() or "", e.origin
    if origin and origin.unit == unit and input == e.shown then
        put(e, unit, origin.value, origin.shown)
        if origin.text ~= origin.shown then
            e:SetText(origin.text)
        end
        e.origin = origin.before or false
    else
        local state, value = Form.read(e)
        local before = { unit = e.unit, value = e.value, shown = e.shown, text = input }
        before.saved, before.before = state == "same" and e.unit == e.savedUnit, origin
        local converted = value and R.convert(key, value, unit, F.Deals.goldBase(R.field(key).gold))
        if not converted and unit == e.savedUnit then
            put(e, unit, e.savedValue, e.saved)
        else
            put(e, unit, converted)
        end
        e.origin = before
    end
    touched(e)
end

-- The grey line under the name: what the number is taken of, or what stays while the other unit
-- has nothing typed.
function Form.note(e)
    local key = e.field[1]
    if e.unit ~= e.savedUnit and (e:GetText() or ""):match("^%s*$") then
        return string.format(L("%s until you type a value"), R.show(key, e.savedUnit, e.savedValue))
    end
    return R.hint(key, e.unit)
end

-- Money inside a grey line: the coin stands against its figure, one space between the two.
function Form.noteMoney(copper)
    return (U.noteMoney(copper):gsub("\194\160|T", "|T"):gsub("\194\160 ", " "))
end

-- What the number of a box is worth now, for the end of its grey line: a return as the profit of each
-- gold spent, a share of the player's gold as that much gold. Nil where it would say nothing.
function Form.worth(e)
    local key = e.field[1]
    local f = R.field(key)
    local state, value = Form.read(e)
    if state == "bad" or value == nil or value == F.Market.NO_LIMIT or e.unit ~= "percent" then
        return
    end
    if key == "uiScalePercent" then
        return R.show(key, "exact", value)
    elseif f.exact.kind == "rate" then
        return U.plainMoney(math.floor(value * 10000 + 0.5))
    elseif f.gold and value > 0 then
        local kind = f.exact.kind
        local worth = R.convert(key, value, "exact", F.Deals.goldBase(f.gold))
        return worth and Form.noteMoney(kind == "gold" and worth * 10000 or worth)
    end
end

function Form.tip(e)
    local key = e.field[1]
    local help, note = Form.HELP[key], Form.note(e)
    local hint = R.hint(key, e.unit)
    return (help and L(help) .. "\n\n" or "")
        .. (R.EXCLUSIVE[key] and L(Form.EXCLUSIVE_TIP) .. "\n\n" or "")
        .. (note ~= hint and note .. ".\n" or "")
        .. hint
        .. ".\n"
        .. R.range(key, e.unit)
end

local UNITS = { percent = "Percent", exact = "Exact" }
-- The tooltip of a unit button says which unit it is and whether it is the one in use, so the
-- colour is not the only sign.
function Form.unitTip(e, unit)
    local lines = { R.hint(e.field[1], unit) .. "." }
    lines[2] = e.unit == unit and L("This unit is in use.") or L("Click to type the number in this unit.")
    return L(e.field[2]) .. " • " .. L(UNITS[unit]), table.concat(lines, "\n")
end

-- Every box goes through here. `route`: the page it stands on, opened when Save finds a number it
-- cannot read there. The window sets e.paintUnit (the unit buttons and the grey line) and e.mark
-- (a number refused).
function Form.add(e, key, route)
    e.field, e.route = { key, R.field(key).label }, route
    Form.boxes[#Form.boxes + 1], Form.byKey[key] = e, e
    e:SetScript("OnTextChanged", function()
        e.refused = false
        if rawget(e, "paintUnit") then
            e.paintUnit()
        end
        UI.updateSave()
    end)
    if e.HookScript then
        e:HookScript("OnEditFocusLost", function()
            UI.updateSave()
        end)
    end
    -- Tab walks the numbers of the page in reading order, Shift-Tab back.
    e:SetScript("OnTabPressed", function()
        local step = IsShiftKeyDown and IsShiftKeyDown() and -1 or 1
        local at = 0
        for i, other in ipairs(Form.boxes) do
            at = other == e and i or at
        end
        for i = 1, #Form.boxes - 1 do
            local other = Form.boxes[(at - 1 + step * i) % #Form.boxes + 1]
            if other.route == e.route and other:IsVisible() then
                other:SetFocus()
                other:HighlightText()
                return
            end
        end
    end)
    e:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L(self.field[2]), 1, 0.82, 0, 1, true)
            GameTooltip:AddLine(Form.tip(self), 1, 1, 1, true)
            UI.tipShow(GameTooltip)
        end
    end)
    e:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    Form.load(e)
    return e
end

-- Percent and exact beside a box. `make(caption, width, onClick)` is the window's own button;
-- `paint(b, on)` its look when chosen; `note(text)` shows the grey line.
function Form.unitButtons(e, make, paint, note)
    local buttons = {}
    for unit, spec in pairs({ percent = { "%", 28 }, exact = { "Exact", 46 } }) do
        local b = make(spec[1], spec[2], function()
            Form.setUnit(e, unit)
        end)
        buttons[unit] = b
        b:SetScript("OnEnter", function(self)
            if GameTooltip then
                local title, body = Form.unitTip(e, unit)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(title, 1, 0.82, 0, 1, true)
                GameTooltip:AddLine(body, 1, 1, 1, true)
                UI.tipShow(GameTooltip)
            end
        end)
        b:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end
    e.units = buttons
    function e.paintUnit()
        for unit, b in pairs(buttons) do
            paint(b, e.unit == unit)
        end
        if note then
            note(Form.note(e))
        end
    end
    return buttons
end

-- How many settings wait for Save, and the first box whose number cannot be read.
function Form.changes()
    local count, problem = 0, nil
    for _, e in ipairs(Form.boxes) do
        local state = Form.read(e)
        if state ~= "same" then
            count = count + 1
        end
        if state == "bad" then
            problem = problem or e
        end
        local typing = e.HasFocus and e:HasFocus() == true
        local wrong = state == "bad" and (rawget(e, "refused") or not typing) or false
        if rawget(e, "mark") and e.marked ~= wrong then
            e.marked = wrong
            e.mark(wrong)
        end
    end
    return count, problem
end

-- The line beside Save.
function Form.status()
    local count, problem = Form.changes()
    if problem then
        return UI.C.bad .. L(problem.field[2]) .. " • " .. R.range(problem.field[1], problem.unit) .. "|r", count
    elseif count > 0 then
        return UI.C.warn .. string.format(L("Unsaved settings: %d"), count) .. "|r", count
    end
    return L(
        UI.settingsTab == "presets" and "Save values and units. Presets apply immediately."
            or "Save values and units. Switches apply immediately."
    ),
        count
end

function UI.settingsChanged()
    return (Form.changes()) > 0
end

-- Boxes with a draft, and the one being typed in, keep it when the page is drawn again.
function Form.refresh()
    for _, e in ipairs(Form.boxes) do
        if Form.read(e) == "same" and e.unit == e.savedUnit and not (e.HasFocus and e:HasFocus() == true) then
            Form.load(e)
        end
    end
    UI.updateSave()
end

-- Minutes have one unit and belong to this account, independent of the trading preset.
function Form.dealMinutes(box)
    UI.dealMinutes = box
    box:SetMaxLetters(6)
    box:SetJustifyH("RIGHT")
    local function restore()
        box:SetText(tostring(F.db.settings.clearDealsMinutes))
    end
    local function commit()
        local value = tonumber(box:GetText())
        local limits = R.OPTIONS.clearDealsMinutes
        if value and value >= limits.min and value <= limits.max and value % 1 == 0 then
            F.db.settings.clearDealsMinutes = value
            F.Engine.offerTimers()
        end
        restore()
    end
    box:SetScript("OnEnterPressed", function()
        commit()
        box:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function()
        restore()
        box:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", commit)
    restore()
end

function UI.loadSettings(only)
    if UI.dealMinutes and not only then
        UI.dealMinutes:SetText(tostring(F.db.settings.clearDealsMinutes))
    end
    for _, e in ipairs(Form.boxes) do
        if not only or only[e.field[1]] ~= nil then
            Form.load(e)
        end
    end
    UI.updateSave()
    if UI.refreshPreset then
        UI.refreshPreset()
    end
end

function UI.discardChanges()
    UI.loadSettings()
end

-- "Saved", and that a looser limit needs a Full scan for more deals: only a scan of this session has
-- the lots its limits left out.
local function savedNote(priced)
    return priced and not F.Scan.canReprice() and "saved_old_scan" or "saved"
end

-- Reads every box before it writes any: one number that cannot be read saves nothing.
function UI.saveSettings()
    local typed, moved, units = {}, {}, {}
    for _, e in ipairs(Form.boxes) do
        local state, value, sameWorth = Form.read(e)
        if state == "bad" then
            if not e:IsVisible() and UI.settingsTab then
                UI.show(e.route)
            end
            e:SetFocus()
            e:HighlightText()
            e.refused = true
            UI.updateSave()
            F.Engine.notify("not_number")
            return false
        elseif state == "changed" then
            local list = sameWorth and moved or typed
            list[e.field[1]], units[e.field[1]] = value, e.unit
        end
    end
    local s = F.db.settings
    -- The windows' scale is applied by the window, which also keeps it on the screen.
    if units.uiScalePercent then
        R.apply(s, {}, nil)
        s.settingsUnits.uiScalePercent = units.uiScalePercent
        local scale = typed.uiScalePercent
        typed.uiScalePercent, moved.uiScalePercent = nil, nil
        if scale then
            UI.setUIScale(scale)
        end
    end
    -- A switched unit is worth the same today, so the deals found stay as they are.
    R.apply(s, moved, units)
    local priced, vendor = R.apply(s, typed, units)
    F.Sniper.dropSkipped()
    if priced then
        F.Scan.onSettings(not vendor, true)
    end
    UI.loadSettings()
    F.Engine.notify(savedNote(priced))
    if typed.alertDuration and UI.showDealNotice then
        UI.showDealNotice(L("New deal"), 10525)
    end
    return true
end

-- Trading profiles --------------------------------------------------------------------------
-- The keys are saved and exported, so they never change; the names may.
UI.PRESET_ORDER = { "balanced", "aggressive", "allDeals", "hardcore", "vendorHunter" }
UI.PRESET_LABELS = {
    careful = "Safe start", -- no card: the profile of new installs before Balanced
    balanced = "Balanced",
    aggressive = "Opportunity",
    allDeals = "All Deals",
    hardcore = "Capital guard",
    vendorHunter = "Vendor hunter",
    mine = "My profile",
    mine2 = "My profile 2",
    mine3 = "My profile 3",
}
UI.PRESETS = F.Data.PRESETS
Form.PRESETS = {
    balanced = {
        icon = "chart-no-axes-column-increasing",
        about = "Steady turnover with measured risk",
        risk = "Medium risk",
        why = "The return leaves room for the auction cut and a lost deposit, and one item holds under a third of your gold, so one resale that fails costs a part of it, not all.",
    },
    aggressive = {
        icon = "trending-up",
        about = "More volume, thinner margins",
        risk = "High risk",
        why = "Half the return of Balanced lists more deals. More of them end near zero after deposits, and more gold is tied up at once.",
    },
    allDeals = {
        icon = "filter",
        about = "Very High Risk",
        risk = "Very High Risk",
        why = "This profile removes the safety gates: no profit, return, sales or spending limit. Unlikely sales and items without sales data are listed under the rest, each with the checks it misses. Only the checks marked Exclusive in Settings stay on. It is not a guarantee of profit, and it does not say that an item will sell. Your click before each purchase stays.",
    },
    hardcore = {
        icon = "wallet",
        about = "Small exposure, strict exits",
        risk = "Low risk",
        why = "Small purchases, a high return and a quarter of each stock kept back. Fewer deals pass, and most of your gold stays in your bags.",
    },
    vendorHunter = {
        icon = "shopping-bag",
        about = "Low-risk merchant flips",
        risk = "Low risk",
        why = "A vendor pays at once, so every lot under the vendor price is listed, from 1c, while the resale limits stay high. A scan finds few of them, because sellers stop at that price. Bids shows what you can still win below it.",
    },
}

-- The numbers, units and switches of a profile, or nil when there is none ("mine" never saved).
function Form.preset(name)
    if R.SLOT_KEYS[name] then
        return R.profile(F.db.settings[R.SLOT_KEYS[name]])
    end
    return UI.PRESETS[name], F.Data.PRESET_UNITS[name]
end

-- My profiles: three places for the player's own limits. UI.profileSlot is the one Remember, Apply
-- and the name box work on; the Classic window has the first only.
UI.profileSlot = 1

function UI.personalProfile(slot)
    return (Form.preset(R.SLOTS[slot or UI.profileSlot]))
end

-- The name the player gave a place, or nil.
function Form.givenName(slot)
    local names = F.db.settings.profileNames
    return type(names) == "table" and R.profileName(names[slot]) or nil
end

function Form.slotName(slot)
    return Form.givenName(slot) or string.format(L("Profile %d"), slot)
end

function Form.nameSlot(slot, value)
    local s = F.db.settings
    local names = type(s.profileNames) == "table" and s.profileNames or {}
    names[slot] = R.profileName(value)
    s.profileNames = next(names) and names or nil
    if UI.refreshPreset then
        UI.refreshPreset()
    end
end

-- The name of a profile as the pages show it; "Custom" when the settings are none of them.
function Form.presetName(name)
    for slot, key in ipairs(R.SLOTS) do
        if key == name then
            return Form.slotName(slot)
        end
    end
    return L(UI.PRESET_LABELS[name] or "Custom")
end

-- The profile the saved settings are, by its key; nil for numbers of the player's own.
function UI.currentPreset()
    local names = { unpack(UI.PRESET_ORDER) }
    for _, slot in ipairs(R.SLOTS) do
        names[#names + 1] = slot
    end
    names[#names + 1] = "careful"
    for _, name in ipairs(names) do
        local values, units = Form.preset(name)
        if values and R.matches(F.db.settings, values, units) then
            return name
        end
    end
end

function UI.rememberProfile()
    if UI.settingsChanged() then
        return
    end
    F.db.settings[R.SLOT_KEYS[R.SLOTS[UI.profileSlot]]] = R.capture(F.db.settings)
    UI.updateSave()
    if UI.refreshPreset then
        UI.refreshPreset()
    end
    F.Engine.notify("saved")
end

function UI.useMyProfile()
    UI.applyPreset(R.SLOTS[UI.profileSlot])
end

-- Card text under the name: what the profile asks and what it risks.
function Form.presetSummary(name)
    local p = UI.PRESETS[name]
    if name == "allDeals" then
        return L("No limits • All strategies")
    end
    return string.format(L("%d%% ROI • %d%% per deal"), p.minROI * 100, p.spendShare * 100)
end

-- The four numbers on a profile's card: the return, the share of the wallet, the least Sale chance of a
-- resale and what a sale brings over the cost.
function Form.presetLimits(name)
    local p = UI.PRESETS[name]
    if name == "allDeals" then
        return L("No limits • All strategies")
    end
    return string.format(
        L("%d%% ROI • %d%% wallet • Buy %d%% • Sell +%d%%"),
        UI.pct(p.minROI),
        UI.pct(p.spendShare),
        UI.pct(p.allMinSaleChance),
        UI.pct(p.sellMinReturn)
    )
end

-- What one of My profiles holds, for its line: the return and the share of the wallet, then the least
-- a vendor sale brings.
function Form.slotSummary(slot)
    local values, units = Form.preset(R.SLOTS[slot])
    if not values then
        return L("Save your limits in one of three slots.")
    end
    local function show(key)
        return R.show(key, units[key], values[key])
    end
    return string.format(L("%s return • %s per deal"), show("minROI"), show("spendShare")),
        string.format(L("Vendor floor %s"), show("vendorMinProfit"))
end

-- A profile in plain words, for a player who has never seen these numbers.
function UI.presetTip(name)
    local p, units = Form.preset(name)
    local spec = Form.PRESETS[name]
    local function show(key)
        return R.show(key, units and units[key] or R.FIELDS[key].native, p[key])
    end
    local lines = { L(spec.risk) .. ". " .. L(spec.why), "" }
    if name ~= "allDeals" then
        lines[#lines + 1] =
            string.format(L("Resale: at least %s profit and %s of the cost back."), show("minProfit"), show("minROI"))
        lines[#lines + 1] = string.format(
            L("To vendor: at least %s profit an item and %s a deal, %s of the cost."),
            show("vendorMinProfit"),
            show("vendorMinDeal"),
            show("vendorMinROI")
        )
        lines[#lines + 1] = string.format(
            L("One deal may use %s of your gold, one item may hold %s, one visit may spend %s."),
            show("spendShare"),
            show("itemShare"),
            show("spendLimit")
        )
        lines[#lines + 1] = string.format(
            L("Posts keep %s over the cost, and %s of a stock stays in your bags."),
            show("sellMinReturn"),
            show("reserveShare")
        )
        lines[#lines + 1] = ""
    end
    lines[#lines + 1] =
        L("Sets Profile, Buying, Deal checks, Selling and Lots kept together. Right-click to see every value and why.")
    return table.concat(lines, "\n")
end

local function applyNow(name)
    local values, units = Form.preset(name)
    local s = F.db.settings
    local strict = s.profileLimits
    local priced, vendor = R.apply(s, values, units)
    if values.profileLimits == nil then
        -- Eight limits saved by an earlier version: a profile always hid the deals below them.
        s.profileLimits = true
    end
    if priced or s.profileLimits ~= strict then
        -- Weigh the deals of the last scan again now: a profile changes which of them pass, and the
        -- list should show it without a new scan.
        F.Scan.onSettings(not vendor, true)
    end
    UI.loadSettings(values)
    if UI.refreshGeneralSettings then
        UI.refreshGeneralSettings()
    end
    F.Engine.notify(savedNote(priced))
    UI.refresh()
end

-- A profile replaces numbers on five pages at once. When some of them hold a value typed and not
-- saved, the player is asked first; drafts of other settings stay.
function UI.applyPreset(name)
    local values = Form.preset(name)
    if not values then
        return
    end
    local lost = false
    for _, e in ipairs(Form.boxes) do
        lost = lost or values[e.field[1]] ~= nil and Form.read(e) ~= "same"
    end
    if not lost then
        applyNow(name)
        return
    end
    UI.common.ask("FOREVERFLIP_APPLY_PRESET", {
        title = string.format(L("Apply %s?"), Form.presetName(name)),
        note = L("This replaces your unsaved numbers on Profile, Buying, Deal checks, Selling and Scanning."),
        accept = "Apply",
        onAccept = function()
            applyNow(name)
        end,
    })
end

-- "Why these values": what a profile sets, what of it was measured, and how it is worked out.
local WHY_CARDS = {
    { "Every deal", Form.FIELDS.every },
    { "Resale limits", Form.FIELDS.resale },
    { "Vendor limits", Form.FIELDS.vendor },
    { "Spending limits", Form.FIELDS.spending },
    { "Trade alerts", Form.FIELDS.alerts },
    { "Filters for Deals", Form.FIELDS.filters },
    { "Market reset", Form.FIELDS.reset },
    { "Purchase limits", Form.FIELDS.purchase },
    { "Vendor safeguards", Form.FIELDS.safeguards },
    { "Price protection", Form.FIELDS.price },
    { "Inventory reserve", Form.FIELDS.reserve },
    { "My auctions", Form.FIELDS.listings },
    { "Undercuts", Form.FIELDS.undercuts },
    { "Market limits", Form.FIELDS.market },
    { "Resale checks", Form.FIELDS.resaleChecks },
    { "Market reset checks", Form.FIELDS.resetChecks },
    { "Bid checks", Form.FIELDS.bidChecks },
    { "Other strategies", Form.FIELDS.otherChecks },
    { "Scanning", Form.FIELDS.scan },
}

function Form.why(name)
    local s, spec, out = F.db.settings, Form.PRESETS[name], {}
    local values, units
    if name then
        values, units = Form.preset(name)
    end
    if not values then
        values = R.capture(s)
        units = values.units
    end
    local function add(line)
        out[#out + 1] = line
    end
    local function heading(title)
        add("")
        add(L(title))
    end
    add(Form.presetName(name) .. (spec and " • " .. L(spec.risk) or ""))
    if spec then
        add(L(spec.why))
    end
    heading("Measured")
    add("- " .. L("The auction house keeps 5% of a sale (15% at a neutral house). Every profit here is after it."))
    add("- " .. L("4,077 of 4,093 lots below the vendor price in one scan earned under 10c each."))
    add("- " .. L("Vendors paid the price in the game's data for 113 of 115 items. The other two were worn gear."))
    add(
        "- "
            .. L(
                "Sales forecasts missed the next day by a median of 57 units a day in 1,135 comparisons on one house, so Sale chance is an estimate."
            )
    )
    heading("Assumed")
    add(
        "- "
            .. L(
                "The returns, spending shares, minimum sale chance and selling limits are chosen by judgement. No test has shown which of them earn the most."
            )
    )
    heading("Values")
    for _, card in ipairs(WHY_CARDS) do
        for _, key in ipairs(card[2]) do
            local unit = units and units[key] or R.field(key).native
            if values[key] ~= nil then
                add(
                    ("- %s • %s: %s (%s)"):format(
                        L(card[1]),
                        L(R.field(key).label),
                        R.show(key, unit, values[key]),
                        R.hint(key, unit)
                    )
                )
            end
        end
    end
    for _, key in ipairs(R.SWITCHES) do
        local value = values[key]
        if key == "bidTime" and value then
            add(("- %s • %s: %s"):format(L("Bid checks"), L(Form.BID_TIME[1]), Form.bidTime(value)))
        elseif value ~= nil and Form.SWITCHES[key] then
            local on = value == true or value == "hold"
            add("- " .. L(Form.SWITCHES[key][1]) .. ": " .. L(on and "on" or "off"))
        end
    end
    if name == "allDeals" then
        add("")
        add(
            L(
                '"no limit" is saved as its own value, because 0 would let these purchases spend nothing. Units per post stays at 100%, which posts all at once, and an Active listing cap of 0 is no cap.'
            )
        )
    end
    heading("Strategies in All")
    local shown = {}
    for _, strategy in ipairs(R.STRATEGIES) do
        local on = s[strategy[1]] ~= false
        if values[strategy[1]] ~= nil then
            on = values[strategy[1]]
        end
        if on then
            shown[#shown + 1] = L(strategy[2])
        end
    end
    add(
        ("- %s: %s"):format(
            string.format(L("%d of %d shown"), #shown, #R.STRATEGIES),
            shown[1] and table.concat(shown, ", ") or L("none")
        )
    )
    if values.allFlip == nil then
        add("- " .. L("This profile leaves the strategy switches as you set them."))
    end
    heading("How it is worked out")
    add(
        "- " .. L("Resale profit = price × units, less the auction cut, the cost and the deposits a failed sale loses")
    )
    add("- " .. L("Vendor profit = (vendor price less the margin) × units, less the cost"))
    add("- " .. L("Return = profit / cost"))
    add(
        "- "
            .. L(
                "Sale chance estimates whether the entire quantity will sell before the listing expires. Older sales data and cheaper listings lower the estimate."
            )
    )
    add(
        "- "
            .. L(
                "Lowest price of a post = the higher of the cost with your minimum profit and cut, and the price floor"
            )
    )
    return table.concat(out, "\n")
end

function UI.showWhy(name)
    UI.showText(L("Why these values"), Form.why(name or UI.currentPreset()))
end

-- Settings package --------------------------------------------------------------------------
-- What follows a change of many settings at once (a package, Reset settings).
function Form.applied()
    F.Engine.offerTimers()
    UI.tipCache = nil
    if UI.theme and UI.theme.applyPreferences then
        UI.theme.applyPreferences()
    else
        UI.common.paintMeanings()
    end
    if UI.applyUIScale then
        UI.applyUIScale()
    elseif UI.applyScale then
        UI.applyScale()
    end
    if UI.win and UI.win.setEdgeDock then
        UI.win.setEdgeDock(F.db.settings.windowEdgeDock and true or false)
    end
    if UI.updateMinimap then
        UI.updateMinimap()
    end
    if UI.syncAppearance then
        UI.syncAppearance()
    end
    UI.loadSettings()
    if UI.refreshGeneralSettings and UI.settingFrames then
        UI.refreshGeneralSettings()
    end
end

function UI.exportSettings()
    local name = UI.currentPreset()
    UI.showText(
        L("Settings package: press Ctrl+A, then Ctrl+C to copy."),
        R.export(F.db.settings, name, name and UI.PRESET_LABELS[name])
    )
end

local REFUSED = {
    format = "This text is not a Forever Flip settings package.",
    version = "A newer Forever Flip made this package. Update the addon, then import it.",
    cut = "The package is cut short. Copy all of it again.",
    value = "Nothing was imported. This line has a value the setting does not take: %s",
}

-- True when the text was a package and its settings are in use now.
function Form.import(input)
    local pack, why, line = R.import(input)
    if not pack then
        F.Engine.notify(string.format(L(REFUSED[why] or REFUSED.format), line or ""))
        return false
    end
    -- The sniper has work of its own to start and stop, so it goes through its switch.
    local sniper = pack.settings.sniper
    pack.settings.sniper = nil
    local _, vendor = R.applyPackage(F.db.settings, pack)
    if sniper ~= nil and sniper ~= (F.db.settings.sniper and true or false) then
        F.Deals.setSniper(sniper)
    end
    F.Sniper.dropSkipped()
    F.Scan.onSettings(not vendor, true)
    Form.applied()
    if pack.unknown > 0 then
        F.Engine.notify(
            string.format(L("Settings imported. Lines this version does not know were left out: %d."), pack.unknown)
        )
    else
        F.Engine.notify("settings_imported")
    end
    UI.refresh()
    return true
end

function UI.importSettings()
    UI.showText("settings", "", Form.import)
end

-- Settings back to a new profile's (Data.resetSettings), asked first.
function UI.resetSettings()
    if F.db.settings.sniper then
        F.Deals.setSniper(false)
    end
    F.Data.resetSettings(F.db)
    F.Scan.onSettings(false, true)
    Form.applied()
    F.Engine.notify(savedNote(true))
    UI.refresh()
end

Form.RESET_SETTINGS_TIP =
    "Restores Balanced and the other settings of a new install, and clears My profiles. Prices, sales, journals, language and key bindings stay."
function UI.confirmResetSettings()
    UI.common.ask("FOREVERFLIP_RESET_SETTINGS", {
        title = L("Reset settings?"),
        item = {
            glyph = "settings",
            name = L("Balanced"),
            detail = L("Limits and options return to a new install's values"),
            value = L("Default profile"),
        },
        note = L("My profiles are cleared. Your data, language and key bindings stay."),
        accept = "Reset settings",
        danger = true,
        onAccept = UI.resetSettings,
    })
end

-- Saved data --------------------------------------------------------------------------------
-- What the saved file holds: rows of a name and a value, which stay with 0 after a reset, and notes
-- that are there only when there is something to tell.
function Form.dataFacts()
    local rows, notes = {}, {}
    local here, houses, all = 0, 0, 0
    local scope = F.Engine.scope()
    for id, m in pairs(F.db.markets or {}) do
        if type(m) == "table" and type(m.history) == "table" then
            houses = houses + 1
            local n = 0
            for _ in pairs(m.history) do
                n = n + 1
            end
            all = all + n
            if id == scope then
                here = n
            end
        end
    end
    local c = F.Engine.char()
    local function size(list)
        local n = 0
        for _ in pairs(list or {}) do
            n = n + 1
        end
        return n
    end
    local function row(label, value)
        rows[#rows + 1] = { label, type(value) == "number" and grouped(value) or value }
    end
    local learned = 0
    for _, b in pairs(F.db.deSeen or {}) do
        if (b.n or 0) >= F.Disenchant.LEARN then
            learned = learned + 1
        end
    end
    row("Items with price history", here)
    row("Journal entries", #(c.journal or {}))
    row("Items in stock", size(c.positions))
    row("Vendor prices confirmed", size(F.db.vendorSeen))
    row("Disenchant bands learned", learned)
    -- The scan these prices are from, as beside the menu. F.db.lastScan is when the account last asked for
    -- one, also at another auction house, and only counts the 15 minutes.
    local last = F.Scan.last
    row("Last full scan", last and last.at and UI.age(last.at) or L("No scans"))
    if houses > 1 then
        notes[#notes + 1] = string.format(L("Items with prices on all %d houses: %s."), houses, grouped(all))
    end
    local dropped = F.db.fitDropped
    if type(dropped) == "table" and (tonumber(dropped.items) or 0) > 0 then
        notes[#notes + 1] = string.format(
            L("At the last logout %d items seen longest ago were left out, so the saved file stays loadable."),
            dropped.items
        )
    end
    local differ = F.Merchant.differences()
    if #differ > 0 then
        notes[#notes + 1] = string.format(L("Vendor prices different from the game's item data: %d."), #differ)
    end
    for i = 1, math.min(2, #differ) do
        local d = differ[i]
        local name = U.itemInfo(d.id) or ("item " .. d.id)
        notes[#notes + 1] = string.format("  %s: %s (%s %s)", name, U.money(d.seen), L("game says"), U.money(d.client))
    end
    local limit = F.Deals.visitLimit()
    if limit then
        notes[#notes + 1] =
            string.format(L("Spent on deals this visit: %s of %s."), U.money(F.Engine.spent or 0), U.money(limit))
    end
    if (F.AH.forced or 0) > 0 then
        notes[#notes + 1] = string.format(
            L("The auction house throttle was stuck %d times; Forever Flip went on after 5 seconds."),
            F.AH.forced
        )
    end
    return rows, notes
end

function Form.sendScan(channel, name)
    local _, why = F.Share.send(channel, name)
    F.Engine.notify(why)
end

function Form.refreshSend()
    local last = F.Scan.last
    local scanned = last ~= nil and last.at ~= nil and not last.partial
    local ready = scanned and not F.Share.busy()
    UI.shareServer:SetEnabled(ready)
    UI.shareGuild:SetEnabled(ready)
    UI.shareGroup:SetEnabled(ready)
    UI.shareWhisper:SetEnabled(ready)
    UI.shareExport:SetEnabled(scanned and not F.Share.building)
    UI.shareCommunity:SetEnabled(UI.common.canSendScan())
    if UI.shareCommunityRow then
        UI.shareCommunityRow.say(Form.communityState())
    end
end

-- Where the player's last full scan stands on its way to the community.
function Form.communityState()
    local fresh, saved = F.Raw.fresh, #F.Raw.saved()
    if fresh then
        return UI.common.scanFacts(fresh)
    elseif F.Raw.unsaved then
        return L("Reload the interface to send it")
    elseif saved > 0 then
        return string.format(L("%d waiting for Sync"), saved)
    end
    return L("Make a full scan first")
end

function Form.communityHint()
    return L(
        "After a full scan you can send it here. The interface reloads, then Forever Flip Sync takes the scan and puts it on GitHub, where it improves everyone's prices. Nothing is sent without your click."
    ) .. "\n\n" .. Form.communityState()
end

-- One line of db.shareLog. The places are called what their Send buttons are.
local PLACES = { CHANNEL = "Server", GUILD = "Guild", PARTY = "Group", RAID = "Group" }
local SENT = { sent = "Sent to %s", none = "Offered to %s", stopped = "Stopped sending to %s" }
local function exchanged(e)
    local place = SENT[e.what] and PLACES[e.how]
    local line = e.how == "import" and L("Imported text")
        or string.format(L(SENT[e.what] or "Received from %s"), place and L(place) or e.who)
    local facts = { string.format(L("%d items"), e.items) }
    if e.takers then
        facts[2] = e.takers > 0 and string.format(L("asked for by %d"), e.takers) or L("nobody asked for it")
    end
    facts[#facts + 1] = UI.age(e.t)
    return line .. " (" .. table.concat(facts, ", ") .. ")"
end

-- What sharing did: groups of a name and its facts, for the Sync status of the Scanning page.
function Form.shareGroups()
    local function grey(s)
        return UI.C.dim .. s .. "|r"
    end
    local groups = {}
    local update = F.Raw.updateText()
    if update then
        groups[#groups + 1] = { "Update", { update } }
    end
    local left, items = F.Share.messagesLeft()
    if items then
        groups[#groups + 1] = { "Sending", { string.format(L("%d items, %d messages left"), items, left) } }
    end
    local community = F.Raw.community
    local official = F.Raw.official(F.Engine.scope())
    if official then
        groups[#groups + 1] =
            { "Blizzard", { string.format(L("Auction data of this house from %s"), UI.age(official)) } }
    elseif community and community.generated then
        -- Downloaded (by the helper, read at /reload) and published (by the data repository) are two
        -- different moments; each is shown with its own time.
        local here = community.scopes and community.scopes[F.Engine.scope()]
        local facts =
            { string.format(L("%d scans, downloaded by the helper %s"), community.scans, UI.age(community.generated)) }
        if here and here.publishedAt then
            facts[#facts + 1] = string.format(L("published %s"), UI.age(here.publishedAt))
        end
        groups[#groups + 1] = { "Community", facts }
        local house
        if here and here.reason then
            house = grey(string.format(L("No community price yet: %s."), here.reason))
        elseif not here or here.scans == 0 then
            house = grey(L("No community price yet: no scan of this auction house is published."))
        elseif here.own >= here.scans then
            house = grey(L("No community price yet: only your own scans are published, and you have them."))
        else
            house = string.format(
                L("%d scans by others, %d new, the newest %s"),
                here.scans - here.own,
                here.merged,
                UI.age(here.newest)
            )
        end
        local houseFacts = { house }
        -- How many players' scans the community price rests on: each one more makes it better.
        if here and here.sharers and here.sharers > 0 then
            houseFacts[#houseFacts + 1] = string.format(L("%d players share scans of this house"), here.sharers)
            if F.Raw.fresh then
                houseFacts[#houseFacts + 1] = grey(L("Add yours: Send my scan to the community"))
            end
        end
        groups[#groups + 1] = { "This house", houseFacts }
    else
        groups[#groups + 1] = { "Community", { grey(L("none: run the Forever Flip Sync helper to get it")) } }
    end
    -- What the helper did with the player's own scans (it lists the ones it shared, read at /reload).
    local shared, newest = F.Raw.sharedSummary()
    local own = { Form.communityState() }
    if shared > 0 then
        own[#own + 1] =
            string.format(L("Shared by the helper: %d of your scans, the newest %s"), shared, UI.age(newest))
    end
    groups[#groups + 1] = { "My scans", own }
    local log = {}
    for i, e in ipairs(F.db.shareLog or {}) do
        log[i] = exchanged(e)
    end
    groups[#groups + 1] = { "Shared scans", log[1] and log or { grey(L("nothing yet")) } }
    return groups
end

-- The same in a few words each, for the four cells of the Modern page: a name and what to show.
function Form.shareCells()
    local community, scope = F.Raw.community, F.Engine.scope()
    local official = F.Raw.official(scope)
    local here = community and community.scopes and community.scopes[scope]
    local whole = L("Not downloaded yet")
    if official then
        whole = UI.age(official)
    elseif community and community.generated then
        whole = string.format(L("%d scans"), community.scans) .. " • " .. UI.age(community.generated)
    end
    local house = L("No scans yet")
    if here and (here.scans or 0) > 0 then
        local others = here.scans - here.own
        house = others > 0
                and string.format(L("%d scans"), others) .. " • " .. string.format(L("%d new"), here.merged)
            or L("Only your scans")
    end
    local mine = F.Raw.fresh and L("Ready to send") or Form.communityState()
    local last = F.db.shareLog and F.db.shareLog[1]
    local word = last and (last.what == "in" and "Received" or last.what == "sent" and "Sent" or "Not sent")
    return {
        { official and "Blizzard" or "Community", whole },
        { "This house", house },
        { "My scans", mine },
        { "Shared scans", last and L(word) .. " • " .. UI.age(last.t) or L("Nothing yet") },
    }
end
