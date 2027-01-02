-- Farm: what the player gathers and loots, how long it took, what it is worth and what it really sold for.
--
-- Everything that enters the bags is counted, with or without a run: the bags are compared after each change,
-- and what came from a merchant, the mail, a trade, the bank, the auction house or a craft is left out. The
-- loot window only says where a thing came from. A run adds time, stops and a goal to that.
--
-- A service: no windows here, and the game is asked through Compat and AH only.
local F = ForeverFlip
local U = F.Util
local C = F.Compat
local Farm = {}
F.Farm = Farm

local floor, min, max = math.floor, math.min, math.max

local function clock()
    return F.Engine.clock()
end

-- The saved part
local LISTS = {
    "sessions",
    "rates",
    "flights",
    "loot",
    "places",
    "left",
    "names",
    "objects",
    "npcs",
    "opened",
    "lots",
    "kinds",
    "called",
    "held",
}
function Farm.saved()
    local s = F.db.farm
    if type(s) ~= "table" then
        s = {}
        F.db.farm = s
    end
    for _, field in ipairs(LISTS) do
        if type(s[field]) ~= "table" then
            s[field] = {}
        end
    end
    return s
end

-- Materials
-- What a material is: "ore", "herb", "cloth", "skin", or "stone" for what comes along with ore. Nil for the rest.
-- The common ones of both games; what the list of places says about ore and herbs goes before it.
local GATHER = {
    stone = {
        2770,
        2771,
        2775,
        2772,
        2776,
        3858,
        7911,
        10620,
        11370,
        2835,
        2836,
        2838,
        7912,
        12365,
        774,
        818,
        1210,
        1705,
        1206,
        1529,
        3864,
        7909,
        7910,
        12361,
        12799,
        12800,
    },
    herb = {
        2447,
        765,
        2449,
        785,
        2450,
        2452,
        2453,
        3820,
        3355,
        3369,
        3356,
        3357,
        3818,
        3821,
        3358,
        3819,
        4625,
        8831,
        8836,
        8838,
        8839,
        8845,
        8846,
        13463,
        13464,
        13465,
        13466,
        13467,
        13468,
    },
    skin = { 2934, 2318, 783, 2319, 4232, 4234, 4235, 4304, 8169, 8170, 8171, 15417, 15412, 15414, 15408 },
    cloth = { 2589, 2592, 4306, 4338, 14047, 14256 },
}
local groups
local function readGroups()
    local out = {}
    for name, list in pairs(GATHER) do
        for _, id in ipairs(list) do
            out[id] = name
        end
    end
    local static = F.Static.places or {}
    for name, list in pairs({ ore = static.oreItems, herb = static.herbItems, cloth = static.clothItems }) do
        for _, id in ipairs(list) do
            out[id] = name
            for _, rank in ipairs({ "second", "third" }) do
                local quality = static[rank] and static[rank][id]
                if quality then
                    out[quality] = name
                end
            end
        end
    end
    return out
end

local function learned(id)
    local s = F.db and F.db.farm
    local kind = type(s) == "table" and type(s.kinds) == "table" and s.kinds[id]
    return kind or nil
end

function Farm.group(id)
    groups = groups or readGroups()
    local kind = groups[id] or learned(id)
    return type(kind) == "number" and Farm.group(kind) or kind
end

-- The plain quality of a Retail material: its places and rates are kept under that one.
local plain
function Farm.plain(id)
    if not plain then
        plain = {}
        local static = F.Static.places or {}
        for _, rank in ipairs({ "second", "third" }) do
            for first, quality in pairs(static[rank] or {}) do
                plain[first], plain[quality] = first, first
            end
        end
    end
    local first = plain[id] or learned(id)
    return type(first) == "number" and first or id
end

-- Ore and herbs outside the lists, as in the older zones of Retail: the game files them under Metal & Stone and
-- Herb. The other qualities of one material have numbers of their own and the same name, so they go to the first.
-- Returns the material that the things of one vein, plant or shared place are about.
local TRADE, KINDS, ALONG = 7, { [7] = "ore", [9] = "herb" }, { [3] = true, [7] = true, [12] = true }
function Farm.meet(ids)
    local best, kind, worth
    for _, id in ipairs(ids) do
        local class, sub = C.itemClass(id)
        if not ALONG[class] then
            return nil -- a chest: its ore is no sign of a vein
        elseif class == TRADE and KINDS[sub] then
            local price = tonumber((F.AH.vendorPrice(id))) or 0
            if not worth or price > worth then
                best, kind, worth = id, KINDS[sub], price
            end
        end
    end
    if not best or Farm.group(best) then
        return best and Farm.plain(best)
    end
    local s, name = Farm.saved(), U.itemInfo(best)
    local first = name and s.called[name]
    s.kinds[best] = first and first ~= best and s.kinds[first] and first or kind
    if name and not first then
        s.called[name] = best
    end
    return Farm.plain(best)
end

-- An item's name, asked of the server when the game has not read the item yet. Farm.named counts the names that
-- came since, so that rows kept without one are made again.
Farm.named = 0
local unnamed = {}
function Farm.nameOf(id)
    local name = U.itemInfo(id)
    if not name then
        unnamed[id] = true
        F.AH.requestItem(id)
    end
    return name or "item:" .. id
end

-- The client has read an item (ITEM_DATA_LOAD_RESULT).
function Farm.itemReady(id, ok)
    if ok and unnamed[id] then
        unnamed[id] = nil
        Farm.named = Farm.named + 1
    end
end

-- A number of units in a sentence: 3.4, 57, 1,240.
function Farm.count(n)
    if n >= 10 then
        local whole = floor(n + 0.5)
        return BreakUpLargeNumbers and BreakUpLargeNumbers(whole) or tostring(whole)
    end
    return (string.format("%.1f", n):gsub("%.0$", ""))
end

-- Where the player is, asked when the zone changes and not at every loot.
Farm.here = {}
function Farm.onZone()
    if not F.db then
        return
    end
    local dungeon, kind = C.instance()
    local map = not dungeon and C.zoneMap() or nil
    Farm.here = { map = map, dungeon = dungeon, kind = kind }
    Farm.visitStep()
    if F.FarmTrip then
        F.FarmTrip.onZone(map)
    end
    F.Engine.emit("farmZone")
end

function Farm.placeName(place)
    if type(place) == "number" then
        return (C.mapInfo(place)) or F.Static.zoneNames and F.Static.zoneNames[place] or tostring(place)
    end
    return place ~= "" and place or F.Locale.text("Somewhere")
end

local function placeNow()
    local here = Farm.here
    return here.map or here.dungeon and here.dungeon:gsub("[,\n]", " ") or ""
end

-- Where a thing came from
-- m mined, h picked, s skinned, e enemies, c chest, q quest, f fished, i out of another item, o anything else.
Farm.HOW = { "m", "h", "s", "e", "c", "q", "f", "i", "o" }
Farm.LOOT_SECONDS = 5 -- a looted item reaches the bags within these
Farm.WAIT = 1 -- what has no source waits this long: the game may tell of a craft or a quest after the bags
Farm.AFTER = 2 -- a trade or a letter still fills the bags this long after its window closed

local windows, quietUntil = {}, 0
local seen, planted, seenAt = {}, {}, 0 -- the last loot window: item -> how
local waiting = {}
local made, questAt, wornAt, handleAt = {}, -100, -100, -100

-- A window that fills the bags with things nobody farmed.
function Farm.window(name, open)
    if open then
        windows[name] = true
    elseif windows[name] then
        windows[name] = nil
        quietUntil = F.Engine.uptime() + Farm.AFTER
    end
end

-- Windows of the game that give nothing by themselves: talking, quests, flights, trainers.
local TALK = { [0] = true, [2] = true, [3] = true, [4] = true, [6] = true, [7] = true }
function Farm.interaction(kind, open)
    if type(kind) == "number" and not C.secret(kind) and not TALK[kind] then
        Farm.window(kind, open)
    end
end

function Farm.onQuest()
    questAt = F.Engine.uptime()
end

function Farm.onWorn()
    wornAt = F.Engine.uptime()
end

function Farm.onMade(id)
    if type(id) == "number" and not C.secret(id) then
        made[id] = F.Engine.uptime()
    end
end

-- The spells that turn one thing in the bags into others: disenchanting, prospecting, milling.
local HANDLE = { [13262] = true, [31252] = true, [51005] = true }
function Farm.onCast(spell)
    if not C.secret(spell) and HANDLE[spell] then
        handleAt = F.Engine.uptime()
    end
end

-- UNIT_SPELLCAST_SENT names the vein or plant the player reaches for; the loot then says what it holds. So
-- its name becomes known in the client's own language, for the tooltips.
local reached
function Farm.onReach(target)
    reached = nil
    if type(target) == "string" and not C.secret(target) and target ~= "" then
        reached = { name = target, at = F.Engine.uptime() }
    end
end

-- Whether the player is opening something: a vein takes a few seconds, and its loot comes after them.
function Farm.reaching(now)
    return reached ~= nil and now - reached.at < 12
end

local function lootIn(i)
    local link = GetLootSlotLink and GetLootSlotLink(i)
    if C.secret(link) or type(link) ~= "string" then
        return nil
    end
    return tonumber(link:match("item:(%d+)"))
end

-- A chest can hold ore too. What a vein or a plant never gives tells it apart.
local function chest(items)
    local first
    for _, id in ipairs(items) do
        local group, class = Farm.group(id), C.itemClass(id)
        local vein = group == "ore" or group == "herb"
        if group == "cloth" or group == "skin" or class and not ALONG[class] or vein and first and first ~= group then
            return true
        end
        first = vein and group or first
    end
    return false
end

-- What a vein or plant is there for: by its number, else the first ore or herb it holds.
local function materialOf(object, items)
    local places = F.Static.places
    if object and places and places.containers and places.containers[object] then
        return nil
    end
    if object and places and places.planted and places.planted[object] then
        return places.planted[object]
    end
    local static = places and places.objects or {}
    local known = object and (static[object] or Farm.saved().objects[object])
    if known then
        return Farm.plain(known)
    elseif object and chest(items) then
        return nil
    end
    for _, id in ipairs(items) do
        local group = Farm.group(id)
        if group == "ore" or group == "herb" then
            return Farm.plain(id)
        end
    end
    return object and Farm.meet(items) or nil
end

-- LOOT_READY and LOOT_OPENED: the window is read before the game or another addon empties it.
function Farm.onLoot()
    if not F.db or not GetNumLootItems then
        return
    end
    local now = F.Engine.uptime()
    local count = GetNumLootItems()
    if C.secret(count) or not U.finite(count) then
        return
    end
    windows = {} -- nobody loots with a merchant or a letter open: a closing the game did not tell of ends here
    if now - seenAt > Farm.LOOT_SECONDS then
        seen, planted = {}, {}
    end
    seenAt = now
    Farm.lootAt = now
    local objects, from = {}, {}
    for i = 1, count do
        local id = lootIn(i)
        local kind, number, guid = C.lootSource(i)
        if id then
            from[id] = { kind = kind, object = number }
            if kind == "GameObject" and number then
                objects[guid] = objects[guid] or { number = number }
                table.insert(objects[guid], id)
            end
        end
    end
    local handled = now - handleAt < 8 or F.Disenchant.casting ~= nil
    local fishing = C.fishingLoot()
    for _, object in pairs(objects) do
        object.material = not fishing and materialOf(object.number, object) or nil
        if object.material then
            Farm.gathered(object.number, object.material, now)
        end
    end
    for id, source in pairs(from) do
        local group = Farm.group(id)
        -- The client classifies new expansion leathers even before our list knows them.
        if not group and source.kind == "Creature" and not handled and not fishing then
            local class, sub = C.itemClass(id)
            if not C.secret(class) and not C.secret(sub) and class == TRADE and sub == 6 then
                Farm.saved().kinds[id], group = "skin", "skin"
            end
        end
        local how
        if handled then
            how = false
        elseif fishing then
            how = "f"
        elseif source.kind == "GameObject" then
            local material
            for _, object in pairs(objects) do
                material = object.number == source.object and object.material or material
            end
            how = material and (Farm.group(material) == "herb" and "h" or "m") or "c"
        elseif source.kind == "Item" then
            how = "i"
        elseif group == "ore" or group == "stone" or group == "herb" then
            -- Without a source, or from the body of an enemy that is mined or picked.
            how = group == "herb" and "h" or "m"
        elseif group == "skin" then
            how = "s"
        else
            how = "e"
        end
        local plants = F.Static.places and F.Static.places.planted
        planted[id] = how == "h" and source.kind == "GameObject" and plants and plants[source.object] or nil
        seen[id] = how
    end
end

-- A vein or plant was opened: its place is worth remembering, and its name and number too.
local lastPlace
function Farm.gathered(object, material, now)
    local places = F.Static.places
    if object and places and places.planted and places.planted[object] then
        reached = nil
        return
    end
    local s = Farm.saved()
    if object and not (F.Static.places and F.Static.places.objects[object]) then
        s.objects[object] = material
    end
    if reached and now - reached.at < 15 then
        s.names[reached.name] = material
        reached = nil
    end
    -- LOOT_READY and LOOT_OPENED tell of the same vein.
    if lastPlace and lastPlace.object == object and now - lastPlace.at < 3 then
        return
    end
    lastPlace = { object = object, at = now }
    if F.FarmTrip then
        F.FarmTrip.gathered(material)
    end
end

-- The bags
-- The content of each slot as last seen. Only bags the game named are read again.
local bags, dirty, read = {}, {}, false

function Farm.bagUpdate(bag)
    dirty[tonumber(bag) or "all"] = true
end

local function readBag(bag, change)
    local old = bags[bag] or { link = {}, count = {}, id = {}, bound = {} }
    bags[bag] = old
    local slots = tonumber(C.bagSlots(bag)) or 0
    for slot = 1, max(slots, #old.count) do
        local info = slot <= slots and C.bagItem(bag, slot) or nil
        local link, count, id, bound = false, 0, false, false
        if C.readable(info) and info.itemID and not C.secret(info.itemID) and not C.secret(info.hyperlink) then
            link, id = info.hyperlink or false, info.itemID
            count, bound = tonumber(info.stackCount) or 1, info.isBound == true
        end
        if old.link[slot] ~= link or old.count[slot] ~= count or old.id[slot] ~= id then
            if change then
                change(old.id[slot], old.link[slot], -(old.count[slot] or 0), old.bound[slot])
                change(id, link, count, bound)
            end
            old.link[slot], old.count[slot], old.id[slot], old.bound[slot] = link, count, id, bound
        end
    end
end

-- A key a loot line can hold: the item's own, or "v:<id>" for a bound thing that only a merchant takes.
local function lootKey(id, link, bound)
    if bound then
        return "v:" .. id
    end
    return F.AH.keyFor(id, link or nil) or "i:" .. id
end

function Farm.keyID(key)
    return U.keyID(key) or tonumber(key:match("^v:(%d+)$"))
end

-- BAG_UPDATE_DELAYED: what came in since the last time.
function Farm.onBags()
    if not F.db then
        return
    end
    local change = {}
    local function note(id, link, count, bound)
        if id and count ~= 0 then
            local key = lootKey(id, link, bound)
            change[key] = (change[key] or 0) + count
        end
    end
    for _, bag in ipairs(C.bagIndexes()) do
        if not read or dirty.all or dirty[bag] then
            readBag(bag, read and note or nil)
        end
    end
    dirty = {}
    if not read then
        read = true
        return
    end
    local now = F.Engine.uptime()
    if next(windows) or now < quietUntil then
        return
    end
    for key, count in pairs(change) do
        if count > 0 then
            local id = Farm.keyID(key)
            local how = now - seenAt <= Farm.LOOT_SECONDS and seen[id]
            if how then
                Farm.add(key, count, how, planted[id])
            elseif how == nil or now - seenAt > Farm.LOOT_SECONDS then
                waiting[#waiting + 1] = { key = key, id = id, count = count, at = now }
                Farm.wake()
            end
        end
    end
end

-- Things without a loot window: rolled for, given by a quest, or not loot at all (made, taken off).
local function settle(now, all)
    if not waiting[1] then
        return
    end
    local left = {}
    for _, w in ipairs(waiting) do
        if not all and now - w.at < Farm.WAIT then
            left[#left + 1] = w
        elseif made[w.id] and math.abs(made[w.id] - w.at) < 5 or math.abs(wornAt - w.at) < 2 then
            F.Log.devTrace("farm.bags", "%s x%d is not loot", w.key, w.count)
        elseif handleAt > w.at - 8 and handleAt < w.at + 2 then
            F.Log.devTrace("farm.bags", "%s x%d came out of another item", w.key, w.count)
        else
            Farm.add(w.key, w.count, math.abs(questAt - w.at) < 3 and "q" or seen[w.id] or "o", planted[w.id])
        end
    end
    waiting = left
end

-- The days
-- A day is one text, a line for each place, source and item. The day under way is a table.
Farm.DAYS = 30
local today

local function packDay(day)
    local out = {}
    for line, count in pairs(day.list) do
        out[#out + 1] = line:sub(1, 1) .. count .. line:sub(2)
    end
    table.sort(out)
    return table.concat(out, "\n")
end

local function eachLine(text, fn)
    for how, count, place, key in tostring(text):gmatch("(%a)(%d+),([^,\n]*),([^\n]+)") do
        fn(how, tonumber(count), tonumber(place) or place, key)
    end
end

local function dayNow()
    local n = U.localDay(clock())
    if today and today.n ~= n then
        Farm.saveDay()
        today = nil
    end
    if not today then
        today = { n = n, list = {} }
        eachLine(Farm.saved().loot[n] or "", function(how, count, place, key)
            today.list[how .. "," .. place .. "," .. key] = count
        end)
    end
    return today
end

function Farm.saveDay()
    if not today then
        return
    end
    local loot = Farm.saved().loot
    loot[today.n] = next(today.list) and packDay(today) or nil
    for day in pairs(loot) do
        if type(day) ~= "number" or day <= today.n - Farm.DAYS then
            loot[day] = nil
        end
    end
end

-- A catch or hide tells us the zone, never the position of a school or a beast.
local activity = { s = "skin", f = "fish" }
local observed, observedDay
function Farm.personal(what)
    return what == "fish" or what == "skin"
end

-- Recorded examples or entries in this client's profession journal. Never count them as the player's loot.
function Farm.examples(map)
    local places = F.Static.places
    return places and places.activities and places.activities[map]
end

local function observe(list, map, how)
    if type(map) == "number" and activity[how] then
        list[map] = list[map] or {}
        if not list[map][activity[how]] then
            list[map][activity[how]] = true
            return true
        end
    end
end

-- Read the existing loot log once a day. New catches update the index as they arrive. The plan pauses between the days
-- and may never come back, so the index takes effect only when all of them are read.
function Farm.observed(rest)
    local now = dayNow()
    if now.n ~= observedDay then
        local found, days = {}, {}
        local function take(how, _, map, key)
            if activity[how] and key:sub(1, 2) ~= "v:" and Farm.keyID(key) then
                observe(found, map, how)
            end
        end
        for day, text in pairs(Farm.saved().loot) do
            if type(day) == "number" and day > now.n - Farm.DAYS and day < now.n and type(text) == "string" then
                days[#days + 1] = text
            end
        end
        for _, text in ipairs(days) do
            if text:find("[sf]%d+,") then
                eachLine(text, take)
            end
            if rest then
                rest()
            end
        end
        -- Today comes last, with what was caught during the pauses.
        for line in pairs(now.list) do
            local how, map, key = line:match("^([sf]),(%d+),(.+)$")
            if map then
                take(how, nil, tonumber(map), key)
            end
        end
        observed, observedDay = found, now.n
    end
    return observed
end

-- The trip clock includes the ride there. Only time and loot on site teach a zone.
function Farm.onSite(run)
    return run
        and run.map
        and run.map == Farm.here.map
        and not Farm.here.dungeon
        and not run.paused
        and not F.FarmTrip.detour()
end

-- One thing looted: into the day, into the run or the dungeon visit under way.
function Farm.add(key, count, how, temporary)
    local day = dayNow()
    local line = how .. "," .. placeNow() .. "," .. key
    day.list[line] = (day.list[line] or 0) + count
    Farm.version = (Farm.version or 0) + 1
    local id = key ~= "coin" and Farm.keyID(key)
    local marketable = id and key:sub(1, 2) ~= "v:"
    if marketable and activity[how] and (not observed or observe(observed, Farm.here.map, how)) then
        Farm.rateVersion = Farm.rateVersion + 1
    end
    local job = Farm.job()
    if job then
        job.loot[key] = (job.loot[key] or 0) + count
        job.lootAt = job.secs
        if job.paused == "idle" then
            Farm.resume()
        end
        local active = job.what and Farm.onSite(job)
        local personal = Farm.personal(job.what)
        if job.what and (temporary or not active or personal and activity[how] ~= job.what) then
            -- The trip total still includes bycatch and travel. The hourly figure does not.
            job.extra = job.extra or {}
            job.extra[key] = (job.extra[key] or 0) + count
        elseif
            active
            and marketable
            and (personal or Farm.group(id) and (how == "m" or how == "h" or how == "e" or how == "s"))
        then
            job.got[id] = (job.got[id] or 0) + count
        elseif active and key == "coin" then
            job.earned = (job.earned or 0) + count
        end
        -- Enemies have no places of their own to be found at: the loot itself says that the stop had one.
        if active and not personal and id and (how == "e" or how == "s") and Farm.takes(job.what, id) then
            F.FarmTrip.hit()
        end
    end
    F.Log.devTrace("farm.loot", "%s x%d %s", key, count, how)
    F.Engine.emit("farmLoot")
    F.Engine.changed(true)
end

-- Everything looted in the last `days` days, one entry for each item and source:
-- { key, id, how, qty, places = { place = qty } }.
function Farm.loot(days)
    local now, out, by = dayNow(), {}, {}
    local function take(how, count, place, key)
        local e = by[how .. key]
        if not e then
            e = { key = key, id = key ~= "coin" and Farm.keyID(key) or nil, how = how, qty = 0, places = {} }
            by[how .. key] = e
            out[#out + 1] = e
        end
        e.qty = e.qty + count
        e.places[place] = (e.places[place] or 0) + count
    end
    for line, count in pairs(now.list) do
        local how, place, key = line:match("^(%a),([^,]*),(.+)$")
        take(how, count, tonumber(place) or place, key)
    end
    for day, text in pairs(Farm.saved().loot) do
        if type(day) == "number" and day > now.n - days and day < now.n then
            eachLine(text, take)
        end
    end
    return out
end

-- Money
local purse, repairs
function Farm.onMerchant(open)
    repairs = open and C.repairCost() or nil
end

function Farm.onMoney()
    if not F.db then
        return
    end
    local money = F.Engine.wallet()
    local change = purse and money - purse or 0
    purse = money
    if change > 0 and not next(windows) and Farm.lootAt and F.Engine.uptime() - Farm.lootAt <= 3 then
        Farm.add("coin", change, "e")
    elseif change < 0 and repairs then
        local left = C.repairCost()
        if left < repairs and -change >= repairs - left then
            local job = Farm.job()
            if job then
                job.repairs = (job.repairs or 0) + repairs - left
            end
            repairs = left
        end
    end
end

-- What a thing is worth
-- The price the merchant window asks for a resale: the usual one, no more than today's lowest and than what has
-- sold. Kept for a minute, because the panel asks for it all the time.
Farm.QUOTE_SECONDS = 60
Farm.SELL_DAYS = 2 -- the market is asked for what sells in this many days
Farm.CHANCE = 0.4 -- under this (red in Deals) a unit counts at the merchant's price only
local quotes, highs, quotesScope = {}, {}, nil

local function readQuote(key, now, scope)
    local id = Farm.keyID(key)
    local vendor = id and F.AH.vendorPrice(id)
    local q = { key = key, id = id, at = now, vendor = U.finite(vendor) and vendor > 0 and vendor or 0 }
    local item = U.parseKey(key)
    if not item then
        return q
    end
    local history = F.Data.market(F.db, scope).history
    local h = history[key]
    local usual = h and not U.otherLanguage(key) and F.Market.usual(h)
    if not (U.finite(usual) and usual > 0) then
        return q
    end
    local day = type(h.days) == "table" and h.days[#h.days]
    local low = day and day.min
    local price = U.finite(low) and low > 0 and min(usual, low) or usual
    price = min(price, F.Market.saleCap(h) or price)
    local sale = F.Deals.saleability(key, h, price, now)
    q.kind, q.usual, q.ask = item.kind, usual, U.below(price)
    q.net = F.Market.unitNet(id, item.kind, key, q.ask)
    q.perDay = sale and sale.known and U.finite(sale.perDay) and sale.perDay or nil
    q.priced = day and U.finite(day.d) and day.d * 86400 or nil
    return q
end

-- What was read belongs to one auction house.
local function ofHouse()
    local scope = F.Engine.scope()
    if quotesScope ~= scope then
        quotes, highs, quotesScope = {}, {}, scope
    end
    return scope
end

-- `fresh`: read again, for a merchant's open window, which shows a price the moment it changes.
function Farm.quote(key, now, fresh)
    now = now or clock()
    local scope = ofHouse()
    local q = not fresh and quotes[key]
    if not q or now - q.at >= Farm.QUOTE_SECONDS or now < q.at then
        q = F.Data.reading(readQuote, key, now, scope)
        quotes[key] = q
    end
    return q
end

-- The same for another house whose prices are known, for "Which server"; nothing is kept.
function Farm.quoteIn(scope, key)
    return F.Data.reading(readQuote, key, clock(), scope)
end

-- The key an item has a price under, with the link of its lot where there is one. Nil when nobody has posted it. Gear is
-- named in its key, and the client names it only once it has loaded it. Until then the one price known under its number
-- is the one meant, because merchants sell no gear with an ending. With several the client is asked for the name.
function Farm.keyOf(id, link)
    local history = F.Data.market(F.db, F.Engine.scope()).history
    local key = F.AH.keyFor(id, link)
    if key and history[key] then
        return key
    elseif not key then
        local known, only, more = F.Data.keysOf(history).byId[id], nil, false
        for _, k in ipairs(type(known) == "table" and known or { known }) do
            if history[k] and not U.otherLanguage(k) then
                only, more = k, only ~= nil
            end
        end
        if more then
            Farm.nameOf(id)
        elseif only then
            return only
        end
    end
    for _, kind in ipairs({ "commodity", "item" }) do
        local k = U.key(kind, id)
        if history[k] then
            return k
        end
    end
end

-- The most a unit can bring: a quote only goes down from the usual price. It costs a tenth of a quote.
local function readHigh(id)
    local key = Farm.keyOf(id) or U.key("commodity", id)
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local usual = h and not U.otherLanguage(key) and F.Market.usual(h)
    return U.finite(usual) and usual or 0
end

function Farm.high(id)
    ofHouse()
    highs[id] = highs[id] or F.Data.reading(readHigh, id)
    return highs[id]
end

function Farm.quoteID(id, now)
    return Farm.quote(Farm.keyOf(id) or F.AH.keyFor(id) or U.key("commodity", id), now)
end

function Farm.forgetQuotes()
    quotes, highs = {}, {}
end

-- The Sale chance of Deals for what is posted in a day: a large batch goes up day by day, not at once. Kept with
-- the quote for the quantity asked last.
function Farm.chance(q, qty)
    if not q.ask then
        return nil
    end
    qty = max(1, floor(min(qty, q.perDay or qty) + 0.5))
    if q.chanceQty ~= qty then
        local chance, other = F.Data.reading(F.Deals.saleChanceOf, q.key, q.ask, qty)
        q.chanceQty, q.sold, q.other = qty, U.finite(chance) and chance or nil, other
    end
    return q.sold, q.other
end

-- What the player's characters hold of an item in bags, banks and mail and have on sale. On Retail goods that
-- stack have one market in the region, so every character counts.
local PLACES = { "bags", "bank", "mail" }
function Farm.holding(id, key)
    local units = key and F.Trade.onSale(key) or 0
    local all = F.AH.isRetail() and key and key:sub(1, 2) == "c:"
    for owner, c in pairs(F.db.chars or {}) do
        local mine = all or F.Engine.sharesGoods(owner, c)
        local stock = mine and type(c) == "table" and type(c.stock) == "table" and c.stock
        for _, place in ipairs(stock and PLACES or {}) do
            units = units + max(0, tonumber(stock[place] and stock[place][id]) or 0)
        end
    end
    return units
end

-- What `qty` units bring: at the auction house as many as the market still takes from this player, the rest at
-- a merchant. `held` (default: what the characters hold) are the units that go before them.
-- Returns the money, the units the auction house takes, and whether the figure can be counted on.
function Farm.worth(key, qty, held)
    if key == "coin" then
        return qty, 0, true
    end
    local q = Farm.quote(key)
    local each = q.net or 0
    if each <= q.vendor or qty <= 0 then
        return q.vendor * max(0, qty), 0, q.vendor > 0
    end
    local sells = qty
    if q.perDay then
        held = held or max(0, Farm.holding(q.id, key) - qty)
        sells = max(0, min(qty, q.perDay * Farm.SELL_DAYS - held))
    end
    local chance = Farm.chance(q, qty)
    if chance and chance < Farm.CHANCE then
        return q.vendor * qty, 0, q.vendor > 0
    end
    -- Without a measured sale the price is only a price: it is shown, not counted.
    return each * sells + q.vendor * (qty - sells), sells, q.perDay ~= nil
end

function Farm.total(loot, exclude)
    local sum = 0
    for key, qty in pairs(loot) do
        local money, _, counts = Farm.worth(key, qty - (exclude and exclude[key] or 0))
        sum = sum + (counts and money or 0)
    end
    return sum
end

-- Rates
-- What the player brings from a material in a zone: { secs, stops, found, got = { item = units } }.
Farm.rateVersion = 0
Farm.STALE = 8 * 604800 -- start fresh after eight weeks without a run for this target
Farm.LEARN = 3600 -- seconds of own farming until the first figure is gone
Farm.KEEP = 6 * 3600 -- older farming fades past these, so a change shows
-- Silver, gold, truesilver and Black Lotus come up in place of another vein or plant now and then: something the
-- way brings along, and nothing to promise an hour of.
Farm.RARE = { [2775] = true, [2776] = true, [7911] = true, [13468] = true }
-- Forever: the lowest published chance of one enemy to carry cloth, and one enemy a minute.
Farm.CLOTH = { [2589] = 0.28, [2592] = 0.18, [4306] = 0.28, [4338] = 0.23, [14047] = 0.3 }

function Farm.rateOf(map, what, make)
    local rates = Farm.saved().rates
    local r = type(rates[map]) == "table" and rates[map][what]
    if type(r) == "table" and (not r.at or type(r.at) == "number" and clock() - r.at < Farm.STALE) then
        return r
    end
    -- Reading the plan does not erase old records or change the history of finished runs.
    if make then
        rates[map] = type(rates[map]) == "table" and rates[map] or {}
        rates[map][what] = { secs = 0, stops = 0, found = 0, got = {} }
        return rates[map][what]
    end
end

function Farm.minutes(map, what)
    local r = Farm.rateOf(map, what)
    return r and min(60, floor((r.secs or 0) / 60 + 0.01)) or 0
end

function Farm.zone(map)
    local places = F.Static.places
    return places and (places.zones[map] or places.regions and places.regions[map]) or nil
end

-- Whether a kind of farming takes this material: "ore", "herb", "both", or one item.
function Farm.takes(what, id)
    local group = Farm.group(id)
    if what == "both" then
        return group == "ore" or group == "herb"
    end
    return what == id or what == group or type(what) == "number" and Farm.plain(id) == what
end

-- Which ore and herbs a zone has, whether their places are known or not.
function Farm.grows(map)
    local out, zone = {}, Farm.zone(map)
    if zone then
        for id in pairs(zone.up or {}) do
            out[id] = true
        end
        for _, id in ipairs(zone.grows or {}) do
            out[id] = true
        end
    end
    for id in pairs(F.FarmTrip and F.FarmTrip.foundIn(map) or {}) do
        out[id] = true
    end
    -- A zone without one place in the list, as the new ones of WoW Forever.
    for id in
        pairs(
            (F.AH.isRetail() or not (zone and (zone.ore or zone.herb))) and F.FarmAddons and F.FarmAddons.tally(map)
                or {}
        )
    do
        out[id] = true
    end
    return out
end

-- The careful first figure, units an hour by material: the low end of what is published, so that the first run
-- is more likely to beat it than to fall short of it. `can(id)` leaves out what the character cannot gather.
function Farm.first(map, what, can)
    local zone, out = Farm.zone(map), {}
    if Farm.personal(what) then
        return out
    end
    if type(what) == "number" and Farm.group(what) == "cloth" then
        local c = zone and zone.cloth and zone.cloth[what]
        if c then
            out[what] = 60 * min(c.chance / 100, Farm.CLOTH[what] or c.chance / 100)
        end
        return out
    end
    if F.AH.isRetail() then
        local located = F.FarmTrip.routeMaterials(map, what, can)
        local count = 0
        for _ in pairs(located) do
            count = count + 1
        end
        for id in pairs(located) do
            out[id] = 120 / count
        end
        return out
    end
    local list = {}
    for id in pairs(Farm.grows(map)) do
        if Farm.takes(what, id) and not Farm.RARE[id] and (not can or can(id)) then
            list[#list + 1] = id
        end
    end
    -- Up to six places, twice an hour. A material located only by another addon or by a player
    -- gets one share in a mixed loop. The number of map pins says nothing about how many are up.
    local up, all = {}, 0
    local yields = F.Static.places and F.Static.places.herbYield or {}
    for _, id in ipairs(list) do
        local n = zone and zone.up and zone.up[id]
        if not n and (F.FarmAddons.tally(map)[id] or F.FarmTrip.foundIn(map)[id]) then
            n = 1
        end
        up[id] = n and n * F.FarmTrip.open(map, id) or 0
        all = all + up[id]
    end
    for _, id in ipairs(list) do
        if up[id] > 0 then
            local amount = Farm.group(id) == "herb" and (yields[id] or 1) or 2
            out[id] = min(6, all) * up[id] / all * 2 * amount
        end
    end
    return out
end

-- Units an hour by material, the player's own minutes there (60 at most) and the copper an hour from enemies.
-- One short run is mostly luck, so the first figure gives way to the own one minute by minute.
function Farm.rate(map, what, can)
    local r, first = Farm.rateOf(map, what), Farm.first(map, what, can)
    -- Each shared rate already includes the time spent at empty stops. Blend it only into
    -- the starting figure, never into a full hour of the player's own measurements.
    local sample = (not r or (r.secs or 0) < Farm.LEARN) and F.FarmShare.sample(map, what) or nil
    if sample then
        local weight = next(first) and 0.5 or 1
        for id, qty in pairs(first) do
            first[id] = qty * (1 - weight)
        end
        for id, qty in pairs(sample.rate) do
            if not can or can(id) then
                first[id] = (first[id] or 0) + qty * weight
            end
        end
    end
    if not r or (r.secs or 0) < 1 then
        return first, 0, 0, sample
    end
    local part = next(first) and min(1, r.secs / Farm.LEARN) or 1
    local out = {}
    for id, qty in pairs(r.got or {}) do
        out[id] = qty / r.secs * 3600 * part
    end
    for id, qty in pairs(first) do
        out[id] = (out[id] or 0) + qty * (1 - part)
    end
    return out, Farm.minutes(map, what), (r.coin or 0) / r.secs * 3600 * part, sample
end

-- The material a kind of farming is about: the one it brings the most of.
function Farm.main(rate)
    local best, most = nil, -1
    for id, qty in pairs(rate) do
        local first = Farm.group(id) == "stone" and 0 or 1
        if first * 1e6 + qty > most or first * 1e6 + qty == most and id < best then
            best, most = id, first * 1e6 + qty
        end
    end
    return best
end

local function learn(run)
    if not (run.map and run.what) or run.what == "shop" or (run.farmed or 0) < 60 then
        return
    end
    -- Waiting in the zone without visiting a stop or gathering anything is not an empty loop.
    if (run.stops or 0) == 0 and not next(run.got) then
        return
    end
    -- A route over a border brings the mix of two zones, which is the rate of neither.
    if run.way and #F.FarmTrip.routeMaps(run.way) > 1 then
        return
    end
    local before, own = Farm.rate(run.map, run.what, F.FarmPlan and F.FarmPlan.can)
    local r = Farm.rateOf(run.map, run.what, true)
    if r.secs > Farm.KEEP then
        local keep = Farm.KEEP / r.secs
        for _, field in ipairs({ "secs", "stops", "found", "coin" }) do
            r[field] = (r[field] or 0) * keep
        end
        for id, qty in pairs(r.got) do
            r.got[id] = qty * keep
        end
    end
    r.secs, r.at = r.secs + run.farmed, clock()
    r.stops, r.found = (r.stops or 0) + (run.stops or 0), (r.found or 0) + (run.found or 0)
    for id, qty in pairs(run.got) do
        r.got[id] = (r.got[id] or 0) + qty
    end
    if run.what == "cloth" or Farm.group(run.what) == "cloth" then
        r.coin = (r.coin or 0) + (run.earned or 0)
    end
    Farm.rateVersion = Farm.rateVersion + 1
    F.FarmShare.onFinish(run)
    local after, now = Farm.rate(run.map, run.what, F.FarmPlan and F.FarmPlan.can)
    local main = Farm.main(run.got) or Farm.main(after)
    return main
        and {
            id = main,
            hour = floor((run.got[main] or 0) / run.farmed * 3600 + 0.5),
            from = floor((before[main] or 0) + 0.5),
            to = floor((after[main] or 0) + 0.5),
            own = own,
            now = now,
        }
end

-- A run
Farm.IDLE = 600 -- seconds without loot until the run pauses itself
Farm.STEP = 0.2 -- seconds between looks at the player's place
Farm.LAST = 15 -- the stops the marks and the gold an hour are about
Farm.nextAt = math.huge

-- Something has to be looked at soon: the run, or a thing without a source.
function Farm.wake()
    Farm.nextAt = min(Farm.nextAt, F.Engine.uptime() + Farm.STEP)
end

function Farm.run()
    local run = F.db and F.db.farm and F.db.farm.run
    return type(run) == "table" and run or nil
end

-- Every run that is not finished: the one under way first, then those set aside, the latest first.
function Farm.runs()
    local out = { Farm.run() }
    for _, run in ipairs(F.db and Farm.saved().held or {}) do
        out[#out + 1] = run
    end
    return out
end

-- The runs are kept for the whole account. One of another character takes no loot of this one: what it brought is
-- looked for among the sales at that character's auction house.
function Farm.mine(run)
    return run.owner == F.Engine.owner()
end

-- What loot goes to: the run, else the visit to a dungeon.
function Farm.job()
    local run = Farm.run()
    if run and Farm.mine(run) then
        return run
    end
    return F.db.farm and Farm.here.dungeon and F.db.farm.visit or nil
end

local function fresh(fields)
    fields.at, fields.owner, fields.scope = clock(), F.Engine.owner(), F.Engine.scope()
    fields.secs, fields.farmed, fields.lootAt = 0, 0, 0
    fields.loot, fields.got = {}, {}
    return fields
end

Farm.HELD = 5 -- runs set aside; the oldest one past these is finished

-- Another run begins: this one waits with what it brought. One that never got anywhere is dropped.
local function setAside()
    local s, run = Farm.saved(), Farm.run()
    if not run then
        return
    end
    settle(F.Engine.uptime(), true)
    s.run = nil
    F.FarmTrip.finish()
    if next(run.loot) or (run.stops or 0) > 0 then
        run.paused = "held"
        table.insert(s.held, 1, run)
        while #s.held > Farm.HELD do
            Farm.finish(s.held[#s.held])
        end
    end
end

-- The unfinished run of this character with the same goal.
local function unfinished(target)
    for _, run in ipairs(Farm.runs()) do
        local same
        if target.way then
            same = run.way == target.way
        else
            same = not run.way and run.map == target.map and run.what == target.what
        end
        if same and Farm.mine(run) then
            return run
        end
    end
end

-- Two lists of merchants as one, each of them once.
local function together(first, second)
    local out, seen = {}, {}
    for _, list in ipairs({ first or {}, second or {} }) do
        for _, stop in ipairs(list) do
            if not seen[stop.npc] then
                seen[stop.npc] = true
                out[#out + 1] = stop
            end
        end
    end
    return out[1] and out or nil
end

-- target = { map, what ("shop" only leads to merchants), plan = copper expected, way = the player's own route
-- (FarmTrip.packRoute), buy = the merchants to visit first, instead = true to finish the run under way }; `limit` in
-- seconds, nil for no limit. A goal that already has a run goes on with it.
function Farm.start(target, limit)
    local s = Farm.saved()
    -- A run that only leads to merchants becomes a part of this one.
    local shop = s.run and s.run.what == "shop" and s.run or nil
    if shop then
        target.buy = together(Farm.mine(shop) and shop.buy or nil, target.buy)
        Farm.finish()
    end
    local known = not target.instead and unfinished(target)
    if known then
        known.limit = limit and known.secs + limit or nil
        known.buy = together(known.buy, target.buy)
        if known == s.run and not known.paused then
            F.Engine.emit("farmRun")
            F.Engine.changed()
        else
            Farm.resume(known)
        end
        return known
    end
    if target.instead then
        Farm.finish()
    else
        setAside()
    end
    Farm.closeVisit(true)
    s.run = fresh({
        map = target.map,
        what = target.what,
        way = target.way,
        plan = target.plan,
        limit = limit,
        stops = 0,
        found = 0,
        empty = 0,
        marks = "",
        log = {},
        free = C.freeReagentSlots(),
    })
    if target.what ~= "shop" then
        Farm.result = nil
    end
    Farm.last = F.Engine.uptime()
    if F.FarmTrip then
        F.FarmTrip.start(s.run, target)
    end
    Farm.wake()
    F.Log.trace("farm.run", "start %s %s, limit %s", tostring(target.map), tostring(target.what), tostring(limit))
    F.FarmShare.onRun()
    F.Engine.emit("farmRun")
    F.Engine.changed()
    return s.run
end

-- The way to a merchant, a stop as in target.buy. A run under way takes him in first and farms on after him;
-- without one it is a run of its own, which ends at the auction house.
function Farm.toMerchant(stop)
    local run = Farm.run()
    if not run or not Farm.mine(run) then
        return Farm.start({ map = stop.map, what = "shop", buy = { stop } })
    end
    run.buy = together(run.buy, { stop })
    F.FarmTrip.nearestFirst(run)
    Farm.resume()
    F.Engine.emit("farmStop")
    F.Engine.emit("farmRun")
    F.Engine.changed()
    return run
end

-- why: "you", "away", "idle", "left" (the game was closed), "held" (another run was started).
function Farm.pause(why)
    local run = Farm.run()
    if run and not run.paused then
        run.paused = why
        F.FarmShare.onRun()
        F.Engine.emit("farmRun")
        F.Engine.changed()
    end
end

-- Another character goes on with a goal: that is a run of their own, and the old one waits for who began it. The
-- merchants were chosen by the prices of one auction house, so they come along only where it is the same.
local function takeOver(run)
    local same = run.scope == F.Engine.scope()
    local buy = same and run.buy and run.buy[1] and run.buy or nil
    if run.what == "shop" and not buy then
        return Farm.finish(run)
    end
    return Farm.start(
        { map = run.map, what = run.what, way = run.way, plan = same and run.plan or nil, buy = buy },
        run.limit and run.limit > run.secs and run.limit - run.secs or nil
    )
end

-- `other` is a run that was set aside: the one under way takes its place there.
function Farm.resume(other)
    local goal = other or Farm.run()
    if goal and not Farm.mine(goal) then
        return takeOver(goal)
    end
    local held = Farm.saved().held
    for i, one in ipairs(other and held or {}) do
        if one == other then
            table.remove(held, i)
            setAside()
            Farm.saved().run = one
            one.free = C.freeReagentSlots()
            F.FarmTrip.lay(one)
            break
        end
    end
    local run = Farm.run()
    if run and run.paused then
        run.paused, run.lootAt = nil, run.secs
        Farm.last = F.Engine.uptime()
        Farm.wake()
        F.FarmShare.onRun()
        F.Engine.emit("farmRun")
        F.Engine.changed()
    end
end

function Farm.noLimit()
    local run = Farm.run()
    if run then
        run.limit = nil
        F.Engine.emit("farmRun")
    end
end

-- What the player has to decide, or nil: "paused", "full" (no room in the bags), "shop" (what the merchant of the
-- trip has), "time", "layer" (he wants to another one), "crowded", "track" (the minimap does not show what is
-- gathered).
function Farm.question()
    local run = Farm.run()
    if not run then
        return nil
    elseif run.paused then
        return "paused"
    elseif not run.packed and C.freeReagentSlots() < 1 then
        return "full"
    elseif F.FarmTrip.shop() then
        return "shop"
    elseif run.limit and run.secs >= run.limit then
        return "time"
    elseif run.layer then
        return "layer"
    elseif not run.stay and F.db.settings.farmCrowded ~= false and F.FarmTrip.crowded() then
        return "crowded"
    elseif not run.blind and F.FarmTrip.untracked() then
        return "track"
    end
end

-- Minutes until the bags are full at the pace of this run, or nil.
function Farm.fullIn()
    local run = Farm.run()
    local free = run and C.freeReagentSlots()
    local used = run and (run.free or 0) - free or 0
    if used < 2 or run.secs < 300 then
        return nil
    end
    return floor(free * run.secs / used / 60)
end

-- Copper the run is worth so far, and an hour over its last stops, so it falls soon after a place dries up.
function Farm.worthNow(run)
    run = run or Farm.run()
    if not run then
        return 0, 0
    end
    local worth = Farm.total(run.loot) - (run.repairs or 0)
    local from = run.log[1]
    local secs, money = run.farmed, run.extra and Farm.total(run.loot, run.extra) - (run.repairs or 0) or worth
    if from and #run.log > Farm.LAST then
        secs, money = run.farmed - from[1], money - from[2]
    end
    return worth, secs >= 60 and max(0, money) / secs * 3600 or nil
end

-- A stop of the loop was passed: with a vein, or empty.
function Farm.stop(found)
    local run = Farm.run()
    if not run then
        return
    end
    run.stops, run.found = run.stops + 1, run.found + (found and 1 or 0)
    run.empty = found and 0 or run.empty + 1
    run.marks = (run.marks .. (found and "1" or "0")):sub(-Farm.LAST)
    run.log[#run.log + 1] = { floor(run.farmed), floor(Farm.total(run.loot, run.extra) - (run.repairs or 0)) }
    while #run.log > Farm.LAST + 1 do
        table.remove(run.log, 1)
    end
    F.Engine.emit("farmRun")
end

-- The stop that was counted as empty last had something after all.
function Farm.foundLate()
    local run = Farm.run()
    if run then
        run.found, run.empty = run.found + 1, 0
        run.marks = run.marks:gsub("0([^0]*)$", "1%1")
        F.Engine.emit("farmRun")
    end
end

-- Finished runs
Farm.SESSIONS = 100

local function packLoot(list)
    local out = {}
    for i, e in ipairs(list) do
        out[i] = table.concat({ e.qty, e.sold or 0, e.earned or 0, floor((e.worth or 0) + 0.5), e.key }, ",")
    end
    return table.concat(out, "\n")
end

local unpacked = setmetatable({}, { __mode = "k" })
-- What a session brought: { key, id, qty, sold, earned, worth = copper expected when it ended }.
function Farm.sessionLoot(session)
    local list = unpacked[session]
    if not list then
        list = {}
        for qty, sold, earned, worth, key in tostring(session.loot):gmatch("(%d+),(%d+),(%d+),(%d+),([^\n]+)") do
            list[#list + 1] = {
                key = key,
                id = key ~= "coin" and Farm.keyID(key) or nil,
                qty = tonumber(qty),
                sold = tonumber(sold),
                earned = tonumber(earned),
                worth = tonumber(worth),
            }
        end
        unpacked[session] = list
    end
    return list
end

local function keep(job, auto)
    local list = {}
    for key, qty in pairs(job.loot) do
        local worth, _, counts = Farm.worth(key, qty)
        list[#list + 1] = { key = key, qty = qty, worth = counts and worth or 0 }
    end
    if #list == 0 and (auto or not job.what or (job.stops or 0) == 0 or job.farmed < 60) then
        return nil
    end
    table.sort(list, function(a, b)
        if a.worth ~= b.worth then
            return a.worth > b.worth
        end
        return a.key < b.key
    end)
    local session = {
        at = job.at,
        secs = floor(job.secs),
        farmed = floor(job.farmed),
        owner = job.owner,
        scope = job.scope,
        place = job.way and F.FarmTrip.routeMaps(job.way)[1] or job.map or job.place,
        way = job.way,
        what = job.what,
        plan = job.plan and floor(job.plan) or nil,
        repairs = job.repairs and floor(job.repairs) or nil,
        stops = job.stops,
        found = job.found,
        auto = auto or nil,
        taught = job.taught,
        loot = packLoot(list),
    }
    local sessions = Farm.saved().sessions
    table.insert(sessions, 1, session)
    while #sessions > Farm.SESSIONS do
        table.remove(sessions)
    end
    return session
end

-- Ends the run under way, or the one given that was set aside.
function Farm.finish(run)
    local s = Farm.saved()
    run = run or s.run
    if not run then
        return nil
    end
    local current = run == s.run
    if current then
        settle(F.Engine.uptime(), true)
    end
    run.taught = learn(run)
    if current then
        s.run = nil
    end
    for i, held in ipairs(s.held) do
        if held == run then
            table.remove(s.held, i)
            break
        end
    end
    -- An empty run stays readable too: it still taught the rate. One that only led to merchants has no result.
    local shop = run.what == "shop"
    local session = keep(run, shop)
    Farm.result = session
        or shop and Farm.result
        or {
            at = run.at,
            secs = floor(run.secs),
            farmed = floor(run.farmed),
            place = run.map,
            way = run.way,
            what = run.what,
            loot = "",
        }
    if current and F.FarmTrip then
        F.FarmTrip.finish()
    end
    F.Log.trace("farm.run", "finish after %d s, %d of %d stops", run.secs, run.found or 0, run.stops or 0)
    F.FarmShare.onRun()
    F.Engine.emit("farmRun", Farm.result)
    F.Engine.changed()
    return Farm.result
end

-- Deletes a run: one that is not finished ends without a result, a finished one leaves the list. What it taught the
-- table and the Loot page stays. Until the game closes the latest ones can be brought back.
Farm.UNDROP = 20
local dropped = {}
local function takeOut(list, one)
    for i, entry in ipairs(list) do
        if entry == one then
            table.remove(list, i)
            return i
        end
    end
end

function Farm.drop(one)
    local s = Farm.saved()
    local current = one ~= nil and one == s.run
    local gone = { one = one, result = one ~= nil and one == Farm.result or nil }
    if current then
        settle(F.Engine.uptime(), true)
        s.run = nil
        F.FarmTrip.finish()
        one.paused, gone.held = "held", 1
    else
        gone.held = takeOut(s.held, one)
        gone.session = not gone.held and takeOut(s.sessions, one) or nil
    end
    if not (gone.held or gone.session or gone.result) then
        return false
    end
    if gone.result then
        Farm.result = nil
    end
    dropped[#dropped + 1] = gone
    if #dropped > Farm.UNDROP then
        table.remove(dropped, 1)
    end
    if current then
        F.FarmShare.onRun()
    end
    F.Engine.emit("farmRun")
    F.Engine.changed()
    return true
end

function Farm.canUndrop()
    return dropped[1] ~= nil
end

-- Brings back the run deleted last; one that was under way waits for Resume.
function Farm.undrop()
    local gone = table.remove(dropped)
    if not gone then
        return nil
    end
    local s = Farm.saved()
    if gone.held then
        table.insert(s.held, min(gone.held, #s.held + 1), gone.one)
    elseif gone.session then
        table.insert(s.sessions, min(gone.session, #s.sessions + 1), gone.one)
    end
    if gone.result and not Farm.result then
        Farm.result = gone.one
    end
    F.Engine.emit("farmRun")
    F.Engine.changed()
    return gone.one
end

-- A visit to a dungeon is a run that notices itself. Who dies and walks back in is still on the same visit.
Farm.RETURN = 1800
function Farm.visitStep()
    local s = Farm.saved()
    local here, now = Farm.here, clock()
    local visit = s.visit
    if visit and visit.inside then
        visit.secs = visit.secs + max(0, now - visit.inside)
        visit.inside = nil
        visit.leftAt = now
    end
    if s.run and Farm.mine(s.run) then
        return
    end
    if here.dungeon then
        if
            visit
            and (visit.place ~= placeNow() or not Farm.mine(visit) or now - (visit.leftAt or now) > Farm.RETURN)
        then
            Farm.closeVisit(true)
            visit = nil
        end
        if not visit then
            visit = fresh({ place = placeNow() })
            s.visit = visit
        end
        visit.inside = now
    end
end

function Farm.closeVisit(all)
    local s = Farm.saved()
    local visit = s.visit
    if not visit or not all and (visit.inside or clock() - (visit.leftAt or 0) <= Farm.RETURN) then
        return
    end
    if visit.inside then
        visit.secs = visit.secs + max(0, clock() - visit.inside)
    end
    s.visit = nil
    visit.farmed = visit.secs
    if visit.secs >= 60 then
        keep(visit, true)
    end
end

-- The finished runs of the last `days` days, the newest first; a dungeon visit still open is not among them.
function Farm.sessions(days)
    Farm.closeVisit()
    local first, out = U.localDay(clock()) - (days or Farm.DAYS), {}
    for _, session in ipairs(Farm.saved().sessions) do
        if U.localDay(session.at) > first then
            out[#out + 1] = session
        end
    end
    return out
end

-- What a run has earned: copper from sales, copper expected for the rest, units, units sold.
function Farm.sessionMoney(session)
    local earned, rest, units, sold = 0, 0, 0, 0
    for _, e in ipairs(Farm.sessionLoot(session)) do
        if e.key == "coin" then
            earned = earned + e.qty
        else
            earned, units, sold = earned + e.earned, units + e.qty, sold + e.sold
            rest = rest + e.worth * (e.qty - e.sold) / max(1, e.qty)
        end
    end
    return earned - (session.repairs or 0), rest, units, sold
end

-- Units sold by any of the player's characters go to the oldest run of the house that still has some, never
-- more than it brought. The caller took off what had been bought: bought goods count as sold first.
local function sameHouse(session, key, scope)
    return session.scope == scope or F.AH.isRetail() and key:sub(1, 2) == "c:"
end

function Farm.credit(match, units, money, scope)
    local sessions = Farm.saved().sessions
    local left = units
    for i = #sessions, 1, -1 do
        local session = sessions[i]
        for _, e in ipairs(left > 0 and Farm.sessionLoot(session) or {}) do
            local n = match(e) and sameHouse(session, e.key, scope) and min(left, e.qty - e.sold) or 0
            if n > 0 then
                e.sold, e.earned = e.sold + n, e.earned + floor(money * n / units + 0.5)
                left = left - n
                session.loot = packLoot(Farm.sessionLoot(session))
            end
        end
    end
    return units - left
end

-- `qty` units of `key` sold for `money`, `bought` of them out of stock the player had paid for.
function Farm.onSale(key, qty, money, bought, scope)
    local free = qty - max(0, min(qty, bought or 0))
    if free < 1 or not F.db.farm then
        return
    end
    local bound = "v:" .. (U.keyID(key) or "")
    Farm.credit(function(e)
        return e.key == key or e.key == bound
    end, free, money * free / qty, scope or F.Engine.scope())
end

-- A sale no stock was found for: the mail names the item only.
function Farm.onNamedSale(name, qty, money)
    if qty < 1 or not F.db.farm then
        return
    end
    name = string.lower(name)
    Farm.credit(function(e)
        local known = e.id and U.itemInfo(e.id)
        local item = U.parseKey(e.key)
        return known and string.lower(item and item.kind == "gear" and item.name or known) == name
    end, qty, money, F.Engine.scope())
end

-- Login, every step, logout
function Farm.onLogin(first, reload)
    Farm.here = {}
    purse = F.Engine.wallet()
    F.FarmAddons.onLogin()
    if type(F.db.farm) == "table" and (first or reload) then
        local run = Farm.run()
        if run and not reload and first and not run.paused then
            run.paused = "left"
        end
        if run and not Farm.mine(run) then
            run.paused = "left" -- a pause for being away would end by itself
        end
        local visit = F.db.farm.visit
        if type(visit) == "table" and visit.inside then
            visit.leftAt, visit.inside = visit.seenAt or visit.inside, nil
        end
    end
    Farm.last = F.Engine.uptime()
    if Farm.run() then
        Farm.wake()
    end
    Farm.onZone()
end

function Farm.due(now)
    return now >= Farm.nextAt
end

function Farm.step(now)
    Farm.nextAt = math.huge
    settle(now)
    Farm.lookAgain(now)
    if waiting[1] then
        Farm.nextAt = now + Farm.STEP
    end
    local run = Farm.run()
    if not run then
        return
    end
    Farm.nextAt = min(Farm.nextAt, now + (run.paused and 1 or Farm.STEP))
    local passed = max(0, min(5, now - (Farm.last or now)))
    Farm.last = now
    if run.paused then
        if run.paused == "away" and not C.away() then
            Farm.resume()
        end
        return
    end
    -- He knew that the bags were full. With room in them again, the next time is news.
    if run.packed and not run.mail and C.freeReagentSlots() >= 1 then
        run.packed = nil
    end
    run.secs = run.secs + passed
    if not Farm.onSite(run) then
        run.lootAt = run.secs -- travel and errands are not idling
    else
        run.farmed = run.farmed + passed
        if not Farm.personal(run.what) then
            F.FarmShare.spent(run.map, passed)
        end
    end
    F.FarmShare.location(run)
    F.FarmTrip.step(run, now)
    if C.away() then
        Farm.pause("away")
    elseif run.secs - run.lootAt > Farm.IDLE then
        Farm.pause("idle")
    end
    local shown = floor(run.secs)
    if shown ~= Farm.shownSecond then
        Farm.shownSecond = shown
        F.Engine.emit("farmTick")
    end
end

function Farm.logout()
    if not F.db or type(F.db.farm) ~= "table" and not today then
        return
    end
    settle(F.Engine.uptime(), true)
    Farm.saveDay()
    local visit = Farm.saved().visit
    if visit and visit.inside then
        visit.secs = visit.secs + max(0, clock() - visit.inside)
        visit.inside = clock()
        visit.seenAt = clock()
    end
    F.FarmTrip.save()
    F.FarmShare.save()
end

-- What the events mean for the Farm tab (Core.lua calls them before anything else hears of the event).
-- ONLY: events nobody else in the addon needs, so nothing is redrawn after them.
Farm.ONLY = {
    LOOT_READY = true,
    QUEST_TURNED_IN = true,
    QUEST_LOOT_RECEIVED = true,
    PLAYER_EQUIPMENT_CHANGED = true,
    PLAYER_INTERACTION_MANAGER_FRAME_SHOW = true,
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = true,
    TRADE_SHOW = true,
    TRADE_CLOSED = true,
    PLAYER_CONTROL_LOST = true,
    PLAYER_CONTROL_GAINED = true,
    ZONE_CHANGED_NEW_AREA = true,
    WHO_LIST_UPDATE = true,
    UNIT_SPELLCAST_SENT = true,
    SHARD_TRANSFER = true,
    SHARD_TRANSFER_IMMINENT = true,
    SHARD_TRANSFER_CANCELLED = true,
}

-- A merchant's window fills bit by bit and its filter is set back only after the addons have heard of it. So it is
-- read at once, half a second later, and then until all of it is there.
local merchant, lookAt, looks
Farm.LOOK, Farm.LOOKS = 0.5, 20

local function look()
    local rows, whole = F.Merchant.shelf()
    local shown = F.FarmStock.learn(merchant, C.npcName(), rows, whole)
    if whole then
        F.FarmShare.onShelf(merchant, shown)
    end
    return whole
end

local function lookSoon(times)
    lookAt, looks = F.Engine.uptime() + Farm.LOOK, times
    Farm.nextAt = min(Farm.nextAt, lookAt)
end

function Farm.lookAgain(now)
    if not merchant or not lookAt then
        return
    elseif now >= lookAt then
        lookAt = nil
        F.Merchant.forget()
        if not look() and looks > 1 then
            lookSoon(looks - 1)
        end
        F.Engine.emit("farmStop")
    end
    Farm.nextAt = min(Farm.nextAt, lookAt or math.huge)
end

local function atMerchant(open)
    F.Merchant.forget()
    if open then
        merchant = C.npcID()
        look()
        lookSoon(Farm.LOOKS)
    end
    Farm.onMerchant(open)
    F.FarmTrip.onMerchant(merchant, open)
    merchant = open and merchant or nil
end

Farm.on = {
    LOOT_READY = Farm.onLoot,
    LOOT_OPENED = Farm.onLoot,
    BAG_UPDATE = Farm.bagUpdate,
    BAG_UPDATE_DELAYED = Farm.onBags,
    PLAYER_MONEY = Farm.onMoney,
    PLAYER_ENTERING_WORLD = Farm.onLogin,
    ZONE_CHANGED_NEW_AREA = Farm.onZone,
    QUEST_TURNED_IN = Farm.onQuest,
    QUEST_LOOT_RECEIVED = Farm.onQuest,
    PLAYER_EQUIPMENT_CHANGED = Farm.onWorn,
    TRADE_SKILL_ITEM_CRAFTED_RESULT = function(result)
        Farm.onMade(type(result) == "table" and result.itemID)
    end,
    UNIT_SPELLCAST_SENT = function(unit, target)
        if unit == "player" then
            Farm.onReach(target)
        end
    end,
    UNIT_SPELLCAST_SUCCEEDED = function(unit, _, spell)
        if unit == "player" then
            Farm.onCast(spell)
        end
    end,
    PLAYER_INTERACTION_MANAGER_FRAME_SHOW = function(kind)
        Farm.interaction(kind, true)
    end,
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = function(kind)
        Farm.interaction(kind, false)
    end,
    SHARD_TRANSFER = function()
        F.FarmTrip.onLayer("there")
    end,
    SHARD_TRANSFER_IMMINENT = function()
        F.FarmTrip.onLayer("soon")
    end,
    SHARD_TRANSFER_CANCELLED = function()
        F.FarmTrip.onLayer("wanted")
    end,
    TRADE_SHOW = function()
        Farm.window("trade", true)
    end,
    TRADE_CLOSED = function()
        Farm.window("trade", false)
    end,
    BANKFRAME_OPENED = function()
        Farm.window("bank", true)
    end,
    BANKFRAME_CLOSED = function()
        Farm.window("bank", false)
    end,
    MERCHANT_SHOW = function()
        Farm.window("merchant", true)
        atMerchant(true)
    end,
    MERCHANT_UPDATE = function()
        F.Merchant.forget()
        if merchant then
            lookSoon(Farm.LOOKS)
        end
    end,
    MERCHANT_CLOSED = function()
        Farm.window("merchant", false)
        atMerchant(false)
    end,
    MAIL_SHOW = function()
        Farm.window("mail", true)
        F.FarmTrip.onMail(true)
    end,
    MAIL_CLOSED = function()
        Farm.window("mail", false)
        F.FarmTrip.onMail(false)
    end,
    AUCTION_HOUSE_SHOW = function()
        Farm.window("house", true)
        F.FarmTrip.used("house")
        F.FarmTrip.onHouse()
    end,
    AUCTION_HOUSE_CLOSED = function()
        Farm.window("house", false)
    end,
    PLAYER_CONTROL_LOST = function()
        F.FarmTrip.onControl(true)
    end,
    PLAYER_CONTROL_GAINED = function()
        F.FarmTrip.onControl(false)
    end,
    WHO_LIST_UPDATE = function()
        F.FarmShare.onWho()
    end,
}
