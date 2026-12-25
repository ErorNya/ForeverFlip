-- Saved data (SavedVariables ForeverFlipData).
--   settings          language, profit floors, spending share
--   vendor[itemID]    the client's vendor sell price (0 = cannot be sold to a vendor)
--   vendorSeen[itemID] what a merchant really paid: { p = copper each, t = when, c = client price }
--   deSeen[band]      own disenchant results per item band: { n = disenchants, [itemID] = units, got =
--                     { ["itemID:units"] = times }, odd = the same for results outside the item's table }
--   lastScan          time of the last full scan request (one per 15 minutes for the account)
--   markets[scope]    per auction house: history[key] = { scan = {...}, flow = {...} }, stats
--   chars[owner]      per character: positions, journal, pending purchases, listings
local F = ForeverFlip
local U = F.Util
local D = {}
local find, sub = string.find, string.sub
F.Data = D

D.DEFAULTS = {
    language = nil, -- "en" or "uk"; nil follows the game client
    vendorMinProfit = F.Market.THRESHOLDS.vendorMinProfit, -- copper per unit of a vendor deal
    minProfit = F.Market.THRESHOLDS.minProfit, -- copper per resale deal
    minROI = F.Market.THRESHOLDS.minROI, -- resale return on the money spent
    disenchantMaxLoss = F.Market.THRESHOLDS.disenchantMaxLoss, -- chance of a loss of a disenchant deal
    sellMinReturn = 0.05, -- the least a sale of own stock brings over its real cost (price, lost deposits)
    spendShare = 0.8, -- share of the money on hand one deal may use
    -- 0 = automatic from the item's sales (the model's Auto), 1 = 2 h, 2 = 8 h, 3 = 24 h.
    duration = 0,
    autoScan = false, -- full scan every 15 minutes while the auction house is open
    itemShare = 0.3, -- share of the money one item may hold (stock and new resale)
    sniper = false, -- browse for cheap listings between scans
    professionPanel = true, -- cost, profit and what is missing beside the game's profession window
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
    allHideWeak = false, -- Deals, All: resales with fewer than two measured sales intervals are left out
    allMinSure = 0, -- Deals, All: resales below this chance are left out
    allMaxGold = 0, -- Deals, All: gold of the dearest deal shown (0 = no limit)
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
    highlight = true, -- mark deals in the game's Buy tab
    merchantWindow = true, -- a merchant opens on Forever Flip's window; false keeps the game's
    merchantBuyable = false, -- that window lists only what the player can buy now

    disenchant = true, -- disenchant deals (only for a character who knows Disenchant)
    shareReceive = false, -- merge full scans shared by guild and group members
    shareAuto = false, -- send each own full scan to the guild
    rawScans = false, -- keep full scans for the Forever Flip Sync helper (community data)
    shareChannel = true, -- share full scans with every Forever Flip user of the realm (hidden channel)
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
    autoVerify = false, -- check found deals in the background (the best ones first)
    -- false: the auction house is searched only on the player's click. The quick check of the deal
    -- list, the sniper, automatic checks and scans all wait (Deals.holding).
    backgroundSearch = true,
    reviewLeads = true,
    hideUnlearned = false, -- Crafting: leave out recipes the character has not learned
    craftProfitOnly = false, -- Crafting: leave out recipes that bring no profit
    -- The messages chat tab (Log.lua), which already reads a missing value as these.
    logEcho = { error = true }, -- categories also printed to the general chat
    logSound = true, -- a sound for an error
    soundSold = true, -- a coin sound when one of the player's auctions sold
    soundOutbid = true, -- an alarm when another player outbids the player
    mode = "expert",
    tellAuctions = true, -- chat lines: an auction undercut, a cancelled one back in the bags
    uiScalePercent = 100, -- relative to the original, automatically fitted windows
    pixelPerfect = false, -- keep the last manual percentage while matching the display
    reduceMotion = false,
    safeColors = false, -- good and bad in blue and orange instead of green and red
    winterLook = true, -- 25 December to 4 January: snow on the coin and one greeting (Season.lua)
    windowEdgeDock = true, -- allow the main window to tuck behind a screen edge like TSM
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
    { "autoScan", false },
    { "sniper", false },
    { "sniperNoGear", false },
    { "learnBrowsing", true },
    { "backgroundSearch", true },
    { "autoVerify", false },
    { "rawScans", false },
    { "shareReceive", false },
    { "shareAuto", false },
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
-- kept on Scanning, so a choice leaves nothing of the one before it. The rules between the columns:
-- a limit gets looser from Capital guard over Balanced and Opportunity to All Deals; a profile only limits
-- what is worth buying and never turns on a filter that hides the rest (Only deals ready to buy, limited
-- data, no history, below the floor), because on three saved scans those alone left All empty; what a merchant
-- pays is sure, so no profile asks more of a vendor deal than Balanced does, and Vendor hunter asks nothing: it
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
    -- Buying. Above 60% Sure an item needs days of scans, so more than that hides all but a few.
    allReadyOnly       = { false,    false,       false,     false,         false },
    allHideWeak        = { false,    false,       false,     false,         false },
    allMinSure         = { 0.6,      0.45,        0,         0.6,           0.6 },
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
    resetMinSure       = { 0.1,      0.05,        0,         0.3,           0.2 },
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
-- profile. The language, the mode of this visit and whether the chat tab was made stay; My profile goes
-- with the rest.
D.KEPT_SETTINGS = { language = true, logTabMade = true, classicUI = true, look = true, mode = true }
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
--   derived   h.sales (lot-tracked sales: Est./day, Sure, sale prices), h.flow (units that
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

-- Replaces the derived tables of `market` with the rebuilt ones. `shadows`: { [key] = { sales,
-- flow, daySold = { [day] = units }, lots, lotsAt, ... } } for the items the raw scans covered; an
-- item without one keeps its tables, marked legacy (h.sales.legacy: built by older formulas, see
-- M.quality), so no measurement is lost. `info` is kept as market.statsBuilt. The tables replaced
-- are kept in market.statsBackup (one generation). Returns the number of items rebuilt.
function D.commitStats(market, shadows, now, info)
    local backup = { version = tonumber(market.statsVersion) or 0, at = now, items = {}, legacy = {}, localDays = true }
    local built = 0
    for key, h in pairs(market.history) do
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
                local own = type(d) == "table" and D.daySales(d)
                if own then
                    old.s[#old.s + 1] = d.d
                    old.s[#old.s + 1] = own
                end
            end
            if (w.lotsAt or 0) > (h.lotsAt or 0) then
                old.carry = true
                for _, f in ipairs(D.CARRY) do
                    old[f] = h[f]
                    h[f] = w[f]
                end
            end
            backup.items[key] = old
            h.sales, h.flow = w.sales, w.flow
            if h.sales then
                built = built + 1
            end
            for _, d in ipairs(type(h.days) == "table" and h.days or {}) do
                if type(d) == "table" then
                    local _, shared = D.daySales(d)
                    D.setDaySales(d, w.daySold and w.daySold[d.d] or nil, shared)
                end
            end
        end
    end
    market.statsBackup = backup
    market.statsVersion = D.STATS_VERSION
    market.statsBuilt = info or { at = now }
    if market.statsBuilt.items == nil then
        market.statsBuilt.items = built
    end
    market.statsError = nil
    return built
end

-- Puts back the derived tables a rebuild replaced, and keeps that version from being rebuilt again
-- (market.statsHold) until the formulas change once more. False without a backup.
function D.rollbackStats(market)
    local b = type(market) == "table" and market.statsBackup
    if type(b) ~= "table" or type(b.items) ~= "table" then
        return false
    end
    for key, old in pairs(b.items) do
        local h = market.history[key]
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
    for _, key in ipairs(b.legacy or {}) do
        local h = market.history[key]
        if type(h) == "table" and type(h.sales) == "table" then
            h.sales.legacy, h.sales.newPairs = nil, nil
        end
    end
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

-- Compact daily records
-- An item's daily records (h.days) were a table each: 221 026 of them in one player's file, about
-- half of the 176 MB the file took in the game, and the memory collector walked them all every
-- cycle. A list not in use is kept as one string, h.dz, and comes back as the same list on its
-- first read (the history record's metatable): every reader still sees h.days. A record with a
-- field or value this format does not know keeps its list as it is. The string is what is saved:
-- a Forever Flip that knows no dz sees no daily history for the item and keeps the string; the
-- next load of this one joins the two lists (D.openHistories).
D.DAY_KEYS = { "d", "m", "min", "n", "s", "o", "cm", "cmin", "lm", "lmin", "ls", "cs", 1 }
local DAY_INDEX = {}
for i, k in ipairs(D.DAY_KEYS) do
    DAY_INDEX[k] = i
end
D.DZ_VERSION = "1"
-- A list read back is packed again once unused for this long (D.repackStep).
D.REPACK_AFTER = 300
D.historyStats = { decoded = 0, packed = 0 }
local opened = setmetatable({}, { __mode = "k" })
-- Jobs can outlive a page or a frame. Keep the holds off the saved tables and
-- make each release specific to its acquisition, even for two readers of one item.
local holds = setmetatable({}, { __mode = "k" })
function D.acquire(record, owner)
    assert(type(record) == "table" and type(owner) == "string")
    holds[record] = (holds[record] or 0) + 1
    return { record = record, owner = owner }
end

-- Pending posts and review clicks can outlive the selected row. Hold the
-- exact history that supplied the price, even if the player changes houses.
function D.acquireItem(record, owner, scope)
    local market = F.db and F.db.markets[scope]
    local h = market and market.history and market.history[record.key]
    local token = D.acquire(record, owner)
    if type(h) == "table" and h ~= record then
        token.history = D.acquire(h, owner)
    end
    return token
end

function D.held(record)
    return holds[record] ~= nil
end

function D.release(token, owner)
    local record = token.record
    assert(token.owner == owner and record and holds[record], "Mismatched history release")
    if token.history then
        D.release(token.history, owner)
        token.history = nil
    end
    local count = holds[record]
    holds[record] = count > 1 and count - 1 or nil
    token.record = nil
end

local function now()
    return F.Engine and F.Engine.clock and F.Engine.clock() or 0
end

-- Integers as tostring writes them (exact below 1e14, the client's %.14g); fractions with the 4
-- significant digits the logout always kept for an item's estimates (D.round4).
local saveDays, saveCold = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local rounded = {}
-- Numbers the text holds exactly, as already written: the site's price profile has 24 fractions an
-- item, thousandths near 1 under the hours 0-23, so the same few hundred come back for every item.
local exact, exactCount = {}, 0
for v = 0, 99 do
    exact[v] = tostring(v)
end
local function encodeNumber(v, precise, index)
    local saved = exact[v]
    if saved then
        return saved
    end
    if v == math.floor(v) and v > -1e14 and v < 1e14 then
        return tostring(v)
    end
    saved = tostring(D.round4(v))
    if tonumber(saved) ~= v then
        if precise then
            rounded[index] = saved
            return string.format("%.17g", v)
        end
    elseif exactCount < 4096 then
        exact[v], exactCount = saved, exactCount + 1
    end
    return saved
end

-- The codecs run for every record a sweep reads, a repack packs or the logout saves: they write
-- into one reused list and read the string in place, so the only new strings are the numbers and
-- the result (a string a row and a copy of the whole text before each read took most of the 1.2 GB
-- a logout of 34,000 records allocated).
local buffer = {}
local function joined(n)
    local s, saved = table.concat(buffer, "", 1, n)
    if next(rounded) then
        for i, v in pairs(rounded) do
            buffer[i], rounded[i] = v, nil
        end
        saved = table.concat(buffer, "", 1, n)
    end
    for i = n, 1, -1 do
        buffer[i] = nil
    end
    if saved then
        return s, saved
    end
    return s
end

function D.encodeDays(days, precise, prefix)
    if type(days) ~= "table" then
        return nil
    end
    local out, n = buffer, 1
    out[1] = prefix or D.DZ_VERSION .. ":"
    local rows = #days
    for i = prefix and rows or 1, rows do
        local d = days[i]
        local last = 0
        if type(d) == "table" and getmetatable(d) == nil then
            for k, v in pairs(d) do
                local at = DAY_INDEX[k]
                if not at or type(v) ~= "number" or not U.finite(v) then
                    last = -1
                    break
                end
                if at > last then
                    last = at
                end
            end
        else
            last = -1
        end
        if last < 0 then
            joined(n)
            return nil
        end
        if i > 1 then
            n = n + 1
            out[n] = ";"
        end
        for j = 1, last do
            if j > 1 then
                n = n + 1
                out[n] = ","
            end
            local v = d[D.DAY_KEYS[j]]
            if v ~= nil then
                n = n + 1
                out[n] = encodeNumber(v, precise, n)
            end
        end
    end
    if not prefix then
        local count = 0
        for _ in pairs(days) do
            count = count + 1
        end
        if count ~= rows then
            joined(n)
            return nil
        end
    end
    return joined(n)
end

local function decodedDay(pool, index)
    local row = pool and pool[index]
    if row then
        for key in pairs(row) do
            row[key] = nil
        end
        return row
    end
    row = { d = nil, m = nil, min = nil, n = nil, s = nil, lm = nil, lmin = nil, ls = nil }
    if pool then
        pool[index] = row
    end
    return row
end

function D.decodeDays(s, pool)
    if type(s) ~= "string" then
        return nil
    end
    local colon = find(s, ":", 1, true)
    if not colon or sub(s, 1, colon - 1) ~= D.DZ_VERSION then
        return nil
    end
    pool = type(pool) == "table" and pool or nil
    local days = pool and pool.days or {}
    if pool then
        pool.days = days
        for i = #days, 1, -1 do
            days[i] = nil
        end
    end
    local pos, size = colon + 1, #s
    if pos > size then
        return days
    end
    local keys = D.DAY_KEYS
    -- Rows are made with room for the usual fields: grown one field at a time, a table of eight
    -- was allocated four times. Plain finds of "," and ";" instead of a pattern: the daily rows of
    -- every item are read for the Analytics lists and the estimates, and this took 40% less time.
    local d, i = decodedDay(pool, 1), 0
    local semi = find(s, ";", pos, true) or size + 1
    while true do
        local comma = find(s, ",", pos, true)
        local stop = comma and comma < semi and comma or semi
        i = i + 1
        if stop > pos then
            local n, key = tonumber(sub(s, pos, stop - 1)), keys[i]
            if not n or key == nil or n - n ~= 0 then
                return nil
            end
            d[key] = n
        end
        if stop == semi then
            days[#days + 1] = d
            if stop > size then
                return days
            end
            d, i = decodedDay(pool, #days + 1), 0
            semi = find(s, ";", stop + 1, true) or size + 1
        end
        pos = stop + 1
    end
end

-- The other tables of an item kept the same way, together in one string h.z: its sales and flow
-- estimates, its hourly and weekly profiles and the shared and community prices (about 200 000
-- more tables in the same file). Any of them read brings all of them back. The last scan (h.scan)
-- stays a table: an older Forever Flip forgets an item whose scan it cannot see (Scan.stale).
D.COLD_FIELDS = { sales = true, flow = true, hp = true, t = true, shared = true, community = true }

local function hasCold(h)
    for k in pairs(D.COLD_FIELDS) do
        if type(rawget(h, k)) == "table" then
            return true
        end
    end
    return false
end
D.Z_VERSION = "1"

-- The fields a scan or a site pack writes on an item one value at a time, and its last scan. As
-- loose fields each item's table grew to 32 slots, and with the scan table they took 44 MB of a
-- house of 47,000 items besides its 49 MB of packed text. While an item is not used they wait in one
-- string, h.wz, read back as fields when one of them is read or written. Only in memory: the
-- saved file keeps them as fields (D.chunkHistories), so an older Forever Flip reads them as before.
D.WARM_FIELDS = {
    hits = true,
    hr = true,
    lotOwners = true,
    lots = true,
    lotsAt = true,
    lp = true,
    lpAt = true,
    mo = true,
    pending = true,
    pendingAt = true,
    sharedDays = true,
    siteHours = true,
    siteSoldDays = true,
    siteSoldHours = true,
    units = true,
    scan = true,
}
D.WZ_VERSION = "1"

local function hasWarm(h)
    for k in pairs(D.WARM_FIELDS) do
        if rawget(h, k) ~= nil then
            return true
        end
    end
    return false
end

-- A saved history repeats the same field names and scan times thousands of times. Each chunk
-- carries its own spelling for them so a new field needs no change to the reader. Leave the
-- five value tags (n, s, T, F and the opening brace) and the closing brace out of this list.
local letters = "ABCDEGHIJKLMNOPQRSUVWXYZabcdefghijklmopqrtuvwxyz0123456789"
local function shortName(book, v)
    local code = book.codes[v]
    if not code and book.next <= #letters then
        code = sub(letters, book.next, book.next)
        book.next = book.next + 1
        book.codes[v], book.names[code] = code, v
    end
    return code
end

-- A table of numbers, strings, booleans and such tables as one string: n<number>; s<length>:<text>
-- T F, and {key value ...}. Nil for anything else, a table met twice or a metatable.
-- Writes `v` into the reused list after position n (pieces, joined once by D.encodeValue: a long
-- string is copied only into the result). Returns the new position, nil when `v` cannot be kept.
local function encodeValue(v, seen, depth, n, precise, book)
    local out = buffer
    local kind = type(v)
    if kind == "number" then
        if not U.finite(v) then
            return nil
        end
        if book and (v >= 0 and v <= 9 or v >= 1e9 and v < 1e10) and v == math.floor(v) then
            local code = shortName(book, v)
            if code then
                out[n + 1] = code
                return n + 1
            end
        end
        out[n + 1], out[n + 2], out[n + 3] = "n", encodeNumber(v, precise, n + 2), ";"
        return n + 3
    elseif kind == "string" then
        out[n + 1], out[n + 2], out[n + 3], out[n + 4] = "s", tostring(#v), ":", v
        return n + 4
    elseif kind == "boolean" then
        out[n + 1] = v and "T" or "F"
        return n + 1
    elseif kind == "table" then
        local mt = getmetatable(v)
        if seen[v] or depth > 12 or mt ~= nil and not (book and depth == 0 and mt == D.HISTORY_MT) then
            return nil
        end
        seen[v] = true
        n = n + 1
        out[n] = "{"
        local codes = book and book.codes
        for k, x in pairs(v) do
            local code = codes and (codes[k] or type(k) == "string" and #k <= 32 and shortName(book, k))
            if code then
                n = n + 1
                out[n] = code
            else
                n = encodeValue(k, seen, depth + 1, n, precise, book)
            end
            if not n then
                return nil
            end
            -- Most values are whole numbers: written here, without a call for each.
            local number = type(x) == "number" and U.finite(x)
            if number and codes and codes[x] then
                n = n + 1
                out[n] = codes[x]
            elseif number and x > 9 and x < 1e9 and x % 1 == 0 then
                out[n + 1], out[n + 2], out[n + 3] = "n", exact[x] or tostring(x), ";"
                n = n + 3
            else
                n = encodeValue(x, seen, depth + 1, n, precise, book)
                if not n then
                    return nil
                end
            end
        end
        n = n + 1
        out[n] = "}"
        return n
    end
    return nil
end

function D.encodeValue(v, precise, depth, book)
    local n = encodeValue(v, {}, depth or 0, 0, precise, book)
    if not n then
        for k in pairs(rounded) do
            rounded[k] = nil
        end
        local i = 1
        while buffer[i] ~= nil do
            buffer[i] = nil
            i = i + 1
        end
        return nil
    end
    return joined(n)
end

local byte, asNumber, floor = string.byte, tonumber, math.floor
local function decodeValue(s, i, names)
    -- Most string lengths in a history take at most three digits. Read them with
    -- the tag so a login can skip a search and a temporary string per field.
    local tag, a, b, c, d = byte(s, i, i + 4)
    if names and names[tag] ~= nil then
        return names[tag], i + 1
    elseif tag == 110 then -- n
        if b == 59 and a >= 48 and a <= 57 then
            return a - 48, i + 3
        end
        local stop = find(s, ";", i + 1, true)
        local n = stop and asNumber(sub(s, i + 1, stop - 1))
        -- The encoder never writes "nan" or an infinity. A damaged text can, and as a table key "nan"
        -- raised an error that kept the whole saved file from opening.
        if not n or n - n ~= 0 then
            return nil
        end
        return n, stop + 1
    elseif tag == 115 then -- s
        local colon, len
        if b == 58 and a >= 48 and a <= 57 then
            colon, len = i + 2, a - 48
        elseif c == 58 and a >= 48 and a <= 57 and b >= 48 and b <= 57 then
            colon, len = i + 3, 10 * (a - 48) + (b - 48)
        elseif d == 58 and a >= 48 and a <= 57 and b >= 48 and b <= 57 and c >= 48 and c <= 57 then
            colon, len = i + 4, 100 * (a - 48) + 10 * (b - 48) + (c - 48)
        else
            colon = find(s, ":", i + 1, true)
            len = colon and asNumber(sub(s, i + 1, colon - 1))
            if not len or len < 0 or len ~= floor(len) then
                return nil
            end
        end
        if len > #s - colon then
            return nil
        end
        return sub(s, colon + 1, colon + len), colon + len + 1
    elseif tag == 84 then -- T
        return true, i + 1
    elseif tag == 70 then -- F
        return false, i + 1
    elseif tag == 123 then -- {
        local t = {}
        i = i + 1
        while true do
            local field, first, second, third = byte(s, i, i + 3)
            if field == 125 then
                return t, i + 1
            end
            -- Compact chunks use a one-byte field code. Older ones repeat the name.
            local k, x
            if names and names[field] ~= nil then
                k, i = names[field], i + 1
            elseif field == 115 then
                if second == 58 and first >= 48 and first <= 57 then
                    local last = i + 2 + first - 48
                    k, i = sub(s, i + 3, last), last + 1
                elseif third == 58 and first >= 48 and first <= 57 and second >= 48 and second <= 57 then
                    local last = i + 3 + (first - 48) * 10 + (second - 48)
                    k, i = sub(s, i + 4, last), last + 1
                else
                    k, i = decodeValue(s, i, names)
                end
            else
                k, i = decodeValue(s, i, names)
            end
            if k == nil then
                return nil
            end
            x, i = decodeValue(s, i, names)
            if x == nil then
                return nil
            end
            t[k] = x
        end
    end
    return nil
end

D.decodeNamed = decodeValue

function D.decodeValue(s)
    if type(s) ~= "string" then
        return nil
    end
    local v, stop = decodeValue(s, 1)
    if stop ~= #s + 1 then
        return nil
    end
    return v
end

-- A packed string "<version>:<value>" read where it lies, without copying the value's text first:
-- the value, or nil when the version is not `version` or the text is not one value.
function D.decodeTagged(s, version)
    if type(s) ~= "string" then
        return nil
    end
    local colon = s:find(":", 1, true)
    if not colon or (version and s:sub(1, colon - 1) ~= version) then
        return nil
    end
    local v, stop = decodeValue(s, colon + 1)
    if stop ~= #s + 1 then
        return nil
    end
    return v
end

-- Plain numbers as this file writes them: one, and four fractions under whole keys in a row (the
-- hours of a price profile). The strict walk below checks every number of an item's text for each
-- hourly pack, and reading each one as a number was a quarter of it. The row matches in one way only:
-- with "%.?[0-9]*" for its numbers the client would try every split of their digits before giving up.
local ONE_NUMBER = "^n%-?[0-9]+%.?[0-9]*;"
local FOUR_HOURS = "^" .. ("n[0-9]+;n[0-9]+%.[0-9]+;"):rep(4)
-- A longer run of digits may be past what a number holds, so it is read as one.
local PLAIN_DIGITS = 300

-- The index just past the value that starts at i, without building it; nil when malformed.
local function skipValue(s, i, depth)
    local c = s:byte(i)
    if c == 110 then -- "n": a number up to ";"
        if depth then
            local _, last = find(s, ONE_NUMBER, i)
            if last and last - i < PLAIN_DIGITS then
                return last + 1
            end
        end
        local stop = s:find(";", i + 1, true)
        if depth and (not stop or not U.finite(tonumber(sub(s, i + 1, stop - 1)))) then
            return nil
        end
        return stop and stop + 1
    elseif c == 115 then -- "s": length, ":", the text
        local colon = s:find(":", i + 1, true)
        local len = colon and tonumber(s:sub(i + 1, colon - 1))
        if len and len >= 0 and len <= #s - colon and len == math.floor(len) then
            return colon + len + 1
        end
        return nil
    elseif c == 84 or c == 70 then -- "T", "F"
        return i + 1
    elseif c == 123 then -- "{" pairs "}"
        if depth then
            if depth > 12 then
                return nil
            end
            i = i + 1
            local size, value = #s, false -- whether the next is a value, not a key
            local _, last = find(s, FOUR_HOURS, i)
            while last and last - i < PLAIN_DIGITS do
                i = last + 1
                _, last = find(s, FOUR_HOURS, i)
            end
            while true do
                local b, first, second = byte(s, i, i + 2)
                local after
                if b == 110 then
                    _, last = find(s, ONE_NUMBER, i)
                    after = last and last - i < PLAIN_DIGITS and last + 1
                elseif b == 115 then
                    if second == 58 and first >= 48 and first <= 57 and i + first - 46 <= size then
                        after = i + first - 45
                    end
                elseif b == 125 then
                    return not value and i + 1 or nil
                end
                i = after or skipValue(s, i, depth + 1)
                if not i then
                    return nil
                end
                value = not value
            end
        end
        -- Numbers ("n" digits . e + - ";") and "T"/"F" hold no "s" or brace, so one search jumps to
        -- the next string or brace; a string's text is jumped over by its length.
        local nested = 1
        i = i + 1
        while true do
            local at = find(s, "[{}s]", i)
            if not at then
                return nil
            end
            local b = s:byte(at)
            if b == 115 then
                local colon = find(s, ":", at + 1, true)
                local len = colon and tonumber(sub(s, at + 1, colon - 1))
                if not len or len < 0 or len > #s - colon or len ~= math.floor(len) then
                    return nil
                end
                i = colon + len + 1
            elseif b == 123 then
                nested, i = nested + 1, at + 1
            else
                nested, i = nested - 1, at + 1
                if nested == 0 then
                    return i
                end
            end
        end
    end
    return nil
end

-- One field of a packed table "<version>:{...}", decoded alone: the other fields are stepped over
-- unbuilt (an item's hourly profiles are almost half of its packed text, and most reads never
-- look at them). Nil when the field is absent or the text is not such a table.
function D.decodeField(s, version, name)
    if type(s) ~= "string" then
        return nil
    end
    local colon = s:find(":", 1, true)
    if not colon or (version and s:sub(1, colon - 1) ~= version) or s:byte(colon + 1) ~= 123 then
        return nil
    end
    local i = colon + 2
    while s:byte(i) ~= 125 do
        local k
        k, i = decodeValue(s, i)
        if k == nil then
            return nil
        end
        if k == name then
            return (decodeValue(s, i))
        end
        i = skipValue(s, i)
        if not i then
            return nil
        end
    end
    return nil
end

-- Compressed in memory
-- A packed record left unread for D.FREEZE_AFTER seconds keeps its four strings (dz, z, wz, sz)
-- as one Deflate string, h.cz, about half their size. The first use brings back the same four
-- strings, byte for byte; a sweep inside D.reading decompresses into its scratch copy and
-- leaves the record compressed. Only in memory: every logout step works on the record after
-- D.thawAll, so the saved file is written as before. A client without C_EncodingUtil keeps the
-- strings as they are.
D.FREEZE = true
D.FREEZE_AFTER = 900
-- Records below this many bytes of text gain less than a table slot is worth.
D.FREEZE_MIN = 256
-- Kept only when the compressed string is at most this share of the text.
D.FREEZE_RATIO = 0.8
local FROZEN = { "dz", "z", "wz", "sz" }
-- The rounded copies the save writes in place of h.dz and h.z (D.packHistory) go in after them.
local SAVED = { "saveDays", "saveCold" }
local frostSeen = setmetatable({}, { __mode = "k" })
D.historyStats.frozen, D.historyStats.thawed, D.historyStats.thawFailed = 0, 0, 0

local function unfreeze(cz)
    local plain = F.Compat.inflate(cz)
    if type(plain) ~= "string" then
        return nil
    end
    local t, i = {}, 1
    for n = 1, #FROZEN + #SAVED do
        local f = FROZEN[n] or SAVED[n - #FROZEN]
        if sub(plain, i, i) == "-" then
            i = i + 1
        else
            local colon = find(plain, ":", i, true)
            local len = colon and tonumber(sub(plain, i, colon - 1))
            if not len then
                return nil
            end
            t[f] = sub(plain, colon + 1, colon + len)
            i = colon + len + 1
        end
    end
    return i == #plain + 1 and t or nil
end

-- Not read yet
-- Reading every record of a large house at login took half a second of the loading screen and
-- 140 MB, though a session looks at a few hundred of its 50,000. A record of an hz3 chunk
-- (D.chunkHistories) is only a number until its first use: which chunk holds its text, and where.
-- Then its fields are read into that same table, so whoever holds the record keeps it. Inside
-- D.reading they are read into a scratch copy and the record stays unread. Walks over a house see
-- every key and a table, as before; only rawget and pairs on a record need D.thaw first.
-- The strings stay in m.hz3 until their last record is read: a session that ends without the logout
-- steps saves the numbers, which mean nothing to the next one, beside the text they stand for.
local UNREAD, CHUNK_ROOM = {}, 2 ^ 27
local chunks, chunkCount = {}, 0
D.historyStats.read, D.historyStats.peeked = 0, 0

function D.unread(h)
    return type(h) == "table" and getmetatable(h) == UNREAD
end

local function chunkOf(h)
    return chunks[math.floor(rawget(h, 1) / CHUNK_ROOM)]
end

-- The text the records of a chunk lie in, unpacked when first asked for (D.restChunks lets it go).
local function chunkText(c)
    c.used = true
    if not c.text and not c.bad then
        local text = F.Compat.unpackText(sub(c.saved, c.body))
        if text and #text == c.size then
            c.text = text
        else
            c.bad = true
        end
    end
    return c.text
end

-- An unread record's fields as a table of their own; nil when its text cannot be read. The record
-- then stays unread, and its chunk goes back into the save as it came.
local function savedRecord(h)
    local c = chunkOf(h)
    local text = c and chunkText(c)
    local rec = text and D.decodeRecord(text, rawget(h, 1) % CHUNK_ROOM, c.names)
    return rec, c
end

-- Every record of the chunk is read: the save no longer needs its string.
local function closeChunk(c)
    chunks[c.id] = nil
    local list = c.market.hz3
    for i, text in ipairs(type(list) == "table" and list or {}) do
        if text == c.saved then
            table.remove(list, i)
            break
        end
    end
    if list and not list[1] then
        c.market.hz3 = nil
    end
end

local function readRecord(h)
    local rec, c = savedRecord(h)
    if not rec then
        D.historyStats.thawFailed = D.historyStats.thawFailed + 1
        return false
    end
    setmetatable(h, nil)
    h[1] = nil
    for k, v in pairs(rec) do
        -- Something is there already only when an earlier reading failed.
        if h[k] == nil then
            h[k] = v
        end
    end
    setmetatable(h, getmetatable(rec))
    -- Its loose fields are packed by the first idle pass, like those of a record loaded whole.
    opened[h] = opened[rec]
    c.left = c.left - 1
    if c.left == 0 then
        closeChunk(c)
    end
    D.historyStats.read = D.historyStats.read + 1
    return true
end

-- The field names of a chunk that have a letter; once every letter is taken, others are written out.
local function lettered(c)
    local has = c.has
    if not has then
        has = {}
        for _, v in pairs(c.names) do
            has[v] = true
        end
        c.has = has
    end
    return has
end

-- Whether the names of the record's chunk already say it has no field `k`, so a search for a field
-- few records carry does not read a whole house.
local function lacks(h, k)
    local c = chunkOf(h)
    if not c or c.spelled or type(k) ~= "string" or #k > 32 then
        return false
    end
    local has = lettered(c)
    return not (
        has[k]
        or k == "days" and has.dz
        or D.COLD_FIELDS[k] and has.z
        or D.WARM_FIELDS[k] and (has.wz or has.sz)
    )
end

-- Whether an unread record can hold the table `key`. Every import clears the sales of the items
-- the pack does not list, most of a house: one search of a chunk's text tells for all its records
-- which of them have any, and the others need not be read to clear nothing.
local function mayHold(h, key)
    local c = chunkOf(h)
    local text = c and not lacks(h, key) and chunkText(c)
    if not text or lettered(c)[key] then
        return text and true or false
    end
    local found = c.marks and c.marks[key]
    if not found then
        found = {}
        local mark = "s" .. #key .. ":" .. key .. "{"
        local at, hit = c.first, find(text, mark, c.first, true)
        for bytes in string.gmatch((D.decodeNamed(c.saved, c.index)), "\n([0-9]+)\n") do
            local after = at + tonumber(bytes)
            if hit and hit < after then
                found[at] = true
                hit = find(text, mark, after, true)
            end
            at = after
        end
        c.marks = c.marks or {}
        c.marks[key] = found
    end
    return found[rawget(h, 1) % CHUNK_ROOM] or false
end

-- Unpacked texts nobody read a record from since the last call go. The saved string stays.
function D.restChunks()
    for _, c in pairs(chunks) do
        if c.used then
            c.used = false
        elseif c.text ~= c.saved then
            c.text = nil
        end
    end
end

-- The record's four strings back on the record, or all its fields when it was not read yet. False
-- only when h.cz or its text cannot be read; the record then stays as it is, and the next load tries
-- again.
local function thaw(h)
    if getmetatable(h) == UNREAD then
        return readRecord(h)
    end
    local cz = rawget(h, "cz")
    if cz == nil then
        return true
    end
    local t = type(cz) == "string" and unfreeze(cz)
    if not t then
        D.historyStats.thawFailed = D.historyStats.thawFailed + 1
        return false
    end
    for _, f in ipairs(FROZEN) do
        if t[f] ~= nil and rawget(h, f) == nil then
            rawset(h, f, t[f])
        end
    end
    saveDays[h], saveCold[h] = t.saveDays, t.saveCold
    rawset(h, "cz", nil)
    frostSeen[h] = nil
    D.historyStats.thawed = D.historyStats.thawed + 1
    return true
end
D.thaw = thaw

function D.frozen(h)
    return type(h) == "table" and rawget(h, "cz") ~= nil
end

-- Only a record fully packed, not held, with no table of its own.
local function freeze(h)
    if
        not D.FREEZE
        or rawget(h, "cz") ~= nil
        or getmetatable(h) ~= D.HISTORY_MT
        or D.held(h)
        or rawget(h, "days") ~= nil
        or hasCold(h)
        or hasWarm(h)
    then
        return false
    end
    local parts, size = {}, 0
    local saved = { saveDays = saveDays[h], saveCold = saveCold[h] }
    for i = 1, #FROZEN + #SAVED do
        local f = FROZEN[i] or SAVED[i - #FROZEN]
        local s = i <= #FROZEN and rawget(h, f) or saved[f]
        if s ~= nil and type(s) ~= "string" then
            return false
        end
        parts[i] = s and #s .. ":" .. s or "-"
        size = size + (s and #s or 0)
    end
    if size < D.FREEZE_MIN then
        return false
    end
    local plain = table.concat(parts)
    local cz = F.Compat.deflate(plain)
    -- Kept only when it is small enough and reads back exactly.
    if type(cz) ~= "string" or #cz > size * D.FREEZE_RATIO or F.Compat.inflate(cz) ~= plain then
        return false
    end
    for _, f in ipairs(FROZEN) do
        rawset(h, f, nil)
    end
    saveDays[h], saveCold[h] = nil, nil
    rawset(h, "cz", cz)
    D.historyStats.frozen = D.historyStats.frozen + 1
    return true
end

-- Before the logout steps and any walk over every field of the records.
function D.thawAll(db)
    local n = 0
    for _, m in pairs(type(db) == "table" and type(db.markets) == "table" and db.markets or {}) do
        if type(m) == "table" and type(m.history) == "table" then
            for _, h in pairs(m.history) do
                if type(h) == "table" and rawget(h, "cz") ~= nil and thaw(h) then
                    n = n + 1
                end
            end
        end
    end
    return n
end

local function openCold(h)
    thaw(h)
    local z = rawget(h, "z")
    if type(z) ~= "string" then
        return false
    end
    local fields = D.decodeTagged(z, D.Z_VERSION)
    if type(fields) ~= "table" then
        return false
    end
    rawset(h, "z", nil)
    saveCold[h] = nil
    for k, v in pairs(fields) do
        if rawget(h, k) == nil then
            rawset(h, k, v)
        end
    end
    opened[h] = now()
    D.historyStats.decoded = D.historyStats.decoded + 1
    return true
end

local function openDays(h, pool)
    thaw(h)
    local days = D.decodeDays(rawget(h, "dz"), pool)
    if not days then
        return nil
    end
    rawset(h, "dz", nil)
    saveDays[h] = nil
    rawset(h, "days", days)
    opened[h] = now()
    D.historyStats.decoded = D.historyStats.decoded + 1
    return days
end

-- h.wz names its fields and the most common numbers with one letter each, as the saved chunks do:
-- the names spelled out were a third of the text. The letters live only in memory, so one list
-- serves every record; it only grows. The scan is a string of its own (h.sz): a sweep reads it from
-- most items, and reading another field never passes over it.
local warmBook, warmNames = { codes = {}, names = {}, next = 1 }, {}
local function learnCodes(from)
    for i = from, warmBook.next - 1 do
        local code = sub(letters, i, i)
        warmNames[byte(code)] = warmBook.names[code]
    end
end
do
    local names = {}
    for k in pairs(D.WARM_FIELDS) do
        names[#names + 1] = k
    end
    table.sort(names)
    -- The two packed strings share the letters in a saved chunk (D.chunkHistories).
    for _, k in ipairs({ "dz", "z", "at", "market", "above", "was", "wasAt", "low", "recovered" }) do
        names[#names + 1] = k
    end
    for _, k in ipairs(names) do
        shortName(warmBook, k)
    end
    learnCodes(1)
end

-- The fields besides the scan as h.wz and the scan as h.sz; false when one cannot be kept.
local function encodeWarm(warm)
    local scan = warm.scan
    warm.scan = nil
    local from = warmBook.next
    local body = next(warm) ~= nil and D.encodeValue(warm, true, 0, warmBook)
    local fields = next(warm) ~= nil
    local text = scan ~= nil and D.encodeValue(U.namedScan(scan), true, 1, warmBook)
    warm.scan = scan
    learnCodes(from)
    if fields and not body or scan ~= nil and not text then
        return false
    end
    return true, body and D.WZ_VERSION .. ":" .. body or nil, text or nil
end

local function decodeScan(sz)
    if type(sz) ~= "string" then
        return nil
    end
    local v, stop = decodeValue(sz, 1, warmNames)
    return stop == #sz + 1 and v or nil
end

-- A compressed record counts as packed: asking must not bring it back.
local function warmPacked(h)
    return rawget(h, "wz") ~= nil or rawget(h, "sz") ~= nil or rawget(h, "cz") ~= nil
end

local function decodeWarm(wz)
    local start = #D.WZ_VERSION + 2
    if type(wz) ~= "string" or byte(wz, start) ~= 123 then
        return nil
    end
    local v, stop = decodeValue(wz, start, warmNames)
    return stop == #wz + 1 and type(v) == "table" and v or nil
end

-- The index past the value at i, letters included; nil when malformed.
local function skipWarm(wz, i)
    local tag = byte(wz, i)
    if warmNames[tag] ~= nil or tag == 84 or tag == 70 then
        return i + 1
    elseif tag == 110 then
        local stop = find(wz, ";", i + 1, true)
        return stop and stop + 1
    elseif tag == 115 then
        local colon = find(wz, ":", i + 1, true)
        local len = colon and tonumber(sub(wz, i + 1, colon - 1))
        return len and colon + len + 1
    elseif tag == 123 then
        i = i + 1
        while byte(wz, i) ~= 125 do
            i = skipWarm(wz, i)
            i = i and skipWarm(wz, i)
            if not i or i > #wz then
                return nil
            end
        end
        return i + 1
    end
    return nil
end

-- Whether h.wz holds `name`, and its value when `read`: only that field is built.
local function warmField(wz, name, read)
    local want = byte(warmBook.codes[name] or "")
    local i = #D.WZ_VERSION + 3
    while true do
        local tag = byte(wz, i)
        if not tag or tag == 125 or not warmNames[tag] then
            return false
        end
        if tag == want then
            if read then
                return true, (decodeValue(wz, i + 1, warmNames))
            end
            return true
        end
        i = skipWarm(wz, i + 1)
        if not i then
            return false
        end
    end
end

local scratch
local function openWarm(h)
    thaw(h)
    local wz, sz = rawget(h, "wz"), rawget(h, "sz")
    if wz == nil and sz == nil then
        return false
    end
    local fields = wz == nil and {} or decodeWarm(wz)
    local scan
    if sz ~= nil then
        scan = decodeScan(sz)
    end
    if type(fields) ~= "table" or sz ~= nil and scan == nil then
        return false
    end
    rawset(h, "wz", nil)
    rawset(h, "sz", nil)
    if scan ~= nil and rawget(h, "scan") == nil then
        rawset(h, "scan", scan)
    end
    for k, v in pairs(fields) do
        if rawget(h, k) == nil then
            rawset(h, k, v)
        end
    end
    opened[h] = now()
    D.historyStats.warmOpened = D.historyStats.warmOpened + 1
    if scratch and scratch[h] then
        scratch[h].warm = nil
    end
    return true
end
D.historyStats.warmOpened = 0

-- Reading in place
-- Sweeps over every item of a house (the Analytics lists, Between houses, the estimates of similar
-- items, the text of a shared scan) read each record once and leave it. Unpacked for good, the
-- 31,000 records of one house took 250 MB until the repack packed them again minutes later, and
-- the logout spent 12 seconds packing what was still open. Inside D.reading(fn, ...) a packed
-- record's daily rows and other tables are decoded into a scratch copy kept until the outermost
-- call returns; the record keeps its strings. Only for reading: a change made inside a scratch copy
-- is lost (a field set on the record itself, h.sales = s, is kept), and D.openHistory still opens
-- a record for good.
--
-- The copies of the last D.SCRATCH_KEEP records are kept, so a sweep's peak memory stays that of a
-- few records (a sweep reads one record at a time; one read again later is decoded again), and of
-- the other tables only the field asked for is decoded (D.decodeField).
D.SCRATCH_KEEP = 16
local scratchRing, scratchAt, readingDepth = nil, 0, 0
D.historyStats.inPlace = 0

-- The scratch copies of unread records, whole: the last D.SCRATCH_KEEP of them.
local peeks, peekRing, peekAt = {}, {}, 0
local function peek(h)
    local rec = peeks[h]
    if rec == nil then
        rec = savedRecord(h) or false
        peekAt = peekAt % D.SCRATCH_KEEP + 1
        local old = peekRing[peekAt]
        if old then
            peeks[old] = nil
        end
        peeks[h], peekRing[peekAt] = rec, h
        D.historyStats.peeked = D.historyStats.peeked + 1
    end
    return rec or nil
end

function UNREAD.__index(h, k)
    if lacks(h, k) then
        return nil
    elseif readingDepth > 0 then
        local rec = peek(h)
        return rec and rec[k]
    elseif readRecord(h) then
        return h[k]
    end
end

function UNREAD.__newindex(h, k, v)
    if v == nil and lacks(h, k) then
        return
    elseif readRecord(h) then
        h[k] = v
    else
        rawset(h, k, v)
    end
end

-- The keys of a house that begin with `prefix`, in the order a walk that stops early reads least:
-- unread records one saved string after another, since each string is unpacked whole. The larger
-- group, read or unread, comes first, so a sample is not only what the player looked at.
function D.sampleKeys(history, prefix)
    local ready, byChunk, waiting = {}, {}, 0
    for key, h in pairs(history) do
        if type(key) == "string" and sub(key, 1, #prefix) == prefix then
            local c = getmetatable(h) == UNREAD and chunkOf(h)
            if c then
                local list = byChunk[c] or {}
                byChunk[c], waiting = list, waiting + 1
                list[#list + 1] = key
            else
                ready[#ready + 1] = key
            end
        end
    end
    local out = waiting > #ready and {} or ready
    for _, list in pairs(byChunk) do
        for _, key in ipairs(list) do
            out[#out + 1] = key
        end
    end
    if out ~= ready then
        for _, key in ipairs(ready) do
            out[#out + 1] = key
        end
    end
    return out
end

-- What rawget may be asked of: the record, or inside D.reading the scratch copy of an unread one.
-- Nil when it cannot be read.
function D.plainRecord(h)
    if getmetatable(h) ~= UNREAD then
        return h
    elseif readingDepth > 0 then
        return peek(h)
    end
    return readRecord(h) and h or nil
end

-- Only D.borrowDays may recycle day rows. A caller of D.reading can keep even the first row
-- it saw, through the rest of the sweep and after it returns.
local borrowing = false
D.SCRATCH_COOL = 32
D.SCRATCH_POOLS = 96
local pools, poolsIn, poolsOut = {}, 0, 0
local function givePool(pool)
    if not pool or #pool > 90 or poolsIn - poolsOut >= D.SCRATCH_POOLS then
        return
    end
    poolsIn = poolsIn + 1
    pools[poolsIn] = pool
end
local function takePool()
    if poolsIn - poolsOut > D.SCRATCH_COOL then
        poolsOut = poolsOut + 1
        local pool = pools[poolsOut]
        pools[poolsOut] = nil
        return pool
    end
    return {}
end

-- Where the tables of h.z lie: names, where each entry starts (its name) and its value, and where
-- it ends. The text is walked only as far as the table asked for (coldSpan): a merge writes the
-- tables it touched first (joinCold), so the next hourly pack stops after them and never walks an
-- item's sales and flow estimates, most of its text.
local COLD_PREFIX = D.Z_VERSION .. ":{"

-- The site's own tables in the one form D.mergeCommit gives them, before all others: the price with
-- its forecast, then the price profile. One match reads them and says where the rest begins; the
-- walk of coldSpan asks about each of their 28 names and numbers. Nil when the text starts otherwise.
local SITE_TABLES = { "shared", "hp", "community", shared = true, hp = true, community = true }
local NUMBER = "n([0-9.e+-]+);"
local SITE_HEAD = "^"
    .. COLD_PREFIX
    .. "s6:shared{s2:at"
    .. NUMBER
    .. "s4:froms9:communitys5:hours"
    .. NUMBER
    .. "s1:m"
    .. NUMBER
    .. "s3:min"
    .. NUMBER
    .. "s1:n"
    .. NUMBER
    .. "s6:perDay"
    .. NUMBER
    .. "s4:sure"
    .. NUMBER
    .. "}s2:hp{s2:at"
    .. NUMBER
    .. "s1:n"
    .. NUMBER
    .. "s1:fs[0-9]+:([0-9A-Za-z.]+)}()"
local SITE_SALES = "^s9:community{s2:at" .. NUMBER .. "s1:h" .. NUMBER .. "s1:s" .. NUMBER .. "}()"

-- What the head of `text` holds, into `out`: its numbers as text, and where the rest begins.
local function siteHead(text, out)
    local at, hours, m, min, n, perDay, sure, seen, days, factors, rest = text:match(SITE_HEAD)
    out.head = rest ~= nil
    if not rest then
        return false
    end
    out.siteAt, out.hours, out.m, out.min, out.units, out.perDay, out.sure = at, hours, m, min, n, perDay, sure
    out.hpAt, out.hpDays, out.hpFactors = seen, days, factors
    local soldAt, soldHours, sold, after = text:match(SITE_SALES, rest)
    out.soldAt, out.soldHours, out.sold, out.next = soldAt, soldHours, sold, after or rest
    return true
end

-- One table of the head, made anew for each reader. Nil when the head has none.
local function headField(out, k)
    if not out.head then
        return nil
    elseif k == "shared" then
        return {
            at = asNumber(out.siteAt),
            m = asNumber(out.m),
            min = asNumber(out.min),
            n = asNumber(out.units),
            from = "community",
            perDay = asNumber(out.perDay),
            sure = asNumber(out.sure),
            hours = asNumber(out.hours),
        }
    elseif k == "hp" then
        return { at = asNumber(out.hpAt), n = asNumber(out.hpDays), f = out.hpFactors }
    elseif k == "community" and out.soldAt then
        return { at = asNumber(out.soldAt), h = asNumber(out.soldHours), s = asNumber(out.sold) }
    end
end

-- A number of the head as text, or nil when the saved copy would round it (D.round4).
local function headNumber(v)
    if type(v) ~= "number" or not U.finite(v) then
        return nil
    end
    local text = encodeNumber(v, true, 0)
    if rounded[0] then
        rounded[0] = nil
        return nil
    end
    return text
end

local function fieldCount(t)
    local n = 0
    for _ in next, t do
        n = n + 1
    end
    return n
end

-- The head from its numbers as text (`sold`: the units sold with their hours and time, if any).
local function headText(at, hours, m, min, n, perDay, sure, seen, days, factors, soldAt, soldHours, sold)
    return COLD_PREFIX
        .. "s6:shared{s2:atn"
        .. at
        .. ";s4:froms9:communitys5:hoursn"
        .. hours
        .. ";s1:mn"
        .. m
        .. ";s3:minn"
        .. min
        .. ";s1:nn"
        .. n
        .. ";s6:perDayn"
        .. perDay
        .. ";s4:suren"
        .. sure
        .. ";}s2:hp{s2:atn"
        .. seen
        .. ";s1:nn"
        .. days
        .. ";s1:fs"
        .. #factors
        .. ":"
        .. factors
        .. "}"
        .. (sold and "s9:community{s2:atn" .. soldAt .. ";s1:hn" .. soldHours .. ";s1:sn" .. sold .. ";}" or "")
end

-- The head for these three tables, or nil when one holds anything else.
local function writeHead(shared, hp, community)
    if
        type(shared) ~= "table"
        or type(hp) ~= "table"
        or shared.from ~= "community"
        or fieldCount(shared) ~= 8
        or fieldCount(hp) ~= 3
        or type(hp.f) ~= "string"
        or not find(hp.f, "^[0-9A-Za-z.]+$")
        or community ~= nil and (type(community) ~= "table" or fieldCount(community) ~= 3)
    then
        return nil
    end
    local at, hours, m = headNumber(shared.at), headNumber(shared.hours), headNumber(shared.m)
    local min, n, perDay = headNumber(shared.min), headNumber(shared.n), headNumber(shared.perDay)
    local sure, seen, days = headNumber(shared.sure), headNumber(hp.at), headNumber(hp.n)
    if not (at and hours and m and min and n and perDay and sure and seen and days) then
        return nil
    end
    local soldAt, soldHours, sold
    if community then
        soldAt, soldHours, sold = headNumber(community.at), headNumber(community.h), headNumber(community.s)
        if not (soldAt and soldHours and sold) then
            return nil
        end
    end
    return headText(at, hours, m, min, n, perDay, sure, seen, days, hp.f, soldAt, soldHours, sold)
end

local function splitCold(z, out)
    if type(z) ~= "string" or sub(z, 1, #COLD_PREFIX) ~= COLD_PREFIX or z:byte(#z) ~= 125 then
        out.text = nil
        return false
    end
    out.n, out.text, out.next = 0, z, #COLD_PREFIX + 1
    siteHead(z, out)
    return true
end

-- The entry of the table `name` (written "s2:hp") after the head, or false when there is none. Nil
-- when the text walked is not whole values, or names a table twice.
local function coldSpan(out, name)
    local z, n = out.text, out.n
    local size, entry = #z, false
    -- With its brace: every price of the site says from = "community", the name of a table too.
    local opening = name .. "{"
    for i = 1, n do
        if out.name[i] == name then
            return i
        end
    end
    -- A name found nowhere in the rest is not there; one found may be inside another table's text.
    while out.next < size and find(z, opening, out.next, true) do
        local i = out.next
        local at = skipValue(z, i, 1)
        local stop = at and skipValue(z, at, 1)
        if not stop or stop > size then
            return nil
        end
        local found = sub(z, i, at - 1)
        for j = 1, n do
            if out.name[j] == found then
                return nil
            end
        end
        n = n + 1
        out.name[n], out.first[n], out.at[n], out.last[n] = found, i, at, stop - 1
        out.n, out.next = n, stop
        if found == name then
            entry = n
        end
    end
    return entry
end
local function newSpans()
    return { n = 0, next = 0, name = {}, first = {}, at = {}, last = {} }
end
local spans, savedSpans, pieces, savedPieces = newSpans(), newSpans(), {}, {}

local function replaceCold(z, name, value)
    local prefix = D.Z_VERSION .. ":{"
    if sub(z, 1, #prefix) ~= prefix or z:byte(#z) ~= 125 then
        return nil
    end
    local i, first, after = #prefix + 1
    while i < #z do
        local at = skipValue(z, i, 1)
        local stop = at and skipValue(z, at, 1)
        if not stop or stop > #z then
            return nil
        end
        if at - i == #name and sub(z, i, at - 1) == name then
            if first then
                return nil
            end
            first, after = i, stop
        end
        i = stop
    end
    if not first then
        return value and sub(z, 1, -2) .. name .. value .. "}" or z
    end
    if not value then
        return sub(z, 1, first - 1) .. sub(z, after)
    end
    local at = first + #name
    if after - at == #value and find(z, value, at, true) == at then
        return z
    end
    return sub(z, 1, at - 1) .. value .. sub(z, after)
end

function D.setCold(h, key, value)
    if type(h) ~= "table" or not D.COLD_FIELDS[key] or value ~= nil and type(value) ~= "table" then
        return false
    end
    if value == nil and getmetatable(h) == UNREAD and not mayHold(h, key) then
        return true
    end
    if not thaw(h) then
        return false
    end
    local z = rawget(h, "z")
    local current = rawget(h, key)
    -- Clearing a field the text does not hold: every item without sales at every hourly import.
    -- Without its name and brace anywhere in the text, the table is certainly not there.
    if
        value == nil
        and current == nil
        and type(z) == "string"
        and not find(z, "s" .. #key .. ":" .. key .. "{", 1, true)
    then
        return true
    end
    frostSeen[h] = nil
    if z == nil and not value and current == nil then
        return true
    end
    local body, saved
    if value then
        body, saved = D.encodeValue(value, true, 1)
        if not body then
            return false
        end
    end
    if z == nil then
        rawset(h, key, value)
    else
        if type(z) ~= "string" then
            return false
        end
        local name = "s" .. #key .. ":" .. key
        local updated = replaceCold(z, name, body)
        if not updated then
            return false
        end
        local previous, roundedZ = saveCold[h]
        if previous or saved then
            roundedZ = replaceCold(previous or z, name, saved or body)
            if not roundedZ then
                return false
            end
            saveCold[h] = roundedZ ~= updated and roundedZ or nil
        end
        if updated == z and current == nil then
            return true
        end
        rawset(h, "z", updated)
        if current ~= nil then
            rawset(h, key, nil)
        end
    end
    if scratch and scratch[h] then
        scratch[h].cold[key] = nil
    end
    return true
end

-- Merging an hourly site pack into a packed record without reading its month back
-- The pack's hours since the last one change only the record's newest daily row and a few of its
-- other tables (shared, hp, t). Reading every record back and packing it again took 20 seconds of a
-- login and 700 MB of short-lived tables for three hours of prices. D.mergeView gives a stand-in
-- for the record: `days` holds the newest row alone (or none, for a new day), the other tables are
-- decoded one by one when read, and every other field reads and writes the record itself.
-- D.mergeCommit writes the row and the tables back into the packed text. Nil when the record is
-- not packed as this expects, or holds a row newer than the pack's day: the caller then merges into
-- the record as before.
-- The first pack after midnight UTC changes the rows of the days since the last one as well
-- (`back` days), and a new row pushes the oldest out of a full record: D.mergeTrim reads that one
-- alone and moves its sales into the month's rings.
local views, viewStarts = setmetatable({}, { __mode = "k" }), {}
local COLD_NAME, COLD_KEY = {}, {}
for name in pairs(D.COLD_FIELDS) do
    COLD_NAME[name] = "s" .. #name .. ":" .. name
    COLD_KEY[COLD_NAME[name]] = name
end

-- False when a table in `cold` cannot be told apart in the text.
local function locateCold(out, cold)
    for k in pairs(cold) do
        if coldSpan(out, COLD_NAME[k]) == nil then
            return false
        end
    end
    return true
end

-- The text of the tables not in `cold`: the ones walked past, then the rest as one piece.
local function keepCold(from, cold, out, count)
    local text = from.text
    for i = 1, from.n do
        if not cold[COLD_KEY[from.name[i]]] then
            count = count + 1
            out[count] = sub(text, from.first[i], from.last[i])
        end
    end
    if from.next < #text then
        count = count + 1
        out[count] = sub(text, from.next, -2)
    end
    return count
end

-- h.z with the tables the merge touched (`cold`) written anew, before the text of the others, and
-- the same for its rounded copy. False when no table is left, nil when it cannot be written so.
local function joinCold(h, v, cold)
    local z, previous = rawget(h, "z"), saveCold[h]
    if
        hasCold(h)
        or z ~= nil and spans.text ~= z and not splitCold(z, spans)
        or previous and savedSpans.text ~= previous and not splitCold(previous, savedSpans)
    then
        return nil
    end
    -- The head is written whole: what the merge left alone in it goes in again.
    if z ~= nil and spans.head then
        for _, k in ipairs(SITE_TABLES) do
            local value = not cold[k] and headField(spans, k)
            if value then
                cold[k] = true
                rawset(v, k, value)
            end
        end
    end
    if z ~= nil and not locateCold(spans, cold) or previous and not locateCold(savedSpans, cold) then
        return nil
    end
    local n, m, differs = 1, 1, previous ~= nil
    local head = cold.shared and cold.hp and writeHead(rawget(v, "shared"), rawget(v, "hp"), rawget(v, "community"))
    pieces[1], savedPieces[1] = head or COLD_PREFIX, head or COLD_PREFIX
    local written = true
    for k in pairs(cold) do
        local value = not (head and SITE_TABLES[k]) and rawget(v, k)
        if type(value) == "table" then
            local body, saved = D.encodeValue(value, true, 1)
            if not body then
                written = false
                break
            end
            n, m, differs = n + 2, m + 2, differs or saved ~= nil
            pieces[n - 1], pieces[n] = COLD_NAME[k], body
            savedPieces[m - 1], savedPieces[m] = COLD_NAME[k], saved or body
        end
    end
    if z ~= nil then
        n = keepCold(spans, cold, pieces, n)
        m = keepCold(previous and savedSpans or spans, cold, savedPieces, m)
    end
    local text, saved
    if written and (head or n > 1) then
        text = table.concat(pieces, "", 1, n) .. "}"
        saved = differs and table.concat(savedPieces, "", 1, m) .. "}" or nil
    end
    for i = 1, math.max(#pieces, #savedPieces) do
        pieces[i], savedPieces[i] = nil, nil
    end
    if not written then
        return nil
    end
    return text or false, saved ~= text and saved or nil
end

local viewMeta = {
    __index = function(v, k)
        local s = views[v]
        if D.COLD_FIELDS[k] then
            local z, value = rawget(s.h, "z"), nil
            if z ~= nil then
                local entry
                if spans.text == z or splitCold(z, spans) then
                    value = headField(spans, k)
                    entry = value ~= nil or coldSpan(spans, COLD_NAME[k])
                end
                if entry == true then
                    s.cold[k] = true
                    rawset(v, k, value)
                    return value
                elseif entry then
                    value = decodeValue(z, spans.at[entry])
                elseif entry == nil then
                    value = D.decodeField(z, D.Z_VERSION, k)
                end
            end
            s.cold[k] = true
            rawset(v, k, value)
            return value
        end
        return s.h[k]
    end,
    __newindex = function(v, k, value)
        local s = views[v]
        if D.COLD_FIELDS[k] then
            s.cold[k] = true
            rawset(v, k, value)
        else
            s.h[k] = value
        end
    end,
}

function D.mergeView(h, day, back)
    if type(h) ~= "table" or D.held(h) or not thaw(h) or getmetatable(h) ~= D.HISTORY_MT then
        return nil
    end
    local text, z = rawget(h, "dz"), rawget(h, "z")
    local head = #D.DZ_VERSION + 2
    if
        type(text) ~= "string"
        or sub(text, 1, head - 1) ~= D.DZ_VERSION .. ":"
        or rawget(h, "days") ~= nil
        or saveDays[h]
        or z ~= nil and type(z) ~= "string"
        or hasCold(h)
    then
        return nil
    end
    -- Most packs come within the day of the one before: then only the newest row can change.
    local newest = (back or 0) == 0 and text:match("^.*();")
    local last = newest and tonumber(text:match("^([0-9]+)", newest + 1))
    if newest and not last or last and last > day then
        return nil
    elseif last then
        local v, s = { days = {} }, { h = h, text = text, cold = {}, dropped = 0 }
        if last == day then
            s.tail = D.DZ_VERSION .. ":" .. sub(text, newest + 1)
            v.days = D.decodeDays(s.tail)
            if not v.days or #v.days ~= 1 then
                return nil
            end
        end
        s.prefix = last == day and sub(text, 1, newest - 1) or text
        views[v] = s
        return setmetatable(v, viewMeta)
    end
    -- Where each row starts; the rows from `keep` on are the ones the pack can change.
    local starts, rows = viewStarts, 0
    if #text >= head then
        local at = head - 1
        while at do
            rows = rows + 1
            starts[rows] = at + 1
            at = find(text, ";", at + 1, true)
        end
    end
    local keep = rows + 1
    while keep > 1 do
        local d = tonumber(text:match("^([0-9]+)", starts[keep - 1]))
        if not d or keep == rows + 1 and d > day then
            return nil
        elseif d < day - (back or 0) then
            break
        end
        keep = keep - 1
    end
    local v, s = {}, { h = h, text = text, cold = {}, rows = keep - 1, dropped = 0 }
    v.days = {}
    if keep <= rows then
        s.tail = D.DZ_VERSION .. ":" .. sub(text, starts[keep])
        v.days = D.decodeDays(s.tail)
        if not v.days or #v.days ~= rows - keep + 1 then
            return nil
        end
    end
    if keep > 1 then
        s.prefix = keep <= rows and sub(text, 1, starts[keep] - 2) or text
    end
    views[v] = s
    return setmetatable(v, viewMeta)
end

-- The usual row of a site pack, without the stand-in: the pack before left the item's text in the
-- form above. Then only the rows of the days since (`back`), the head and the timing table change.
-- Gives the head's numbers as text, `days` with those rows (reused, for S.mergeDay) and `t`. Nil for
-- any other record: it goes through D.mergeView.
local hourly, hourRows, dayMarks = newSpans(), {}, {}
local function dayMark(day)
    local mark = dayMarks[day]
    if not mark then
        mark = ";" .. day .. ","
        dayMarks[day] = mark
    end
    return mark
end

-- Where the rest of a packed text begins, after the timing table when it follows the head.
local function afterTiming(text, out)
    if find(text, "s1:t{", out.next, true) ~= out.next then
        return nil
    end
    return skipValue(text, out.next + 4, 1)
end

function D.hourOpen(h, day, back)
    if type(h) ~= "table" or scratch or D.held(h) or not thaw(h) or getmetatable(h) ~= D.HISTORY_MT then
        return nil
    end
    local text, z, previous = rawget(h, "dz"), rawget(h, "z"), saveCold[h]
    if
        type(text) ~= "string"
        or rawget(h, "days") ~= nil
        or saveDays[h]
        or not splitCold(z, hourly)
        or not hourly.head
        or hasCold(h)
    then
        return nil
    end
    local first, before = #D.DZ_VERSION + 2, nil
    if sub(text, first, first + #dayMark(day - back) - 2) ~= sub(dayMark(day - back), 2) then
        for d = day - back, day do
            before = find(text, dayMark(d), first, true)
            if before then
                break
            end
        end
        before = before or #text + 1
    end
    local tail = before and D.DZ_VERSION .. ":" .. sub(text, before + 1) or text
    local days = D.decodeDays(tail, hourRows)
    -- A later day than the pack's, or a last row this cannot place, is for the plain merge.
    local newest = days and (days[#days] or D.decodeDays(D.DZ_VERSION .. ":" .. text:match("[^:;]*$")))
    newest = newest and (newest.d or newest[1] and newest[1].d)
    if not newest or newest > day or #days == 0 and newest >= day - back then
        return nil
    end
    hourly.t, hourly.saved = nil, nil
    if find(z, "s1:t{", hourly.next, true) then
        local stop = afterTiming(z, hourly)
        if not stop then
            return nil
        end
        hourly.t = decodeValue(z, hourly.next + 4)
        hourly.next = stop
    end
    if previous then
        local rest = splitCold(previous, savedSpans) and savedSpans.head and savedSpans.next
        rest = rest and hourly.t and afterTiming(previous, savedSpans) or rest
        if not rest then
            return nil
        end
        hourly.saved = sub(previous, rest)
        savedSpans.text = nil
    end
    hourly.record, hourly.days = h, days
    hourly.dayText, hourly.before, hourly.tail = text, before, tail
    return hourly
end

-- The price of `open` (D.hourOpen) at `at` with the pack's forecast and profile, and its days and
-- timing as the caller merged them. `sale`: the item's units sold and their hours, false for none,
-- nil to keep those it has. False when a number does not fit: nothing is written then.
function D.hourWrite(open, at, m, min, n, forecast, profile, sale, limit)
    local h, days = open.record, open.days
    local seen, price, low, units = headNumber(at), headNumber(m), headNumber(min), headNumber(n)
    local perDay, sure, hours = headNumber(forecast.perDay), headNumber(forecast.sure), headNumber(forecast.hours)
    local counted = headNumber(profile.n)
    if not (seen and price and low and units and perDay and sure and hours and counted) then
        return false
    end
    local soldAt, soldHours, sold = open.soldAt, open.soldHours, open.sold
    if sale then
        soldAt, soldHours, sold = seen, headNumber(sale.h), headNumber(sale.s)
        if not (soldHours and sold) then
            return false
        end
    elseif sale == false then
        sold = nil
    end
    for _, d in ipairs(days) do
        U.dayPack(d)
    end
    local rows, savedRows = D.encodeDays(days, true)
    if not rows or savedRows then
        return false
    end
    local rest, savedRest = sub(open.text, open.next), open.saved
    if open.t then
        local body, savedBody = D.encodeValue(open.t, true, 1)
        if not body then
            return false
        end
        if savedBody or savedRest then
            savedRest = "s1:t" .. (savedBody or body) .. (savedRest or rest)
        end
        rest = "s1:t" .. body .. rest
    end
    if rows ~= open.tail then
        local older = open.before and sub(open.dayText, 1, open.before - 1)
        if older and #days > 0 then
            -- A new day pushes the oldest out of a full record (D.mergeTrim).
            local count, mark = 1, find(older, ";", 1, true)
            while mark do
                count, mark = count + 1, find(older, ";", mark + 1, true)
            end
            while older and count + #days > limit do
                local stop = find(older, ";", 1, true)
                local old = D.decodeDays(stop and sub(older, 1, stop - 1) or older)
                older = stop and D.DZ_VERSION .. ":" .. sub(older, stop + 1) or nil
                count = count - 1
                if old and old[1] then
                    F.Market.retireDay(h, old[1], days[#days])
                end
            end
            rows = older and older .. ";" .. sub(rows, #D.DZ_VERSION + 2) or rows
        end
        rawset(h, "dz", rows)
    end
    local head =
        headText(seen, hours, price, low, units, perDay, sure, seen, counted, profile.f, soldAt, soldHours, sold)
    local text, saved = head .. rest, savedRest and head .. savedRest
    rawset(h, "z", text)
    saveCold[h] = saved ~= text and saved or nil
    frostSeen[h] = nil
    return true
end

-- Market.trimDays for a record or its stand-in, whose older rows are still text.
function D.mergeTrim(h, limit)
    local s, days = views[h], h.days
    if s and not s.rows then
        -- Counted only here: a view of the newest row alone rarely gets another one.
        local at = 1
        s.rows = 0
        repeat
            s.rows = s.rows + 1
            at = find(s.prefix, ";", at, true)
            at = at and at + 1
        until not at
    end
    while s and s.rows > 0 and s.rows + #days > limit do
        local head = #D.DZ_VERSION + 2
        local stop = find(s.prefix, ";", head, true)
        local old = D.decodeDays(stop and sub(s.prefix, 1, stop - 1) or s.prefix)
        s.prefix = stop and sub(s.prefix, 1, head - 1) .. sub(s.prefix, stop + 1) or nil
        s.rows, s.dropped = s.rows - 1, s.dropped + 1
        if old and old[1] then
            F.Market.retireDay(h, old[1], days[#days])
        end
    end
    F.Market.trimDays(h, limit)
end

-- False when something could not be written back: the record is then read back and the view's
-- values set on it, so nothing merged is lost.
function D.mergeCommit(v)
    local s = views[v]
    if not s then
        return false
    end
    views[v] = nil
    local h, days = s.h, rawget(v, "days")
    local ok = rawget(h, "dz") == s.text and rawget(h, "days") == nil and type(days) == "table"
    if ok and #days > 0 then
        for _, d in ipairs(days) do
            if type(d) == "table" and d[1] == nil then
                U.dayPack(d)
            end
        end
        local packed, saved = D.encodeDays(days, true)
        if packed and packed == s.tail and not saved and s.dropped == 0 then
            -- The price, the cheapest and the units sold are what the row already said.
            saveDays[h] = nil
        elseif packed then
            local head = #D.DZ_VERSION + 2
            rawset(h, "dz", s.prefix and s.prefix .. ";" .. sub(packed, head) or packed)
            saveDays[h] = saved and (s.prefix and s.prefix .. ";" .. sub(saved, head) or saved) or nil
        else
            ok = false
        end
    end
    if not ok then
        -- Joined by day as a load joins two lists (D.openHistories).
        local own = D.ownDays(h)
        if own then
            for _ = 1, s.dropped do
                table.remove(own, 1)
            end
            for _, d in ipairs(type(days) == "table" and days or {}) do
                local found
                for i, row in ipairs(own) do
                    if row.d == d.d then
                        own[i], found = d, true
                    end
                end
                if not found then
                    own[#own + 1] = d
                    table.sort(own, function(a, b)
                        return (tonumber(a.d) or 0) < (tonumber(b.d) or 0)
                    end)
                end
            end
        end
    end
    if next(s.cold) then
        local text, saved = joinCold(h, v, s.cold)
        if text then
            rawset(h, "z", text)
            saveCold[h] = saved
        elseif text == false then
            rawset(h, "z", nil)
            saveCold[h] = nil
        else
            -- A field this format cannot write: read the record back and set the values on it.
            ok = false
            openCold(h)
            for k in pairs(s.cold) do
                rawset(h, k, rawget(v, k))
            end
        end
        if scratch and scratch[h] then
            scratch[h].cold = {}
        end
    end
    frostSeen[h] = nil
    return ok
end

function D.scratchSize()
    return scratchRing and #scratchRing or 0
end

local function scratchOf(h)
    if not scratch then
        scratch, scratchRing, scratchAt = {}, {}, 0
    end
    local s = scratch[h]
    local hit = s ~= nil
    if not s then
        s = { cold = {} }
        scratchAt = scratchAt % D.SCRATCH_KEEP + 1
        local old = scratchRing[scratchAt]
        if old then
            givePool(scratch[old] and scratch[old].pool)
            scratch[old] = nil
        end
        scratch[h], scratchRing[scratchAt] = s, h
    end
    if F.db and F.db.settings and F.db.settings.dev and F.Log.dev() then
        local at = now()
        F.Log.cache("decoder", hit, #scratchRing, s.readAt and at - s.readAt)
        s.readAt = s.readAt or at
    end
    return s
end

-- A packed string of `h` inside D.reading: a compressed record is decompressed into its scratch
-- copy once and stays compressed. Any read in place counts as a use for D.FREEZE_AFTER.
local function packedField(h, f)
    local cz = rawget(h, "cz")
    if cz == nil then
        frostSeen[h] = nil
        return rawget(h, f)
    end
    local s = scratchOf(h)
    local t = s.thawed
    if t == nil then
        t = unfreeze(cz) or false
        s.thawed = t
    end
    return t and t[f] or nil
end

local function counted(s)
    if not s.counted then
        s.counted = true
        D.historyStats.inPlace = D.historyStats.inPlace + 1
    end
end

local function readDays(h)
    local s = scratchOf(h)
    local borrow = borrowing and readingDepth == 1
    if s.days == nil then
        local pool = borrow and takePool() or nil
        s.days = D.decodeDays(packedField(h, "dz"), pool) or false
        if s.days then
            s.pool = pool
            counted(s)
        else
            givePool(pool)
        end
    elseif not borrow then
        -- A nested ordinary reader may return a list or just one of its rows.
        s.pool = nil
    end
    return s.days or nil
end

local absent = {}
local function readCold(h, k)
    local s = scratchOf(h)
    local v = s.cold[k]
    if v == nil then
        v = D.decodeField(packedField(h, "z"), D.Z_VERSION, k)
        if v ~= nil then
            counted(s)
        else
            v = absent
        end
        s.cold[k] = v
    end
    if v ~= absent then
        return v
    end
    return nil
end

-- Inside D.reading a field is decoded alone into the scratch copy, as the other tables are.
local function readWarm(h, k)
    local s = scratchOf(h)
    local warm = s.warm
    if not warm then
        warm = {}
        s.warm = warm
    end
    local v = warm[k]
    if v == nil then
        local value
        if k == "scan" then
            value = decodeScan(packedField(h, "sz"))
        else
            local wz = packedField(h, "wz")
            value = wz and select(2, warmField(wz, k, true))
        end
        v = value
        if v == nil then
            v = absent
        end
        warm[k] = v
    end
    if v ~= absent then
        return v
    end
    return nil
end

-- Tooltips can call back into the addon while a price is being read.
-- A nested tooltip must never release the outer tooltip's history.
local readerHolds = {}
function D.holdRead(record)
    if readingDepth > 0 and type(record) == "table" and not readerHolds[readingDepth] then
        readerHolds[readingDepth] = D.acquire(record, "reader")
    end
end

local function reading(ok, ...)
    local token = readerHolds[readingDepth]
    if token then
        readerHolds[readingDepth] = nil
        D.release(token, "reader")
    end
    readingDepth = readingDepth - 1
    if readingDepth == 0 then
        if scratch then
            for _, s in pairs(scratch) do
                givePool(s.pool)
            end
        end
        scratch, scratchRing, borrowing = nil, nil, false
        if peekAt > 0 then
            peeks, peekRing, peekAt = {}, {}, 0
        end
    end
    if not ok then
        error((...), 0)
    end
    return ...
end

function D.reading(fn, ...)
    readingDepth = readingDepth + 1
    return reading(pcall(fn, ...))
end

-- Only for a sweep that finishes with each record's days before reading the next record.
-- Keep scalar results only. A nested reader always gets the ordinary lifetime.
function D.borrowDays(fn, ...)
    if readingDepth == 0 then
        borrowing = true
    end
    return D.reading(fn, ...)
end

D.HISTORY_MT = {
    __index = function(h, k)
        local packed = rawget
        if rawget(h, "cz") ~= nil and (k == "days" or D.COLD_FIELDS[k] or D.WARM_FIELDS[k]) then
            if readingDepth > 0 then
                packed = packedField
            else
                thaw(h)
            end
        end
        if k == "days" then
            if readingDepth > 0 then
                return readDays(h)
            end
            return openDays(h)
        end
        if D.COLD_FIELDS[k] then
            if readingDepth > 0 then
                return readCold(h, k)
            end
            if openCold(h) then
                return rawget(h, k)
            end
        end
        if D.WARM_FIELDS[k] then
            if k == "scan" then
                if packed(h, "sz") == nil then
                    return nil
                end
            else
                local wz = packed(h, "wz")
                if not wz or not warmField(wz, k) then
                    return nil
                end
            end
            if readingDepth > 0 then
                return readWarm(h, k)
            end
            if openWarm(h) then
                return rawget(h, k)
            end
        end
        return nil
    end,
    -- Runs only for a field the record does not hold: one of the packed fields is read back first,
    -- so a field is never both in h.wz or h.sz and on the record.
    __newindex = function(h, k, v)
        if rawget(h, "cz") ~= nil then
            thaw(h)
        end
        frostSeen[h] = nil
        if D.WARM_FIELDS[k] and warmPacked(h) then
            openWarm(h)
        end
        rawset(h, k, v)
    end,
}

-- The record's own daily rows, read back for good also inside D.reading: for a change to them.
function D.ownDays(h)
    if type(h) ~= "table" then
        return nil
    end
    thaw(h)
    if rawget(h, "days") == nil and getmetatable(h) == D.HISTORY_MT then
        openDays(h)
    end
    return rawget(h, "days")
end

-- Every packed part of `h` back as tables (before a walk over all of its fields), also inside
-- D.reading: whoever asks for this means to change the record.
function D.openHistory(h)
    if type(h) == "table" and thaw(h) and getmetatable(h) == D.HISTORY_MT then
        openDays(h)
        openCold(h)
        openWarm(h)
    end
    return h
end

function D.scanDayPrefix(h, day, limit, pool)
    thaw(h)
    local text = rawget(h, "dz")
    if not text or saveDays[h] or rawget(h, "days") or getmetatable(h) ~= D.HISTORY_MT then
        return
    end
    local days = openDays(h, pool)
    local n = days and #days or 0
    if n == 0 then
        return
    end
    if days[n].d == day then
        local last = n > 1 and text:match("^.*();")
        return last and sub(text, 1, last - 1) or nil
    end
    if n < limit then
        return text
    end
    if limit > 1 then
        local start = #D.DZ_VERSION + 2
        for _ = limit, n do
            start = find(text, ";", start, true) + 1
        end
        return D.DZ_VERSION .. ":" .. sub(text, start)
    end
end

-- Packs the daily records of `h` into h.dz and its other tables into h.z. False when nothing was
-- packed (none, or a field this format does not know: that part stays as it is). `daysOnly`: the
-- other tables stay open for a later call (Scan.packLoose).
function D.packHistory(h, precise, prefix, daysOnly)
    if type(h) ~= "table" or precise and D.held(h) then
        return false
    end
    local mt = getmetatable(h)
    if mt ~= nil and mt ~= D.HISTORY_MT then
        return false
    end
    if not thaw(h) then
        return false
    end
    local done = false
    if not precise then
        local scan = rawget(h, "scan")
        if scan then
            rawset(h, "scan", U.namedScan(scan))
        end
        if saveDays[h] then
            rawset(h, "dz", saveDays[h])
            saveDays[h] = nil
        end
        if saveCold[h] then
            rawset(h, "z", saveCold[h])
            saveCold[h] = nil
        end
    end
    local days = rawget(h, "days")
    local packedDays, savedDays
    -- If both survived login, this build could not read the packed days. Keep them
    -- alongside any new observations so a later build can still join the two lists.
    if type(days) == "table" and rawget(h, "dz") == nil then
        -- One-source days lose their duplicate price pair first, as they always did at logout.
        for i = prefix and #days or 1, #days do
            local d = days[i]
            if type(d) == "table" and d[1] == nil then
                U.dayPack(d)
            end
        end
        -- Commit both parts only after the cold encoder has returned. An error
        -- there must never leave dz without a reader on a plain history.
        packedDays, savedDays = D.encodeDays(days, precise, prefix)
    end
    if not daysOnly and rawget(h, "z") == nil then
        local cold, any = {}, false
        for k in pairs(D.COLD_FIELDS) do
            local v = rawget(h, k)
            if type(v) == "table" then
                cold[k], any = v, true
            end
        end
        local body, saved
        if any then
            body, saved = D.encodeValue(cold, precise)
        end
        if body then
            rawset(h, "z", D.Z_VERSION .. ":" .. body)
            if saved then
                saveCold[h] = D.Z_VERSION .. ":" .. saved
            end
            for k in pairs(cold) do
                rawset(h, k, nil)
            end
            done = true
        end
    end
    if packedDays then
        rawset(h, "dz", packedDays)
        rawset(h, "days", nil)
        if savedDays then
            saveDays[h] = savedDays
        end
        done = true
    end
    if done then
        setmetatable(h, D.HISTORY_MT)
        opened[h] = nil
        D.historyStats.packed = D.historyStats.packed + 1
    end
    return done
end

-- The loose fields of an idle record into h.wz (D.WARM_FIELDS), exactly: they are read again in play.
local function packWarm(h)
    if D.held(h) or warmPacked(h) then
        return false
    end
    local mt = getmetatable(h)
    if mt ~= nil and mt ~= D.HISTORY_MT then
        return false
    end
    local warm, any = {}, false
    for k in pairs(D.WARM_FIELDS) do
        local v = rawget(h, k)
        if v ~= nil then
            if type(v) == "table" and k ~= "scan" then
                return false
            end
            warm[k], any = v, true
        end
    end
    if not any then
        return false
    end
    local ok, wz, sz = encodeWarm(warm)
    if not ok then
        return false
    end
    rawset(h, "wz", wz)
    rawset(h, "sz", sz)
    for k in pairs(warm) do
        rawset(h, k, nil)
    end
    setmetatable(h, D.HISTORY_MT)
    opened[h] = nil
    return true
end
D.packWarm = packWarm

-- A Lua table keeps the room it grew to after its fields are removed: a packed record keeps the
-- 32 slots of its loose fields until it is copied. Only an idle record is copied (D.repackStep),
-- so nothing still holds the old table to write into it. Caches compare the record and read the
-- copy again.
local function compactRecord(history, key, h)
    if getmetatable(h) ~= D.HISTORY_MT or history[key] ~= h then
        return h
    end
    local t = {}
    for k, v in pairs(h) do
        t[k] = v
    end
    setmetatable(t, D.HISTORY_MT)
    saveDays[t], saveCold[t] = saveDays[h], saveCold[h]
    history[key] = t
    D.historyStats.compacted = D.historyStats.compacted + 1
    return t
end
D.historyStats.compacted = 0

-- A record a full scan just wrote, as strings at once (Scan.packLoose). Its daily rows were packed
-- during the scan, but the scan and the other loose fields kept tables of 32 slots in every one of
-- 43,000 records until the idle pass came round five minutes later, and scans come every fifteen.
-- `inUse`: the loose fields stay, for a record the list of deals reads at every redraw. True when
-- its sales tables were packed.
function D.settle(history, key, inUse)
    local h = history[key]
    local packed = D.isOpen(h) and D.packHistory(h, true)
    if not inUse and type(h) == "table" and packWarm(h) then
        compactRecord(history, key, h)
    end
    return packed
end

local function eachHistory(db, fn)
    for _, m in pairs(type(db) == "table" and type(db.markets) == "table" and db.markets or {}) do
        if type(m) == "table" and type(m.history) == "table" then
            for _, h in pairs(m.history) do
                if type(h) == "table" then
                    fn(h)
                end
            end
        end
    end
end

-- At load: packed records read their tables back when asked. A record an older Forever Flip saved
-- with tables of its own besides the strings keeps both: days joined by day, and for the other
-- fields the older version's, which it measured last.
local function openRecord(h, legacy)
    if getmetatable(h) ~= nil then
        return
    end
    -- Check for overrides before installing the lazy reader. An absent key is a
    -- plain table lookup here, so opening a house never decodes every packed field.
    if h.scan then
        h.scan = U.namedScan(h.scan)
    end
    local cold = type(h.z) == "string"
    if cold then
        -- A field an older Forever Flip wrote while the string waited wins over the string.
        for k in pairs(D.COLD_FIELDS) do
            local v = h[k]
            if v ~= nil and not D.setCold(h, k, v) then
                openCold(h)
                break
            end
        end
    end
    local dz, have = h.dz, h.days
    local packed = type(dz) == "string" and type(have) == "table" and D.decodeDays(dz)
    if packed then
        local seen = {}
        for _, d in ipairs(have) do
            if type(d) == "table" and d.d then
                seen[d.d] = true
            end
        end
        for _, d in ipairs(packed) do
            if not seen[d.d] then
                have[#have + 1] = d
            end
        end
        table.sort(have, function(a, b)
            return (tonumber(a.d) or 0) < (tonumber(b.d) or 0)
        end)
        rawset(h, "dz", nil)
    end
    if cold or type(dz) == "string" then
        setmetatable(h, D.HISTORY_MT)
    end
    if not warmPacked(h) and hasWarm(h) and opened[h] == nil then
        -- Saved as fields: packed by the first idle pass, without the wait of a record in use.
        opened[h] = false
    elseif not (cold or type(dz) == "string") and legacy and (type(have) == "table" or hasCold(h)) then
        -- A table loaded from a pre-hz2 save can use the first idle slice. Mark it in the
        -- weak working set, without adding anything to the player's saved record.
        opened[h] = false
    end
end

function D.openHistories(db)
    local legacy = type(db) == "table" and (tonumber(db.schemaVersion) or 0) < 12
    eachHistory(db, function(h)
        openRecord(h, legacy)
    end)
end

-- The record written at `at` in a chunk's text, as a load leaves it. Nil when that is no record.
function D.decodeRecord(text, at, names)
    local rec, stop = D.decodeNamed(text, at, names)
    -- After it comes the next record or nothing.
    if type(rec) ~= "table" or stop ~= #text + 1 and byte(text, stop) ~= 123 then
        return nil
    end
    openRecord(rec)
    return rec
end

-- One string per item put large houses over the client's limit of 262 143 constants. Group
-- records instead, starting another string after a large record even in a small house.
-- m.hz3 is a list of such strings (docs/saved-data.md):
--   3:n<records>;<names>n<bytes>;s<length>:<index><T or Z><text>
-- names: the letters the records are written with; index: "<key>\n<bytes>\n" for each record, so a
-- login finds them without reading any; text: the records in that order, as they are (T) or
-- compressed (Z). Older builds wrote hz and hz2, whose records can only be read all at once. They
-- are still read; a build that knows only those leaves hz3 alone.
-- A quarter of a megabyte: the first record used unpacks its whole chunk, about a millisecond.
D.CHUNK_ITEMS = 2000
D.CHUNK_BYTES = 256 * 1024
D.HZ_VERSION = "3"
-- The history is saved compressed where the client can, at most this share of its text.
D.PACK_SAVE = true
D.PACK_RATIO = 0.8

-- The names a chunk writes as one letter. With `packed`, the letters h.wz and h.sz use in memory.
local function newBook(packed)
    local book = { codes = {}, names = {}, next = 1 }
    if packed then
        for code, v in pairs(warmBook.names) do
            book.codes[v], book.names[code] = code, v
        end
        book.next = warmBook.next
    end
    return book
end

-- What stands before a string of this length: a record has a dozen of them.
local lengths = {}
for n = 0, 999 do
    lengths[n] = "s" .. n .. ":"
end
-- Whether the text holds a fraction kept exact in memory (encodeNumber): it shows more digits than
-- the file's four. The dots are looked for alone, because a pattern is tried at every character.
local function hasExact(s)
    local at = find(s, ".", 1, true)
    while at do
        if find(s, "^[0-9][0-9][0-9][0-9][0-9][0-9]", at + 1) then
            return true
        end
        at = find(s, ".", at + 1, true)
    end
    return false
end

-- A record's text in a chunk: what D.encodeValue(h, false, 0, book) gives. The fields packed in
-- memory are already text in the letters of a `packed` book and go in as they are, because reading
-- them back only to write them again was half of a logout. Nil when the record cannot be kept.
local function encodeRecord(h, book, packed)
    local mt = getmetatable(h)
    if mt ~= nil and mt ~= D.HISTORY_MT then
        return nil
    end
    local wz, sz = rawget(h, "wz"), rawget(h, "sz")
    local splice = wz ~= nil or sz ~= nil
    if splice then
        splice = packed
            and (wz == nil or type(wz) == "string" and #wz > 3 and not hasExact(wz))
            and (sz == nil or type(sz) == "string" and not hasExact(sz))
            and not hasWarm(h)
        if not splice then
            openWarm(h)
        end
    end
    local out, codes, n, seen = buffer, book.codes, 1, nil
    out[1] = "{"
    for k, v in next, h do
        if splice and k == "wz" then
            n = n + 1
            out[n] = sub(v, #D.WZ_VERSION + 3, -2)
        elseif splice and k == "sz" then
            n = n + 2
            out[n - 1], out[n] = codes.scan, v
        else
            local code = codes[k] or type(k) == "string" and #k <= 32 and shortName(book, k)
            if code then
                n = n + 1
                out[n] = code
            else
                seen = seen or { [h] = true }
                n = encodeValue(k, seen, 1, n, false, book)
            end
            local kind = type(v)
            local number = kind == "number" and U.finite(v)
            if n and kind == "string" then
                out[n + 1], out[n + 2] = lengths[#v] or "s" .. #v .. ":", v
                n = n + 2
            elseif n and number and codes[v] then
                n = n + 1
                out[n] = codes[v]
            elseif n and number and v > 9 and v < 1e9 and v % 1 == 0 then
                out[n + 1], out[n + 2], out[n + 3] = "n", exact[v] or tostring(v), ";"
                n = n + 3
            elseif n then
                seen = seen or { [h] = true }
                n = encodeValue(v, seen, 1, n, false, book)
            end
            if not n then
                return nil
            end
        end
    end
    out[n + 1] = "}"
    return table.concat(out, "", 1, n + 1)
end

-- One string of m.hz3 from its parts: `text` is a list of pieces, `size` bytes together.
local function sealChunk(names, count, index, text, size)
    index = table.concat(index)
    local head = D.HZ_VERSION .. ":n" .. count .. ";" .. names .. "n" .. size .. ";s" .. #index .. ":" .. index
    if D.PACK_SAVE and F.Compat.canCompress() then
        text = { U.concat(text) }
        local packed = F.Compat.packText(text[1])
        if packed and #packed <= size * D.PACK_RATIO then
            return head .. "Z" .. packed
        end
    end
    -- table.concat copies pieces this long again each time its result doubles: a chunk of
    -- 2,000 records went over ten times, most of a logout.
    table.insert(text, 1, head .. "T")
    return U.concat(text)
end

-- The records of `c` that were never read, back into the save. A chunk nobody touched goes in as
-- the string it came from, one that lost records is written again from the text of the others, and
-- few left are read, to join the new chunks. `moved`: the keys the returned string holds.
local function carryChunk(c, history, moved)
    local keys, starts, sizes, size = {}, {}, {}, 0
    local at, whole = c.first, true
    for key, bytes in string.gmatch((D.decodeNamed(c.saved, c.index)), "([^\n]*)\n([0-9]+)\n") do
        local h = history[key]
        bytes = tonumber(bytes)
        if D.unread(h) and rawget(h, 1) == c.id * CHUNK_ROOM + at and next(h, 1) == nil then
            local n = #keys + 1
            keys[n], starts[n], sizes[n], size = key, at, bytes, size + bytes
        else
            whole = false
        end
        at = at + bytes
    end
    local text = not whole and chunkText(c)
    local few = text and #keys < D.CHUNK_ITEMS / 4 and size < D.CHUNK_BYTES / 4
    local index, parts, bytes = {}, {}, 0
    for i, key in ipairs(keys) do
        if not few or not readRecord(history[key]) then
            local n = #index
            index[n + 1], index[n + 2], index[n + 3], index[n + 4] = key, "\n", sizes[i], "\n"
            parts[#parts + 1] = text and sub(text, starts[i], starts[i] + sizes[i] - 1)
            bytes = bytes + sizes[i]
            moved[#moved + 1] = key
        end
    end
    if not text then
        return c.saved
    elseif parts[1] then
        return sealChunk(sub(c.saved, c.names1, c.names2), #parts, index, parts, bytes)
    end
end

local function chunkMarket(m, done)
    local history = m.history
    local waiting, known = {}, {}
    local total, warm = 0, 0
    for _, h in pairs(history) do
        total = total + 1
        if D.unread(h) then
            local c = chunkOf(h)
            if c then
                waiting[c] = true
            end
        elseif type(h) == "table" and (rawget(h, "wz") or rawget(h, "sz")) then
            warm = warm + 1
        end
    end
    for _, c in pairs(chunks) do
        if c.market == m then
            known[c.saved], done[c] = not c.bad or waiting[c], true
        end
    end
    local out, moved, last = {}, {}, {}
    for c in pairs(waiting) do
        done[c] = true
        local list = c.bad and last or out
        list[#list + 1] = carryChunk(c, history, moved)
    end
    -- A string no record stands for could not be read. It stays for a build that can, behind the
    -- others: of an item met twice the first record wins, and these are the older ones.
    for _, text in ipairs(type(m.hz3) == "table" and m.hz3 or {}) do
        if not known[text] then
            last[#last + 1] = text
        end
    end
    local carried = {}
    for _, key in ipairs(moved) do
        carried[key] = true
    end
    -- The letters of the packed fields leave few for the times a house of loose ones repeats.
    local packed = warm * 4 >= total and warm > 0
    local index, parts, book, bytes = {}, {}, newBook(packed), 0
    local function flush()
        out[#out + 1] = sealChunk(D.encodeValue(book.names), #parts, index, parts, bytes)
        index, parts, book, bytes = {}, {}, newBook(packed), 0
    end
    -- Commodities first, then plain items, then gear: the estimates ask about all of one kind, and
    -- then only its strings are unpacked.
    local kinds = { {}, {}, {} }
    for key, h in pairs(history) do
        -- A key the index cannot hold leaves its record in the file as a table.
        if type(h) == "table" and not carried[key] and type(key) == "string" and not find(key, "\n", 1, true) then
            local kind = sub(key, 1, 2)
            local list = kinds[kind == "c:" and 1 or kind == "i:" and 2 or 3]
            list[#list + 1] = key
        end
    end
    for _, keys in ipairs(kinds) do
        for _, key in ipairs(keys) do
            local h = history[key]
            if not thaw(h) and D.unread(h) then
                -- Its text cannot be read and goes back as it was. What was written since is saved.
                setmetatable(h, nil)
                h[1] = nil
            end
            D.packHistory(h)
            local rec = encodeRecord(h, book, packed)
            if rec then
                -- Each letter and its name need at most 40 bytes. A record too large
                -- for a chunk of its own stays whole.
                if bytes > 0 and bytes + #key + #rec + 4 + 40 * #letters > D.CHUNK_BYTES then
                    flush()
                    rec = encodeRecord(h, book, packed)
                end
                local n = #index
                index[n + 1], index[n + 2], index[n + 3], index[n + 4] = key, "\n", #rec, "\n"
                parts[#parts + 1] = rec
                moved[#moved + 1] = key
                bytes = bytes + #rec
                if #parts >= D.CHUNK_ITEMS then
                    flush()
                end
            end
        end
    end
    if #parts > 0 then
        flush()
    end
    for _, text in ipairs(last) do
        out[#out + 1] = text
    end
    -- Only now: an error above leaves the records and the old strings as they were.
    for _, key in ipairs(moved) do
        history[key] = nil
    end
    m.hz3 = out[1] and out or nil
    return #moved
end

-- At logout: every record into the strings of m.hz3. Returns how many.
function D.chunkHistories(db)
    local n, done = 0, {}
    for _, m in pairs(type(db) == "table" and type(db.markets) == "table" and db.markets or {}) do
        if type(m) == "table" and type(m.history) == "table" then
            n = n + chunkMarket(m, done)
        end
    end
    buffer = {}
    for c in pairs(done) do
        chunks[c.id] = nil
    end
    return n
end

-- The letters of a chunk by their byte, and where its text goes on. Nil when they are not letters.
local function chunkNames(chunk, i)
    local names, stop = decodeValue(chunk, i)
    if type(names) ~= "table" then
        return nil
    end
    local codes = {}
    for code, v in pairs(names) do
        if
            type(code) ~= "string"
            or #code ~= 1
            or not find(letters, code, 1, true)
            or type(v) ~= "string" and not U.finite(v)
        then
            return nil
        end
        codes[byte(code)] = v
    end
    return codes, stop
end

-- A record met twice: what the one in the history lacks comes from the other.
local function joinRecord(have, rec)
    thaw(have)
    openWarm(have)
    for k, v in pairs(rec) do
        if rawget(have, k) == nil then
            rawset(have, k, v)
        end
    end
    if getmetatable(have) == D.HISTORY_MT and rawget(have, "days") ~= nil and rawget(have, "dz") ~= nil then
        -- D.openHistories, which follows, joins the two lists by day.
        setmetatable(have, nil)
    end
end

-- A string of hz or hz2, whose records are read at once.
local function openChunk(history, chunk)
    if type(chunk) ~= "string" then
        return nil
    end
    local names, i, n = nil, 3, 0
    local tag = sub(chunk, 1, 2)
    if tag == "2:" then
        names, i = chunkNames(chunk, i)
        if not names then
            return nil
        end
    elseif tag ~= "1:" then
        return nil
    end
    -- Check the entire chunk before merging it. A cut-off copy must never override a
    -- complete record in the next string.
    local records = {}
    while i <= #chunk do
        local key, rec
        key, i = decodeValue(chunk, i)
        if key == nil then
            return nil
        end
        rec, i = decodeValue(chunk, i, names)
        if type(rec) ~= "table" then
            return nil
        end
        records[n + 1], records[n + 2] = key, rec
        n = n + 2
    end
    for pos = 1, n, 2 do
        local key, rec = records[pos], records[pos + 1]
        local have = history[key]
        if type(have) == "table" then
            joinRecord(have, rec)
        else
            history[key] = rec
        end
    end
    return n / 2
end

-- A string of hz3: its keys go into the history, its records stay unread. The number of records, or
-- nil with nothing changed when the string is not whole.
local function listChunk(m, saved)
    if type(saved) ~= "string" or sub(saved, 1, 3) ~= D.HZ_VERSION .. ":n" then
        return nil
    end
    local c = { market = m, saved = saved, left = 0 }
    local count, size, index, i
    count, i = decodeValue(saved, 3)
    if not count then
        return nil
    end
    c.names1 = i
    c.names, i = chunkNames(saved, i)
    if not c.names then
        return nil
    end
    c.names2 = i - 1
    size, i = decodeValue(saved, i)
    if type(size) ~= "number" or not i then
        return nil
    end
    c.size, c.index = size, i
    index, i = decodeValue(saved, i)
    local how = type(index) == "string" and byte(saved, i)
    c.body = i and i + 1
    if how == 84 and #saved - i == size then -- T
        c.text, c.first = saved, c.body
    elseif how == 90 and F.Compat.canUnpack() then -- Z
        c.first = 1
    else
        return nil
    end
    local letterCount = 0
    for _ in pairs(c.names) do
        letterCount = letterCount + 1
    end
    c.spelled = letterCount >= #letters
    chunkCount = chunkCount + 1
    c.id = chunkCount
    chunks[c.id] = c
    local history = m.history
    local at, n, length, twice = c.id * CHUNK_ROOM + c.first, 0, 0, nil
    for key, bytes in string.gmatch(index, "([^\n]*)\n([0-9]+)\n") do
        if history[key] == nil then
            history[key] = setmetatable({ at }, UNREAD)
            c.left = c.left + 1
        else
            twice = twice or {}
            twice[key] = setmetatable({ at }, UNREAD)
        end
        n, at, length = n + 1, at + tonumber(bytes), length + #key + #bytes + 2
    end
    local whole = n == count and length == #index and at == c.id * CHUNK_ROOM + c.first + size
    -- A record this house already has: from an older build, whose hz2 was read first. The two are
    -- joined now, and only when all of them can be read.
    if whole and twice then
        for key, h in pairs(twice) do
            twice[key] = savedRecord(h)
            whole = whole and twice[key] ~= nil
        end
    end
    if not whole then
        for key, h in pairs(history) do
            if D.unread(h) and chunkOf(h) == c then
                history[key] = nil
            end
        end
        chunks[c.id] = nil
        return nil
    end
    for key, rec in pairs(twice or {}) do
        if type(history[key]) == "table" then
            joinRecord(history[key], rec)
        else
            history[key] = rec
        end
    end
    if c.left == 0 then
        chunks[c.id] = nil
    end
    return n
end

-- A build that wrote hz while hz2 waited has the newer measurements. As with ordinary
-- history tables, keep those and fill in the fields it did not write. The same for hz3 last.
function D.openChunks(db)
    local n = 0
    for _, m in pairs(type(db) == "table" and type(db.markets) == "table" and db.markets or {}) do
        if type(m) == "table" then
            for _, field in ipairs({ "hz", "hz2" }) do
                if type(m[field]) == "table" then
                    m.history = type(m.history) == "table" and m.history or {}
                    local unread = {}
                    for _, chunk in ipairs(m[field]) do
                        local count = openChunk(m.history, chunk)
                        if count then
                            n = n + count
                        else
                            unread[#unread + 1] = chunk
                        end
                    end
                    m[field] = unread[1] and unread or nil
                end
            end
            if type(m.hz3) == "table" then
                local known = {}
                for _, c in pairs(chunks) do
                    if c.market == m then
                        known[c.saved] = true
                    end
                end
                local history = type(m.history) == "table" and m.history or {}
                -- Numbers a session without its logout steps saved in place of its unread records.
                for key, h in pairs(history) do
                    if type(h) == "table" and getmetatable(h) == nil and type(h[1]) == "number" then
                        h[1] = nil
                        if next(h) == nil then
                            history[key] = nil
                        end
                    end
                end
                m.history = history
                local list, stays = m.hz3, {}
                m.hz3 = nil
                for _, chunk in ipairs(list) do
                    local count = not known[chunk] and listChunk(m, chunk)
                    stays[chunk] = count == nil or nil
                    n = n + (count or 0)
                end
                -- A chunk read whole into records the house already had has nothing waiting in it.
                for _, c in pairs(chunks) do
                    if c.market == m then
                        stays[c.saved] = true
                    end
                end
                local held = {}
                for _, chunk in ipairs(list) do
                    if stays[chunk] then
                        held[#held + 1], stays[chunk] = chunk, nil
                    end
                end
                m.hz3 = held[1] and held or nil
            end
        end
    end
    return n
end

-- How many strings of a house could not be read, and stay in the save as they are.
function D.unreadChunks(m)
    local n = 0
    for _, field in ipairs({ "hz", "hz2", "hz3" }) do
        n = n + (type(m[field]) == "table" and #m[field] or 0)
    end
    for _, c in pairs(chunks) do
        if c.market == m then
            n = n - 1
        end
    end
    return n
end

-- The item-version cache (db.itemKeys, AH.rememberKey): 6197 items held 48 000 small tables in one

-- player's file, read only when that item is checked. Saved packed in db.itemKeysZ, one string
-- "<at>:<entry>" per item (D.encodeValue), and read back into db.itemKeys on its first use. An
-- older Forever Flip finds the cache empty and learns it again from the server; the strings it
-- keeps are joined at the next load, its own entries winning.
local function updateVersion(entry, level, suffix, name, limit)
    local list = entry.list
    for _, v in ipairs(list) do
        if v.l == level and v.s == suffix then
            v.n = name or v.n
            return
        end
    end
    if #list < limit then
        list[#list + 1] = { l = level, s = suffix, n = name or nil }
    end
end

local function keysMeta(db)
    local updates = {}
    return {
        updates = updates,
        __index = function(keys, id)
            local packed = type(db.itemKeysZ) == "table" and db.itemKeysZ[id]
            if type(packed) ~= "string" then
                return nil
            end
            db.itemKeysZ[id] = nil
            local e = packed:find("^[%d%.]+:") and D.decodeTagged(packed)
            local pending = updates[id]
            if pending then
                updates[id] = nil
                if type(e) ~= "table" or type(e.list) ~= "table" then
                    e = { list = {} }
                end
                e.at = pending.at
                for i = 1, #pending, 3 do
                    updateVersion(e, pending[i], pending[i + 1], pending[i + 2], pending.limit)
                end
            end
            if type(e) ~= "table" then
                return nil
            end
            rawset(keys, id, e)
            D.historyStats.decoded = D.historyStats.decoded + 1
            return e
        end,
        __newindex = function(keys, id, e)
            updates[id] = nil
            if type(db.itemKeysZ) == "table" then
                db.itemKeysZ[id] = nil
            end
            rawset(keys, id, e)
        end,
    }
end

function D.rememberVersion(db, id, at, level, suffix, name, limit)
    local keys = db.itemKeys
    local mt = db.itemKeysZ and db.itemKeysZ[id] and getmetatable(keys)
    if mt and mt.updates then
        local pending = mt.updates[id]
        if not pending then
            pending = { limit = limit }
            mt.updates[id] = pending
        end
        pending.at = at
        local n = #pending
        for i = 1, n, 3 do
            if pending[i] == level and pending[i + 1] == suffix then
                pending[i + 2] = name or pending[i + 2]
                return
            end
        end
        if n < limit * 3 then
            pending[n + 1], pending[n + 2], pending[n + 3] = level, suffix, name or false
            return
        end
    end
    local entry = keys[id]
    if type(entry) ~= "table" or type(entry.list) ~= "table" then
        entry = { list = {} }
        keys[id] = entry
    end
    entry.at = at
    updateVersion(entry, level, suffix, name, limit)
end

function D.openItemKeys(db)
    local keys = type(db.itemKeys) == "table" and db.itemKeys or {}
    db.itemKeys = keys
    if type(db.itemKeysZ) ~= "table" then
        db.itemKeysZ = nil
        return
    end
    for id in pairs(keys) do
        db.itemKeysZ[id] = nil
    end
    if next(db.itemKeysZ) == nil then
        db.itemKeysZ = nil
        return
    end
    setmetatable(keys, keysMeta(db))
end

-- When an entry was last seen, packed or not (AH prunes the cache by it).
function D.eachItemKey(db, fn)
    for id, e in pairs(type(db.itemKeys) == "table" and db.itemKeys or {}) do
        fn(id, type(e) == "table" and tonumber(e.at) or nil)
    end
    local mt = type(db.itemKeys) == "table" and getmetatable(db.itemKeys)
    for id, packed in pairs(type(db.itemKeysZ) == "table" and db.itemKeysZ or {}) do
        local pending = mt and mt.updates and mt.updates[id]
        fn(id, pending and pending.at or type(packed) == "string" and tonumber(packed:match("^([%d%.]+):")) or nil)
    end
end

function D.packItemKeys(db)
    local keys = type(db) == "table" and db.itemKeys
    if type(keys) ~= "table" then
        return 0
    end
    local packed, n = type(db.itemKeysZ) == "table" and db.itemKeysZ or {}, 0
    local mt = getmetatable(keys)
    if mt and mt.updates then
        for id in pairs(mt.updates) do
            local _ = keys[id]
        end
    end
    for id, e in pairs(keys) do
        local body = type(e) == "table" and U.finite(e.at) and D.encodeValue(e)
        if body then
            packed[id] = tostring(e.at) .. ":" .. body
            n = n + 1
        end
    end
    for id in pairs(packed) do
        if rawget(keys, id) ~= nil then
            rawset(keys, id, nil)
        end
    end
    db.itemKeysZ = next(packed) ~= nil and packed or nil
    if db.itemKeysZ and getmetatable(keys) == nil then
        setmetatable(keys, keysMeta(db))
    end
    return n
end

-- At logout every list is packed: the saved file holds one string per item.

function D.packHistories(db)
    local n = 0
    eachHistory(db, function(h)
        if getmetatable(h) == UNREAD then
            -- Left by a D.chunkHistories that failed: its text is still in m.hz3.
            return
        end
        thaw(h)
        if D.packHistory(h) then
            n = n + 1
        end
        -- The saved file keeps these as fields (D.WARM_FIELDS).
        openWarm(h)
    end)
    return n
end

-- In play: up to `budget` records a call and at most `ms` milliseconds of packing (one record takes
-- about 0.15 ms: 200 at once held a frame 30 ms), one house at a time, pack the records not read for
-- D.REPACK_AFTER seconds. Only the plain records marked at login bypass that first wait.
-- Newly created or reopened records still get the full grace period. `resting`: nobody reads the
-- records (E.restPass), so each packed one is compressed at once instead of after D.FREEZE_AFTER.
local cursor = {}
function D.repackRestart()
    cursor = {}
end

-- The last call reached the end of the last house.
function D.repackDone()
    return cursor.order == nil or cursor.market == nil and cursor.i >= #cursor.order
end
local function nextMarket(markets)
    -- Snapshot only the scope names. A house added or removed between frames
    -- cannot invalidate next(), and the visible house goes last on every pass.
    if cursor.markets ~= markets or not cursor.order or cursor.i >= #cursor.order then
        local active = F.db and F.db.markets == markets and F.Engine.scope()
        local order = {}
        for scope, market in pairs(markets) do
            if scope ~= active and type(market) == "table" and type(market.history) == "table" then
                order[#order + 1] = scope
            end
        end
        if active and markets[active] then
            order[#order + 1] = active
        end
        cursor = { markets = markets, order = order, i = 0 }
    end
    cursor.i = cursor.i + 1
    cursor.market, cursor.key = cursor.order[cursor.i], nil
    return markets[cursor.market]
end

local function repackSlice(db, budget, at, ms, resting)
    local markets = type(db) == "table" and type(db.markets) == "table" and db.markets
    if not markets then
        return 0
    end
    at = at or now()
    local m = cursor.markets == markets and cursor.market and markets[cursor.market]
    if type(m) ~= "table" or type(m.history) ~= "table" then
        m = nextMarket(markets)
        if type(m) ~= "table" or type(m.history) ~= "table" then
            cursor.market = nil
            return 0
        end
    end
    local history, packed, seen = m.history, 0, 0
    local started = ms and F.Log and F.Log.ms()
    local key = cursor.key
    if key ~= nil and history[key] == nil then
        key = nil
    end
    while seen < budget do
        local h
        key, h = next(history, key)
        if key == nil then
            cursor.market, cursor.key = nil, nil
            return packed
        end
        seen = seen + 1
        cursor.key = key
        local open = type(h) == "table" and (type(rawget(h, "days")) == "table" or rawget(h, "z") == nil and hasCold(h))
        local loose = type(h) == "table" and not warmPacked(h) and hasWarm(h)
        if (open or loose) and not D.held(h) and not D.held(history) then
            local since = opened[h]
            if since == nil then
                opened[h] = at
            end
            if since == false or since and at - since >= D.REPACK_AFTER or resting and not open then
                local done = open and D.packHistory(h, true)
                if loose and packWarm(h) then
                    done = true
                end
                if done then
                    packed = packed + 1
                    if resting and readingDepth == 0 then
                        freeze(h)
                    end
                    compactRecord(history, key, h)
                else
                    -- An unknown field stays as a table. Do not retry it on every idle pass.
                    opened[h] = at
                end
            end
        elseif type(h) == "table" and D.FREEZE and rawget(h, "cz") == nil and getmetatable(h) == D.HISTORY_MT then
            -- Packed and unread: compressed once it has waited D.FREEZE_AFTER seconds more.
            local since = frostSeen[h]
            if since == nil and not resting then
                frostSeen[h] = at
            elseif (resting or at - since >= D.FREEZE_AFTER) and readingDepth == 0 and not D.held(history) then
                if freeze(h) then
                    packed = packed + 1
                    compactRecord(history, key, h)
                else
                    -- Too small, or it does not compress: asked again after another wait.
                    frostSeen[h] = at
                end
            end
        end
        if started and F.Log.ms() - started >= ms then
            break
        end
    end
    cursor.key = key
    return packed
end

-- Unpacked chunk texts are let go after one to two of these without a reader (D.restChunks).
D.CHUNK_REST = 120
local chunksRestAt

-- A held or already packed row still advances the cursor. Only repeated
-- attempts at the same position count as a stall. A failed encoder leaves
-- its own key in the cursor, so the next slice can continue past it.
function D.repackStep(db, budget, at, ms, resting)
    if not db or not db.markets or budget <= 0 then
        return 0
    end
    at = at or now()
    if not chunksRestAt or at >= chunksRestAt or at < chunksRestAt - D.CHUNK_REST then
        chunksRestAt = at + D.CHUNK_REST
        D.restChunks()
    end
    if cursor.markets == db.markets and cursor.retryAt and at < cursor.retryAt then
        return 0
    end
    local previous, market, key = cursor, cursor.market, cursor.key
    local ok, packed = pcall(repackSlice, db, budget, at, ms, resting)
    if not ok then
        cursor.retryAt = at + 5
        F.Engine.watchdogTouch(cursor, "repack", at)
        error(packed, 0)
    end
    cursor.retryAt = nil
    if not cursor.market or cursor ~= previous or cursor.market ~= market or cursor.key ~= key then
        F.Engine.watchdogTouch(cursor, "repack", at)
    elseif F.Engine.watchdog(cursor, "repack", at, 5) then
        cursor.market, cursor.key = nil, nil
    end
    return packed
end

-- A record with a part unpacked: its daily rows or its other tables held as tables.
-- Fields kept loose (D.WARM_FIELDS) do not count: every record holds them after a load.
function D.isOpen(h)
    return type(h) == "table" and (type(rawget(h, "days")) == "table" or rawget(h, "z") == nil and hasCold(h))
end

-- For the DEV reports (Log.memoryLines): per house, its item records, how many are open as tables
-- (their daily rows read back, with the number of rows) or hold other open tables, and the saved
-- strings still waiting to be read (m.hz, m.hz2, m.hz3 and their unpacked texts). Counting opens nothing.
function D.census(db)
    local out = {}
    for scope, m in pairs(type(db) == "table" and type(db.markets) == "table" and db.markets or {}) do
        if type(m) == "table" then
            local c = {
                scope = tostring(scope),
                items = 0,
                open = 0,
                dayRows = 0,
                packedDays = 0,
                cold = 0,
                chunks = 0,
                dayBytes = 0,
                coldBytes = 0,
                warmBytes = 0,
                scanBytes = 0,
                chunkBytes = 0,
                largest = 0,
                frozen = 0,
                frozenBytes = 0,
                unread = 0,
            }
            for _, h in pairs(type(m.history) == "table" and m.history or {}) do
                if D.unread(h) then
                    c.items, c.unread = c.items + 1, c.unread + 1
                elseif type(h) == "table" then
                    c.items = c.items + 1
                    local days = rawget(h, "days")
                    if type(days) == "table" then
                        c.open, c.dayRows = c.open + 1, c.dayRows + #days
                    end
                    if rawget(h, "z") == nil and hasCold(h) then
                        c.cold = c.cold + 1
                    end
                    local z, dz, wz, sz = rawget(h, "z"), rawget(h, "dz"), rawget(h, "wz"), rawget(h, "sz")
                    if type(dz) == "string" then
                        c.packedDays = c.packedDays + 1
                    end
                    z, dz = type(z) == "string" and #z or 0, type(dz) == "string" and #dz or 0
                    wz, sz = type(wz) == "string" and #wz or 0, type(sz) == "string" and #sz or 0
                    c.coldBytes, c.dayBytes = c.coldBytes + z, c.dayBytes + dz
                    c.warmBytes, c.scanBytes = c.warmBytes + wz, c.scanBytes + sz
                    c.largest = math.max(c.largest, z, dz, wz, sz)
                    local cz = rawget(h, "cz")
                    if type(cz) == "string" then
                        c.frozen, c.frozenBytes = c.frozen + 1, c.frozenBytes + #cz
                    end
                end
            end
            for _, field in ipairs({ "hz", "hz2", "hz3" }) do
                if type(m[field]) == "table" then
                    c.chunks = c.chunks + #m[field]
                    for _, chunk in ipairs(m[field]) do
                        if type(chunk) == "string" then
                            c.chunkBytes = c.chunkBytes + #chunk
                            c.largest = math.max(c.largest, #chunk)
                        end
                    end
                end
            end
            for _, open in pairs(chunks) do
                if open.market == m and open.text and open.text ~= open.saved then
                    c.chunkBytes = c.chunkBytes + #open.text
                end
            end
            c.packedBytes = c.dayBytes + c.coldBytes + c.warmBytes + c.scanBytes + c.chunkBytes + c.frozenBytes
            out[#out + 1] = c
        end
    end
    table.sort(out, function(a, b)
        return a.scope < b.scope
    end)
    return out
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
    thaw(h)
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
        if type(x.m.statsBackup) == "table" and type(x.m.statsBackup.items) == "table" then
            local old = x.m.statsBackup.items[x.key]
            if type(old) == "table" then
                constants(old, drop, 0)
                drop(x.key)
                x.m.statsBackup.items[x.key] = nil
            end
        end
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
local LISTS = { journal = true, listings = true, invoices = true }
local function fill(have, old)
    for k, v in pairs(old) do
        local mine = have[k]
        if mine == nil then
            have[k] = v
        elseif type(mine) == "table" and type(v) == "table" then
            if k == "hz" or k == "hz2" or k == "hz3" then
                -- Two houses' saved strings, by number in each.
                for _, text in ipairs(v) do
                    mine[#mine + 1] = text
                end
            elseif k == "purchaseLedger" then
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
end

-- Whether the owner keys `a` and `b` are known to be two different characters.
local function otherPlayer(db, a, b)
    local ids = type(db.characterIdentity) == "table" and db.characterIdentity or {}
    local x, y = ids[a], ids[b]
    x, y = type(x) == "table" and x.guid, type(y) == "table" and y.guid
    return x and y and x ~= y or false
end

-- Moves everything saved under the realm names `from` (newest first) to `to`. Returns whether
-- there was anything. A character known to be somebody else than the one under the new name stays.
function D.rehome(db, from, to)
    local moved = false
    for _, old in ipairs(from) do
        local one = { old }
        for _, name in ipairs({ "markets", "chars", "gold", "cuts", "rivals", "bidCandidates" }) do
            local t = db[name]
            if type(t) == "table" then
                local keys = {}
                for key in pairs(t) do
                    if D.renamed(key, one, to) then
                        keys[#keys + 1] = key
                    end
                end
                for _, key in ipairs(keys) do
                    local new, value = D.renamed(key, one, to), t[key]
                    local owned = name == "chars" or name == "gold"
                    if not (owned and otherPlayer(db, key, new)) then
                        moved = true
                        if name == "chars" and type(value) == "table" and type(t[new]) == "table" then
                            D.mergeOwner(db, key, new)
                        else
                            t[key] = nil
                            if t[new] == nil then
                                t[new] = value
                            elseif type(t[new]) == "table" and type(value) == "table" then
                                fill(t[new], value)
                                for _, c in pairs(chunks) do
                                    if c.market == value then
                                        c.market = t[new]
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    if not moved then
        return false
    end
    -- Records that name their house inside (listings, the pending scan).
    local function rescope(t)
        for k, v in pairs(t) do
            if k == "scope" then
                t[k] = D.renamed(v, from, to) or v
            elseif type(v) == "table" then
                rescope(v)
            end
        end
    end
    rescope(db.chars or {})
    if type(db.scanPending) == "table" then
        rescope(db.scanPending)
    end
    return true
end

-- Gear keys by ending number (U.key)
-- Two records of one item that met under the new key: price days are joined by day, a position's
-- quantity and cost are added, lists are appended, and anything else only one of them has is kept.
local function combine(have, old)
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

-- Takes the ending numbers learned since the last login into use (those U.learnEnding could not, because
-- the session had written them by name) and moves everything saved under
-- those names to the numbered keys. Only at login: during a session purchases, posts and lists
-- hold the keys they were made with. Returns how many keys moved.
function D.adoptEndings(db)
    local locale = GetLocale and GetLocale() or "enUS"
    if db.gearLocale ~= locale then
        -- Names of another client language name nothing here: learned again from this one's links.
        -- The numbered keys keep their data.
        if db.gearLocale then
            db.gearEndings, db.gearPending, db.gearSeeded = nil, nil, true
        end
        db.gearLocale = locale
    end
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
    return count
end

-- Journal entries: { at, kind = "buy" | "sell" | "vendor" | "expired" | "cancel" | "return", key, name,
-- qty, amount, profit }: for the last three, amount is the deposit (and cancel fee) lost, and
-- profit (negative) the part of it that left the item's profit at once (no stock was held).
-- Journal kinds of a post that came back: its deposit (amount) was lost.
local FAILED_KINDS = { expired = true, ["return"] = true, cancel = true }
-- Daily totals of the journal, kept D.DAILY_DAYS days: the journal keeps only its last 500
-- entries, and a busy week of Analytics read from it alone came out short.
D.DAILY_DAYS = 60
local function dayOf(char, at)
    local day = math.floor((at or 0) / 86400)
    local d = char.daily[day]
    if not d then
        d = { spent = 0, buys = 0, earned = 0, profit = 0, cost = 0, sales = 0, wins = 0, vendor = 0, auction = 0 }
        char.daily[day] = d
    end
    return d
end

-- One journal entry booked into a record of totals: a day of D.daily, or the Today view and its
-- hours in Analytics.
function D.addEntry(d, e)
    if e.kind == "buy" then
        d.spent, d.buys = d.spent + (e.amount or 0), d.buys + 1
    elseif e.kind == "sell" or e.kind == "vendor" then
        local profit = e.profit or 0
        d.earned, d.profit, d.sales = d.earned + (e.amount or 0), d.profit + profit, d.sales + 1
        d.cost = d.cost + ((e.amount or 0) - profit)
        d.wins = d.wins + (profit > 0 and 1 or 0)
        if e.kind == "vendor" then
            d.vendor = d.vendor + profit
        else
            d.auction = d.auction + profit
        end
    elseif FAILED_KINDS[e.kind] and U.finite(e.profit) then
        -- A deposit or fee lost while none of the item was held (D.addCost); one lost on stock joins
        -- its cost and reaches the profit with the sale.
        d.profit = d.profit + e.profit
    end
end

local function addDay(char, e)
    D.addEntry(dayOf(char, e.at), e)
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

local function saveOverflow(char, e, cutoff)
    F.Season.dropped(char, e)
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
    D.logLotEvent(char, entry)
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
    if excess == 1 then
        saveOverflow(char, table.remove(char.journal, 1), cutoff)
    elseif excess > 1 then
        -- An owner merge can join two whole journals. Move the retained rows just once.
        local journal = char.journal
        for i = 1, excess do
            saveOverflow(char, journal[i], cutoff)
        end
        for i = 1, 500 do
            journal[i] = journal[excess + i]
        end
        for i = 501, 500 + excess do
            journal[i] = nil
        end
    end
    local oldest = math.floor((entry.at or 0) / 86400) - D.DAILY_DAYS
    for day in pairs(char.daily) do
        if day < oldest then
            char.daily[day] = nil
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
local function appendEvent(lot, event)
    lot.events = lot.events or {}
    lot.events[#lot.events + 1] = event
    while #lot.events > D.LOT_EVENTS do
        table.remove(lot.events, lot.events[1].kind == "buy" and 2 or 1)
        lot.historyIncomplete = true
    end
    return event
end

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
-- disenchant (`chain`) are a lot of their own, and nothing joins them.
local function lotToJoin(lots, key, at, mode, bid, chain, strategy)
    if chain then
        return nil
    end
    for i = #lots, 1, -1 do
        local lot = lots[i]
        if lot.key == key then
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
    local d = type(char.daily) == "table" and char.daily[math.floor((e.at or 0) / 86400)]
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

-- Takes the returns of `key` still booked as purchases out of the books. Every movement after the
-- first of them is still in the journal (it drops its oldest entries): the item's stock before it
-- is worked back from today's, and those movements are booked again without the returns, so the
-- sales since get their real cost. Losses stay where they were booked.
local function unbookReturns(char, key, from)
    local journal, entries = char.journal, {}
    for i = from, #journal do
        if journal[i].key == key then
            entries[#entries + 1] = journal[i]
        end
    end
    local function returned(e)
        return e.kind == "return" and e.booked and e.posted
    end
    local p, s = char.positions[key], D.itemStats(char, key)
    local qty, cost, units, price, known = p and p.qty or 0, p and p.cost or 0, 0, 0, true
    for i = #entries, 1, -1 do
        local e = entries[i]
        if returned(e) then
            qty, cost, units, price = qty - e.qty, cost - e.posted, units + e.qty, price + e.posted
        elseif e.kind == "buy" then
            qty, cost = qty - (e.qty or 0), cost - (e.amount or 0)
        elseif e.kind == "sell" or e.kind == "vendor" then
            known = known and e.profit ~= nil
            qty, cost = qty + (e.qty or 0), cost + (e.amount or 0) - (e.profit or 0)
        end
    end
    if known and qty >= 0 and cost >= 0 then
        for _, e in ipairs(entries) do
            if e.kind == "buy" then
                qty, cost = qty + (e.qty or 0), cost + (e.amount or 0)
            elseif e.kind == "sell" or e.kind == "vendor" then
                local n = math.min(e.qty or 0, qty)
                local taken = n > 0 and math.floor(cost * n / qty + 0.5) or 0
                qty, cost = qty - n, cost - taken
                reprofit(char, s, e, (e.amount or 0) - taken)
            end
        end
        if qty <= 0 then
            -- Cost left without stock (a loss booked on the returned units) belongs to the sales.
            s.profit = s.profit - cost
        end
    else
        -- Today's stock does not follow from the journal: the returned units leave it at its
        -- average cost, and the sales keep their profits.
        qty = (p and p.qty or 0) - units
        cost = qty > 0 and math.floor(p.cost * qty / p.qty + 0.5) or 0
    end
    if p and qty > 0 then
        p.qty, p.cost = qty, cost
    elseif p then
        char.positions[key] = nil
    end
    s.bought, s.spent = math.max(0, s.bought - units), math.max(0, s.spent - price)
    for _, e in ipairs(entries) do
        if returned(e) then
            local d = type(char.daily) == "table" and char.daily[math.floor((e.at or 0) / 86400)]
            if d then
                d.spent, d.buys = math.max(0, d.spent - e.posted), math.max(0, d.buys - 1)
            end
            if type(char.lots) == "table" then
                unbookLot(char, e)
            end
            e.booked = nil
        end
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
function D.addPosition(char, key, name, qty, cost, mode, exit, at, bid, source, chain, strategy, link)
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
        local lots = D.lots(char)
        local into = lotToJoin(lots, key, at, mode, bid, chain, strategy)
        if into then
            into.qty, into.cost, into.left = into.qty + qty, into.cost + cost, into.left + qty
            into.mode = into.mode or mode
        else
            char.lotSeq = (char.lotSeq or 0) + 1
            into = {
                id = char.lotSeq,
                key = key,
                name = name,
                at = at,
                qty = qty,
                cost = cost,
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
        local event = movement(
            into,
            { at = at, kind = "buy", mode = mode, bid = bid, source = source or (bid and "bid" or "buyout") },
            qty,
            cost
        )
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
        p.strategy, p.bought = bid and "bid" or strategy or mode, at
    end
    if p.hidden then
        -- Units sold since then were among those said to be gone. With none left, the wait for a sale
        -- starts with this purchase.
        p.hidden = math.min(p.hidden, p.qty)
        p.since = D.stockLeft(p) <= 0 and at or p.since
    end
    p.qty, p.cost = p.qty + qty, p.cost + cost
    p.mode, p.exit, p.name = mode or p.mode, exit or p.exit, name or p.name
    return p
end

-- A sale of `qty` units for `amount` (after the cut) at time `at`; returns the units' cost.
function D.sale(char, key, name, qty, amount, at)
    local since = char.positions[key] and char.positions[key].since
    local cost = D.takePosition(char, key, qty)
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
    remember(char, "sale", key, refs, at)
    local s = D.itemStats(char, key, name)
    s.sold, s.earned, s.profit = s.sold + qty, s.earned + amount, s.profit + amount - cost
    if since and at then
        s.days = s.days + (at - since) / 86400 * qty
    end
    s.lastSale = math.max(s.lastSale or 0, at)
    return cost
end

-- Removes `qty` units at average cost; returns that cost.
function D.takePosition(char, key, qty)
    local p = char.positions[key]
    if not p or p.qty <= 0 then
        return 0
    end
    qty = math.min(qty, p.qty)
    local cost = math.floor(p.cost * qty / p.qty + 0.5)
    p.qty, p.cost = p.qty - qty, p.cost - cost
    if p.qty <= 0 then
        char.positions[key] = nil
    end
    return cost
end

-- Chains. Held units made into other items: `op` "disenchant" or "craft", `inputs` and
-- `outputs` { { key, name, qty }, ... } (an output may carry `value`, its unit price, to share the
-- cost by worth; else by units). The inputs leave their positions and their oldest lots at the
-- positions' cost (lot.converted, lot.convertedCost and a movement of kind `op`); the outputs become
-- lots of their own (lot.chain) that carry that cost, so their sale shows what the chain earned.
-- Only held units count: none held, no chain (nil). Older entries and lots have no chain.
D.CHAINS = 200
function D.convert(char, op, inputs, outputs, at)
    local id = (char.chainSeq or 0) + 1
    local used, cost = {}, 0
    for _, input in ipairs(inputs or {}) do
        local p = input.key and char.positions[input.key]
        local qty = p and math.min(input.qty or 0, p.qty) or 0
        if qty > 0 then
            local taken = D.takePosition(char, input.key, qty)
            local left, allocated, refs = qty, 0, {}
            for _, lot in ipairs(openLots(char, input.key)) do
                if left <= 0 then
                    break
                end
                local n = math.min(left, lot.left)
                left = left - n
                local share = left == 0 and taken - allocated or math.floor(taken * n / qty)
                allocated = allocated + share
                lot.left = lot.left - n
                lot.converted = (lot.converted or 0) + n
                lot.convertedCost = (lot.convertedCost or 0) + share
                movement(lot, { kind = op, at = at }, n, share).chain = id
                refs[#refs + 1] = { id = lot.id, qty = n, amount = share }
            end
            cost = cost + taken
            used[#used + 1] = { key = input.key, name = input.name or p.name, qty = qty, cost = taken, lots = refs }
        end
    end
    local made = {}
    for _, o in ipairs(outputs or {}) do
        if o.key and U.finite(o.qty) and o.qty > 0 then
            made[#made + 1] = o
        end
    end
    if #used == 0 or #made == 0 then
        return nil
    end
    char.chainSeq = id
    local weights, total = {}, 0
    for i, o in ipairs(made) do
        weights[i] = (U.finite(o.value) and o.value > 0 and o.value or 1) * o.qty
        total = total + weights[i]
    end
    local chain = { id = id, op = op, at = at, cost = cost, inputs = used, outputs = {} }
    local allocated = 0
    for i, o in ipairs(made) do
        local share = i == #made and cost - allocated or math.floor(cost * weights[i] / total)
        allocated = allocated + share
        D.addPosition(char, o.key, o.name, o.qty, share, "flip", nil, at, nil, op, id)
        chain.outputs[#chain.outputs + 1] = { key = o.key, name = o.name, qty = o.qty, cost = share }
    end
    char.chains = type(char.chains) == "table" and char.chains or {}
    char.chains[id] = chain
    char.chains[id - D.CHAINS] = nil
    D.log(char, {
        at = at,
        kind = op,
        key = used[1].key,
        name = used[1].name,
        qty = used[1].qty,
        amount = cost,
        chain = id,
    })
    return chain
end

-- What a chain brought so far: { cost, received, lost, left (output units unsold), profit, done }.
-- nil when the chain is not kept.
function D.chainProfit(char, id, lots)
    local chain = id and type(char.chains) == "table" and char.chains[id]
    if not chain then
        return nil
    end
    local out = { cost = chain.cost or 0, received = 0, lost = 0, left = 0, op = chain.op }
    for _, lot in ipairs(lots or D.lots(char)) do
        if lot.chain == id then
            out.received = out.received + (lot.received or 0)
            out.lost = out.lost + (lot.lost or 0)
            out.left = out.left + (lot.left or 0)
        end
    end
    out.profit = out.received - out.lost - out.cost
    out.done = out.left <= 0
    return out
end
