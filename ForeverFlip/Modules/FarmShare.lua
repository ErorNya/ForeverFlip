-- What other Forever Flip players tell about farming, and what this player tells them once they agreed: who farms in
-- which zone, and what a merchant has left. In the game it goes over the realm channel of Share.lua; through Sync
-- come the shelves of the last hours, the usual hours of a zone and new places of ore and herbs.
--
-- One report is shown and never counted: a second player, or the player's own visit, has to confirm it. The names
-- the game puts on every message are only used to tell two players apart, for as long as the game runs.
local F = ForeverFlip
local U = F.Util
local R = F.FarmRoute
local Farm = F.Farm
local S = {}
F.FarmShare = S

local floor, max, min = math.floor, math.max, math.min

S.version = 0
S.BEAT = 240 -- seconds between two words that a run goes on
S.GONE = 600 -- a run nobody hears of for so long has ended
S.HEARD = 3600 -- without a word from anybody for so long there is no data, which is not the same as quiet
S.AGAIN = 600 -- a merchant's shelf is told once in this time
S.ITEMS = 20 -- of one shelf: a message holds 255 characters
S.MOST = 400 -- merchants kept from others
S.KEEP = 2 * 86400

local runs, heard = {}, nil
local told, sent, queue = nil, {}, {}

function S.on()
    return F.db ~= nil and F.db.settings.farmShare == true and F.db.settings.shareChannel ~= false
end

-- Who farms where
-- How many others farm in a zone now; nil when nobody can know.
local function overlaps(a, b)
    if not a or not b or a == b then
        return true
    elseif type(a) == "number" then
        return Farm.takes(b, a)
    elseif type(b) == "number" then
        return Farm.takes(a, b)
    end
    return a == "both" and (b == "ore" or b == "herb") or b == "both" and (a == "ore" or a == "herb")
end

function S.others(map, what)
    if not S.on() then
        return nil
    end
    local now = F.Engine.uptime()
    if not heard or now - heard > S.HEARD then
        return nil
    end
    local n = 0
    for sender, run in pairs(runs) do
        if now - run.at > S.GONE then
            runs[sender] = nil
        elseif run.map == map and overlaps(run.what, what) then
            n = n + 1
        end
    end
    return n
end

-- Shelves told by others
-- told[scope][npc][item] = { avail, at, n (players who said so), from = { sender = true } }.
local FIELDS = "(%d+),(%-?%d+),(%d+),(%d+);"

local function shelves()
    if told then
        return told
    end
    told = {}
    local saved = F.db.farm and F.db.farm.told
    local now = F.Engine.clock()
    for scope, list in pairs(type(saved) == "table" and saved or {}) do
        told[scope] = {}
        for npc, text in pairs(type(list) == "table" and list or {}) do
            for item, avail, at, n in tostring(text):gmatch(FIELDS) do
                if now - tonumber(at) < S.KEEP then
                    told[scope][npc] = told[scope][npc] or {}
                    told[scope][npc][tonumber(item)] =
                        { avail = tonumber(avail), at = tonumber(at), n = tonumber(n), from = {} }
                end
            end
        end
    end
    return told
end

local function house(scope)
    local all = shelves()
    all[scope] = all[scope] or {}
    return all[scope]
end

function S.shelf(npc, item)
    local list = house(F.Engine.scope())[npc]
    return list and list[item]
end

local function count(list)
    local n = 0
    for _ in pairs(list) do
        n = n + 1
    end
    return n
end

-- Makes room in a full list for news from `at`: what is too old to be kept goes, else the merchant nobody has told of
-- for the longest time. False when the news is older than all of them.
local function room(list, at)
    local now, oldest, least = F.Engine.clock(), nil, at
    for npc, items in pairs(list) do
        local latest = 0
        for _, e in pairs(items) do
            latest = max(latest, e.at)
        end
        if now - latest >= S.KEEP then
            list[npc] = nil
        elseif latest < least then
            oldest, least = npc, latest
        end
    end
    if count(list) < S.MOST then
        return true
    elseif oldest then
        list[oldest] = nil
    end
    return oldest ~= nil
end

-- `who` is nil for what Sync brought: `n` uploaders said it there.
local function note(scope, npc, item, avail, at, who, n)
    local list = house(scope)
    if not list[npc] then
        if count(list) >= S.MOST and not room(list, at) then
            return
        end
        list[npc] = {}
    end
    local e = list[npc][item]
    -- Somebody else saw goods there, or saw none: the same word from two players counts.
    local same = e and (e.avail > 0) == (avail > 0) and math.abs(at - e.at) < S.KEEP
    local from = same and e.from or {}
    if who then
        from[who] = true
    end
    local players = max(n or 0, same and e.n or 0, count(from))
    -- How many he has and when that was seen stay together, as the newest report said. Sync tells no more than the hour,
    -- so within one hour its word stands when more players are behind it.
    local newer = e and floor(at / 3600) - floor(e.at / 3600) or 1
    if newer > 0 or newer == 0 and (who or n > e.n or n == e.n and at >= e.at) then
        list[npc][item] = { avail = avail, at = at, from = from, n = players }
    elseif same then
        e.n = players
    end
end

function S.save()
    if not told then
        return
    end
    local out, now = {}, F.Engine.clock()
    for scope, list in pairs(told) do
        for npc, items in pairs(list) do
            local text = {}
            for item, e in pairs(items) do
                if now - e.at < S.KEEP then
                    text[#text + 1] = string.format("%d,%d,%d,%d;", item, e.avail, e.at, e.n)
                end
            end
            if #text > 0 then
                table.sort(text)
                out[scope] = out[scope] or {}
                out[scope][npc] = table.concat(text)
            end
        end
    end
    Farm.saved().told = next(out) and out or nil
end

function S.reset()
    runs, heard, told, sent, queue = {}, nil, nil, {}, {}
    S.lastMap, S.lastWhat = nil, nil
    S.data, S.beat, S.nextAt = nil, nil, math.huge
end

-- Messages: "!G|zone|what|1 or 0" for a run that goes on or has ended, "!S|merchant|item.left:item.left".
local function enc(n)
    return F.Share.enc(n)
end
local function dec(s)
    return s and #s <= 8 and F.Share.dec(s) or nil
end

local WHAT = { ore = true, herb = true, both = true, cloth = true }

function S.onMessage(kind, fields, sender)
    if not S.on() or F.Share.isSelf(sender) then
        return
    end
    local now = F.Engine.uptime()
    if kind == "!G" then
        local map, what, on = dec(fields[2]), fields[3], fields[4]
        what = WHAT[what] and what or dec(what)
        if not map or (on ~= "0" and on ~= "1") or not (WHAT[what] or Farm.group(what)) then
            return
        end
        heard = now
        local old = runs[sender]
        runs[sender] = on == "1" and { map = map, what = what, at = now } or nil
        if (old and old.map) ~= (on == "1" and map or nil) or old and old.what ~= what then
            S.version = S.version + 1
            F.Engine.emit("farmOthers")
            F.Engine.changed(true)
        end
    elseif kind == "!S" then
        local npc, at, n = dec(fields[2]), F.Engine.clock(), 0
        for item, left in tostring(fields[3]):gmatch("(%w+)%.(%w+)") do
            item, left, n = dec(item), dec(left), n + 1
            if npc and item and left and left <= 1000 and n <= S.ITEMS then
                note(F.Engine.scope(), npc, item, left, at, sender)
            end
        end
        S.version = S.version + 1
        F.Engine.changed(true)
    end
end

-- Farming news waits until the channel has no prices to send.
S.nextAt = math.huge
local function say(id, ...)
    for i = #queue, 1, -1 do
        if queue[i].id == id then
            table.remove(queue, i)
        end
    end
    queue[#queue + 1] = { id = id, ... }
    S.nextAt = 0
end

function S.due(now)
    return now >= S.nextAt
end

function S.step(now)
    S.nextAt = math.huge
    local run = Farm.run()
    if S.on() and Farm.onSite(run) and not Farm.personal(run.what) then
        if not S.beat or now - S.beat >= S.BEAT then
            S.beat = now
            say("run", "G", run.map, run.what, "1")
        end
        S.nextAt = S.beat + S.BEAT
    end
    if queue[1] then
        if not S.on() then
            queue = {}
        elseif not F.Share.busy() then
            local m = table.remove(queue, 1)
            F.Share.control(unpack(m))
        end
        S.nextAt = min(S.nextAt, now + 2)
    end
end

-- A run, a border crossing or an errand can change whether there is anything to report.
function S.location(run)
    local map = S.on() and Farm.onSite(run) and not Farm.personal(run.what) and run.map or nil
    local what = map and run.what or nil
    if map == S.lastMap and what == S.lastWhat then
        return
    end
    if map then
        S.nextAt = 0
    elseif S.lastMap and S.on() then
        say("run", "G", S.lastMap, "ore", "0")
    end
    S.lastMap, S.lastWhat, S.beat = map, what, nil
end

function S.onRun()
    S.location(Farm.run())
end

-- The player's own look at a shelf; `list` is what FarmStock.learn returns: { item, avail }.
function S.onShelf(npc, list)
    local now = F.Engine.uptime()
    if not list or #list == 0 then
        return
    end
    local parts, news = {}, false
    for i = 1, min(S.ITEMS, #list) do
        local e = list[i]
        local known = S.shelf(npc, e.item)
        news = news or not known or known.avail ~= e.avail or F.Engine.clock() - known.at > F.FarmStock.WAIT
        parts[i] = enc(e.item) .. "." .. enc(max(0, min(1000, e.avail)))
    end
    local text = table.concat(parts, ":")
    S.logShelf(npc, text)
    if S.on() and news and (not sent[npc] or now - sent[npc] >= S.AGAIN) then
        sent[npc] = now
        say("s" .. npc, "S", npc, text)
    end
end

-- For Sync
-- What Sync may send once the player turned that on there. It is kept without a character and without a time
-- finer than an hour; the sums and the new places leave only after their week is over.
S.LOG = 60 -- shelves
local function out()
    local s = Farm.saved()
    s.out = type(s.out) == "table" and s.out or {}
    for _, field in ipairs({ "stock", "hours", "fresh", "yields" }) do
        s.out[field] = type(s.out[field]) == "table" and s.out[field] or {}
    end
    s.out.weeks = nil -- the hours of each player's own clock, which nobody could add up
    return s.out
end

local function week()
    return floor(U.localDay(F.Engine.clock()) / 7)
end

function S.logShelf(npc, text)
    local hour = floor(F.Engine.clock() / 3600)
    local head = F.Engine.scope() .. "|" .. npc .. "|"
    local stock = out().stock
    for i = #stock, 1, -1 do
        local line = tostring(stock[i])
        local at = tonumber(line:match("|(%d+)|[^|]*$"))
        if line:sub(1, #head) == head or not at or hour - at > 48 then
            table.remove(stock, i)
        end
    end
    stock[#stock + 1] = head .. hour .. "|" .. text
    while #stock > S.LOG do
        table.remove(stock, 1)
    end
end

-- Seconds farmed by zone and hour of the day, kept for this week and the one before. The weeks and hours are those of
-- UTC: the file adds up players of every time zone.
function S.spent(map, secs)
    if not map or secs <= 0 then
        return
    end
    local now = F.Engine.clock()
    local weeks, n = out().hours, floor(now / 604800)
    if type(weeks[n]) ~= "table" then
        weeks[n] = {}
        for old in pairs(weeks) do
            if type(old) ~= "number" or old < n - 1 then
                weeks[old] = nil
            end
        end
    end
    local key = map .. ":" .. floor(now / 3600) % 24
    weeks[n][key] = (weeks[n][key] or 0) + secs
end

-- Weekly totals are local unless the player separately enables them in Sync. No bycatch,
-- money, routes, timestamps or individual runs. The week is the one the run ended in.
function S.onFinish(run)
    if not (WHAT[run.what] or type(run.what) == "number" and WHAT[Farm.group(run.what)]) then
        return
    end
    local eligible = (run.stops or 0) > 0
    for id in pairs(run.got) do
        eligible = eligible or Farm.takes(run.what, id)
    end
    if not eligible then
        return
    end
    local weeks, n = out().yields, floor(F.Engine.clock() / 604800)
    for old in pairs(weeks) do
        if type(old) ~= "number" or old < n - 1 or old > n then
            weeks[old] = nil
        end
    end
    local list = weeks[n] or {}
    weeks[n] = list
    local key = run.map .. ":" .. run.what
    if not list[key] and count(list) >= 80 then
        return
    end
    local t = list[key] or { runs = 0, secs = 0, stops = 0, found = 0, counts = {} }
    list[key] = t
    t.runs, t.secs = t.runs + 1, t.secs + floor(run.farmed)
    t.stops, t.found = t.stops + (run.stops or 0), t.found + (run.found or 0)
    for id, qty in pairs(run.got) do
        if Farm.takes(run.what, id) then
            t.counts[id] = (t.counts[id] or 0) + qty
        end
    end
end

-- A place no list has: none of the same material within 100 yards.
function S.onPlace(map, x, y, item)
    local wide, high = F.FarmTrip.size(map)
    local places = F.FarmTrip.places(map, function(id)
        return id == item
    end)
    local own = 0
    for _, p in ipairs(places) do
        local dx, dy = p.x - x * wide, p.y - y * high
        -- What one other player reported waits for a second one, and that can be this player.
        -- A place of another addon is not on the lists of those who do not have it.
        if p.n ~= 1 and not p.from and dx * dx + dy * dy < R.JOIN * R.JOIN then
            own = own + (p.instead and 2 or 1)
        end
    end
    -- The place itself is on the player's own list by now.
    if own <= 1 then
        local fresh, n = out().fresh, week()
        for old in pairs(fresh) do
            if type(old) ~= "number" or old < n - 1 then
                fresh[old] = nil
            end
        end
        local text = fresh[n] or ""
        if #text < 6000 then
            fresh[n] = text .. map .. " " .. R.spot(x, y) .. " " .. item .. "\n"
        end
    end
end

-- Only the market file of this game, at most eight completed weeks old. Rates are
-- tenths of a unit per hour. A dash means no drops, zero pace means too few stops.
local function readSample(data, text)
    local game, at, map, what, people, hits, pace, items =
        text:match("^(%a+)|(%d+)|(%d+)|(%w+)|(%d+)|(%d+)|(%d+)|(.+)$")
    if game ~= (F.AH.isRetail() and "wow" or "wowf") or #items > 400 then
        return
    end
    at, map, what = tonumber(at), tonumber(map), tonumber(what) or what
    people, hits, pace = tonumber(people), tonumber(hits), tonumber(pace)
    local age = floor(F.Engine.clock() / 604800) - at
    if
        age < 1
        or age > 8
        or map < 1
        or map > 999999
        or people < 3
        or people > 1000000
        or hits > 1000
        or pace > 604800
        or not (WHAT[what] or WHAT[Farm.group(what)])
    then
        return
    end
    local rates, total = {}, 0
    if items ~= "-" then
        for pair in (items .. " "):gmatch("(.-) ") do
            local id, qty = pair:match("^(%d+):(%d+)$")
            id, qty = tonumber(id), tonumber(qty)
            if not id or not Farm.group(id) or rates[id] or not Farm.takes(what, id) or qty <= 0 then
                return
            end
            rates[id] = qty / 10
            total = total + rates[id]
        end
    end
    if total > 10000 then
        return
    end
    data[map] = data[map] or {}
    data[map][what] = { at = at, rate = rates, n = people, part = hits / 1000, pace = pace }
end

function S.sample(map, what)
    local list = S.data and S.data.samples and S.data.samples[map]
    local t = list and list[what]
    if t and floor(F.Engine.clock() / 604800) - t.at <= 8 then
        return t
    end
end

-- From Sync
-- FFM1, a line each: "S|house|merchant|hour|players|item.left:…", "P|zone|players|material|spots",
-- "H|zone|24 numbers: minutes farmed there in each hour of a UTC day".
function S.load(text)
    if type(text) ~= "string" or text:sub(1, 5) ~= "FFM1\n" then
        return false
    end
    local data = { places = {}, hours = {}, samples = {} }
    for kind, rest in text:gmatch("\n(%u)|([^\n]*)") do
        if kind == "S" then
            local scope, npc, hour, n, items = rest:match("^([^|]+)|(%d+)|(%d+)|(%d+)|(.+)$")
            local at = tonumber(hour or 0) * 3600
            if scope and F.Engine.clock() - at < S.KEEP and at <= F.Engine.clock() + 3600 then
                for item, left in items:gmatch("(%w+)%.(%w+)") do
                    item, left = dec(item), dec(left)
                    if item and left then
                        note(scope, tonumber(npc), item, left, at, nil, tonumber(n))
                    end
                end
            end
        elseif kind == "P" then
            local map, n, item, spots = rest:match("^(%d+)|(%d+)|(%d+)|(.+)$")
            map = tonumber(map)
            if map then
                data.places[map] = data.places[map] or {}
                table.insert(data.places[map], { n = tonumber(n), id = tonumber(item), spots = spots })
            end
        elseif kind == "R" then
            readSample(data.samples, rest)
        elseif kind == "H" then
            local map, hours = rest:match("^(%d+)|(.+)$")
            local list = {}
            for m in tostring(hours):gmatch("%d+") do
                list[#list + 1] = tonumber(m)
            end
            if map and #list == 24 then
                data.hours[tonumber(map)] = list
            end
        end
    end
    S.data = data
    S.version = S.version + 1
    F.FarmTrip.version = F.FarmTrip.version + 1
    return true
end

-- The places other players found in a zone, in yards: { x, y, id, n }.
function S.places(map)
    local list = S.data and S.data.places[map]
    if not list then
        return {}
    end
    if not list.read then
        local wide, high = F.FarmTrip.size(map)
        if not wide then
            return {}
        end
        list.read = {}
        for _, group in ipairs(list) do
            if not Farm.group(group.id) then
                Farm.meet({ group.id })
            end
            for at = 1, #group.spots, 4 do
                local x, y = R.unspot(group.spots, at)
                if x and y then
                    list.read[#list.read + 1] = { x = x * wide, y = y * high, id = Farm.plain(group.id), n = group.n }
                end
            end
        end
    end
    return list.read
end

S.ENOUGH = 600 -- minutes a zone's hours are told from

-- The longest stretch of hours in which a zone is farmed clearly more than usual: its first hour and the hour it
-- ends by the player's own clock, or nil.
function S.usual(map)
    local hours = S.data and S.data.hours[map]
    local sum = 0
    for _, m in ipairs(hours or {}) do
        sum = sum + m
    end
    if not hours or sum < S.ENOUGH then
        return nil
    end
    local best, from = 0, nil
    for start = 0, 23 do
        local n = 0
        while n < 24 and hours[(start + n) % 24 + 1] >= sum / 24 * 1.5 do
            n = n + 1
        end
        if n > best and n < 24 then
            best, from = n, start
        end
    end
    if from then
        local hour = floor(F.Engine.clock() / 3600)
        local ahead = tonumber(date("%H", hour * 3600)) - hour % 24
        return (from + ahead) % 24, (from + best + ahead) % 24
    end
end

-- The player's count of a zone
S.who = nil -- { map, at, n }: asked, or answered

function S.askWho(map)
    local name = F.Compat.mapInfo(map)
    if name and F.Compat.askWho(name) then
        S.who = { map = map, at = F.Engine.clock() }
        return true
    end
end

function S.onWho()
    if S.who and not S.who.n and F.Engine.clock() - S.who.at < 30 then
        S.who.n = F.Compat.whoCount()
        F.Engine.changed(true)
    end
end
