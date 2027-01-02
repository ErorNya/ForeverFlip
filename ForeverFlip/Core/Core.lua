local F = ForeverFlip
local U = F.Util
local E = {}
F.Engine = E

E.message = nil

function E.clock()
    return time()
end

-- While the scan works out one slice of its items nothing else runs, so the gold, the house and the
-- character cannot change under it: they are asked for once a slice, where each item asked for them
-- about ten times (E.hold(true) ... E.hold(false), Scan.lua).
local held
function E.hold(on)
    held = on and {} or nil
end
function E.wallet()
    if held then
        held.wallet = held.wallet or GetMoney() or 0
        return held.wallet
    end
    return GetMoney() or 0
end

-- A click on an item in the bags keeps it, or puts it back for sale (setting keepClick, Alt + Left-click
-- until the player sets another). A player asked for a way to mark things while questing, without a
-- merchant. At the auction house and a mailbox Alt + Left-click is left to an addon that is loaded and
-- opens or sends the item with it. The key the player sets (E.keyKeep) works there all the same.
local ALT_CLICK = "ALT-BUTTON1"
function E.canKeep()
    local click = F.db and F.db.settings.keepClick
    if click == ALT_CLICK then
        local taken = F.Compat.altClickTaken
        return not (F.AH.isOpen() and taken("auction") or MailFrame and MailFrame:IsShown() and taken("mail"))
    end
    return click and true or false
end
-- What Trade.toggleKept did, in the chat. `press`: the click or the key that did it. False without an item.
local function sayKept(press, name, kept)
    if not name then
        return false
    end
    local text = kept and "Kept: %s. Forever Flip does not sell or post it. Press %s on it again to undo."
        or "No longer kept: %s."
    F.Log.add("trade", string.format(F.Locale.text(text), name, press or ""), { chat = true })
    if MerchantFrame and MerchantFrame:IsShown() then
        F.UI.merchant(true)
    end
    return true
end
function E.keepClick(bag, slot, click)
    if E.canKeep() and click == F.db.settings.keepClick then
        sayKept(F.UI.common.clickText(click), F.Trade.toggleKept(bag, slot))
    end
end
-- The item a row of our own lists shows: { key, link }. `keepRow` marks the rows that take the click.
function E.rowItem(frame)
    local row = type(frame) == "table" and not F.Util.secret(frame) and rawget(frame, "keepRow")
    local item = row and (rawget(row, "entry") or row)
    return item and rawget(item, "key") and item or nil
end
-- The same click on such a row, where no other addon takes it. True when it was that click.
function E.keepRow(row, mouse)
    local item = E.rowItem(row)
    local click = item and F.Compat.clickName(mouse)
    if not click or click ~= F.db.settings.keepClick then
        return false
    end
    return sayKept(F.UI.common.clickText(click), F.Trade.toggleKeptItem(item.key, rawget(item, "link")))
end

-- Neutral auction houses (goblin towns and camps) have their own listings and a 15% cut. Each of the
-- three zones holds exactly one auction house, the neutral one, so the zone's map ID tells it in any
-- client language; the English town names are a fallback for clients without C_Map.
local NEUTRAL_MAPS = {
    [1434] = true, -- Stranglethorn Vale: Booty Bay
    [1446] = true, -- Tanaris: Gadgetzan
    [1452] = true, -- Winterspring: Everlook
}
local NEUTRAL_TOWNS = { ["booty bay"] = true, ["gadgetzan"] = true, ["everlook"] = true }
-- Stormwind, Orgrimmar, Ironforge, Thunder Bluff, Darnassus and Undercity have no neutral house: an
-- auctioneer without a faction there is one the game has not loaded yet.
local FIRST_CAPITAL, LAST_CAPITAL = 1453, 1458
function E.detectHouse()
    -- One house for both factions (Retail): no neutral house to tell apart.
    if not F.Compat.caps.factionHouses then
        return nil
    end
    -- The auctioneer tells it best: the auctioneers of Alliance and Horde towns belong to their
    -- faction, the goblins of the neutral houses to none, in their towns and in their camps in other
    -- zones. Without an auctioneer to ask, the zone tells.
    local goblin = false
    if UnitExists and UnitFactionGroup and UnitExists("npc") then
        local faction = UnitFactionGroup("npc")
        if faction == "Alliance" or faction == "Horde" then
            return nil
        end
        goblin = true
    end
    if C_Map and C_Map.GetBestMapForUnit then
        local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
        if ok and map and (NEUTRAL_MAPS[map] or goblin and (map < FIRST_CAPITAL or map > LAST_CAPITAL)) then
            return "Neutral"
        end
    end
    for _, get in ipairs({ GetSubZoneText, GetMinimapZoneText, GetRealZoneText, GetZoneText }) do
        local ok, zone = pcall(get)
        if ok and type(zone) == "string" and (NEUTRAL_TOWNS[zone] or NEUTRAL_TOWNS[string.lower(zone)]) then
            return "Neutral"
        end
    end
    return nil
end

-- Hardcore realms have their own economy: their prices are kept apart (TSM does the same, with
-- the same game rule check).
-- E.scope() is asked many times a frame (every deal's Sale chance, every refresh, every tooltip).
-- The realm's rules do not change while the game runs, so the answer of C_GameRules is kept for
-- the same C_GameRules table, and the scope string is built again only when one of its parts
-- (realm name, hardcore, open house, faction) differs. E.counts tells how often each was built.
E.counts = { scope = 0, scopeBuilt = 0, hardcoreAsked = 0 }
local hcFor, hcRule, hcActive
function E.hardcore()
    if not (C_GameRules and C_GameRules.IsGameRuleActive and Enum and Enum.GameRule) then
        return false
    end
    local rule = Enum.GameRule.HardcoreRuleset
    if rule == nil then
        return false
    end
    if hcFor == C_GameRules and hcRule == rule then
        return hcActive
    end
    E.counts.hardcoreAsked = E.counts.hardcoreAsked + 1
    local ok, active = pcall(C_GameRules.IsGameRuleActive, rule)
    hcFor, hcRule, hcActive = C_GameRules, rule, ok and active == true
    return hcActive
end

-- WoW Forever has no realms any more: GetRealmName answers "", and the auction house is one per
-- region and ruleset. TradeSkillMaster and BagBrother name it after the ruleset too. Hardcore is
-- not in the name: E.realm marks it. nil on a client without these rules or without a region.
local rulesetFor, rulesetName
function E.ruleset()
    local rules = C_GameRules
    if rulesetFor == rules and rulesetName then
        return rulesetName
    end
    local kinds = Enum and Enum.GameRule
    if not (rules and rules.IsGameRuleActive and kinds and kinds.PvPRuleset and GetCurrentRegionName) then
        return nil
    end
    local function on(rule)
        if not rule then
            return false
        end
        local ok, active = pcall(rules.IsGameRuleActive, rule)
        return ok and active == true
    end
    local region = GetCurrentRegionName()
    if type(region) ~= "string" or region == "" then
        return nil
    end
    local rp, pvp = on(kinds.RPRuleset), on(kinds.PvPRuleset)
    local kind = rp and pvp and "Roleplay PvP" or rp and "Roleplay" or pvp and "PvP" or "Normal"
    rulesetFor, rulesetName = rules, region .. " " .. kind
    return rulesetName
end

-- The realm's name. The client once answered "" (21 November, WoW Forever 1.60.1): the scans and
-- the character's journal went to a new house "-Alliance" and a new character "-Name", away from
-- their history. The last name the client gave is kept (F.db.realmName) and stands in for an
-- empty answer.
function E.realmName()
    local name = GetRealmName and GetRealmName()
    if type(name) == "string" and name ~= "" then
        if F.db then
            F.db.realmName = name
        end
        return name
    end
    local short = GetNormalizedRealmName and GetNormalizedRealmName()
    short = type(short) == "string" and short ~= "" and short or nil
    -- On Forever the last saved realm can belong to a different region or ruleset.
    local ruleset = not short and E.ruleset()
    if ruleset then
        return ruleset
    end
    -- The saved name is the account's last one: another realm's is no answer for this one.
    local saved = F.db and type(F.db.realmName) == "string" and F.db.realmName or nil
    if saved and (not short or saved:gsub("[%s%-]", "") == short) then
        return saved
    end
    return short or "?"
end

-- Up to 3.4 a client without realms kept saving under the last realm name it had given
-- (F.db.realmName). nil when that name is a ruleset's own: another region or ruleset is another house.
local function staleRealm(name)
    local saved = F.db.realmName
    if type(saved) ~= "string" or saved == "" or saved == "?" or saved == name then
        return nil
    end
    local kind = saved:match("^%u%u (.+)$")
    if kind == "Normal" or kind == "PvP" or kind == "Roleplay" or kind == "Roleplay PvP" then
        return nil
    end
    return saved
end

-- On a realmless client, what was saved while the addon had no name for the house ("" and then
-- "?") goes under the ruleset's name: the same house, the same characters. So does what 3.4 saved
-- under the last realm name, or the Journal stays blank after the update. Its raw scans keep their
-- name: Sync shares them, and nothing proves which region's house an old name was.
-- On Retail everything saved per faction goes under the server's house: 3.7.0 took Retail 12.1.7
-- for WoW Forever.
function E.rehome()
    if F.db and not F.Compat.caps.factionHouses then
        local sides = F.Data.joinSides(F.db)
        sides = F.Raw.rehome(F.Data.serverScope) or sides
        if sides then
            if F.db.trip or F.db.carried then
                F.Transfer.cancel()
            end
            local text =
                "Prices and records saved apart for Alliance and Horde are now under the server's one auction house."
            F.Log.add("info", F.Locale.text(text), { chat = true })
        end
        return sides
    end
    local name = F.db and E.realmName()
    if not name or name ~= E.ruleset() then
        return false
    end
    local from = { "?", "" } -- newest first: where both know an item, the newer record stays
    local moved = F.Data.rehome(F.db, from, name)
    moved = F.Raw.rehome(function(scope)
        return F.Data.renamed(scope, from, name)
    end) or moved
    if moved then
        local text = "Prices and records saved without a realm name are now under %s."
        F.Log.add("info", string.format(F.Locale.text(text), name), { chat = true })
    end
    local stale = staleRealm(name)
    if stale and F.Data.rehome(F.db, { stale }, name) then
        moved = true
        local text = "Prices and records saved under %s are now under %s."
        F.Log.add("info", string.format(F.Locale.text(text), stale, name), { chat = true })
    end
    return moved
end

-- The realm part of a scope: the realm name, marked on hardcore realms.
function E.realm()
    return E.realmName() .. (E.hardcore() and " (HC)" or "")
end

-- The auction houses of a realm, by the side part of their scope:
--   "Alliance", "Horde"  a faction's own house (WoW Forever)
--   "Neutral"            a goblin town's house, shared by both factions, 15% cut (WoW Forever)
--   "Server"             the one house of both factions (Retail, C.caps.factionHouses off)
-- Connected realms share their houses: Share takes their scans as the player's realm's own.
E.SIDES = { Alliance = true, Horde = true, Neutral = true, Server = true }
E.house = nil -- "Neutral" while a neutral auction house is open

-- The house the player's own faction trades at, when no neutral house is open.
function E.homeSide()
    if not F.Compat.caps.factionHouses then
        return "Server"
    end
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return (faction == "Alliance" or faction == "Horde") and faction or "?"
end

-- The side of the open (or, closed, the player's usual) auction house.
function E.side()
    return E.house or E.homeSide()
end

-- Whether a realm name (a scope's realm part, " (HC)" included) is the player's realm or one
-- connected to it, on the same ruleset: their auction houses are the same.
function E.sameHouseRealm(realm)
    if type(realm) ~= "string" then
        return false
    end
    if realm == E.realm() then
        return true
    end
    local name, hc = realm:match("^(.-)( %(HC%))$")
    name = name or realm
    if (hc ~= nil) ~= E.hardcore() then
        return false
    end
    return F.Compat.connectedRealms()[F.Compat.realmKey(name)] == true
end

-- The realm in a character's key, "<realm>-<name>": a realm's name may hold "-", a character's does not. A second
-- character of one name has a GUID after "~", with dashes of its own.
function E.ownerRealm(owner)
    return type(owner) == "string" and owner:gsub("~.*$", ""):match("^(.*)%-[^%-]+$") or nil
end

-- Whether a character of the player lives on the realm of the one playing or, on Retail, on one connected to it.
-- Keys carry no " (HC)", unlike auction houses.
function E.isNeighbour(owner)
    local realm = E.ownerRealm(owner)
    if not realm then
        return false
    end
    if realm == E.realmName() then
        return true
    end
    return not F.Compat.caps.factionHouses and F.Compat.connectedRealms()[F.Compat.realmKey(realm)] == true
end

-- Whether the goods of that character `c` can be sold by the one playing. On WoW Forever each faction has its own
-- auction house and gets no mail from the other, so the same realm is not enough. A character counts until its
-- faction is known: it is saved at its next login.
function E.sharesGoods(owner, c)
    if not E.isNeighbour(owner) then
        return false
    end
    local mine = E.homeSide()
    if not F.Compat.caps.factionHouses or mine == "?" or type(c) ~= "table" then
        return true
    end
    local theirs = type(c.profile) == "table" and c.profile.faction
        or type(c.homeScope) == "string" and c.homeScope:match("%-([^%-]+)$")
    return not theirs or theirs == mine
end

function E.siteScope(scope)
    if type(scope) == "string" then
        local region, side = scope:match("^(%u%u) Hardcore%-(%a+)$")
        if region and E.hardcore() and E.realm():match("^(%u%u) ") == region and E.SIDES[side] then
            return E.realm() .. "-" .. side
        end
    end
    return scope
end

local memo = {}
function E.scope()
    if held and held.scope then
        return held.scope
    end
    E.counts.scope = E.counts.scope + 1
    local realm = E.realmName()
    local hc = E.hardcore()
    local side = E.side()
    if not (memo.scope and memo.realm == realm and memo.hc == hc and memo.side == side) then
        E.counts.scopeBuilt = E.counts.scopeBuilt + 1
        memo.realm, memo.hc, memo.side = realm, hc, side
        memo.scope = tostring(realm) .. (hc and " (HC)" or "") .. "-" .. tostring(side)
    end
    if held then
        held.scope = memo.scope
    end
    return memo.scope
end

-- The cut of an auction house: learned from sale invoices, else 5% (15% on a neutral house).
function E.cutFor(scope)
    local learned = F.db and F.db.cuts and F.db.cuts[scope]
    if U.finite(learned) and learned > 0 and learned < 0.5 then
        -- Older saves hold an average of the invoices, a hair off the whole percent.
        return U.percent(learned) / 100
    end
    return scope:match("%-Neutral$") and 0.15 or 0.05
end

function E.applyCut()
    F.Market.CUT = E.cutFor(E.scope())
end

-- Market reads no game-facing module itself: what it needs from them is handed in here. Each
-- accessor looks the module up when called, so a module replaced later (tests) is still the one used.
function E.wireMarket()
    F.Market.use({
        reading = function(fn, ...)
            return F.Data.reading(fn, ...)
        end,
        ownDays = function(h)
            return F.Data.ownDays(h)
        end,
        decodeDays = function(text)
            return F.Data.decodeDays(text)
        end,
        soldDays = function(h, first, today, site)
            return F.Data.soldDays(h, first, today, site)
        end,
        kindOf = function(id)
            return F.AH and F.AH.kindOf and F.AH.kindOf(id)
        end,
        vendorPrice = function(id, confirmed)
            return F.AH.vendorPrice(id, confirmed)
        end,
        clientVendorPrice = function(id)
            return F.AH.clientVendorPrice(id)
        end,
        depositFn = function(id, kind, d)
            return F.AH.depositFn(id, kind, d)
        end,
        isRetail = function()
            return (F.AH.isRetail())
        end,
        saleRate = function(name)
            return F.Trade.rate(name)
        end,
        durationFor = function(key, qty, price, slice)
            return F.Trade and F.Trade.durationFor and F.Trade.durationFor(key, qty, price, slice)
        end,
        durationHours = F.Compat.auctionHours,
        durationSetting = function()
            return F.db and F.db.settings.duration
        end,
        canDisenchant = function()
            return F.Disenchant.canDisenchant()
        end,
        disenchantValue = function(id)
            return F.Disenchant.value(id)
        end,
        clock = function()
            return F.Engine and F.Engine.clock and F.Engine.clock() or 0
        end,
    })
end
E.wireMarket()

-- A saved character used to be identified by realm and first name only.  Keep that spelling for
-- the first record in an old profile, but include the surname and a GUID-derived suffix whenever
-- two identities would otherwise collide.  GUIDs are stable across renames and are retained in
-- db.characterIdentity so a later login cannot merge another character's journal or stock.
local function safeIdentityPart(value)
    if type(value) ~= "string" then
        return nil
    end
    value = value:gsub("[%c]", ""):gsub("[%s]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return value ~= "" and value or nil
end

local function playerIdentity()
    local first, last
    if UnitName then
        local ok, a, b = pcall(UnitName, "player")
        if ok then
            first, last = safeIdentityPart(a), safeIdentityPart(b)
        end
    end
    first = first or "?"
    local label = first .. (last and (" " .. last) or "")
    local guid
    if UnitGUID then
        local ok, value = pcall(UnitGUID, "player")
        if ok then
            guid = safeIdentityPart(value)
        end
    end
    return label, guid
end

local function resolveOwner()
    local realm = E.realmName()
    local label, guid = playerIdentity()
    local base = realm .. "-" .. label
    local db = F.db
    if not db then
        return base
    end
    db.characterIdentity = type(db.characterIdentity) == "table" and db.characterIdentity or {}
    db.identityCollisions = type(db.identityCollisions) == "table" and db.identityCollisions or {}
    -- Resolve a known GUID before looking at the current display name.  This keeps the same
    -- owner key through a rename and leaves an alias for the new name for the next login.
    if guid then
        for key, known in pairs(db.characterIdentity) do
            -- GUIDs keep a character stable through a rename on the same realm.  A
            -- realmless client can replace its temporary realm name with the ruleset
            -- name during login, so an identity record from the previous realm must
            -- not pull the character back into that stale owner key.
            if type(known) == "table" and known.guid == guid and known.owner and known.realm == realm then
                if key ~= base then
                    db.characterIdentity[base] = {
                        owner = known.owner,
                        guid = guid,
                        name = label,
                        realm = realm,
                        alias = true,
                    }
                end
                known.name, known.realm = label, realm
                return known.owner
            end
        end
    end
    local record = db.characterIdentity[base]
    if type(record) ~= "table" then
        record = { owner = base, guid = guid, name = label, realm = realm }
        db.characterIdentity[base] = record
        return base
    end
    if not guid or not record.guid or record.guid == guid then
        record.guid = record.guid or guid
        record.name, record.realm = label, realm
        return record.owner or base
    end
    -- Same realm and full name, different GUID.  This is a real collision, not a reason to merge.
    local owner = base .. "~" .. guid:gsub("[^%w%-]", "")
    local byGuid = db.characterIdentity[owner]
    if type(byGuid) ~= "table" then
        db.characterIdentity[owner] = { owner = owner, guid = guid, name = label, realm = realm }
        local collision = {
            at = E.clock(),
            base = base,
            previous = record.guid,
            current = guid,
            owner = owner,
        }
        db.identityCollisions[#db.identityCollisions + 1] = collision
        if F.Log and F.Log.add then
            F.Log.add(
                "error",
                string.format(
                    F.Locale.text("Character identity collision: %s has GUIDs %s and %s; kept separate."),
                    base,
                    tostring(record.guid),
                    tostring(guid)
                )
            )
        end
    end
    return owner
end

-- Up to 3.4 a character was saved under realm and first name. Its history joins the record under
-- the owner key used now, even when that record already exists: a beta that made it first left the
-- old journal, stock and gold behind, and the Analytics page blank. A legacy key that a GUID ties
-- to another character stays where it is.
local function adoptLegacy(db, owner)
    local realm = E.realmName()
    local label, guid = playerIdentity()
    local first = label:match("^[^%s]+") or label
    local legacy = realm .. "-" .. first
    -- A second character of the same full name (owner~GUID) never takes the first one's history.
    if legacy == owner or owner:find("~", 1, true) then
        return
    end
    local legacyIdentity = db.characterIdentity[legacy]
    if
        not (db.chars[legacy] or type(db.gold) == "table" and db.gold[legacy])
        or type(legacyIdentity) == "table" and legacyIdentity.guid and legacyIdentity.guid ~= guid
    then
        return
    end
    db.identityCollisions[#db.identityCollisions + 1] = {
        at = E.clock(),
        base = legacy,
        current = guid,
        owner = owner,
        kind = "legacy_owner_migration",
    }
    F.Data.mergeOwner(db, legacy, owner)
    db.characterIdentity[legacy] = nil
    if F.Log and F.Log.add then
        F.Log.add(
            "info",
            string.format(
                F.Locale.text("Legacy character record %s was moved to %s; verify its identity."),
                legacy,
                owner
            ),
            { chat = true }
        )
    end
end

-- Kept for the rest of the frame while the client gives the same realm, name and GUID: a deal
-- evaluation asks for it (through E.char) several times per item, and each answer cleaned the
-- names and walked the saved identities (12% of a full scan).
local ownerMemo = {}
local function ownerInputs()
    local name, surname, guid
    if UnitName then
        local ok, a, b = pcall(UnitName, "player")
        if ok then
            name, surname = a, b
        end
    end
    if UnitGUID then
        local ok, value = pcall(UnitGUID, "player")
        if ok then
            guid = value
        end
    end
    return GetRealmName and GetRealmName(), name, surname, guid
end
function E.owner()
    local at = GetTime and GetTime()
    local db = F.db
    local realm, name, surname, guid = ownerInputs()
    local m = ownerMemo
    if
        at
        and m.at == at
        and m.db == db
        and m.realm == realm
        and m.name == name
        and m.surname == surname
        and m.guid == guid
        and m.owner
    then
        return m.owner
    end
    local owner = resolveOwner()
    if db and owner and type(db.chars) == "table" then
        adoptLegacy(db, owner)
    end
    m.at, m.db, m.realm, m.name, m.surname, m.guid, m.owner = at, db, realm, name, surname, guid, owner
    return owner
end

-- A character's name as the lists show it, with its surname, and its realm when that is another one: two can have
-- one name. The owner key may hold the first name only (saved before 3.5) or end in a GUID (two characters of one
-- name).
function E.characterName(owner)
    owner = owner or E.owner()
    if owner == E.owner() then
        local name = playerIdentity()
        if name ~= "?" then
            return name
        end
    end
    local known = F.db and type(F.db.characterIdentity) == "table" and F.db.characterIdentity[owner]
    local name = type(known) == "table" and safeIdentityPart(known.name)
        or owner:gsub("~.*$", ""):match("[^%-]+$")
        or owner
    local realm = E.ownerRealm(owner)
    return realm and realm ~= "" and realm ~= E.realmName() and name .. "-" .. realm or name
end

-- The records of the character playing.
function E.char()
    if held then
        held.char = held.char or F.Data.char(F.db, E.owner())
        return held.char
    end
    return F.Data.char(F.db, E.owner())
end

-- Sync can select the right market after the first logout, before a visit to the auction house.
-- Use the character's faction even if a neutral house is open. The owner's name omits Hardcore.
local function rememberHomeScope()
    local side = E.homeSide()
    if (side == "Alliance" or side == "Horde") and E.ruleset() and E.realmName() == E.ruleset() then
        E.char().homeScope = E.realm() .. "-" .. side
    end
end

function E.notify(message)
    if message ~= nil and F.Log and F.Log.dev and F.Log.dev() then
        F.Log.trace("notify", "%s", tostring(message))
    end
    E.message, E.messageAt = message, E.clock()
    E.changed()
end

-- E.version counts the changes: what is worked out from the data (a tooltip's lines) is kept
-- only while it stays the same. E.prices leaves out the changes of the bags and the gold alone (`unpriced`):
-- what is made of prices and settings only, as the recipe rows, outlives those.
E.version, E.prices = 0, 0
function E.changed(unpriced)
    E.dirty = true
    E.version = E.version + 1
    if not unpriced then
        E.prices = E.prices + 1
    end
end

-- Services tell the screen what happened (E.emit) instead of calling F.UI; the UI subscribes
-- (E.listen). E.notify stays the status message. Listeners run in the caller's frame, in the order
-- they subscribed. One that fails is reported with its stack and the others still hear the event.
E.listeners = {}
local emitHead, emitTail = 1, 0
local emitQueue, emitPool, snapshot = {}, {}, {}
function E.listen(event, fn)
    local list = E.listeners[event]
    if not list then
        list = {}
        E.listeners[event] = list
    end
    list[#list + 1] = fn
end

-- A listener can queue another event or subscribe another listener. Finish
-- this snapshot first and reuse its slots for the next event in the queue.
local function clearEmission()
    for i = 1, #snapshot do
        snapshot[i] = nil
    end
    local entry = emitQueue[emitHead]
    emitQueue[emitHead] = nil
    emitHead = emitHead + 1
    for i = 1, entry.n do
        entry[i] = nil
    end
    entry.event, entry.n = nil, nil
    if #emitPool < 64 then
        emitPool[#emitPool + 1] = entry
    end
end

local function trace(err)
    return tostring(err) .. (debugstack and (" | " .. debugstack(2, 6, 0)) or "")
end

-- xpcall takes no arguments in Lua 5.1. An event sent by a listener waits in the queue, so one
-- listener runs at a time and these two never hold another's values.
local listener, heard
local function callListener()
    listener(unpack(heard, 1, heard.n))
end

local function emitAll()
    while emitHead <= emitTail do
        local entry = emitQueue[emitHead]
        local list = E.listeners[entry.event]
        if list then
            for i = 1, #list do
                snapshot[i] = list[i]
            end
            for i = 1, #snapshot do
                listener, heard = snapshot[i], entry
                local ok, err = xpcall(callListener, trace)
                if not ok then
                    E.report("listener." .. entry.event .. ": " .. tostring(err))
                end
            end
            listener, heard = nil, nil
        end
        clearEmission()
    end
end

function E.emit(event, ...)
    if emitTail == 0 and not E.listeners[event] then
        return
    end
    local n = #emitPool
    local entry = emitPool[n] or {}
    emitPool[n] = nil
    entry.event, entry.n = event, select("#", ...)
    for i = 1, entry.n do
        entry[i] = select(i, ...)
    end
    emitTail = emitTail + 1
    emitQueue[emitTail] = entry
    if emitTail > 1 then
        return
    end
    local ok, err = pcall(emitAll)
    while emitHead <= emitTail do
        clearEmission()
    end
    emitHead, emitTail = 1, 0
    if not ok then
        error(err, 0)
    end
end

-- What the screen shows, for services that pace their work by it, read when asked: { frame (the
-- window exists), shown, section, filter, selected, selectedAt, buyHoverKey, runOrder, onlyDeals:
-- the keys the quick filter of the Deals page leaves, nil when it is empty or not on screen }. The
-- UI registers the reader (E.screenReader); without one nothing is shown. Read it, never keep it.
local noScreen = { frame = false, shown = false }
function E.screen()
    local read = E.screenReader
    return read and read() or noScreen
end

-- A hardware callback still sends protected actions itself. This only schedules immediate
-- feedback and briefly holds off new background queries while the player is interacting.
function E.input()
    E.emit("input")
    E.inputUntil = (GetTime and GetTime() or E.clock()) + 0.5
    E.urgent = true
    E.changed()
end

function E.interacting()
    return (GetTime and GetTime() or E.clock()) < (E.inputUntil or 0)
end

-- Phase watchdogs keep a stalled local job observable without guessing that an incomplete server
-- answer is complete. A phase is touched whenever its cursor advances. If it stops past the safe
-- window, the watchdog records the stall and invokes the caller's recovery hook once per window.
-- Recovery hooks are deliberately conservative and may only return to the last complete state.
function E.watchdog(job, phase, now, timeout, recover)
    if type(job) ~= "table" or type(phase) ~= "string" then
        return false
    end
    now = tonumber(now) or E.clock()
    timeout = math.max(1, tonumber(timeout) or 30)
    local w = job.watchdog
    if type(w) ~= "table" or w.phase ~= phase then
        w = { phase = phase, at = now, stalls = 0 }
        job.watchdog = w
        return false
    end
    if now - w.at < timeout then
        return false
    end
    w.at, w.stalls = now, (w.stalls or 0) + 1
    if F.Log then
        F.Log.trace("watchdog", "%s stalled %.0f s (attempt %d)", phase, timeout, w.stalls)
        F.Log.stat("watchdog." .. phase .. ".s", timeout)
    end
    if type(recover) == "function" then
        local ok, err = pcall(recover, job, phase, w.stalls)
        if not ok and F.Log then
            F.Log.trace("watchdog.error", "%s: %s", phase, tostring(err))
        end
    end
    return true
end

function E.watchdogTouch(job, phase, now)
    if type(job) ~= "table" then
        return
    end
    local w = job.watchdog
    if type(w) == "table" and w.phase == phase then
        w.at = tonumber(now) or E.clock()
    else
        E.watchdog(job, phase, now, math.huge)
    end
end

-- Independent local jobs still advance while the server answers a click, with shorter slices.
-- A purchase gets up to 2 ms. `soft`: the cap while the player only clicks or a price check is
-- waited for (2 ms when not given); the full scan's reading keeps half its pace then instead of a
-- sixth, and reading 200 000 auctions is what the player waits for.
local workUntil
E.BACKGROUND_MS = 12
-- Background work takes a share of the frame, whatever the frame rate. The limit was 12 ms at 40
-- FPS and above, and at 160 FPS, where a frame is 6 ms, that made 55 of it. A quarter of the frame
-- leaves 160 FPS at about 128 and 60 FPS at 48. The share is counted against the game's own part of
-- the frame. A page that has no rows until the houses are compared or the market lists are worked out gets
-- E.WAITED_SHARE: 1.5 is 60% of the whole frame. A full scan had the same, and the game fell to 48 FPS for half a minute while the deals
-- were worked out. With E.SCAN_SHARE, 0.6 or 38%, it keeps about 74, and the deals come 27 seconds later
-- on a house of 374,000 auctions. Below 40 FPS the limit shrinks with the frame rate
-- (half of 12 ms at 20 FPS), never under 3 ms so scans and item loads still finish. It drops in
-- the first slow frame and climbs back 1 ms a frame as the frame rate recovers.
E.BACKGROUND_SHARE = 0.25
E.WAITED_SHARE = 1.5
E.SCAN_SHARE = 0.6
-- Away from the auction house with the window closed nobody waits for the new prices: their import and
-- the packing after it (E.restPass) take a tenth of the frame, for longer.
E.AWAY_SHARE = 0.1
E.BACKGROUND_MIN = 3
E.BACKGROUND_FLOOR = 1 -- milliseconds, on a very fast screen
E.paceMs = E.BACKGROUND_MS
E.backgroundMs = E.BACKGROUND_MS
-- A frame as long as the player's own frame rate limit is waiting, not work. With the game in the
-- background at 8 frames a second an import got 3 ms of each 125 and took seven minutes, not one. Such a
-- frame gives up to this share of itself.
E.CAPPED_SHARE = 0.25
E.CAPPED_FRAMES = 3 -- as many frames in a row have the limit's length
local limits, atLimit = { at = -math.huge }, 0
local function near(ms, fps)
    return fps ~= nil and math.abs(ms - 1000 / fps) <= 40 / fps
end
local function onLimit(ms)
    if ms <= 25 then
        return false
    end
    local now = GetTime and GetTime() or E.clock()
    if now - limits.at >= 5 or now < limits.at then
        limits.at, limits.front, limits.back = now, F.Compat.frameLimits()
    end
    return near(ms, limits.front) or near(ms, limits.back)
end
local function frameShare(share)
    local ms = E.frameMs and math.max(E.BACKGROUND_FLOOR, E.frameMs * share) or E.BACKGROUND_MS
    return math.min(E.paceMs, ms)
end
function E.paceFrame(elapsed, addonMs)
    local ms = (tonumber(elapsed) or 0) * 1000
    -- A loading screen or a breakpoint says nothing about the usual frame rate.
    if ms <= 0 or ms > 1000 then
        return E.backgroundMs
    end
    atLimit = onLimit(ms) and atLimit + 1 or 0
    local capped = atLimit >= E.CAPPED_FRAMES
    if E.capped and not capped then
        E.frameMs = nil -- the long frames said nothing about the game's own part
    end
    E.capped = capped
    -- OnUpdate includes the previous update of this addon. Subtract that known part before
    -- adjusting the budget, so a long scan does not make the next frame give itself less work
    -- and then oscillate between two budgets. Keep a small floor for timer and input overhead.
    local gameMs = E.capped and ms or ms - math.max(0, tonumber(addonMs) or 0)
    gameMs = math.max(1, math.min(ms, gameMs))
    E.frameMs = E.frameMs and E.frameMs * 0.75 + gameMs * 0.25 or gameMs
    local target = E.BACKGROUND_MS
    if E.capped then
        target = math.max(E.BACKGROUND_MS, ms * E.CAPPED_SHARE)
    elseif E.frameMs > 25 then
        target = math.max(E.BACKGROUND_MIN, E.BACKGROUND_MS * 25 / E.frameMs)
    end
    if target < E.paceMs then
        E.paceMs = target
    else
        E.paceMs = math.min(target, E.paceMs + 1)
    end
    E.backgroundMs = frameShare(E.BACKGROUND_SHARE)
    return E.backgroundMs
end

-- How far slow frames cut the work down, from 0.25 to 1. Item requests to the game follow it: they
-- cost next to nothing here, so a fast screen does not ask for fewer.
function E.pace()
    return math.min(1, E.paceMs / E.BACKGROUND_MS)
end
function E.workSlice(ms, soft)
    if E.capped and E.paceMs > E.BACKGROUND_MS then
        ms = ms * E.paceMs / E.BACKGROUND_MS
    end
    if E.transitioning then
        ms = math.min(ms, 1)
    elseif F.Trade.busy() then
        ms = math.min(ms, 2)
    elseif E.interacting() or F.Deals.foreground() then
        ms = math.min(ms, soft or 2)
    end
    if workUntil then
        ms = math.min(ms, math.max(1, workUntil - debugprofilestop()))
    end
    return ms
end

-- Garbage the game's collector has not reached yet. A full scan reads every item record back and
-- packs it again, about 1.4 GB of short-lived tables on a house of 46,000 items, and the
-- collector's own pace left the Escape menu at 600 to 770 MB for minutes after it. Once the Lua
-- memory grew E.GC_GROWTH past its low point, a few collection steps go into each frame (at most
-- E.GC_MS) until a cycle ends. The same work, done sooner, spread over frames. The client counts the
-- memory of all addons together, so only a job of this addon asks for it (gc.asked): one cycle after
-- each scan, import, Check all or comparison of the houses, and none for what another addon leaves behind.
-- E.restPass and a scan that packed or dropped its rows give up tens of megabytes at once and ask for
-- their cycle whatever the growth ("rest"). At 150 MB of growth, 95 MB stayed for minutes after a scan.
-- The steps come before the jobs of the frame, also while a scan runs: after them no time was left, the
-- help began a minute late, and a house of 374,000 auctions reached 785 MB instead of 600. Each cycle
-- walks all of the memory, so 64 MB of growth cost half as much time again for about 40 MB less.
E.GC_GROWTH = 128 * 1024 -- KB
E.GC_MS = 1.5
E.GC_STEP = 64
local gc = {}
E.gc = gc
-- Give short frames and the player's next click priority over tidying up.
-- The frame budget is shared with the other jobs, even when the window is closed.
function E.maintenanceSlice(ms, away)
    if E.interacting() or E.transitioning or F.Deals.foreground() then
        return math.min(0.5, E.workSlice(ms))
    end
    local pace = E.pace()
    if away and (E.capped or (E.frameMs or 25) < 20) then
        ms = ms * 1.5
    end
    return math.min(E.workSlice(ms), ms * pace)
end

function E.collectStep(now, ms)
    if not (collectgarbage and debugprofilestop) then
        return false
    end
    local count = collectgarbage("count")
    if not gc.low or count < gc.low then
        gc.low = count
    end
    if not gc.on then
        if now - (gc.checked or 0) < 1 then
            return false
        end
        gc.checked = now
        local asked = gc.asked
        gc.asked = nil
        if not asked or asked ~= "rest" and count - gc.low < E.GC_GROWTH then
            return false
        end
        gc.on, gc.from, gc.steps = now, count, 0
    end
    -- A new release while a cycle is running shares that cycle.
    gc.asked = nil
    local deadline = debugprofilestop() + (ms or E.GC_MS)
    repeat
        gc.steps = gc.steps + 1
        if collectgarbage("step", E.GC_STEP) then
            local after = collectgarbage("count")
            F.Log.devTrace(
                "gc",
                "cycle helped in %d steps over %.1f s: %.0f MB -> %.0f MB",
                gc.steps,
                now - gc.on,
                gc.from / 1024,
                after / 1024
            )
            gc.on, gc.low = nil, after
            return true
        end
    until debugprofilestop() >= deadline
    return false
end

local frame = CreateFrame("Frame")
F.frame = frame

local events = {
    "ADDON_LOADED",
    "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_CLOSED",
    "REPLICATE_ITEM_LIST_UPDATE",
    "COMMODITY_SEARCH_RESULTS_UPDATED",
    "COMMODITY_SEARCH_RESULTS_ADDED",
    "ITEM_SEARCH_RESULTS_UPDATED",
    "ITEM_SEARCH_RESULTS_ADDED",
    "COMMODITY_PRICE_UPDATED",
    "COMMODITY_PRICE_UNAVAILABLE",
    "COMMODITY_PURCHASE_SUCCEEDED",
    "COMMODITY_PURCHASE_FAILED",
    "AUCTION_HOUSE_PURCHASE_COMPLETED",
    "AUCTION_HOUSE_SHOW_ERROR",
    "ADDON_RESTRICTION_STATE_CHANGED", -- refresh posting buttons when AH.restricted changes
    "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
    "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "AUCTION_HOUSE_BROWSE_FAILURE",
    "AUCTION_HOUSE_AUCTION_CREATED",
    "AUCTION_HOUSE_POST_WARNING",
    "AUCTION_HOUSE_POST_ERROR",
    "OWNED_AUCTIONS_UPDATED",
    "BIDS_UPDATED",
    "BID_ADDED",
    "ITEM_DATA_LOAD_RESULT",
    "ITEM_KEY_ITEM_INFO_RECEIVED",
    "EXTRA_BROWSE_INFO_RECEIVED",
    "CHAT_MSG_SYSTEM",
    "AUCTION_HOUSE_SHOW_NOTIFICATION",
    "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION",
    "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION",
    "MAIL_SHOW",
    "MAIL_CLOSED",
    "MAIL_INBOX_UPDATE",
    "MERCHANT_SHOW",
    "MERCHANT_UPDATE",
    "BAG_UPDATE_DELAYED",
    "BAG_UPDATE",
    "ITEM_LOCK_CHANGED",
    "LOOT_OPENED",
    "CHAT_MSG_CHANNEL_NOTICE",
    "TRADE_SKILL_SHOW",
    "TRADE_SKILL_LIST_UPDATE",
    "TRADE_SKILL_DATA_SOURCE_CHANGED",
    "TRADE_SKILL_ITEM_CRAFTED_RESULT",
    "TRADE_SKILL_CLOSE",
    "MERCHANT_CLOSED",
    "TRAINER_SHOW",
    "TRAINER_UPDATE",
    "UI_ERROR_MESSAGE",
    "PLAYER_QUITING",
    "PLAYER_CAMPING",
    "LOGOUT_CANCEL",
    "PLAYER_LOGOUT",
    "PLAYER_MONEY",
    "CHAT_MSG_ADDON",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "BANKFRAME_OPENED", -- the Advisor keeps the bank's stock of each character
    "BANKFRAME_CLOSED",
    -- The game names the addon and the function it blocked (E.onBlocked).
    "ADDON_ACTION_FORBIDDEN",
    "ADDON_ACTION_BLOCKED",
    -- What the Farm tab hears of (Farm.on): loot, windows that fill the bags, flights and the zone.
    "LOOT_READY",
    "QUEST_TURNED_IN",
    "QUEST_LOOT_RECEIVED",
    "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
    "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
    "TRADE_SHOW",
    "TRADE_CLOSED",
    "PLAYER_CONTROL_LOST",
    "PLAYER_CONTROL_GAINED",
    "ZONE_CHANGED_NEW_AREA",
    "WHO_LIST_UPDATE",
    "SHARD_TRANSFER",
    "SHARD_TRANSFER_IMMINENT",
    "SHARD_TRANSFER_CANCELLED",
}
-- RegisterEvent raises on an event this client does not have; the others still register.
for _, event in ipairs(events) do
    pcall(frame.RegisterEvent, frame, event)
end
-- Only the player's own casts matter (Disenchant.onCast). Registered for every unit, the casts of
-- nameplates, party and target would repaint the window several times a second. A client without
-- RegisterUnitEvent sends every unit's casts, and E.handle drops the others.
local playerEvents = {
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_SENT",
    "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_FAILED",
}
for _, event in ipairs(playerEvents) do
    if not (frame.RegisterUnitEvent and pcall(frame.RegisterUnitEvent, frame, event, "player")) then
        pcall(frame.RegisterEvent, frame, event)
    end
end

-- The game blocked a protected action (a purchase, a post, a cancel...) and named this addon. What
-- it blocked and what Forever Flip was doing then are kept (the last 10, shown by /ff diag): the
-- game's own dialog says neither.
E.BLOCKED_KEEP = 10
-- A client that sends ADDON_ACTION_BLOCKED with the addon only: the function is unknown, and the
-- record says so instead of "nil".
local BLOCKED_UNKNOWN = "?"
-- What /ff diag calls the record ("forbidden" is what the game says for the first event).
function E.blockedKindText(kind)
    local L = F.Locale.text
    return L(kind == "forbidden" and "forbidden" or "blocked")
end
-- The game's own guild window (Blizzard_GuildControlUI, its Discord tab) is the only caller of
-- these; Forever Flip never calls them. The game names the addon when that window runs after a
-- change of ours, about once a minute on every guild event. The chat line asked players to send
-- something they cannot act on, and ten such lines pushed the useful records out of /ff diag:
-- each keeps one record, its time renewed, and no chat line.
E.GUILD_DISCORD = {
    GetGuildLinkStatus = true,
    IsUserOAuthed = true,
    UpdateGuildLobby = true,
    UpdateDiscordServers = true,
}
-- Values of the game the addon's windows, tabs and merchant view work beside. A blocked action names
-- only the function; which of these had taken on the addon's taint by then says where it came from.
E.TAINT_WATCH = {
    { "AuctionHouseFrame" },
    { "AuctionHouseFrame", "Tabs" },
    { "AuctionHouseFrame", "displayMode" },
    { "AuctionHouseFrame", "selectedTab" },
    { "MerchantFrame" },
    { "MerchantFrame", "page" },
    { "MerchantFrame", "selectedTab" },
    { "MailFrame" },
    { "OpenMailFrame" },
    { "InboxFrame", "pageNum" },
    { "UIPanelWindows", "AuctionHouseFrame" },
    { "UIPanelWindows", "MerchantFrame" },
    { "UISpecialFrames" },
    { "StaticPopupDialogs" },
}
function E.tainted()
    local out = {}
    if not issecurevariable then
        return out
    end
    for _, watch in ipairs(E.TAINT_WATCH) do
        local name, key = watch[1], watch[2]
        local owner = _G[name]
        local ok, secure, by
        if not key then
            ok, secure, by = pcall(issecurevariable, name)
        elseif type(owner) == "table" then
            ok, secure, by = pcall(issecurevariable, owner, key)
        end
        if ok and not secure and by == "ForeverFlip" then
            out[#out + 1] = key and name .. "." .. key or name
        end
    end
    return out
end

-- DEV mode, once a second: a value that takes on the addon's taint is written into the trace once,
-- right after the actions that did it.
local taintSeen, taintAt = {}, nil
function E.watchTaint(now)
    if taintAt and now - taintAt < 1 and now >= taintAt then
        return
    end
    taintAt = now
    for _, name in ipairs(E.tainted()) do
        if not taintSeen[name] then
            taintSeen[name] = true
            F.Log.trace("taint", "%s", name)
        end
    end
end

function E.onBlocked(event, addon, func)
    if addon ~= "ForeverFlip" or not F.db then
        return
    end
    func = type(func) == "string" and func or (func ~= nil and tostring(func) or BLOCKED_UNKNOWN)
    local guild = E.GUILD_DISCORD[func:gsub("%(%)$", "")] == true
    local T, UI = F.Trade, F.UI
    local doing = {}
    if UI and UI.section then
        doing[#doing + 1] = "page " .. tostring(UI.section)
    end
    if T and T.op then
        doing[#doing + 1] = "purchase " .. tostring(T.op.state)
    end
    if T and T.vendorJob then
        doing[#doing + 1] = "merchant sale"
    end
    if F.Mail and F.Mail.job then
        doing[#doing + 1] = "taking mail"
    end
    if F.Scan and F.Scan.job then
        doing[#doing + 1] = "full scan " .. tostring(F.Scan.job.state)
    end
    for name, shown in pairs({
        AH = AuctionHouseFrame and AuctionHouseFrame:IsShown(),
        merchant = MerchantFrame and MerchantFrame:IsShown(),
        mail = MailFrame and MailFrame:IsShown(),
    }) do
        if shown then
            doing[#doing + 1] = name .. " open"
        end
    end
    if InCombatLockdown and InCombatLockdown() then
        doing[#doing + 1] = "in combat"
    end
    local tainted = E.tainted()
    if tainted[1] then
        doing[#doing + 1] = "tainted " .. table.concat(tainted, " ")
    end
    F.db.blockedActions = type(F.db.blockedActions) == "table" and F.db.blockedActions or {}
    local kept = F.db.blockedActions
    if guild then
        for i = #kept, 1, -1 do
            if kept[i].func == func then
                table.remove(kept, i)
            end
        end
    end
    table.insert(kept, 1, {
        at = E.clock(),
        version = F.version,
        event = event == "ADDON_ACTION_FORBIDDEN" and "forbidden" or "blocked",
        func = func,
        doing = table.concat(doing, ", "),
        guild = guild or nil,
    })
    while #kept > E.BLOCKED_KEEP do
        table.remove(kept)
    end
    -- Told once for each function, and once in every session (a saved list of the last 10 must not
    -- silence the chat line for the ones seen before): the player has to know while it happens. It
    -- reaches the general chat by the Errors box of Settings, Messages (on by default).
    E.blockedSeen = E.blockedSeen or {}
    if not guild and not E.blockedSeen[func] then
        E.blockedSeen[func] = true
        F.Log.add(
            "error",
            string.format(
                F.Locale.text("the game blocked %s. Type /ff diag and send the lines to the developer."),
                func
            )
        )
    end
end

-- Events whose arguments are chat text or noise: the trace gets only their name.
E.TRACE_NAME_ONLY = {
    CHAT_MSG_SYSTEM = true,
    CHAT_MSG_ADDON = true,
    CHAT_MSG_CHANNEL_NOTICE = true,
    ADDON_LOADED = true,
}

-- An event's first arguments for the trace, each cut short; a value that cannot be read (a secret
-- value on Retail) is written as "?".
local function readRecipes(now)
    E.recipesAt, E.recipesDue = now, nil
    local _, loading = F.Crafting.learn()
    F.Crafting.saveProfile()
    F.UI.common.refreshProfession()
    if loading and (E.recipeRetries or 0) > 0 then
        E.recipeRetries = E.recipeRetries - 1
        E.recipesDue = now + (E.recipeRetries == 1 and 0.75 or 1.5)
    end
end

-- The ranks of those recipes, a few questions a frame (CraftRanks).
local function readRanks(deadline)
    if F.CraftRanks.work(deadline) then
        F.UI.common.refreshProfession()
    end
end

local function traceArgs(event, ...)
    if E.TRACE_NAME_ONLY[event] then
        return ""
    end
    local out = {}
    for i = 1, math.min(3, select("#", ...)) do
        local v = select(i, ...)
        local ok, text = pcall(tostring, v)
        if not ok or (F.Compat and F.Compat.secret(v)) then
            text = "?"
        end
        if type(v) == "table" then
            text = "table"
        end
        out[#out + 1] = F.Util.cut(text, 60)
    end
    return table.concat(out, " ")
end

-- Events that arrive by the hundred or thousand are counted, and written as one line before the
-- next other event or after E.COUNTED_EVERY seconds. Item data filled nine tenths of the trace;
-- then, in a test of every page, 12,000 item-key answers a minute (each with its own item, so no
-- line repeated) pushed the whole test out of the 5,000 lines.
E.COUNTED_EVENTS = {
    ITEM_DATA_LOAD_RESULT = true,
    ITEM_KEY_ITEM_INFO_RECEIVED = true,
    EXTRA_BROWSE_INFO_RECEIVED = true,
    REPLICATE_ITEM_LIST_UPDATE = true,
    CHAT_MSG_ADDON = true,
}
E.COUNTED_EVERY = 5
local counted, unloaded, countedSince = {}, 0, nil
local function flushCounted()
    if not countedSince then
        return
    end
    local parts = {}
    for _, name in ipairs({
        "ITEM_DATA_LOAD_RESULT",
        "ITEM_KEY_ITEM_INFO_RECEIVED",
        "EXTRA_BROWSE_INFO_RECEIVED",
        "REPLICATE_ITEM_LIST_UPDATE",
        "CHAT_MSG_ADDON",
    }) do
        local n = counted[name]
        if n then
            parts[#parts + 1] = name == "ITEM_DATA_LOAD_RESULT"
                    and string.format("%s %d items, %d failed", name, n, unloaded)
                or string.format("%s x%d", name, n)
            counted[name] = nil
        end
    end
    unloaded, countedSince = 0, nil
    F.Log.trace("event", "%s", table.concat(parts, ", "))
end
local function traceEvent(event, ...)
    if E.COUNTED_EVENTS[event] then
        if event == "ITEM_DATA_LOAD_RESULT" and select(2, ...) == false then
            unloaded = unloaded + 1
        end
        counted[event] = (counted[event] or 0) + 1
        local now = GetTime and GetTime() or E.clock()
        countedSince = countedSince or now
        if now - countedSince >= E.COUNTED_EVERY then
            flushCounted()
        end
        return
    end
    flushCounted()
    F.Log.trace("event", "%s %s", event, traceArgs(event, ...))
end

local function browseFailed()
    if not F.Shopping.onBrowseFailure() and not F.Deals.onBrowseFailure() then
        E.emit("houseBrowseFailure")
        F.Sniper.onFailure()
    end
end

-- The Version line of the TOC the game read at start. The game reads an addon's file list only when
-- it starts: installed over a running game, /reload runs the new files of the old list and misses
-- the new ones (3.4 had 40 fewer), and every page then failed with a Lua error.
local function tocVersion()
    local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
    if type(get) ~= "function" then
        return nil
    end
    local ok, version = pcall(get, "ForeverFlip", "Version")
    return ok and type(version) == "string" and version ~= "" and version or nil
end

-- One message instead of a stream of errors. F.db stays unset, so no event runs and the client writes
-- the saved data back at logout exactly as it read it.
local function staleFiles(listed)
    local L = F.Locale and F.Locale.text or function(s)
        return s
    end
    -- A build of the same version has no two numbers to name.
    local text = listed == F.version
            and L(
                "New Forever Flip files were installed while the game ran. Exit the game and start it again: /reload does not load them. Your saved data is not touched."
            )
        or string.format(
            L(
                "Forever Flip %s was installed while the game ran %s. Exit the game and start it again: /reload does not load the new files. Your saved data is not touched."
            ),
            tostring(F.version),
            listed
        )
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff5a4f" .. text .. "|r")
    end
    if StaticPopupDialogs and StaticPopup_Show then
        StaticPopupDialogs.FOREVERFLIP_RESTART = {
            text = text,
            button1 = OKAY or "OK",
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
        pcall(StaticPopup_Show, "FOREVERFLIP_RESTART")
    end
end

-- A build of the same version can bring new files to a running game, whose file list has none of them. One
-- name of each file added since the release of this version (test_startup_steps.py reads the list off its tag).
local function filesMissing()
    local deals, trade, ui = F.Deals, F.Trade, F.UI
    return not (F.Release38 and F.Rules and F.Data.openChunks and F.Static.levellers)
        or not (F.QA and F.QA.command and F.QA.cases)
        or not (deals.dealSaleChance and deals.startBatch and F.DealAll)
        or not (trade.scanPrice and trade.eachOwned and trade.onInvoice and trade.fightPlan and trade.stepVendor)
        or not trade.prepareStart
        or not (ui.buildInsight and ui.createShop and ui.createBids)
        or not (F.FarmRoute and F.Farm and F.FarmWalk and F.FarmTrip and F.FarmStock and F.FarmShare and F.FarmPlan and F.FarmView)
        or not (F.FarmAddons and F.CraftRanks)
        or not (
            ui.createFarm
            and ui.createFarmSettings
            and ui.common.farmMap
            and ui.common.farmRun
            and ui.common.farm.sheet
            and ui.common.classicFarm
        )
end

-- Register once, independently of how often the auction window opens.
-- Look up the current job when the reply arrives. Many replies outlive a scan.
F.AH.onItemInfo(nil, function(id, ok)
    if ok then
        F.Scan.itemLoaded(id)
    else
        F.Scan.itemFailed(id)
    end
end, nil, "Scan.itemInfo")
F.AH.onItemInfo(nil, function(id, ok)
    F.Sniper.itemReady(id, ok)
end, nil, "Sniper.itemInfo")

-- The native frame can arrive after the visit starts. Wait for it without
-- rebuilding our window. A failed attachment gets a bounded retry rate.
local attachWait
local function attachHouse(opening)
    local ui = F.UI
    local now = GetTime and GetTime() or E.clock()
    if opening then
        attachWait = nil
    elseif not ui.awaitingHouse or not attachWait or attachWait.visit ~= E.visit then
        return
    elseif attachWait.retryAt and now < attachWait.retryAt then
        return
    end
    local ready = AuctionHouseFrame ~= nil
    if opening or ready then
        local ok = E.try("UI.attach", ui.attach, opening)
        if ok and ready and not ui.awaitingHouse then
            attachWait = nil
            return
        end
    end
    ui.awaitingHouse = true
    attachWait = attachWait or { visit = E.visit }
    if E.watchdog(attachWait, "attach", now, 5) then
        -- Keep the window usable while waiting for the client. A late frame
        -- can still attach on this visit, without running the open event again.
        E.changed()
    end
    if ready then
        attachWait.retryAt = now + (attachWait.watchdog.stalls > 0 and 5 or 1)
    end
end

-- One step of login or of a visit, on its own: its error is reported with the stack and the next step
-- still runs. xpcall passes no arguments in Lua 5.1, so a step that takes some is a closure.
local function step(name, fn)
    local ok, err = xpcall(fn, trace)
    if not ok then
        E.report(name .. ": " .. err)
    end
end

local function readDurations(event)
    step("Trade.readDurations", function()
        F.Trade.readDurations(event)
    end)
end

-- Store the close time, not seconds left. GetTime starts on another clock and
-- the time spent choosing a character also counts. Walk only the markets when a
-- deadline or setting changes. No scan of the item histories is needed here.
function E.offerTimers(opened, quit)
    local db, now = F.db, E.clock()
    local s, previous = db.settings, db.lastOfferScope
    local nextDue
    for scope, market in pairs(db.markets) do
        if type(market) == "table" then
            local closed = market.offersClosedAt
            local due = s.clearDeals and U.finite(closed) and closed + 60 * s.clearDealsMinutes
            local switched = opened and previous == scope and scope ~= opened
            if (quit and s.clearDealsOnQuit) or (switched and s.clearDealsOnSwitch) or (due and now >= due) then
                market.offersClosedAt = nil
                F.Scan.expireOffers(scope)
            elseif not due or scope == opened then
                market.offersClosedAt = nil
            elseif not nextDue or due < nextDue then
                nextDue = due
            end
        end
    end
    if opened then
        db.lastOfferScope = opened
        E.offersOpen = true
    end
    E.offerDeadline = nextDue
end

function E.closeOffers()
    E.offersOpen = nil
    local scope = E.openedScope
    local market = scope and F.db.markets[scope]
    if market and F.db.settings.clearDeals and not market.offersClosedAt then
        market.offersClosedAt = E.clock()
    end
    E.offerTimers()
end

local function addonLoaded(addon)
    if addon == "ForeverFlip" then
        local listed = tocVersion()
        if (listed and F.version and listed ~= F.version) or filesMissing() then
            E.staleFiles = listed or F.version
            staleFiles(E.staleFiles)
            return
        end
        -- The client may fail to read the saved file (other Forever addons report it). Starting
        -- empty would overwrite the real file at logout, so the player is asked first.
        E.noSavedData = type(ForeverFlipData) ~= "table"
        ForeverFlipData = F.Data.open(ForeverFlipData)
        F.db = ForeverFlipData
        E.quitting, E.enteredWorld, E.offersOpen = nil, nil, nil
        step("Engine.offerTimers", E.offerTimers)
        -- Without the saved data nothing works, so it is opened plainly. Every step from here stands
        -- alone: a failing hook must not take the tooltips and the login tasks with it.
        readDurations("ADDON_LOADED")
        step("Data.adoptEndings", function()
            F.Data.adoptEndings(F.db)
        end)
        -- Before the dialog below: its text and buttons are translated when it is built.
        step("Locale.apply", function()
            F.Locale.apply(F.db.settings.language)
        end)
        if F.selectInterface then
            step("selectInterface", F.selectInterface)
            step("farm", F.UI.common.farm.start)
        end
        -- The merchant, mail and setup windows may open before the auction house does: the look,
        -- the accent and the text size are theirs too.
        if F.UI and F.UI.theme and F.UI.theme.applyPreferences then
            step("UI.theme", F.UI.theme.applyPreferences)
        elseif F.UI and F.UI.common.paintMeanings then
            step("UI.paintMeanings", F.UI.common.paintMeanings)
        end
        if E.noSavedData and F.UI and F.UI.noSavedData then
            step("UI.noSavedData", F.UI.noSavedData)
        end
        step("Log.init", F.Log.init)
        if F.Log.dev() then
            step("Engine.freezeConstants", E.freezeConstants)
        end
        local fit = F.db.fitDropped
        if type(fit) == "table" then
            F.db.fitDropped = nil
            local text = "Saved data neared the client's limit: %d items not seen for the longest time were forgotten."
            F.Log.add("info", string.format(F.Locale.text(text), tonumber(fit.items) or 0))
        end
        local moved = F.db.profileMoved
        if moved then
            F.db.profileMoved = nil
            local L = F.Locale.text
            local text =
                "The %s profile has new limits and checks. Yours moved to them, because you had not changed it."
            F.Log.add("info", string.format(L(text), L(F.UI.PRESET_LABELS[moved])), { chat = true })
        end
        local gone = F.db.switchesGone
        if type(gone) == "table" then
            F.db.switchesGone = nil
            for _, switch in ipairs(F.Release38.GONE) do
                if gone[switch[1]] then
                    F.Log.add("info", F.Locale.text(switch[2]), { chat = true })
                end
            end
        end
        step("Engine.hookReplicate", E.hookReplicate)
        step("AH.hookBrowse", F.AH.hookBrowse)
        step("AH.hookRequests", F.AH.hookRequests)
        step("Crafting.watchCrafts", F.Crafting.watchCrafts)
        step("Engine.rehome", E.rehome)
        step("Engine.applyCut", E.applyCut)
        step("Mail.hook", F.Mail.hook)
        step("Merchant.hook", F.Merchant.hook)
        step("Compat.onBagClick", function()
            F.Compat.onBagClick(E.keepClick)
        end)
        step("Share.register", F.Share.register)
        -- The price packs are addons of their own that need this one (so they stay off when it is
        -- disabled): they load after it, and the import starts once every addon has loaded.
        E.deferLogin("raw_import", function()
            F.Raw.startImport()
            return true
        end, 0)
        E.deferLogin("farm_shared", function()
            F.FarmShare.load(type(ForeverFlipShared) == "table" and ForeverFlipShared.farm)
        end, 0)
        E.deferLogin("announce", F.Raw.announceUpdate, 1)
        E.deferLogin("raw_prune", function()
            return not F.Raw.job and F.Raw.prune() ~= nil
        end, 2)
        E.deferLogin("bids_prune", function()
            F.Bids.prune()
            return true
        end, 3)
        E.deferLogin("deal_cells", F.Deals.readCellsAhead, 2)
        -- Tooltips are an input surface, not optional maintenance. Install the
        -- hook before any bag, merchant or auction row can be hovered, including
        -- the very first frame after login. The heavier cleanup jobs stay deferred.
        if F.UI and F.UI.tooltips then
            step("UI.tooltips", F.UI.tooltips)
        end
    elseif F.db and addon == "Blizzard_AuctionHouseUI" then
        readDurations(addon)
    end
    if F.UI and F.UI.awaitingHouse and AuctionHouseFrame then
        attachHouse()
    end
    -- The profession book loads on demand (or is already there): our button goes under it.
    if (addon == "ForeverFlip" or addon == "Blizzard_ProfessionsBook") and F.UI and F.UI.professionBook then
        step("UI.professionBook", F.UI.professionBook)
    end
end

local paint, marks, tick, ticks = 0, 0, 0, 0
-- Seconds between whole redraws of the page that nothing asked for (Core's one-second tick).
E.SLOW_REDRAW = 15
-- The first time (E.clock) at which something the page drew changes by itself, such as a deal's
-- check going stale. A page asks for it while it draws (E.wakeAt); the one-second tick redraws it
-- then, so a status turns at its second and not up to E.SLOW_REDRAW seconds later.
E.redrawAt = nil
function E.wakeAt(t)
    if U.finite(t) and (E.redrawAt == nil or t < E.redrawAt) then
        E.redrawAt = t
    end
end

-- Seconds on the clock E.update passes to its parts. E.clock() is the date (time()): a due time set
-- on one and compared with the other is never reached, or always passed.
function E.uptime()
    return GetTime and GetTime() or E.clock()
end

-- Optional login maintenance is scheduled after the current character is usable. Tasks run one at
-- a time and may return false to retry later, so a large import never competes with receipt cleanup,
-- stale names or tooltip setup in the first visible frame.
local loginTasks, loginTaskHead, loginTaskTail = {}, 1, 0
function E.deferLogin(name, fn, delay)
    if type(fn) ~= "function" then
        return
    end
    loginTaskTail = loginTaskTail + 1
    loginTasks[loginTaskTail] = {
        name = name or "login",
        fn = fn,
        due = E.uptime() + math.max(0, tonumber(delay) or 0),
    }
end

function E.loginHousekeeping(now)
    now = tonumber(now) or E.uptime()
    local taskIndex, task
    for i = loginTaskHead, loginTaskTail do
        local candidate = loginTasks[i]
        if candidate and now >= candidate.due then
            taskIndex, task = i, candidate
            break
        end
    end
    if not task then
        return false
    end
    local ok, done = pcall(task.fn)
    if not ok then
        E.report("login." .. task.name .. ": " .. tostring(done))
        done = true
    end
    if done == false then
        task.due = now + 1
        return false
    end
    loginTasks[taskIndex] = nil
    while loginTaskHead <= loginTaskTail and not loginTasks[loginTaskHead] do
        loginTaskHead = loginTaskHead + 1
    end
    if loginTaskHead > 32 and loginTaskHead > loginTaskTail / 2 then
        local compact = {}
        local n = 0
        for i = loginTaskHead, loginTaskTail do
            n = n + 1
            compact[n] = loginTasks[i]
        end
        loginTasks, loginTaskHead, loginTaskTail = compact, 1, n
    end
    return true
end

-- Seconds between repaints for work in the background (Check all, the sniper).
E.BACKGROUND_GAP = 1
-- A page of thousands of deals can take over 100 ms to draw in the game. A pause that started with the
-- redraw would be over by its end, and the page would be drawn in every frame, at 5 FPS. So the pause
-- starts after it: REDRAW_REST times as long as the redraw, no longer than REDRAW_WAIT seconds. The
-- player's own clicks and checks (E.urgent) do not wait for it.
E.REDRAW_REST = 20
E.REDRAW_WAIT = 5

local toldLimited
local function openHouse()
    if F.Compat.limitedAccount() then
        if not toldLimited then
            toldLimited = true
            local text = "The game closes the auction house to Free Trial accounts and accounts without game time, "
                .. "so Forever Flip stays closed too."
            F.Log.say("Forever Flip: " .. F.Locale.text(text))
        end
        return
    end
    -- Each visit spends on its own; a bid counted in an earlier one is not taken off this one's.
    E.spent = 0
    step("Engine.wallet", function()
        E.visitGold = E.wallet()
    end)
    -- The time makes the number the visit's own: bids and purchases are saved with the visit that counted them,
    -- and counted from 1 again after a reload an old bid gave its money back to a later visit.
    E.visit = math.max(E.clock(), (E.visit or 0) + 1)
    step("AH.refreshPlayer", F.AH.refreshPlayer)
    step("Engine.rehome", E.rehome) -- the rules or the region may not have been told at login
    step("rememberHomeScope", rememberHomeScope)
    step("AH.readPriceStep", F.AH.readPriceStep)
    readDurations("AUCTION_HOUSE_SHOW")
    step("Engine.detectHouse", function()
        E.house = E.detectHouse()
    end)
    step("Engine.applyCut", E.applyCut)
    local scope = E.scope()
    -- Price checks are kept for the house they were made at: another house's cheapest prices
    -- would price posts and call own auctions undercut here.
    if E.openedScope and E.openedScope ~= scope and F.Trade.forgetHouse then
        step("Trade.forgetHouse", F.Trade.forgetHouse)
    end
    E.openedScope = scope
    E.offerTimers(scope)
    step("Scan.restore", function()
        F.Scan.restore(scope)
    end)
    step("Scan.resume", function()
        F.Scan.resume(scope)
    end)
    -- The page draws on open. Mark the visit first so this draw also consumes pending changes.
    E.changed()
    paint, tick = 0, 0
    if F.UI then
        attachHouse(true) -- ui.attach is already caught inside
        step("UI.auctionHouseShown", F.UI.auctionHouseShown)
    end
    F.Trade.ownedDue = 0
end

local function closeHouse()
    step("Engine.closeOffers", E.closeOffers)
    attachWait = nil
    if F.UI then
        F.UI.awaitingHouse = nil
    end
    step("AH.throttleReset", F.AH.throttleReset)
    step("AH.clearItemListeners", F.AH.clearItemListeners)
    step("Scan.stop", F.Scan.stop)
    step("Scan.compactClosed", F.Scan.compactClosed)
    step("Trade.releasePost", F.Trade.releasePost)
    F.Trade.checkQueue = nil
    step("Trade.dismissPostWarning", F.Trade.dismissPostWarning)
    F.Trade.checkingOwned = nil
    F.Trade.held = {}
    step("Deals.clear", F.Deals.clear)
    step("Sniper.reset", F.Sniper.reset)
    F.Shopping.lookup = nil
    step("Trade.cancel", F.Trade.cancel)
    E.house = nil
    step("Engine.applyCut", E.applyCut)
    if F.UI then
        step("UI.auctionHouseClosed", F.UI.auctionHouseClosed)
    end
end

local function browseResults(updated, ...)
    -- Every browse answer teaches item-key versions (AH.browseAnswer). A gear search browses for
    -- the item's versions; every other browse feeds the sniper. UPDATED brings a new list, read
    -- from its first row even when no browse sent through the hook (AH.hookBrowse) said so.
    local rows, whole, incomplete, rejected = F.AH.browseAnswer(updated, ...)
    if not rows then
        browseFailed()
    elseif
        not F.Shopping.onBrowse()
        and not F.Deals.onPreBrowse(rows, whole, incomplete, rejected)
        and not F.Deals.onBrowse(whole and rows or nil, incomplete, rejected)
    then
        E.emit("houseBrowse", rows, updated, rejected and rejected.bidOnly)
        F.Sniper.onResults(updated, rows, whole, incomplete)
    end
end

local function recordMoney(event, firstLogin)
    if event == "PLAYER_MONEY" then
        F.Trade.onMoney()
        F.Scan.onMoney()
        if MerchantFrame and MerchantFrame:IsShown() then
            F.Merchant.watchBuyback(false)
        end
    end
    step("Analytics.recordGold", F.Analytics.recordGold)
    if event == "PLAYER_ENTERING_WORLD" then
        step("rememberHomeScope", rememberHomeScope)
        step("Crafting.saveProfile", F.Crafting.saveProfile)
        step("Trade.repairInvoices", F.Trade.repairInvoices)
        step("AH.readPriceStep", F.AH.readPriceStep) -- the Sell page prices posts before the auction house opens
        readDurations("PLAYER_ENTERING_WORLD")
        step("Log.entered", F.Log.entered)
        if F.UI and F.UI.enteredWorld then
            step("UI.enteredWorld", F.UI.enteredWorld)
        end
        step("Advisor.login", F.Advisor.login)
        step("Advisor.bagsChanged", F.Advisor.bagsChanged)
        if firstLogin then
            F.Share.later(8, function()
                for _, line in ipairs(F.Mail.deadlines()) do
                    F.Log.say("Forever Flip: " .. line)
                end
                local wishes = F.Season.newYear()
                if wishes then
                    F.Log.say(wishes)
                end
            end, "mail")
        end
        if not F.Shopping.checked then
            F.Shopping.checked = true
            -- A little later, so the line is not lost among the login messages.
            F.Share.later(8, function()
                local line = F.Shopping.loginCheck()
                if line then
                    F.Log.say("Forever Flip: " .. line)
                end
            end, "shopping")
        end
    end
    if event == "PLAYER_ENTERING_WORLD" and not F.Share.joined then
        -- The game joins its own channels first; joining ours a few seconds later keeps their order.
        F.Share.later(8, F.Share.join, "join")
    end
end

local function logout()
    -- Left at every logout and reload: a channel the client remembers comes back before the
    -- game's own and takes slot 1.
    F.Share.leave()
    F.Share.cancelBuild()
    F.Share.dropUnread()
    F.Raw.stopImport()
    F.AH.clearItemListeners()
    F.Trade.releasePost()
    F.Deals.clearReview()
    F.AH.releaseQuery(F.Deals.search)
    F.Scan.settleRebuild() -- before the reads it holds are let go
    F.Scan.releaseReads()
    if F.resetPending then
        -- The player asked for a clean start (F.resetAll): only the settings are written.
        ForeverFlipData, ForeverFlipRaw = F.Data.reset(F.db), nil
        return true
    end
    -- Each step on its own: an error in one must not keep the others, or fitSave, from running.
    -- Each is timed into the trace (all of them in DEV mode, else the slow ones): the logout is the
    -- frame a /reload waits for.
    local dev = F.Log.dev()
    local function timed(name, fn, ...)
        local t0 = F.Log.ms()
        E.try(name, fn, ...)
        local spent = F.Log.ms() - t0
        if dev or spent >= F.Log.SLOW_MS then
            F.Log.trace("logout.step", "%s %.0f ms", name, spent)
        end
    end
    -- Records compressed in memory come back first: every step below and the file see them as before.
    timed("Data.thawAll", F.Data.thawAll, F.db)
    timed("Crafting.settle", F.Crafting.settle, true)
    timed("Analytics.recordGold", F.Analytics.recordGold)
    timed("Advisor.logout", F.Advisor.logout)
    timed("Farm.logout", F.Farm.logout)
    -- Saves checks and vendor deals found since the scan (SavedVariables are written next).
    if E.offersOpen and not (E.quitting and F.db.settings.clearDealsOnQuit) then
        timed("Engine.closeOffers", E.closeOffers)
    end
    if E.quitting then
        timed("Engine.quitOffers", E.offerTimers, nil, true)
        if F.Log.dev() then
            F.Log.setDev(false)
        end
    end
    timed("Scan.save", F.Scan.save)
    timed("Release38.save", F.Release38.save, F.db)
    F.Log.traceCensus("logout")
    -- Each house's item records as a few long strings: the file then keeps every item (D.chunkHistories).
    timed("Data.chunkHistories", F.Data.chunkHistories, F.db)
    -- Last: a file the client cannot read loses everything at the next logout (D.fitSave).
    local t0 = F.Log.ms()
    local ok, count, dropped = pcall(F.Data.fitSave, F.db, ForeverFlipRaw)
    local spent = F.Log.ms() - t0
    if not ok then
        E.report("Data.fitSave: " .. tostring(count))
    elseif dropped > 0 then
        F.db.fitDropped = { at = E.clock(), items = dropped, constants = count }
    end
    if ok and (dev or spent >= F.Log.SLOW_MS) then
        local fit = F.Data.lastFit or {}
        F.Log.trace(
            "logout.step",
            "Data.fitSave %.0f ms (packing %.0f ms, counting %.0f ms), %d constants, %d items and %d backups dropped",
            spent,
            fit.packMs or 0,
            fit.countMs or 0,
            count or 0,
            dropped or 0,
            fit.backups or 0
        )
    end
end

local function mailChanged(event)
    if event ~= "MAIL_INBOX_UPDATE" then
        F.Mail.open = event == "MAIL_SHOW"
    end
    if event == "MAIL_SHOW" then
        F.Advisor.mailOpened()
    end
    if event == "MAIL_CLOSED" then
        F.Mail.stop()
        local line = F.Advisor.mailClosed()
        if line then
            F.Log.say("Forever Flip: " .. line)
        end
        F.Advisor.report()
    else
        F.Mail.snapshot(event == "MAIL_INBOX_UPDATE")
        -- Not at MAIL_SHOW: the inbox is still empty then.
        if event == "MAIL_INBOX_UPDATE" and F.Mail.open then
            F.Mail.keepDeadline()
            F.Advisor.mailbox()
        end
    end
    if F.UI and F.UI.mail then
        F.UI.mail(F.Mail.open)
    end
end

-- The mailbox's window is gone (UI.mail watches it), whether or not the game sends MAIL_CLOSED too.
function E.mailClosed()
    if F.Mail.open then
        mailChanged("MAIL_CLOSED")
    end
end

-- One purchase or sale moves the bags, the money and the goods in several events, and buying 31 of
-- something that does not stack is 31 of them. The goods are redrawn once a frame; what the bags have
-- to sell once they rest for MERCHANT_REST seconds, or every MERCHANT_WAIT while they do not.
E.MERCHANT_REST, E.MERCHANT_WAIT = 0.25, 1
function E.merchantMoved()
    if not (MerchantFrame and MerchantFrame:IsShown() and F.UI and F.UI.merchant) then
        return
    end
    local t = GetTime and GetTime() or E.clock()
    E.merchantGoods = true
    E.merchantSince = E.merchantSince or t
    E.merchantDue = math.min(t + E.MERCHANT_REST, E.merchantSince + E.MERCHANT_WAIT)
end

local function drawMerchant(now)
    local due = now >= (E.merchantDue or now)
    E.merchantGoods = nil
    if due then
        E.merchantDue, E.merchantSince = nil, nil
    end
    if not (MerchantFrame and MerchantFrame:IsShown()) then
        E.merchantDue, E.merchantSince = nil, nil
    elseif due then
        F.UI.merchant(true, true)
    elseif F.UI.merchantGoods then
        F.UI.merchantGoods()
    end
end

local function bagsChanged()
    F.AH.invalidateBags()
    E.emit("inventoryChanged")
    F.Advisor.bagsChanged()
    F.Trade.onBags()
    F.Disenchant.onBags()
    F.Merchant.settle() -- merchant purchases are booked as their units arrive
    F.UI.common.refreshProfession()
    -- Items sold to a merchant leave the bags a moment after the click: the merchant lists
    -- are built again once the bags settled, not on the next click.
    if MerchantFrame and MerchantFrame:IsShown() and F.UI and F.UI.merchant then
        F.Merchant.watchBuyback(false)
        E.merchantMoved()
    end
end

local UNPRICED = {
    BAG_UPDATE_DELAYED = true,
    PLAYER_MONEY = true,
    UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_SUCCEEDED = true,
    UNIT_SPELLCAST_INTERRUPTED = true,
    UNIT_SPELLCAST_FAILED = true,
}
function E.handle(event, ...)
    if F.Log.dev() and (event ~= "ADDON_LOADED" or ... == "ForeverFlip") then
        traceEvent(event, ...)
    end
    if event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
        E.onBlocked(event, ...)
        return
    end
    if event == "ADDON_LOADED" then
        addonLoaded(...)
        return
    end
    if not F.db then
        return
    end
    -- First, because the loot window is emptied by whoever hears of it next.
    if F.Farm.on[event] then
        E.try(event, F.Farm.on[event], ...)
        if F.Farm.ONLY[event] then
            return
        end
    end
    if event == "AUCTION_HOUSE_SHOW" then
        openHouse()
        return
    elseif event == "AUCTION_HOUSE_CLOSED" then
        closeHouse()
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        local job = F.Scan.job
        local state = job and job.state
        F.Scan.onReplicate()
        if job == F.Scan.job and (not job or job.state == state) then
            return
        end
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "COMMODITY_SEARCH_RESULTS_ADDED" then
        if not F.Deals.onResults(...) then
            return
        end
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
        local key = ...
        if type(key) ~= "table" or not F.Deals.onResults(key.itemID, key) then
            return
        end
    elseif event == "COMMODITY_PRICE_UPDATED" then
        F.Trade.onQuote(...)
    elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
        F.Trade.onQuoteFailed()
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        F.Trade.onCommodityBought()
    elseif event == "COMMODITY_PURCHASE_FAILED" then
        F.Trade.onCommodityFailed()
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        F.Trade.onItemBought(...)
    elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
        F.Trade.onError(...)
        F.Scan.onError(...)
    elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
        -- The sniper hears it first, while the purchase, scan or exact search that may own the
        -- dropped message is still marked as waiting for its answer.
        if F.Sniper.onDropped then
            F.Sniper.onDropped()
        end
        F.Trade.onDropped()
        F.Scan.onDropped()
        F.Deals.onDropped()
    elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
        F.AH.throttleReset()
        local screen = E.screen()
        if screen.shown and (screen.section ~= "deals" or screen.selected or E.interacting() or F.Trade.busy()) then
            E.dirty, E.controlsDue = true, true
        end
        return
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        browseResults(event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", ...)
    elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        browseFailed()
    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
        F.Trade.onAuctionCreated(...)
    elseif event == "AUCTION_HOUSE_POST_WARNING" then
        F.Trade.onPostWarning()
    elseif event == "AUCTION_HOUSE_POST_ERROR" then
        F.Trade.onPostError()
    elseif event == "OWNED_AUCTIONS_UPDATED" then
        F.Trade.onOwned()
        E.emit("houseList", false)
    elseif event == "BIDS_UPDATED" then
        F.Bids.onLive()
        E.emit("houseList", true)
    elseif event == "BID_ADDED" then
        F.Bids.liveDue = 0
    elseif event == "EXTRA_BROWSE_INFO_RECEIVED" then
        -- The game's own Buy tab asks for these too, so nothing redraws before the next second.
        E.emit("houseDetailReady")
        return
    elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        -- The auction house now knows the item's kind: the Sell page and the deals may list it at
        -- the next one-second tick (E.lateDirty). Other addons' scans ask for thousands of items a
        -- minute, and each answer redrew the whole page.
        F.Sniper.itemReady((...), true)
        E.emit("houseItemReady", (...), true)
        if F.AH.keyArrived((...)) then
            E.lateDirty = true
        end
        return
    elseif event == "ITEM_DATA_LOAD_RESULT" then
        -- Other addons and the game's own windows load items all the time. Only an item a deal of
        -- the scan waits for (its vendor price) changes the window at once; the names of other
        -- items show at the next one-second refresh.
        local id, ok = ...
        local mine = F.AH.itemArrived(id) -- frees a place for the next item data request
        mine = F.Compat.nameArrived(id) or mine
        F.Farm.itemReady(id, ok)
        local last = F.Scan.last
        local waited = ok and last and last.waitVendor and last.waitVendor[id]
        E.try("AH.itemInfo", F.AH.itemInfoListeners, id, ok == true, mine == true)
        E.emit("houseItemReady", id, ok)
        if not waited then
            E.lateDirty = E.lateDirty or mine
            return
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        F.Share.onSystem(...)
        if not F.Trade.onChat(...) then
            return -- a friend coming online redrew the page
        end
    elseif event == "AUCTION_HOUSE_SHOW_NOTIFICATION" or event == "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION" then
        F.Trade.onNotice(...)
    elseif event == "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION" then
        F.Trade.onCommodityNotice(...)
    elseif event == "CHAT_MSG_ADDON" then
        F.Share.onMessage(...)
        return
    elseif event == "UI_ERROR_MESSAGE" then
        F.Merchant.onError(select(2, ...))
        F.Disenchant.onError(select(2, ...))
        F.Mail.onError(select(2, ...))
        return -- every "not enough energy" arrives here: nothing to redraw
    elseif event == "PLAYER_REGEN_DISABLED" then
        E.emit("combat", true)
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        E.emit("combat", false)
        if F.Log.awaitingTab then
            F.Log.makeTab(false)
        end
        return
    elseif event == "PLAYER_QUITING" or event == "PLAYER_CAMPING" or event == "LOGOUT_CANCEL" then
        -- A countdown can be cancelled. Commit the choice only at PLAYER_LOGOUT.
        E.quitting = event == "PLAYER_QUITING"
        return
    elseif event == "PLAYER_MONEY" or event == "PLAYER_ENTERING_WORLD" then
        if event == "PLAYER_ENTERING_WORLD" and not E.enteredWorld then
            E.enteredWorld = true
            -- A client can also quit from the character screen, with no addon loaded.
            if F.Compat.firstGameLogin(...) then
                E.offerTimers(nil, true)
                if F.Log.dev() then
                    F.Log.setDev(false)
                end
            end
        end
        recordMoney(event, ...)
    elseif event == "PLAYER_LOGOUT" then
        if logout() then
            return
        end
    elseif event == "MAIL_SHOW" or event == "MAIL_CLOSED" or event == "MAIL_INBOX_UPDATE" then
        mailChanged(event)
    elseif event == "TRADE_SKILL_CLOSE" then
        E.recipesAt, E.recipesDue, E.recipeRetries = nil, nil, nil
        F.CraftRanks.stop()
    elseif event == "TRADE_SKILL_ITEM_CRAFTED_RESULT" then
        F.Crafting.onResult(...)
        return -- booked a moment later (F.Crafting.settle), which redraws the window
    elseif
        event == "TRADE_SKILL_SHOW"
        or event == "TRADE_SKILL_LIST_UPDATE"
        or event == "TRADE_SKILL_DATA_SOURCE_CHANGED"
    then
        if event ~= "TRADE_SKILL_LIST_UPDATE" then
            E.recipeRetries = 2
        end
        -- Recipes are read at once at most every two seconds; the list event fires often. An event
        -- inside those two seconds is read half a second after the last one (E.update): the list
        -- at TRADE_SKILL_SHOW can still be empty, and the loaded list comes with an update.
        local t = GetTime and GetTime() or E.clock()
        if not E.recipesAt or t - E.recipesAt >= 2 then
            readRecipes(t)
        else
            E.recipesDue = t + 0.5
        end
    elseif event == "MERCHANT_UPDATE" then
        F.Merchant.watchBuyback(false)
        F.Merchant.learnBuyback()
    elseif event == "BANKFRAME_OPENED" or event == "BANKFRAME_CLOSED" then
        F.Advisor.bank(event == "BANKFRAME_OPENED")
    elseif event == "ITEM_LOCK_CHANGED" then
        F.AH.invalidateBags()
        if not (F.UI and F.UI.win and F.UI.win.view == "sell") then
            return
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        bagsChanged()
    elseif event == "BAG_UPDATE" then
        F.AH.invalidateBags()
        F.Advisor.bagUpdate(...)
        return -- one for each bag: BAG_UPDATE_DELAYED follows the last of them
    elseif
        event == "UNIT_SPELLCAST_START"
        or event == "UNIT_SPELLCAST_SUCCEEDED"
        or event == "UNIT_SPELLCAST_INTERRUPTED"
        or event == "UNIT_SPELLCAST_FAILED"
    then
        if ... ~= "player" then
            return -- another unit's cast (registered for every unit without RegisterUnitEvent)
        end
        F.Disenchant.onCast(event, ...)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            F.Crafting.onCast(select(3, ...))
        end
    elseif event == "LOOT_OPENED" then
        F.Disenchant.onLoot()
    elseif event == "CHAT_MSG_CHANNEL_NOTICE" then
        F.Share.onChannelNotice(...)
    elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
        F.Levelling.learnTrainer()
    elseif event == "MERCHANT_SHOW" or event == "MERCHANT_CLOSED" then
        if event == "MERCHANT_SHOW" then
            F.Merchant.watchBuyback(true)
            F.Merchant.learnBuyback()
            F.Merchant.learnSellers()
            F.Merchant.learnDiscount()
        else
            F.Merchant.settle(true)
        end
        if F.UI and F.UI.merchant then
            F.UI.merchant(event == "MERCHANT_SHOW") -- the offers are part of it
        end
    end
    E.changed(UNPRICED[event])
end

-- Errors are told once per message in a session, never once per frame; the saved entry counts the rest:
-- `at` the first time, `last` the latest, `n` times in `sessions` sessions. A text with a changing
-- number in it is a new message each time, so no more than ERROR_BURST new ones a minute are told.
E.ERRORS_KEEP = 20
E.ERROR_BURST = 10
local reported, burst = {}, { at = 0, n = 0 }
local function report(err)
    err = tostring(err)
    if F.QA and F.QA.capture then
        F.QA.capture(err)
    end
    local now = E.clock()
    local entry = reported[err]
    if entry then
        entry.n, entry.last = (entry.n or 1) + 1, now
        return
    end
    if now - burst.at >= 60 or now < burst.at then
        burst.at, burst.n = now, 0
    end
    burst.n = burst.n + 1
    if burst.n > E.ERROR_BURST then
        E.errorsSkipped = (E.errorsSkipped or 0) + 1
        return
    end
    if F.db then
        local kept = type(F.db.errors) == "table" and F.db.errors or {}
        F.db.errors = kept
        for i, e in ipairs(kept) do
            if type(e) == "table" and e.message == err then
                entry = table.remove(kept, i)
                entry.n, entry.sessions = (tonumber(entry.n) or 1) + 1, (tonumber(entry.sessions) or 1) + 1
                entry.last, entry.version = now, F.version
                break
            end
        end
        entry = entry or { at = now, version = F.version, message = err }
        table.insert(kept, 1, entry)
        while #kept > E.ERRORS_KEEP do
            table.remove(kept)
        end
    end
    reported[err] = entry or {}
    F.Log.add("error", err)
end
E.report = report

-- For a call whose failure must not stop its caller (a quote to cancel, a tooltip's look): the
-- error is reported once instead of raised, and the caller learns whether it ran.
function E.try(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        E.report(name .. ": " .. tostring(err))
    end
    return ok
end

local eventStack, eventDepth = {}, 0
local function runEvent()
    local args = eventStack[eventDepth]
    E.handle(args.event, unpack(args, 1, args.n))
end

local function dispatch(event, ...)
    eventDepth = eventDepth + 1
    local args = eventStack[eventDepth]
    if not args then
        args = {}
        eventStack[eventDepth] = args
    end
    local n = select("#", ...)
    args.event, args.n = event, n
    for i = 1, n do
        args[i] = select(i, ...)
    end
    local ok, err = xpcall(runEvent, trace)
    for i = 1, n do
        args[i] = nil
    end
    args.event = nil
    eventDepth = eventDepth - 1
    return ok, err
end

-- The game sends REPLICATE_ITEM_LIST_UPDATE for nearly every auction a full scan reads: 42,000 in
-- five seconds on a list of 357,000. Only a scan that waits for its list needs the event, so the
-- frame does not listen while one is read and evaluated.
local deaf = false
local function hearReplicate()
    local quiet = F.Scan.reading()
    if quiet ~= deaf then
        deaf = quiet
        local call = quiet and frame.UnregisterEvent or frame.RegisterEvent
        if call then
            pcall(call, frame, "REPLICATE_ITEM_LIST_UPDATE")
        end
    end
end

frame:SetScript("OnEvent", function(_, event, ...)
    local first = F.Log.ms()
    -- The events that come by the thousand are counted by traceEvent; measured one by one, the
    -- measuring cost more than the event.
    local start = F.db and not E.COUNTED_EVENTS[event] and F.Log.dev() and first
    local kb0 = start and F.Log.kb()
    local d0, p0, s0
    if start then
        d0, p0, s0 = F.Log.work()
    end
    local ok, err = dispatch(event, ...)
    local elapsed = F.Log.ms() - first
    F.Log.cpuNote("event", event, elapsed)
    if F.qaSession then
        F.qaSession.event(event, elapsed, ...)
    end
    if start then
        -- Every event is counted in DEV mode with its memory: a frequent quick one can cost more
        -- than a rare slow one. The records it read back and the Sale chance it worked out are counted too.
        local duration = F.Log.ms() - start
        local kb = F.Log.kb() - kb0
        F.Log.stat("event." .. event .. ".ms", duration, kb)
        local work = F.Log.workSince("event." .. event, d0, p0, s0)
        if duration >= 12 then
            F.Log.trace("event.slow", "%s %.1f ms, %.0f KB%s", event, duration, math.max(0, kb), work)
        end
    end
    if not ok then
        report(event .. ": " .. err)
    end
end)

-- A full scan another addon starts (Auctionator, TSM, auxForever ...) uses the account's 15-minute
-- window: the Full scan button counts down from it. WoW Forever does not always send
-- REPLICATE_ITEM_LIST_UPDATE, so the call itself is watched (TSM hooks it the same way).
function E.hookReplicate()
    if E.replicateHooked then
        return
    end
    E.replicateHooked = F.AH.onReplicate(function(by)
        if not F.AH.replicating then
            F.Scan.onOtherScan(by)
        end
    end)
end

-- Each part of the frame update runs on its own: an error in one (reported once) does not stop the
-- others, nor the window from being redrawn.
-- A part slower than F.Log.SLOW_MS is traced (a frame the game waited for): its name and time.
-- In DEV mode each part also counts the item records it read back or packed and the Sale chance it worked
-- out (Log.workSince): a slow refresh then says whether it reopened saved records.
-- `waited`: the jobs (".step") the shared deadline turned away, and for how many frames in a row.
-- `lateTurn`: the one that waited longest, which has its turn this frame even if the time is up.
local waited, lateTurn = {}, nil
-- DEV mode: the tables of defaults, profiles and formats, which nothing may change after loading.
function E.freezeConstants()
    local D, R = F.Data, F.Rules
    for _, t in ipairs({
        D.DEFAULTS,
        D.START,
        D.PRESETS,
        D.PRESET_UNITS,
        D.DAY_KEYS,
        D.COLD_FIELDS,
        D.WARM_FIELDS,
        R.FIELDS,
        R.OPTIONS,
        R.CORE,
        R.PROFILE,
        R.SWITCHES,
        R.STRATEGIES,
    }) do
        F.Compat.freeze(t)
    end
end

local function pickLate()
    local most = 0
    lateTurn = nil
    for name, frames in pairs(waited) do
        if frames > most or frames == most and lateTurn and name < lateTurn then
            lateTurn, most = name, frames
        end
    end
    if lateTurn then
        waited[lateTurn] = nil
    end
end
local function part(dev, name, fn, ...)
    -- Every deferred service shares one deadline. Urgent clicks, trades and a price check the player
    -- waits for keep their turn. One late job a frame, the one that waited longest, still gets its
    -- turn, so a heavier job earlier in the frame cannot stall it. Only one, because four late jobs
    -- would each add their own slice to the same frame.
    if
        workUntil
        and debugprofilestop
        and debugprofilestop() >= workUntil
        and not E.urgent
        and not F.Trade.busy()
        and name ~= "Trade.step"
        and name ~= lateTurn
        and not (name == "Deals.step" and F.Deals.foreground())
    then
        if name:match("%.step$") then
            waited[name] = (waited[name] or 0) + 1
        end
        if dev then
            F.Log.stat("deferred." .. name, 1, 0)
        end
        return false
    end
    local phase = dev and F.Log.jobPhase(name)
    local t0 = F.Log.ms()
    local kb0 = dev and F.Log.kb()
    local d0, p0, s0
    if dev then
        d0, p0, s0 = F.Log.work()
    end
    local made, ok, err
    if phase then
        made, ok, err = F.Compat.measure(fn, ...)
    else
        ok, err = pcall(fn, ...)
    end
    if not ok then
        report(name .. ": " .. tostring(err))
    end
    local finish = F.Log.ms()
    local spent = finish - t0
    local after = kb0 and F.Log.kb()
    local kb = made or kb0 and after - kb0
    if phase then
        F.Log.jobSlice(phase, t0, finish, kb0, after, workUntil, kb)
    end
    local work = dev and F.Log.workSince(name, d0, p0, s0) or ""
    F.Log.cpuNote("part", name, spent)
    if spent >= F.Log.SLOW_MS then
        F.Log.stat("slowframe." .. name .. ".ms", spent, kb)
        F.Log.trace(
            "slowframe",
            "%s %.0f ms%s%s",
            name,
            spent,
            kb and string.format(", %.0f KB", math.max(0, kb)) or "",
            work
        )
    elseif dev then
        F.Log.stat("part." .. name .. ".ms", spent, kb)
    end
end

function E.repackPass(db, budget, at, ms)
    local packed = F.Data.repackStep(db, budget, at, ms)
    E.repackGap = (packed or 0) > 0 and 0.25 or 1
    return packed
end

-- After a login, an import of new prices or a visit to the auction house, away from it: every record
-- is put into the save's strings now (Data.canSeal), not after its quarter of an hour unread
-- (Data.FREEZE_AFTER). Till then a scan left 67 MB in memory and the whole house to a logout, which took
-- 1.4 seconds. Opening the auction house ends the pass, because its pages read the records. A player who
-- stays there after a full scan has them put away a minute later (restAtHouse): the lists are drawn by
-- then, and the records stood at 90 MB for as long as the visit went on.
local rest = { due = true }
E.rest = rest
E.REST_AFTER = 20 -- seconds since the auction house closed
E.REST_SCAN = 60 -- seconds since the last full scan, the auction house still open
function E.restPass(db, ms)
    if not rest.on then
        rest.on = true
        F.Data.repackRestart()
    end
    local packed = F.Data.repackStep(db, 400, nil, ms, true)
    if F.Data.repackDone() then
        rest.due, rest.on = false, false
        rest.scan = F.Scan.last and F.Scan.last.at
        local stats = F.Data.historyStats
        F.Log.trace("rest.done", "%d records sealed this session, %d moved", stats.sealed, stats.moved)
        gc.asked = "rest"
    end
    return packed
end

-- Whether the open auction house has a full scan of this visit to put away: once for each scan, and not
-- while the next one reads the records.
local function restAtHouse(now)
    rest.opened = rest.visit and rest.opened or E.clock()
    rest.visit = now
    local at = F.Scan.last and F.Scan.last.at
    rest.due = at ~= nil
        and at ~= rest.scan
        and at >= rest.opened
        and E.clock() - at >= E.REST_SCAN
        and not (F.Scan.busy() or F.Scan.packing() or F.Scan.rebuilding())
    rest.on = rest.due and rest.on
end

-- Jobs that neither the packing of idle records nor the collector's help may run beside.
local function handsFull()
    return F.Scan.rebuilding()
        or F.Scan.repricing
        or F.Raw.job
        or F.Trade.busy()
        or F.Trade.postingNow()
        or F.Mail.job
        or F.Shopping.importing
        or F.Shopping.lookup
end

-- Read each queue just before its turn, since earlier jobs can wake later ones in the same frame.
-- Idle services skip the timers, trace counters and protected call in part().
local function runDue(dev, due, name, fn, ...)
    if due then
        part(dev, name, fn, ...)
    elseif dev then
        local skipped = F.Log.skipped
        skipped[name] = (skipped[name] or 0) + 1
    end
end

-- The Forever Flip window is on screen. IsVisible also counts the parents: the window keeps its own
-- "shown" flag inside the auction house frame after the auction house closes. Frames without a real
-- IsVisible (the tests' fakes) answer nil, and IsShown is asked then.
local function onScreen()
    local simple = F.UI and F.UI.simple
    if simple and simple:IsShown() then
        return true
    end
    local win = F.UI and F.UI.win
    if
        win
        and (win.view == "buy" or win.view == "sell" or win.view == "mine")
        and win.frame
        and win.frame:IsShown()
    then
        return true
    end
    local f = F.UI and F.UI.frame
    if not f then
        return false
    end
    local visible = f.IsVisible and f:IsVisible()
    if visible == nil then
        visible = f:IsShown()
    end
    return visible and true or false
end

local function redraw(dev, gap, draw)
    local from = F.Log.ms()
    -- One redraw of the Deals page asked 2,328 times which house this is.
    E.hold(true)
    part(dev, "UI.refresh", draw)
    E.hold(false)
    local pause = math.min(E.REDRAW_WAIT, (F.Log.ms() - from) * E.REDRAW_REST / 1000)
    paint = math.min(0, gap - pause)
end

-- Whether the page waits for the prices of the items in the bags (UI.prepareRedraw).
local function pricing(dev)
    E.hold(true)
    part(dev, "UI.prepare", F.UI.prepareRedraw)
    E.hold(false)
    return F.UI.preparing.job ~= nil
end

-- A long frame in the trace, with what the game's profiler says it was spent on: freezes of up to six
-- seconds allocated nothing here and fitted no job of ours. Frames at the player's own limit are
-- counted apart, else a game in the background fills the figures with gaps of 125 ms.
local function traceGap(elapsed, now)
    if E.capped ~= E.cappedTraced then
        E.cappedTraced = E.capped
        F.Log.trace("frame.limit", "%s, frame %.0f ms", E.capped and "on" or "off", elapsed * 1000)
    end
    if E.capped then
        F.Log.stat("frame.capped.ms", elapsed * 1000)
        return
    end
    if elapsed < 0.1 and not (elapsed >= 0.08 and F.AH.isOpen()) then
        return
    end
    F.Log.stat("frame.gap.ms", elapsed * 1000)
    if E.gapTrace and now - E.gapTrace < 1 then
        return
    end
    E.gapTrace = now
    local screen = E.screen()
    local own, addons, game, busiest = F.Compat.lastFrameCost()
    local names = {}
    for i, addon in ipairs(busiest or {}) do
        names[i] = string.format("%s %.0f", addon[1], addon[2])
    end
    F.Log.trace(
        "frame.gap",
        "%.1f ms, %s, %d queued, %s; game %.0f, addons %.0f, Forever Flip %.0f; %s",
        elapsed * 1000,
        tostring(screen.housePage or screen.section),
        #F.Deals.requests,
        F.Deals.search and F.Deals.search.key or "-",
        game or -1,
        addons or -1,
        own or -1,
        #names > 0 and table.concat(names, ", ") or "-"
    )
end

function E.update(elapsed)
    if not F.db then
        return
    end
    local now = GetTime and GetTime() or E.clock()
    local dev = F.Log.dev()
    E.paceFrame(elapsed, E.lastUpdateMs)
    if E.offerDeadline and E.clock() >= E.offerDeadline then
        E.offerTimers()
    end
    if dev then
        E.watchTaint(now)
    end
    if dev then
        traceGap(elapsed or 0, now)
    end
    if E.urgent and F.UI and F.UI.refresh then
        E.urgent, E.dirty = false, false
        redraw(dev, 0.25, F.UI.refresh)
    end
    if loginTasks[loginTaskHead] then
        part(dev, "login.housekeeping", E.loginHousekeeping, now)
    end
    part(dev, "AH.pump", F.AH.pump, now)
    if attachWait and F.UI and F.UI.awaitingHouse then
        part(dev, "UI.attach", attachHouse)
    end
    local open = F.AH.isOpen()
    if open then
        F.AH.ready(true) -- watched every frame, so a stuck "not ready" is noticed
    end
    -- Local jobs, pending trades and bag snapshots can outlive the auction window.
    local navigating = E.transitioning or F.UI and F.UI.pendingMenu
    local fighting = InCombatLockdown and InCombatLockdown() and true or false
    if F.Raw.job then
        rest.due, rest.on = true, false
    elseif open then
        restAtHouse(now)
    elseif rest.visit and (now - rest.visit >= E.REST_AFTER or now < rest.visit) then
        rest.due, rest.visit = true, nil
    end
    local budget = E.backgroundMs
    local away = rest.due and not open and not onScreen()
    local awaited = F.Advisor.housesJob and F.Advisor.housesJob.waited and not navigating
    local lists = not navigating and F.Analytics.awaited()
    local farm = F.FarmPlan.waited() and not navigating
    if away then
        budget = frameShare(E.AWAY_SHARE)
    elseif awaited or lists or farm then
        budget = frameShare(E.WAITED_SHARE)
    elseif open and F.Scan.reading() then
        budget = frameShare(E.SCAN_SHARE)
    end
    if navigating or fighting then
        budget = math.min(E.backgroundMs, budget, 2)
    end
    workUntil = debugprofilestop and debugprofilestop() + budget
    pickLate()
    if not navigating and not fighting and (gc.on or now - (gc.checked or 0) >= 1) and not handsFull() then
        local idle = not open and not onScreen()
        part(dev, "gc.assist", E.collectStep, now, E.maintenanceSlice(E.GC_MS, idle))
    end
    -- Before the scan's step: packing its items after a full scan takes the whole share for a minute
    -- or more, and Between houses has no rows until the houses are compared. The market lists likewise.
    if awaited then
        part(dev, "Advisor.houses", F.Advisor.housesStep)
    end
    if lists then
        part(dev, "Analytics.step", F.Analytics.step)
    end
    if farm then
        part(dev, "FarmPlan.step", F.FarmPlan.work, workUntil)
    end
    runDue(dev, F.Scan.stepDue(), "Scan.step", F.Scan.step)
    hearReplicate()
    if F.Shopping.importing or F.Shopping.lookup then
        part(dev, "Shopping.step", F.Shopping.step)
    end
    -- Let this frame's dispatcher see the newest prices. Player requests still go first,
    -- and only Sniper.step can send the next browse after the dispatcher has had its turn.
    local readBrowse = #F.Sniper.backlog > 0 and not F.Deals.pending()
    if readBrowse then
        part(dev, "Sniper.readBacklog", F.Sniper.readBacklog)
    end
    runDue(dev, F.Deals.stepDue(open), "Deals.step", F.Deals.step)
    local s = F.Sniper
    local browse = s.quick
        or s.query
        or #s.backlog > 0
        or open and F.db.settings.sniper and (now >= (s.nextRound or 0) or now - (s.lastKeys or 0) >= 1)
    runDue(dev, browse, "Sniper.step", s.step, readBrowse)
    runDue(dev, F.Trade.stepDue(now), "Trade.step", F.Trade.step)
    if F.Mail.job then
        part(dev, "Mail.step", F.Mail.step, now)
    end
    runDue(dev, F.Share.stepDue(now), "Share.step", F.Share.step, now)
    runDue(dev, F.Data.keysDue(), "Data.keys.step", F.Data.keysStep)
    if F.Raw.job then
        part(dev, "Raw.step", F.Raw.step)
    end
    -- These two reports can wait a few frames. Trade replies and scan progress still run above.
    if not navigating and not lists then
        runDue(dev, F.Analytics.stepDue(), "Analytics.step", F.Analytics.step)
    end
    if not awaited and F.Advisor.housesJob and not F.Advisor.pauseHouses() and not navigating then
        part(dev, "Advisor.houses", F.Advisor.housesStep)
    end
    -- Item records read back are packed again once unused (Data.repackStep): four times a second,
    -- at most 2 ms each time, never while a job that spans frames may hold one of their tables.
    local jobs = navigating or F.Scan.busy() or F.Scan.packing() or handsFull()
    -- A pass that packed nothing means the records are quiet; the next one waits a second, because
    -- an idle session spent a millisecond a frame sweeping 58,000 records for six packs a minute.
    -- Neither it nor the collector's help runs in combat: both can wait, and a fight cannot.
    if
        F.Raw.job
        or F.Scan.busy()
        or F.Scan.rebuilding()
        or F.Scan.repricing
        or F.Scan.packing()
        or F.Advisor.housesJob
        or F.Deals.batch and F.Deals.batch.active
    then
        gc.asked = gc.asked or true
    end
    if (away or open and rest.due) and not jobs and not fighting and not loginTasks[loginTaskHead] then
        if not workUntil or debugprofilestop() < workUntil then
            part(dev, "Data.repack", E.restPass, F.db, E.maintenanceSlice(E.capped and 5 or 2, away))
        end
    elseif
        not jobs
        and not fighting
        and now - (E.repackAt or 0) >= (E.repackGap or 0.25)
        and (not workUntil or debugprofilestop() < workUntil)
    then
        E.repackAt = now
        part(dev, "Data.repack", E.repackPass, F.db, 400, nil, E.maintenanceSlice(2))
    end
    if F.UI and F.UI.forecastJob and not F.UI.pendingMenu and not F.Trade.busy() and not F.Trade.postingNow() then
        -- A step job: it keeps its own 1 ms budget and still gets a turn when a scan has used the
        -- frame's shared deadline, else the Expected tile waited for the scan to end.
        part(dev, "UI.forecast.step", F.UI.forecastStep)
    end
    if F.UI and F.UI.sortJob and not F.UI.pendingMenu then
        part(dev, "UI.sort.step", F.UI.sortStep)
    end
    runDue(dev, F.DealAll.due and not navigating, "DealAll.step", F.DealAll.step)
    runDue(dev, F.CraftRanks.working(), "CraftRanks.step", readRanks, workUntil)
    if F.FarmWalk.working() then
        part(dev, "FarmWalk.step", F.FarmWalk.work, workUntil)
    elseif F.FarmTrip.working() then
        part(dev, "FarmTrip.step", F.FarmTrip.work, workUntil)
    elseif F.FarmAddons.working() and not navigating and not fighting then
        part(dev, "FarmAddons.step", F.FarmAddons.work, workUntil)
    elseif F.FarmPlan.working() and not (farm or navigating or fighting) then
        part(dev, "FarmPlan.step", F.FarmPlan.work, workUntil)
    end
    workUntil = nil

    if F.FarmTrip.flying() then
        F.FarmTrip.onFlying()
    end
    runDue(dev, F.Farm.due(now), "Farm.step", F.Farm.step, now)
    runDue(dev, F.FarmShare.due(now), "FarmShare.step", F.FarmShare.step, now)
    if open or F.Advisor.bagsDirty then
        part(dev, "Advisor.tick", F.Advisor.tick, elapsed)
    end
    if E.merchantGoods or E.merchantDue and now >= E.merchantDue then
        part(dev, "UI.merchant", drawMerchant, now)
    end
    if E.recipesDue and now >= E.recipesDue then
        E.recipesDue = nil
        part(dev, "Crafting.learn", readRecipes, now)
    end
    if F.Crafting.settleDue(now) then
        part(dev, "Crafting.settle", F.Crafting.settle)
    end
    -- Timers on screen (the scan cooldown, a message running out) change without an event: the
    -- toolbar and the house pages are redrawn every second (UI.refreshTimers). The page itself only
    -- when item data arrived meanwhile (E.lateDirty: names and kinds of items), and every
    -- E.SLOW_REDRAW seconds for the ages it shows. Redrawn whole every second, the Deals page took
    -- 30 ms and 860 KB of memory a second.
    tick = tick + (elapsed or 0)
    if tick >= 1 then
        tick = 0
        if onScreen() then
            ticks = ticks + 1
            if not (fighting or F.Scan.busy() or loginTasks[loginTaskHead]) then
                F.FarmPlan.prepare()
            end
            local woken = E.redrawAt ~= nil and E.clock() >= E.redrawAt
            -- Deal rows register their own price and status deadlines. Updating the
            -- scan clock does not need to sort or price an unchanged list.
            local periodic = ticks >= E.SLOW_REDRAW and F.UI and F.UI.section ~= "deals"
            if E.lateDirty or woken or periodic or not (F.UI and F.UI.refreshTimers) then
                -- A clock deadline or an item reply can change a cell without changing its market.
                E.dirty, E.lateDirty, E.controlsDue, ticks = true, false, true, 0
            else
                E.timersDue = true
            end
        end
    end
    -- The game's Buy tab scrolls and reuses its rows: its deal marks are refreshed twice a second.
    marks = marks + (elapsed or 0)
    if marks >= 0.5 and F.UI and F.UI.highlightBrowse and F.AH.isOpen() then
        marks = 0
        part(dev, "UI.highlightBrowse", F.UI.highlightBrowse)
    end
    paint = paint + (elapsed or 0)
    -- While Check all, a full scan or the sniper works in the background, every search sent, answered
    -- or let through by the throttle marked the page for a repaint: the Deals page redrew three times
    -- a second (19 ms and 660 KB each time). It repaints every E.BACKGROUND_GAP seconds then, and at
    -- once after the player's own click or check (E.urgent).
    local batch = F.Deals.batch
    local background = batch and batch.active
        or F.Scan.reading()
        or F.Sniper.inFlight()
        or F.Sniper.active() and F.AH.isOpen()
    local gap = background and not E.urgent and not E.interacting() and E.BACKGROUND_GAP or 0.25
    if E.dirty and paint >= gap and F.UI and F.UI.refresh and not pricing(dev) then
        local draw = not E.controlsDue and F.UI.refreshDeferred or F.UI.refresh
        E.dirty, E.timersDue, E.controlsDue = false, false, false
        F.Trade.prepared, F.UI.preparing.done = F.UI.preparing.done, nil
        redraw(dev, gap, draw)
        F.Trade.prepared = nil
    elseif E.timersDue and F.UI and F.UI.refreshTimers then
        E.timersDue = false
        part(dev, "UI.refreshTimers", F.UI.refreshTimers)
    end
end

-- One function for every frame: xpcall passes no arguments in Lua 5.1, and a closure built for each
-- frame would be garbage sixty times a second.
local updateElapsed
local function runUpdate()
    E.update(updateElapsed)
end
-- DEV mode measures the whole frame update too (time and memory), finishes the player's last
-- action once the window has drawn it, and samples the addon's load now and then.
frame:SetScript("OnUpdate", function(_, elapsed)
    updateElapsed = elapsed
    local dev = F.db and F.Log.dev()
    local t0, kb0 = dev and F.Log.ms(), dev and F.Log.kb()
    local frameStarted = debugprofilestop and debugprofilestop()
    F.Log.frameStart()
    local ok, err = xpcall(runUpdate, trace)
    workUntil = nil
    if frameStarted then
        E.lastUpdateMs = math.max(0, debugprofilestop() - frameStarted)
        F.Log.frameEnd(E.lastUpdateMs)
    end
    if not ok then
        report(err)
    end
    if dev then
        F.Log.stat("frame.update.ms", F.Log.ms() - t0, F.Log.kb() - kb0)
        F.Log.settle(E.dirty)
        F.Log.sampleLoad(GetTime and GetTime() or E.clock(), true)
    end
    if F.qaSession then
        F.qaSession.tick(elapsed, E.lastUpdateMs)
    end
end)

-- The deal the buy keys act on: the one highlighted in the simple window when that is on screen on
-- its Buy list, else the tab's.
local function keySelection(screen)
    screen = screen or E.screen()
    if screen.simple and screen.section == "deals" then
        return screen.selected, "all"
    end
    return F.UI and F.UI.selected
end

local function standardAuction()
    return F.UI and F.UI.win and (F.UI.win.view == "standard" or E.screen().housePage ~= nil)
end

local function reviewSelected(selected, mode)
    if selected and F.Deals.review(selected, mode or F.Deals.view) then
        F.Trade.cancel()
        E.notify("review_only")
        return true
    end
    return false
end

local function shoppingKey(screen)
    if screen.shown and screen.section == "shop" and not screen.simple and F.UI.buyShopping then
        F.UI.buyShopping()
        return true
    end
end

-- Key bindings (Bindings.xml). A key press is a hardware event like a click.
-- Buy the next deal: the best deal ready to buy is selected (checked first when it needs it), and
-- each press moves it one step: check, buy, confirm.
function E.keyBuyNext()
    if standardAuction() then
        return
    end
    E.input()
    local T, UI = F.Trade, F.UI
    -- Only a page with a run (T.RUN_PAGES) on screen takes the key for it: a hidden window keeps the page
    -- it showed last, and the key then buys the best deal like on any other page.
    local screen = E.screen()
    if shoppingKey(screen) then
        return
    end
    local selected, mode = keySelection(screen)
    if reviewSelected(selected, mode) then
        return
    end
    if UI and screen.section == "deals" and T.RUN_PAGES[screen.filter] and onScreen() then
        local ok, why = T.runClick()
        if not ok then
            E.notify(why)
        end
        return
    end
    if T.op and T.op.state == "quoted" then
        if not T.matchesQuote(selected or T.op.key, mode) then
            T.cancel()
            E.notify("verify_first")
            return
        end
        if UI then
            UI.selected = T.op.key -- the confirmed purchase is the one on screen
        end
        T.confirm()
        return
    end
    local current = selected and F.Deals.fitWallet(F.Deals.forPurchase(selected, mode))
    local stuck = current and (current.cost > F.Engine.wallet() or T.overLimit(current.cost))
    if not current or T.busy() or stuck then
        local best = F.Deals.best(mode)
        if not best then
            E.notify("no_deal")
            return
        end
        -- Selecting checks the deal when it needs it; the next press buys.
        if mode == "all" then
            T.prepareBuy(best.key, mode)
        elseif UI and UI.selectDeal then
            UI.selectDeal(best.key)
        elseif UI then
            UI.selected = best.key
        end
        E.emit("select", best.key) -- the simple window highlights it too
        local d = F.Deals.forPurchase(best.key, mode)
        if not d or d.provisional or not d.verified or E.clock() - d.verified > F.Deals.FRESH then
            return
        end
    end
    E.keyBuy()
end

function E.keyBuy()
    if standardAuction() then
        return
    end
    E.input()
    local T = F.Trade
    local screen = E.screen()
    if shoppingKey(screen) then
        return
    end
    local selected, mode = keySelection(screen)
    if reviewSelected(selected, mode) then
        return
    end
    if T.op and T.op.state == "quoted" then
        if T.matchesQuote(selected, mode) then
            T.confirm()
        else
            T.cancel()
            E.notify("verify_first")
        end
        return
    end
    if selected then
        local ok, why = T.buy(selected, mode)
        if not ok then
            if why == "verify_first" then
                F.Deals.verify(selected)
            end
            E.notify(why)
        end
    end
end

function E.keyPost()
    if standardAuction() then
        return
    end
    E.input()
    local ok, why = F.Trade.postNext()
    if not ok and (why == "nothing_to_post" or why == "over_limits") then
        local _, result = F.Trade.postAll()
        why = result ~= "nothing_to_post" and result or why
    end
    E.notify(why)
end

function E.keyCancel()
    if standardAuction() then
        return
    end
    E.input()
    local _, why = F.Trade.cancelNextUndercut()
    E.notify(why)
end

-- The item under the mouse: the bag slot, or the row of our lists, whose tooltip is shown.
function E.keyKeep()
    if not F.db then
        return
    end
    local key, done = F.UI.bindingKey("FOREVERFLIP_KEEP"), false
    if GameTooltip:IsShown() then
        local bag, slot = F.Compat.tooltipSlot(GameTooltip)
        local item = not bag and E.rowItem(GameTooltip:GetOwner())
        if bag then
            done = sayKept(key, F.Trade.toggleKept(bag, slot))
        elseif item then
            done = sayKept(key, F.Trade.toggleKeptItem(item.key, rawget(item, "link")))
        end
    end
    if not done then
        E.notify("keep_point")
    end
end

function E.keyFarmSkip()
    F.UI.common.farmRun.skip()
end

function E.keyFarmCard()
    if F.db then
        F.UI.common.farmRun.toggle()
    end
end

function E.keyScan()
    local ok, why = F.Scan.request()
    if not ok then
        E.notify(why)
    end
end

-- ForeverFlipAPI: Forever Flip's prices for other addons. The functions keep their names and meaning;
-- new ones raise `version`. `item` is an item link, an item string or an item ID.
ForeverFlipAPI = {
    version = 1,
}
local API = ForeverFlipAPI

local function keyOf(item)
    if not F.db then
        return nil
    end
    local id, link
    if type(item) == "number" then
        id = item
    elseif type(item) == "string" then
        id = tonumber(item:match("item:(%d+)") or item:match("^%d+$"))
        link = item:find("|H", 1, true) and item or nil
    end
    if not id then
        return nil
    end
    return F.AH.keyFor(id, link)
end

function API.IsReady()
    return F.db ~= nil
end

-- Prices of the player's auction house: usual asking price, cheapest today, median of sales seen,
-- units sold per day near the usual price (nil: unknown) and the age of the usual price in seconds.
function API.GetPrice(item)
    local key = keyOf(item)
    local h = key and F.Data.market(F.db, E.scope()).history[key]
    local usual, at = F.Market.usual(h)
    if not usual or type(h) ~= "table" then
        return nil
    end
    local today = h.days and h.days[#h.days]
    if today and today.d ~= math.floor(E.clock() / 86400) then
        today = nil
    end
    local s = F.Market.saleability(h, usual, E.clock())
    return usual,
        today and today.min or nil,
        F.Market.salePrice(h),
        s.known and s.perDay or nil,
        at and E.clock() - at or nil
end

-- The current deal of an item: mode ("vendor", "flip", "shop", "disenchant"), profit, cost, units,
-- and whether it was checked on the auction house in the last five minutes.
function API.GetDeal(item)
    -- The deal list is the last open house's: once a neutral house closes, its deals are not on
    -- sale at the faction house the prices come from. A list without a house holds only checks
    -- made before the first scan, at the house open then.
    if F.Deals.scope and F.Deals.scope ~= E.scope() then
        return nil
    end
    local key = keyOf(item)
    local d = key and F.Deals.get(key)
    if not d then
        return nil
    end
    return d.mode, d.profit, d.cost, d.qty, d.verified ~= nil and E.clock() - d.verified <= F.Deals.FRESH
end

-- aux's usual price (auxForever, if installed) for items Forever Flip has not seen.
function E.auxPrice(id)
    local aux = AuxForeverAPI
    if type(aux) == "table" and aux.IsReady and aux.GetUsualPrice then
        local ok, ready = pcall(aux.IsReady)
        if ok and ready then
            local got, price = pcall(aux.GetUsualPrice, id)
            if got and U.finite(price) and price > 0 then
                return price
            end
        end
    end
end

-- A slash command's answer: in the chat (the player asked for it) and in the message window.
local function say(text)
    F.Log.add("info", text, { chat = true, raw = true })
end

SLASH_FOREVERFLIP1 = "/ff"
SLASH_FOREVERFLIP2 = "/foreverflip"
SlashCmdList.FOREVERFLIP = function(msg)
    msg = string.lower(msg or "")
    local L = F.Locale.text
    if msg == "log" then
        -- Forever Flip's chat tab (errors, deals, trade and scan notes), made again if it was closed.
        F.Log.show()
        return
    end
    if msg == "reset" then
        -- Everything saved goes, the settings stay: asked first (UI.confirmReset).
        if F.UI and F.UI.confirmReset then
            F.UI.confirmReset()
        end
        return
    end
    if msg == "stats rollback" then
        -- Sales statistics from before the last rebuild are kept for a week.
        if F.Scan.rebuilding() then
            say("Forever Flip: " .. L("The sales statistics are being rebuilt: try again once it ends."))
        elseif F.db and F.Data.rollbackStats(F.Data.market(F.db, E.scope())) then
            F.Deals.chanceCache = {}
            say("Forever Flip: " .. L("Sales statistics of this auction house are back as before the rebuild."))
            E.changed()
        else
            say("Forever Flip: " .. L("No earlier sales statistics are kept for this auction house."))
        end
        return
    end
    if msg == "guide" or msg == "help" then
        if F.UI and F.UI.showGuide then
            F.UI.showGuide()
        end
        return
    end
    if msg == "show" then
        if F.UI and F.UI.openFromButton then
            F.UI.openFromButton()
        end
        return
    end
    if msg == "bug" then
        if F.UI and F.UI.showReport then
            F.UI.showReport()
        end
        return
    end
    if msg == "dump" then
        -- The auction house window frame by frame, in a box to copy (open it on the Buy tab).
        if F.UI and F.UI.showDump then
            F.UI.showDump()
        end
        return
    end
    if msg == "look" then
        -- The auction house's own category button, layer by layer, against Forever Flip's.
        for _, line in ipairs(F.UI.lookReport()) do
            say("Forever Flip look: " .. line)
        end
        return
    end
    if msg == "dev" then
        say("Forever Flip: " .. F.Log.traceCommand("dev")[1])
        if F.UI and F.UI.refreshMessages then
            F.UI.refreshMessages()
        end
        return
    end
    if msg == "memory" then
        msg = "trace memory"
    end
    if msg == "trace" or msg:match("^trace%s") then
        -- The saved timeline and times of searches, checks and slow frames (Log.trace).
        local arg = msg:match("^trace%s+(.-)%s*$")
        local lines = F.Log.traceCommand(arg)
        -- The reports are long and get copied into a message: a window with the text selectable.
        -- The one-line answers (on, off, clear, dev) stay in the chat.
        local short = arg == "clear" or arg == "on" or arg == "off" or arg == "dev"
        if not short and F.UI and F.UI.showText then
            F.UI.showText(F.Locale.text("Trace: press Ctrl+A, then Ctrl+C to copy."), table.concat(lines, "\n"))
            return
        end
        for _, line in ipairs(lines) do
            say(line)
        end
        if F.UI and F.UI.refreshMessages then
            F.UI.refreshMessages()
        end
        return
    end
    if msg == "client" then
        -- The newer game calls the addon uses or could use, tried once (Compat.checkClient). The
        -- text is a chunk of saved history as long as those a logout writes.
        local rows = {}
        for i = 1, 6000 do
            rows[i] = string.format("%d,%d,%d,%d;", 20000 + i % 30, 1000 + i * 7919 % 9000, i * 31 % 977, i % 13)
        end
        local r = F.Compat.checkClient(U.concat(rows), "Interface\\AddOns\\ForeverFlip\\Media\\Codex-check.svg")
        local function answer(value)
            return value and L("yes") or L("no")
        end
        local version, build = "?", "?"
        if GetBuildInfo then
            version, build = GetBuildInfo()
        end
        local lines = {
            string.format("Forever Flip %s, %s %s", F.version, version, build),
            string.format(L("The game has: %s"), table.concat(r.have, ", ")),
            string.format(L("Missing: %s"), r.missing[1] and table.concat(r.missing, ", ") or "-"),
            r.packed
                    and string.format(
                        L(
                            "Saved history: %d bytes became %d in %.2f ms and were read back in %.2f ms. The same text: %s"
                        ),
                        r.size,
                        r.packed,
                        r.packMs,
                        r.unpackMs,
                        answer(r.same)
                    )
                or L("Saved history stays uncompressed in this client."),
            string.format(L("Broken letters count as digits: %s"), answer(r.digits)),
            string.format(L("A frozen table refuses a write: %s"), answer(r.frozen)),
            string.format(L("Memory of one call: %s"), r.kb and string.format("%.1f KiB", r.kb) or "-"),
            string.format(L("An SVG icon of the addon loads: %s"), answer(r.svg)),
        }
        local function show()
            F.UI.showText(L("Game check: press Ctrl+A, then Ctrl+C to copy."), table.concat(lines, "\n"))
        end
        local checking = F.Share.checkWhispers(function(w)
            lines[#lines + 1] = string.format(
                L("Whispers to yourself: %d of %d came back in %.1f s, %d of them unchanged."),
                w.came,
                w.sent,
                w.seconds,
                w.whole
            )
            lines[#lines + 1] = string.format(L("The game slowed them down: %s"), answer(w.slow))
            lines[#lines + 1] = string.format(L("An answer to their sender arrives: %s"), answer(w.answered))
            lines[#lines + 1] = string.format(L("Your own messages are recognized: %s"), answer(w.known))
            show()
        end)
        if checking then
            say(
                "Forever Flip: "
                    .. L("Checking the game with whispers to yourself. The result opens within 40 seconds.")
            )
        else
            show()
        end
        return
    end
    if msg == "probe" then
        -- Which numbers name a gear version without its translated name: the links of the last full
        -- scan's auctions are saved for the developer (F.db.probe), with the time reading them took.
        local n = F.AH.replicateCount()
        if n <= 0 then
            say("Forever Flip: " .. L("Run a full scan first, then /ff probe with the auction house still open."))
            return
        end
        local links, found, sampled = {}, 0, 0
        local start = debugprofilestop and debugprofilestop()
        for i = 0, n - 1, math.max(1, math.ceil(n / 20000)) do
            local _, link = F.AH.replicateLink(i)
            local body, name = string.match(link or "", "|H(item:[^|]*)|h%[(.-)%]")
            sampled = sampled + 1
            if body and found < 4000 and not links[body] then
                links[body], found = name, found + 1
            end
        end
        local ms = start and math.floor(debugprofilestop() - start) or 0
        F.db.probe = { at = F.Engine.clock(), auctions = n, sampled = sampled, ms = ms, links = links }
        say(
            "Forever Flip: "
                .. string.format(L("%d auctions read in %d ms, %d links saved. Now type /reload."), sampled, ms, found)
        )
        return
    end
    if msg == "diag" then
        local restriction = F.Report.postRestriction(L)
        if restriction then
            say("Forever Flip: " .. restriction)
        end
        local blocked = F.db and type(F.db.blockedActions) == "table" and F.db.blockedActions or {}
        if #blocked == 0 then
            say("Forever Flip: " .. L("No blocked action recorded."))
        end
        for _, b in ipairs(blocked) do
            -- The whole line goes to the developer, so its English words are translated; the event's
            -- name and the function name that the game gave are left as they are.
            say(
                string.format(
                    "Forever Flip %s: %s %s, %s; %s",
                    U.brand(b.version),
                    E.blockedKindText(b.event),
                    tostring(b.func),
                    F.UI and F.UI.age and F.UI.age(b.at) or tostring(b.at),
                    (b.doing ~= "" and b.doing or "-")
                        .. (b.guild and " (" .. L("the game's guild Discord window") .. ")" or "")
                )
            )
        end
        local last = F.Scan.last
        if not last then
            say("Forever Flip " .. U.brand(F.version) .. ": " .. L("No full scan yet."))
            return
        end
        local s = last.stats
        say(
            string.format(
                "Forever Flip %s: %d auctions, %d read, %d skipped, %d own; %d items, vendor price known %d, below vendor %d, collecting sales data %d; deals %d",
                U.brand(F.version),
                last.total,
                last.read,
                last.skipped,
                last.own,
                s.items,
                s.vendorKnown,
                s.belowVendor,
                s.collecting,
                #F.Deals.list
            )
        )
        if F.db.scanOther and F.Scan.cooldown() > 0 then
            local by = F.db.scanOther
            say(
                string.format(
                    "  the 15 minutes count from a scan of %s",
                    type(by) == "string" and by or "another addon"
                )
            )
        end
        -- The last full scan requests and how each ended.
        for i, e in ipairs(F.db.scanLog or {}) do
            if i > 5 then
                break
            end
            say(
                string.format(
                    "  %s: %s%s, %d auctions in the list, after %d s",
                    date and date("%H:%M", e.at) or tostring(e.at),
                    e.outcome,
                    e.other and " (another addon's request)" or "",
                    e.count or 0,
                    math.floor((e.ended or e.at) - e.at)
                )
            )
        end
        return
    end
    if msg == "bags" then
        -- Why bag items are not on the Sell page (the auction house must be open).
        local missing = F.AH.bagReport()
        say(string.format("Forever Flip: " .. L("%d bag items are not on the Sell page."), #missing))
        for i = 1, math.min(30, #missing) do
            say("  " .. missing[i].link .. ": " .. missing[i].reason)
        end
        return
    end
    if msg == "export" then
        if F.UI and F.UI.showExport then
            F.UI.showExport()
        end
        return
    end
    if msg == "rescan" then
        -- After a scan the server never answered: allow the next request now.
        local left = F.Scan.answeredWait()
        if left > 0 then
            say(
                "Forever Flip: "
                    .. string.format(
                        L("the server answered the last full scan, so the next one is possible in %d:%02d."),
                        math.floor(left / 60),
                        left % 60
                    )
            )
            return
        end
        F.db.lastScan = 0
        say("Forever Flip: " .. L("the full scan can be requested again."))
        return
    end
    if msg == "refused" or msg:match("^refused%s") then
        -- The merchant refusals (db.refused): what is left off Sell to vendor and To
        -- vendor. A wrong one (a sale the server was too busy to take) keeps a good item off both
        -- lists, so "clear" forgets them all.
        local count = 0
        for _ in pairs(F.AH.refusedItems()) do
            count = count + 1
        end
        if msg:match("^refused%s+clear") then
            for id in pairs(F.AH.refusedItems()) do
                F.AH.refusedItems()[id] = nil
            end
            say(string.format("Forever Flip: " .. L("%d merchant refusals forgotten."), count))
            F.Engine.changed()
            return
        end
        local list = {}
        for id in pairs(F.AH.refusedItems()) do
            list[#list + 1] = id
        end
        table.sort(list)
        say(string.format("Forever Flip: " .. L("%d items a merchant refused."), #list))
        for i = 1, math.min(20, #list) do
            say("  " .. (U.itemInfo(list[i]) or "item") .. " (" .. list[i] .. ")")
        end
        if #list > 0 then
            say("Forever Flip: " .. L("/ff refused clear forgets them."))
        end
        return
    end
    local lang = msg:match("^lang%s+(%a+)$")
    if lang == "en" or lang == "uk" then
        F.UI.common.setLanguage(lang)
        say("Forever Flip: " .. L("saved"))
        return
    end
    say(
        "Forever Flip "
            .. U.brand(F.version)
            .. ": "
            .. L("open the auction house and use the Forever Flip tab.")
            .. " /ff show, /ff guide, /ff log, /ff diag, /ff bug, /ff trace"
    )
end

-- True, after saying so again, while the game runs without files a new build added (E.staleFiles).
-- Nothing is loaded then, and every key, button and command would fail with an error of its own.
function E.restartFirst()
    if E.staleFiles then
        staleFiles(E.staleFiles)
        return true
    end
    return false
end

-- DEV mode: hotkeys and slash commands are written down like clicks, errors and all.
local KEYS = { "keyBuy", "keyBuyNext", "keyPost", "keyCancel", "keyScan", "keyKeep", "keyFarmSkip", "keyFarmCard" }
for _, name in ipairs(KEYS) do
    local fn = E[name]
    E[name] = function(...)
        if not E.restartFirst() then
            return F.Log.action("key " .. name, fn, ...)
        end
    end
end
local slash = SlashCmdList.FOREVERFLIP
SlashCmdList.FOREVERFLIP = function(msg, ...)
    if E.restartFirst() then
        return
    end
    local command = type(msg) == "string" and msg:lower():match("^%s*(.-)%s*$")
    if command and (command == "qa" or command:match("^qa%s")) then
        return F.QA.command(command:sub(3):match("^%s*(.*)"))
    end
    return F.Log.action("slash /ff " .. tostring(msg), slash, msg, ...)
end
