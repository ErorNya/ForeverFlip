-- What other installed addons know: places of ore and herbs from GatherMate2, GatherLite and Questie, and the
-- merchants Questie names that the bundled list does not have. It is read while they are loaded and never saved,
-- shared or sent to Sync, because the data is theirs. Without them nothing here runs.
local F = ForeverFlip
local R = F.FarmRoute
local Farm = F.Farm
local A = {}
F.FarmAddons = A

local floor = math.floor

A.OLD_NPC, A.OLD_ITEM = 20000, 25000 -- numbers below these are of the 2006 game

function A.on()
    return F.db ~= nil and F.db.settings.farmAddons ~= false
end

local function addon(name)
    local it = _G[name]
    return type(it) == "table" and it or nil
end

-- GatherMate2 numbers its nodes by itself.
local NODES = {
    ["Mining"] = {
        [201] = 2770,
        [202] = 2771,
        [203] = 2772,
        [204] = 2775,
        [205] = 2776,
        [206] = 3858,
        [207] = 3858,
        [208] = 7911,
        [209] = 2775,
        [210] = 2776,
        [211] = 7911,
        [212] = 10620,
        [213] = 10620,
        [214] = 10620,
        [215] = 10620,
        [217] = 11370,
        [4201] = 248815,
        [1245] = 237364,
        [1246] = 237364,
        [1247] = 237359,
        [1248] = 237359,
        [1249] = 237362,
        [1250] = 237362,
    },
    ["Herb Gathering"] = {
        [401] = 2447,
        [402] = 765,
        [403] = 2449,
        [404] = 785,
        [405] = 2450,
        [407] = 3820,
        [408] = 2453,
        [409] = 3355,
        [410] = 3369,
        [411] = 3356,
        [412] = 3357,
        [413] = 3818,
        [414] = 3821,
        [415] = 3358,
        [416] = 3819,
        [417] = 4625,
        [418] = 8831,
        [420] = 8836,
        [421] = 8838,
        [422] = 8839,
        [423] = 8845,
        [424] = 8846,
        [425] = 13464,
        [426] = 13463,
        [427] = 13465,
        [428] = 13466,
        [429] = 13467,
        [431] = 13468,
        [4401] = 248821,
        [4402] = 248823,
        [1481] = 236776,
        [1482] = 236774,
        [1483] = 236778,
        [1484] = 236770,
        [1485] = 236761,
    },
}

local RICH = { [212] = true, [215] = true } -- its rich veins of thorium

local function objects()
    return F.Static.places and F.Static.places.objects or {}
end

-- The veins that need more skill than the rest of their ore: { [object] = skill }.
local function rich()
    return F.Static.places and F.Static.places.rich or {}
end

-- Questie asks who reads it and for which version of its rules. Six is the first that answers this call, so a
-- newer one still does.
local questie
local function library()
    if questie == nil then
        local ok, db = pcall(_G.GetLibQuestieDB, 6, "ForeverFlip")
        questie = ok and type(db) == "table" and db.Object and db.Npc and db.Item and db or false
    end
    return questie or nil
end

-- pins: the addon draws its places on the game's maps itself. Places are given as shares of the map, and whether the
-- vein is a rich one: zone(map, add)
-- for an addon that keeps them by map, object(object, item, add) for one that keeps them by vein or plant.
local READERS = {
    {
        name = "GatherMate2",
        pins = true,
        here = function()
            return addon("GatherMate2") ~= nil
        end,
        zone = function(map, add)
            local mate = addon("GatherMate2")
            for kind, items in pairs(NODES) do
                for at, node in mate:GetNodesForZone(map, kind, true) do
                    if items[node] then
                        local x, y = mate:DecodeLoc(at)
                        add(map, x, y, items[node], RICH[node])
                    end
                end
            end
        end,
    },
    {
        name = "GatherLite",
        pins = true,
        here = function()
            return addon("GatherLite") ~= nil
        end,
        zone = function(map, add)
            for _, kind in ipairs({ "mining", "herbalism" }) do
                for _, node in pairs(addon("GatherLite"):GetNodesForMap(kind, map)) do
                    add(map, node.posX, node.posY, objects()[node.object], rich()[node.object])
                end
            end
        end,
    },
    {
        name = "Questie",
        here = function()
            return library() ~= nil
        end,
        object = function(object, item, add)
            local areas = F.Static.places.areas or {}
            for area, spots in pairs(library().Object.spawns(object) or {}) do
                for _, spot in ipairs(areas[area] and spots or {}) do
                    add(areas[area], spot[1] / 100, spot[2] / 100, item, rich()[object])
                end
            end
        end,
    },
}
A.READERS = READERS
local QUESTIE = READERS[3]

-- An addon that changed its insides is left alone for the rest of the session; the others go on.
local function read(reader, what, ...)
    local ok, err = pcall(reader[what], ...)
    if not ok then
        reader.broken = tostring(err)
    end
end

-- The addons that are there and can be read.
function A.found()
    local out = {}
    for _, reader in ipairs(READERS) do
        if not reader.broken and reader.here() then
            out[#out + 1] = reader
        end
    end
    return out
end

-- Places
-- Every place the bundled list does not have within 30 yards, in seven characters: the spot, the material, the addon.
A.hard = {} -- what the rich veins of an ore need
local theirs, counts, hards, materials = {}, {}, {}, {} -- materials = { { id, need }, ... }
local state, job, early = "new", nil, false

-- The other addons load after this one, so nobody is asked before they are all there.
local function ready()
    if state == "new" and A.on() then
        early = early or not A.settled
        if A.settled then
            state = A.found()[1] and "asked" or "done"
        end
    end
    return state == "done"
end

local function settle()
    A.settled = true
    if early then
        ready()
        F.FarmStock.version = F.FarmStock.version + 1
        F.Engine.changed()
    end
end

-- Every zone of this client the bundled data names.
local function zones()
    local out, seen = {}, {}
    local static = F.Static.places or {}
    for map in pairs(static.zones or {}) do
        out[#out + 1], seen[map] = map, true
    end
    for map in pairs(static.regions or {}) do
        if not seen[map] then
            out[#out + 1], seen[map] = map, true
        end
    end
    for _, map in pairs(static.areas or {}) do
        if not seen[map] then
            out[#out + 1], seen[map] = map, true
        end
    end
    table.sort(out)
    return out
end

local function collect(rest)
    local found, maps = A.found(), zones()
    local lists, ids = {}, {} -- lists[map] = { x, y, item, addon, ... }
    materials = {}
    local digit, hard = {}, {}
    for _, list in ipairs({ "oreItems", "herbItems" }) do
        for _, id in ipairs(F.Static.places and F.Static.places[list] or {}) do
            materials[#materials + 1], digit[id] = { id = id }, #materials
        end
    end
    for object, need in pairs(rich()) do
        local id = objects()[object]
        if not hard[id] then
            materials[#materials + 1], hard[id], A.hard[id] = { id = id, need = need }, #materials, need
        end
    end
    local number
    local function add(map, x, y, id, more)
        local at = more and hard[id] or digit[id]
        if at and x and y and x > 0 and y > 0 and x < 1 and y < 1 then
            local list = lists[map] or {}
            lists[map] = list
            local n = #list
            list[n + 1], list[n + 2], list[n + 3], list[n + 4] = x, y, at, number
        end
    end
    for n, reader in ipairs(READERS) do
        number = n
        local there = false
        for _, one in ipairs(found) do
            there = there or one == reader
        end
        if there and reader.object then
            for object in pairs(objects()) do
                ids[#ids + 1] = object
            end
            table.sort(ids)
            for _, object in ipairs(ids) do
                if not reader.broken then
                    read(reader, "object", object, objects()[object], add)
                    rest()
                end
            end
        elseif there then
            for _, map in ipairs(maps) do
                if not reader.broken then
                    read(reader, "zone", map, add)
                    rest()
                end
            end
        end
    end
    -- Small and rich veins can stand beside each other and require different skills.
    local function kind(item)
        return item.need and -item.id or item.id
    end
    local texts, sums, more = {}, {}, {}
    for _, map in ipairs(maps) do
        local list = lists[map]
        local wide, high = F.FarmTrip.size(map)
        if list and wide then
            local near, out, sum, most = R.near(R.DOT), {}, {}, {}
            for _, p in ipairs(F.FarmTrip.listed(map)) do
                for _, item in ipairs(p.items) do
                    near.put(p.x, p.y, kind(item))
                end
            end
            rest()
            for at = 1, #list, 4 do
                local x, y, of = list[at] * wide, list[at + 1] * high, materials[list[at + 2] + 1]
                if not near.has(x, y, kind(of)) then
                    near.put(x, y, kind(of))
                    out[#out + 1] = R.spot(list[at], list[at + 1]) .. R.pack2(list[at + 2]) .. R.pack1(list[at + 3])
                    sum[of.id] = (sum[of.id] or 0) + 1
                    most[of.id] = of.need and (most[of.id] or 0) + 1 or most[of.id]
                end
                if at % 200 == 1 then
                    rest()
                end
            end
            if out[1] then
                texts[map], sums[map], more[map] = table.concat(out), sum, most
            end
            lists[map] = nil
        end
        rest()
    end
    return texts, sums, more
end

local opened = {}

-- { x, y (yards), group, items, from (the addon), pins } of a zone. Empty until they are read, which takes a part of
-- a few frames after the first question.
local NONE = {} -- the same one each time, because the places of a zone are kept while this does not change
function A.places(map)
    local text = ready() and theirs[map]
    if not text then
        return NONE
    elseif opened[map] then
        return opened[map]
    end
    local wide, high = F.FarmTrip.size(map)
    local out = {}
    for at = 1, wide and #text or 0, 7 do
        local x, y = R.unspot(text, at)
        local of, reader = materials[R.read2(text, at + 4) + 1], READERS[R.read1(text, at + 6)]
        out[#out + 1] = {
            x = x * wide,
            y = y * high,
            group = Farm.group(of.id),
            items = { { id = of.id, share = 10, need = of.need } },
            from = reader.name,
            pins = reader.pins,
        }
    end
    -- Two zones at a time, as with the bundled ones.
    local n = 0
    for _ in pairs(opened) do
        n = n + 1
    end
    if n >= 2 then
        opened = {}
    end
    opened[map] = out
    return out
end

-- How many places they add to a zone, by material.
function A.tally(map)
    return ready() and counts[map] or {}
end

-- How many of these are rich veins.
function A.rich(map)
    return hards[map] or {}
end

-- Every zone they add a place to.
function A.maps()
    return ready() and counts or {}
end

local since
function A.onLogin()
    since = since or F.Engine.uptime()
end

function A.working()
    -- GatherLite reads its own list in parts after login.
    if not A.settled and since and F.Engine.uptime() >= since + 10 then
        settle()
    end
    return state == "asked"
end

-- Done a few milliseconds in each frame, called by Core.
function A.work(deadline)
    job = job or { run = coroutine.create(collect) }
    job.deadline = deadline
    local ok, texts, sums, more = coroutine.resume(job.run, function()
        if debugprofilestop and debugprofilestop() >= (job.deadline or math.huge) then
            coroutine.yield()
        end
    end)
    if ok and coroutine.status(job.run) ~= "dead" then
        return
    end
    job, state, opened = nil, "done", {}
    theirs, counts, hards = ok and texts or {}, ok and sums or {}, ok and more or {}
    if not ok then
        F.Engine.report("FarmAddons.work: " .. tostring(texts))
    end
    if next(theirs) then
        F.FarmTrip.version = F.FarmTrip.version + 1
        F.Engine.changed()
    end
end

-- Merchants
-- Questie's own word on a merchant of the 2006 game was weighed against two other lists before the release, so only
-- merchants and goods that are new in this version are taken from it.
local VENDOR = 4
local sellers, people = {}, {}

local function person(db, npc)
    local p = people[npc]
    if p == nil then
        p = false
        local side = db.Npc.friendlyToFaction(npc)
        local flags = tonumber(db.Npc.npcFlags(npc)) or 0
        if side and floor(flags / VENDOR) % 2 == 1 then
            local areas = F.Static.places and F.Static.places.areas or {}
            local map, spot
            for area, spots in pairs(db.Npc.spawns(npc) or {}) do
                local on = areas[area]
                if on and spots[1] and (not map or on < map) and spots[1][1] > 0 then
                    map, spot = on, spots[1]
                end
            end
            p = map
                    and {
                        npc = npc,
                        side = side == "AH" and "-" or side,
                        map = map,
                        x = spot[1] / 100,
                        y = spot[2] / 100,
                        name = db.Npc.name(npc) or tostring(npc),
                        from = "Questie",
                    }
                or false
        end
        people[npc] = p
    end
    return p or nil
end

local function guarded(ask, ...)
    local db = A.settled and A.on() and not QUESTIE.broken and library()
    if not db then
        return nil
    end
    local ok, out = pcall(ask, db, ...)
    if not ok then
        QUESTIE.broken = tostring(out)
        return nil
    end
    return out
end

-- The merchants it names for an item beside those of the bundled list.
function A.sellers(item)
    if not A.settled then
        early = true
        return {}
    elseif sellers[item] == nil then
        sellers[item] = guarded(function(db)
            local out = {}
            for _, npc in ipairs(db.Item.vendors(item) or {}) do
                if npc >= A.OLD_NPC or item >= A.OLD_ITEM then
                    out[#out + 1] = person(db, npc)
                end
            end
            return out
        end) or {}
    end
    return sellers[item]
end

function A.person(npc)
    return guarded(person, npc)
end

-- After the switch, another profile, or in a test.
function A.reset()
    theirs, counts, hards, opened, sellers, people = {}, {}, {}, {}, {}, {}
    state, job, questie = "new", nil, nil
    for _, reader in ipairs(READERS) do
        reader.broken = nil
    end
    F.FarmTrip.version = F.FarmTrip.version + 1
    F.FarmStock.version = F.FarmStock.version + 1
end
