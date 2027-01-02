-- Saved data (SavedVariables ForeverFlipData).
--   settings          language, profit floors, spending share
--   vendor[itemID]    the client's vendor sell price (0 = cannot be sold to a vendor)
--   vendorSeen[itemID] what a merchant really paid: { p = copper each, t = when, c = client price }
--   deSeen[band]      own disenchant results per item band: { n = disenchants, [itemID] = units, got =
--                     { ["itemID:units"] = times }, odd = the same for results outside the item's table }
--   lastScan          time of the last full scan request (one per 15 minutes for the account)
--   scanOther         that request was another addon's: its name, or true when it is not known
--   markets[scope]    per auction house: history[key] = { scan = {...}, flow = {...} }, stats
--   chars[owner]      per character: positions, journal, pending purchases, listings
local F = ForeverFlip
local U = F.Util
local D = {}
local sub = string.sub
F.Data = D

D.DEFAULTS = {
    language = nil, -- "en" or "uk"; nil follows the game client
    vendorMinProfit = F.Market.THRESHOLDS.vendorMinProfit, -- copper per unit of a vendor deal
    minProfit = F.Market.THRESHOLDS.minProfit, -- copper per resale deal
    minROI = F.Market.THRESHOLDS.minROI, -- resale return on the money spent
    disenchantMaxLoss = F.Market.THRESHOLDS.disenchantMaxLoss, -- chance of a loss of a disenchant deal
    sellMinReturn = 0.05, -- the least a sale of own stock brings over the price paid
    spendShare = 0.8, -- share of the money on hand one deal may use
    -- 0 = automatic from the item's sales (the model's Auto), 1 = 2 h, 2 = 8 h, 3 = 24 h.
    duration = 0,
    clearDeals = true,
    clearDealsMinutes = 3,
    clearDealsOnQuit = true,
    clearDealsOnSwitch = true,
    itemShare = 0.3, -- share of the money one item may hold (stock and new resale)
    sniper = false, -- browse for cheap listings between scans
    professionPanel = true, -- cost, profit and what is missing beside the game's profession window
    professionLowest = false, -- that panel counts with the lowest price now instead of the usual one
    sniperNoGear = false, -- the sniper and the quick scan leave equipment out
    sniperNoMaterials = false, -- the same for the other kinds of items (Sniper.lua, KINDS)
    sniperNoConsumables = false,
    sniperNoRecipes = false,
    sniperNoOther = false,
    sniperMinPrice = 0, -- copper a unit: what the sniper and the quick scan look at (0 = no limit)
    sniperMaxPrice = 0,
    sniperMinUnits = 0, -- units on sale of goods that stack, or a share of a full stack
    alerts = true, -- sound and screen notice when a deal can be bought
    alertSound = true,
    alertPosition = "BOTTOM",
    alertDuration = 4,
    alertRepeatMinutes = 10,
    allReadyOnly = false,
    allHideWeak = false, -- Deals: resales with fewer than two measured sales intervals are left out
    allMinSaleChance = 0, -- Deals: resales, resets and trips below this chance are left out
    allMaxGold = 0, -- Deals: gold of the dearest deal shown (0 = no limit)
    profileLimits = false, -- the lists leave out deals below the profile's limits (a profile turns it on)
    alertMinProfit = 50, -- copper: smaller deals are listed without a notice
    tooltipPrices = true, -- price history lines in item tooltips
    tooltipShift = false, -- tooltip lines show without holding Shift
    undercutPercent = 0, -- 0: one legal price step below the cheapest other seller
    minPricePercent = 0, -- never post below this share of the usual price (0 = off)
    maxPricePercent = 2, -- a cheapest seller above this share of the usual price is ignored
    belowMin = "min", -- below the floor: "min" posts at the floor, "hold" keeps the item
    keepClick = "ALT-BUTTON1", -- the click that keeps an item or puts it back for sale; false = none
    learnBrowsing = true, -- the player's own searches update prices and deals
    readOtherScans = true, -- the list of a full scan another addon asked for is read here too
    highlight = true, -- mark deals in the game's Buy tab
    merchantWindow = true, -- a merchant opens on Forever Flip's window; false keeps the game's
    mailWindow = true, -- the auction letters open beside the mailbox; false leaves the button on it
    merchantBuyable = false, -- that window lists only what the player can buy now

    disenchant = true, -- disenchant deals (only for a character who knows Disenchant)
    shareReceive = false, -- merge full scans shared by guild and group members
    shareAuto = false, -- accepted from old profiles. Sending now requires a click
    shareChannel = true, -- use the realm channel for requests and manual offers
    -- Percent off the client's vendor price until a merchant's real price is seen. 0: in game every
    -- merchant price checked so far matched the client's, and 20% removed nearly all vendor deals
    -- (74 items below the vendor price in one scan, 1 left at 20%). A price a merchant really paid
    -- is always used for its item (vendorSeen).
    vendorMargin = 0,
    spendLimit = 0, -- gold one auction house visit may spend on deals (0 = no limit)
    leaveLots = 0, -- cheap lots (or commodity units) of a deal left for other buyers
    -- The market reset (Deals -> Market reset, internal id "median"): every lot under the
    -- usual price bought to relist alone. Always on (0 in medianShare or medianDayGold is off); its
    -- own money limits come on top of the ordinary ones.
    median = true,
    medianItemGold = 50, -- gold one item may take
    medianDayGold = 200, -- gold the strategy may spend in a day
    medianShare = 0.5, -- share of the money on hand the strategy may use
    autoVerify = false, -- legacy profiles only. Checks now start with a click
    -- Off pauses Sniper and repeated scans while the player uses the auction house.
    backgroundSearch = true,
    reviewLeads = true,
    hideUnlearned = false, -- Crafting: leave out recipes the character has not learned
    craftProfitOnly = false, -- Crafting: leave out recipes that bring no profit
    craftHideCooldown = true, -- Crafting: leave out recipes until their cooldown is over
    merchantCompare = true, -- say whether a merchant or the auction house sells an item for less
    -- The messages chat tab (Log.lua), which already reads a missing value as these.
    logEcho = { error = true }, -- categories also printed to the general chat
    logSound = true, -- a sound for an error
    soundSold = true, -- a coin sound when one of the player's auctions sold
    soundOutbid = true, -- an alarm when another player outbids the player
    soundUndercut = true, -- a sound when a check or a scan finds an own auction undercut
    soundExpired = true, -- a sound when an own auction ended unsold
    mode = "expert",
    tellAuctions = true, -- chat lines: a sale with its price, an auction undercut, a cancelled one back in the bags
    uiScalePercent = 100, -- relative to the original, automatically fitted windows
    pixelPerfect = false, -- keep the last manual percentage while matching the display
    reduceMotion = false,
    safeColors = false, -- good and bad in blue and orange instead of green and red
    winterLook = true, -- 25 December to 4 January: snow on the coin and one greeting (Season.lua)
    windowEdgeDock = true, -- allow the main window to tuck behind a screen edge like TSM
    windowLock = false, -- a drag moves no window
    startTab = "codex",
    logTabMade = false, -- the tab was made once; a closed tab is not made again by itself
    -- A whole vendor deal must bring 10 silver and 5% (Market.THRESHOLDS): smaller ones cost more
    -- clicks than they pay.
    vendorMinDeal = 1000,
    vendorMinROI = 0.05,
    -- Limits every deal must clear, whatever its kind (0 = off). They raise each kind's own limit
    -- (Market.thresholds), so one place keeps out the 5-copper deals of every list.
    dealMinProfit = 0,
    dealMinROI = 0,
    -- Advisor: posts of an item that nearly always sells go up to 10% above the cheapest other
    -- seller (never above the usual price). Off until the player turns it on (Advisor -> Plan).
    adaptivePrice = false,
    -- Posting and My auctions (Settings, Selling). These defaults post as before the settings came:
    -- everything at once, no reserve, no cap, any undercut answered. A profile sets its own.
    reserveShare = 0, -- share of the units held that Post next and Post all leave in the bags
    stackShare = 1, -- share of the units held one click posts
    listingCap = 0, -- lots of one item on sale at once (0 = no limit)
    relistGain = 0, -- the least a new post must bring over the old one, share of the price after the cut
    flagStale = false, -- My auctions marks lots priced below the item's floor now
    matchLowest = false, -- match the cheapest seller when an undercut would go below the floor
    matchPrice = false, -- post at the cheapest seller's price instead of undercutting it
    skipOwn = true, -- false: a new post joins the player's own cheapest auction at its price
    sellHideNoHistory = false, -- For sale leaves out items without a usual price
    sellHideBelowFloor = false, -- For sale leaves out items the market pays less for than the floor
    -- Which strategies show in Deals, All (Rules.STRATEGIES). Each keeps its own page.
    allFlip = true,
    allMedian = true,
    allBids = true,
    allVendor = true,
    allTransfer = true,
    allShop = true,
    allDisenchant = true,
    -- Farm
    farmTime = 20, -- minutes to spend, 0 without a limit
    farmGold = true, -- only goods the player can pay for now are in the sum
    farmPanel = true, -- the card of the run on the screen
    farmSmall = false, -- its one-line form
    farmPlace = false, -- { x, y } from the middle of the screen, once it was moved
    farmLock = false, -- the card stays where it is
    farmCombat = false, -- the card hides in a fight
    farmWorld = "both", -- on the game's world map: "both" (all), "ore", "herb", "shop", "run" (its stops alone) or "off"
    farmDots = "run", -- on the minimap, the same choices without "shop"
    farmCan = true, -- only what the player's skill can gather
    farmTip = true, -- price and own rate in the tooltip of a vein or plant
    farmSkip = true, -- a run goes on by itself from a stop where nothing is
    farmCrowded = true, -- ask to go on when a run meets far more empty stops than usual
    farmAddons = true, -- places and merchants of GatherMate2, GatherLite and Questie, while they are installed
    farmShare = false, -- tell others which zone is farmed and see theirs; off until the player agrees
    -- The unit each number of Rules.FIELDS is saved in: "percent" or "exact".
    settingsUnits = F.Rules.nativeUnits(),
}
-- What a found offer must pass (Settings, Deal checks) starts as the built-in rules it was before.
for key, value in pairs(F.Market.CHECKS) do
    D.DEFAULTS[key] = value
end

-- What a player starts with on the Scanning, Alerts, Opening, Tooltips and Diagnostics cards of
-- Settings, in the order they stand there. A new profile has it from the start. An older one gets it
-- only from Apply settings in the setup window, which first lists what it changes (UIWelcome), so it
-- is not in DEFAULTS where a missing value already means something else to an older file: no trace is
-- a trace that runs, no openSimple is a player who never chose.
D.START = {
    { "sniper", false },
    { "sniperNoGear", false },
    { "learnBrowsing", true },
    { "backgroundSearch", true },
    { "shareReceive", false },
    { "shareChannel", true },
    { "tellAuctions", true },
    { "alerts", true },
    { "alertSound", true },
    { "alertFlash", true },
    { "alertPosition", "BOTTOM" },
    { "alertDuration", 4 },
    { "alertRepeatMinutes", 10 },
    { "echo.error", true },
    { "echo.deal", false },
    { "echo.trade", false },
    { "echo.scan", false },
    { "soundSold", true },
    { "soundOutbid", true },
    { "soundUndercut", true },
    { "soundExpired", true },
    { "logSound", true },
    { "openSimple", true },
    { "startTab", "codex" },
    { "openPage", "last" },
    { "tooltipMode", "always" },
    { "tooltipSelling", true },
    { "tooltipRecommendation", true },
    { "tooltipDemand", true },
    { "tooltipChart", true },
    { "tooltipHeading", true },
    { "tooltipTimes", true },
    { "tooltipReferences", true },
    { "tooltipWarnings", true },
    { "tooltipStock", true },
    { "tooltipLevelling", true },
    { "trace", false },
    { "dev", false },
}
-- db.startSet: the set the player last applied or declined. A later change of START that everyone
-- should be asked about raises this number; without that a player is asked once.
D.START_SET = 1

-- The value of one START entry in the settings `s`, a missing one read as the addon reads it.
function D.startValue(s, key)
    local category = key:match("^echo%.(.+)$")
    if category then
        if type(s.logEcho) ~= "table" then
            return category == "error"
        end
        return s.logEcho[category] == true
    elseif key == "tooltipMode" then
        return s.tooltipPrices == false and "off" or s.tooltipShift and "shift" or "always"
    elseif key == "openPage" then
        return s.openPage or "last"
    elseif key == "openSimple" or key == "dev" then
        return s[key] == true
    end
    local value = s[key]
    if value == nil then
        value = D.DEFAULTS[key]
    end
    return value == nil or value
end

function D.setStart(s, key, value)
    local category = key:match("^echo%.(.+)$")
    if category then
        s.logEcho = type(s.logEcho) == "table" and s.logEcho or { error = true }
        s.logEcho[category] = value
    elseif key == "tooltipMode" then
        s.tooltipPrices = value ~= "off"
        s.tooltipShift = value == "shift"
    elseif key == "openPage" then
        s.openPage = value ~= "last" and value or nil
    elseif key == "trace" then
        if value then
            s.trace = nil
        else
            s.trace = false
        end
    elseif key == "dev" then
        if s.dev and not value then
            s.trace = false
        end
        s.dev = value or nil
    elseif F.Rules.FIELDS[key] then
        F.Rules.apply(s, { [key] = value })
    else
        s[key] = value
    end
end

-- Brings the settings `s` to START. What already has the value stays untouched, its unit too.
function D.start(s)
    for _, entry in ipairs(D.START) do
        if D.startValue(s, entry[1]) ~= entry[2] then
            D.setStart(s, entry[1], entry[2])
        end
    end
end

-- What going from the settings `s` to `draft` changes to a START value: { key, now, after }, in the
-- order of START. A change the player made to something else is theirs and is not told.
function D.startChanges(s, draft)
    local out = {}
    for _, entry in ipairs(D.START) do
        local now = D.startValue(s, entry[1])
        if now ~= entry[2] and D.startValue(draft, entry[1]) == entry[2] then
            out[#out + 1] = { entry[1], now, entry[2] }
        end
    end
    return out
end

-- Trading profiles. The keys are stable (saved data, macros, packages); the names shown are in
-- UISettings.PRESET_LABELS: aggressive is Opportunity, hardcore Capital guard.
--
-- Every profile names every setting of Settings' Profile, Buying, Deal checks and Selling pages and Lots
-- kept on Scanning, so a choice leaves nothing of the one before it. Only Kinds of items on Buying is in
-- no profile: it says what the player trades. The rules between the columns:
-- a limit gets looser from Capital guard over Balanced and Opportunity to All Deals; a profile only limits
-- what is worth buying and never turns on a filter that hides the rest (Only deals ready to buy, limited
-- data, no history, below the floor), because on three saved scans those alone left All empty; what a merchant
-- pays is fixed, so no profile asks more of a vendor deal than Balanced does, and Vendor hunter asks nothing: it
-- never lists fewer of them than All Deals; the lots kept cover the largest reset the profile buys; a deal shown in All costs between One item and One deal.
-- A number is in its field's own unit (Rules.FIELDS) unless PRESET_UNITS says otherwise.
local NO_LIMIT = F.Market.NO_LIMIT
local ORDER = { "balanced", "aggressive", "allDeals", "hardcore", "vendorHunter" }
-- stylua: ignore
local PROFILES = {
    --                      Balanced  Opportunity  All Deals  Capital guard  Vendor hunter
    -- Profile. Each kind has its own limits, so the shared ones start off.
    dealMinProfit      = { 0,        0,           0,         0,             0 },
    dealMinROI         = { 0,        0,           0,         0,             0 },
    minProfit          = { 100,      50,          0,         500,           200 },
    minROI             = { 0.2,      0.1,         0,         0.4,           0.3 },
    disenchantMaxLoss  = { 1,        1,           1,         0.25,          0.5 },
    vendorMinDeal      = { 100,      5,           0,         100,           0 },
    vendorMinProfit    = { 10,       5,           0,         10,            0 },
    vendorMinROI       = { 0.02,     0,           0,         0.02,          0 },
    spendShare         = { 0.8,      0.85,        NO_LIMIT,  0.25,          0.5 },
    itemShare          = { 0.3,      0.4,         NO_LIMIT,  0.1,           0.15 },
    alertMinProfit     = { 50,       20,          0,         100,           100 },
    -- Buying. Above 60% Sale chance an item needs days of scans, so more than that hides all but a few.
    allReadyOnly       = { false,    false,       false,     false,         false },
    allHideWeak        = { false,    false,       false,     false,         false },
    allMinSaleChance         = { 0.6,      0.45,        0,         0.6,           0.6 },
    allMaxGold         = { 0.3,      0.5,         0,         0.15,          0.5 },
    profileLimits      = { true,     true,        false,     true,          true },
    reviewLeads        = { true,     true,        true,      true,          true },
    medianItemGold     = { 0.3,      0.4,         NO_LIMIT,  0.1,           0.15 },
    medianDayGold      = { 0.6,      0.85,        NO_LIMIT,  0.25,          0.35 },
    medianShare        = { 0.5,      0.8,         NO_LIMIT,  0.25,          0.5 },
    allFlip            = { true,     true,        true,      true,          true },
    allMedian          = { true,     true,        true,      true,          true },
    allBids            = { true,     true,        true,      true,          true },
    allVendor          = { true,     true,        true,      true,          true },
    allTransfer        = { true,     true,        true,      true,          true },
    allShop            = { true,     true,        true,      true,          true },
    allDisenchant      = { true,     true,        true,      true,          true },
    spendLimit         = { 0.8,      1,           0,         0.25,          0.5 },
    vendorMargin       = { 0,        0,           0,         0,             0 },
    leaveLots          = { 0,        0,           0,         0,             0 },
    -- Deal checks. The ones of Rules.EXCLUSIVE are on in every profile.
    resaleMinSales     = { 0.5,      0.3,         0,         1,             0.5 },
    resaleDays         = { 1,        2,           NO_LIMIT,  1,             1 },
    resaleNewUnits     = { 2,        3,           NO_LIMIT,  1,             2 },
    resaleSeenOnly     = { true,     true,        false,     true,          true },
    resaleNeedsData    = { true,     true,        false,     true,          true },
    skipNeverSold      = { true,     true,        false,     true,          true },
    hideOverGold       = { true,     true,        false,     true,          true },
    countHeld          = { true,     true,        false,     true,          true },
    lowerUnsold        = { true,     true,        true,      true,          true },
    carryLimit         = { true,     true,        true,      true,          true },
    tripMinReturn      = { 0.25,     0.15,        0,         0.4,           0.25 },
    disenchantKnown    = { true,     true,        true,      true,          true },
    resetDays          = { 3,        4,           NO_LIMIT,  2,             2 },
    resetMinSaleChance       = { 0.1,      0.05,        0,         0.3,           0.2 },
    resetMaxLots       = { 40,       60,          NO_LIMIT,  20,            20 },
    resetMaxCuts       = { 1,        2,           NO_LIMIT,  0.5,           1 },
    resetNeedsGain     = { true,     true,        true,      true,          true },
    capUsual           = { true,     true,        true,      true,          true },
    capPaid            = { true,     true,        true,      true,          true },
    capGap             = { true,     true,        true,      true,          true },
    capSources         = { true,     true,        true,      true,          true },
    bidTime            = { 1,        2,           3,         0,             1 },
    bidMinSales        = { 0.5,      0.3,         0,         1,             0.5 },
    bidsKept           = { 100,      200,         500,       50,            100 },
    -- Selling. A profile that waits for its floor also flags the auctions below it.
    sellMinReturn      = { 0.12,     0.08,        0,         0.25,          0.15 },
    minPricePercent    = { 0.9,      0.85,        0,         0.95,          0.9 },
    belowMin           = { "min",    "min",       "min",     "hold",        "hold" },
    reserveShare       = { 0.1,      0,           0,         0.25,          0.15 },
    stackShare         = { 1,        1,           1,         0.5,           1 },
    listingCap         = { 5,        8,           0,         2,             3 },
    relistGain         = { 0.05,     0.02,        0,         0.12,          0.05 },
    flagStale          = { false,    false,       false,     true,          true },
    undercutPercent    = { 0,        0.005,       0,         0,             0 },
    matchPrice         = { false,    false,       false,     false,         false },
    matchLowest        = { true,     true,        false,     true,          true },
    skipOwn            = { true,     true,        true,      true,          true },
    maxPricePercent    = { 1.8,      2.5,         0,         1.5,           1.8 },
    adaptivePrice      = { false,    false,       false,     false,         false },
    sellHideNoHistory  = { false,    false,       false,     false,         false },
    sellHideBelowFloor = { false,    false,       false,     false,         false },
    -- Scanning. A merchant takes any number, so more lots make the vendor deals larger.
    scanRows           = { 40,       60,          100,       40,            100 },
}
D.PRESETS = {
    -- Safe start, the profile of new installs up to 3.7.0-beta.3. No card any more; kept for the
    -- saved data and packages that name it, with the eight limits it always had.
    careful = {
        minROI = 0.35,
        minProfit = 500,
        vendorMinProfit = 15,
        vendorMinDeal = 1000,
        vendorMinROI = 0.05,
        spendShare = 0.5,
        itemShare = 0.15,
        alertMinProfit = 100,
    },
}
-- The gold limits a profile sets as a share, so it fits a wallet of any size.
local SHARES = {
    allMaxGold = "percent",
    spendLimit = "percent",
    medianItemGold = "percent",
    medianDayGold = "percent",
}
D.PRESET_UNITS = {}
for i, name in ipairs(ORDER) do
    local preset = {}
    for key, values in pairs(PROFILES) do
        preset[key] = values[i]
    end
    D.PRESETS[name] = preset
    D.PRESET_UNITS[name] = name ~= "allDeals" and SHARES or nil
end
-- A new install starts on Balanced; a player who has settings keeps every value, so an update
-- never changes limits behind their back.
D.NEW_PRESET = "balanced"

-- A character's last 500 activities are the authoritative journal. Keep only the auction
-- purchases that roll out of it, so a recount can correct a buy without leaving a second copy.
-- The oldest entry advances around a bounded ring instead of shifting every row at capacity.
D.PURCHASE_KEEP = 7 * 86400
D.PURCHASE_MAX = 2000
local function purchaseSlot(ledger, index)
    return (ledger.first + index - 2) % D.PURCHASE_MAX + 1
end

function D.purchaseAt(ledger, index)
    return ledger[purchaseSlot(ledger, index)]
end

local function dropPurchase(ledger)
    ledger[ledger.first] = nil
    ledger.first, ledger.count = ledger.first % D.PURCHASE_MAX + 1, ledger.count - 1
end

local function validPurchase(e, cutoff)
    return type(e) == "table"
        and not e.merchant
        and type(e.key) == "string"
        and U.finite(e.qty)
        and e.qty > 0
        and U.finite(e.at)
        and e.at >= cutoff
end

-- What left the journal today (char.earlierToday), oldest first: Today and the day's limit for market resets
-- count the local day from the journal, which a busy day outgrows. Gone with the day.
D.TODAY_MAX = 3000
local function dropOldToday(char, start)
    local list = char.earlierToday
    local last = type(list) == "table" and list[#list]
    if list ~= nil and not (type(last) == "table" and U.finite(last.at) and last.at >= start) then
        char.earlierToday = nil
    end
end

local function keepToday(char, e, start)
    if e.at and e.at >= start then
        local list = char.earlierToday or {}
        char.earlierToday = list
        list[#list + 1] = {
            at = e.at,
            kind = e.kind,
            key = e.key,
            name = e.name,
            qty = e.qty,
            amount = e.amount,
            profit = e.profit,
            strategy = e.strategy,
        }
        if #list > D.TODAY_MAX then
            table.remove(list, 1)
        end
    end
end

-- The entries of the local day from `start` to `stop` that left the journal.
function D.earlierToday(char, start, stop)
    local out = {}
    for _, e in ipairs(type(char.earlierToday) == "table" and char.earlierToday or {}) do
        if type(e) == "table" and U.finite(e.at) and e.at >= start and e.at < stop then
            out[#out + 1] = e
        end
    end
    return out
end

local function trimPurchases(char, cutoff)
    local ledger = char.purchaseLedger
    if not ledger then
        return
    end
    if
        type(ledger) == "table"
        and U.finite(ledger.first)
        and ledger.first >= 1
        and ledger.first <= D.PURCHASE_MAX
        and ledger.first % 1 == 0
        and U.finite(ledger.count)
        and ledger.count <= D.PURCHASE_MAX
        and ledger.count % 1 == 0
    then
        while ledger.count > 0 do
            local e = ledger[ledger.first]
            if type(e) == "table" and U.finite(e.at) and e.at >= cutoff then
                return
            end
            dropPurchase(ledger)
        end
    end
    char.purchaseLedger = nil
end

-- Scans stop at the first older purchase. Repair gaps and out-of-order rows once on
-- login, because a gap in a wrapped ring could count another slot twice.
local function openPurchases(char, cutoff)
    trimPurchases(char, cutoff)
    dropOldToday(char, F.Engine and F.Engine.clock and F.Analytics and F.Analytics.dayStart(F.Engine.clock()) or cutoff)
    local ledger = char.purchaseLedger
    if not ledger then
        return
    end
    local earliest = cutoff
    for i = 1, ledger.count do
        local e = D.purchaseAt(ledger, i)
        if not validPurchase(e, earliest) then
            local kept = { first = 1 }
            for j = 1, ledger.count do
                local row = D.purchaseAt(ledger, j)
                if validPurchase(row, cutoff) then
                    kept[#kept + 1] = row
                end
            end
            table.sort(kept, function(a, b)
                return a.at < b.at
            end)
            kept.count = #kept
            char.purchaseLedger = kept[1] and kept or nil
            return
        end
        earliest = e.at
    end
end

function D.open(saved)
    local fresh = type(saved) ~= "table"
    local db = type(saved) == "table" and saved or {}
    db.settings = type(db.settings) == "table" and db.settings or {}
    if not fresh and (tonumber(db.schemaVersion) or 0) <= D.SCHEMA_VERSION then
        F.Release38.open(db)
    end
    db.switchesGone = F.Release38.takeSwitches(db.settings) or db.switchesGone
    -- The old sound switch also controlled the taskbar. Keep that choice on upgrade.
    if db.settings.alertFlash == nil then
        db.settings.alertFlash = db.settings.alertSound ~= false
    end
    if fresh and D.NEW_PRESET then
        F.Rules.apply(db.settings, D.PRESETS[D.NEW_PRESET], D.PRESET_UNITS[D.NEW_PRESET])
    end
    -- A setting of another type than its default (an edited or damaged file) raised an error on every
    -- redraw that compared it. A newer version may have changed the type on purpose: its file stays.
    local ours = (tonumber(db.schemaVersion) or 0) <= D.SCHEMA_VERSION
    for k, v in pairs(D.DEFAULTS) do
        local value = db.settings[k]
        if ours and value ~= nil and (type(value) ~= type(v) or type(v) == "number" and not U.finite(value)) then
            local number = type(v) == "number" and type(value) == "string" and tonumber(value)
            db.settings[k] = U.finite(number) and number or nil
        end
        if db.settings[k] == nil then
            -- A table default is copied: a profile changing it must not change the default.
            db.settings[k] = type(v) == "table" and U.copy(v) or v
        end
    end
    if
        ours
        and (
            db.settings.clearDealsMinutes < 1
            or db.settings.clearDealsMinutes > F.Rules.OPTIONS.clearDealsMinutes.max
            or db.settings.clearDealsMinutes % 1 ~= 0
        )
    then
        db.settings.clearDealsMinutes = D.DEFAULTS.clearDealsMinutes
    end
    if fresh then
        D.start(db.settings)
        db.startSet = D.START_SET
    end
    db.vendor = type(db.vendor) == "table" and db.vendor or {}
    db.vendorSeen = type(db.vendorSeen) == "table" and db.vendorSeen or {}
    db.deSeen = type(db.deSeen) == "table" and db.deSeen or {}
    db.refused = type(db.refused) == "table" and db.refused or {}
    db.markets = type(db.markets) == "table" and db.markets or {}
    db.chars = type(db.chars) == "table" and db.chars or {}
    db.characterIdentity = type(db.characterIdentity) == "table" and db.characterIdentity or {}
    db.identityCollisions = type(db.identityCollisions) == "table" and db.identityCollisions or {}
    -- Before the migrations: they read the packed records as lists (D.openHistories).
    D.openChunks(db)
    D.openHistories(db)
    D.openItemKeys(db)
    D.migrate(db)
    if (tonumber(db.schemaVersion) or 0) <= D.SCHEMA_VERSION then
        -- Earlier saves could still hold bid candidates after their scan's offers expired.
        if type(db.bidCandidates) == "table" then
            for scope in pairs(db.bidCandidates) do
                local market = db.markets[scope]
                local last = type(market) == "table" and market.last
                if type(last) == "table" and last.offersExpired then
                    db.bidCandidates[scope] = nil
                end
            end
        end
        local cutoff = (F.Engine and F.Engine.clock and F.Engine.clock() or 0) - D.PURCHASE_KEEP
        for _, char in pairs(db.chars) do
            if type(char) == "table" then
                openPurchases(char, cutoff)
            end
        end
    end
    return db
end

-- The settings of a new profile (Settings > Data > Reset settings): the defaults and the starting
-- profile. The language, the mode of this visit, the chat tab flag and the detected client
-- durations stay. My profile goes with the rest.
D.KEPT_SETTINGS = {
    language = true,
    logTabMade = true,
    classicUI = true,
    look = true,
    mode = true,
    auctionDurations = true,
}
function D.resetSettings(db)
    local fresh = D.open(nil).settings
    for k in pairs(db.settings) do
        if not D.KEPT_SETTINGS[k] then
            db.settings[k] = nil
        end
    end
    for k, v in pairs(fresh) do
        if not D.KEPT_SETTINGS[k] then
            db.settings[k] = v
        end
    end
    db.startSet = D.START_SET
    return db
end

-- A clean start the player asked for (Settings, /ff reset): a new profile of nothing but the
-- player's own settings. Prices, sales, journals, positions and the shopping list all go.
function D.reset(db)
    local fresh = D.open(nil)
    if type(db) == "table" and type(db.settings) == "table" then
        fresh.settings, fresh.startSet = U.copy(db.settings), db.startSet
    end
    return fresh
end

-- Until 3.9.0-beta.2 a sale left the lost deposits of its units in p.lost of the stock that stayed (p.cost gave up
-- their share), so the price paid came out too low. The movements of the purchases replay what stayed. Without all
-- of them, each purchase gives up the share of the units it no longer holds.
local EXITS = { sell = true, vendor = true, craft = true, disenchant = true }
-- The movements whose amount is money lost. A post has its asking price there.
local LOSSES = { cancel = true, expired = true, ["return"] = true, loss = true }
-- The lost deposits the products of a chain took over from their materials: what the lots used up passed on
-- above their price. Nil when the chain or one of those lots is no longer kept.
local function takenOver(char, byId, id, seen)
    local chain = type(char.chains) == "table" and char.chains[id]
    if type(chain) ~= "table" or type(chain.inputs) ~= "table" or seen[id] then
        return nil
    end
    seen[id] = true
    local total = 0
    for _, input in ipairs(chain.inputs) do
        for _, ref in ipairs(type(input.lots) == "table" and input.lots or {}) do
            local lot = byId[ref.id]
            local qty = lot and tonumber(lot.qty) or 0
            local before = qty > 0 and (lot.chain and takenOver(char, byId, lot.chain, seen) or not lot.chain and 0)
            if not before then
                return nil
            end
            local n = (tonumber(ref.qty) or 0) / qty
            total = total + math.max(0, (tonumber(ref.amount) or 0) - (tonumber(lot.cost) or 0) * n) + before * n
        end
    end
    seen[id] = nil
    return total
end
-- Tells for a lot of `char` the lost deposits a unit of it came with: none for a purchase, nil when unknown.
local function cameWith(char)
    local byId = {}
    for _, lot in ipairs(type(char.lots) == "table" and char.lots or {}) do
        if type(lot) == "table" and lot.id then
            byId[lot.id] = lot
        end
    end
    return function(lot)
        if not lot.chain then
            return 0
        end
        local total = takenOver(char, byId, lot.chain, {})
        local of = total and tonumber(char.chains[lot.chain].cost) or 0
        return total and (of > 0 and total * (tonumber(lot.cost) or 0) / of or 0) / math.max(1, tonumber(lot.qty) or 1)
    end
end
local function repairLost(char)
    local came = cameWith(char)
    for key, p in pairs(char.positions) do
        local held = type(p) == "table" and tonumber(p.qty) or 0
        if held > 0 and (tonumber(p.lost) or 0) > 0 then
            local events, left, share, known = {}, 0, 0, true
            for _, lot in ipairs(char.lots) do
                if type(lot) == "table" and lot.key == key then
                    local open, sold, with = tonumber(lot.left) or 0, tonumber(lot.sold) or 0, came(lot)
                    known = known and with ~= nil
                    if open > 0 then
                        left = left + open
                        share = share
                            + (tonumber(lot.lost) or 0) * open / (open + sold + (tonumber(lot.converted) or 0))
                            + (with or 0) * open
                    end
                    for _, e in ipairs(type(lot.events) == "table" and lot.events or {}) do
                        events[#events + 1] = { e = e, at = tonumber(e.at) or 0, order = #events, with = with or 0 }
                    end
                end
            end
            table.sort(events, function(a, b)
                if a.at ~= b.at then
                    return a.at < b.at
                end
                return a.order < b.order
            end)
            local qty, lost = 0, 0
            for _, row in ipairs(events) do
                local e = row.e
                local n = tonumber(e.qty) or 0
                if e.kind == "buy" then
                    qty, lost = qty + n, lost + row.with * n
                elseif EXITS[e.kind] then
                    n = math.min(n, qty)
                    lost = n > 0 and lost - lost * n / qty or lost
                    qty = qty - n
                elseif LOSSES[e.kind] and qty > 0 then
                    lost = lost + (tonumber(e.amount) or 0)
                end
            end
            local kept = known and (qty == held and lost or left == held and share) or p.lost
            p.lost = math.min(p.lost, math.floor(kept + 0.5))
        end
    end
end

-- Schema of ForeverFlipData: db.schemaVersion is the number of D.MIGRATIONS already applied. Each
-- migration runs once, in order, from the file's version up; each is idempotent too (it keeps its
-- own older marker), so a file without schemaVersion, written before migrations had numbers, is
-- brought up safely. A fresh file runs them all and gets the current version. A file of a newer
-- Forever Flip (a version this one does not know) is left as it is, with a warning in the log.
-- The derived sales statistics have their own version (D.STATS_VERSION, rebuilt by Scan).
D.MIGRATIONS = {
    -- 1: 1.2.0-beta.1 to beta.3 saved a default margin of 20%: back to the new default, once.
    function(db)
        if not db.vendorMarginReset then
            if db.settings.vendorMargin == 20 then
                db.settings.vendorMargin = 0
            end
            db.vendorMarginReset = true
        end
    end,
    -- 2: sales measured by an older model are dropped (D.cleanSales, db.salesModel).
    function(db)
        D.cleanSales(db)
    end,
    -- 3: Under market was saved off with 20% of the gold, the old defaults: the new ones, once.
    -- A player who changed either keeps their choice.
    function(db)
        if not db.medianDefaults then
            local s = db.settings
            if s.median == false and s.medianShare == 0.2 then
                s.median, s.medianShare = true, 0.5
            end
            db.medianDefaults = 2
        end
    end,
    -- 4: Market reset lost its Turn on box (0 in its "% of gold" is off now): a page saved off
    -- keeps being off as a share of 0.
    function(db)
        local s = db.settings
        if s.median == false then
            s.median, s.medianShare = true, 0
        end
    end,
    -- 5: db.blocked held two lists in one table: the ignore list (key -> name) and, from 3.0, the
    -- game's blocked actions (an array of records), which then showed up as ignored "items".
    -- They are apart now: db.ignored and db.blockedActions.
    function(db)
        local old = db.blocked
        if type(old) ~= "table" then
            db.blocked = nil
            return
        end
        db.ignored = type(db.ignored) == "table" and db.ignored or {}
        db.blockedActions = type(db.blockedActions) == "table" and db.blockedActions or {}
        for key, value in pairs(old) do
            if type(key) == "string" then
                db.ignored[key] = db.ignored[key] or value
            end
        end
        for _, record in ipairs(old) do
            if type(record) == "table" and record.func then
                db.blockedActions[#db.blockedActions + 1] = record
            end
        end
        db.blocked = nil
    end,
    -- 6: local purchase exclusions, kept apart from market and shared data.
    function(db)
        db.ignoredSellers = type(db.ignoredSellers) == "table" and db.ignoredSellers or {}
    end,
    -- 7: a private list of observed auction IDs per character and house. Historical
    -- posts cannot establish which individual auctions are still active.
    function(db)
        for _, c in pairs(type(db.chars) == "table" and db.chars or {}) do
            if type(c) == "table" and type(c.ownedSnapshots) ~= "table" then
                c.ownedSnapshots = {}
            end
        end
    end,
    function(db)
        local s = db.settings
        local inner = tonumber(s.windowScale)
        if
            U.finite(inner)
            and inner >= 0.8
            and inner <= 1.25
            and not s.pixelPerfect
            and (tonumber(s.uiScalePercent) or 100) == 100
        then
            s.uiScalePercent = math.floor(inner * 100 + 0.5)
        end
        s.windowScale = nil
        s.startTab = "codex"
        s.mode = s.openSimple and "simple" or "expert"
        s.logTabMade = false
    end,
    -- 9: per-item posting rules and posting groups were removed. Global selling settings and
    -- stock positions remain the source of truth, so discard the obsolete saved tables.
    function(db)
        db.rules = nil
        db.groupOf = nil
        db.groupRules = nil
    end,
    -- 10: keep a character's stable GUID and full name beside the legacy owner key.  The
    -- owner key is still accepted for old files, while a later character with the same first
    -- name is assigned a GUID suffix instead of silently merging its journal and stock.
    function(db)
        db.characterIdentity = type(db.characterIdentity) == "table" and db.characterIdentity or {}
        db.identityCollisions = type(db.identityCollisions) == "table" and db.identityCollisions or {}
    end,
    -- 11: the craft queue was removed (Crafting buys the materials of its products on the page):
    -- each character's saved queue goes, so no Advisor row points at crafts that cannot be shown.
    function(db)
        for _, c in pairs(type(db.chars) == "table" and db.chars or {}) do
            if type(c) == "table" then
                c.craftQueue = nil
            end
        end
    end,
    -- 12: mark files that can hold hz2 so an older addon warns about the unread history.
    -- D.openChunks already read both formats before the migrations. The next logout writes hz2.
    function() end,
    -- 13: a character can keep purchases that left the journal. Only an eviction creates
    -- the ledger. Older purchases still in the journal must not be copied a second time.
    function() end,
    -- 14: every number of Settings has a unit beside it, the one it was always saved in; the
    -- strategies of Deals, All have a switch each. No value of the player changes: allDeals and the
    -- other profiles live in D.PRESETS, not in the file.
    function(db)
        local s = db.settings
        local units = type(s.settingsUnits) == "table" and s.settingsUnits or {}
        for key, native in pairs(F.Rules.nativeUnits()) do
            if units[key] ~= "percent" and units[key] ~= "exact" then
                units[key] = native
            end
        end
        s.settingsUnits = units
        for _, strategy in ipairs(F.Rules.STRATEGIES) do
            if s[strategy[1]] == nil then
                s[strategy[1]] = true
            end
        end
    end,
    -- 15: files that can hold hz3, so an addon older than it warns about the history it cannot read.
    function() end,
    -- 16: the switch beside Keep in bags is gone, so a reserve switched off becomes a reserve of 0,
    -- in the settings and in each of My profiles. Four saved values nothing reads any more go too.
    function(db)
        local s = db.settings
        F.Rules.foldReserve(s)
        for _, key in pairs(F.Rules.SLOT_KEYS) do
            if type(s[key]) == "table" then
                F.Rules.foldReserve(s[key])
            end
        end
        s.tooltipCompact, s.allCraft, s.allLevel = nil, nil, nil
        db.diag = nil
    end,
    -- 17: the price of goods a merchant has a few of no longer counts as a material's price. One that
    -- another merchant sells without a limit is learned again at the next visit.
    function(db)
        if type(db.merchantPrices) == "table" and type(db.limited) == "table" then
            for id in pairs(db.limited) do
                db.merchantPrices[id] = nil
            end
        end
    end,
    -- 18: the checks built into the search for deals became settings. They start as they were, in My
    -- profiles too. Only settings equal to All Deals lose them, as that profile does now.
    function(db)
        F.Rules.fillChecks(db.settings, db.settings.settingsUnits)
        for _, key in pairs(F.Rules.SLOT_KEYS) do
            local mine = db.settings[key]
            if type(mine) == "table" then
                mine.units = type(mine.units) == "table" and mine.units or {}
                F.Rules.fillChecks(mine, mine.units)
            end
        end
    end,
    -- 19: Opportunity, Capital guard and Vendor hunter of 3.7.0 move to the limits those cards set now.
    -- Core tells the player once.
    function(db)
        db.profileMoved = F.Rules.renewProfile(db.settings)
    end,
    -- 20: the lost deposits of units already sold leave the stock (repairLost).
    function(db)
        for _, c in pairs(type(db.chars) == "table" and db.chars or {}) do
            if type(c) == "table" and type(c.positions) == "table" and type(c.lots) == "table" then
                repairLost(c)
            end
        end
    end,
    -- 21: profit, purchases and sales are counted by the player's own days, not by UTC days (D.localDays).
    function(db)
        for _, c in pairs(type(db.chars) == "table" and db.chars or {}) do
            if type(c) == "table" and type(c.daily) == "table" then
                D.localDays(c)
            end
        end
    end,
}
D.SCHEMA_VERSION = #D.MIGRATIONS

-- A separate display series. Writing these minima into market.history would
-- make them eligible for sharing, market estimates and percentage orders.
function D.auctionatorDays(entry, epoch, now, keep)
    if type(entry) ~= "table" or type(entry.l) ~= "table" or not U.finite(epoch) then
        return
    end
    local days, today = {}, math.floor((now - epoch) / 86400)
    for day = today - keep + 1, today do
        local index = tostring(day)
        local low = entry.l[index]
        if U.finite(low) and low > 0 then
            local qty = type(entry.a) == "table" and entry.a[index]
            days[#days + 1] = {
                d = math.floor(now / 86400) - (today - day),
                min = low,
                m = low,
                auctionator = true,
                n = U.finite(qty) and qty >= 0 and qty or nil,
            }
        end
    end
    if #days > 0 then
        return {
            days = days,
            source = "Auctionator",
            reference = F.Market.priceStats(F.Market.dayPrices(days, now, keep, "m")).median,
        }
    end
end

function D.migrate(db)
    local version = tonumber(db.schemaVersion) or 0
    if version > D.SCHEMA_VERSION then
        if F.Log and F.Log.add then
            local text = "Saved data comes from a newer Forever Flip (schema %d, this version knows %d): left as it is."
            F.Log.add("error", string.format(F.Locale and F.Locale.text(text) or text, version, D.SCHEMA_VERSION))
        end
        return
    end
    for i = math.max(version, 0) + 1, D.SCHEMA_VERSION do
        D.MIGRATIONS[i](db)
        db.schemaVersion = i
    end
    db.schemaVersion = D.SCHEMA_VERSION
end

-- Sales measured before 1.2.0-beta.4 counted reposts (and the flow cancelled, expired and repriced
-- auctions) as sales: in game, 194 "sales" of an item with 31 units listed, and gear "sold" at
-- asking prices nobody paid. They are dropped once, to be measured again with the confirmation
-- by the next scan; prices and listed units stay. Model 3 (1.2.0-beta.8) drops them once more: a
-- lot taken down and posted again at a new price still counted as sold, and so did the player's
-- own purchases. Model 4 (1.2.0-beta.8): parts of the server's answer were read as complete
-- scans, and the lots missing from a part were read as bought (in game, 518 units of an oil
-- "sold" in 1.6 hours); the lots kept for the comparison and the house's size go too.
D.SALES_MODEL = 4
function D.cleanSales(db)
    if (tonumber(db.salesModel) or 1) >= D.SALES_MODEL then
        return
    end
    for _, m in pairs(db.markets) do
        if type(m) == "table" and type(m.history) == "table" then
            m.peak = nil
            for _, h in pairs(m.history) do
                if type(h) == "table" then
                    h.sales, h.flow, h.pending, h.pendingAt = nil, nil, nil, nil
                    h.lots, h.lotsAt, h.lotOwners = nil, nil, nil
                    if type(h.days) == "table" then
                        for _, d in ipairs(h.days) do
                            if type(d) == "table" then
                                d.s, d.ls, d.cs = nil, nil, nil
                            end
                        end
                    end
                end
            end
        end
    end
    db.salesModel = D.SALES_MODEL
end

-- Local lot pairs and imported daily records can cover the same purchases. The
-- chart shows the larger count. Keep the two inputs only for days where they
-- overlap, so a website-only month costs no extra saved fields. Older mixed
-- records have no recoverable local count and must not be sent as our sales.
function D.daySales(d)
    if d.ls then
        return d.ls, d.cs
    elseif U.dayShared(d) then
        return nil, d.s
    end
    return d.s, nil
end

function D.setDaySales(d, own, shared)
    d.s = own
    if shared and (not own or shared > own) then
        d.s = shared
    end
    if own and own > 0 and U.dayShared(d) then
        d.ls, d.cs = own, shared
    else
        d.ls, d.cs = nil, nil
    end
end

function D.addDaySales(d, sold)
    local own, shared = D.daySales(d)
    D.setDaySales(d, (own or 0) + sold, shared)
end

-- Derived sales statistics. What is observed and what is inferred are kept apart:
--   observed  per item h.scan (usual price, listed units by level), h.days[].d/min/m/n, h.t, h.units,
--             h.lots/lotsAt/lotOwners (the last scan's lots), the full scans in ForeverFlipRaw, and
--             the journals, invoices and settings of every character (never touched here);
--   derived   h.sales (lot-tracked sales: Est./day, Sale chance, sale prices), h.flow (units that
--             disappeared), h.days[].s (units seen sold per day), and the pending suspects.
-- The derived tables carry the version of the formulas that built them (market.statsVersion). A
-- newer version rebuilds them from the observations at load (F.Scan.rebuildStep): the raw full
-- scans still kept are replayed through the current formulas into separate tables, and only a
-- complete replay replaces the old ones (D.commitStats). The old ones are kept beside them for
-- D.STATS_KEEP (market.statsBackup, D.rollbackStats). An item no raw scan covers keeps its tables,
-- marked legacy (M.quality says so) until new scans have measured it again; a house without raw
-- scans is only stamped with the version.
-- 1: whole lots that vanished count M.LOT_WEIGHT of a sale everywhere, a lot of an unknown seller
--    posted again at a new price is no sale, sample quality (M.quality).
-- 2: one lot at most is bought in part and all under it is bought; a new lot at another price no longer
--    hides the sale of an unknown seller's lot (M.trackSales).
D.STATS_VERSION = 2
D.STATS_KEEP = 7 * 86400
-- The last scan's lots and the suspects waiting for the next scan: taken from a rebuild only when
-- it saw a newer scan than the one they come from.
D.CARRY = { "lots", "lotsAt", "lotOwners", "pending", "pendingAt" }

function D.statsCurrent(market)
    return type(market) == "table"
        and ((tonumber(market.statsVersion) or 0) >= D.STATS_VERSION or market.statsHold == D.STATS_VERSION)
end

-- Replaces the derived tables of `market` with the rebuilt ones (D.commitStats). `shadows`: { [key] =
-- { sales, flow, daySold = { [day] = units }, lots, lotsAt, ... } } for the items the raw scans
-- covered; an item without one keeps its tables, marked legacy (h.sales.legacy: built by older
-- formulas, see M.quality), so no measurement is lost. The house gets `info` and the backup only
-- after the last item, so a failed rebuild leaves the previous backup available.
function D.startCommit(market, shadows, now, info)
    -- A copy of the keys: one added during a walk that spans frames would break it.
    local keys = {}
    for key in pairs(market.history) do
        keys[#keys + 1] = key
    end
    return {
        market = market,
        history = market.history,
        shadows = shadows,
        now = now,
        info = info,
        keys = keys,
        cursor = 1,
        built = 0,
        backup = { version = tonumber(market.statsVersion) or 0, at = now, items = {}, legacy = {}, localDays = true },
    }
end

-- Puts the rebuilt tables in place, all of them or until `done()`: every record of the house is read
-- for it, which held one frame for 2.4 seconds in the game. An item is whole after each step, and the
-- house gets its version and its backup with the last one. True then.
function D.commitStats(c, done)
    local market, shadows, now, backup = c.market, c.shadows, c.now, c.backup
    local keys = c.keys
    local count = #keys
    while c.cursor <= count do
        local key = keys[c.cursor]
        c.cursor = c.cursor + 1
        local h = c.history[key]
        -- Covered: the replay compared at least one pair of scans of the item.
        local w = shadows[key]
        if w and not w.sales then
            w = nil
        end
        if type(h) == "table" and not w then
            if type(h.sales) == "table" and not h.sales.legacy then
                h.sales.legacy = true
                backup.legacy[#backup.legacy + 1] = key
            end
        elseif type(h) == "table" then
            local old = { sales = h.sales, flow = h.flow, s = {} }
            for _, d in ipairs(type(h.days) == "table" and h.days or {}) do
                if type(d) == "table" then
                    -- Rollback would have to compare the same counts, so check before changing this item.
                    local own, shared = D.daySales(d)
                    if (own and (not U.finite(own) or not U.finite(d.d))) or (shared and not U.finite(shared)) then
                        error("invalid daily sales", 0)
                    end
                    if own then
                        old.s[#old.s + 1] = d.d
                        old.s[#old.s + 1] = own
                    end
                end
            end
            if (w.lotsAt or 0) > (h.lotsAt or 0) then
                old.carry = true
                for _, f in ipairs(D.CARRY) do
                    old[f] = h[f]
                end
            end
            backup.items[key] = old
            if old.carry then
                for _, f in ipairs(D.CARRY) do
                    h[f] = w[f]
                end
            end
            h.sales, h.flow = w.sales, w.flow
            if h.sales then
                c.built = c.built + 1
            end
            for _, d in ipairs(type(h.days) == "table" and h.days or {}) do
                if type(d) == "table" then
                    local _, shared = D.daySales(d)
                    D.setDaySales(d, w.daySold and w.daySold[d.d] or nil, shared)
                end
            end
        end
        if c.cursor <= count and done and done() then
            return false
        end
    end
    market.statsBackup = backup
    market.statsVersion = D.STATS_VERSION
    market.statsBuilt = c.info or { at = now }
    if market.statsBuilt.items == nil then
        market.statsBuilt.items = c.built
    end
    market.statsError = nil
    return true
end

-- The saved file keeps a backup as a few strings. As tables the sales of 9,000 items were 288,000
-- constants, more than the client can read back (D.SAVE_LIMIT), and D.fitSave found nothing left to drop:
-- the items themselves are in strings already (D.chunkHistories). Left as tables when a value cannot be kept.
D.BACKUP_VERSION = "1"
D.BACKUP_BYTES = 256 * 1024
function D.packBackup(b)
    if type(b) ~= "table" or type(b.items) ~= "table" then
        return false
    end
    local legacy = D.encodeValue(b.legacy or {}, true)
    local out, parts, bytes = {}, {}, 0
    local function flush()
        out[#out + 1] = D.BACKUP_VERSION .. ":{" .. table.concat(parts) .. "}"
        parts, bytes = {}, 0
    end
    for key, old in pairs(b.items) do
        local name, body = D.encodeValue(key, true), D.encodeValue(old, true)
        if not legacy or not name or not body then
            return false
        end
        if bytes > 0 and bytes + #name + #body > D.BACKUP_BYTES then
            flush()
        end
        parts[#parts + 1], parts[#parts + 2] = name, body
        bytes = bytes + #name + #body
    end
    if #parts > 0 then
        flush()
    end
    b.packed, b.packedLegacy = out, D.BACKUP_VERSION .. ":" .. legacy
    b.items, b.legacy = nil, nil
    return true
end

-- The items of a backup and the keys it marked legacy; nil when a string of it cannot be read.
function D.backupItems(b)
    if type(b) ~= "table" then
        return nil
    elseif type(b.items) == "table" then
        return b.items, b.legacy or {}
    elseif type(b.packed) ~= "table" then
        return nil
    end
    local items, legacy = {}, D.decodeTagged(b.packedLegacy, D.BACKUP_VERSION)
    for _, text in ipairs(b.packed) do
        local part = D.decodeTagged(text, D.BACKUP_VERSION)
        if type(part) ~= "table" then
            return nil
        end
        for key, old in pairs(part) do
            F.Release38.sales(old.sales)
            items[key] = old
        end
    end
    return type(legacy) == "table" and items or nil, legacy
end

-- A failed write uses the same backup as /ff stats rollback, but the next login must try again.
function D.restoreStats(history, b)
    local items, legacy = D.backupItems(b)
    for key, old in pairs(items) do
        local h = history[key]
        if type(h) == "table" then
            -- The rebuilt values are kept in the backup even when the history was packed between
            -- the rebuild and a rollback. Open the packed cold fields before replacing them so a
            -- stale __index string cannot hide the rollback below.
            D.openHistory(h)
            h.sales, h.flow = old.sales, old.flow
            local days = {}
            for i = 1, #(old.s or {}) - 1, 2 do
                days[old.s[i]] = old.s[i + 1]
            end
            for _, d in ipairs(type(h.days) == "table" and h.days or {}) do
                if type(d) == "table" then
                    local _, shared = D.daySales(d)
                    local mine = days[d.d]
                    -- Older backups saved the combined count for a mixed day.
                    if mine and not b.localDays and U.dayShared(d) then
                        shared, mine = math.max(mine, shared or 0), nil
                    end
                    D.setDaySales(d, mine, shared)
                end
            end
            if old.carry then
                for _, f in ipairs(D.CARRY) do
                    h[f] = old[f]
                end
            end
        end
    end
    for _, key in ipairs(legacy) do
        local h = history[key]
        if type(h) == "table" and type(h.sales) == "table" then
            h.sales.legacy, h.sales.newPairs = nil, nil
        end
    end
end

-- A player who rolled back keeps the earlier sales until the formulas change again.
function D.rollbackStats(market)
    local b = type(market) == "table" and market.statsBackup
    local items, legacy = D.backupItems(b)
    if not items then
        return false
    end
    D.restoreStats(market.history, { items = items, legacy = legacy, localDays = b.localDays })
    market.statsHold = market.statsVersion
    market.statsVersion = b.version
    market.statsBackup, market.statsBuilt = nil, nil
    return true
end

-- Backups older than D.STATS_KEEP go: each holds a copy of every item's sales.
function D.dropStatsBackups(db, now)
    for _, m in pairs(type(db) == "table" and type(db.markets) == "table" and db.markets or {}) do
        local b = type(m) == "table" and m.statsBackup
        if type(b) == "table" and U.finite(now) and now - (b.at or 0) > D.STATS_KEEP then
            m.statsBackup = nil
        end
    end
end

-- The client reads the saved file as one Lua 5.1 chunk, which holds at most 262143 distinct
-- constants (every different string and number, keys included). Past that the whole file fails to
-- load ("constant table overflow" in Logs\FrameXML.log), the addon starts empty and the next logout
-- writes the empty data over it: in game, 26274 items of sales history were lost that way at 260 000
-- constants. D.fitSave runs at logout: fractions in the item histories (hours, rates, factors, all
-- estimates) keep 4 significant digits, so they stop being a new constant each; if the file would
-- still hold more than D.SAVE_LIMIT, the items of the houses seen longest ago go until D.SAVE_TARGET.
-- Items the player holds or has listed stay.
D.SAVE_LIMIT = 200000
D.SAVE_TARGET = 180000

-- These walks visit every field of a large save at logout. Most numbers are already integers.
local valueType, nextField = type, next
local floor = math.floor
local function roundFraction(x)
    if not U.finite(x) then
        return x
    end
    local f = 10 ^ (3 - floor(math.log10(math.abs(x))))
    return floor(x * f + 0.5) / f
end
function D.round4(x)
    return x == floor(x) and x or roundFraction(x)
end

-- Calls add(value) for every constant the saved file of `t` would hold: string and number values,
-- and keys except the positions 1..#t of a list (written without a key).
-- Only fitSave supplies the market history tables. Round an item's estimates as we count them,
-- down to six levels below the item. Prices outside history and read-only counts stay exact.
local function constants(t, add, depth, histories, itemDepth)
    -- rawget: a packed record (h.dz) is not read back here.
    local itemDays = itemDepth == 0 and rawget(t, "days")
    if valueType(itemDays) == "table" then
        -- Pack while the item is in hand, before counting the keys its daily rows will keep.
        for _, d in ipairs(itemDays) do
            if valueType(d) == "table" and d[1] == nil then
                U.dayPack(d)
            end
        end
    end
    local childDepth
    if itemDepth and itemDepth < 6 then
        childDepth = itemDepth + 1
    elseif histories and histories[t] then
        childDepth = 0
        histories = nil
    end
    local n = #t
    for k, v in nextField, t do
        if n == 0 or valueType(k) ~= "number" or k < 1 or k > n or k ~= floor(k) then
            add(k)
        end
        local kind = valueType(v)
        if kind == "table" then
            if depth < 30 then
                constants(v, add, depth + 1, histories, childDepth)
            end
        elseif kind == "number" then
            if itemDepth and v % 1 ~= 0 then
                v = roundFraction(v)
                t[k] = v
            end
            add(v)
        elseif kind == "string" then
            add(v)
        end
    end
end

-- Number of distinct constants of the saved globals (D.fitSave).
function D.countConstants(...)
    local seen, n = {}, 0
    local function add(v)
        if not seen[v] then
            seen[v], n = true, n + 1
        end
    end
    for i = 1, select("#", ...) do
        local t = select(i, ...)
        if type(t) == "table" then
            constants(t, add, 0)
        end
    end
    return n
end

-- The packed tables of `h` (D.packHistory) read without opening the record, or `h` itself: fitSave
-- counts what the file will hold and must not bring a packed record back while it counts.
local function coldOf(h)
    D.thaw(h)
    local z = rawget(h, "z")
    if type(z) ~= "string" then
        return h
    end
    local cold = D.decodeTagged(z)
    return type(cold) == "table" and cold or {}
end

local function lastSeen(h, cold)
    local at = 0
    if type(h) == "table" then
        cold = cold or coldOf(h)
        local scan = rawget(h, "scan") or cold.scan
        at = math.max(tonumber(rawget(h, "lotsAt")) or 0, type(scan) == "table" and tonumber(scan.at) or 0)
    end
    return at
end

-- Keeps the saved file loadable. Returns the number of constants written and of items dropped.
function D.fitSave(db, raw, limit, target)
    limit, target = limit or D.SAVE_LIMIT, target or D.SAVE_TARGET
    if type(db) ~= "table" or type(db.markets) ~= "table" then
        return 0, 0
    end
    -- How long the packing and the counting took, for the logout's trace line (Core).
    local clockMs = F.Log and F.Log.ms
    local t0 = clockMs and clockMs()
    D.lastFit = {}
    -- One string per item for its daily records (D.packHistory): fewer constants, a smaller file.
    D.packHistories(db)
    D.packItemKeys(db)
    for _, m in pairs(db.markets) do
        if type(m) == "table" then
            D.packBackup(m.statsBackup)
        end
    end
    local t1 = clockMs and clockMs()
    D.lastFit.packMs = t1 and t1 - t0
    local histories = {}
    for _, m in pairs(db.markets) do
        if type(m) == "table" and type(m.history) == "table" then
            histories[m.history] = true
        end
    end
    -- How often each constant is used: an item's constants leave the file only with their last use.
    local uses, n = {}, 0
    local function add(v)
        local c = uses[v]
        if c then
            uses[v] = c + 1
        else
            n = n + 1
            uses[v] = 1
        end
    end
    constants(db, add, 0, histories)
    if type(raw) == "table" then
        constants(raw, add, 0)
    end
    D.lastFit.countMs = t1 and clockMs() - t1
    if n <= limit then
        return n, 0
    end
    local function drop(v)
        local c = uses[v] - 1
        if c <= 0 then
            uses[v], n = nil, n - 1
        else
            uses[v] = c
        end
    end
    -- The displayed prediction survives without its optional repricing
    -- inputs. Discard those before sacrificing any market history.
    for _, m in pairs(db.markets) do
        local last = type(m) == "table" and m.last
        if type(last) == "table" and type(last.saleBooks) == "table" then
            constants(last.saleBooks, drop, 0)
            drop("saleBooks")
            last.saleBooks = nil
            if n <= limit then
                return n, 0
            end
        end
    end
    -- A backup still in tables is a copy, and only /ff stats rollback needs it: the oldest goes first.
    local backups = {}
    for _, m in pairs(db.markets) do
        if type(m) == "table" and type(m.statsBackup) == "table" then
            backups[#backups + 1] = m
        end
    end
    table.sort(backups, function(a, b)
        return (tonumber(a.statsBackup.at) or 0) < (tonumber(b.statsBackup.at) or 0)
    end)
    for _, m in ipairs(backups) do
        constants(m.statsBackup, drop, 0)
        drop("statsBackup")
        m.statsBackup = nil
        D.lastFit.backups = (D.lastFit.backups or 0) + 1
        if n <= limit then
            return n, 0
        end
    end
    -- Records a D.chunkHistories that failed left unread. Each was counted as its number, and its text is
    -- still in m.hz3: the entries go first, and nothing is lost with them.
    for _, m in pairs(db.markets) do
        for key, h in pairs(type(m) == "table" and type(m.history) == "table" and m.history or {}) do
            if D.unread(h) then
                setmetatable(h, nil)
                drop(h[1])
                h[1] = nil
                if next(h) == nil then
                    drop(key)
                    m.history[key] = nil
                end
            end
        end
    end
    if n <= limit then
        return n, 0
    end
    local function dropChart(h, field)
        if type(rawget(h, field)) == "string" then
            drop(field)
            drop(h[field])
            h[field] = nil
        end
    end
    local held = {}
    for _, c in pairs(type(db.chars) == "table" and db.chars or {}) do
        if type(c) == "table" then
            for key in pairs(type(c.positions) == "table" and c.positions or {}) do
                held[key] = true
            end
            for _, l in ipairs(type(c.listings) == "table" and c.listings or {}) do
                if type(l) == "table" and l.key then
                    held[l.key] = true
                end
            end
        end
    end
    local items = {}
    for _, m in pairs(db.markets) do
        if type(m) == "table" and type(m.history) == "table" then
            local last = type(m.last) == "table" and m.last or {}
            local offers = {}
            for _, d in ipairs(type(last.deals) == "table" and last.deals or {}) do
                if type(d) == "table" and d.key then
                    offers[d.key] = true
                end
            end
            for key, h in pairs(m.history) do
                if type(h) == "table" then
                    if
                        (
                            rawget(h, "siteHours")
                            or rawget(h, "sharedDays")
                            or rawget(h, "siteSoldDays")
                            or rawget(h, "siteSoldHours")
                        ) and type(m.siteRevision) == "string"
                    then
                        -- Refill trimmed charts on the next login even if Sync still has the same pack.
                        dropChart(m, "siteRevision")
                    end
                    dropChart(h, "siteHours")
                    dropChart(h, "sharedDays")
                    dropChart(h, "siteSoldHours")
                    dropChart(h, "siteSoldDays")
                    if n <= limit then
                        return n, 0
                    end
                end
                if not held[key] then
                    local cold = type(h) == "table" and coldOf(h) or {}
                    local sales = type(h) == "table" and (rawget(h, "sales") or cold.sales)
                    local measured = type(sales) == "table" and type(sales.b) == "table" and next(sales.b) ~= nil
                    items[#items + 1] =
                        { m = m, key = key, at = lastSeen(h, cold), measured = measured, offer = offers[key] }
                end
            end
        end
    end
    table.sort(items, function(a, b)
        if a.offer ~= b.offer then
            return not a.offer
        end
        if a.at ~= b.at then
            return a.at < b.at
        end
        if a.measured ~= b.measured then
            return not a.measured
        end
        return a.key < b.key
    end)
    local dropped = 0
    for _, x in ipairs(items) do
        if n <= target then
            break
        end
        local h = x.m.history[x.key]
        drop(x.key)
        if type(h) == "table" then
            constants(h, drop, 0)
        elseif type(h) == "string" or type(h) == "number" then
            drop(h)
        end
        x.m.history[x.key] = nil
        x.m.siteRevision = nil
        x.m.siteSalesRevision = nil
        dropped = dropped + 1
    end
    return n, dropped
end

function D.market(db, scope)
    local m = db.markets[scope]
    if type(m) ~= "table" then
        -- A new house is measured by the current formulas from its first scan on.
        m = { history = {}, statsVersion = D.STATS_VERSION }
        db.markets[scope] = m
    end
    m.history = type(m.history) == "table" and m.history or {}
    return m
end

-- Runtime indexes use the same house and item identities. A replacement
-- pack can correct prices without changing the time of its scan.
function D.stampMarket(cache, scope, market)
    local history = market and market.history
    cache.scope, cache.history = scope, history
    cache.revision = history and F.Share.historyRevision[history]
    cache.locale, cache.itemRevision = F.Locale.current, U.itemRevision
    cache.siteRevision = market and market.siteRevision
    cache.salesRevision = market and market.siteSalesRevision
    cache.siteBody = market and market.siteBody
    cache.salesBody = market and market.siteSalesBody
    cache.siteAt = market and market.siteAt
    return cache
end

function D.sameMarket(cache, scope, market)
    local history = market and market.history
    return cache
        and cache.scope == scope
        and cache.history == history
        and cache.revision == (history and F.Share.historyRevision[history])
        and cache.locale == F.Locale.current
        and cache.itemRevision == U.itemRevision
        and cache.siteRevision == (market and market.siteRevision)
        and cache.salesRevision == (market and market.siteSalesRevision)
        and cache.siteBody == (market and market.siteBody)
        and cache.salesBody == (market and market.siteSalesBody)
        and cache.siteAt == (market and market.siteAt)
end

-- The keys of a house by item ID, its gear keys and those of its plain items and commodities. A tooltip
-- needs a few of them, and finding those by reading all 46,000 took 90 ms outside the game, once a minute
-- and after each new item. So they are read once a session, a slice a frame, and a key
-- added later goes in at once (Share.historyChanged). A key whose record was forgotten stays: the
-- readers ask the history for the record anyway.
local houseKeys = setmetatable({}, { __mode = "k" })
local function putKey(keys, key)
    local id = U.keyID(key)
    if not id then
        return
    end
    local known = keys.byId[id]
    -- Most items have one key. Only gear with several endings needs a list.
    if known == nil then
        keys.byId[id] = key
    elseif type(known) == "string" then
        if known == key then
            return
        end
        keys.byId[id] = { known, key }
    else
        for _, k in ipairs(known) do
            if k == key then
                return
            end
        end
        known[#known + 1] = key
    end
    local list = sub(key, 1, 1) == "g" and keys.gear or keys.plain
    list[#list + 1] = key
end

-- { byId[id] = a key or a list of keys, gear, plain }. The frames usually have read them by the time
-- somebody asks. What is left is read now, because a price must not depend on it. `done`: only a slice.
function D.keysOf(history, done)
    local keys = houseKeys[history]
    if not keys then
        keys = { byId = {}, gear = {}, plain = {}, waiting = {}, cursor = 1 }
        houseKeys[history] = keys
        -- A copy first: a key added during a walk that spans frames would break it.
        local waiting = keys.waiting
        for key in pairs(history) do
            waiting[#waiting + 1] = key
        end
    end
    local waiting = keys.waiting
    while waiting and waiting[keys.cursor] do
        putKey(keys, waiting[keys.cursor])
        keys.cursor = keys.cursor + 1
        if done and done() then
            return keys
        end
    end
    keys.waiting = nil
    return keys
end

function D.keysDue()
    local market = F.db.markets[F.Engine.scope()]
    local history = market and market.history
    local keys = history and houseKeys[history]
    return (not keys or keys.waiting) and history
end

function D.keysStep()
    D.keysOf(D.keysDue(), F.Share.budget(1, 300, 32))
end

-- `key` was added to the history. Without one the caller does not say which: all are read again.
function D.keyAdded(history, key)
    local keys = houseKeys[history]
    if keys and key then
        putKey(keys, key)
    else
        houseKeys[history] = nil
    end
end

function D.char(db, owner)
    local c = db.chars[owner]
    if type(c) ~= "table" then
        c = {}
        db.chars[owner] = c
    end
    c.positions = type(c.positions) == "table" and c.positions or {}
    c.journal = type(c.journal) == "table" and c.journal or {}
    c.listings = type(c.listings) == "table" and c.listings or {}
    c.ownedSnapshots = type(c.ownedSnapshots) == "table" and c.ownedSnapshots or {}
    c.stats = type(c.stats) == "table" and c.stats or {}
    return c
end

-- The scope or owner `key` ("<realm>-<side or character>") with a realm of `from` (hardcore mark
-- or not) renamed to `to`; nil when it has none of them.
function D.renamed(key, from, to)
    if type(key) ~= "string" then
        return nil
    end
    for _, old in ipairs(from) do
        for _, mark in ipairs({ "", " (HC)" }) do
            local head = old .. mark .. "-"
            if key:sub(1, #head) == head then
                return to .. mark .. "-" .. key:sub(#head + 1)
            end
        end
    end
end

-- Merge from the newest end so a pair of full rings never needs a double-sized scratch list.
local function mergePurchases(a, b)
    local i, j = a.count, b.count
    local out = { first = 1, count = math.min(i + j, D.PURCHASE_MAX) }
    for k = out.count, 1, -1 do
        local x = i > 0 and D.purchaseAt(a, i)
        local y = j > 0 and D.purchaseAt(b, j)
        if x and (not y or x.at >= y.at) then
            out[k], i = x, i - 1
        else
            out[k], j = y, j - 1
        end
    end
    return out
end

-- Adds to `have` what only `old` knows, two levels down (an item's history, a day, a position);
-- the journal, invoices and listings are lists in time and are joined in their own order.
local LISTS = { journal = true, earlierToday = true, listings = true, invoices = true }
local function fill(have, old)
    for k, v in pairs(old) do
        local mine = have[k]
        if mine == nil then
            have[k] = v
        elseif type(mine) == "table" and type(v) == "table" then
            if k == "purchaseLedger" then
                have[k] = mergePurchases(mine, v)
            elseif LISTS[k] then
                for _, entry in ipairs(v) do
                    mine[#mine + 1] = entry
                end
                local newestFirst = k == "invoices"
                table.sort(mine, function(a, b)
                    local x, y = a.at or 0, b.at or 0
                    if newestFirst then
                        return x > y
                    end
                    return x < y
                end)
            else
                for kk, vv in pairs(v) do
                    if mine[kk] == nil then
                        mine[kk] = vv
                    end
                end
            end
        end
    end
    return have
end

-- Whether the owner keys `a` and `b` are known to be two different characters.
local function otherPlayer(db, a, b)
    local ids = type(db.characterIdentity) == "table" and db.characterIdentity or {}
    local x, y = ids[a], ids[b]
    x, y = type(x) == "table" and x.guid, type(y) == "table" and y.guid
    return x and y and x ~= y or false
end

-- Moves the entries of `t` to the keys `rename` gives them (nil: the entry stays). Where the new key is
-- taken, join(there, moved) returns the table that stays. Returns whether any moved.
local function rekey(t, rename, join)
    local keys = {}
    for key in pairs(type(t) == "table" and t or {}) do
        if rename(key) then
            keys[#keys + 1] = key
        end
    end
    for _, key in ipairs(keys) do
        local new, value = rename(key), t[key]
        t[key] = nil
        if t[new] == nil then
            t[new] = value
        elseif type(t[new]) == "table" and type(value) == "table" then
            t[new] = join(t[new], value)
        end
    end
    return #keys > 0
end

local combine -- below

-- Two records of one house: the one scanned last takes from the other what it lacks. An item both
-- know keeps the price days of both.
local function joinMarkets(have, old)
    if (tonumber(old.scannedAt) or 0) > (tonumber(have.scannedAt) or 0) then
        have, old = old, have
    end
    for k, v in pairs(old) do
        if have[k] == nil then
            have[k] = v
        elseif k == "hz" or k == "hz2" or k == "hz3" then
            -- Two houses' saved strings, by number in each.
            for _, text in ipairs(v) do
                have[k][#have[k] + 1] = text
            end
        elseif k == "history" then
            for key, h in pairs(v) do
                if have.history[key] == nil then
                    have.history[key] = h
                else
                    combine(have.history[key], h)
                    D.packHistory(have.history[key])
                end
            end
        end
    end
    D.moveChunks(old, have)
    return have
end

local function newest(a, b)
    return (tonumber(b.at) or 0) > (tonumber(a.at) or 0) and b or a
end

-- What is saved per house goes to the name `rename(scope)` gives it. Returns whether there was any.
local function renameHouses(db, rename)
    local moved = rekey(db.markets, rename, joinMarkets)
    for _, name in ipairs({ "cuts", "rivals", "bidCandidates", "ignoredSellers", "sharedHeld" }) do
        moved = rekey(db[name], rename, fill) or moved
    end
    return moved
end

-- The same for the records that name their house inside: listings, trades, the pending scan, the
-- offers of a house's last scan and the list of scans already merged.
local function renameInside(db, rename)
    local function walk(t)
        for k, v in pairs(t) do
            if k == "scope" or k == "homeScope" then
                t[k] = rename(v) or v
            elseif type(v) == "table" then
                if k == "ownedSnapshots" then
                    rekey(v, rename, newest)
                end
                walk(v)
            end
        end
    end
    walk({ db.chars, db.scanPending })
    for _, m in pairs(db.markets) do
        walk({ m.last })
    end
    rekey(db.sharedSeen, function(id)
        local scope, at = tostring(id):match("^(.*)(@[^@]*)$")
        local new = scope and rename(scope)
        return new and new .. at
    end)
end

-- Moves everything saved under the realm names `from` (newest first) to `to`. Returns whether
-- there was anything. A character known to be somebody else than the one under the new name stays.
function D.rehome(db, from, to)
    local moved = false
    for _, old in ipairs(from) do
        local function rename(key)
            return D.renamed(key, { old }, to)
        end
        local owners = {}
        for _, name in ipairs({ "chars", "gold" }) do
            for key in pairs(db[name] or {}) do
                owners[key] = rename(key)
            end
        end
        for key, new in pairs(owners) do
            moved = not otherPlayer(db, key, new) and D.mergeOwner(db, key, new) or moved
        end
        moved = renameHouses(db, rename) or moved
    end
    if moved then
        renameInside(db, function(scope)
            return D.renamed(scope, from, to)
        end)
    end
    return moved
end

-- The house of both factions for a scope saved per side; nil for any other text.
function D.serverScope(scope)
    local realm, side = tostring(scope):match("^(.*)%-([^%-]+)$")
    if side == "Alliance" or side == "Horde" or side == "Neutral" or side == "?" then
        return realm .. "-Server"
    end
end

-- On Retail one house serves both factions. Returns whether anything was saved per side.
function D.joinSides(db)
    local moved = renameHouses(db, D.serverScope)
    for _, c in pairs(db.chars) do
        moved = moved or D.serverScope(c.homeScope) ~= nil
    end
    if moved then
        renameInside(db, D.serverScope)
    end
    return moved
end

-- Gear keys by ending number (U.key)
-- Two records of one item that met under the new key: price days are joined by day, a position's
-- quantity and cost are added, lists are appended, and anything else only one of them has is kept.
function combine(have, old)
    D.openHistory(have)
    D.openHistory(old)
    if D.unread(have) or D.unread(old) then
        -- One of them cannot be read: its text stays in the save as it is.
        return
    end

    if type(have.qty) == "number" and type(old.qty) == "number" and type(have.cost) == "number" then
        have.qty, have.cost = have.qty + old.qty, have.cost + (tonumber(old.cost) or 0)
    end
    if have.spent and old.spent then
        -- Item statistics (D.itemStats).
        for _, k in ipairs({ "bought", "spent", "sold", "earned", "profit", "days", "lost", "january" }) do
            if type(have[k]) == "number" or type(old[k]) == "number" then
                have[k] = (tonumber(have[k]) or 0) + (tonumber(old[k]) or 0)
            end
        end
    end
    if type(have.days) == "table" and type(old.days) == "table" then
        local seen = {}
        for _, d in ipairs(have.days) do
            seen[d.d] = true
        end
        for _, d in ipairs(old.days) do
            if not seen[d.d] then
                have.days[#have.days + 1] = d
            end
        end
        table.sort(have.days, function(a, b)
            return (a.d or 0) < (b.d or 0)
        end)
    elseif #have > 0 and #old > 0 then
        for _, entry in ipairs(old) do
            have[#have + 1] = entry
        end
    end
    for k, v in pairs(old) do
        if have[k] == nil then
            have[k] = v
        end
    end
end

local function move(t, renames, found)
    for _, key in ipairs(found) do
        local new, value = renames[key], t[key]
        t[key] = nil
        if t[new] == nil then
            t[new] = value
        elseif type(t[new]) == "table" and type(value) == "table" then
            combine(t[new], value)
        end
    end
end

-- Joins everything a character saved under the owner key `from` into `to`: its records (journal,
-- invoices and listings in time order, item totals and stock added up, daily totals and the rest
-- kept where only one has them) and its gold by day. Up to 3.4 a character was saved under realm
-- and first name; WoW Forever also gives a surname, and the record kept under the full name was
-- empty when a beta had made it before the old one moved over. Returns whether there was anything.
local OWNER_ADDED = { stats = true, positions = true }
function D.mergeOwner(db, from, to)
    if from == to then
        return false
    end
    local moved = false
    for _, name in ipairs({ "chars", "gold" }) do
        local t = db[name]
        local old = type(t) == "table" and t[from]
        if type(old) == "table" then
            moved = true
            t[from] = nil
            local have = t[to]
            if type(have) ~= "table" then
                t[to] = old
            else
                local added = {}
                if name == "chars" then
                    D.joinLots(have, old)
                    for field in pairs(OWNER_ADDED) do
                        added[field], old[field] = old[field], nil
                    end
                end
                fill(have, old)
                for field, records in pairs(added) do
                    if type(records) == "table" then
                        have[field] = type(have[field]) == "table" and have[field] or {}
                        local mine = have[field]
                        for key, record in pairs(records) do
                            if type(mine[key]) == "table" and type(record) == "table" then
                                combine(mine[key], record)
                            elseif mine[key] == nil then
                                mine[key] = record
                            end
                        end
                    end
                end
            end
        end
    end
    return moved
end

-- Every table key and string value that is one of the old item keys gets the new one.
local function rekey(t, renames)
    local found = {}
    for k, v in pairs(t) do
        if type(v) == "table" then
            rekey(v, renames)
        elseif renames[v] then
            t[k] = renames[v]
        end
        if renames[k] then
            found[#found + 1] = k
        end
    end
    move(t, renames, found)
end

-- Saved tables that hold no item keys of this kind.
local NO_KEYS = {
    markets = true,
    itemKeys = true,
    itemKeysZ = true,
    gearEndings = true,
    gearPending = true,
    probe = true,
    errors = true,
    log = true,
}

-- Moves everything saved under the old keys of `renames` (old -> new) to the new ones.
local function renameKeys(db, renames)
    for name, t in pairs(db) do
        if type(t) == "table" and not NO_KEYS[name] then
            rekey(t, renames)
        end
    end
    for _, market in pairs(type(db.markets) == "table" and db.markets or {}) do
        for field, t in pairs(type(market) == "table" and market or {}) do
            if type(t) == "table" then
                if field == "history" then
                    local found = {}
                    for key in pairs(t) do
                        if renames[key] then
                            found[#found + 1] = key
                        end
                    end
                    move(t, renames, found)
                else
                    rekey(t, renames)
                end
            end
        end
    end
end

-- Takes the ending numbers learned since the last login into use (those U.learnEnding could not, because
-- the session had written them by name) and moves everything saved under
-- those names to the numbered keys. Only at login: during a session purchases, posts and lists
-- hold the keys they were made with. Returns how many keys moved.
local function adoptPending(db)
    db.gearEndings = type(db.gearEndings) == "table" and db.gearEndings or {}
    local pending = type(db.gearPending) == "table" and db.gearPending or {}
    if not db.gearSeeded then
        -- The endings read from lots' links before this table existed (AH.versionRows).
        db.gearSeeded = true
        for id, e in pairs(type(db.itemKeys) == "table" and db.itemKeys or {}) do
            for _, v in ipairs(type(e) == "table" and type(e.list) == "table" and e.list or {}) do
                if v.e and (v.s or 0) ~= 0 then
                    pending[id] = pending[id] or {}
                    pending[id][v.s] = v.e
                end
            end
        end
    end
    db.gearPending = nil
    local renames, count = {}, 0
    for id, numbers in pairs(pending) do
        local active = db.gearEndings[id] or {}
        local taken = {}
        for _, name in pairs(active) do
            taken[name] = true
        end
        for number, name in pairs(numbers) do
            -- One put in use when it was learned may still have older data under its name.
            if active[number] == name or not taken[name] then
                taken[name] = true
                active[number] = name
                db.gearEndings[id] = active
                renames["g:" .. id .. ":" .. name] = "g:" .. id .. ":#" .. number
                count = count + 1
            end
        end
    end
    U.endingsChanged()
    if count == 0 then
        return 0
    end
    -- A shared scan may have saved the same ending with Unicode capitals lowered.
    for id, numbers in pairs(pending) do
        for number, name in pairs(numbers) do
            local folded = U.fold(name)
            if folded ~= name and U.endingNumber(id, folded) == number then
                renames["g:" .. id .. ":" .. folded] = "g:" .. id .. ":#" .. number
            end
        end
    end
    renameKeys(db, renames)
    return count
end

-- Retail writes the icon of a crafting quality into the names of its links, and up to 3.9 the icon went into the keys
-- of crafted gear ("g:245751:medallion |a:professions-chaticon-quality-tier5:17:15::1|a"). Once, at login: what was
-- saved under them moves to the key without the icon.
local function dropIcons(db)
    if db.plainKeys then
        return
    end
    db.plainKeys = true
    renameKeys(
        db,
        setmetatable({}, {
            __index = function(_, key)
                if type(key) == "string" and key:find("|a", 1, true) and key:find("^g:%d+:") then
                    return U.currentKey((key:gsub("%s*|a.-|a", "")))
                end
            end,
        })
    )
end

-- Up to 3.9 the Buy page of Retail wrote the name behind the item level ("g:1:@610:oilskin vest"), which made another
-- key of the piece in each client language. Once, at login: what was saved under them moves to the key without the name.
local function dropLevelNames(db)
    if db.levelKeys then
        return
    end
    db.levelKeys = true
    renameKeys(
        db,
        setmetatable({}, {
            __index = function(_, key)
                if type(key) == "string" and key:find("^g:%d+:@%d+:") then
                    return U.currentKey(key)
                end
            end,
        })
    )
end

-- Up to 3.9 every item level of a Retail piece was saved under one key, and every caged pet under another. The bags
-- and the player's own auctions show which one a character holds: `seen()` lists their keys, and the stock, listings
-- and journal of the shared key go to the first level found. Its price history stays, as it is of all levels.
-- Returns whether anything moved.
function D.adoptLevels(db, char, seen)
    local held = {}
    local function note(key)
        if type(key) == "string" and (key == "i:82800" or U.wholeGear(key)) then
            held[key] = true
        end
    end
    for _, field in ipairs({ "positions", "reposts" }) do
        for key in pairs(type(char[field]) == "table" and char[field] or {}) do
            note(key)
        end
    end
    for _, field in ipairs({ "listings", "cancels" }) do
        for _, l in pairs(type(char[field]) == "table" and char[field] or {}) do
            note(type(l) == "table" and l.key)
        end
    end
    if not next(held) then
        return false
    end
    local renames = {}
    for _, key in ipairs(seen()) do
        local old = U.covering(held, key)
        if old ~= key and not renames[old] then
            renames[old] = key
        end
    end
    if not next(renames) then
        return false
    end
    for _, t in ipairs({ char, db.lastPosted or {}, db.toVendor or {} }) do
        rekey(t, renames)
    end
    return true
end

-- What the last session learned is used first, also when the client's language has changed since: its
-- names are in the language of the saved keys. Dropped unused, they left the prices of an English scan
-- under English names, which match no lot in a Russian client.
function D.adoptEndings(db)
    dropIcons(db)
    dropLevelNames(db)
    local count = adoptPending(db)
    local locale = GetLocale and GetLocale() or "enUS"
    if db.gearLocale ~= locale then
        -- Names of another client language name nothing here: learned again from this one's links.
        -- The numbered keys keep their data.
        if db.gearLocale then
            db.gearEndings = {}
            U.endingsChanged()
        end
        db.gearLocale = locale
    end
    return count
end

-- Journal entries: { at, kind = "buy" | "sell" | "vendor" | "expired" | "cancel" | "return", key, name,
-- qty, amount, profit }: for the last three, amount is the deposit (and cancel fee) lost, and
-- profit (negative) the part of it that left the item's profit at once (no stock was held).
-- Journal kinds of a post that came back: its deposit (amount) was lost.
local FAILED_KINDS = { expired = true, ["return"] = true, cancel = true }
-- Daily totals of the journal by the player's own days (Util.localDay), kept D.DAILY_DAYS days: the journal
-- keeps only its last 500 entries, and a busy week of Analytics read from it alone came out short.
D.DAILY_DAYS = 60
local function dayOf(char, at)
    local day = U.localDay(at)
    local d = char.daily[day]
    if not d then
        d = { spent = 0, buys = 0, earned = 0, profit = 0, cost = 0, sales = 0, wins = 0, vendor = 0, auction = 0 }
        char.daily[day] = d
    end
    return d
end

-- One journal entry booked into a record of totals: a day of D.daily, or the Today view and its
-- hours in Analytics. `sign` -1 takes it out again.
function D.addEntry(d, e, sign)
    sign = sign or 1
    if e.kind == "buy" then
        d.spent, d.buys = d.spent + sign * (e.amount or 0), d.buys + sign
    elseif e.kind == "sell" or e.kind == "vendor" then
        local profit = sign * (e.profit or 0)
        local amount = sign * (e.amount or 0)
        d.earned, d.profit, d.sales = d.earned + amount, d.profit + profit, d.sales + sign
        d.cost = d.cost + (amount - profit)
        d.wins = d.wins + ((e.profit or 0) > 0 and sign or 0)
        if e.kind == "vendor" then
            d.vendor = d.vendor + profit
        else
            d.auction = d.auction + profit
        end
    elseif FAILED_KINDS[e.kind] and U.finite(e.profit) then
        -- A deposit or fee lost while none of the item was held (D.addCost); one lost on stock joins
        -- its cost and reaches the profit with the sale.
        d.profit = d.profit + sign * e.profit
    end
end

local function addDay(char, e)
    D.addEntry(dayOf(char, e.at), e)
end

-- Migration 21: the entries of the journal move from the total of their UTC day to that of the player's own
-- day. A total also holds entries the journal has dropped, which stay where they were counted.
local DAY_FIELDS = { "spent", "buys", "earned", "profit", "cost", "sales", "wins", "vendor", "auction" }
function D.localDays(char)
    for _, d in pairs(char.daily) do
        for _, field in ipairs(type(d) == "table" and DAY_FIELDS or {}) do
            d[field] = U.finite(d[field]) and d[field] or 0 -- the first versions kept fewer figures
        end
    end
    for _, e in ipairs(type(char.journal) == "table" and char.journal or {}) do
        local at = type(e) == "table" and U.finite(e.at) and e.at or 0
        local utc = math.floor(at / 86400)
        local d = char.daily[utc]
        local held = type(d) == "table"
            and (
                e.kind == "buy" and d.buys >= 1 and d.spent >= (e.amount or 0)
                or (e.kind == "sell" or e.kind == "vendor") and d.sales >= 1 and d.earned >= (e.amount or 0)
                or FAILED_KINDS[e.kind] and U.finite(e.profit)
            )
        if held and U.localDay(at) ~= utc then
            D.addEntry(d, e, -1)
            addDay(char, e)
            if d.buys == 0 and d.sales == 0 and d.spent == 0 and d.earned == 0 and d.profit == 0 then
                char.daily[utc] = nil
            end
        end
    end
end

-- The character's daily totals, built once from the journal when they do not exist yet.
function D.daily(char)
    if type(char.daily) ~= "table" then
        char.daily = {}
        for _, e in ipairs(char.journal or {}) do
            addDay(char, e)
        end
    end
    return char.daily
end

-- A report can read an unvisited profile without creating saved fields on it.
function D.readDaily(char)
    if type(char.daily) == "table" then
        return char.daily
    end
    return D.daily({ journal = char.journal })
end

-- What a sale leaves behind when the full journal drops it, for the 30 days Analytics shows: its hour, units,
-- money, profit and item. The day's total has the profit but names no item. A day is one line of text, because
-- a table for each sale takes several times the memory. A lost deposit that had a profit of its own
-- (D.addCost) is kept the same way.
D.PAST_DAYS = 30
local MERCHANT, LOST = "m", "x" -- in place of the hour, which only auctions are shown by
local function keepSale(char, e, oldest)
    local sale = e.kind == "sell" or e.kind == "vendor"
    if type(e.key) ~= "string" or not U.finite(e.at) or not (sale or FAILED_KINDS[e.kind] and U.finite(e.profit)) then
        return
    end
    local day = U.localDay(e.at)
    if day < oldest then
        return
    end
    if type(char.pastSales) ~= "table" then
        char.pastSales = {}
    end
    local when = e.kind == "sell" and date("%H", e.at) or sale and MERCHANT or LOST
    local units, earned = sale and (e.qty or 1) or 0, sale and e.amount or 0
    local text = char.pastSales[day]
    char.pastSales[day] = (type(text) == "string" and text or "")
        .. string.format("%s %.0f %.0f %.0f %s;", when, units, earned, e.profit or 0, e.key)
end

-- Calls visit(e) for the sales of `day` that left the journal. `e` reads like a journal entry, with its hour for
-- auctions, and is used again for the next one.
function D.eachPastSale(char, day, visit)
    local text = type(char.pastSales) == "table" and char.pastSales[day]
    local e = {}
    for when, units, earned, profit, key in
        (type(text) == "string" and text or ""):gmatch("(%w+) (%d+) (%-?%d+) (%-?%d+) ([^;]+);")
    do
        local s = type(char.stats) == "table" and char.stats[key]
        e.kind = when == MERCHANT and "vendor" or when == LOST and "expired" or "sell"
        e.key, e.name, e.hour = key, type(s) == "table" and s.name or nil, tonumber(when)
        e.qty, e.amount, e.profit = tonumber(units), tonumber(earned), tonumber(profit)
        visit(e)
    end
end

-- A buy or a post also records the market it was made against: the usual price (mkt) and the
-- cheapest lot (low) of the last scan of that house. The site compares your choices with them.
function D.marketContext(entry)
    if
        (entry.kind ~= "buy" and entry.kind ~= "post")
        or type(entry.key) ~= "string"
        or type(entry.scope) ~= "string"
    then
        return
    end
    local m = F.db and type(F.db.markets) == "table" and F.db.markets[entry.scope]
    local h = type(m) == "table" and type(m.history) == "table" and m.history[entry.key]
    if type(h) ~= "table" then
        return
    end
    if entry.mkt == nil and F.Market and F.Market.usual then
        local usual = F.Market.usual(h)
        entry.mkt = U.finite(usual) and usual > 0 and math.floor(usual + 0.5) or nil
    end
    local low = type(h.scan) == "table" and h.scan.low
    if entry.low == nil and U.finite(low) and low > 0 then
        entry.low = math.floor(low + 0.5)
    end
end

local function saveOverflow(char, e, cutoff, today, oldest)
    F.Season.dropped(char, e)
    keepToday(char, e, today)
    keepSale(char, e, oldest)
    if not validPurchase(e, cutoff) or e.kind ~= "buy" then
        return
    end
    local ledger = char.purchaseLedger
    if not ledger then
        ledger = { first = 1, count = 0 }
        char.purchaseLedger = ledger
    end
    if ledger.count == D.PURCHASE_MAX then
        if e.at < ledger[ledger.first].at then
            return
        end
        dropPurchase(ledger)
    end
    -- Usually an append. A merged character's journal can predate the other one's overflow.
    local i = ledger.count + 1
    while i > 1 and D.purchaseAt(ledger, i - 1).at > e.at do
        ledger[purchaseSlot(ledger, i)] = D.purchaseAt(ledger, i - 1)
        i = i - 1
    end
    ledger[purchaseSlot(ledger, i)] = { at = e.at, key = e.key, qty = e.qty, scope = e.scope }
    ledger.count = ledger.count + 1
end

-- `late`: a sale found long after it was made (Trade.repairCrafts). It goes to its place in time, so
-- the newest entries stay at the end and a full journal drops it rather than a newer one. A site plan
-- of today does not count it.
function D.log(char, entry, late)
    -- A purchase names the auction house it was made at: a full scan of one house counts only the
    -- player's purchases there as its own (F.Scan.ownBought).
    -- Posts and cancels happen at the current house too. Only use a sale's original house
    -- when the caller can identify it. Mail may arrive at a different house.
    local here = entry.kind == "buy" or entry.kind == "post" or entry.kind == "cancel"
    if here and entry.scope == nil and F.Engine and F.Engine.scope then
        entry.scope = F.Engine.scope()
    end
    -- An item of a site plan: the site counts this entry toward the plan (Sync sends the journal).
    if entry.plan == false or type(entry.plan) == "table" then
        entry.plan = nil
    elseif entry.plan == nil and entry.key and F.Plans and not late then
        local plan = F.Plans.find(entry.key, entry.scope)
        entry.plan = plan and plan.id or nil
    end
    if entry.plan and entry.kind == "buy" and F.Plans then
        F.Plans.changed()
    end
    D.marketContext(entry)
    -- The stack a sale to a merchant went in is only needed for buying it back (F.Merchant.onBuyback).
    local sold = entry.sold
    entry.sold = nil
    D.logLotEvent(char, entry)
    if entry.held then
        entry.held.sold = sold
    end
    D.daily(char)
    local place = #char.journal + 1
    while late and place > 1 and (char.journal[place - 1].at or 0) > entry.at do
        place = place - 1
    end
    table.insert(char.journal, place, entry)
    addDay(char, entry)
    local cutoff = (entry.at or 0) - D.PURCHASE_KEEP
    trimPurchases(char, cutoff)
    local excess = #char.journal - 500
    local today = excess > 0 and F.Analytics.dayStart() or 0
    local day = U.localDay(entry.at)
    local shown = day - D.PAST_DAYS + 1
    if excess > 0 then
        dropOldToday(char, today)
    end
    if excess == 1 then
        saveOverflow(char, table.remove(char.journal, 1), cutoff, today, shown)
    elseif excess > 1 then
        -- An owner merge can join two whole journals. Move the retained rows just once.
        local journal = char.journal
        for i = 1, excess do
            saveOverflow(char, journal[i], cutoff, today, shown)
        end
        for i = 1, 500 do
            journal[i] = journal[excess + i]
        end
        for i = 501, 500 + excess do
            journal[i] = nil
        end
    end
    for kept in pairs(char.daily) do
        if kept < day - D.DAILY_DAYS then
            char.daily[kept] = nil
        end
    end
    for kept in pairs(type(char.pastSales) == "table" and char.pastSales or {}) do
        if type(kept) ~= "number" or kept < shown then
            char.pastSales[kept] = nil
        end
    end
end

-- Per item totals for the statistics page.
function D.itemStats(char, key, name)
    local s = char.stats[key]
    if not s then
        s = { name = name, bought = 0, spent = 0, sold = 0, earned = 0, profit = 0, days = 0 }
        char.stats[key] = s
    end
    s.name = name or s.name
    return s
end

-- Purchase lots: every purchase with what became of it, first in, first out. char.lots = {
-- { id, key, name, at, qty, cost, mode, left, sold, received, lost, soldAt, link } }: cost = what the
-- purchase cost, received = the money its sold units brought after the cut, lost = deposits of
-- posts that expired or were cancelled and the game's cancel fees, booked on the lot whose units
-- were on sale. Past D.LOTS lots the oldest closed ones are dropped; an open lot is the stock
-- sales take from first, so it is never dropped.
D.LOTS = 300
local function trimLots(lots)
    local i = 1
    while #lots > D.LOTS and i <= #lots do
        if (lots[i].left or 0) <= 0 then
            table.remove(lots, i)
        else
            i = i + 1
        end
    end
end
-- Durable movements belong to a purchase, not to the rolling 500-entry activity journal.
-- Keep the purchase origin when trimming movements; mark any missing history explicitly.
D.LOT_EVENTS = 300
local pendingEvents = setmetatable({}, { __mode = "k" })
local MADE = { craft = true, disenchant = true, essence = true }
local TAKES = { sell = true, vendor = true, craft = true, disenchant = true, essence = true }
local function appendEvent(lot, event)
    lot.events = lot.events or {}
    local last = lot.events[#lot.events]
    if
        last
        and (event.chain or MADE[event.source])
        and last.kind == event.kind
        and last.chain == event.chain
        and last.source == event.source
    then
        -- A run of one craft (D.convert) is one movement of its lots.
        if last.average or event.average then
            last.average = (last.average or last.amount) + (event.average or event.amount)
        end
        last.qty, last.amount = last.qty + event.qty, last.amount + event.amount
        last.lost = (last.lost or event.lost) and (last.lost or 0) + (event.lost or 0) or nil
        return last
    end
    lot.events[#lot.events + 1] = event
    while #lot.events > D.LOT_EVENTS do
        table.remove(lot.events, lot.events[1].kind == "buy" and 2 or 1)
        lot.historyIncomplete = true
    end
    return event
end

-- `average`: what a craft took from or brought to the stock's cost, where that is not the lot's own `amount`.
local function movement(lot, e, qty, amount)
    return appendEvent(lot, {
        at = e.at,
        kind = e.kind,
        qty = qty,
        amount = amount,
        mode = e.mode,
        bid = e.bid,
        source = e.source,
        scope = e.scope,
        estimated = e.estimated,
        deposit = e.deposit,
        accounted = e.accounted,
        chain = e.chain,
        average = e.average ~= amount and e.average or nil,
        mixed = e.mixed,
        lost = e.lost,
    })
end

local function remember(char, kind, key, refs, at)
    local p = pendingEvents[char] or {}
    pendingEvents[char] = p
    p[kind] = { key = key, refs = refs, at = at }
    return p[kind]
end

-- Accounting records exact FIFO allocations first; the journal supplies the observed exit kind.
-- Calling this never books revenue, stock or costs a second time.
function D.logLotEvent(char, e)
    if not e.key then
        return
    end
    local category = e.kind == "buy" and "buy"
        or (e.kind == "sell" or e.kind == "vendor") and "sale"
        or (e.kind == "cancel" or e.kind == "expired" or e.kind == "return") and "loss"
    local pending = pendingEvents[char]
    local p = category and pending and pending[category]
    if p and p.key == e.key and (not p.at or not e.at or math.abs(p.at - e.at) <= 2) then
        e.lots = {}
        for _, ref in ipairs(p.refs) do
            local event = ref.event
            event.kind, event.estimated, event.accounted = e.kind, e.estimated, e.accounted
            event.source = e.source or event.source
            event.scope = e.scope or event.scope
            e.lots[#e.lots + 1] = { id = ref.lot.id, qty = event.qty, amount = event.amount }
        end
        e.held = e.kind == "vendor" and p.held or nil
        if (p.written or 0) > 0 then
            -- D.addCost found no stock: the loss left the item's profit, so the day counts it.
            e.profit = -p.written
        end
        pending[category] = nil
        return
    end
    -- Non-financial movements (listing, returned items) use the same FIFO ownership convention.
    if e.kind ~= "post" and e.kind ~= "cancel" and e.kind ~= "expired" and e.kind ~= "return" then
        return
    end
    local left, allocated = e.lossQty or e.qty or 0, 0
    local total = left
    e.lots = {}
    for _, lot in ipairs(D.lots(char)) do
        if lot.key == e.key and left > 0 then
            local n = math.min(left, lot.left or 0)
            if n > 0 then
                left = left - n
                local amount = left == 0 and (e.amount or 0) - allocated
                    or math.floor((e.amount or 0) * n / math.max(total, 1))
                allocated = allocated + amount
                local event = movement(lot, e, n, amount)
                if e.deposit then
                    event.deposit = math.floor(e.deposit * n / math.max(total, 1))
                end
                e.lots[#e.lots + 1] = { id = lot.id, qty = n, amount = amount }
            end
        end
    end
end
-- Purchases of one item within D.LOT_MERGE seconds of the item's last lot join that lot: one
-- position bought in several clicks (or bought back from the player's own posts) is one row.
D.LOT_MERGE = 15 * 60
local function joinLot(into, lot)
    into.qty, into.cost = (into.qty or 0) + (lot.qty or 0), (into.cost or 0) + (lot.cost or 0)
    into.left, into.sold = (into.left or 0) + (lot.left or 0), (into.sold or 0) + (lot.sold or 0)
    into.received, into.lost = (into.received or 0) + (lot.received or 0), (into.lost or 0) + (lot.lost or 0)
    into.soldAt = math.max(into.soldAt or 0, lot.soldAt or 0) > 0 and math.max(into.soldAt or 0, lot.soldAt or 0) or nil
    if lot.converted then
        into.converted = (into.converted or 0) + lot.converted
        into.convertedCost = (into.convertedCost or 0) + (lot.convertedCost or 0)
    end
    into.mode = into.mode or lot.mode
    for _, e in ipairs(lot.events or {}) do
        appendEvent(into, e)
    end
    into.historyIncomplete = into.historyIncomplete or lot.historyIncomplete
end

local function lotKind(mode, bid)
    return bid and "bid" or mode == "vendor" and "vendor" or "flip"
end

-- Only purchases of the same kind join the item's last lot. The products of a craft or a
-- disenchant (`chain`) are a lot of their own, which only the same chain adds to.
local function lotToJoin(lots, key, at, mode, bid, chain, strategy)
    for i = #lots, 1, -1 do
        local lot = lots[i]
        if chain then
            if lot.chain == chain and lot.key == key then
                return lot
            end
        elseif lot.key == key then
            return at
                    and not lot.chain
                    and lot.at
                    and at - lot.at <= D.LOT_MERGE
                    and at >= lot.at
                    and lotKind(lot.mode, lot.bid) == lotKind(mode, bid)
                    and lot.strategy == strategy
                    and lot
                or nil
        end
    end
end

-- Lots booked before purchases were joined: each item's lots bought close together become one.
local function joinSaved(char)
    local out = {}
    for _, lot in ipairs(char.lots) do
        local into = lotToJoin(out, lot.key, lot.at, lot.mode, lot.bid, lot.chain, lot.strategy)
        if into then
            joinLot(into, lot)
        else
            out[#out + 1] = lot
        end
    end
    char.lots, char.lotsJoined = out, 1
end

local function itemSet(items)
    local keys, seen = {}, {}
    for _, item in ipairs(items) do
        if not seen[item.key] then
            seen[item.key] = true
            keys[#keys + 1] = item.key
        end
    end
    table.sort(keys)
    return table.concat(keys, " ")
end

-- The chain a craft adds to: the same items made of the same items, begun up to D.LOT_MERGE seconds
-- before. Sixty bolts made in a row are one chain, one row and one journal entry, as a purchase made
-- in several clicks is. One craft each, they pushed the trades out of the journal.
D.CHAINS = 200
local function chainToJoin(chains, last, craft)
    if not craft.at or not craft.inputs or not craft.outputs then
        return nil
    end
    for id = last, math.max(1, last - D.CHAINS), -1 do
        local chain = chains[id]
        if
            chain
            and chain.op == craft.op
            and chain.at
            and craft.at >= chain.at
            and craft.at - chain.at <= D.LOT_MERGE
            and itemSet(chain.inputs) == itemSet(craft.inputs)
            and itemSet(chain.outputs) == itemSet(craft.outputs)
        then
            return chain
        end
    end
end

-- Adds the units and costs of `items` to the list a chain keeps, with the lots they came from.
local function addItems(list, items)
    for _, item in ipairs(items) do
        local into
        for _, have in ipairs(list) do
            into = have.key == item.key and have or into
        end
        if not into then
            into = { key = item.key, name = item.name, qty = 0, cost = 0, lots = item.lots and {} }
            list[#list + 1] = into
        end
        into.qty, into.cost = into.qty + item.qty, into.cost + item.cost
        for _, ref in ipairs(item.lots or {}) do
            local known
            for _, have in ipairs(into.lots) do
                known = have.id == ref.id and have or known
            end
            if known then
                known.qty, known.amount = known.qty + ref.qty, known.amount + ref.amount
            else
                into.lots[#into.lots + 1] = ref
            end
        end
    end
end

-- Up to 0x38 every single craft was a chain, a lot and a row of its own. Those D.convert would book
-- as one now become one, once. The journal keeps its entries.
local function joinChains(char)
    char.chainsJoined = 1
    local chains, ids, into = type(char.chains) == "table" and char.chains or {}, {}, {}
    for id in pairs(chains) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local chain = chains[id]
        local first = chainToJoin(chains, id - 1, chain)
        if first then
            into[id], chains[id] = first.id, nil
            first.cost = first.cost + chain.cost
            addItems(first.inputs, chain.inputs)
            addItems(first.outputs, chain.outputs)
        end
    end
    if not next(into) then
        return
    end
    local lots, moved = {}, {}
    for _, lot in ipairs(char.lots) do
        lot.chain = into[lot.chain] or lot.chain
        for _, e in ipairs(lot.events or {}) do
            e.chain = into[e.chain] or e.chain
        end
        local first = lot.chain and lotToJoin(lots, lot.key, lot.at, nil, nil, lot.chain)
        if first then
            local events = lot.events or {}
            lot.events = nil
            joinLot(first, lot)
            for _, e in ipairs(events) do
                first.events[#first.events + 1] = e
            end
            moved[lot.id] = first.id
        else
            lots[#lots + 1] = lot
        end
    end
    for _, lot in ipairs(lots) do
        local events = lot.events
        if events then
            -- In the order they happened, so that each run becomes one movement.
            local place = {}
            for i, e in ipairs(events) do
                place[e] = i
            end
            table.sort(events, function(a, b)
                if (a.at or 0) ~= (b.at or 0) then
                    return (a.at or 0) < (b.at or 0)
                end
                return place[a] < place[b]
            end)
            lot.events = {}
            for _, e in ipairs(events) do
                appendEvent(lot, e)
            end
        end
    end
    char.lots = lots
    for _, e in ipairs(char.journal or {}) do
        e.chain = into[e.chain] or e.chain
        for _, ref in ipairs(type(e.lots) == "table" and e.lots or {}) do
            ref.id = moved[ref.id] or ref.id
        end
    end
    for _, chain in pairs(chains) do
        for _, input in ipairs(chain.inputs or {}) do
            for _, ref in ipairs(input.lots or {}) do
                ref.id = moved[ref.id] or ref.id
            end
        end
    end
end

local function shareLoss(lots, amount, qty, at, refs)
    local units, first = 0, nil
    for _, lot in ipairs(lots) do
        if (lot.left or 0) > 0 then
            first = first or lot
            units = units + lot.left
        end
    end
    if not first then
        local last = lots[#lots]
        if last then
            last.lost = (last.lost or 0) + amount
            if refs then
                refs[#refs + 1] = { lot = last, event = movement(last, { kind = "loss", at = at }, qty or 0, amount) }
            end
        end
        return
    end
    units = math.min(units, math.max(1, qty or first.left))
    local left, allocated = units, 0
    for _, lot in ipairs(lots) do
        local n = math.min(left, lot.left or 0)
        if n > 0 then
            left = left - n
            local share = left == 0 and amount - allocated or math.floor(amount * n / units)
            lot.lost = (lot.lost or 0) + share
            allocated = allocated + share
            if refs then
                refs[#refs + 1] = { lot = lot, event = movement(lot, { kind = "loss", at = at }, n, share) }
            end
        end
    end
end

-- Per character: the lots table D.lots checked last, and the last bid log entry it looked at.
local checkedLots = setmetatable({}, { __mode = "k" })
function D.lots(char)
    if type(char.lots) ~= "table" then
        char.lots = {}
        char.lotSeq = 0
        local open = {}
        for _, e in ipairs(char.journal or {}) do
            if e.kind == "buy" and e.key and (e.qty or 0) > 0 then
                local lot = lotToJoin(char.lots, e.key, e.at, e.mode, e.bid, nil, e.strategy)
                if lot then
                    lot.qty, lot.cost, lot.left = lot.qty + e.qty, lot.cost + (e.amount or 0), lot.left + e.qty
                else
                    char.lotSeq = char.lotSeq + 1
                    lot = {
                        id = char.lotSeq,
                        key = e.key,
                        name = e.name,
                        at = e.at,
                        qty = e.qty,
                        cost = e.amount or 0,
                        mode = e.mode,
                        bid = e.bid,
                        left = e.qty,
                        sold = 0,
                        received = 0,
                        lost = 0,
                    }
                    char.lots[#char.lots + 1] = lot
                    open[e.key] = open[e.key] or {}
                    table.insert(open[e.key], lot)
                end
            elseif (e.kind == "sell" or e.kind == "vendor") and e.key and open[e.key] then
                local left = e.qty or 0
                for _, lot in ipairs(open[e.key]) do
                    if left <= 0 then
                        break
                    end
                    local take = math.min(left, lot.left)
                    if take > 0 then
                        lot.left, lot.sold = lot.left - take, lot.sold + take
                        lot.received = lot.received + math.floor((e.amount or 0) * take / math.max(e.qty, 1) + 0.5)
                        lot.soldAt = e.at
                        left = left - take
                    end
                end
            elseif FAILED_KINDS[e.kind] and e.key and open[e.key] and (e.amount or 0) > 0 then
                shareLoss(open[e.key], e.amount, e.lossQty or e.qty)
            end
        end
        trimLots(char.lots)
        char.lotsJoined = 1
    elseif char.lotsJoined ~= 1 then
        joinSaved(char)
    end
    if char.chainsJoined ~= 1 then
        joinChains(char)
    end
    -- The repairs below run once per lots table (the journal page asks for the lots on every
    -- refresh): a table built or joined above is a new one and is checked again.
    local seen = checkedLots[char]
    if not seen or seen.lots ~= char.lots then
        for _, lot in ipairs(char.lots) do
            if type(lot.events) ~= "table" then
                -- Surviving totals are authoritative; the global journal may have lost the origin
                -- and cannot safely attribute sales to these old lots.
                lot.events, lot.historyIncomplete = {}, true
            end
        end
        seen = { lots = char.lots }
        checkedLots[char] = seen
    end
    -- Older bid wins predate the purchase's bid flag. Require a unique exact match;
    -- the item alone cannot distinguish a bid from a later buyout. The bid log only grows at its
    -- end: wins after the last one checked are new.
    local log = type(char.bidLog) == "table" and char.bidLog or {}
    local from = 1
    for i = #log, 1, -1 do
        if log[i] == seen.last then
            from = i + 1
            break
        end
    end
    for i = from, #log do
        local b = log[i]
        if b.outcome == "won" and b.ended then
            local match, n = nil, 0
            for _, lot in ipairs(char.lots) do
                if lot.key == b.key and lot.qty == b.qty and lot.cost == b.amount and lot.at == b.ended then
                    match, n = lot, n + 1
                end
            end
            if n == 1 then
                match.bid = true
            end
        end
    end
    seen.last = log[#log]
    return char.lots
end

-- The purchases and chains of the older record `old` go before those of `have` (D.mergeOwner). Both
-- number them from 1, so the numbers of `have` move up, with every reference to them.
function D.joinLots(have, old)
    if type(have.lots) ~= "table" and type(old.lots) ~= "table" then
        return -- built from the joined journal when first asked for
    end
    local newer, lots = D.lots(have), D.lots(old)
    local lotShift, chainShift = old.lotSeq or 0, old.chainSeq or 0
    for _, lot in ipairs(lots) do
        lotShift = math.max(lotShift, lot.id or 0)
    end
    local function shift(refs)
        for _, ref in ipairs(type(refs) == "table" and refs or {}) do
            ref.id = ref.id and ref.id + lotShift
        end
    end
    for _, lot in ipairs(newer) do
        lot.id = (lot.id or 0) + lotShift
        lot.chain = lot.chain and lot.chain + chainShift
        for _, e in ipairs(lot.events) do
            e.chain = e.chain and e.chain + chainShift
        end
        lots[#lots + 1] = lot
    end
    for _, e in ipairs(have.journal or {}) do
        shift(e.lots)
        e.chain = e.chain and e.chain + chainShift
    end
    local chains = type(old.chains) == "table" and old.chains or {}
    for id, chain in pairs(type(have.chains) == "table" and have.chains or {}) do
        chain.id = id + chainShift
        for _, input in ipairs(chain.inputs or {}) do
            shift(input.lots)
        end
        chains[chain.id] = chain
    end
    table.sort(lots, function(a, b)
        if (a.at or 0) ~= (b.at or 0) then
            return (a.at or 0) < (b.at or 0)
        end
        return a.id < b.id
    end)
    trimLots(lots)
    have.lots, have.lotsJoined, have.lotSeq = lots, 1, lotShift + (have.lotSeq or 0)
    have.chains, have.chainSeq = chains, chainShift + (have.chainSeq or 0)
    old.lots, old.chains = nil, nil
end

local function openLots(char, key)
    local out = {}
    for _, lot in ipairs(D.lots(char)) do
        if lot.key == key and (lot.left or 0) > 0 then
            out[#out + 1] = lot
        end
    end
    return out
end

-- A cost of holding the item that is not its price: a deposit lost on an expired or cancelled post,
-- a cancel fee. It joins the stock's cost, so the floor and the next sale's profit count it; with no
-- stock left it is booked straight into the item's profit. Returns that part (0 when stock took
-- it): the journal entry logged next for the loss carries it as its profit (D.logLotEvent).
function D.addCost(char, key, amount, at, qty)
    -- An infinite amount would make every floor and break-even price infinite.
    if not key or not U.finite(amount) or amount <= 0 then
        return 0
    end
    local p = char.positions[key]
    local s = D.itemStats(char, key, p and p.name)
    s.lost = (s.lost or 0) + amount
    local written = 0
    if p and p.qty > 0 then
        p.cost, p.lost = p.cost + amount, (p.lost or 0) + amount
    else
        s.profit = s.profit - amount
        written = amount
    end
    local lots, refs = openLots(char, key), {}
    if #lots > 0 then
        shareLoss(lots, amount, qty, at, refs)
    else
        for i = #D.lots(char), 1, -1 do
            local lot = char.lots[i]
            if lot.key == key then
                lot.lost = (lot.lost or 0) + amount
                refs[#refs + 1] = { lot = lot, event = movement(lot, { kind = "loss", at = at }, qty or 0, amount) }
                break
            end
        end
    end
    remember(char, "loss", key, refs, at).written = written
    return written
end

-- Journal losses can be exact recorded charges, reconstructed estimates, or an older
-- total whose source event has aged out. Keep that distinction visible to the user.
-- Only index the keys displayed together. Never reuse totals across journal edits.
function D.lossEvidenceFor(char, keys)
    local byKey = {}
    for _, key in ipairs(keys) do
        byKey[key] = { recorded = 0, estimated = 0 }
    end
    for _, e in ipairs(char.journal or {}) do
        local out = byKey[e.key]
        if out and FAILED_KINDS[e.kind] then
            local field = e.estimated and "estimated" or "recorded"
            out[field] = out[field] + (e.amount or 0)
        end
    end
    for key, out in pairs(byKey) do
        local total = char.stats and char.stats[key] and char.stats[key].lost or 0
        out.unattributed = math.max(0, total - out.recorded - out.estimated)
    end
    return byKey
end

function D.lossEvidence(char, key)
    return D.lossEvidenceFor(char, { key })[key]
end

-- Recount
-- WoW Forever mails the items of a cancelled auction with a buyer invoice. Up to 2.0.0-beta.1 that
-- was booked as a purchase at the post's price: tens of gold "spent" that never left the bags. The
-- journal holds such returns as buys of one item that follow each other within D.RETURN_GAP
-- seconds, each of D.RETURN_MIN units or more: taking mail books them a second apart, while a
-- purchase on the auction house (a quote, then a confirmation) takes longer. Only what the buyer
-- invoice booked counts (Forever Flip's purchases carry a mode, a merchant's `merchant`, a won bid
-- `bid`), and only units the player had posted before at the price they were booked at. They
-- become kind "return": `posted` keeps the price they were booked at, `amount` becomes the deposit
-- lost, `booked` says the purchase is still in the books until D.recount takes it out (returns an
-- older recount found were taken out by it).
D.RETURN_GAP, D.RETURN_MIN = 10, 5
local function returnedPost(posts, e)
    if e.kind ~= "buy" or not e.key or (e.qty or 0) < D.RETURN_MIN or e.mode or e.merchant or e.bid then
        return nil
    end
    for _, p in ipairs(posts[e.key] or {}) do
        -- The post's price for the units that came back, to the copper the invoice was rounded to.
        if p.qty >= e.qty and math.abs((e.amount or 0) * p.qty - (p.amount or 0) * e.qty) <= p.qty then
            return p
        end
    end
end

function D.markReturns(journal)
    local last, out, posts = {}, {}, {}
    for i, e in ipairs(journal) do
        if e.kind == "post" and e.key and (e.qty or 0) > 0 then
            posts[e.key] = posts[e.key] or {}
            table.insert(posts[e.key], e)
        elseif returnedPost(posts, e) then
            local p = last[e.key] and journal[last[e.key]]
            if p and (e.at or 0) - (p.at or 0) <= D.RETURN_GAP then
                for _, x in ipairs({ p, e }) do
                    if x.kind == "buy" then
                        x.kind, x.posted, x.amount, x.booked = "return", x.amount, 0, true
                        out[#out + 1] = x
                    end
                end
            end
            last[e.key] = i
        end
    end
    return out
end

-- A sale costed again: its entry, the item's profit and the day's totals take the new profit.
local function reprofit(char, s, e, profit)
    local old = e.profit or 0
    if profit == old then
        return
    end
    s.profit, e.profit = s.profit + profit - old, profit
    local d = type(char.daily) == "table" and char.daily[U.localDay(e.at)]
    if d then
        d.profit, d.cost = d.profit + profit - old, d.cost - (profit - old)
        d.wins = d.wins + (profit > 0 and 1 or 0) - (old > 0 and 1 or 0)
        if e.kind == "vendor" then
            d.vendor = d.vendor + profit - old
        else
            d.auction = d.auction + profit - old
        end
    end
end

-- The lot a return was booked into gives back its units and price: the lot its journal entry names,
-- else the item's lot it joined or started (lots built from the journal before it was found). Sales
-- that FIFO gave to the returned units sold units of the item's next lots.
local function unbookLot(char, e)
    local lots, refs, index = char.lots, type(e.lots) == "table" and e.lots or {}, nil
    for i, lot in ipairs(lots) do
        for _, ref in ipairs(refs) do
            if lot.id == ref.id and lot.key == e.key then
                index = i
            end
        end
    end
    for i = #lots, 1, -1 do
        local lot = lots[i]
        if #refs == 0 and lot.key == e.key and lot.at and e.at and lot.at <= e.at then
            if e.at - lot.at <= D.LOT_MERGE and lotKind(lot.mode, lot.bid) == "flip" then
                index = i
            end
            break
        end
    end
    local lot = index and lots[index]
    if not lot or (lot.qty or 0) < e.qty then
        return
    end
    lot.qty, lot.cost, lot.left = lot.qty - e.qty, (lot.cost or 0) - e.posted, (lot.left or 0) - e.qty
    local over, sold = -lot.left, lot.sold or 0
    if over > 0 then
        local moved = sold > 0 and math.floor((lot.received or 0) * over / sold + 0.5) or 0
        lot.left, lot.sold, lot.received = 0, sold - over, (lot.received or 0) - moved
        for i = index + 1, #lots do
            local l = lots[i]
            if over > 0 and l.key == e.key and (l.left or 0) > 0 then
                local n = math.min(over, l.left)
                local share = n == over and moved or math.floor(moved * n / over + 0.5)
                l.left, l.sold, l.received = l.left - n, (l.sold or 0) + n, (l.received or 0) + share
                over, moved = over - n, moved - share
            end
        end
        -- Sold beyond the item's later lots: those sales stay on this one.
        lot.sold, lot.received = lot.sold + over, lot.received + moved
    end
    for i, event in ipairs(lot.events or {}) do
        if event.kind == "buy" and event.at == e.at and event.qty == e.qty and event.amount == e.posted then
            table.remove(lot.events, i)
            break
        end
    end
    if lot.qty <= 0 and (lot.sold or 0) <= 0 and (lot.lost or 0) <= 0 then
        table.remove(lots, index)
    end
end

-- The item's lots by id, or nil when they do not hold the whole `stock` (some is older than the lots) or do
-- not follow from `entries`: a purchase or a sale does not name its lots, or names one that is no longer
-- kept or holds fewer sales (versions before this one moved them).
local function lotsById(char, key, stock, entries)
    local byId, sold = {}, {}
    for _, lot in ipairs(type(char.lots) == "table" and char.lots or {}) do
        if lot.key == key then
            byId[lot.id], stock = lot, stock - (lot.left or 0)
        end
    end
    if stock ~= 0 then
        return nil
    end
    for _, e in ipairs(entries) do
        if e.kind == "buy" or e.kind == "sell" or e.kind == "vendor" then
            if type(e.lots) ~= "table" then
                return nil
            end
            for _, ref in ipairs(e.lots) do
                local lot = byId[ref.id]
                sold[ref.id] = (sold[ref.id] or 0) + (e.kind == "buy" and 0 or ref.qty)
                if not lot or sold[ref.id] > lot.sold then
                    return nil
                end
            end
        end
    end
    return byId
end

-- Units a sale or a craft takes from a lot. Negative: given back.
local function takeUnits(lot, e, qty, amount)
    lot.left = lot.left - qty
    if MADE[e.kind] then
        lot.converted, lot.convertedCost = (lot.converted or 0) + qty, (lot.convertedCost or 0) + amount
    else
        lot.sold, lot.received = lot.sold + qty, lot.received + amount
    end
end

-- `qty` of the units the sale or craft `e` took from the lot (`ref`) return to it, `amount` of its money with them.
local function giveBackRef(lot, e, ref, qty, amount)
    takeUnits(lot, e, -qty, -amount)
    if lot.sold <= 0 then
        lot.soldAt = nil
    end
    for i = #lot.events, 1, -1 do
        local event = lot.events[i]
        if event.kind == e.kind and event.qty == ref.qty and event.amount == ref.amount then
            event.qty, event.amount = event.qty - qty, event.amount - amount
            if event.qty <= 0 then
                table.remove(lot.events, i)
            end
            break
        end
    end
end

-- Gives the units of a sale or a craft back to the lots it took them from.
local function giveBack(e, byId)
    for _, ref in ipairs(e.lots) do
        giveBackRef(byId[ref.id], e, ref, ref.qty, ref.amount)
    end
end

-- Books the sales and crafts of `entries` into the item's lots again (as D.sale does), each from what
-- had been bought by then: the units bought later are in `coming` until their purchase is reached.
local function takeAgain(char, entries, byId)
    local coming = {}
    for _, e in ipairs(entries) do
        for _, ref in ipairs(e.kind == "buy" and e.lots or {}) do
            coming[ref.id] = (coming[ref.id] or 0) + ref.qty
        end
    end
    for _, e in ipairs(entries) do
        if e.kind == "buy" then
            for _, ref in ipairs(e.lots) do
                coming[ref.id] = coming[ref.id] - ref.qty
            end
        elseif TAKES[e.kind] then
            local left, allocated, total, average = e.qty or 0, 0, e.amount or 0, e.average
            e.lots = {}
            for _, lot in ipairs(char.lots) do
                local held = byId[lot.id] and (lot.at or 0) <= (e.at or 0) and lot.left - (coming[lot.id] or 0) or 0
                local take = math.min(left, held)
                if take > 0 then
                    local share = left == take and total - allocated or math.floor(total * take / e.qty)
                    if average then
                        e.average = left == take and average or math.floor(average * take / left)
                        average = average - e.average
                    else
                        lot.soldAt = math.max(lot.soldAt or 0, e.at or 0)
                    end
                    left, allocated = left - take, allocated + share
                    takeUnits(lot, e, take, share)
                    movement(lot, e, take, share)
                    local events, i = lot.events, #lot.events
                    while i > 1 and (events[i - 1].at or 0) > (e.at or 0) do
                        events[i], events[i - 1], i = events[i - 1], events[i], i - 1
                    end
                    e.lots[#e.lots + 1] = { id = lot.id, qty = take, amount = share }
                end
            end
        end
    end
end

-- The item's movements from journal entry `from` on. Units made or used up by crafts and disenchants come
-- from the events of its lots: the journal names a craft by its first material only. A made one reads as a
-- purchase at what it brought to the stock's cost, a used one holds what left that cost in `average`.
local function movementsFrom(char, key, from)
    local journal, out, came = char.journal, {}, cameWith(char)
    for i = from, #journal do
        if journal[i].key == key and not MADE[journal[i].kind] then
            out[#out + 1] = journal[i]
        end
    end
    for _, lot in ipairs(type(char.lots) == "table" and char.lots or {}) do
        for _, event in ipairs(lot.key == key and lot.events or {}) do
            local made = event.kind == "buy" and MADE[event.source]
            if (made or MADE[event.kind]) and (event.at or 0) >= (journal[from].at or 0) then
                local average, place = event.average or event.amount, #out + 1
                while place > 1 and (out[place - 1].at or 0) > (event.at or 0) do
                    place = place - 1
                end
                table.insert(out, place, {
                    at = event.at,
                    kind = event.kind,
                    qty = event.qty,
                    amount = made and average or event.amount,
                    average = not made and average or nil,
                    -- Sales made before this was kept name no deposits: the chain's lots tell them.
                    lost = made and (event.lost or (came(lot) or 0) * event.qty) or nil,
                    chain = event.chain,
                    lots = { { id = lot.id, qty = event.qty, amount = event.amount } },
                })
            end
        end
    end
    return out
end

-- Takes the returns of `key` still booked as purchases out of the books. Every movement after the
-- first of them is still known (the journal drops its oldest entries): the item's stock before it
-- is worked back from today's, and those movements are booked again without the returns, so the
-- sales since get their real cost. Products made meanwhile keep the cost they were booked at.
local function unbookReturns(char, key, from)
    local entries = movementsFrom(char, key, from)
    local function returned(e)
        return e.kind == "return" and e.booked and e.posted
    end
    -- A deposit that joined the stock's cost. An estimate for a returned post may have joined only in part.
    local function joined(e)
        return (e.kind == "expired" or e.kind == "cancel") and not e.profit and (e.amount or 0) > 0
    end
    local p, s = char.positions[key], D.itemStats(char, key)
    local qty, cost, units, price, known = p and p.qty or 0, p and p.cost or 0, 0, 0, true
    -- The deposits in that cost (p.lost) are worked back and booked again with it. `gave` = those a craft's products
    -- brought along.
    local lost, gave = p and p.lost or 0, {}
    local byId = lotsById(char, key, qty, entries)
    for i = #entries, 1, -1 do
        local e = entries[i]
        if returned(e) then
            qty, cost, units, price = qty - e.qty, cost - e.posted, units + e.qty, price + e.posted
        elseif e.kind == "buy" then
            qty, cost = qty - (e.qty or 0), cost - (e.amount or 0)
            -- Units sold before a craft took none of the deposits its products came with.
            local with = qty <= 0 and lost or math.min(lost, e.lost or 0)
            gave[e], lost = math.floor(with + 0.5), lost - with
        elseif e.kind == "sell" or e.kind == "vendor" then
            known = known and e.profit ~= nil
            local n = byId and 0 or e.qty or 0
            for _, ref in ipairs(byId and e.lots or {}) do
                n = n + ref.qty -- the rest were found items
            end
            lost = qty > 0 and lost * (qty + n) / qty or 0
            qty, cost = qty + n, cost + (e.amount or 0) - (e.profit or 0)
        elseif MADE[e.kind] then
            lost = qty > 0 and lost * (qty + e.qty) / qty or 0
            qty, cost = qty + e.qty, cost + e.average
        elseif joined(e) then
            cost, lost = cost - e.amount, math.max(0, lost - e.amount)
        end
    end
    known = known and qty >= 0 and cost >= 0
    lost = math.floor(lost + 0.5)
    if known then
        for _, e in ipairs(entries) do
            if e.kind == "buy" then
                qty, cost, lost = qty + (e.qty or 0), cost + (e.amount or 0), lost + (gave[e] or 0)
            elseif TAKES[e.kind] then
                local n = math.min(e.qty or 0, qty)
                local taken = n > 0 and math.floor(cost * n / qty + 0.5) or 0
                lost = n > 0 and lost - math.floor(lost * n / qty + 0.5) or lost
                qty, cost = qty - n, cost - taken
                if MADE[e.kind] then
                    e.average = taken
                else
                    reprofit(char, s, e, (e.amount or 0) - taken)
                end
            elseif joined(e) and qty > 0 then
                cost, lost = cost + e.amount, lost + e.amount
            elseif joined(e) then
                -- Lost on the returned units alone: a loss of its own day, as D.addCost books one without stock.
                e.profit, s.profit = -e.amount, s.profit - e.amount
                local d = type(char.daily) == "table" and char.daily[U.localDay(e.at)]
                if d then
                    d.profit = d.profit - e.amount
                end
            end
        end
        if qty <= 0 then
            -- Cost left without stock (a loss the journal does not hold) belongs to the sales.
            s.profit = s.profit - cost
        end
    end
    s.bought, s.spent = math.max(0, s.bought - units), math.max(0, s.spent - price)
    for _, e in ipairs(byId and entries or {}) do
        if TAKES[e.kind] then
            giveBack(e, byId)
        end
    end
    for _, e in ipairs(entries) do
        if returned(e) then
            local d = type(char.daily) == "table" and char.daily[U.localDay(e.at)]
            if d then
                d.spent, d.buys = math.max(0, d.spent - e.posted), math.max(0, d.buys - 1)
            end
            if type(char.lots) == "table" then
                unbookLot(char, e)
            end
            e.booked = nil
        end
    end
    if byId then
        takeAgain(char, entries, byId)
    end
    if not known then
        -- Today's stock does not follow from the movements: the returned units leave it at its
        -- average cost, and the sales keep their profits.
        qty = byId and 0 or (p and p.qty or 0) - units
        for _, lot in pairs(byId or {}) do
            qty = qty + lot.left
        end
        cost = p and math.floor(p.cost * qty / p.qty + 0.5) or 0
        lost = p and math.floor((p.lost or 0) * qty / p.qty + 0.5) or 0
    end
    if p and qty > 0 then
        p.qty, p.cost = qty, cost
        p.lost = (p.lost or lost > 0) and lost or nil
    elseif p then
        char.positions[key] = nil
    end
end

-- Stock, item totals, purchase lots and daily totals are never rebuilt from the journal: it keeps
-- only its last 500 entries, and what was booked before them would be lost. A recount corrects them.
-- The returns D.markReturns just found leave them at once, in the call right after it: lots and
-- daily totals that did not exist then are built from the journal later, where they are no
-- purchases. A post that came back (expired, cancelled, returned) without its deposit gets
-- `deposit(key, qty)`, the estimate of what posting it cost, booked as a loss now (D.addCost); nil
-- when that is not known yet (the item's merchant price is still loading): then no estimate is
-- booked and false is returned. What an item lost beyond the journal (cancels made before they were
-- logged) is often the very cancel a return came back from: a return's estimate is booked only past
-- it.
function D.recount(char, deposit)
    local journal = char.journal or {}
    local first = {}
    for i, e in ipairs(journal) do
        if e.kind == "return" and e.booked and e.posted and e.key and not first[e.key] then
            first[e.key] = i
        end
    end
    for key, i in pairs(first) do
        unbookReturns(char, key, i)
    end
    local keyOf = {}
    for _, e in ipairs(journal) do
        if e.key and e.name then
            keyOf[string.lower(e.name)] = e.key
        end
    end
    local fills, known = {}, {}
    for _, e in ipairs(journal) do
        if FAILED_KINDS[e.kind] then
            local key = e.key or (e.name and keyOf[string.lower(e.name)])
            if key and (e.amount or 0) <= 0 and not e.accounted then
                local d = deposit(key, e.qty or 1)
                if d == nil then
                    return false
                end
                fills[#fills + 1] = { e = e, key = key, amount = d }
            elseif key then
                known[key] = (known[key] or 0) + (e.amount or 0)
            end
        end
    end
    local beyond = {}
    for key, s in pairs(char.stats or {}) do
        beyond[key] = math.max(0, (s.lost or 0) - (known[key] or 0))
    end
    if #fills > 0 then
        -- Built before the estimates are written into the journal, which a new lots table reads.
        D.lots(char)
    end
    for _, f in ipairs(fills) do
        local e, book = f.e, f.amount
        if e.kind == "return" then
            local same = math.min(book, beyond[f.key] or 0)
            beyond[f.key], book = (beyond[f.key] or 0) - same, book - same
        end
        pendingEvents[char] = nil
        local written = D.addCost(char, f.key, book, e.at, e.lossQty or e.qty)
        e.key, e.amount, e.estimated = f.key, f.amount, true
        if pendingEvents[char] then
            -- The lots' shares of the loss take the entry's kind (no second booking).
            D.logLotEvent(char, e)
        end
        if written > 0 and type(char.daily) == "table" then
            local d = dayOf(char, e.at)
            d.profit = d.profit - written
        end
    end
    pendingEvents[char] = nil
    return true
end

-- The stock of a removed purchase `gone` is held for what the purchases that stay were made for, in the order
-- D.addPosition took them. Left alone when units no purchase covers are among it, or when `gone` decided nothing.
local function wayWithout(char, gone)
    local p, left = char.positions[gone.key], 0
    if not p or p.mode ~= gone.mode and p.bought ~= gone.at then
        return
    end
    local mode, strategy, bought
    for _, lot in ipairs(openLots(char, gone.key)) do
        left = left + lot.left
        local kept = mode and (lot.mode == "vendor" and mode ~= "vendor" or mode == "shop" and lot.mode ~= "shop")
        if not kept then
            mode = lot.mode or mode
            if not lot.chain then
                strategy, bought = lot.bid and "bid" or lot.strategy or lot.mode, lot.at
            end
        end
    end
    if left >= p.qty and mode then
        p.mode, p.strategy, p.bought = mode, strategy, bought
    end
end

-- Takes a purchase the player never made (a lot of D.lots) out of the books, the way a returned post
-- booked as one leaves them: the sales since get the cost they really had. Its journal entries move to
-- char.removed, so nothing is lost for good. False, with the books untouched, when part of it can no
-- longer be worked back: an entry already left the journal, or its units went into a craft or came
-- from one.
D.REMOVED = 100
function D.removePurchase(char, id, at)
    local lot, first, units, entries = nil, nil, 0, {}
    for _, l in ipairs(D.lots(char)) do
        lot = l.id == id and l or lot
    end
    if not lot or lot.chain or (lot.converted or 0) > 0 then
        return false
    end
    for i, e in ipairs(char.journal) do
        for _, ref in ipairs(e.kind == "buy" and e.lots or {}) do
            if ref.id == id then
                first, units = first or i, units + e.qty
                entries[e] = true
            end
        end
    end
    if units ~= lot.qty then
        return false
    end
    D.daily(char) -- built before the entries leave the journal
    for e in pairs(entries) do
        e.kind, e.posted, e.booked = "return", e.amount or 0, true
    end
    unbookReturns(char, lot.key, first)
    -- Its row can still hold sales no other purchase covers (they stay in the journal, as sales of found
    -- items) and deposits lost on its units, which the item's other lots take over.
    for i, l in ipairs(char.lots) do
        if l.id == id then
            table.remove(char.lots, i)
            shareLoss(openLots(char, l.key), l.lost or 0)
            break
        end
    end
    wayWithout(char, lot)
    char.removed = char.removed or {}
    local kept = {}
    for _, e in ipairs(char.journal) do
        if entries[e] then
            e.kind, e.posted, e.removedAt = "buy", nil, at
            char.removed[#char.removed + 1] = e
        else
            kept[#kept + 1] = e
        end
    end
    char.journal = kept
    while #char.removed > D.REMOVED do
        table.remove(char.removed, 1)
    end
    if F.Plans then
        F.Plans.changed() -- a site plan counts the purchases of the journal
    end
    return true
end

-- The units of a position the player still has, and their share of its cost. p.hidden counts the units
-- the player said are gone, sold or used where the addon did not see it (Advisor.hideStock). Their
-- record stays, so a sale that comes in after all finds its cost.
function D.stockLeft(p)
    local qty, cost = p and p.qty or 0, p and p.cost or 0
    local gone = p and U.finite(p.hidden) and math.min(p.hidden, qty) or 0
    if gone <= 0 then
        return qty, cost
    end
    return qty - gone, math.floor(cost * (qty - gone) / qty + 0.5)
end

-- Positions: what was bought and not yet sold, with its cost (average price).
-- `chain`: the units are the products of a craft or a disenchant (D.convert), not a purchase:
-- their cost was spent on the materials, so the item's bought/spent totals are left alone.
-- `strategy` (Deals): "median" for a market reset; it keeps its own lots, and the position
-- remembers the way it was bought for (p.strategy, p.bought) so Selling keeps it (Trade.sellWay).
-- `link`: kept with a lot of gear, whose key names its ending and not the item as the game shows it.
-- `lotCost`: what the lot takes where it is not the position's cost (D.convert).
-- `mixed`: one purchase took units at several prices (D.paidEach).
-- `lost`: the part of `cost` that is lost deposits, for products that take them over (D.convert).
function D.addPosition(
    char,
    key,
    name,
    qty,
    cost,
    mode,
    exit,
    at,
    bid,
    source,
    chain,
    strategy,
    link,
    lotCost,
    mixed,
    lost
)
    local p = char.positions[key]
    if not p then
        p = { qty = 0, cost = 0, name = name, since = at }
        char.positions[key] = p
    end
    if at then
        if not chain then
            local s = D.itemStats(char, key, name)
            s.bought, s.spent = s.bought + qty, s.spent + cost
        end
        local paid = lotCost or cost
        local lots = D.lots(char)
        local into = lotToJoin(lots, key, at, mode, bid, chain, strategy)
        if into then
            into.qty, into.cost, into.left = into.qty + qty, into.cost + paid, into.left + qty
            into.mode = into.mode or mode
        else
            char.lotSeq = (char.lotSeq or 0) + 1
            into = {
                id = char.lotSeq,
                key = key,
                name = name,
                at = at,
                qty = qty,
                cost = paid,
                mode = mode,
                bid = bid,
                left = qty,
                sold = 0,
                received = 0,
                lost = 0,
                events = {},
                chain = chain,
                strategy = strategy,
                link = key:find("^g:") and link or nil,
            }
            lots[#lots + 1] = into
        end
        source = source or (bid and "bid" or "buyout")
        local event = movement(into, {
            at = at,
            kind = "buy",
            mode = mode,
            bid = bid,
            source = source,
            average = cost,
            mixed = mixed,
            lost = lost,
        }, qty, paid)
        if not chain then
            remember(char, "buy", key, { { lot = into, event = event } }, at)
        end
        trimLots(lots)
    end
    -- Stock held for resale stays for resale when a vendor deal of the same item adds cheap units:
    -- else the vendor sale would sell the dearer resale units at a loss too.
    local kept = p.qty > 0
        and p.mode
        and (mode == "vendor" and p.mode ~= "vendor" or p.mode == "shop" and mode ~= "shop")
    if kept then
        mode, exit = p.mode, p.exit
    elseif at and not chain then
        -- Units bought for a trip keep the item off sale here until they arrive, whichever were bought first
        -- (F.Transfer.carrying).
        if not (p.strategy == "transfer" and F.Transfer.carrying(key)) then
            p.strategy = bid and "bid" or strategy or mode
        end
        p.bought = at
    end
    if p.hidden then
        -- Units sold since then were among those said to be gone. With none left, the wait for a sale
        -- starts with this purchase.
        p.hidden = math.min(p.hidden, p.qty)
        p.since = D.stockLeft(p) <= 0 and at or p.since
    end
    p.qty, p.cost = p.qty + qty, p.cost + cost
    p.lost = lost and (p.lost or 0) + lost or p.lost
    p.mode, p.exit, p.name = mode or p.mode, exit or p.exit, name or p.name
    return p
end

-- A sale of `qty` units for `amount` (after the cut) at time `at`; returns the units' cost.
function D.sale(char, key, name, qty, amount, at)
    local p = char.positions[key]
    local since = p and p.since
    local s = D.itemStats(char, key, name)
    -- What D.unsell needs to put the units back as they were.
    local held = p
        and {
            since = since,
            mode = p.mode,
            exit = p.exit,
            strategy = p.strategy,
            bought = p.bought,
            lastSale = s.lastSale,
        }
    local cost, lost = D.takePosition(char, key, qty)
    if held and lost > 0 then
        held.lost = lost
    end
    -- The oldest lots of the item sold first; the money is shared by units.
    local left, allocated, refs = qty, 0, {}
    for _, lot in ipairs(openLots(char, key)) do
        if left <= 0 then
            break
        end
        local take = math.min(left, lot.left)
        lot.left, lot.sold = lot.left - take, lot.sold + take
        local share = left == take and amount - allocated or math.floor(amount * take / math.max(qty, 1))
        allocated = allocated + share
        lot.received = lot.received + share
        lot.soldAt = math.max(lot.soldAt or 0, at)
        left = left - take
        refs[#refs + 1] = { lot = lot, event = movement(lot, { kind = "sell", at = at }, take, share) }
    end
    remember(char, "sale", key, refs, at).held = held
    s.sold, s.earned, s.profit = s.sold + qty, s.earned + amount, s.profit + amount - cost
    if since and at then
        s.days = s.days + (at - since) / 86400 * qty
    end
    s.lastSale = math.max(s.lastSale or 0, at)
    return cost
end

local function part(amount, qty, of)
    return qty == of and amount or math.floor(amount * qty / of + 0.5)
end

-- `n` units of the sale `e` return to the lots they came from; the money they had brought. Units of the
-- stock no lot covered were the last to be sold.
local function unsellLots(char, e, n)
    local byId, over, rest = {}, e.qty, e.amount
    for _, lot in ipairs(D.lots(char)) do
        byId[lot.id] = lot
    end
    for _, ref in ipairs(e.lots) do
        over, rest = over - ref.qty, rest - ref.amount
    end
    local take = math.min(n, over)
    local amount = take > 0 and part(rest, take, over) or 0
    n = n - take
    for i = #e.lots, 1, -1 do
        if n <= 0 then
            break
        end
        local ref = e.lots[i]
        take = math.min(n, ref.qty)
        local share = part(ref.amount, take, ref.qty)
        if byId[ref.id] then
            giveBackRef(byId[ref.id], e, ref, take, share)
        end
        ref.qty, ref.amount = ref.qty - take, ref.amount - share
        if ref.qty <= 0 then
            table.remove(e.lots, i)
        end
        n, amount = n - take, amount + share
    end
    return amount
end

-- `n` units of the sale to a merchant at journal[i] were bought back: the stock has them again as they left
-- it, and the item's totals, its lots, the day and the journal no longer count them as sold.
local function unsellEntry(char, i, n)
    local e = char.journal[i]
    local key, held, sold = e.key, e.held, e.qty
    local s, total = D.itemStats(char, key, e.name), e.amount - (e.profit or 0)
    local cost, lost = part(total, n, sold), part(held.lost or 0, n, sold)
    local day = dayOf(char, e.at)
    D.addEntry(day, e, -1)
    local amount = unsellLots(char, e, n)
    local p = char.positions[key]
    if not p then
        p = {
            qty = 0,
            cost = 0,
            name = e.name,
            since = held.since,
            mode = held.mode,
            exit = held.exit,
            strategy = held.strategy,
            bought = held.bought,
        }
        char.positions[key] = p
    elseif held.since then
        p.since = math.min(p.since or held.since, held.since)
    end
    p.qty, p.cost = p.qty + n, p.cost + cost
    if lost > 0 then
        p.lost = (p.lost or 0) + lost
    end
    s.sold, s.earned, s.profit = s.sold - n, s.earned - amount, s.profit - (amount - cost)
    if held.since then
        s.days = math.max(0, s.days - (e.at - held.since) / 86400 * n)
    end
    if n == sold then
        -- The next sale to a merchant remembers this one as the last before it. Bought back oldest first, that
        -- left the item with a last sale that no longer exists.
        local after
        for j = i + 1, #char.journal do
            local next = char.journal[j]
            if next.key == key and next.held and next.held.lastSale == e.at then
                after = next.held
                break
            end
        end
        if after then
            after.lastSale = held.lastSale
        elseif s.lastSale == e.at then
            s.lastSale = held.lastSale
        end
        table.remove(char.journal, i)
        return
    end
    e.qty, e.amount = sold - n, e.amount - amount
    e.profit = e.amount - (total - cost)
    held.lost = lost > 0 and held.lost - lost or held.lost
    D.addEntry(day, e)
end

-- `qty` units of the stack sold as `sale` (F.Merchant finds it) were bought back from the merchant. Units of
-- the stack that were never in the stock (found ones) stay out of it. Returns how many came back.
function D.unsell(char, sale, qty)
    D.daily(char) -- built before an entry leaves the journal
    for i = #char.journal, 1, -1 do
        if char.journal[i] == sale and sale.held then
            local n = math.min(qty, sale.qty)
            unsellEntry(char, i, n)
            return n
        end
    end
    return 0
end

-- A sale whose item the merchant no longer offers back (`offered` has its keys) stays a sale.
function D.settleSales(char, offered)
    for _, e in ipairs(char.journal) do
        if e.held and not offered[e.key] then
            e.held = nil
        end
    end
end

-- What a unit of the stock `p` was bought for, without the deposits its posts lost.
function D.paidUnit(p)
    return ((p.cost or 0) - math.min(p.lost or 0, p.cost or 0)) / p.qty
end

-- What one unit of the stock was paid for: the money, and whether that is an average. Lost deposits joined
-- the stock's cost and are no price, so they come apart, in the third answer: { lost = deposits a unit,
-- made = "craft" or "disenchant", partial = a material of it was never bought }. A product costs what
-- its materials did. Nil when no purchase is known.
function D.paidEach(char, key)
    local p = char.positions[key]
    local qty = p and p.qty or 0
    if qty <= 0 then
        return nil
    end
    local lost = math.min(p.lost or 0, p.cost or 0)
    local each = D.paidUnit(p)
    local left, exact, why = qty, each == math.floor(each), { lost = lost / qty }
    for _, lot in ipairs(openLots(char, key)) do
        left = left - lot.left
        if lot.chain then
            local chain = type(char.chains) == "table" and char.chains[lot.chain] or {}
            why.made, why.partial = chain.op or why.made, why.partial or chain.partial
            exact = exact and chain.each == each and not chain.partial
        else
            exact = exact and lot.cost == each * lot.qty
            for _, e in ipairs(lot.events or {}) do
                exact = exact and (e.kind ~= "buy" or not e.mixed and e.amount == each * e.qty)
            end
        end
    end
    -- Units no purchase in the journal covers can have cost anything.
    return each, not (exact and left <= 0), why
end

-- Removes `qty` units at average cost; returns that cost, and what of it is lost deposits.
function D.takePosition(char, key, qty)
    local p = char.positions[key]
    if not p or p.qty <= 0 then
        return 0, 0
    end
    qty = math.min(qty, p.qty)
    local cost, lost = math.floor(p.cost * qty / p.qty + 0.5), 0
    if p.lost then
        lost = math.floor(p.lost * qty / p.qty + 0.5)
        p.lost = p.lost - lost
    end
    p.qty, p.cost = p.qty - qty, p.cost - cost
    if p.qty <= 0 then
        char.positions[key] = nil
    end
    return cost, lost
end

-- Units of `key` leave their oldest lots for a chain. Each lot passes on what it cost with the deposits
-- lost on it, and the units it sold keep their share, so a lot used up ends at a profit of zero. Units
-- no lot covers go at the position's average cost. Returns the cost and the lots it came from.
local function useLots(char, key, qty, average, chain, at)
    local left, cost, refs, averageLeft = qty, 0, {}, average
    for _, lot in ipairs(openLots(char, key)) do
        local n = math.min(left, lot.left)
        if n > 0 then
            local open = lot.cost + (lot.lost or 0) - (lot.convertedCost or 0)
            local share = math.max(0, math.floor(open * n / (lot.left + (lot.sold or 0)) + 0.5))
            local part = left == n and averageLeft or math.floor(averageLeft * n / left)
            left, averageLeft, cost, lot.left = left - n, averageLeft - part, cost + share, lot.left - n
            lot.converted, lot.convertedCost = (lot.converted or 0) + n, (lot.convertedCost or 0) + share
            movement(lot, { kind = chain.op, at = at, chain = chain.id, average = part }, n, share)
            refs[#refs + 1] = { id = lot.id, qty = n, amount = share }
        end
    end
    return cost + math.floor(average * left / qty + 0.5), refs
end

-- The journal has one entry for a chain, which grows with it.
local function logChain(char, chain, at)
    local first = chain.inputs[1]
    for i = #char.journal, 1, -1 do
        local e = char.journal[i]
        if e.chain == chain.id then
            e.qty, e.amount = first.qty, chain.cost
            return
        elseif (e.at or 0) < chain.at then
            break
        end
    end
    D.log(char, {
        at = at,
        kind = chain.op,
        key = first.key,
        name = first.name,
        qty = first.qty,
        amount = chain.cost,
        chain = chain.id,
    })
end

-- Chains. Held units made into other items: `op` "disenchant" or "craft", `inputs` and
-- `outputs` { { key, name, qty }, ... } (an output may carry `value`, its unit price, to share the
-- cost by worth; else by units). The inputs leave their positions at the average cost and their oldest
-- lots at the cost of those (lot.converted, lot.convertedCost and a movement of kind `op`). The outputs
-- join the stock at the first and become a lot of their own (lot.chain) at the second, so their sale
-- shows what the chain earned. No `outputs` at all: an enchant, which uses its materials up and makes no
-- item. Only held units count: none held, no chain (nil). `missing`: a material was used that was never
-- bought, so the products cost more than is known.
function D.convert(char, op, inputs, outputs, at, missing)
    local used, made = {}, {}
    for _, input in ipairs(inputs or {}) do
        local p = input.key and char.positions[input.key]
        local item
        for _, have in ipairs(used) do
            item = have.key == input.key and have or item
        end
        local qty = p and math.min((item and item.qty or 0) + (input.qty or 0), p.qty) or 0
        if item then
            item.qty = qty
        elseif qty > 0 then
            used[#used + 1] = { key = input.key, name = input.name or p.name, qty = qty }
        end
    end
    for _, o in ipairs(outputs or {}) do
        if o.key and U.finite(o.qty) and o.qty > 0 then
            made[#made + 1] = o
        end
    end
    if #used == 0 or outputs and #made == 0 then
        return nil
    end
    D.lots(char) -- the chains saved before are put in order first
    -- The price of a product is exact only when that of each material is, and nothing shares it.
    local exact = #made == 1 and not made[1].varies
    for _, item in ipairs(used) do
        local _, average, why = D.paidEach(char, item.key)
        exact, missing = exact and not average, missing or why and why.partial
    end
    char.chains = type(char.chains) == "table" and char.chains or {}
    local chain = chainToJoin(char.chains, char.chainSeq or 0, { op = op, at = at, inputs = used, outputs = made })
    local begun = chain ~= nil
    if not chain then
        char.chainSeq = (char.chainSeq or 0) + 1
        chain = { id = char.chainSeq, op = op, at = at, cost = 0, inputs = {}, outputs = {} }
        char.chains[chain.id] = chain
        char.chains[chain.id - D.CHAINS] = nil
    end
    local held, cost, lost = 0, 0, 0
    for _, item in ipairs(used) do
        local average, deposits = D.takePosition(char, item.key, item.qty)
        item.cost, item.lots = useLots(char, item.key, item.qty, average, chain, at)
        held, cost, lost = held + average, cost + item.cost, lost + deposits
    end
    chain.cost = chain.cost + cost
    local each = exact and (held - lost) / made[1].qty or nil
    if not begun then
        chain.each = each
    elseif chain.each ~= each then
        chain.each = nil -- the crafts of this run cost different amounts
    end
    chain.partial = chain.partial or missing and true or nil
    addItems(chain.inputs, used)
    local weights, total = {}, 0
    for i, o in ipairs(made) do
        weights[i] = (U.finite(o.value) and o.value > 0 and o.value or 1) * o.qty
        total = total + weights[i]
    end
    -- What was paid and the deposits are shared apart, so the rounding of one never eats into the other.
    local paid = held - lost
    local paidLeft, costLeft, lostLeft, products = paid, cost, lost, {}
    for i, o in ipairs(made) do
        local last = i == #made
        local price = last and paidLeft or math.floor(paid * weights[i] / total)
        local share = last and costLeft or math.floor(cost * weights[i] / total)
        local deposits = last and lostLeft or math.floor(lost * weights[i] / total)
        paidLeft, costLeft, lostLeft = paidLeft - price, costLeft - share, lostLeft - deposits
        D.addPosition(
            char,
            o.key,
            o.name,
            o.qty,
            price + deposits,
            "flip",
            nil,
            at,
            nil,
            op,
            chain.id,
            nil,
            nil,
            share,
            nil,
            deposits > 0 and deposits or nil
        )
        products[i] = { key = o.key, name = o.name, qty = o.qty, cost = share }
    end
    addItems(chain.outputs, products)
    logChain(char, chain, at)
    return chain
end

-- What a chain brought so far: { cost, received, lost, left (output units unsold), passed (the cost its
-- products took along into later chains, `next`), profit, done, made (whether it makes an item) }.
-- nil when the chain or its products are not kept.
function D.chainProfit(char, id, lots)
    local chain = id and type(char.chains) == "table" and char.chains[id]
    if not chain then
        return nil
    end
    local out = { cost = chain.cost or 0, received = 0, lost = 0, left = 0, passed = 0, op = chain.op, next = {} }
    out.made = not (chain.outputs and #chain.outputs == 0)
    local found, seen = not out.made, {}
    for _, lot in ipairs(lots or D.lots(char)) do
        if lot.chain == id then
            found = true
            out.received = out.received + (lot.received or 0)
            out.lost = out.lost + (lot.lost or 0)
            out.left = out.left + (lot.left or 0)
            out.passed = out.passed + (lot.convertedCost or 0)
            for _, e in ipairs(lot.events or {}) do
                if e.chain and not seen[e.chain] then
                    seen[e.chain] = true
                    out.next[#out.next + 1] = e.chain
                end
            end
        end
    end
    if not found then
        return nil
    end
    out.profit = out.received + out.passed - out.lost - out.cost
    out.done = out.left <= 0
    return out
end
