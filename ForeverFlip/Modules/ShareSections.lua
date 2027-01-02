-- FF5: a scan as another player's addon receives it, in sections that are read and merged on their own.
-- A broken transfer loses only the sections that did not arrive, and the items players buy by the unit
-- come first, then the gear that sells. Numbers of one kind stand together (all prices, all counts),
-- because Deflate packs them best so, and prices are kept within 1%: a real house of 33,800 items takes
-- 1,275 messages, where FF4 takes 3,520. Versions before 3.8.0 cannot read it and are not sent it.
--
-- A section before it is packed: "FF3|<scope>|<time>|<items>|<bytes of each column>,...|<columns>".
-- After Deflate the byte 0, which an addon message cannot carry, is written as 1 1, and 1 as 1 2.
local F = ForeverFlip
local U = F.Util
local S = F.Share

S.SECTIONS = 5
S.SECTION = 20000 -- bytes of a section before it is packed: about 1,000 items
S.MOST_SECTIONS = 240 -- a receiver takes no more: about 150,000 items with a week of days
S.PART = 241 -- packed bytes in a message, after the 14 characters that say which ones they are

local KIND, ID, VARIANT, USUAL, LOW, UNITS, DAYS, DAY_USUAL, DAY_LOW, DAY_UNITS, DAY_SOLD =
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11
local COLUMNS = DAY_SOLD
local GEAR_THAT_SELLS, OTHER_GEAR = 2, 3
local floor = math.floor

-- A price as its number of steps of 2%, 0 for none.
local STEP = 1.02
local STEP_LOG = math.log(STEP)
local MOST_STEPS = 1500 -- 790 million gold
local function steps(price)
    local n = price and price >= 1 and floor(math.log(price) / STEP_LOG + 1.5) or 0
    return n <= MOST_STEPS and n or 0
end
local function priceOf(n)
    return n > 0 and n <= MOST_STEPS and floor(STEP ^ (n - 1) + 0.5) or nil
end

-- Differences go both ways: 0, -1, 1, -2, 2 are written as 0, 1, 2, 3, 4.
local function signed(n)
    return n >= 0 and 2 * n or -2 * n - 1
end
local function unsigned(n)
    return n % 2 == 0 and n / 2 or -(n + 1) / 2
end

local function put(section, column, n)
    local out = section[column]
    while n > 127 do
        out[#out + 1] = string.char(n % 128 + 128)
        section.bytes = section.bytes + 1
        n = floor(n / 128)
    end
    out[#out + 1] = string.char(n)
    section.bytes = section.bytes + 1
end

local function newSection()
    local section = { bytes = 0, items = 0, id = 0 }
    for column = 1, COLUMNS do
        section[column] = {}
    end
    return section
end

local byAge = {}
local function putItem(section, it, days)
    local kind, id, variant = it.key:match("^(%a):(%d+)(.*)$")
    id = tonumber(id)
    section.items = section.items + 1
    section[KIND][section.items] = kind
    section[VARIANT][section.items] = variant .. "\n"
    section.bytes = section.bytes + #variant + 2
    put(section, ID, signed(id - section.id))
    section.id = id
    local usual, units, ages = steps(it.m), it.n, 0
    put(section, USUAL, usual)
    put(section, LOW, signed(usual - steps(it.min)))
    put(section, UNITS, units)
    for _, d in ipairs(days) do
        if not byAge[d.o] then
            ages = ages + 2 ^ d.o
        end
        byAge[d.o] = d
    end
    put(section, DAYS, ages)
    for age = 0, S.HISTORY_DAYS - 1 do
        local d = byAge[age]
        if d then
            byAge[age] = nil
            local dayUsual = steps(d.m)
            put(section, DAY_USUAL, signed(dayUsual - usual))
            put(section, DAY_LOW, signed(dayUsual - steps(d.min)))
            put(section, DAY_UNITS, signed(d.n - units))
            put(section, DAY_SOLD, d.s)
            usual, units = dayUsual, d.n
        end
    end
end

local ESCAPES = { ["\0"] = "\1\1", ["\1"] = "\1\2" }
local ESCAPED = { ["\1\1"] = "\0", ["\1\2"] = "\1" }
local function packed(section, header)
    local sizes, columns = {}, {}
    for column = 1, COLUMNS do
        columns[column] = table.concat(section[column])
        sizes[column] = S.enc(#columns[column])
    end
    local out = F.Compat.deflate(
        header .. S.enc(section.items) .. "|" .. table.concat(sizes, ",") .. "|" .. table.concat(columns)
    )
    return out and (out:gsub("[%z\1]", ESCAPES))
end

-- Writes an FF3 text as sections: S.sectionsBegin, then S.sectionsSome until it returns the list, or
-- false when the client does not pack one. Nil while there is more.
function S.sectionsBegin(text)
    -- Only the header is checked: looking through the 2 MB of a large house for line breaks took 11 ms.
    local header = text:match("^FF3|[^|]+|[0-9a-z]+|")
    local scan = S.decodeBegin(header)
    scan.body = text
    return {
        scan = scan,
        header = header,
        open = {},
        ready = { {}, {}, {} },
        scratch = {},
    }
end

local function closeSection(job, rank)
    local out = packed(job.open[rank], job.header)
    job.open[rank] = nil
    table.insert(job.ready[rank], out)
    return out ~= nil
end

function S.sectionsSome(job, done)
    local items = job.scan.snap.items
    repeat
        local ended = S.decodeSome(job.scan, nil, 1)
        local it = items[1]
        if it then
            items[1] = nil
            local days = S.dayRecords(it.historyText, false, false, nil, job.scratch)
            local rank = 1
            if it.key:sub(1, 2) == "g:" then
                rank = #days >= 3 and GEAR_THAT_SELLS or OTHER_GEAR
                for _, d in ipairs(days) do
                    rank = d.s > 0 and GEAR_THAT_SELLS or rank
                end
            end
            local section = job.open[rank] or newSection()
            job.open[rank] = section
            putItem(section, it, days)
            if section.bytes >= S.SECTION and not closeSection(job, rank) then
                return false
            end
        end
        if ended then
            local out = {}
            for rank, list in ipairs(job.ready) do
                if job.open[rank] and not closeSection(job, rank) then
                    return false
                end
                -- Past the most a receiver takes, the gear that hardly sells stays out: it comes last.
                for _, section in ipairs(list) do
                    if #out < S.MOST_SECTIONS then
                        out[#out + 1] = section
                    end
                end
            end
            return out
        end
    until done and done()
    return nil
end

-- Reads one section: S.sectionBegin, or nil when it is not one, then S.sectionSome until it returns true
-- (the items are in ctx.snap) or false for a damaged one. Nil while there is more.
function S.sectionBegin(data)
    local text = F.Compat.inflate((data:gsub("\1[\1\2]", ESCAPED)))
    if not text then
        return nil
    end
    local header, items, sizes, pos = text:match("^(FF3|[^|]+|[0-9a-z]+|)([0-9a-z]+)|([0-9a-z,]+)|()")
    local scan = header and S.decodeBegin(header)
    if not scan then
        return nil
    end
    local ctx = { snap = scan.snap, text = text, left = S.dec(items), id = 0, from = {}, to = {} }
    for size in sizes:gmatch("[^,]+") do
        if #ctx.to == COLUMNS then
            return nil
        end
        ctx.from[#ctx.from + 1] = pos
        pos = pos + S.dec(size)
        ctx.to[#ctx.to + 1] = pos - 1
    end
    return ctx.left > 0 and #ctx.to == COLUMNS and pos == #text + 1 and ctx or nil
end

local function take(ctx, column)
    local pos, n, scale = ctx.from[column], 0, 1
    repeat
        local byte = pos <= ctx.to[column] and scale < 2 ^ 49 and ctx.text:byte(pos)
        if not byte then
            ctx.damaged = true
            return 0
        end
        n, scale, pos = n + byte % 128 * scale, scale * 128, pos + 1
    until byte < 128
    ctx.from[column] = pos
    return n
end

local function takeItem(ctx)
    local start = ctx.from[VARIANT]
    local stop = ctx.text:find("\n", start, true)
    if not stop or stop > ctx.to[VARIANT] or ctx.from[KIND] > ctx.to[KIND] then
        ctx.damaged = true
        return
    end
    local kind = ctx.text:sub(ctx.from[KIND], ctx.from[KIND])
    ctx.from[KIND], ctx.from[VARIANT] = ctx.from[KIND] + 1, stop + 1
    ctx.id = ctx.id + unsigned(take(ctx, ID))
    local key = kind .. ":" .. string.format("%d", ctx.id) .. ctx.text:sub(start, stop - 1)
    local usual, days = take(ctx, USUAL), {}
    local low, units = usual - unsigned(take(ctx, LOW)), take(ctx, UNITS)
    local it = { key = key, m = priceOf(usual) or 0, min = priceOf(low) or 0, n = units, days = days }
    local ages = take(ctx, DAYS)
    for age = 0, S.HISTORY_DAYS - 1 do
        if ages % 2 == 1 then
            usual = usual + unsigned(take(ctx, DAY_USUAL))
            low = usual - unsigned(take(ctx, DAY_LOW))
            units = units + unsigned(take(ctx, DAY_UNITS))
            days[#days + 1] = { o = age, m = priceOf(usual), min = priceOf(low), n = units, s = take(ctx, DAY_SOLD) }
        end
        ages = floor(ages / 2)
    end
    if not ctx.damaged and S.canonical(key) then
        it.key = U.currentKey(key)
        table.insert(ctx.snap.items, it)
    end
end

function S.sectionSome(ctx, done)
    while ctx.left > 0 do
        ctx.left = ctx.left - 1
        takeItem(ctx)
        if ctx.damaged then
            return false
        end
        if done and done() then
            return nil
        end
    end
    -- An understated item count would mark a partial scan complete and block a retry.
    for column = 1, COLUMNS do
        if ctx.from[column] ~= ctx.to[column] + 1 then
            return false
        end
    end
    return true
end
