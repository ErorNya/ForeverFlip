-- Capability adapters: what this client offers (C.caps) and the calls that differ between clients,
-- in one place. The documented C_* function is asked first; a bare deprecated global only when its
-- namespace is missing (the client installs those only while `loadDeprecationFallbacks` is on).
-- WoW Forever (Interface 16001) is the verified target; Retail (12.x) is supported by the same
-- checks: what differs is asked of the API (C.caps). Only which of the two games runs is told by the
-- interface number, because Retail 12.1.7 brought WoW Forever's own names. Compat never calls
-- C_AuctionHouse: it only reports whether its functions exist; AH.lua is the only file that calls them.
local F = ForeverFlip
local U = F.Util
local C = {}
F.Compat = C

-- The server allows one full scan per 15 minutes and 20 seconds on WoW Forever (see Scan.lua).
C.REPLICATE_COOLDOWN = 920

-- A first character login alone also fires when switching characters.
function C.firstGameLogin(initial, reload)
    local glue = _G.C_Glue
    return initial == true and not reload and glue and glue.IsFirstLoadThisSession and glue.IsFirstLoadThisSession()
end

-- The bare deprecated globals are used only when their namespace is missing: a client with the
-- namespace answers from it or not at all (CLAUDE.md, documented C_* APIs).
local function documented(namespace, name, bare)
    if type(namespace) == "table" then
        return namespace[name] or bare
    end
    return bare
end
C.documented = documented

-- A Free Trial account, or one without game time: the game closes the auction house on it at once.
function C.limitedAccount()
    return GameLimitedMode_IsActive ~= nil and GameLimitedMode_IsActive() == true
end

C.RETAIL_INTERFACE = 100000
function C.isRetail()
    local interface = GetBuildInfo and select(4, GetBuildInfo())
    return type(interface) == "number" and interface >= C.RETAIL_INTERFACE, interface
end

-- Whether this client prices gear by item level. On Retail one item ID is sold at many levels, each with a
-- price of its own; on WoW Forever the ending of the name tells the pieces of one ID apart.
function C.gearByLevel()
    return C.isRetail() and type(C_Item) == "table" and C_Item.GetDetailedItemLevelInfo ~= nil
end

-- The level of the piece behind a link, with its upgrades and bonuses (an ID alone gives the item's own
-- level); nil while the game has not loaded the item.
function C.itemLevel(link)
    if not link or type(C_Item) ~= "table" or not C_Item.GetDetailedItemLevelInfo then
        return nil
    end
    local ok, level = pcall(C_Item.GetDetailedItemLevelInfo, link)
    if not ok or C.secret(level) or not U.finite(level) or level < 1 then
        return nil
    end
    return math.floor(level)
end

-- The Sell frame uses three localized labels, in the same order as the posting API.
-- Accept a whole number and one known unit only. A partial read must never become
-- a permanent duration or change which of the three buttons the player chose.
local function labelHours(text)
    if type(text) ~= "string" or #text > 100 then
        return nil
    end
    text = text:gsub("\194\160", " "):gsub("\226\128\175", " "):gsub("[A-Z]", string.lower)
    text = text:gsub("Ч", "ч"):gsub("Г", "г"):gsub("Д", "д"):gsub("С", "с")
    local n, unit = text:match("^ *([0-9]+) *([^ 0-9.]+)%.? *$")
    if not unit then
        return nil
    end
    local hours = " h hr hrs hour hours ч час часа часов год година години годин heure heures"
        .. " std stunde stunden hora horas ora ore 시간 小时 小時 "
    local days = " d day days д день дня дней дні днів добу доби сутки суток jour jours"
        .. " tag tage día días dia dias giorno giorni 일 天 "
    local word = " " .. unit .. " "
    if hours:find(word, 1, true) then
        return tonumber(n)
    elseif days:find(word, 1, true) then
        return tonumber(n) * 24
    end
end

local function validDurations(d)
    if type(d) ~= "table" then
        return false
    end
    local previous = 0
    for i = 1, 3 do
        local hours = d[i]
        if not U.finite(hours) or hours <= previous or hours > 365 * 24 or math.floor(hours) ~= hours then
            return false
        end
        previous = hours
    end
    return true
end

local function durationLabels()
    local d = {}
    for i, key in ipairs({ "AUCTION_DURATION_ONE", "AUCTION_DURATION_TWO", "AUCTION_DURATION_THREE" }) do
        d[i] = labelHours(_G[key])
    end
    return d
end

local defaults = { forever = { 2, 8, 24 }, retail = { 12, 24, 48 } }
local active, confirmed, tried = {}, nil, {}
-- Called at setup and on a few lifecycle events if the client's labels loaded late.
-- A saved result is per client family and independent of the player's preferred duration.
-- Each game build is read once, because a patch can change the hours. Labels that cannot
-- be read leave the saved hours. Never save a fallback.
function C.readAuctionHours(settings, event)
    if settings and confirmed == settings then
        return active
    end
    local retail, interface = C.isRetail()
    local family = retail and "retail" or "forever"
    local d = defaults[family]
    if settings and U.finite(interface) and interface > 0 and interface == math.floor(interface) then
        local slots = settings.auctionDurations
        local saved = type(slots) == "table" and slots[family]
        local build = C.clientBuild()
        if validDurations(saved) then
            d = saved
            confirmed = saved.build == build and settings or nil
        end
        if confirmed ~= settings and (not event or not tried[event]) then
            if event then
                tried[event] = true
            end
            local ok, labels = pcall(durationLabels)
            if ok and validDurations(labels) then
                if type(slots) ~= "table" then
                    slots = {}
                    settings.auctionDurations = slots
                end
                labels.build = build
                slots[family] = labels
                d, confirmed = labels, settings
            end
        end
    end
    active[1], active[2], active[3] = d[1], d[2], d[3]
    return active
end
C.readAuctionHours()

function C.auctionHours(index)
    return active[index]
end

function C.maxAuctionHours()
    return active[3]
end

-- The client's version and build, "1.16.1.65432": what is remembered about items holds for one build.
local clientBuild
function C.clientBuild()
    if not clientBuild and GetBuildInfo then
        local version, build = GetBuildInfo()
        clientBuild = tostring(version) .. "." .. tostring(build)
    end
    return clientBuild or "?"
end

local function has(ns, ...)
    if type(ns) ~= "table" then
        return false
    end
    for i = 1, select("#", ...) do
        if ns[select(i, ...)] == nil then
            return false
        end
    end
    return true
end

-- Each capability is read when asked, so a client (or a test) that changes a namespace later is
-- answered as it is now.
local CHECKS = {
    -- The whole auction house in one list (C_AuctionHouse.ReplicateItems and its readers).
    fullScan = function()
        return has(C_AuctionHouse, "ReplicateItems", "GetNumReplicateItems", "GetReplicateItemInfo")
    end,
    -- Commodity searches and purchases (quote and confirm).
    commodities = function()
        return has(C_AuctionHouse, "SendSearchQuery", "GetCommoditySearchResultInfo", "StartCommoditiesPurchase")
    end,
    -- Seconds between full scans the server allows; nil without a full scan.
    replicateCooldown = function()
        return has(C_AuctionHouse, "ReplicateItems") and C.REPLICATE_COOLDOWN or nil
    end,
    spellBook = function()
        return has(C_SpellBook, "IsSpellKnown")
    end,
    item = function()
        return type(C_Item) == "table"
    end,
    container = function()
        return has(C_Container, "GetContainerNumSlots", "GetContainerItemInfo")
    end,
    tradeSkill = function()
        return has(C_TradeSkillUI, "GetAllRecipeIDs", "GetRecipeSchematic")
    end,
    merchantFrame = function()
        return has(C_MerchantFrame, "GetItemInfo")
    end,
    addonMessages = function()
        return has(C_ChatInfo, "SendAddonMessage")
    end,
    -- The WoW Forever client, by its experience presets (Classic / Enhanced). Retail has their names
    -- too since 12.1.7.
    forever = function()
        return not C.isRetail()
            and (Enum and Enum.ForeverExperiencePreset ~= nil or has(C_GameRules, "GetForeverExperiencePreset"))
    end,
    -- Alliance, Horde and the neutral goblin houses each keep their own auctions (WoW Forever).
    -- Without it (Retail) one auction house serves both factions of the realm: the server's house.
    factionHouses = function()
        return C.caps.forever
    end,
    -- Secret values (Retail 12): some answers, a tooltip's item in combat among them, cannot be read.
    secrets = function()
        return type(issecretvalue) == "function"
    end,
}
C.caps = setmetatable({}, {
    __index = function(_, name)
        local check = CHECKS[name]
        if check then
            return check()
        end
    end,
})

-- Whether `v` is a secret value the addon may not read (only clients with secret values have any).
function C.secret(v)
    if type(issecretvalue) ~= "function" then
        return false
    end
    local ok, s = pcall(issecretvalue, v)
    return not ok or s == true
end

-- The name of the merchant or trainer at the open window; nil while the game hides it (UnitName is a
-- secret when names are restricted, and a secret cannot be a table key or be saved).
function C.npcName()
    local name = UnitName and UnitName("npc")
    return not C.secret(name) and name or nil
end

-- Whether `t` is a table the addon may look into. type() calls a secret table a table too, and the game keeps
-- some others closed to addons (canaccesstable). It answers for the function that calls it, not for pcall.
local function open(t)
    return canaccesstable(t)
end
function C.readable(t)
    if type(t) ~= "table" or C.secret(t) then
        return false
    end
    if type(canaccesstable) ~= "function" then
        return true
    end
    local ok, can = pcall(open, t)
    return ok and can == true
end

-- Lets the right mouse button through a frame, so the camera turns over it too. The game refuses this in combat.
function C.passRight(frame)
    if not frame.SetPassThroughButtons or C.combatLockdown() then
        return false
    end
    frame:SetPassThroughButtons("RightButton")
    return true
end

-- A diagnostic reading only. A missing or unreadable flag is unknown.
function C.combatLockdown()
    if type(InCombatLockdown) == "function" then
        local ok, active = pcall(InCombatLockdown)
        if ok and not C.secret(active) and type(active) == "boolean" then
            return active
        end
    end
end

function C.frameRate()
    if type(GetFramerate) == "function" then
        local ok, fps = pcall(GetFramerate)
        if ok and not C.secret(fps) and type(fps) == "number" and fps > 0 and fps < math.huge then
            return fps
        end
    end
end

-- The frame rates the player limits the game to, in front and in the background; nil without a limit.
function C.frameLimits()
    local flag = documented(C_CVar, "GetCVarBool", GetCVarBool)
    local read = documented(C_CVar, "GetCVar", GetCVar)
    if type(flag) ~= "function" or type(read) ~= "function" then
        return nil
    end
    local function limit(switch, name)
        local okOn, on = pcall(flag, switch)
        local ok, value = pcall(read, name)
        if okOn and ok and not C.secret(on) and not C.secret(value) and on == true then
            value = tonumber(value)
            return value and value > 0 and value or nil
        end
    end
    return limit("useMaxFPS", "maxFPS"), limit("useMaxFPSBk", "maxFPSBk")
end

-- What the last frame was spent on, by the game's own profiler, in milliseconds: this addon, all
-- addons, the whole game, and the busiest addons as C.topAddons gives them. nil without a profiler.
function C.lastFrameCost()
    local P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    if not (type(P) == "table" and M and M.LastTime) then
        return nil
    end
    local function read(name, ...)
        local ok, ms = pcall(P[name], ...)
        return ok and U.finite(ms) and ms or nil
    end
    return read("GetAddOnMetric", F.addonName or "ForeverFlip", M.LastTime),
        read("GetOverallMetric", M.LastTime),
        read("GetApplicationMetric", M.LastTime),
        C.topAddons("LastTime", 3)
end

-- The checkbox also works on clients without an accessibility CVar.
function C.reducedMotion()
    if F.db and F.db.settings and F.db.settings.reduceMotion then
        return true
    end
    local get = documented(C_CVar, "GetCVarBool", GetCVarBool)
    if type(get) ~= "function" then
        return false
    end
    local ok, reduced = pcall(get, "reduceMotion")
    return ok and not C.secret(reduced) and reduced == true
end

-- Auctionator
local function auctionatorLoaded()
    if type(Auctionator) ~= "table" then
        return false
    end
    local loaded = documented(C_AddOns, "IsAddOnLoaded", IsAddOnLoaded)
    if not loaded then
        return true
    end
    local ok, ready = pcall(loaded, "Auctionator")
    return ok and ready
end

-- Auctionator 359 unpacks only the active realm into Database.db. Avoid other
-- realms, disabled databases and the neutral house, which has no distinct key.
local function auctionatorPrices(item, side, hardcore)
    local a = Auctionator
    if not a.Constants.IsForever or (side ~= "Alliance" and side ~= "Horde") then
        return
    end
    if
        a.Config
        and a.Config.Options
        and a.Config.Options.NO_PRICE_DATABASE
        and a.Config.Get(a.Config.Options.NO_PRICE_DATABASE)
    then
        return
    end
    local realm = a.Variables.GetConnectedRealmRoot()
    local root = realm:match("^(.+) " .. side .. "$")
    if not root or root == "?" or (root == "HC") ~= hardcore then
        return
    end
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
        -- Auctionator 359 names regional houses by ruleset, without the region.
        -- Do not let an active table for another ruleset cross into this house.
        local rules, active = Enum.GameRule, C_GameRules.IsGameRuleActive
        local pvp, rp = active(rules.PvPRuleset), active(rules.RPRuleset)
        if type(pvp) ~= "boolean" or type(rp) ~= "boolean" or active(rules.HardcoreRuleset) ~= hardcore then
            return
        end
        local expected = pvp and rp and "RPPvP" or pvp and "PvP" or rp and "RP" or hardcore and "HC" or "PvE"
        if root ~= expected or F.Engine.realmName() == "?" then
            return
        end
    elseif not C.connectedRealms()[C.realmKey(root)] then
        return
    end
    local db = AUCTIONATOR_PRICE_DATABASE[realm]
    if type(db) ~= "table" or db.version ~= 2 or db.serialized or a.Database.db ~= db then
        return
    end
    local key = tostring(item.id)
    if item.kind == "gear" then
        -- Our numbers are itemSuffix IDs. Auctionator uses its own indexes.
        -- The base ID pools all endings and is unsafe even for plain gear.
        if not item.suffix or item.suffix == 0 then
            return
        end
        local label
        for bonus, index in pairs(a.Utilities.SuffixBonusIDs) do
            if F.Static.suffixOf[bonus] == item.suffix then
                if label and label ~= index then
                    return
                end
                label = index
            end
        end
        if not label then
            return
        end
        key = "gr:" .. key .. ":" .. label
    end
    return db[key], a.Constants.SCAN_DAY_0
end

function C.auctionatorPrices(item, side, hardcore)
    if item and auctionatorLoaded() then
        local ok, entry, epoch = pcall(auctionatorPrices, item, side, hardcore)
        if ok and type(entry) == "table" and U.finite(epoch) then
            return entry, epoch
        end
    end
end

local function shoppingAPI()
    local api = auctionatorLoaded() and type(Auctionator.API) == "table" and Auctionator.API.v1
    if
        type(api) == "table"
        and type(api.GetShoppingListItems) == "function"
        and type(api.ConvertFromSearchString) == "function"
    then
        return api
    end
end

function C.auctionatorLists()
    local names = {}
    if shoppingAPI() and type(AUCTIONATOR_SHOPPING_LISTS) == "table" then
        for _, list in ipairs(AUCTIONATOR_SHOPPING_LISTS) do
            if type(list) == "table" and type(list.name) == "string" and not list.isTemporary then
                names[#names + 1] = list.name
            end
        end
    end
    return names
end

function C.auctionatorList(name)
    local api = shoppingAPI()
    if api then
        local ok, items = pcall(api.GetShoppingListItems, "ForeverFlip", name)
        if ok and type(items) == "table" then
            return items
        end
    end
end

function C.auctionatorTerm(query)
    local api = shoppingAPI()
    if api then
        local ok, term = pcall(api.ConvertFromSearchString, "ForeverFlip", query)
        if ok and type(term) == "table" then
            return term
        end
    end
end

-- Realms
-- A realm name as the game compares them: no spaces or hyphens, case ignored ("Argent Dawn" and
-- "ArgentDawn" are one realm).
function C.realmKey(name)
    if type(name) ~= "string" then
        return nil
    end
    return (name:gsub("[%s%-']", ""):lower())
end

-- The realms connected to the player's: they share one auction house. Keys as C.realmKey, the
-- player's own realm included; just the own realm without the connected-realm list. Read once a frame, because the
-- lists of other characters ask for every one of them. Do not write into the answer.
local connected = {}
function C.connectedRealms()
    local own = C.realmKey(GetRealmName and GetRealmName())
    local at, ask = GetTime and GetTime(), GetAutoCompleteRealms
    if at and connected.at == at and connected.own == own and connected.ask == ask then
        return connected.set
    end
    local set = {}
    connected.at, connected.own, connected.ask, connected.set = at, own, ask, set
    if own then
        set[own] = true
    end
    if type(GetAutoCompleteRealms) == "function" then
        local ok, list = pcall(GetAutoCompleteRealms)
        if ok and type(list) == "table" then
            for _, name in ipairs(list) do
                local key = C.realmKey(name)
                if key then
                    set[key] = true
                end
            end
        end
    end
    return set
end

-- Spells
-- Whether the character knows spell `id`: true, false, or nil when no answer (Crafting: a recipe's
-- ID is its spell's). No answer reads as "not known" to the callers.
function C.spellKnown(id)
    local S = C_SpellBook
    local known = S and S.IsSpellKnown
    if not known and not S then
        known = IsSpellKnown -- the deprecated fallback, only without the namespace
    end
    if not known then
        return nil
    end
    local ok, learned = pcall(known, id)
    if ok and type(learned) == "boolean" then
        return learned
    end
    return nil
end

-- Whether the player's own spell book holds spell `id` (Disenchant): true or false.
function C.playerSpell(id)
    -- C_SpellBook first: the bare IsPlayerSpell/IsSpellKnown are the deprecated fallbacks the client
    -- installs only while `loadDeprecationFallbacks` is on, and they mean the same thing.
    local known = C_SpellBook and C_SpellBook.IsSpellKnown
    if known then
        local ok, learned = pcall(known, id, Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player)
        return ok and learned or false
    end
    if IsPlayerSpell then
        local ok, learned = pcall(IsPlayerSpell, id)
        if ok and learned then
            return true
        end
    end
    if IsSpellKnown then
        local ok, learned = pcall(IsSpellKnown, id)
        return ok and learned or false
    end
    return false
end

-- Item links
-- The game's Shift-click calls ChatFrameUtil.InsertLink; ChatEdit_InsertLink is a deprecated alias
-- of it on WoW Forever and Retail, so a hook on the alias never hears of a click.
function C.insertLink(link)
    local util = ChatFrameUtil
    if util and util.InsertLink then
        return util.InsertLink(link)
    end
    return ChatEdit_InsertLink and ChatEdit_InsertLink(link) or false
end

-- Whether a chat line is being typed: a Shift-click then belongs to it.
function C.typingChat()
    local util = ChatFrameUtil
    local active = util and util.GetActiveWindow or ChatEdit_GetActiveWindow
    return active ~= nil and active() ~= nil
end

-- Whether the field being typed in took the link of a Shift-click: a chat line, a macro, the
-- professions' search or a community's chat, in the order the game itself offers it.
function C.linkTaken()
    local function typing(box)
        return type(box) == "table" and box.HasFocus and box:HasFocus() or false
    end
    local craft = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local recipes = craft and craft.RecipeList
    return C.typingChat()
        or typing(MacroFrameText)
        or typing(recipes and recipes.SearchBox)
        or typing(CommunitiesFrame and CommunitiesFrame.ChatEditBox)
end

-- A Shift-click on a stack nobody takes the link of opens the game's window to split the stack, right
-- after the click. The addon has used the link, so that window is closed again.
function C.keepStack()
    local split = StackSplitFrame
    if split and not split:IsShown() and C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if split:IsShown() then
                split:Hide()
            end
        end)
    end
end

function C.onInsertLink(fn)
    if not hooksecurefunc then
        return
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then
        hooksecurefunc(ChatFrameUtil, "InsertLink", fn)
    elseif ChatEdit_InsertLink then
        hooksecurefunc("ChatEdit_InsertLink", fn)
    end
end

-- Items
-- A spell's icon, or nil.
function C.spellTexture(spell)
    local get = documented(C_Spell, "GetSpellTexture", GetSpellTexture)
    if get then
        return get(spell)
    end
end

-- A spell's name in the client's language, or nil.
function C.spellName(spell)
    if C_Spell then
        return C_Spell.GetSpellName and C_Spell.GetSpellName(spell) or nil
    end
    return GetSpellInfo and GetSpellInfo(spell) or nil
end

-- What the open profession trainer teaches: { name, cost, skill, item }, for the services its window
-- lists. nil at a class trainer and without the calls.
function C.trainerServices()
    if not (IsTradeskillTrainer and GetNumTrainerServices and GetTrainerServiceInfo and GetTrainerServiceCost) then
        return nil
    end
    local ok, trades = pcall(IsTradeskillTrainer)
    if not ok or not trades then
        return nil
    end
    local out = {}
    for i = 1, tonumber(GetNumTrainerServices()) or 0 do
        local link = GetTrainerServiceItemLink and GetTrainerServiceItemLink(i)
        local skill = GetTrainerServiceSkillReq and select(2, GetTrainerServiceSkillReq(i))
        out[#out + 1] = {
            name = GetTrainerServiceInfo(i),
            cost = GetTrainerServiceCost(i),
            skill = skill,
            item = type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil,
        }
    end
    return out
end

-- The names of the other add-ons that are loaded, for the bug report.
function C.loadedAddons()
    local count = documented(C_AddOns, "GetNumAddOns", GetNumAddOns)
    local info = documented(C_AddOns, "GetAddOnInfo", GetAddOnInfo)
    local loaded = documented(C_AddOns, "IsAddOnLoaded", IsAddOnLoaded)
    local out = {}
    if not (count and info and loaded) then
        return out
    end
    for i = 1, count() do
        local name = info(i)
        if name and name ~= "ForeverFlip" and not name:find("^Blizzard_") and loaded(i) then
            out[#out + 1] = name
        end
    end
    return out
end

-- The addons that took the most processor time by a profiler metric ("PeakTime", "SessionAverageTime"),
-- as { name, milliseconds } pairs; nil where the client has no addon profiler. Reading it changes
-- nothing: it is the game's own measurement, the one behind the Game Menu's CPU lines.
function C.topAddons(which, count)
    local P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    if not (type(P) == "table" and P.GetTopKAddOnsForMetric and M and M[which]) then
        return nil
    end
    local ok, list = pcall(P.GetTopKAddOnsForMetric, M[which], count)
    if not ok or type(list) ~= "table" then
        return nil
    end
    local out = {}
    for _, r in ipairs(list) do
        if type(r) == "table" and type(r.addOnName) == "string" and U.finite(r.metricValue) then
            out[#out + 1] = { r.addOnName, r.metricValue }
        end
    end
    return out
end

-- fn(...) as pcall runs it, measured by the game's profiler: the kilobytes it allocated, then pcall's
-- answer. The profiler counts what was allocated, so a collection in the middle of a long job does not
-- hide it, as it does from the difference in memory (Log.kb). Kilobytes are nil without the call.
-- Each measurement makes a table, so only DEV mode's long jobs ask for it.
local ran, refused = false, false
local function guarded(fn, ...)
    ran = true
    return pcall(fn, ...)
end

local function measured(done, results, ...)
    if done then
        local bytes = type(results) == "table" and results.allocatedBytes
        return U.finite(bytes) and bytes / 1024 or nil, ...
    end
    -- `guarded` raises nothing, so this error is the profiler's own: it is not asked again.
    refused = true
    return nil, false, results
end

function C.measure(fn, ...)
    local call = type(C_AddOnProfiler) == "table" and C_AddOnProfiler.MeasureCall
    if type(call) ~= "function" or refused then
        return nil, pcall(fn, ...)
    end
    ran = false
    local kb, ok, a, b = measured(pcall(call, guarded, fn, ...))
    if refused and not ran then
        return nil, pcall(fn, ...)
    end
    return kb, ok, a, b
end

-- `t` and the tables in it made read-only by the game, so a line that writes into a constant table
-- raises an error where it is, not a wrong number later. False where the client has no such call.
function C.freeze(t, seen)
    local freeze = table.freeze
    if type(freeze) ~= "function" then
        return false
    end
    seen = seen or {}
    if seen[t] then
        return true
    end
    seen[t] = true
    for _, v in pairs(t) do
        if type(v) == "table" then
            C.freeze(v, seen)
        end
    end
    return (pcall(freeze, t))
end

-- GetItemInfo moved to C_Item on the WoW Forever client; the global may be missing. The last three
-- (subclass, bind type, expansion) are Retail's: the expansion decides what an item disenchants into.
-- On WoW Forever a recipe's or manual's tooltip hands out the link of the item it makes, through
-- GetItem and at times the data's hyperlink, while the tooltip data's id is the recipe the player
-- points at; without this check the recipe showed the crafted item's prices (issue #15).
function C.tooltipLink(tooltip, data)
    local secret = C.secret
    -- GetItem is the game's own Lua. In combat in an instance it looks into values kept secret and raises
    -- in the addon's name: this tooltip cannot be read then, which is no error to report.
    local ok, _, link = pcall(tooltip.GetItem, tooltip)
    if not ok or secret(link) then
        return nil
    end
    local want = C.readable(data) and data.id or nil
    if secret(want) or type(want) ~= "number" then
        return type(link) == "string" and link or nil
    end
    if type(link) == "string" and tonumber(link:match("item:(%d+)")) == want then
        return link
    end
    local hyperlink = data.hyperlink
    if not secret(hyperlink) and type(hyperlink) == "string" and tonumber(hyperlink:match("item:(%d+)")) == want then
        return hyperlink
    end
    local _, known = C.itemInfo(want)
    return type(known) == "string" and known or "item:" .. want
end

-- Items asked for by name before the client loaded them: their ITEM_DATA_LOAD_RESULT redraws the
-- window at the next one-second tick (Core, C.nameArrived). Other addons load items by the
-- hundred a second, and theirs need no redraw of ours.
local unnamed = {}
function C.nameArrived(id)
    if unnamed[id] then
        unnamed[id] = nil
        return true
    end
    return false
end

function C.itemInfo(id)
    local get = documented(C_Item, "GetItemInfo", GetItemInfo)
    if not get then
        return nil
    end
    local ok, name, link, quality, level, minLevel, itemType, subType, stack, equip, texture, sellPrice, classID, subclassID, bind, expansion =
        pcall(get, id)
    if not ok then
        return nil
    end
    if name == nil and type(id) == "number" then
        unnamed[id] = true
    end
    return name,
        link,
        quality,
        level,
        minLevel,
        itemType,
        subType,
        stack,
        equip,
        texture,
        sellPrice,
        classID,
        subclassID,
        bind,
        expansion
end

-- True for a cosmetic item (an appearance for the collection, item level 1): it looks like a weapon
-- or armor piece but cannot be disenchanted. False when unknown or the client has no such check.
function C.cosmetic(id)
    local check = C_Item and C_Item.IsCosmeticItem
    if not check or not id then
        return false
    end
    local ok, yes = pcall(check, id)
    return ok and yes == true
end

-- Units of an item the player has: in the bags, and with `bank` the bank too (as last seen); 0
-- when unknown. `shared`: with Retail's reagent and warband banks, from which a craft takes its materials.
function C.itemCount(id, bank, shared)
    -- The documented form takes the item as ItemInfo (an ID is accepted); the bare GetItemCount is
    -- its deprecated fallback, kept for a client that does not have C_Item.
    local count = documented(C_Item, "GetItemCount", GetItemCount)
    if not count then
        return 0
    end
    shared = shared and C.isRetail() or false
    local ok, n = pcall(count, id, bank, false, shared, shared)
    return ok and U.finite(n) and n or 0
end

-- The spell that using the item casts; nil without one, or while the game has not loaded the item.
function C.itemSpell(id)
    local read = C_Item and C_Item.GetItemSpell
    if not read then
        return nil
    end
    local ok, _, spell = pcall(read, id)
    return ok and U.finite(spell) and spell or nil
end

-- How much of a currency the character has; 0 when unknown.
function C.currency(id)
    local read = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo
    local ok, info
    if read then
        ok, info = pcall(read, id)
    end
    return ok and type(info) == "table" and U.finite(info.quantity) and info.quantity or 0
end

-- The icon of an item's crafting quality (its tier) as text, the way the game's own auction house writes it behind
-- the name; nil for an item without one. A reagent's comes with its ID, a crafted piece's with the bonuses of its link.
function C.tierIcon(id, link)
    local T = C_TradeSkillUI
    if not T or not C.isRetail() then
        return nil
    end
    local item = link or id
    for _, name in ipairs({ "GetItemReagentQualityInfo", "GetItemCraftedQualityInfo" }) do
        local ok, info
        if item and T[name] then
            ok, info = pcall(T[name], name == "GetItemReagentQualityInfo" and id or item)
        end
        if ok and type(info) == "table" and type(info.iconChat) == "string" and CreateAtlasMarkup then
            return CreateAtlasMarkup(info.iconChat, 17, 15, 1, 0)
        end
    end
    local title = U.linkTitle(link)
    return title and title:match("|A.-|a")
end

function C.itemIcon(id)
    if C_Item and C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(id)
    end
    return 134400
end

local ACCOUNT_BINDS = { [7] = true, [8] = true, [9] = true } -- heirloom and warband binds

-- Gear bound to the account (heirlooms, warband pieces) goes to an alt instead of a merchant. A
-- "warband until equipped" piece stops being one once worn, so with its bag slot (loc) the piece
-- itself is asked; the item type answers only without one.
function C.accountBound(id, loc)
    if C_Item.IsItemBindToAccount and C_Item.IsItemBindToAccount(id) then
        return true
    end
    local bind = select(14, U.itemInfo(id))
    if loc and C_Item.IsBoundToAccountUntilEquip then
        local ok, untilEquip = pcall(C_Item.IsBoundToAccountUntilEquip, loc)
        if ok then
            return untilEquip == true or (bind ~= 9 and ACCOUNT_BINDS[bind] == true)
        end
    end
    if C_Item.IsItemBindToAccountUntilEquip and C_Item.IsItemBindToAccountUntilEquip(id) then
        return true
    end
    return ACCOUNT_BINDS[bind] == true
end

function C.itemStats(link)
    local read = C_Item and C_Item.GetItemStats
    if read then
        local ok, stats = pcall(read, link)
        if ok and type(stats) == "table" then
            return stats
        end
    end
end

-- A failed instant lookup leaves the category unknown. Browse can try the full item data later.
function C.itemClass(id)
    local read = C_Item and C_Item.GetItemInfoInstant
    if read then
        local ok, _, _, _, equip, _, class, sub = pcall(read, id)
        if ok then
            return class, sub, equip, true
        end
    end
end

function C.inventoryType(id)
    local read = C_Item and C_Item.GetItemInventoryTypeByID
    if read then
        local ok, slot = pcall(read, id)
        if ok and U.finite(slot) then
            return slot
        end
    end
end

function C.itemExists(id)
    local exists = C_Item and C_Item.DoesItemExistByID
    if exists then
        local ok, yes = pcall(exists, id)
        return ok and yes
    end
end

-- nil means the client cannot answer. Only a definite cache miss should delay a scan row.
function C.itemCached(id)
    local cached = C_Item and C_Item.IsItemDataCachedByID
    if cached then
        local ok, yes = pcall(cached, id)
        if ok then
            return not not yes
        end
    end
end

function C.requestItem(id)
    if C_Item and C_Item.RequestLoadItemDataByID then
        -- If the game refuses the request, the item stays unnamed until the next scan.
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
end

-- Bags
-- Slots of bag `bag` (0 without the container API) and the item in a slot (ContainerItemInfo or nil).
function C.bagSlots(bag)
    if not C_Container then
        return 0
    end
    return C_Container.GetContainerNumSlots(bag) or 0
end

function C.bagItem(bag, slot)
    return C_Container and C_Container.GetContainerItemInfo(bag, slot)
end

-- Whether the slot holds a piece of an equipment set the player saved.
function C.inEquipmentSet(bag, slot)
    local ask = C_Container and C_Container.GetContainerItemEquipmentSetInfo
    if not ask then
        return false
    end
    local ok, inSet = pcall(ask, bag, slot)
    return ok and not C.secret(inSet) and inSet == true
end

-- What the quests in the log ask to bring: item name -> units. An objective names its item in the text only,
-- as "0/10 Boar Meat" or "Boar Meat: 0/10". One already filled counts too, because the quest still takes the items.
function C.questItems()
    local out, log = {}, C_QuestLog
    if not (log and log.GetNumQuestLogEntries and log.GetInfo and log.GetQuestObjectives) then
        return out
    end
    local ok = pcall(function()
        for i = 1, log.GetNumQuestLogEntries() do
            local quest = log.GetInfo(i)
            local shown = quest and quest.questID and not quest.isHeader and not quest.isHidden
            for _, o in ipairs(shown and log.GetQuestObjectives(quest.questID) or {}) do
                if o.type == "item" and U.finite(o.numRequired) and not C.secret(o.text) then
                    local name = o.text:gsub("%d+%s*/%s*%d+", "", 1):gsub("^[%s:]+", ""):gsub("[%s:]+$", "")
                    if name ~= "" then
                        out[name] = (out[name] or 0) + o.numRequired
                    end
                end
            end
        end
    end)
    return ok and out or {}
end

function C.currentGuid(bag, slot, info, location)
    if not location and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        local ok, value = pcall(ItemLocation.CreateFromBagAndSlot, ItemLocation, bag, slot)
        if ok then
            location = value
        end
    end
    if C_Item and C_Item.GetItemGUID and location then
        local ok, value = pcall(C_Item.GetItemGUID, location)
        if ok and type(value) == "string" and value ~= "" then
            return value
        end
    end
    if info and type(info.itemGUID) == "string" and info.itemGUID ~= "" then
        return info.itemGUID
    end
end

-- Free slots of the general bags (bags 0-4 of bag family 0) for a mail item or a merchant purchase.
-- A quiver, ammo pouch, soul bag or herb bag holds only its own kind of item: counted as room, the
-- game refused the take or the purchase with the other bags full. A client that tells no family
-- counts every bag.
function C.freeBagSlots()
    local get = C_Container and C_Container.GetContainerNumFreeSlots
    if not get then
        return 0
    end
    local free = 0
    for bag = 0, 4 do
        local n, family = get(bag)
        if U.finite(n) and n > 0 and (family == nil or family == 0) then
            free = free + n
        end
    end
    return free
end

-- The free slots a crafting reagent can go to: the general bags' and the reagent bag's.
function C.freeReagentSlots()
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    local get = reagent and reagent > 4 and C_Container and C_Container.GetContainerNumFreeSlots
    local n = get and get(reagent)
    return C.freeBagSlots() + (U.finite(n) and n or 0)
end

-- How many units of an item the bags still take, a stack holding `stack` of them: the free slots, the
-- reagent bag's for a crafting reagent, and what its stacks in the bags lack.
function C.roomFor(id, stack)
    if stack == math.huge then
        return math.huge
    end
    local slots, room = select(17, U.itemInfo(id)) and C.freeReagentSlots() or C.freeBagSlots(), 0
    for _, bag in ipairs(C.bagIndexes()) do
        for slot = 1, stack > 1 and C.bagSlots(bag) or 0 do
            local info = C.bagItem(bag, slot)
            if info and info.itemID == id then
                room = room + math.max(0, stack - (info.stackCount or 1))
            end
        end
    end
    return slots * stack + room
end

-- The bags a character carries: the backpack, bags 1-4 and the reagent bag where the client has one
-- (Enum.BagIndex.ReagentBag, 5 on WoW Forever).
function C.bagIndexes()
    local list = { 0, 1, 2, 3, 4 }
    local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
    if reagent and reagent > 4 then
        list[#list + 1] = reagent
    end
    return list
end

-- The bank's containers, readable while it is open. WoW Forever and Retail number them by
-- Enum.BagIndex: the bank's own slots are Characterbanktab (-2), its bags CharacterBankTab_1-9
-- (6-14); -1 is the keyring there and 5 the reagent bag. An older client without that enum keeps
-- the classic layout: BANK_CONTAINER (-1) and the bags after the carried ones. The warband bank
-- (Accountbanktab) is left out: it is not one character's.
function C.bankIndexes()
    local index = Enum and Enum.BagIndex
    if index and index.CharacterBankTab_1 then
        local list = {}
        if index.Characterbanktab then
            list[1] = index.Characterbanktab
        end
        for b = index.CharacterBankTab_1, index.CharacterBankTab_9 or index.CharacterBankTab_1 + 8 do
            list[#list + 1] = b
        end
        return list
    end
    local list = { BANK_CONTAINER or -1 }
    local first = (NUM_BAG_SLOTS or 4) + 1
    for b = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do
        list[#list + 1] = b
    end
    return list
end

-- Uses the item in a slot: sells it while a merchant is open.
function C.useBagItem(bag, slot)
    F.Log.devTrace("bag.use", "bag %s slot %s", tostring(bag), tostring(slot))
    C_Container.UseContainerItem(bag, slot)
end

-- The letter being written: whether this client lets an addon attach to it, its free places, and one
-- stack put into a place. Who gets it and the sending stay with the player and the game's window.
function C.canAttach()
    return C_Container ~= nil
        and C_Container.PickupContainerItem ~= nil
        and ClickSendMailItemButton ~= nil
        and HasSendMailItem ~= nil
        and CursorHasItem ~= nil
end

function C.letterPlaces()
    local free = {}
    for i = 1, C.canAttach() and (ATTACHMENTS_MAX_SEND or 12) or 0 do
        if not HasSendMailItem(i) then
            free[#free + 1] = i
        end
    end
    return free
end

function C.attachBagItem(bag, slot, place)
    if CursorHasItem() then
        return false -- the player holds something: it would be dropped into the letter
    end
    C_Container.PickupContainerItem(bag, slot)
    ClickSendMailItemButton(place)
    if CursorHasItem() then
        ClearCursor() -- refused: back into its slot
        return false
    end
    return true
end

-- `key` with the modifiers held now, in the words and the order of the game's key bindings:
-- "ALT-CTRL-SHIFT-B".
function C.withModifiers(key)
    local prefix = ""
    if IsAltKeyDown and IsAltKeyDown() then
        prefix = prefix .. "ALT-"
    end
    if IsControlKeyDown and IsControlKeyDown() then
        prefix = prefix .. "CTRL-"
    end
    if IsShiftKeyDown and IsShiftKeyDown() then
        prefix = prefix .. "SHIFT-"
    end
    return prefix .. key
end

-- A left or right click made with a modifier held, named like a key binding: "ALT-BUTTON1". nil for any
-- other click. The game takes no binding on these two buttons, so this one is a setting (keepClick).
local CLICKS = { LeftButton = "BUTTON1", RightButton = "BUTTON2" }
function C.clickName(mouse)
    local button = CLICKS[mouse]
    local name = button and C.withModifiers(button)
    return name ~= button and name or nil
end

-- Addons that open, search for or attach a bag item on Alt + Left-click while the auction house or a
-- mailbox is open.
local ALT_CLICK = {
    auction = { "Auctionator", "Goldwright", "Auc-Advanced", "auxForever", "aux-addon" },
    mail = { "Postal" },
}
function C.altClickTaken(place)
    local loaded = documented(C_AddOns, "IsAddOnLoaded", IsAddOnLoaded)
    for _, name in ipairs(loaded and ALT_CLICK[place] or {}) do
        local ok, on = pcall(loaded, name)
        if ok and on then
            return true
        end
    end
    return false
end

-- fn(bag, slot, click) after a click with a modifier on an item in the bags (C.clickName). The game's bag
-- buttons, and those bag addons make from them, end every such click in this function. Only the item's
-- place is read.
function C.onBagClick(fn)
    if not hooksecurefunc or type(HandleModifiedItemClick) ~= "function" then
        return false
    end
    hooksecurefunc("HandleModifiedItemClick", function(_, place)
        if type(place) ~= "table" then
            return
        end
        local click = C.clickName(GetMouseButtonClicked and GetMouseButtonClicked() or "LeftButton")
        local bag, slot = place.bagID, place.slotIndex
        if click and bag and slot then
            fn(bag, slot, click)
        end
    end)
    return true
end

-- A click with a modifier on an item in a list of ours does what it does on the game's own items:
-- Ctrl opens the dressing room, Shift links the item in the chat. With a bag slot, the player's own
-- click keeps it (C.onBagClick). True when the game took the click.
function C.itemClick(link, bag, slot)
    if not link or type(HandleModifiedItemClick) ~= "function" then
        return false
    end
    local place = bag and slot and ItemLocation and ItemLocation:CreateFromBagAndSlot(bag, slot) or nil
    return HandleModifiedItemClick(link, place) and true or false
end

-- Whether the client's dressing room can show the item; nil when it cannot say.
function C.dressable(link)
    if not link or not C_Item or not C_Item.IsDressableItemByID then
        return nil
    end
    local ok, can = pcall(C_Item.IsDressableItemByID, link)
    if ok then
        return can and true or false
    end
end

-- The bag and slot of the item under a tooltip, when its owner is one of the game's bag buttons (bag
-- addons build on the same button) or a row of ours that takes the same click (`altKeeps`): the places
-- where a click keeps an item.
function C.tooltipSlot(tooltip)
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    if C.secret(owner) or type(owner) ~= "table" then
        return nil
    end
    local bag, slot
    if rawget(owner, "altKeeps") then
        bag, slot = rawget(owner, "bag"), rawget(owner, "slot")
    else
        if not owner.GetBagID or not owner.GetID then
            return nil
        end
        local ok, b, s = pcall(function()
            return owner:GetBagID(), owner:GetID()
        end)
        bag, slot = ok and b or nil, ok and s or nil
    end
    if not (U.finite(bag) and U.finite(slot)) then
        return nil
    end
    for _, carried in ipairs(C.bagIndexes()) do
        if carried == bag then
            return bag, slot
        end
    end
end

-- fn(bag, slot) after every use of a bag item, the player's right-click too. A post-hook: the call
-- itself is the game's own.
function C.onUseBagItem(fn)
    if not hooksecurefunc or not C_Container or not C_Container.UseContainerItem then
        return false
    end
    hooksecurefunc(C_Container, "UseContainerItem", fn)
    return true
end

-- Whether a line of the game's own tooltip of the item passes `test`: true, false, or nil when the
-- client cannot say. Asked only of a loaded item: an unloaded one's tooltip lacks its lines.
local function tooltipHas(id, test)
    if not C_TooltipInfo or not C_TooltipInfo.GetItemByID then
        return nil
    end
    local ok, found = pcall(function()
        local data = C_TooltipInfo.GetItemByID(id)
        if not data or not data.lines or #data.lines == 0 then
            return nil
        end
        for _, line in ipairs(data.lines) do
            if test(line) then
                return true
            end
        end
        return false
    end)
    if ok then
        return found
    end
end

function C.tooltipSellLine(id)
    return tooltipHas(id, function(line)
        return type(line.price) == "number"
    end)
end
function C.tooltipLocked(id)
    return tooltipHas(id, function(line)
        return LOCKED ~= nil and line.leftText == LOCKED
    end)
end

-- "Unique (%d)" and "Unique: %s (%d)" in the client's language, as patterns that catch the number.
local limitPatterns
local function carryPatterns()
    if not limitPatterns then
        limitPatterns = {}
        for _, name in ipairs({ "ITEM_UNIQUE_MULTIPLE", "ITEM_LIMIT_CATEGORY" }) do
            local template = _G[name]
            if type(template) == "string" then
                local s = template:gsub("%%%d*%$?s", "\1"):gsub("%%%d*%$?d", "\2")
                s = s:gsub("[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0"):gsub("\1", ".-"):gsub("\2", "(%%d+)")
                limitPatterns[#limitPatterns + 1] = "^" .. s .. "$"
            end
        end
    end
    return limitPatterns
end

-- How many of an item the player can carry at once, or false when any number. Asked only of a loaded
-- item. The tooltip answers first: it says "Unique" for one in the bags and bank and
-- "Unique-Equipped" for one worn, where the item call has a single flag.
function C.carryLimit(id)
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, limit = pcall(function()
            local data = C_TooltipInfo.GetItemByID(id)
            if not data or not data.lines or #data.lines == 0 then
                return nil
            end
            for _, line in ipairs(data.lines) do
                local text = line.leftText
                if type(text) == "string" then
                    if text == ITEM_UNIQUE then
                        return 1
                    end
                    for _, pattern in ipairs(carryPatterns()) do
                        local n = tonumber(text:match(pattern))
                        if n and n > 0 then
                            return n
                        end
                    end
                end
            end
            return false
        end)
        if ok and limit ~= nil then
            return limit
        end
    end
    if C_Item and C_Item.GetItemUniquenessByID then
        local ok, unique = pcall(function()
            return C_Item.GetItemUniquenessByID(id) == true
        end)
        return ok and unique and 1 or false
    end
    return false
end

-- Merchants
-- Forever Flip's own merchant window reads the merchant through these. The goods and buyback
-- calls have no C_ form on this client (C_MerchantFrame has only item info, junk and buyback ids),
-- so the plain functions are used.

-- One of the merchant's goods for our window: name, icon, price and stack, or nil.
function C.merchantGoods(i)
    local info
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, value = pcall(C_MerchantFrame.GetItemInfo, i)
        info = ok and value or nil
    end
    if type(info) ~= "table" then
        local name, price, stack, available, purchasable, extended = C.merchantItem(i)
        if not name then
            return nil
        end
        info = {
            name = name,
            price = price,
            stackCount = stack,
            numAvailable = available,
            isPurchasable = purchasable,
            hasExtendedCost = extended,
        }
    end
    return {
        name = info.name,
        texture = info.texture,
        price = info.price or 0,
        stack = info.stackCount or 1,
        available = info.numAvailable or -1,
        purchasable = info.isPurchasable ~= false,
        usable = info.isUsable ~= false,
        extended = info.hasExtendedCost and true or false,
        link = GetMerchantItemLink and GetMerchantItemLink(i) or nil,
    }
end

-- The number of one of the merchant's goods. His link comes only once the client has loaded the item, the number
-- with the window itself.
function C.merchantItemID(i)
    local id = GetMerchantItemID and GetMerchantItemID(i)
    if id then
        return id
    end
    local link = GetMerchantItemLink and GetMerchantItemLink(i)
    return link and tonumber(link:match("item:(%d+)"))
end

-- Whether the window shows all he sells. The game's filter starts on the player's class, and merchants of gear still
-- show the gear of every class under it; a specialization or "Binds when equipped" hides the rest.
function C.merchantShowsAll()
    local filter = GetMerchantFilter and GetMerchantFilter()
    return filter == nil or filter == LE_LOOT_FILTER_ALL or filter == LE_LOOT_FILTER_CLASS
end

function C.merchantCount()
    return GetMerchantNumItems and GetMerchantNumItems() or 0
end

-- Buys `qty` of the merchant's item `i`: a direct click of the player's only.
function C.merchantBuy(i, qty)
    if BuyMerchantItem then
        BuyMerchantItem(i, qty)
        return true
    end
    return false
end

-- Whether the player can pay for one of the merchant's item `i` now: its money, and the tokens or
-- items it costs, which only the game counts.
function C.merchantAffords(i, price)
    if (price or 0) > (GetMoney and GetMoney() or 0) then
        return false
    end
    if not CanAffordMerchantItem then
        return true
    end
    local ok, affords = pcall(CanAffordMerchantItem, i)
    return not ok or affords ~= false
end

function C.buybackCount()
    return GetNumBuybackItems and GetNumBuybackItems() or 0
end

-- One item the player sold here and can buy back: name, icon, price, count and link.
function C.buybackGoods(i)
    if not GetBuybackItemInfo then
        return nil
    end
    local name, texture, price, quantity = GetBuybackItemInfo(i)
    if not name then
        return nil
    end
    return {
        name = name,
        texture = texture,
        price = price or 0,
        stack = quantity or 1,
        link = GetBuybackItemLink and GetBuybackItemLink(i) or nil,
    }
end

function C.buyback(i)
    if BuybackItem then
        BuybackItem(i)
        return true
    end
    return false
end

-- The cost to repair all gear here, or nil where this merchant does not repair.
function C.repairCost()
    if not (CanMerchantRepair and CanMerchantRepair()) or not GetRepairAllCost then
        return nil
    end
    local cost, needed = GetRepairAllCost()
    return needed and cost or 0
end

function C.repairAll()
    if RepairAllItems then
        RepairAllItems(false)
        return true
    end
    return false
end

-- Ends the talk with the merchant, as its own window's close button does.
function C.closeMerchant()
    if CloseMerchant then
        CloseMerchant()
    end
end

-- Merchant item info: C_MerchantFrame on modern clients (the global may be missing, as GetItemInfo
-- is on WoW Forever), the old global otherwise.
function C.merchantItem(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
        if not ok or type(info) ~= "table" then
            return nil
        end
        return info.name, info.price, info.stackCount, info.numAvailable, info.isPurchasable, info.hasExtendedCost
    end
    ---@diagnostic disable-next-line: deprecated
    if GetMerchantItemInfo then
        ---@diagnostic disable-next-line: deprecated
        local ok, name, _, price, quantity, available, purchasable, _, extended = pcall(GetMerchantItemInfo, i)
        if ok then
            return name, price, quantity, available, purchasable, extended
        end
    end
end

-- Lossless Deflate of a string (C_EncodingUtil). Nil when the client has no such call or it fails:
-- the caller then keeps the text as it is.
local function encoding(name)
    local ns = C_EncodingUtil
    return type(ns) == "table" and type(ns[name]) == "function" and ns[name] or nil
end

function C.canCompress()
    return encoding("CompressString") ~= nil and encoding("DecompressString") ~= nil
end

function C.canPack()
    return C.canCompress() and encoding("EncodeBase64") ~= nil and encoding("DecodeBase64") ~= nil
end

-- Whether a text C.packText wrote can be read in this client.
function C.canUnpack()
    return encoding("DecodeBase64") ~= nil and encoding("DecompressString") ~= nil
end

function C.deflate(text)
    local fn = encoding("CompressString")
    if not fn or type(text) ~= "string" then
        return nil
    end
    local ok, out = pcall(fn, text)
    return ok and type(out) == "string" and out or nil
end

function C.inflate(data)
    local fn = encoding("DecompressString")
    if not fn or type(data) ~= "string" then
        return nil
    end
    local ok, out = pcall(fn, data)
    return ok and type(out) == "string" and out or nil
end

-- A long text as the saved file can hold it compressed: Deflate, the fast level because the player
-- waits for a logout, then Base64, since the file cannot keep every byte as it is. Read back and
-- compared before it is trusted. Nil when any step is missing or fails. `small`: the ordinary level,
-- for a text that takes longer to send than to pack.
function C.packText(text, small)
    local shrink, encode = encoding("CompressString"), encoding("EncodeBase64")
    if not shrink or not encode or type(text) ~= "string" then
        return nil
    end
    local method = Enum and Enum.CompressionMethod and Enum.CompressionMethod.Deflate
    local level = not small and Enum and Enum.CompressionLevel and Enum.CompressionLevel.OptimizeForSpeed
    local ok, out = pcall(function()
        return encode(method and level and shrink(text, method, level) or shrink(text))
    end)
    if ok and type(out) == "string" and C.unpackText(out) == text then
        return out
    end
end

-- What this client does with the newer calls, for /ff client: which exist, and whether those the
-- addon relies on work. The tests have none of them, so only a run in the game can tell.
function C.checkClient(text, icon)
    local out = { have = {}, missing = {} }
    local texture = CreateFrame and CreateFrame("Frame"):CreateTexture()
    for _, call in ipairs({
        { "table.create", table.create },
        { "table.freeze", table.freeze },
        { "C_AddOnProfiler.MeasureCall", type(C_AddOnProfiler) == "table" and C_AddOnProfiler.MeasureCall },
        { "C_EncodingUtil.CompressString", encoding("CompressString") },
        { "C_EncodingUtil.DecompressString", encoding("DecompressString") },
        { "C_EncodingUtil.EncodeBase64", encoding("EncodeBase64") },
        { "C_EncodingUtil.DecodeBase64", encoding("DecodeBase64") },
        { "C_Intl.CompareStrings", type(C_Intl) == "table" and C_Intl.CompareStrings },
        {
            "C_DurationUtil.CreateDurationTextBinding",
            type(C_DurationUtil) == "table" and C_DurationUtil.CreateDurationTextBinding,
        },
        { "Texture:SetSVG", texture and texture.SetSVG },
    }) do
        local list = type(call[2]) == "function" and out.have or out.missing
        list[#list + 1] = call[1]
    end
    -- Bytes above 127 that count as digits make the readers of pasted texts take them for numbers.
    out.digits = ("\185"):find("%d") ~= nil
    local frozen = { 1 }
    out.frozen = C.freeze(frozen) and not pcall(function()
        frozen[2] = 2
    end)
    out.kb = C.measure(function()
        return string.rep("x", 100000)
    end)
    local clock = debugprofilestop or function()
        return 0
    end
    local t0 = clock()
    local packed = C.packText(text)
    local t1 = clock()
    out.size, out.packed, out.packMs = #text, packed and #packed, t1 - t0
    if packed then
        out.same = C.unpackText(packed) == text
        out.unpackMs = clock() - t1
    end
    if texture and texture.SetSVG then
        local ok, loaded = pcall(texture.SetSVG, texture, icon)
        out.svg = ok and loaded and true or false
    end
    return out
end

function C.unpackText(data)
    local decode = encoding("DecodeBase64")
    if not decode or type(data) ~= "string" then
        return nil
    end
    local ok, out = pcall(decode, data)
    return ok and C.inflate(out) or nil
end

-- Maps, riding and loot (Farm)
-- What the client answers, or nothing: the function may be missing, fail, or answer with a secret value.
local function told(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, a, b, c, d = pcall(fn, ...)
    if not ok or C.secret(a) or C.secret(b) or C.secret(c) or C.secret(d) then
        return nil
    end
    return a, b, c, d
end

local function vector(v)
    if not C.readable(v) then
        return nil
    end
    local x, y = v.x, v.y
    if C.secret(x) or C.secret(y) or not U.finite(x) or not U.finite(y) then
        return nil
    end
    return x, y
end

-- Where the player stands: the map and the spot on it (0-1). Nil inside instances.
function F.Compat.playerSpot()
    local map = C_Map and told(C_Map.GetBestMapForUnit, "player")
    local x, y = C.spotOn(map)
    if x then
        return map, x, y
    end
end

-- The player's spot on one map (0-1), also when the client would name a cave or a city on it instead.
function C.spotOn(map)
    if not (map and C_Map) then
        return nil
    end
    return vector(told(C_Map.GetPlayerMapPosition, map, "player"))
end

function C.mapInfo(map)
    local info = map and C_Map and told(C_Map.GetMapInfo, map)
    if C.readable(info) and type(info.name) == "string" and not C.secret(info.name) then
        return info.name, info.mapType, info.parentMapID
    end
end

-- The zone the player is in: a cave or a district answers with the zone it belongs to. Nil in instances.
function C.zoneMap()
    local map = C_Map and told(C_Map.GetBestMapForUnit, "player")
    local zone, dungeon = 3, 4
    if Enum and Enum.UIMapType then
        zone, dungeon = Enum.UIMapType.Zone or zone, Enum.UIMapType.Dungeon or dungeon
    end
    for _ = 1, 6 do
        local _, kind, parent = C.mapInfo(map)
        if not kind or kind == dungeon then
            return nil
        elseif kind <= zone then
            return kind == zone and map or nil
        end
        map = parent
    end
end

-- The size of a map in yards.
function C.mapSize(map)
    local wide, high = told(C_Map and C_Map.GetMapWorldSize, map)
    if U.finite(wide) and U.finite(high) and wide > 0 and high > 0 then
        return wide, high
    end
end

-- The levels the game names for a zone.
function C.mapLevels(map)
    local low, high = told(C_Map and C_Map.GetMapLevels, map)
    if U.finite(low) and low > 0 then
        return low, high
    end
end

-- A spot of a map in yards of its continent, so places of two zones can be compared: continent, x, y.
function C.worldSpot(map, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then
        return nil
    end
    local continent, at = told(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    local north, west = vector(at)
    if continent and north then
        return continent, north, west
    end
end

-- The direction the player faces, in radians counted against the clock from north.
function C.facing()
    local a = told(GetPlayerFacing)
    return U.finite(a) and a or nil
end

-- Yards a second: now, and when running (riding, when mounted).
function C.speed()
    local now, run = told(GetUnitSpeed, "player")
    if U.finite(now) then
        return now, U.finite(run) and run or nil
    end
end

-- Under a roof or in a cave.
function C.indoors()
    return told(IsIndoors) == true
end

-- "Alliance" or "Horde".
function C.faction()
    return (told(UnitFactionGroup, "player"))
end

function C.onTaxi()
    return told(UnitOnTaxi, "player") == true
end

function C.away()
    return told(UnitIsAFK, "player") == true
end

function C.level()
    local n = told(UnitLevel, "player")
    return U.finite(n) and n > 0 and n or nil
end

-- The dungeon, raid or delve the player is in: its name and kind. Nil in the open world.
function C.instance()
    local inside, kind = told(IsInInstance)
    if inside ~= true or kind == "none" then
        return nil
    end
    local name = told(GetInstanceInfo)
    return type(name) == "string" and name ~= "" and name or kind or "?", kind
end

-- The flight points of a map the player's side uses: { id, name, x, y }.
function C.flightPoints(map)
    local list = told(C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap, map)
    local mine = told(UnitFactionGroup, "player")
    local sides = { [1] = "Horde", [2] = "Alliance" }
    local out = {}
    for _, node in ipairs(C.readable(list) and list or {}) do
        local x, y = vector(node.position)
        local side = sides[node.faction or 0]
        if x and not node.isUndiscovered and (not side or side == mine) then
            out[#out + 1] = { id = node.nodeID, name = node.name, x = x, y = y }
        end
    end
    return out
end

-- The picture of a zone as the game's own map draws it: its width and height in pixels and the pieces, each
-- { file, x, y, width, height, right, bottom }, where the last two say how much of the file is used. What the player
-- has explored comes after the ground, because it lies on it.
function C.mapArt(map)
    local layers = told(C_Map and C_Map.GetMapArtLayers, map)
    local layer = C.readable(layers) and layers[1]
    local tileW, tileH = layer and layer.tileWidth, layer and layer.tileHeight
    if not (U.finite(tileW) and U.finite(tileH) and tileW > 0 and tileH > 0) then
        return nil
    end
    local out = {}
    -- The last file of a row or a column is only as large as it has to be: a power of two from 16.
    local function side(part, tile, whole)
        local size = whole and tile or 16
        while size < part do
            size = size * 2
        end
        return part / size
    end
    local function lay(files, x, y, width, height, whole)
        local columns = math.ceil(width / tileW)
        for i, file in ipairs(files) do
            local column, row = (i - 1) % columns, math.floor((i - 1) / columns)
            local w, h = math.min(tileW, width - column * tileW), math.min(tileH, height - row * tileH)
            if h > 0 then
                out[#out + 1] =
                    { file, x + column * tileW, y + row * tileH, w, h, side(w, tileW, whole), side(h, tileH, whole) }
            end
        end
    end
    local ground = told(C_Map.GetMapArtLayerTextures, map, 1)
    if not C.readable(ground) or not ground[1] then
        return nil
    end
    lay(ground, 0, 0, layer.layerWidth, layer.layerHeight, true)
    local explored = told(C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures, map)
    for _, part in ipairs(C.readable(explored) and explored or {}) do
        if not part.isShownByMouseOver then
            lay(part.fileDataIDs, part.offsetX, part.offsetY, part.textureWidth, part.textureHeight)
        end
    end
    return layer.layerWidth, layer.layerHeight, out
end

-- The map the game opens from a spot of another one (0-1): a zone of a continent, a city of a zone.
function C.mapAt(map, x, y)
    local info = map and C_Map and told(C_Map.GetMapInfoAtPosition, map, x, y)
    local id = C.readable(info) and info.mapID
    return U.finite(id) and id or nil
end

-- The maps right under one: { id, name, kind }.
function C.mapKids(map)
    local list = map and C_Map and told(C_Map.GetMapChildrenInfo, map)
    local out = {}
    for _, info in ipairs(C.readable(list) and list or {}) do
        if C.readable(info) and U.finite(info.mapID) and type(info.name) == "string" then
            out[#out + 1] = { id = info.mapID, name = info.name, kind = info.mapType }
        end
    end
    return out
end

-- Where a map lies on a larger one, as shares of it: left, right, top, bottom.
function C.mapRect(map, top)
    local left, right, high, low = told(C_Map and C_Map.GetMapRectOnMap, map, top)
    if U.finite(left) and U.finite(right) and U.finite(high) and U.finite(low) and right > left and low > high then
        return left, right, high, low
    end
end

-- The map of the whole world.
function C.topMap()
    local id = told(C_Map and C_Map.GetFallbackWorldMapID)
    return U.finite(id) and id > 0 and id or nil
end

-- The light the game lays over the zone under the pointer: { file, atlas, right, bottom (the used part of the file),
-- wide, high, x, y (shares of the map) }. Nil where there is none.
function C.mapLight(map, x, y)
    local ask = C_Map and C_Map.GetMapHighlightInfoAtPosition
    if type(ask) ~= "function" then
        return nil
    end
    local got = { pcall(ask, map, x, y) }
    for i = 2, 9 do
        if C.secret(got[i]) then
            return nil
        end
    end
    local file, atlas = got[2], got[3]
    for i = 4, 9 do
        if not U.finite(got[i]) then
            return nil
        end
    end
    if not got[1] or not (U.finite(file) and file > 0 or atlas) or got[6] <= 0 or got[7] <= 0 then
        return nil
    end
    return {
        file = file,
        atlas = atlas or nil,
        right = got[4],
        bottom = got[5],
        wide = got[6],
        high = got[7],
        x = got[8],
        y = got[9],
    }
end

-- Whether the minimap turns with the player.
function C.minimapTurns()
    return told(documented(C_CVar, "GetCVarBool", GetCVarBool), "rotateMinimap") == true
end

-- Addons may not read the map here (the game's restriction called Map).
function C.mapClosed()
    local kind = Enum and Enum.AddOnRestrictionType and Enum.AddOnRestrictionType.Map
    local ask = C_RestrictedActions and C_RestrictedActions.IsAddOnRestrictionActive
    return kind ~= nil and told(ask, kind) == true
end

-- The flag can be missing or restricted on a loot event.
function C.fishingLoot()
    return told(IsFishingLoot) == true
end

-- What a loot slot comes from: the kind the game writes in the GUID
-- ("GameObject", "Creature", "Item") and the number of that object or enemy. The function is in both
-- clients and in no documentation.
function C.lootSource(slot)
    local guid = told(GetLootSourceInfo, slot)
    if type(guid) ~= "string" then
        return nil
    end
    local kind, rest = guid:match("^(%a+)%-(.+)$")
    local id = rest and rest:match("^%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    return kind, tonumber(id), guid
end

-- The number of the merchant (or any other NPC) at the open window.
function C.npcID()
    local guid = told(UnitGUID, "npc")
    return type(guid) == "string" and tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")) or nil
end

-- What the minimap tracks: { index, name, active, spell } of every kind the character has.
function C.tracking()
    local out = {}
    local count = told(C_Minimap and C_Minimap.GetNumTrackingTypes)
    for i = 1, U.finite(count) and count or 0 do
        local info = told(C_Minimap.GetTrackingInfo, i)
        if C.readable(info) and type(info.name) == "string" then
            out[#out + 1] = { index = i, name = info.name, active = info.active == true, spell = info.spellID }
        end
    end
    return out
end

-- Turns one kind of tracking on or off; only from the player's click.
function C.track(index, on)
    if C_Minimap and C_Minimap.SetTracking then
        pcall(C_Minimap.SetTracking, index, on)
    end
end

-- The yards from the middle of the minimap to its edge.
function C.minimapRadius()
    local yards = told(C_Minimap and C_Minimap.GetViewRadius)
    return U.finite(yards) and yards > 0 and yards or nil
end

-- The number of the zone's General channel (1 among the channels the game makes itself), or nil when the player left it.
function C.generalChannel()
    if type(GetChannelList) ~= "function" then
        return nil
    end
    -- told() passes on four values, and the game answers with three for every channel: number, name, disabled.
    local list, find = { pcall(GetChannelList) }, C_ChatInfo and C_ChatInfo.GetChannelInfoFromIdentifier
    for i = 2, list[1] and #list or 0, 3 do
        local number = list[i]
        local info = not C.secret(number) and told(find, tostring(number))
        if C.readable(info) and info.zoneChannelID == 1 then
            return number
        end
    end
end

-- Says something in a channel; only from the player's click on a button that shows the words.
function C.sayIn(channel, text)
    return C_ChatInfo ~= nil and pcall(C_ChatInfo.SendChatMessage, text, "CHANNEL", nil, tostring(channel))
end

-- Asks the server who is in a zone; only from the player's click, the answer comes with WHO_LIST_UPDATE.
function C.askWho(zone)
    if not (C_FriendList and C_FriendList.SendWho) then
        return false
    end
    if C_FriendList.SetWhoToUi then
        pcall(C_FriendList.SetWhoToUi, true) -- a long answer opens the game's window, a short one goes to the chat
    end
    return (pcall(C_FriendList.SendWho, string.format('z-"%s"', zone)))
end

-- How many players the last answer counted. The names in it are not read.
function C.whoCount()
    local shown, all = told(C_FriendList and C_FriendList.GetNumWhoResults)
    return U.finite(all) and math.max(all, shown or 0) or shown
end

-- The game's map pin on a spot, and the map opened there unless `quiet`. Replaces the player's own pin.
function F.Compat.showSpot(map, x, y, quiet)
    if not (C_Map and C_Map.SetUserWaypoint and CreateVector2D) then
        return
    end
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(map) then
        return
    end
    C_Map.SetUserWaypoint({ uiMapID = map, position = CreateVector2D(x, y) })
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
    end
    if not quiet then
        F.Compat.openMap(map)
    end
    return true
end

-- The game's world map on a zone. It takes no such call in combat.
function F.Compat.openMap(map)
    if C_Map and C_Map.OpenWorldMap and not (InCombatLockdown and InCombatLockdown()) then
        C_Map.OpenWorldMap(map)
        return true
    end
end
