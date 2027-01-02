-- Places of ore, herbs and enemies, the stops they make and the loop through them. No game call in here:
-- tools/make_places.py runs the same code to work out the loops before a release.
local F = ForeverFlip
local R = {}
F.FarmRoute = R

local floor, sqrt, min, max, huge = math.floor, math.sqrt, math.min, math.max, math.huge
local byte, char = string.byte, string.char

R.JOIN = 100 -- yards: places this near to each other are one stop
R.DOT = 30 -- yards: places this near are one dot on a zoomed map
R.LEAST = 3 -- a loop keeps this many stops
R.FULL = 8099 -- the largest number two digits hold

-- 90 digits from "#" on, without the backslash and the bar: the texts stand in Lua files and in chat messages.
local DIGIT, CHAR = {}, {}
do
    local n = 0
    for c = 35, 126 do
        if c ~= 92 and c ~= 124 then
            DIGIT[c], CHAR[n] = n, char(c)
            n = n + 1
        end
    end
end

function R.pack1(n)
    return CHAR[max(0, min(89, floor(n + 0.5)))]
end

function R.pack2(n)
    n = max(0, min(R.FULL, floor(n + 0.5)))
    return CHAR[floor(n / 90)] .. CHAR[n % 90]
end

function R.read1(text, at)
    return DIGIT[byte(text, at) or 0]
end

function R.read2(text, at)
    local a, b = byte(text, at, at + 1)
    a, b = DIGIT[a or 0], DIGIT[b or 0]
    return a and b and a * 90 + b or nil
end

-- A number of four digits, as long as a spot: that of a merchant on a route.
function R.pack4(n)
    return R.pack2(floor(n / (R.FULL + 1))) .. R.pack2(n % (R.FULL + 1))
end

function R.read4(text, i)
    return R.read2(text, i) * (R.FULL + 1) + R.read2(text, i + 2)
end

-- A spot is a place on a map in four characters: x and y as shares of the map.
function R.spot(x, y)
    return R.pack2(x * R.FULL) .. R.pack2(y * R.FULL)
end

function R.unspot(text, at)
    at = at or 1
    local x, y = R.read2(text, at), R.read2(text, at + 2)
    if x and y then
        return x / R.FULL, y / R.FULL
    end
end

-- Places: { n =, x = {}, y = {}, k = {} } in yards from the map's top left corner; k is the number of the kind.
function R.places(text, wide, high)
    local p = { n = 0, x = {}, y = {}, k = {} }
    for at = 1, #(text or ""), 5 do
        local x, y = R.unspot(text, at)
        local k = R.read1(text, at + 4)
        if x and k then
            local n = p.n + 1
            p.n, p.x[n], p.y[n], p.k[n] = n, x * wide, y * high, k
        end
    end
    return p
end

function R.packPlaces(p, wide, high)
    local out = {}
    for i = 1, p.n do
        out[i] = R.spot(p.x[i] / wide, p.y[i] / high) .. R.pack1(p.k[i])
    end
    return table.concat(out)
end

local function dist(a, b)
    local x, y = a.x - b.x, a.y - b.y
    return sqrt(x * x + y * y)
end
R.dist = dist

-- Joins places into stops. want(kind) says which places count. A grid keeps it from comparing every place with
-- every stop: the thickest zone has thousands of places. With `keep` a stop remembers which places it is made of.
function R.stops(p, want, near, keep)
    near = near or R.JOIN
    local stops, grid, last, reach = {}, {}, {}, near * near
    for i = 1, p.n do
        if not want or want(p.k[i], i) then
            local x, y = p.x[i], p.y[i]
            local cx, cy = floor(x / near), floor(y / near)
            local hit, best = nil, reach
            for gx = cx - 1, cx + 1 do
                for gy = cy - 1, cy + 1 do
                    local s = grid[gx * 4096 + gy]
                    while s do
                        local dx, dy = s.x - x, s.y - y
                        local d = dx * dx + dy * dy
                        if d <= best then
                            hit, best = s, d
                        end
                        s = s.beside
                    end
                end
            end
            if hit then
                hit.n = hit.n + 1
                if keep then
                    hit.of[hit.n] = i
                end
            else
                local s = { x = x, y = y, n = 1, of = keep and { i } or nil }
                stops[#stops + 1] = s
                -- The stops of a cell are a chain, so that a cell needs no table of its own.
                local key = cx * 4096 + cy
                local before = last[key]
                if before then
                    before.beside = s
                else
                    grid[key] = s
                end
                last[key] = s
            end
        end
    end
    return stops
end

-- Which materials were put down within `near` yards of a spot: near.put(x, y, id), near.has(x, y, id).
function R.near(near)
    local cells, reach = {}, near * near
    local out = {}
    function out.put(x, y, id)
        local key = floor(x / near) * 4096 + floor(y / near)
        local cell = cells[key] or {}
        cells[key] = cell
        local n = #cell
        cell[n + 1], cell[n + 2], cell[n + 3] = x, y, id
    end
    function out.has(x, y, id)
        local cx, cy = floor(x / near), floor(y / near)
        for gx = cx - 1, cx + 1 do
            for gy = cy - 1, cy + 1 do
                local cell = cells[gx * 4096 + gy]
                for c = 1, cell and #cell or 0, 3 do
                    local dx, dy = cell[c] - x, cell[c + 1] - y
                    if cell[c + 2] == id and dx * dx + dy * dy <= reach then
                        return true
                    end
                end
            end
        end
        return false
    end
    return out
end

local function closest(list, x, y, best, far)
    for i = 1, #list do
        local dx, dy = list[i].x - x, list[i].y - y
        local d = dx * dx + dy * dy
        if d < far then
            best, far = list[i], d
        end
    end
    return best, far
end

-- near(x, y) gives the place nearest to a spot within R.JOIN yards, put(place) adds one. A zone has a thousand places
-- and a loop asks for each of its stops, so only the cells round the spot are looked at.
function R.grid(places)
    local cells, size, none = {}, R.JOIN, {}
    local function put(p)
        local key = floor(p.x / size) * 4096 + floor(p.y / size)
        local cell = cells[key] or {}
        cells[key] = cell
        cell[#cell + 1] = p
    end
    for _, p in ipairs(places) do
        put(p)
    end
    return function(x, y)
        local cx, cy, best, far = floor(x / size), floor(y / size), nil, size * size + 1e-6
        for gx = cx - 1, cx + 1 do
            for gy = cy - 1, cy + 1 do
                best, far = closest(cells[gx * 4096 + gy] or none, x, y, best, far)
            end
        end
        return best
    end,
        put
end

-- The same however far away it is.
function R.nearest(places)
    local near = R.grid(places)
    return function(x, y)
        return near(x, y) or (closest(places, x, y, nil, huge))
    end
end

function R.length(way)
    local sum, n = 0, #way
    if n < 2 then
        return 0
    end
    for i = 1, n do
        sum = sum + dist(way[i], way[i % n + 1])
    end
    return sum
end

local function flip(way, i, j)
    while i < j do
        way[i], way[j] = way[j], way[i]
        i, j = i + 1, j - 1
    end
end

-- The loop: the nearest stop first, then crossings taken out until none is left. rest() is called between pieces
-- of work, so the game can spread it over frames.
function R.loop(stops, rest)
    local way, left = {}, {}
    for i = 1, #stops do
        left[i] = stops[i]
    end
    if #left == 0 then
        return way
    end
    way[1] = table.remove(left, 1)
    while #left > 0 do
        local last, best, at = way[#way], huge, 1
        for i = 1, #left do
            local dx, dy = left[i].x - last.x, left[i].y - last.y
            local d = dx * dx + dy * dy
            if d < best then
                best, at = d, i
            end
        end
        way[#way + 1] = left[at]
        left[at] = left[#left]
        left[#left] = nil
        if rest then
            rest(#left)
        end
    end
    local n = #way
    local better, rounds = n > 3, 0
    local xs, ys, long = {}, {}, {}
    while better and rounds < 60 do
        better, rounds = false, rounds + 1
        -- Two roads that cross are swapped. The roads are measured once, and again where a swap moved them.
        for i = 1, n do
            xs[i], ys[i], long[i] = way[i].x, way[i].y, dist(way[i], way[i % n + 1])
        end
        for i = 1, n - 1 do
            local ax, ay, ab = xs[i], ys[i], long[i]
            for j = i + 2, n - (i == 1 and 1 or 0) do
                local dx, dy = ax - xs[j], ay - ys[j]
                local old = ab + long[j]
                local d2 = dx * dx + dy * dy
                if d2 < old * old and sqrt(d2) + dist(way[i + 1], way[j % n + 1]) < old - 1e-6 then
                    flip(way, i + 1, j)
                    for k = i, j do
                        xs[k], ys[k], long[k] = way[k].x, way[k].y, dist(way[k], way[k % n + 1])
                    end
                    better, ab = true, long[i]
                end
            end
            if rest then
                rest(n - i)
            end
        end
        -- A stop that costs less between two others is moved there.
        for i = 1, n do
            local s, before, after = way[i], way[(i - 2) % n + 1], way[i % n + 1]
            local gain = dist(before, s) + dist(s, after) - dist(before, after)
            if gain > 1 then
                local best, at = gain - 1e-6, nil
                local a = way[1]
                local as = dist(a, s)
                for j = 1, n do
                    local b = way[j % n + 1]
                    local sb = dist(s, b)
                    if a ~= s and b ~= s then
                        local cost = as + sb - dist(a, b)
                        if cost < best then
                            best, at = cost, a
                        end
                    end
                    a, as = b, sb
                end
                if at then
                    table.remove(way, i)
                    for j = 1, #way do
                        if way[j] == at then
                            table.insert(way, j + 1, s)
                            break
                        end
                    end
                    better = true
                end
            end
            if rest then
                rest(n)
            end
        end
    end
    return way
end

-- Ranks the stops of a finished loop by the order in which they are dropped when time is short: the longest way
-- for the fewest places goes first. s.r = 1 stays to the end.
function R.rank(way, rest)
    local n = #way
    if n == 0 then
        return way
    end
    local before, after, cost = {}, {}, {}
    local function price(i)
        local s, a, b = way[i], way[before[i]], way[after[i]]
        return (dist(a, s) + dist(s, b) - dist(a, b)) / s.n
    end
    for i = 1, n do
        before[i], after[i] = (i - 2) % n + 1, i % n + 1
    end
    for i = 1, n do
        cost[i] = price(i)
    end
    for rank = n, 2, -1 do
        local worst, at = -1, nil
        for i = 1, n do
            local c = cost[i]
            if c and c > worst then
                worst, at = c, i
            end
        end
        way[at].r, cost[at] = rank, nil
        local a, b = before[at], after[at]
        after[a], before[b] = b, a
        if rank > 2 then
            cost[a], cost[b] = price(a), price(b)
        end
        if rest then
            rest(n)
        end
    end
    for i = 1, n do
        if cost[i] then
            way[i].r = 1
        end
    end
    return way
end

function R.packLoop(way, wide, high)
    local out = {}
    for i, s in ipairs(way) do
        out[i] = R.spot(s.x / wide, s.y / high) .. R.pack1(s.n) .. R.pack2(s.r)
    end
    return table.concat(out)
end

function R.unpackLoop(text, wide, high)
    local way = {}
    for at = 1, #(text or ""), 7 do
        local x, y = R.unspot(text, at)
        local n, r = R.read1(text, at + 4), R.read2(text, at + 5)
        if x and n and r then
            way[#way + 1] = { x = x * wide, y = y * high, n = n, r = r }
        end
    end
    return way
end

-- One lap through the stops ranked 1 to k, in the order of the loop.
local function lap(way, k)
    local first, last, sum, places, n = nil, nil, 0, 0, 0
    for i = 1, #way do
        local s = way[i]
        if s.r <= k then
            if last then
                sum = sum + dist(last, s)
            else
                first = s
            end
            last, places, n = s, places + s.n, n + 1
        end
    end
    return (n > 1 and sum + dist(last, first) or 0), n, places
end

-- As many stops as fit into `most` yards. The ranks may have holes: a stop can be left out by the player.
function R.pick(way, most)
    local top = 0
    for i = 1, #way do
        top = max(top, way[i].r)
    end
    local lo, hi = 1, top
    while lo < hi do
        local mid = floor((lo + hi + 1) / 2)
        if lap(way, mid) <= most then
            lo = mid
        else
            hi = mid - 1
        end
    end
    local out = {}
    local _, n = lap(way, lo)
    while n < R.LEAST and lo < top do
        lo = lo + 1
        _, n = lap(way, lo)
    end
    for i = 1, #way do
        if way[i].r <= lo then
            out[#out + 1] = way[i]
        end
    end
    local length, _, places = lap(way, lo)
    return out, length, places
end

-- The `most` stops that stay longest when a loop is cut, in its order.
function R.most(way, most)
    if #way <= most then
        return way
    end
    local ranks, out = {}, {}
    for i, s in ipairs(way) do
        ranks[i] = s.r
    end
    table.sort(ranks)
    for _, s in ipairs(way) do
        if s.r <= (ranks[most] or 0) then
            out[#out + 1] = s
        end
    end
    return out
end

-- Where a new stop makes the loop longest by the least; returns the added yards and the position after which it goes.
function R.where(way, s)
    local n = #way
    if n == 0 then
        return 0, 0
    elseif n == 1 then
        return 2 * dist(way[1], s), 1
    end
    local best, at = huge, 0
    for i = 1, n do
        local a, b = way[i], way[i % n + 1]
        local cost = dist(a, s) + dist(s, b) - dist(a, b)
        if cost < best then
            best, at = cost, i
        end
    end
    return best, at
end

-- A place found by the player joins the stop beside it, or becomes a stop of its own.
function R.add(way, x, y, near)
    near = near or R.JOIN
    local spot = { x = x, y = y, n = 1 }
    for i = 1, #way do
        if dist(way[i], spot) <= near then
            way[i].n = way[i].n + 1
            return way[i], false
        end
    end
    local top = 0
    for i = 1, #way do
        top = max(top, way[i].r or 0)
    end
    -- Found by the player, so it is dropped last but one: everything ranked behind it moves on by one.
    spot.r = min(2, top + 1)
    for i = 1, #way do
        if way[i].r and way[i].r >= spot.r then
            way[i].r = way[i].r + 1
        end
    end
    local _, at = R.where(way, spot)
    table.insert(way, at + 1, spot)
    return spot, true
end

-- The same for a list of finds. Nearly all of them lie at stops the loop has.
function R.addAll(way, places)
    local near, put = R.grid(way)
    for _, p in ipairs(places) do
        local stop = near(p.x, p.y)
        if stop then
            stop.n = stop.n + 1
        else
            put((R.add(way, p.x, p.y)))
        end
    end
end

-- The loop turned so that it starts at the stop nearest to the player, in the direction that leaves them nearer.
function R.from(way, x, y)
    local n, me = #way, { x = x, y = y }
    if n < 2 then
        return way
    end
    local best, at = huge, 1
    for i = 1, n do
        local d = dist(way[i], me)
        if d < best then
            best, at = d, i
        end
    end
    local next, prev = way[at % n + 1], way[(at - 2) % n + 1]
    local step = dist(me, prev) < dist(me, next) and -1 or 1
    local out = {}
    for i = 0, n - 1 do
        out[i + 1] = way[(at - 1 + i * step) % n + 1]
    end
    return out
end

-- Dots for a zoomed map: places within 30 yards of each other are one.
function R.dots(p, want, near)
    return R.stops(p, want, near or R.DOT)
end

-- A trip through a few stops, each with one or more places to do it (several merchants sell the same item): the
-- order and the choice with the shortest way from `start`. Tried in full up to six stops; beyond that the nearest
-- one goes first.
function R.trip(start, stops)
    local n = #stops
    local best, bestWay = huge, nil
    local used, way = {}, {}
    local function go(from, sum, depth)
        if sum >= best then
            return
        end
        if depth > n then
            best, bestWay = sum, {}
            for i = 1, n do
                bestWay[i] = way[i]
            end
            return
        end
        for i = 1, n do
            if not used[i] then
                used[i] = true
                for _, at in ipairs(stops[i].at) do
                    way[depth] = { stop = stops[i], at = at }
                    go(at, sum + dist(from, at), depth + 1)
                end
                used[i] = nil
            end
        end
    end
    if n <= 6 then
        go(start, 0, 1)
        return bestWay or {}, bestWay and best or 0
    end
    local out, sum, from = {}, 0, start
    for depth = 1, n do
        local near, pick, place = huge, nil, nil
        for i = 1, n do
            if not used[i] then
                for _, at in ipairs(stops[i].at) do
                    local d = dist(from, at)
                    if d < near then
                        near, pick, place = d, i, at
                    end
                end
            end
        end
        used[pick] = true
        out[depth] = { stop = stops[pick], at = place }
        sum, from = sum + near, place
    end
    return out, sum
end
