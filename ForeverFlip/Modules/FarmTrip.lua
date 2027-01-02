-- The way of a farm: the places of a zone, the loop through them, the next stop, and how long it takes to get
-- somewhere. The loops of the bundled places are worked out before the release (tools/make_places.py); one made
-- of the player's own finds is worked out here, a little in each frame.
local F = ForeverFlip
local U = F.Util
local C = F.Compat
local R = F.FarmRoute
local Farm = F.Farm
local T = {}
F.FarmTrip = T

local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
local sqrt, abs, pi = math.sqrt, math.abs, math.pi

local function apart(a, b)
    local x, y = a.x - b.x, a.y - b.y
    return sqrt(x * x + y * y)
end

T.FADE = 30 -- a stop passed empty this often without one find leaves the loop
T.SKIPS = 2 -- a stop skipped this often in a run leaves it too

-- The size of a zone in yards, from the bundled list or the game.
function T.size(map)
    local zone = Farm.zone(map)
    if zone then
        return zone.wide, zone.high
    end
    return C.mapSize(map)
end

-- Own places
-- Four characters of the spot, then "item,found,empty;". Item 0 counts how often a stop of the loop was empty.
local own, changed = {}, {}
T.version = 0

function T.own(map)
    local list = own[map]
    if list then
        return list
    end
    list = {}
    local wide, high = T.size(map)
    local text = Farm.saved().places[map]
    if wide and type(text) == "string" then
        local at = 1
        while at <= #text do
            local x, y = R.unspot(text, at)
            local id, found, empty, stop = text:match("^(%d+),(%d+),(%d+);()", at + 4)
            if not x or not id then
                break
            end
            list[#list + 1] = {
                x = x * wide,
                y = y * high,
                id = Farm.plain(tonumber(id)),
                found = tonumber(found),
                empty = tonumber(empty),
            }
            at = stop
        end
    end
    own[map] = list
    return list
end

-- New finds have not reached SavedVariables until the next save.
function T.addMaps(maps)
    for map in pairs(changed) do
        maps[map] = true
    end
    for map, list in pairs(F.FarmShare.data and F.FarmShare.data.places or {}) do
        for _, entry in ipairs(list) do
            if entry.n >= 2 and T.size(map) then
                maps[map] = true
                break
            end
        end
    end
end

local function touch(map)
    changed[map] = true
    T.version = T.version + 1
end

function T.save()
    local places = Farm.saved().places
    for map in pairs(changed) do
        local wide, high = T.size(map)
        local out = {}
        for i, p in ipairs(wide and own[map] or {}) do
            out[i] = R.spot(p.x / wide, p.y / high) .. string.format("%d,%d,%d;", p.id, p.found, p.empty)
        end
        places[map] = #out > 0 and table.concat(out) or nil
    end
    changed = {}
end

-- After another profile's data was opened, or in a test.
function T.reset()
    own, changed = {}, {}
    T.version = T.version + 1
end

-- Elapsed times between the player's own finds in one session, never saved or shared.
-- An interval includes time spent away and does not predict the next spawn.
local function repeatFind(p)
    local now = F.Engine.clock()
    local gap = p.last and now - p.last
    p.last = now
    if gap and gap >= 60 and gap <= 3600 then
        p.gaps = p.gaps or {}
        table.insert(p.gaps, gap)
        if #p.gaps > 7 then
            table.remove(p.gaps, 1)
        end
    end
end

local function count(map, x, y, id, field, near)
    local list, spot = T.own(map), { x = x, y = y }
    local best, d = nil, near
    for _, p in ipairs(list) do
        if p.id == id then
            local n = apart(p, spot)
            if n <= d then
                best, d = p, n
            end
        end
    end
    if not best then
        best = { x = x, y = y, id = id, found = 0, empty = 0 }
        list[#list + 1] = best
    end
    best[field] = best[field] + 1
    if field == "found" then
        repeatFind(best)
    end
    touch(map)
    return best
end

-- Which ore and herbs the player, or two others, have found in a zone.
function T.foundIn(map)
    local out = {}
    for _, p in ipairs(T.own(map)) do
        if p.id > 0 and p.found > 0 then
            out[p.id] = true
        end
    end
    for _, p in ipairs(F.FarmShare and F.FarmShare.places(map) or {}) do
        if p.n > 1 then
            out[p.id] = true
        end
    end
    return out
end

-- The places of a zone
-- { x, y, items, group, own (times found), instead (true when the find stands for a listed place), n (reports of
-- others), from (the addon that knows it) }. Each bundled item says whether players saw it nearby. A rich vein
-- also gives the higher skill it needs.
local parsed = setmetatable({}, { __mode = "k" })
local function kindsOf(list)
    local out = parsed[list]
    if not out then
        out = {} -- by the digit of a place, which counts from nought
        for i, text in ipairs(list) do
            local items = {}
            for id, tenths, need, mark in text:gmatch("(%d+):(%d+):?(%d*)([+?]?)") do
                items[#items + 1] = {
                    id = tonumber(id),
                    share = tonumber(tenths),
                    need = tonumber(need),
                    seen = mark == "+",
                    nearby = mark == "?" or nil,
                }
            end
            out[i - 1] = items
        end
        parsed[list] = out
    end
    return out
end

-- The ores of a zone some veins of which need more skill than the rest: { [id] = skill }.
local rich = {}
local function hard(map)
    local out = rich[map]
    if not out then
        out = {}
        local zone = Farm.zone(map)
        for _, items in pairs(zone and zone.oreKinds and kindsOf(zone.oreKinds) or {}) do
            for _, item in ipairs(items) do
                out[item.id] = item.need or out[item.id]
            end
        end
        rich[map] = out
    end
    return out
end

local bundled = {}
local function listed(map)
    local kept = bundled[map]
    if kept then
        return kept
    end
    kept = {}
    local zone = Farm.zone(map)
    for _, group in ipairs({ "ore", "herb" }) do
        local kinds = zone and zone[group] and kindsOf(zone[group .. "Kinds"])
        local p = kinds and R.places(zone[group], zone.wide, zone.high)
        for i = 1, p and p.n or 0 do
            local items = kinds[p.k[i]] or kinds[0]
            kept[#kept + 1] = { x = p.x[i], y = p.y[i], group = group, items = items }
        end
    end
    -- Two zones at a time: the one of the run and the one on a page.
    local n = 0
    for _ in pairs(bundled) do
        n = n + 1
    end
    if n >= 2 then
        bundled = {}
    end
    bundled[map] = kept
    return kept
end
T.listed = listed

-- The listed places the player has been at: the list has them to a tenth of a percent of the map, as whoever found
-- them stood, and his own find says better where the vein is. One find stands for the nearest listed place.
T.MOVED = 30 -- yards
local function has(items, id)
    for _, item in ipairs(items) do
        if item.id == id then
            return true
        end
    end
    return false
end

-- make_places.py writes the south edge first. Search just the strip that can reach the find, so counting
-- a continent does not unpack every zone the player has visited. The index is the one in listed(map).
local function match(zone, p, taken)
    local group = Farm.group(p.id)
    local text = zone and group and zone[group]
    if not text or (group ~= "ore" and group ~= "herb") then
        return nil
    end
    local low, high = 0, #text / 5
    while low < high do
        local mid = floor((low + high) / 2)
        if R.read2(text, mid * 5 + 3) / R.FULL * zone.high > p.y + T.MOVED then
            low = mid + 1
        else
            high = mid
        end
    end
    local offset = group == "ore" and 0 or #(zone.ore or "") / 5
    local kinds = kindsOf(zone[group .. "Kinds"])
    local best, far = nil, T.MOVED * T.MOVED
    for i = low + 1, #text / 5 do
        local at = i * 5
        local dy = R.read2(text, at - 2) / R.FULL * zone.high - p.y
        if dy < -T.MOVED then
            break
        end
        local dx = R.read2(text, at - 4) / R.FULL * zone.wide - p.x
        local d = dx * dx + dy * dy
        if d <= far and not (taken and taken[offset + i]) and has(kinds[R.read1(text, at)], p.id) then
            best, far = offset + i, d
        end
    end
    return best
end

-- Keep replacements separate from additions. Only the latter increase the number of places on the map or loop.
local recent = {}
local function changes(map)
    if recent.map == map and recent.version == T.version then
        return recent
    end
    local zone = Farm.zone(map)
    local moved, extra, near = {}, {}, R.near(R.DOT)
    for _, p in ipairs(T.own(map)) do
        if p.id > 0 and p.found > 0 then
            local at = match(zone, p, moved)
            if at then
                moved[at] = p
            else
                extra[#extra + 1] = p
            end
            near.put(p.x, p.y, p.id)
        end
    end
    for _, p in ipairs(F.FarmShare and F.FarmShare.places(map) or {}) do
        -- Sync can send back a find of ours, or a place added to the list since the report.
        if p.n >= 1 and not near.has(p.x, p.y, p.id) and not match(zone, p) then
            extra[#extra + 1] = p
            if p.n > 1 then
                near.put(p.x, p.y, p.id)
            end
        end
    end
    recent = { map = map, version = T.version, moved = moved, extra = extra, near = near }
    return recent
end

-- Every place known of a zone, from all who know some. Kept until one of them learns a place, because a map asks at
-- each redraw and the player's finds have to be told from the reports of others.
local whole = {}
function T.all(map)
    local theirs = F.FarmAddons.places(map)
    local version = T.version
    if whole.map == map and whole.version == version and whole.theirs == theirs then
        return whole.places
    end
    local out, delta = {}, changes(map)
    for i, p in ipairs(listed(map)) do
        local mine = delta.moved[i]
        -- A find moves the dot. It does not lower the skill of a rich vein or rule out silver here.
        if mine then
            out[i] = { x = mine.x, y = mine.y, group = p.group, items = p.items, own = mine.found, instead = true }
        else
            out[i] = p
        end
    end
    for _, p in ipairs(delta.extra) do
        out[#out + 1] = {
            x = p.x,
            y = p.y,
            group = Farm.group(p.id),
            items = { { id = p.id, share = 10 } },
            own = p.found,
            n = p.n,
        }
    end
    for _, p in ipairs(theirs) do
        -- Another addon writes down what the player gathers as well.
        if not delta.near.has(p.x, p.y, p.items[1].id) then
            out[#out + 1] = p
        end
    end
    whole = { map = map, version = version, theirs = theirs, places = out }
    return out
end

-- want(id, need) says which materials count. `hidden` is how many places were left out by it.
function T.places(map, want)
    local out, all = {}, T.all(map)
    for _, p in ipairs(all) do
        for _, item in ipairs(p.items) do
            if want(item.id, item.need) then
                out[#out + 1] = p
                break
            end
        end
    end
    return out, #all - #out
end

-- A plant by a vein counts at the stop, but not as a find of ore in its tooltip.
function T.finds(map, x, y, near, items)
    local n, spot, which, gaps = 0, { x = x, y = y }, items and {}, {}
    for _, p in ipairs(T.own(map)) do
        if p.found > 0 and apart(p, spot) <= near and (not items or has(items, p.id)) then
            n = n + p.found
            for _, gap in ipairs(p.gaps or {}) do
                gaps[#gaps + 1] = gap
            end
            if which then
                which[p.id] = true
            end
        end
    end
    if #gaps >= 3 then
        table.sort(gaps)
        return n, which, (gaps[ceil(#gaps / 2)] + gaps[floor(#gaps / 2) + 1]) / 2
    end
    return n, which
end

-- The loop
local ways, job = {}, nil

local function leftOut(map)
    local text, out = Farm.saved().left[map], {}
    local wide, high = T.size(map)
    for at = 1, wide and type(text) == "string" and #text or 0, 4 do
        local x, y = R.unspot(text, at)
        if x then
            out[#out + 1] = { x = x * wide, y = y * high }
        end
    end
    return out
end

-- A stop is off the loop when the player left it out, or when it was empty thirty times without a find.
local function trim(map, way)
    local out, gone = {}, leftOut(map)
    local empty = {}
    for _, p in ipairs(T.own(map)) do
        if p.id == 0 and p.empty >= T.FADE then
            empty[#empty + 1] = p
        end
    end
    for _, s in ipairs(way) do
        local keep = true
        for _, p in ipairs(gone) do
            keep = keep and apart(p, s) > R.JOIN / 2
        end
        for _, p in ipairs(empty) do
            keep = keep and (apart(p, s) > R.JOIN / 2 or T.finds(map, s.x, s.y, R.JOIN) > 0)
        end
        if keep then
            out[#out + 1] = s
        end
    end
    return #out >= R.LEAST and out or way
end

local function found(map, what)
    local out = {}
    for _, p in ipairs(changes(map).extra) do
        if p.n ~= 1 and Farm.takes(what, p.id) then
            out[#out + 1] = p
        end
    end
    return out
end

-- Whether the bundled loop passes veins the player has no skill for yet, though he gathers the material elsewhere.
local function tooHard(map, what)
    for id, need in pairs(hard(map)) do
        if Farm.takes(what, id) and not F.FarmPlan.can(id, need) then
            return true
        end
    end
    for id in pairs(F.FarmAddons.rich(map)) do
        if Farm.takes(what, id) and not F.FarmPlan.can(id, F.FarmAddons.hard[id]) then
            return true
        end
    end
    return false
end

-- A bundled loop does not know the additional stops. Rebuild only the affected loops, in slices.
local function morePlaces(map, what)
    if not F.AH.isRetail() then
        for id in pairs(F.FarmAddons.tally(map)) do
            if Farm.takes(what, id) then
                return true
            end
        end
    end
    return false
end

local function wayKey(map, what)
    local key = map .. " " .. tostring(what)
    local easy, skip = tooHard(map, what), false
    -- A mixed loop on the map can include several ranks, even when the planner only offers single materials.
    if
        (what == "herb" or what == "ore" or what == "both")
        and not F.AH.isRetail()
        and F.db.settings.farmCan ~= false
    then
        local blocked = {}
        local ids = Farm.grows(map)
        for id in pairs(F.FarmAddons.tally(map)) do
            ids[id] = true
        end
        for id in pairs(ids) do
            if Farm.takes(what, id) and not F.FarmPlan.can(id) then
                blocked[#blocked + 1] = id
            end
        end
        if blocked[1] then
            table.sort(blocked)
            key, skip = key .. " skip " .. table.concat(blocked, ","), true
        end
    end
    return key .. (easy and " easy" or ""), easy or skip
end

function T.routeMaterials(map, what, can)
    local result, stops, near = {}, 0, R.near(R.JOIN)
    local allowed = {}
    for _, p in ipairs(T.all(map)) do
        if p.n ~= 1 then
            for _, item in ipairs(p.items) do
                local id = item.id
                if allowed[id] == nil then
                    allowed[id] = Farm.takes(what, id) and not Farm.RARE[id] and (not can or can(id)) or false
                end
                if allowed[id] then
                    result[id] = true
                    if stops < R.LEAST and not near.has(p.x, p.y, 1) then
                        near.put(p.x, p.y, 1)
                        stops = stops + 1
                    end
                end
            end
        end
    end
    return stops >= R.LEAST and result or {}
end

local function finished(key, way)
    ways[key] = { version = T.version, way = way }
    return way
end

-- The whole loop of a zone for a material, "ore", "herb" or "both"; nil while there is none. `wait` is true
-- while one is being worked out from the player's own finds.
function T.way(map, what)
    if Farm.personal(what) then
        return nil, false
    end
    local key, filter = wayKey(map, what)
    local kept = ways[key]
    if kept and kept.version == T.version then
        return kept.way, job ~= nil and job.key == key
    end
    local zone = Farm.zone(map)
    local text = zone and zone.loops and zone.loops[what]
    if job and job.key == key and job.version == T.version then
        return nil, true
    end
    if text and not filter and not morePlaces(map, what) then
        local way = R.unpackLoop(text, zone.wide, zone.high)
        R.addAll(way, found(map, what))
        return finished(key, trim(map, way)), false
    end
    -- A rare ore or a material with a few places has no loop of its own, but the list names where it can be, and so
    -- may other addons.
    local places = {}
    for _, p in ipairs(T.all(map)) do
        if p.n ~= 1 then
            for _, item in ipairs(p.items) do
                if Farm.takes(what, item.id) and (not filter or F.FarmPlan.can(item.id, item.need)) then
                    places[#places + 1] = p
                    break
                end
            end
        end
    end
    local list = { n = #places, x = {}, y = {}, k = {} }
    for i, p in ipairs(places) do
        list.x[i], list.y[i], list.k[i] = p.x, p.y, 1
    end
    local stops = R.stops(list, function()
        return true
    end)
    if #stops < R.LEAST then
        finished(key, nil)
        ways[key].known = #stops
        return nil, false
    end
    -- Up to this many stops take under a millisecond.
    if #stops <= 25 then
        local way = R.loop(stops)
        R.rank(way)
        return finished(key, trim(map, way)), false
    end
    job = { key = key, map = map, what = what, version = T.version }
    job.run = coroutine.create(function()
        local function rest()
            if debugprofilestop and debugprofilestop() >= (job and job.deadline or math.huge) then
                coroutine.yield()
            end
        end
        local way = R.loop(stops, rest)
        R.rank(way, rest)
        return way
    end)
    F.Engine.changed()
    return nil, true
end

-- How many stops are known while they are too few for a loop; nil when there is one or it is being made.
function T.known(map, what)
    if Farm.personal(what) then
        return nil
    end
    local way, wait = T.way(map, what)
    return not way and not wait and ways[wayKey(map, what)].known or nil
end

function T.working()
    return job ~= nil
end

-- A few milliseconds of the loop being worked out; Core calls it in each frame while there is one.
function T.work(deadline)
    local now = job
    if not now then
        return
    end
    now.deadline = deadline
    local ok, way = coroutine.resume(now.run)
    if not ok then
        job = nil
        finished(now.key, nil)
        F.Engine.report("FarmTrip.work: " .. tostring(way))
    elseif coroutine.status(now.run) == "dead" then
        job = nil
        if now.version == T.version then
            finished(now.key, trim(now.map, way))
        end
        F.Engine.emit("farmWay")
        F.Engine.changed()
    end
end

-- The speed the player gets around with, in yards a second: their own over the last rides, else a careful one.
function T.speed()
    local speeds = F.db.farm and F.db.farm.speed
    local mine = speeds and speeds[F.Engine.owner()]
    if U.finite(mine) and mine > 3 then
        return mine
    end
    if F.AH.isRetail() then
        return 40
    end
    local level = C.level() or 1
    return level >= 60 and 14 or level >= 40 and 11.2 or 7
end

-- The part of the loop that fits into `secs` seconds, from the stop nearest to the player.
-- Returns the stops, the seconds of a lap and the places on it.
function T.fit(map, what, secs, x, y)
    local way, wait = T.way(map, what)
    if not way then
        return nil, 0, 0, wait
    end
    local speed = T.speed()
    local out, length, places = R.pick(way, (secs or math.huge) * speed)
    if x then
        out = R.from(out, x, y)
    end
    return out, length / speed, places, wait
end

-- Ore or herbs at a stop of the loop: a loop of one kind says it, a loop of both looks at the places beside it.
local mixed, beside = setmetatable({}, { __mode = "k" }), {}
function T.groupAt(map, what, stop)
    local one = stop.group or type(what) == "number" and Farm.group(what) or what
    if one ~= "both" then
        return one
    elseif not mixed[stop] then
        local places = T.all(map)
        if beside.places ~= places then
            beside = { places = places, nearest = R.nearest(places) }
        end
        local near = beside.nearest(stop.x, stop.y)
        mixed[stop] = near and near.group or "ore"
    end
    return mixed[stop]
end

-- The player's own route
-- The stops the player chose on the map, in that order: { map, x, y (yards), n, group }, a merchant with npc and name.
-- Saved as "map,count:" and then five characters a stop: the spot and "o" for ore or "h" for herbs, or the number of a
-- merchant and "m". A merchant is looked up each time, because the player may have met him somewhere else since.
T.MOST = 500 -- the loop of the largest zone has 414
local KINDS = { h = "herb", o = "ore" }

local function mySide()
    return UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "H" or "A"
end

-- A merchant as a stop; nil when nobody knows where he is or he belongs to the other side.
local function shopStop(npc)
    local who = F.FarmStock.person(npc)
    local wide, high = T.size(who and who.map)
    if wide and who.x and (who.side == "-" or who.side == mySide()) then
        return { map = who.map, x = who.x * wide, y = who.y * high, n = 1, group = "shop", npc = npc, name = who.name }
    end
end

function T.packRoute(stops)
    local out, i = {}, 1
    while stops[i] do
        local map, part = stops[i].map, {}
        local wide, high = T.size(map)
        while stops[i] and stops[i].map == map do
            local s = stops[i]
            part[#part + 1] = s.npc and R.pack4(s.npc) .. "m"
                or R.spot(s.x / wide, s.y / high) .. (s.group == "herb" and "h" or "o")
            i = i + 1
        end
        out[#out + 1] = map .. "," .. #part .. ":" .. table.concat(part)
    end
    return out[1] and table.concat(out) or nil
end

function T.readRoute(text)
    local out, at = {}, 1
    while type(text) == "string" and at <= #text do
        local map, n, from = text:match("^(%d+),(%d+):()", at)
        map, n = tonumber(map), tonumber(n)
        local wide, high = T.size(map)
        if not (n and wide) then
            break
        end
        for i = from, from + (n - 1) * 5, 5 do
            local x, y = R.unspot(text, i)
            local kind, stop = text:sub(i + 4, i + 4), nil
            if x and kind == "m" then
                stop = shopStop(R.read4(text, i))
            elseif x then
                stop = { map = map, x = x * wide, y = y * high, n = 1, group = KINDS[kind] or "ore" }
            end
            if #out < T.MOST then
                out[#out + 1] = stop
            end
        end
        at = from + n * 5
    end
    return out
end

-- The zones a route passes, each once, in its order.
local zonesOf = {}
function T.routeMaps(text)
    local list = zonesOf[text]
    if not list then
        local seen = {}
        list = {}
        for _, s in ipairs(T.readRoute(text)) do
            if not seen[s.map] then
                seen[s.map] = true
                list[#list + 1] = s.map
            end
        end
        zonesOf[text] = list
    end
    return list
end

-- What a route gathers: "ore", "herb" or "both", or "shop" when it only leads to merchants.
function T.routeWhat(stops)
    local first
    for _, s in ipairs(stops) do
        if not s.npc then
            first = first or s.group
            if s.group ~= first then
                return "both"
            end
        end
    end
    return first or stops[1] and "shop" or "both"
end

-- A route through a whole zone, from the stop nearest to the player: the loop of `what` (nil for none) with the merchants
-- `npcs` put in where they make it longest by the least. `wait` as in T.way.
function T.through(map, what, npcs)
    local way, wait
    if what then
        way, wait = T.way(map, what)
    end
    local wide, high = T.size(map)
    if wait or not wide then
        return nil, wait
    end
    local out, shops = {}, {}
    for _, npc in ipairs(npcs) do
        shops[#shops + 1] = shopStop(npc)
    end
    for i, s in ipairs(way and R.most(way, max(0, T.MOST - #shops)) or {}) do
        out[i] = { map = map, x = s.x, y = s.y, n = 1, group = T.groupAt(map, what, s) }
    end
    if out[1] then
        for _, s in ipairs(shops) do
            local _, at = R.where(out, s)
            table.insert(out, at + 1, s)
        end
    else
        out = R.loop(shops)
    end
    local me, x, y = T.me(), nil, nil
    if me then
        x, y = T.onto(me.map, me.x, me.y, map)
    end
    return x and R.from(out, x * wide, y * high) or out, false
end

local mine = {}
function T.route()
    local text = Farm.saved().route
    if not mine.stops or mine.text ~= text then
        mine = { text = text, stops = T.readRoute(text) }
    end
    return mine.stops
end

local before = {} -- what the route was before each change, for Undo
function T.keepRoute(stops)
    before[#before + 1] = Farm.saved().route or ""
    Farm.saved().route = T.packRoute(stops)
    mine = {}
    F.Engine.changed(true)
end

function T.canUndo()
    return before[1] ~= nil
end

function T.undo()
    local text = table.remove(before)
    if text then
        Farm.saved().route = text ~= "" and text or nil
        mine = {}
        F.Engine.changed(true)
    end
end

-- A click on a place: it joins the route at the end, or leaves it when it is on it. False when the route is full.
function T.toggle(map, x, y, group, near)
    local stops, spot = T.route(), { x = x, y = y }
    local best, d = nil, near
    for i, s in ipairs(stops) do
        local far = s.map == map and apart(s, spot)
        if far and far <= d then
            best, d = i, far
        end
    end
    if best then
        table.remove(stops, best)
    elseif #stops >= T.MOST then
        return false
    else
        stops[#stops + 1] = { map = map, x = x, y = y, n = 1, group = group }
    end
    T.keepRoute(stops)
    return true
end

-- Count the bundled places without unpacking them. A report from one player is shown but stays off the loop.
function T.tally(map, want)
    local n, zone, delta = 0, Farm.zone(map), changes(map)
    for _, p in ipairs(delta.extra) do
        if p.n ~= 1 and want(p.id) then
            n = n + 1
        end
    end
    for _, group in ipairs({ "ore", "herb" }) do
        local text, takes = zone and zone[group], {}
        for k, items in pairs(text and kindsOf(zone[group .. "Kinds"]) or {}) do
            for _, item in ipairs(items) do
                takes[k] = takes[k] or want(item.id, item.need)
            end
        end
        for at = 5, #(text or ""), 5 do
            n = n + (takes[R.read1(text, at)] and 1 or 0)
        end
    end
    if delta.extra[1] or next(delta.moved) then
        for _, p in ipairs(F.FarmAddons.places(map)) do
            local item = p.items[1]
            if want(item.id, item.need) and not delta.near.has(p.x, p.y, item.id) then
                n = n + 1
            end
        end
        return n
    end
    for id, more in pairs(F.FarmAddons.tally(map)) do
        local few = F.FarmAddons.rich(map)[id] or 0
        n = n + (want(id) and more - few or 0) + (few > 0 and want(id, F.FarmAddons.hard[id]) and few or 0)
    end
    return n
end

-- The share of a material's places in a zone the player has the skill for, and the skill the others need.
function T.open(map, id)
    local need = hard(map)[id] or (F.FarmAddons.rich(map)[id] and F.FarmAddons.hard[id])
    if not need or F.FarmPlan.can(id, need) then
        return 1
    end
    local open = T.tally(map, function(i, more)
        return i == id and not more
    end)
    return open / T.tally(map, function(i)
        return i == id
    end), need
end

function T.leaveOut(map, stop)
    local run = Farm.run()
    run = run and not run.way and run or nil
    local wide, high = T.size(map)
    local way = T.way(map, run and run.map == map and run.what or T.shown and T.shown.what)
    if not wide or way and #way <= R.LEAST then
        return false
    end
    local left = Farm.saved().left
    left[map] = (left[map] or "") .. R.spot(stop.x / wide, stop.y / high)
    T.version = T.version + 1
    if run and run.map == map then
        T.lay(run, true)
    end
    F.Engine.changed()
    return true
end

function T.leftCount(map)
    return #leftOut(map)
end

function T.bringBack(map)
    Farm.saved().left[map] = nil
    T.version = T.version + 1
    local run = Farm.run()
    if run and not run.way and run.map == map then
        T.lay(run, true)
    end
    F.Engine.changed()
end

-- The run under way
-- T.trail = { stops, at (the next one), passed = { [index] = "1" or "0" }, empties = { [index] = true: counted as an
-- empty stop }, lap }.
local trail

local function skipTo(at)
    trail.at = max(1, min(#trail.stops, at or 1))
    for i = 1, trail.at - 1 do
        trail.passed[i] = "0"
    end
end

-- On a route of the player's own the zone of the run is the one of the next stop: what the card says of the
-- zone and what other players are told follow it over the border.
local function follow(run)
    local stop = trail.stops[trail.at]
    if stop and stop.map and stop.map ~= run.map then
        run.map = stop.map
        F.FarmShare.onRun()
    end
end

-- The number of the next stop from `at` on, without the merchants the run has been to: once in a run is enough.
local function unasked(run, at)
    local stops = trail.stops
    for _ = 1, run and run.asked and #stops or 0 do
        local stop = stops[at]
        if stop and not (stop.npc and run.asked[stop.npc]) then
            break
        end
        at = stop and at + 1 or 1
    end
    return at
end

-- Lays the loop of a run. After /reload the same one comes back, because it is made of the same start.
function T.lay(run, again)
    trail = { stops = {}, at = 1, passed = {}, empties = {}, lap = 1, version = T.version }
    T.trail = trail
    if not run.map then
        return
    end
    if run.what == "shop" then
        return
    elseif run.way then
        trail.stops = T.readRoute(run.way)
        run.next = unasked(run, run.next or 1)
        skipTo(run.next)
        follow(run)
        return
    end
    local wide, high = T.size(run.map)
    local x, y
    if run.from and wide then
        x, y = R.unspot(run.from)
    end
    if not x or again then
        x, y = C.spotOn(run.map)
        run.from = x and R.spot(x, y) or nil
        run.next = 1
    end
    local stops, _, _, wait = T.fit(run.map, run.what, run.limit, x and wide and x * wide, y and high and y * high)
    trail.stops, trail.wait = stops or {}, wait
    skipTo(run.next)
end

function T.start(run, target)
    run.buy = target.buy
    run.skips = {}
    T.lay(run, true)
    if run.what == "shop" and not run.buy then
        T.homeward(run)
    end
end

-- The merchants still to visit, the nearest one first; the one whose window is open stays.
function T.nearestFirst(run)
    local me, far = T.me(), {}
    for _, stop in ipairs(run.buy or {}) do
        far[stop] = stop.met and -1 or me and T.yards(me, stop.map, stop.x, stop.y) or math.huge
    end
    table.sort(run.buy or {}, function(a, b)
        if far[a] ~= far[b] then
            return far[a] < far[b]
        end
        return a.npc < b.npc
    end)
end

-- What was bought is worth something at the auction house: a run without a loop leads there and ends.
function T.homeward(run)
    local box = T.nearestBox("house")
    if not box then
        Farm.finish(run)
        return
    end
    run.house = { map = box.map, x = box.x, y = box.y, name = F.Locale.text("Auction house") }
    run.map = box.map
end

-- The run under way, when it is one of this character: another one's errands are not done by who plays now.
local function ownRun()
    local run = Farm.run()
    return run and Farm.mine(run) and run or nil
end

function T.onHouse()
    local run = ownRun()
    if run and run.what == "shop" and not (run.buy and run.buy[1]) then
        Farm.finish()
    end
end

local function advance(to)
    local run = Farm.run()
    trail.at = unasked(run, to)
    if trail.at > #trail.stops or trail.at < to then
        trail.passed, trail.empties = {}, {}
        trail.lap = trail.lap + 1
        trail.at = trail.at > #trail.stops and unasked(run, 1) or trail.at
    end
    trail.inside, trail.stood, trail.seenAt = nil, nil, nil
    if run then
        run.next = trail.at
        follow(run)
        T.aim() -- the card that hears of it points at the new stop at once
    end
    F.Engine.emit("farmStop")
end

-- A merchant on the player's route is done with, visited or skipped: the next stop follows, past what was gathered
-- on the way to him.
local function asked(run, npc)
    run.asked = run.asked or {}
    run.asked[npc] = true
    local stop = trail and trail.stops[trail.at]
    for i, s in ipairs(trail and trail.stops or {}) do
        if s.npc == npc then
            trail.passed[i] = "1"
        end
    end
    if stop and stop.npc == npc then
        local to = trail.at + 1
        while trail.passed[to] == "1" do
            to = to + 1
        end
        advance(to)
    end
end

-- Whether a merchant is a stop of the route the run still has to visit.
local function onTrail(run, npc)
    for _, s in ipairs(npc and run and run.way and trail and trail.stops or {}) do
        if s.npc == npc and not (run.asked and run.asked[npc]) then
            return true
        end
    end
    return false
end

-- A merchant is done with, visited or skipped.
local function leave(run)
    local buy = table.remove(run.buy, 1)
    if onTrail(run, buy.npc) then
        asked(run, buy.npc)
    end
    run.goods = run.goods or buy.met and (buy.bought or not buy.told) or nil
    if run.what ~= "shop" then
        return
    elseif run.buy[1] then
        run.map = run.buy[1].map
    elseif run.goods then
        T.homeward(run)
    else
        Farm.finish()
    end
end

function T.finish()
    trail, T.trail, T.now = nil, nil, nil
    F.FarmWalk.close()
end

-- The way to a merchant, a mailbox or an auction house is not farming.
function T.detour()
    local run = Farm.run()
    return run ~= nil and (run.what == "shop" or run.mail ~= nil or run.buy ~= nil and run.buy[1] ~= nil)
end

function T.next()
    return trail and trail.stops[trail.at]
end

local function pass(index, hit)
    local run = Farm.run()
    local stop = trail.stops[index]
    trail.passed[index] = hit and "1" or "0"
    trail.empties[index] = not hit or nil
    if not hit and run and stop then
        count(stop.map or run.map, stop.x, stop.y, 0, "empty", R.DOT)
    end
    Farm.stop(hit)
end

-- A stop counted as empty had something after all: the player found it behind a wall or after a fight.
local function full(index)
    local stop = trail.stops[index]
    trail.empties[index], trail.passed[index] = nil, "1"
    local map = stop.map or Farm.run().map
    for _, p in ipairs(T.own(map)) do
        if p.id == 0 and p.empty > 0 and apart(p, stop) <= R.DOT then
            p.empty = p.empty - 1
            touch(map)
            break
        end
    end
    Farm.foundLate()
end

-- Something of what the run is for was looted here: this stop, or a later one the player rode to, had it.
-- `map`, `x`, `y` (yards) are the spot, or nil for where the player stands in the zone of the run.
function T.hit(map, x, y)
    local run = Farm.run()
    if not trail or not Farm.onSite(run) then
        return
    end
    map = map or run.map
    if not x then
        local wide, high = T.size(run.map)
        x, y = C.spotOn(run.map)
        if not x or not wide then
            return
        end
        x, y = x * wide, y * high
    end
    local me, best, d = { x = x, y = y }, nil, R.JOIN * 1.2
    for i, s in ipairs(trail.stops) do
        local n = not s.npc and (s.map or run.map) == map and apart(s, me) or d
        if n < d then
            best, d = i, n
        end
    end
    if best and trail.passed[best] == "1" then
        return -- a second vein of the same stop
    end
    run.layer = nil
    if best and trail.empties[best] then
        full(best)
    elseif best and best >= trail.at and best - trail.at <= 8 then
        pass(best, true)
        -- A merchant before it stays the next stop: a vein on the way is no reason to miss him.
        local to = trail.at
        while to < best and not onTrail(run, trail.stops[to].npc) do
            to = to + 1
        end
        if to == best then
            advance(best + 1)
        elseif to ~= trail.at then
            advance(to)
        end
    else
        if best then
            trail.passed[best] = "1"
        end
        Farm.stop(true) -- beside the loop: it counts, and the next stop stays
    end
end

-- A vein or plant was gathered where the player stands.
function T.gathered(material)
    local map, x, y = C.playerSpot()
    local zone = Farm.here.map
    if zone and zone ~= map then
        map = zone
        x, y = C.spotOn(zone)
    end
    local wide, high = T.size(map)
    if not x or not wide then
        return
    end
    x, y = x * wide, y * high
    local before = T.version
    if count(map, x, y, material, "found", R.DOT).found == 1 then
        F.FarmShare.onPlace(map, x / wide, y / high, material)
    end
    -- The loop of a run stays as it was laid: a stop of its own for each find would move it all the time. While there is
    -- none, this find can be the one that makes it.
    local none = trail and #trail.stops == 0
    if trail and not none and trail.version == before then
        trail.version = T.version
    end
    local run = Farm.run()
    if run and (run.way or run.map == map) and Farm.takes(run.what, material) then
        if none then
            T.lay(run, true)
        end
        T.hit(map, x, y)
    end
end

local tracking
function T.skip()
    local run = Farm.run()
    if not run or not trail then
        return
    end
    if run.mail then
        run.mail = nil
    elseif run.buy and run.buy[1] then
        leave(run)
    elseif run.what == "shop" then
        Farm.finish()
    else
        local stop = T.next()
        if not stop then
            return
        elseif stop.npc then
            return asked(run, stop.npc)
        end
        local air = T.now and T.now.air
        if air and air <= (C.minimapRadius() or 0) and tracking() then
            -- He saw on the minimap that nothing is there now. That is no reason to leave the place out for good.
            pass(trail.at, false)
            return advance(trail.at + 1)
        end
        local key = floor(stop.x) .. ":" .. floor(stop.y)
        run.skips = run.skips or {}
        run.skips[key] = (run.skips[key] or 0) + 1
        trail.passed[trail.at] = "0"
        Farm.stop(false)
        if run.skips[key] >= T.SKIPS and #trail.stops > R.LEAST and not run.way then
            local wide, high = T.size(run.map)
            local left = Farm.saved().left
            left[run.map] = (left[run.map] or "") .. R.spot(stop.x / wide, stop.y / high)
            table.remove(trail.stops, trail.at)
            table.remove(trail.passed, trail.at)
            T.version = T.version + 1
            trail.version = T.version
            advance(trail.at)
        else
            advance(trail.at + 1)
        end
    end
    F.Engine.emit("farmStop")
end

-- Where in the world
-- A map lies straight in the world, so two corners tell every spot of it: { continent, north, west, ... }.
local frames = {}
function T.world(map, x, y)
    local f = frames[map]
    if f == nil then
        local continent, n0, w0 = C.worldSpot(map, 0, 0)
        local _, n1, w1 = C.worldSpot(map, 1, 1)
        f = continent and n1 and { continent, n0, w0, n1 - n0, w1 - w0 } or false
        frames[map] = f
    end
    if f then
        return f[1], f[2] + f[4] * y, f[3] + f[5] * x
    end
end

-- The size of a map in yards; one without a size is a sheet of the usual shape. The map of the whole world is such
-- a sheet too: the game names a size for it, but that of something far narrower than its picture.
function T.sheet(map)
    local wide, high = T.size(map)
    local _, kind = C.mapInfo(map)
    if wide and high and (kind or 3) > 1 then
        return wide, high
    end
    return 3000, 2000
end

-- The same spot (0-1) on another map, also past its edge. Nil when it lies on another continent.
function T.onto(map, x, y, other)
    if map == other then
        return x, y
    end
    local _, kind = C.mapInfo(other)
    local c, n, w = T.world(map, x, y)
    -- The map of the whole world has no yards of its own.
    if c and (kind or 3) > 1 and T.world(other, 0, 0) == c then
        local f = frames[other]
        if f[4] ~= 0 and f[5] ~= 0 then
            return (w - f[3]) / f[5], (n - f[2]) / f[4]
        end
    end
    local left, right, high, low = C.mapRect(map, other)
    if left then
        return left + (right - left) * x, high + (low - high) * y
    end
end

-- Stops as they lie on one map, in yards of it and under the same numbers; false for one of another continent.
-- `home` is the map of stops that carry none.
function T.project(stops, home, map)
    local wide, high = T.sheet(map)
    local out = {}
    for i, s in ipairs(stops) do
        local from = s.map or home
        if from == map then
            out[i] = s
        else
            local w, h = T.sheet(from)
            local x, y = T.onto(from, s.x / w, s.y / h, map)
            out[i] = x and { x = x * wide, y = y * high, n = s.n, group = s.group, map = from, of = s } or false
        end
    end
    return out
end

-- Yards and direction (clockwise from north) from the player straight to a spot, over the border of a zone too.
local function lead(map, x, y)
    local wide, high = T.size(map)
    local px, py = C.spotOn(map)
    if px and wide then
        local east, south = (x - px) * wide, (y - py) * high
        return sqrt(east * east + south * south), math.atan2(east, -south), px, py
    end
    local mine
    mine, px, py = C.playerSpot()
    if not mine then
        return nil
    end
    local c1, n1, w1 = T.world(mine, px, py)
    local c2, n2, w2 = T.world(map, x, y)
    if not c1 or c1 ~= c2 then
        return nil
    end
    local north, east = n2 - n1, w1 - w2
    return sqrt(north * north + east * east), math.atan2(east, north)
end

-- Where at a stop the player found the material himself, else the stop as the list has it.
local function mineAt(map, stop, what)
    local best, far = stop, T.MOVED
    for _, p in ipairs(T.own(map)) do
        if p.id > 0 and p.found > 0 and apart(p, stop) < far and Farm.takes(what, p.id) then
            best, far = p, apart(p, stop)
        end
    end
    return best
end

-- What the arrow points at: { kind = "node", "shop", "mail" or "zone", name, map, x, y (0-1) }, or nil.
function T.goal()
    local run = Farm.run()
    if not run then
        return nil
    end
    local buy = run.buy and run.buy[1]
    if run.mail then
        return { kind = "mail", name = run.mail.name, map = run.mail.map, x = run.mail.x, y = run.mail.y }
    elseif buy then
        return { kind = "shop", name = buy.name, map = buy.map, x = buy.x, y = buy.y, npc = buy.npc }
    elseif run.what == "shop" then
        local house = run.house
        return house and { kind = "house", name = house.name, map = house.map, x = house.x, y = house.y }
    end
    local stop = T.next()
    local map = stop and stop.map or run.map
    local wide, high = T.size(map)
    if stop and wide and stop.npc then
        return { kind = "shop", name = stop.name, map = map, x = stop.x / wide, y = stop.y / high, npc = stop.npc }
    elseif stop and wide then
        local at, what = mineAt(map, stop, run.what), stop.group or run.what
        local group = type(what) == "number" and Farm.group(what) or what
        return { kind = "node", map = map, x = at.x / wide, y = at.y / high, group = group }
    elseif run.map and run.map ~= Farm.here.map then
        -- Nothing is known there yet, but the way there is.
        return { kind = "zone", name = Farm.placeName(run.map), map = run.map, x = 0.5, y = 0.5 }
    end
end

T.TURN = 0.25 -- radians off that still count as facing the stop

-- The way on foot from the player to a goal: yards, the direction of its next corner, and the next thing to look out
-- for with the yards to it. Nil in Retail, where one flies, on another continent and while none is known.
local function onFoot(goal)
    local map, x, y = C.playerSpot()
    if not map or not F.FarmWalk.on() then
        return nil
    end
    local c1, n1, w1 = T.world(map, x, y)
    local c2, n2, w2 = T.world(goal.map, goal.x, goal.y)
    if not c1 or c1 ~= c2 then
        return nil
    end
    local left, north, west, sign, yards = F.FarmWalk.lead(c1, n1, w1, n2, w2, goal.group == "ore" and "ore" or nil)
    return left, left and math.atan2(w1 - west, north - n1), sign, yards
end

-- The state of the arrow: T.now = { kind, name, dist (yards to go), air (in a straight line, unless a wall or a hill
-- is between), turn (radians against the clock), facing, here, sign (the next thing on the way), ahead (yards) }.
local function look(goal)
    local dist, bearing = lead(goal.map, goal.x, goal.y)
    local facing, air = C.facing(), dist
    local left, toward, sign, ahead = onFoot(goal)
    if dist and left then
        dist, bearing = left, toward
        -- On the hill over a cave one is not there yet.
        air = left > air * 2.5 + 30 and left or air
    end
    local turn
    if bearing and facing then
        turn = (-bearing - facing + pi) % (2 * pi) - pi
    end
    local now = T.now or {}
    now.kind, now.name, now.dist, now.turn = goal.kind, goal.name, dist, turn
    now.facing = turn ~= nil and abs(turn) < T.TURN
    now.air, now.sign, now.ahead = air, sign and sign.kind, ahead
    now.here = air ~= nil and air < (goal.kind == "node" and T.reach() or 12)
    T.now = now
    return now
end

-- How near counts as having been at a stop: a flying player passes it higher up and faster.
function T.reach()
    return F.AH.isRetail() and 60 or 40
end

-- The way from the player to the goal as it lies on a map, in yards of it: { { x, y, gap (got to by ship and the
-- like) }, ..., signs = { { kind, x, y } } }. A straight line where nothing better is known, and in Retail.
function T.track(map)
    local run, goal = Farm.run(), T.goal()
    local mine, px, py = C.playerSpot()
    if not goal or run.paused or not mine then
        return nil
    end
    local wide, high = T.sheet(map)
    local x, y = T.onto(mine, px, py, map)
    local gx, gy = T.onto(goal.map, goal.x, goal.y, map)
    if not x or not gx then
        return nil
    end
    local out = { { x = x * wide, y = y * high }, signs = {} }
    local W = F.FarmWalk
    local path, _, kind = W.path, C.mapInfo(map)
    if path and (kind or 3) > 1 and T.world(map, 0, 0) == path.continent then
        local f = frames[map]
        local function place(p, north, west)
            p.x, p.y = (west - f[3]) / f[5] * wide, (north - f[2]) / f[4] * high
            return p
        end
        for i = W.next, #path.north do
            out[#out + 1] = place({ gap = path.gap[i] }, path.north[i], path.west[i])
        end
        for _, s in ipairs(path.signs) do
            if s.along > W.done then
                out.signs[#out.signs + 1] = place({ kind = s.kind }, s.north, s.west)
            end
        end
    else
        out[2] = { x = gx * wide, y = gy * high }
    end
    return out
end

-- The pace of the player's own rides, so that the next loop fits their time. Kept by character.
local before
local function pace(now)
    local map, x, y = C.playerSpot()
    local wide, high = T.size(map)
    if not x or not wide or C.onTaxi() then
        before = nil
        return
    end
    local here = { map = map, x = x * wide, y = y * high, at = now }
    if before and before.map == map and now - before.at >= 5 then
        local yards = apart(before, here) / (now - before.at)
        local speed = C.speed()
        if speed and speed > 0 and yards > 5 and yards < 100 then
            local farm = Farm.saved()
            farm.speed = type(farm.speed) == "table" and farm.speed or {}
            local owner = F.Engine.owner()
            farm.speed[owner] = (farm.speed[owner] or T.speed()) * 0.9 + yards * 0.1
        end
        before = here
    elseif not before or before.map ~= map then
        before = here
    end
end

-- The arrow between two steps of the run, for a picture drawn while the player moves.
function T.aim()
    local goal = T.goal()
    return goal and look(goal)
end

-- Empty stops
-- No addon can ask the game what the minimap shows. So a stop where the player stands and gathers nothing is left after
-- a few seconds: with the tracking on one look at the minimap is enough, without it he has to look around.
T.SPOT = 15 -- yards from a stop that count as standing at it
T.LOOK, T.SEARCH = 4, 10 -- seconds there, with the tracking on and off
T.SEEN = 45 -- seconds a stop is kept after the pointer showed a vein there

local function nothingHere(run, at, now)
    local passed = min(2, now - (trail.lookAt or now))
    trail.lookAt, at.wait = now, nil
    local what = type(run.what) == "number" and Farm.group(run.what) or run.what
    if
        F.db.settings.farmSkip == false
        or what == "cloth" -- enemies come back while he stands there
        or #trail.stops < 2 -- there is no other to go to
        or at.air > T.SPOT
        or C.combatLockdown()
        or Farm.reaching(now)
        or trail.seenAt and now - trail.seenAt < T.SEEN
    then
        trail.stood = nil
        return false
    end
    trail.stood = (trail.stood or 0) + passed
    local left = (tracking() and T.LOOK or T.SEARCH) - trail.stood
    at.wait = max(0, ceil(left))
    return left <= 0
end

-- The pointer is on a vein or plant, in the world or on the minimap.
function T.sees(material)
    local run, at = Farm.run(), T.now
    if run and trail and at and at.air and at.air < 60 and material and Farm.takes(run.what, material) then
        trail.seenAt = F.Engine.uptime()
    end
end

function T.step(run, now)
    if not trail then
        T.lay(run)
    elseif trail.wait and trail.version ~= T.version or trail.wait and not job then
        T.lay(run)
    elseif #trail.stops == 0 and trail.version ~= T.version then
        T.lay(run, true) -- new places are known, and they may be enough for a loop
    end
    pace(now)
    local goal = T.goal()
    if not goal then
        T.now = nil
        return
    end
    local at = look(goal)
    if goal.kind ~= "node" or not at.dist or not Farm.onSite(run) then
        return
    end
    local reach = T.reach()
    if nothingHere(run, at, now) then
        trail.near = nil
        pass(trail.at, false)
        trail.leftAt = now
        advance(trail.at + 1)
    elseif at.air <= reach then
        trail.inside = true
        trail.near = min(trail.near or at.air, at.air)
    elseif trail.inside and at.air > reach + 15 then
        -- Been there and gone on without a find.
        trail.near = nil
        pass(trail.at, false)
        advance(trail.at + 1)
    elseif not trail.inside then
        -- He cut a corner: standing at one of the next stops skips those before it.
        local wide, high = T.size(run.map)
        local x, y = C.spotOn(run.map)
        if x then
            local me = { x = x * wide, y = y * high }
            for i = trail.at + 1, min(#trail.stops, trail.at + 5) do
                local s = trail.stops[i]
                if onTrail(run, s.npc) then
                    break
                elseif not s.npc and (s.map or run.map) == run.map and apart(s, me) <= reach then
                    advance(i)
                    trail.inside = true
                    break
                end
            end
        end
    end
end

-- Competition
-- The share of stops that have something, and the seconds from one to the next. The player's own runs tell it, before
-- them the list: a zone keeps up so many veins at a time among all its places. Nil where neither is known.
T.ENOUGH = 30 -- stops the player has to have passed there
T.PACE = 40 -- seconds from stop to stop, before he has
local odds = {}
function T.odds(map, what)
    local r = Farm.rateOf(map, what)
    if r and (r.stops or 0) >= T.ENOUGH then
        if (r.found or 0) == 0 then
            return nil
        end
        return min(1, r.found / r.stops), max(1, r.secs / r.stops)
    end
    local sample = F.FarmShare.sample(map, what)
    if sample and sample.pace > 0 then
        if sample.part == 0 then
            return nil
        end
        return sample.part, sample.pace
    end
    if odds.version ~= T.version then
        odds = { version = T.version }
    end
    local key = tostring(map) .. " " .. tostring(what)
    if not odds[key] then
        local zone, up = Farm.zone(map), 0
        for id, n in pairs(zone and zone.up or {}) do
            up = up + (Farm.takes(what, id) and n or 0)
        end
        local places = up > 0 and T.tally(map, function(id)
            return Farm.takes(what, id)
        end) or 0
        odds[key] = places > 0 and min(1, up / places) or 0
    end
    local part = odds[key]
    if part == 0 then
        return nil
    end
    -- A stop with three places beside each other has three chances.
    local run = Farm.run()
    local stops, places = run and map == run.map and what == run.what and trail and trail.stops or {}, 0
    for _, s in ipairs(stops) do
        places = places + (s.n or 1)
    end
    return 1 - (1 - part) ^ (#stops > 0 and places / #stops or 1), T.PACE
end

-- So many empty stops in a row that a usual run there gives them about once in two hours.
function T.crowdAt(map, what)
    local part, pace = T.odds(map, what)
    if not part or part >= 1 then
        return nil
    end
    local many = 7200 / pace * part
    return max(6, ceil(math.log(1 / max(1.01, many)) / math.log(1 - part)))
end

T.BUSY = 5 -- so many others in a zone are too many
function T.crowded()
    local run = Farm.run()
    if not run or T.detour() then
        return false
    end
    local at = T.crowdAt(run.map, run.what)
    -- After a whole empty loop the same places come again, and nothing has grown there since.
    local loop = trail and #trail.stops or 0
    at = loop > 0 and min(at or math.huge, max(6, loop)) or at
    if at and run.empty >= at then
        return true, at
    end
    local others = F.FarmShare and F.FarmShare.others(run.map, run.what)
    return others ~= nil and others >= T.BUSY
end

-- Time on the way
T.DETOUR = 1.3 -- a way is this much longer than a straight line
T.FLIGHT = 25 -- yards a second of a taxi, careful
local points, near = {}, {}

-- The continent a zone belongs to, for its flight points.
local function continentOf(map)
    for _ = 1, 6 do
        local _, kind, parent = C.mapInfo(map)
        if not kind then
            return nil
        elseif kind <= 2 then
            return map
        end
        map = parent
    end
end

local function flights(map)
    local continent = continentOf(map)
    if not continent then
        return {}
    end
    if not points[continent] then
        local list = {}
        for _, p in ipairs(C.flightPoints(continent)) do
            local c, n, w = T.world(continent, p.x, p.y)
            if c then
                list[#list + 1] = { id = p.id, name = p.name, c = c, x = n, y = w }
            end
        end
        points[continent] = list
    end
    return points[continent]
end

local function nearest(map, c, n, w)
    local key = c .. ":" .. floor(n / 50) .. ":" .. floor(w / 50)
    if near[key] == nil then
        local best, d = false, math.huge
        for _, p in ipairs(flights(map)) do
            local far = apart(p, { x = n, y = w })
            if p.c == c and far < d then
                best, d = p, far
            end
        end
        near[key] = best
    end
    return near[key]
end

function T.forgetFlights()
    points, near = {}, {}
end

-- A flight can take a different path back. Only the player's own time in this direction is exact.
local function flown(a, b)
    local known, key = Farm.saved().flights, a.id .. ":" .. b.id
    if known[key] then
        return known[key], false
    end
    local times = F.Static.places and F.Static.places.flights
    return times and times[key] or known[b.id .. ":" .. a.id] or apart(a, b) / T.FLIGHT, true
end

-- From one place to another, each { map, x, y (0-1) }: seconds, whether they are a guess, and "ship" when they
-- lie on two continents.
function T.between(from, to)
    local c1, n1, w1 = T.world(from.map, from.x, from.y)
    local c2, n2, w2 = T.world(to.map, to.x, to.y)
    if not c1 or not c2 then
        return nil
    elseif c1 ~= c2 then
        return nil, true, "ship"
    end
    local speed = T.speed()
    local start, goal = { x = n1, y = w1 }, { x = n2, y = w2 }
    local ride = apart(start, goal) * T.DETOUR / speed
    if ride < 60 or F.AH.isRetail() then
        return ride, true
    end
    local a, b = nearest(from.map, c1, n1, w1), nearest(to.map, c2, n2, w2)
    if not a or not b or a == b then
        return ride, true
    end
    local air, guess = flown(a, b)
    local whole = apart(start, a) * T.DETOUR / speed + air + apart(b, goal) * T.DETOUR / speed + 10
    if whole < ride then
        return whole, guess
    end
    return ride, true
end

function T.me()
    local map, x, y = C.playerSpot()
    return map and { map = map, x = x, y = y } or nil
end

function T.travel(map, x, y)
    local me = T.me()
    if me then
        return T.between(me, { map = map, x = x, y = y })
    end
end

-- A flight is timed from losing control on a taxi to getting it back; its ends are the points nearest to it.
local flight
function T.onControl(lost)
    local map, x, y = C.playerSpot()
    if not map then
        flight = nil
        return
    end
    local c, n, w = T.world(map, x, y)
    if lost then
        flight = c and { map = map, c = c, n = n, w = w, at = F.Engine.uptime() } or nil
        return
    end
    local from = flight
    flight = nil
    if not from or not from.taxi or not c or c ~= from.c then
        return
    end
    local a, b = nearest(from.map, from.c, from.n, from.w), nearest(map, c, n, w)
    local secs = floor(F.Engine.uptime() - from.at + 0.5)
    local near1 = a and apart(a, { x = from.n, y = from.w }) or math.huge
    local near2 = b and apart(b, { x = n, y = w }) or math.huge
    if a and b and a ~= b and near1 < 150 and near2 < 150 and secs >= 10 then
        Farm.saved().flights[a.id .. ":" .. b.id] = secs
        F.Log.trace("farm.flight", "%s to %s: %d s", tostring(a.name), tostring(b.name), secs)
    end
end

-- UnitOnTaxi is true only a moment after control is lost.
function T.onFlying()
    if flight and C.onTaxi() then
        flight.taxi = true
    end
end

function T.flying()
    return flight ~= nil and not flight.taxi
end

-- Mailboxes and auction houses
-- Known from the bundled list and from every one the player used: "mail" or "house". The account has one list of
-- them, so the side of the character who used it is a part of the key.
function T.used(kind)
    local map, x, y = C.playerSpot()
    -- A neutral auction house has a market of its own: nothing that was planned sells there.
    if not map or kind == "house" and F.Engine.detectHouse() then
        return
    end
    local s = Farm.saved()
    s.boxes = type(s.boxes) == "table" and s.boxes or {}
    local key = kind .. mySide() .. map
    local text, spot = s.boxes[key] or "", R.spot(x, y)
    for at = 1, #text, 4 do
        local ox, oy = R.unspot(text, at)
        if ox and abs(ox - x) + abs(oy - y) < 0.02 then
            return
        end
    end
    if #text < 80 then
        s.boxes[key] = text .. spot
    end
end

-- The nearest one to `from`, or to the player: { map, x, y, yards, zone }. An auction house of the neutral
-- side has a market of its own, so only the player's own side is offered.
function T.nearestBox(kind, from)
    from = from or T.me()
    if not from then
        return nil
    end
    local best, d
    local side = mySide()
    local function offer(map, text)
        for at = 1, #text, 4 do
            local x, y = R.unspot(text, at)
            local far = x and y and T.yards(from, map, x, y)
            if far and (not d or far < d) then
                best, d = { map = map, x = x, y = y }, far
            end
        end
    end
    local static = F.Static.places or {}
    for map, by in pairs(kind == "mail" and static.boxes or static.houses or {}) do
        offer(map, (by[side] or "") .. (kind == "mail" and by["-"] or ""))
    end
    for key, text in pairs(Farm.saved().boxes or {}) do
        local map = tonumber(key:match("^" .. kind .. side .. "(%d+)$"))
        if map then
            offer(map, text)
        end
    end
    if best then
        best.yards = d
        best.zone = Farm.placeName(best.map)
    end
    return best
end

function T.yards(from, map, x, y)
    local c1, n1, w1 = T.world(from.map, from.x, from.y)
    local c2, n2, w2 = T.world(map, x, y)
    if c1 and c1 == c2 then
        return apart({ x = n1, y = w1 }, { x = n2, y = w2 })
    end
end

-- "Lead me there": the arrow leaves the loop for the nearest mailbox.
function T.toMail()
    local run, box = Farm.run(), T.nearestBox("mail")
    if run and box then
        run.mail = { map = box.map, x = box.x, y = box.y, name = F.Locale.text("Mailbox") }
        run.packed = true
        F.Engine.emit("farmStop")
        return true
    end
end

function T.onMail(open)
    if open then
        T.used("mail")
    else
        local run = ownRun()
        if run and (run.mail or run.packed) then
            run.mail, run.packed = nil, nil
            run.free = C.freeReagentSlots()
            F.Engine.emit("farmStop")
        end
    end
end

-- The merchant of the trip while his window is open.
local function metNow()
    local run = Farm.run()
    local buy = run and run.buy and run.buy[1]
    return buy and T.merchant and T.merchant == buy.npc and buy or nil
end

-- The place of a merchant in the list of those the run still visits. The player may pass a later one first.
local function stopAt(run, npc)
    for i, buy in ipairs(npc and run and run.buy or {}) do
        if buy.npc == npc then
            return i
        end
    end
end

-- The merchant the arrow leads to, as a stop of run.buy.
function T.errand()
    local run, stop = Farm.run(), T.next()
    local buy = run and run.buy and run.buy[1]
    return buy or run and run.what ~= "shop" and stop and stop.npc and F.FarmPlan.errand(stop.npc) or nil
end

-- Every merchant a run still visits, those of its route in their order after the others.
function T.errands(run)
    local out = {}
    for i, buy in ipairs(run.buy or {}) do
        out[i] = buy
    end
    for _, s in ipairs(run.way and T.readRoute(run.way) or {}) do
        if s.npc and not (run.asked and run.asked[s.npc]) and not stopAt(run, s.npc) then
            out[#out + 1] = F.FarmPlan.errand(s.npc)
        end
    end
    return out
end

-- The goods the run under way came to the open merchant for, as a set. The merchant window is drawn before
-- T.merchant is known, so this asks the game who he is.
local NOTHING = {}
function T.wanted()
    local run, npc = ownRun(), C.npcID()
    local at = stopAt(run, npc)
    local buy = at and run.buy[at] or onTrail(run, npc) and F.FarmPlan.errand(npc)
    if not buy then
        return NOTHING
    end
    local out = {}
    for _, item in ipairs(buy.items) do
        out[item] = true
    end
    return out
end

-- What to say at the merchant of the trip. { kind = "stock", offer, count, gain } is the first row of the merchant
-- window the player has not skipped, how many there are and what they bring together for the gold at hand. With no
-- such row, why the goods the trip came for are not worth it: { kind = "poor", "gold", "rare", "out" or "no", item,
-- price }. Nil when there is nothing to say, or not yet because his window is still loading.
function T.shop()
    local buy = metNow()
    if not buy then
        return nil
    end
    local first, count, gain, gold = nil, 0, 0, F.Engine.wallet()
    for _, offer in ipairs(F.Merchant.shown()) do
        if not (buy.skip and buy.skip[offer.key]) then
            first, count = first or offer, count + 1
            local cost = ceil(offer.unit * offer.qty)
            if cost <= gold then
                gold, gain = gold - cost, gain + offer.profit
            end
        end
    end
    if first then
        return { kind = "stock", offer = first, count = count, gain = gain }
    elseif buy.bought or buy.told or buy.skip then
        return nil
    end
    local K, none = F.FarmStock, nil
    for _, item in ipairs(buy.items) do
        local lot, why = F.Merchant.lotOf(item)
        if why == "late" then
            F.Merchant.forget()
            return nil
        elseif lot then
            why = F.Merchant.whyNot(item, lot)
        elseif why == "no" and K.runsOut(buy.npc, item, K.shelf(buy.npc)[item]) then
            why = "out"
        end
        if why ~= "held" then
            none = none or { kind = why, item = item, price = lot and lot.unit }
        end
    end
    return none
end

-- The player goes on without the good the card names, or has read why there is none.
function T.shopDone()
    local buy, shop = metNow(), T.shop()
    if buy then
        if shop and shop.kind == "stock" then
            buy.skip = buy.skip or {}
            buy.skip[shop.offer.key] = true
        else
            buy.told = true
        end
        F.Engine.emit("farmStop")
    end
end

-- Something was bought for resale, on the card or in the merchant window.
function T.bought()
    local buy = metNow()
    if buy then
        buy.bought = true
        F.Engine.emit("farmStop")
    end
end

-- The tracking that would show what the run gathers, while it is off: { index, name }.
T.TRACK = { ore = 2580, herb = 2383 } -- Find Minerals, Find Herbs
-- Whether the minimap shows what the run gathers, else the tracking that would.
function tracking()
    local run, off = Farm.run(), nil
    local what = type(run.what) == "number" and Farm.group(run.what) or run.what
    for _, t in ipairs(C.tracking()) do
        for group, spell in pairs(T.TRACK) do
            if t.spell == spell and (what == group or what == "both") then
                if t.active then
                    return true -- one of the two is enough: some clients track one kind at a time
                end
                off = off or t
            end
        end
    end
    return false, off
end

function T.untracked()
    local goal = T.goal()
    if not goal or goal.kind ~= "node" then
        return nil
    end
    local _, off = tracking()
    return off
end

-- Another layer
-- Busy zones of WoW Forever run several times side by side, and each copy has its own veins. The game moves a player
-- who joins a group from another one. It tells no addon which layer this is, only that it changes.
function T.layered()
    return not F.AH.isRetail()
end

-- The words for the General channel, in English because strangers read them.
function T.layerCall()
    local run = Farm.run()
    return string.format("Could someone on another layer of %s invite me?", Farm.placeName(run.map))
end

T.CALL = 120 -- seconds between two calls
function T.called()
    return T.calledAt ~= nil and F.Engine.uptime() - T.calledAt < T.CALL
end

function T.callLayer()
    local channel = C.generalChannel()
    if channel and not T.called() and C.sayIn(channel, T.layerCall()) then
        T.calledAt = F.Engine.uptime()
    end
    F.Engine.emit("farmRun")
end

-- "soon": the game is about to move the player. "wanted": it is not any more. "there": he is on the other one, where
-- nothing of this loop was passed yet, so it starts again at the nearest stop.
function T.onLayer(how)
    local run = Farm.run()
    if not run then
        return
    elseif how ~= "there" then
        run.layer = run.layer and how
        F.Engine.emit("farmRun")
        return
    end
    run.layer, run.stay, run.empty = nil, nil, 0
    if trail and #trail.stops > 0 and run.what ~= "shop" then
        local wide, high = T.size(run.map)
        local x, y = C.spotOn(run.map)
        local best, far = trail.at, math.huge
        for i, s in ipairs(x and wide and trail.stops or {}) do
            local d = (s.map or run.map) == run.map and apart(s, { x = x * wide, y = y * high }) or math.huge
            if d < far then
                best, far = i, d
            end
        end
        trail.passed, trail.empties = {}, {}
        advance(best)
        local said = F.Locale.text("Another layer: its veins are others. The loop starts at the nearest stop.")
        F.Log.add("info", said, { chat = true })
    end
    F.Engine.emit("farmRun")
end

-- The merchant of the trip was visited: on to the next one, or to the loop.
function T.onMerchant(npc, open)
    T.merchant = open and npc or nil
    local run = ownRun()
    local at = open and stopAt(run, npc)
    if open and not at and onTrail(run, npc) then
        -- While his window is open he is what the run is about, as a merchant of a trip.
        run.buy = run.buy or {}
        table.insert(run.buy, 1, F.FarmPlan.errand(npc))
        run.buy[1].way = true
    elseif at and at > 1 then
        table.insert(run.buy, 1, table.remove(run.buy, at))
        run.map = run.what == "shop" and run.buy[1].map or run.map
    end
    local buy = run and run.buy and run.buy[1]
    if buy and buy.npc == npc and npc then
        buy.met = true
        F.Engine.emit("farmStop")
    end
    if buy and buy.met and not open then
        leave(run)
        if run.what ~= "shop" and not buy.way then
            T.lay(run, true)
        end
        F.Engine.emit("farmStop")
    end
end

function T.onZone()
    local run = Farm.run()
    if run and trail and #trail.stops == 0 then
        T.lay(run, true)
    end
end
