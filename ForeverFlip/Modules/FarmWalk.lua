-- The way on foot to what the arrow leads to.
-- F.Static.walk (tools/walk) holds which squares of 8.3 yards have a floor and which of them join, for WoW Forever
-- alone: in Retail one flies and the straight line is the way. A long way is looked for among blocks of 8 x 8 squares
-- first and then square by square along them, in slices of a frame.
local F = ForeverFlip
local C = F.Compat
local W = {}
F.FarmWalk = W

local floor, max, min, abs, sqrt, huge = math.floor, math.max, math.min, math.abs, math.sqrt, math.huge
local byte = string.byte

local WIDE = 4096 -- squares along a side of a continent
local FLOOR = 16777216 -- a floor is the number of its square and this much for each one before it there
local MID = 51200 / 3
local YARDS = 2 * MID / WIDE
W.YARDS = YARDS
local AHEAD = 12 -- blocks looked through square by square at a time
local OFF = 25 -- yards from the way before a new one is looked for
local WET = 2.5 -- a yard of swimming counts as so many on land
local KINDS = { "ship", "zeppelin", "tram", "lift", "portal" }

W.version = 0 -- of the way in hand, for the maps that draw it
local near, far, carried, continent
local job, rest

function W.on()
    return F.Static.walk ~= nil and C.canUnpack()
end

-- Sheets
-- A sheet is 64 x 64 squares; pack.mjs, sheet() says what is in one.
local function grid(sheets)
    return { data = sheets, sheets = {}, n = 0, more = {}, marks = {}, highs = {}, overs = {} }
end

local function open(id)
    if continent ~= id then
        local walk = F.Static.walk[id]
        continent, carried = id, {}
        near, far = walk and grid(walk.near), walk and grid(walk.far)
        local side = (C.faction() or ""):sub(1, 1)
        for _, l in ipairs(walk and walk.links or {}) do
            local kind, whose, wait, a, ak, ab, abk, b, bk, bb, bbk, single = unpack(l)
            if whose == "" or whose == side then
                local there = { kind = KINDS[kind], wait = wait / YARDS * 10 }
                there.from, there.to = a + ak * FLOOR, b + bk * FLOOR
                there.leave, there.land = ab + abk * FLOOR, bb + bbk * FLOOR
                carried[#carried + 1] = there
                if single == 0 then
                    carried[#carried + 1] = {
                        kind = there.kind,
                        wait = there.wait,
                        from = there.to,
                        to = there.from,
                        leave = there.land,
                        land = there.leave,
                    }
                end
            end
        end
    end
    return near ~= nil
end

-- Lets go of everything unpacked.
function W.close()
    near, far, carried, continent = nil, nil, nil, nil
    W.stop()
end

local SIDES = { [0] = -WIDE, 1, WIDE, -1 }

local function unfold(level, key)
    local text = level.data[key]
    local raw = text and C.unpackText(text) or false
    level.sheets[key] = raw
    level.n = level.n + 1
    if not raw then
        return false
    end
    local base = floor(key / 64) * 64 * WIDE + key % 64 * 64
    local overs = level.overs
    local more, marks = level.more, level.marks
    local at, c, square, k = 5121, 0, nil, 0
    while at <= #raw do
        local step = byte(raw, at)
        c, at = c + step, at + 1
        if step < 255 then
            local here = base + floor(c / 64) * WIDE + c % 64
            k = here == square and k + 1 or 1
            square = here
            local id = here + k * FLOOR
            local over, mark, n = byte(raw, at, at + 2)
            marks[id] = mark
            overs[id] = (over - 128) * 2
            local list = more[id] or {}
            more[id] = list
            for i = at + 3, at + 2 + n do
                local way = byte(raw, i)
                local other = here + SIDES[floor(way / 32)] + way % 32 * FLOOR
                list[#list + 1] = other
                -- The first floor of a square does not say which others it leads to.
                if way % 32 == 0 then
                    local back = more[other] or {}
                    more[other] = back
                    back[#back + 1] = id
                end
            end
            at = at + 3 + n
        end
    end
    return raw
end

local function cell(level, x, y)
    local key = floor(y / 64) * 64 + floor(x / 64)
    local raw = level.sheets[key]
    if raw == nil then
        raw = unfold(level, key)
    end
    return raw and byte(raw, y % 64 * 64 + x % 64 + 1) or 0
end

local function markOf(level, id)
    if id >= FLOOR then
        return level.marks[id] or 0
    end
    return cell(level, id % WIDE, floor(id / WIDE))
end

-- The heights of a sheet are read only for those a way crosses.
local function highOf(level, id)
    local key = id % FLOOR
    local x, y = key % WIDE, floor(key / WIDE)
    cell(level, x, y)
    local sheet = floor(y / 64) * 64 + floor(x / 64)
    local high = level.highs[sheet]
    if not high then
        high = {}
        local raw = level.sheets[sheet]
        for i = 1, 1024 do
            local step = byte(raw, 4096 + i)
            local before = i % 32 ~= 1 and high[i - 1] or high[i - 32] or 0
            high[i] = before + (step > 127 and step - 256 or step)
        end
        level.highs[sheet] = high
    end
    return high[floor(y % 64 / 2) * 32 + floor(x % 64 / 2) + 1] * 8 + (id >= FLOOR and level.overs[id] or 0)
end

local function wet(mark)
    return mark % 32 >= 16
end

local function deep(mark)
    return mark % 16 >= 8
end

-- Where one gets to from a floor in a step: fills `out` with floors and `cost` with tenths of a square.
-- `straight` leaves out the corners.
local function ways(level, id, out, cost, straight)
    local n = 0
    if id < FLOOR then
        local x, y = id % WIDE, floor(id / WIDE)
        local cx, cy = x % 64, y % 64
        local here, e, s, w, u, se, ne, sw, nw
        local raw = cx > 0 and cx < 63 and cy > 0 and cy < 63 and level.sheets[(y - cy) + (x - cx) / 64]
        if raw then
            -- All nine squares are in one sheet, as for 94 of a hundred.
            local at = cy * 64 + cx + 1
            nw, u, ne = byte(raw, at - 65, at - 63)
            w, here, e = byte(raw, at - 1, at + 1)
            sw, s, se = byte(raw, at + 63, at + 65)
        else
            here = cell(level, x, y)
            e, s, w, u = cell(level, x + 1, y), cell(level, x, y + 1), cell(level, x - 1, y), cell(level, x, y - 1)
        end
        -- 2 in a square: no way east; 4: none south.
        local east, south = e > 0 and here % 4 < 2, s > 0 and here % 8 < 4
        local west, north = w > 0 and w % 4 < 2, u > 0 and u % 8 < 4
        if east then
            n = n + 1
            out[n], cost[n] = id + 1, e % 32 >= 16 and 10 * WET or 10
        end
        if south then
            n = n + 1
            out[n], cost[n] = id + WIDE, s % 32 >= 16 and 10 * WET or 10
        end
        if west then
            n = n + 1
            out[n], cost[n] = id - 1, w % 32 >= 16 and 10 * WET or 10
        end
        if north then
            n = n + 1
            out[n], cost[n] = id - WIDE, u % 32 >= 16 and 10 * WET or 10
        end
        if not straight then
            local t = east and south and (se or cell(level, x + 1, y + 1)) or 0
            if t > 0 and e % 8 < 4 and s % 4 < 2 then
                n = n + 1
                out[n], cost[n] = id + 1 + WIDE, t % 32 >= 16 and 14 * WET or 14
            end
            t = east and north and (ne or cell(level, x + 1, y - 1)) or 0
            if t > 0 and t % 8 < 4 and u % 4 < 2 then
                n = n + 1
                out[n], cost[n] = id + 1 - WIDE, t % 32 >= 16 and 14 * WET or 14
            end
            t = west and south and (sw or cell(level, x - 1, y + 1)) or 0
            if t > 0 and w % 8 < 4 and t % 4 < 2 then
                n = n + 1
                out[n], cost[n] = id - 1 + WIDE, t % 32 >= 16 and 14 * WET or 14
            end
            t = west and north and (nw or cell(level, x - 1, y - 1)) or 0
            if t > 0 and t % 8 < 4 and t % 4 < 2 then
                n = n + 1
                out[n], cost[n] = id - 1 - WIDE, t % 32 >= 16 and 14 * WET or 14
            end
        end
    else
        -- The floors of a neighbour are known once its sheet is open.
        local key = id % FLOOR
        local x, y = key % WIDE, floor(key / WIDE)
        for d = 0, 3 do
            local o = key + SIDES[d]
            cell(level, o % WIDE, floor(o / WIDE))
        end
        cell(level, x, y)
    end
    local list = level.more[id]
    for i = 1, list and #list or 0 do
        n = n + 1
        out[n], cost[n] = list[i], wet(markOf(level, list[i])) and 10 * WET or 10
    end
    return n
end

-- Search
local function push(heap, rank, id, f)
    local i = heap.n + 1
    heap.n = i
    while i > 1 do
        local up = floor(i / 2)
        if rank[up] <= f then
            break
        end
        heap[i], rank[i] = heap[up], rank[up]
        i = up
    end
    heap[i], rank[i] = id, f
end

local function pop(heap, rank)
    local top, f, n = heap[1], rank[1], heap.n
    local id, last = heap[n], rank[n]
    heap[n], rank[n] = nil, nil
    n = n - 1
    heap.n = n
    local i = 1
    while true do
        local down = i * 2
        if down > n then
            break
        end
        if down < n and rank[down + 1] < rank[down] then
            down = down + 1
        end
        if rank[down] >= last then
            break
        end
        heap[i], rank[i] = heap[down], rank[down]
        i = down
    end
    if n > 0 then
        heap[i], rank[i] = id, last
    end
    return top, f
end

local function between(a, b)
    a, b = a % FLOOR, b % FLOOR
    local dx, dy = abs(a % WIDE - b % WIDE), abs(floor(a / WIDE) - floor(b / WIDE))
    return 10 * (dx + dy) - 6 * min(dx, dy)
end

W.seen = 0 -- floors looked at, for the tests

-- The cheapest way from `start` to one of `ends`, guessed by the distance to `aim`. `inside` are the blocks it may
-- use. Answers the floors in order and { [place in it] = what carried the player there }.
local function search(level, start, ends, aim, inside, most)
    local heap, rank, came, cost, over, via = { n = 0 }, {}, {}, { [start] = 0 }, {}, {}
    local out, price = {}, {}
    local lifts = level == far and carried or {}
    -- What is left at best from each crossing on, so that the guess stays below the truth next to one.
    local left = {}
    for _ = 1, 3 do
        for i, l in ipairs(lifts) do
            local best = between(l.land, aim)
            for j, m in ipairs(lifts) do
                best = min(best, between(l.land, m.leave) + (left[j] or huge))
            end
            left[i] = best + l.wait / 8
        end
    end
    local aimX = aim % FLOOR % WIDE
    local aimY = floor(aim % FLOOR / WIDE)
    local function guess(id)
        local key = id % FLOOR
        local x = key % WIDE
        local dx, dy = x - aimX, (key - x) / WIDE - aimY
        dx, dy = dx < 0 and -dx or dx, dy < 0 and -dy or dy
        local d = dx < dy and 4 * dx + 10 * dy or 10 * dx + 4 * dy
        for i = 1, #lifts do
            d = min(d, between(id, lifts[i].leave) + left[i])
        end
        return d
    end
    push(heap, rank, start, guess(start))
    local done = 0
    while heap.n > 0 do
        local id = pop(heap, rank)
        if not over[id] then
            over[id] = true
            if ends[id] then
                local list, crossed = { id }, {}
                while came[id] do
                    if via[id] then
                        crossed[#list] = via[id]
                    end
                    id = came[id]
                    list[#list + 1] = id
                end
                local n, turned = #list, {}
                for i = 1, n do
                    turned[i] = list[n + 1 - i]
                end
                local at = {}
                for i, l in pairs(crossed) do
                    at[n + 1 - i] = l
                end
                W.seen = W.seen + done
                return turned, at
            end
            done = done + 1
            if most and done > most then
                break
            end
            if done % 24 == 0 then
                rest()
            end
            local here = cost[id]
            for i = 1, ways(level, id, out, price) do
                local o = out[i]
                local c, known = here + price[i], cost[o]
                if not over[o] and (not known or c < known) then
                    local key = o % FLOOR
                    if known or not inside or inside[floor(key / WIDE / 8) * WIDE + floor(key % WIDE / 8)] then
                        cost[o], came[o], via[o] = c, id, nil
                        push(heap, rank, o, c + guess(o))
                    end
                end
            end
            for i = 1, #lifts do
                local l = lifts[i]
                if l.leave == id and here + l.wait / 8 < (cost[l.land] or huge) and not over[l.land] then
                    cost[l.land], came[l.land], via[l.land] = here + l.wait / 8, id, l
                    push(heap, rank, l.land, here + l.wait / 8 + guess(l.land))
                end
            end
        end
    end
    W.seen = W.seen + done
end

-- The floors of a block by the number pack.mjs gave their part of it: { [floor] = part }.
local function parts(block)
    local left, top = block % WIDE * 8, floor(block / WIDE) * 8
    local all, of, size, out, price = {}, {}, {}, {}, {}
    for y = top, top + 7 do
        for x = left, left + 7 do
            if cell(near, x, y) > 0 then
                local id = y * WIDE + x
                repeat
                    all[#all + 1] = id
                    id = id + FLOOR
                until not near.marks[id]
            end
        end
    end
    for _, first in ipairs(all) do
        if not of[first] then
            local part = #size + 1
            local stack, n = { first }, 0
            of[first] = part
            while #stack > 0 do
                local id = table.remove(stack)
                n = n + 1
                for i = 1, ways(near, id, out, price, true) do
                    local o = out[i]
                    local x, y = o % WIDE, floor(o % FLOOR / WIDE)
                    if not of[o] and x >= left and x < left + 8 and y >= top and y < top + 8 then
                        of[o] = part
                        stack[#stack + 1] = o
                    end
                end
            end
            size[part] = { n = n, at = part }
        end
    end
    table.sort(size, function(a, b)
        return a.n ~= b.n and a.n > b.n or a.n == b.n and a.at < b.at
    end)
    local number = {}
    for i, s in ipairs(size) do
        number[s.at] = i - 1
    end
    for id, part in pairs(of) do
        of[id] = number[part]
    end
    return of
end

local function blockOf(id)
    local key = id % FLOOR
    return floor(key / WIDE / 8) * WIDE + floor(key % WIDE / 8)
end

local function partOf(id)
    local block = blockOf(id)
    return block + (parts(block)[id] or 0) * FLOOR
end

-- The floor a spot is on, or the nearest one. `want` says which of several: "in" under a roof, "ore" in a cave rather
-- than on the hill over it, because 485 of the 593 veins of 2006 at such a spot are. For a goal the floor where
-- something is known to be comes first.
local function settle(north, west, want, goal)
    local fx, fy = (MID - west) / YARDS, (MID - north) / YARDS
    local x0, y0 = floor(fx), floor(fy)
    local best, least
    for y = y0 - 6, y0 + 6 do
        for x = x0 - 6, x0 + 6 do
            local first = cell(near, x, y)
            if first > 0 then
                local d = sqrt((x + 0.5 - fx) ^ 2 + (y + 0.5 - fy) ^ 2)
                local id, k = y * WIDE + x, 0
                repeat
                    local mark = k == 0 and first or near.marks[id]
                    local off = d + k / 100
                    local inside = deep(mark) or mark % 64 >= 32
                    if goal and mark >= 64 then
                        off = off - 1.5
                    elseif want == "in" and not inside then
                        off = off + 3
                    elseif want == "ore" and not deep(mark) then
                        off = off + 0.9
                    elseif not goal and not want and inside then
                        off = off + 1
                    end
                    if not least or off < least then
                        best, least = id, off
                    end
                    id, k = id + FLOOR, k + 1
                until not near.marks[id]
            end
        end
    end
    return best
end

-- Straight lines
local function step(id, d)
    local key = id % FLOOR + SIDES[d]
    if id < FLOOR then
        local x, y = id % WIDE, floor(id / WIDE)
        local here, there = cell(near, x, y), cell(near, key % WIDE, floor(key / WIDE))
        local closed = d == 1 and here % 4 >= 2
            or d == 2 and here % 8 >= 4
            or d == 3 and there % 4 >= 2
            or d == 0 and there % 8 >= 4
        if there > 0 and not closed then
            return key
        end
    end
    for _, other in ipairs(near.more[id] or {}) do
        if other % FLOOR == key then
            return other
        end
    end
end

-- Whether one can go straight from one floor to another without wading into water on the way.
local function clear(a, b)
    local ka, kb = a % FLOOR, b % FLOOR
    local x, y, tx, ty = ka % WIDE, floor(ka / WIDE), kb % WIDE, floor(kb / WIDE)
    local dx, dy = abs(tx - x), abs(ty - y)
    local sx, sy = tx > x and 1 or 3, ty > y and 2 or 0
    local swims = wet(markOf(near, a))
    local lean, n = dx - dy, dx + dy
    while n > 0 do
        if lean > 0 or lean == 0 and dx > 0 then
            a, lean = step(a, sx), lean - 2 * dy
        else
            a, lean = step(a, sy), lean + 2 * dx
        end
        if not a or wet(markOf(near, a)) ~= swims then
            return false
        end
        n = n - 1
    end
    return a == b
end

-- What is met on the way
local CLIMB, RUN = 24, 24 -- so many yards up within so many squares is a climb

-- Marks by their place in `list`: the foot of a climb, the mouth of a cave, its way out, and water.
local function signs(list, crossed)
    local out, highs, kinds = {}, {}, {}
    for i, id in ipairs(list) do
        highs[i], kinds[i] = highOf(near, id), markOf(near, id)
        if i % 64 == 0 then
            rest()
        end
    end
    local n = #list
    local function run(from, is)
        local till = from
        while till < n and is(kinds[till + 1]) and not crossed[till + 1] do
            till = till + 1
        end
        return till
    end
    local i = 1
    while i <= n do
        if deep(kinds[i]) then
            local till = run(i, deep)
            -- A bridge or a gate is no cave.
            if till - i >= 4 or till == n then
                if i > 1 then
                    out[#out + 1] = { kind = "cave", at = i }
                end
                if till < n then
                    out[#out + 1] = { kind = "out", at = till }
                end
            end
            i = till
        elseif wet(kinds[i]) then
            local till = run(i, wet)
            if till - i >= 3 and i > 1 then
                out[#out + 1] = { kind = "swim", at = i }
            end
            i = till
        end
        i = i + 1
    end
    i = 1
    while i < n do
        local top = i
        for j = i + 1, min(n, i + RUN) do
            if crossed[j] then
                break
            elseif highs[j] - highs[i] >= CLIMB then
                top = j
                break
            end
        end
        if top > i then
            while i < top and highs[i + 1] <= highs[i] do
                i = i + 1
            end
            out[#out + 1] = { kind = "climb", at = i }
            -- To the top: until it goes down for good.
            local best = top
            while top < n and not crossed[top + 1] and highs[top + 1] > highs[best] - 16 and top - best < RUN do
                top = top + 1
                if highs[top] > highs[best] then
                    best = top
                end
            end
            i = max(best, i + 1)
        else
            i = i + 1
        end
    end
    for at, l in pairs(crossed) do
        out[#out + 1] = { kind = l.kind, at = at - 1 }
    end
    table.sort(out, function(a, b)
        return a.at < b.at
    end)
    return out
end

-- The whole way: { continent, north, west, along (yards to each corner), gap (this corner is reached by ship and the like),
-- signs = { { kind, along, north, west } } }, or nil.
local function find(q)
    if not open(q.continent) then
        return nil
    end
    if near.n > 40 then
        near = grid(near.data)
    end
    local from, to = settle(q.north, q.west, q.inside and "in"), settle(q.toNorth, q.toWest, q.want, true)
    if not from or not to then
        return nil, not from
    end
    local a, b = partOf(from), partOf(to)
    local blocks, jumps = search(far, a, { [b] = true }, b)
    if not blocks then
        return nil
    end
    local list, crossed, i, at = { from }, {}, 1, from
    while at ~= to do
        local j = i
        while j < #blocks and j - i < AHEAD and not jumps[j + 1] do
            j = j + 1
        end
        local inside = {}
        for k = i, j do
            local key = blocks[k] % FLOOR
            for dy = -WIDE, WIDE, WIDE do
                for dx = -1, 1 do
                    inside[key + dy + dx] = true
                end
            end
        end
        local jump, ends = jumps[j + 1], {}
        local aim
        if jump then
            aim = jump.from
            ends[aim] = true
        elseif j == #blocks then
            aim = to
            ends[aim] = true
        else
            local key, part = blocks[j] % FLOOR, floor(blocks[j] / FLOOR)
            aim = key % WIDE * 8 + 4 + (floor(key / WIDE) * 8 + 4) * WIDE
            for id, p in pairs(parts(key)) do
                if p == part then
                    ends[id] = true
                end
            end
        end
        local piece = search(near, at, ends, aim, inside) or search(near, at, ends, aim, nil, 20000)
        if not piece then
            return nil
        end
        for k = 2, #piece do
            list[#list + 1] = piece[k]
        end
        at, i = piece[#piece], j
        if jump then
            at, i = jump.to, j + 1
            list[#list + 1] = at
            crossed[#list] = jump
        end
        if near.n > 40 then
            near = grid(near.data)
        end
    end

    -- Corners: as far straight on as one can go.
    local function spot(id)
        local key = id % FLOOR
        return MID - (floor(key / WIDE) + 0.5) * YARDS, MID - (key % WIDE + 0.5) * YARDS
    end
    local path =
        { continent = q.continent, north = { q.north }, west = { q.west }, along = { 0 }, gap = {}, signs = {} }
    local corner, n, turns = 1, #list, { 1 }
    local function bend(k)
        local north, west = spot(list[k])
        if k == n then
            north, west = q.toNorth, q.toWest
        end
        local c = #path.north
        local long = sqrt((north - path.north[c]) ^ 2 + (west - path.west[c]) ^ 2)
        path.gap[c + 1] = crossed[k] and true or nil
        path.north[c + 1], path.west[c + 1] = north, west
        path.along[c + 1] = path.along[c] + (crossed[k] and 0 or long)
        turns[c + 1] = k
        corner = k
    end
    local k = 2
    while k <= n do
        if crossed[k] then
            if k - 1 > corner then
                bend(k - 1)
            end
            bend(k)
        elseif k - corner > 1 and (k - corner > 60 or not clear(list[corner], list[k])) then
            bend(k - 1)
            k = k - 1
        end
        if k % 16 == 0 then
            rest()
        end
        k = k + 1
    end
    if corner < n or n == 1 then
        bend(n)
    end
    path.total = path.along[#path.along]
    local c = 1
    for _, s in ipairs(signs(list, crossed)) do
        while turns[c + 1] and turns[c + 1] <= s.at do
            c = c + 1
        end
        local north, west = spot(list[s.at])
        s.north, s.west = north, west
        s.along = path.along[c] + sqrt((north - path.north[c]) ^ 2 + (west - path.west[c]) ^ 2)
        path.signs[#path.signs + 1] = s
    end
    return path
end

-- The way in hand
-- W.path is the one to W.to; W.next is its corner the player goes for and W.done the yards of it behind him.
local function start(q)
    job = { q = q }
    job.run = coroutine.create(function()
        return find(q)
    end)
    F.Engine.wakeAt(F.Engine.clock())
end

function rest()
    if debugprofilestop() >= job.deadline then
        coroutine.yield()
    end
end

function W.working()
    return job ~= nil
end

W.SLICE = 3 -- ms of a frame at most

function W.work(deadline)
    local now, began = job, debugprofilestop()
    if not now then
        return
    end
    now.deadline = min(deadline or huge, began + W.SLICE)
    local ok, path, lost = coroutine.resume(now.run)
    if ok and coroutine.status(now.run) ~= "dead" then
        return
    end
    job = nil
    if not ok then
        F.Engine.report("FarmWalk.work: " .. tostring(path))
        path = nil
    end
    local q = now.q
    if W.to ~= q.key then
        return
    end
    W.tried = { north = q.north, west = q.west, at = F.Engine.uptime() }
    -- Aboard a ship there is no floor to start from, and the way in hand still says where it lands.
    if path or not (lost and W.path) then
        W.path = path or nil
        W.at, W.next, W.done = 1, 2, 0
        W.version = W.version + 1
    end
    F.Engine.emit("farmWalk")
end

function W.stop()
    W.to, W.path, W.tried, job = nil, nil, nil, nil
    W.version = W.version + 1
end

local function off(path, i, north, west)
    local n0, w0 = path.north[i], path.west[i]
    local dn, dw = path.north[i + 1] - n0, path.west[i + 1] - w0
    local long = dn * dn + dw * dw
    local t = long > 0 and max(0, min(1, ((north - n0) * dn + (west - w0) * dw) / long)) or 0
    local en, ew = north - n0 - dn * t, west - w0 - dw * t
    return sqrt(en * en + ew * ew), t
end

-- From the player's spot on a continent to a goal there: yards left on foot, the next corner (north, west) and the
-- next thing to look out for with the yards to it. Nil while no way is known. `want` as in settle().
function W.lead(id, north, west, toNorth, toWest, want)
    if not W.on() then
        return nil
    end
    local key = string.format("%d %.0f %.0f", id, toNorth, toWest)
    if W.to ~= key then
        W.stop()
        W.to = key
    end
    local path, tried, now = W.path, W.tried, F.Engine.uptime()
    local aside, t = 0, 0
    if path then
        -- Only forwards: where a way passes itself the nearest piece may be a later one.
        local last, best = #path.north - 1, nil
        for i = max(1, W.at - 1), min(last, W.at + 3) do
            local d, along = off(path, i, north, west)
            if not path.gap[i + 1] and (not best or d < best - 1) then
                best, W.at, t = d, i, along
            end
        end
        aside = best or 0
    end
    local moved = tried and sqrt((tried.north - north) ^ 2 + (tried.west - west) ^ 2)
    if not job and not C.onTaxi() then
        if not tried or moved > OFF and now - tried.at > 2 and (not path and moved > 100 or path and aside > OFF) then
            start({
                key = key,
                continent = id,
                north = north,
                west = west,
                toNorth = toNorth,
                toWest = toWest,
                want = want,
                inside = C.indoors(),
            })
        end
    end
    if not path then
        return nil
    end
    local i = W.at + 1
    local function gone(k)
        return sqrt((path.north[k] - north) ^ 2 + (path.west[k] - west) ^ 2)
    end
    while i < #path.north and not path.gap[i + 1] and gone(i) < 6 do
        i = i + 1
    end
    local left = gone(i) + path.total - path.along[i]
    local done = path.along[W.at] + (path.along[W.at + 1] - path.along[W.at]) * t
    W.next, W.done = i, done
    local sign
    for _, s in ipairs(path.signs) do
        if s.along > done + 3 then
            sign = s
            break
        end
    end
    return left, path.north[i], path.west[i], sign, sign and sign.along - done
end
