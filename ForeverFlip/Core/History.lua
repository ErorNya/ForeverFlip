-- The price history as it is held and saved: daily records packed into strings, cold, warm and frozen
-- fields, a house's saved chunks and the census of them all. The rest of the saved data (defaults,
-- migrations, journal, lots) is Core/Data.lua; both add to F.Data, and this file loads after it.
local F = ForeverFlip
local U = F.Util
local D = F.Data
local find, sub = string.find, string.sub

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
    if v % 1 == 0 and v > -1e14 and v < 1e14 then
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
    -- What U.finite asks, without a call for every field: a scan writes some 2 million of them.
    local out, n, keys, hidden = buffer, 1, D.DAY_KEYS, issecretvalue
    out[1] = prefix or D.DZ_VERSION .. ":"
    local rows = #days
    for i = prefix and rows or 1, rows do
        local d = days[i]
        local last = 0
        if type(d) == "table" and getmetatable(d) == nil then
            for k, v in pairs(d) do
                local at = DAY_INDEX[k]
                if not at or type(v) ~= "number" or hidden and hidden(v) or v - v ~= 0 then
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
            local v = d[keys[j]]
            if v ~= nil then
                n = n + 1
                -- table.concat spells a whole number as tostring does.
                if v % 1 == 0 and v >= 100 and v < 1e14 then
                    out[n] = v
                else
                    out[n] = exact[v] or encodeNumber(v, precise, n)
                end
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
            if k == "confirmedUnits" and v.pairs and v.lots then
                k = F.Release38.counterKey()
            end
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
    F.Release38.sales(fields.sales)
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
-- the other tables only the field asked for is decoded (D.coldPlace).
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
    .. "}s2:hp{s2:at"
    .. NUMBER
    .. "s1:n"
    .. NUMBER
    .. "s1:fs[0-9]+:([0-9A-Za-z.]+)}()"
local SITE_SALES = "^s9:community{s2:at" .. NUMBER .. "s1:h" .. NUMBER .. "s1:s" .. NUMBER .. "}()"

-- What the head of `text` holds, into `out`: its numbers as text, and where the rest begins.
local function siteHead(text, out)
    local at, hours, m, min, n, perDay, seen, days, factors, rest = text:match(SITE_HEAD)
    out.head = rest ~= nil
    if not rest then
        return false
    end
    out.siteAt, out.hours, out.m, out.min, out.units, out.perDay = at, hours, m, min, n, perDay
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
local function headText(at, hours, m, min, n, perDay, seen, days, factors, soldAt, soldHours, sold)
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
        or fieldCount(shared) ~= 7
        or fieldCount(hp) ~= 3
        or type(hp.f) ~= "string"
        or not find(hp.f, "^[0-9A-Za-z.]+$")
        or community ~= nil and (type(community) ~= "table" or fieldCount(community) ~= 3)
    then
        return nil
    end
    local at, hours, m = headNumber(shared.at), headNumber(shared.hours), headNumber(shared.m)
    local min, n, perDay = headNumber(shared.min), headNumber(shared.n), headNumber(shared.perDay)
    local seen, days = headNumber(hp.at), headNumber(hp.n)
    if not (at and hours and m and min and n and perDay and seen and days) then
        return nil
    end
    local soldAt, soldHours, sold
    if community then
        soldAt, soldHours, sold = headNumber(community.at), headNumber(community.h), headNumber(community.s)
        if not (soldAt and soldHours and sold) then
            return nil
        end
    end
    return headText(at, hours, m, min, n, perDay, seen, days, hp.f, soldAt, soldHours, sold)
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
            if k == "sales" then
                F.Release38.sales(value)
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
    local perDay, hours = headNumber(forecast.perDay), headNumber(forecast.hours)
    local counted = headNumber(profile.n)
    if not (seen and price and low and units and perDay and hours and counted) then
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
    local head = headText(seen, hours, price, low, units, perDay, seen, counted, profile.f, soldAt, soldHours, sold)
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

-- What Market.dailySales adds up over the daily rows, read from the packed text without a table for each
-- row: units sold on the days `first` to `today`, those days, the last of them and the first day kept.
-- Nil when the rows are open, or hold anything but plain numbers above zero: the caller then reads h.days.
local SOLD_ROW = "^" .. ("([%d%.]*),?"):rep(12) .. "([%d%.]*);?()"
function D.soldDays(h, first, today, site)
    h = readingDepth > 0 and type(h) == "table" and D.plainRecord(h)
    if not h or getmetatable(h) ~= D.HISTORY_MT or rawget(h, "days") ~= nil then
        return nil
    end
    local s = scratchOf(h)
    local text = s.days == nil and packedField(h, "dz")
    local colon = type(text) == "string" and find(text, ":", 1, true)
    if not colon or sub(text, 1, colon - 1) ~= D.DZ_VERSION then
        return nil
    end
    local pos, size = colon + 1, #text
    local units, covered, last, oldest = 0, 0, nil, nil
    while pos <= size do
        local _, _, d, m, min, _, own, _, cm, cmin, lm, _, ls, cs, flag, stop = find(text, SOLD_ROW, pos)
        if not stop or stop <= size and byte(text, stop - 1) ~= 59 then
            return nil
        end
        local day = asNumber(d)
        if not day then
            return nil
        end
        oldest = oldest or day
        if day >= first and day <= today then
            -- As U.dayShared and U.dayLm read the sources of a row.
            local shared = cm ~= "" or cmin ~= "" or flag == "1" or flag == "3"
            local sold
            if site then
                sold = shared and (ls ~= "" and (cs == "" and "0" or cs) or own == "" and "0" or own)
            elseif ls ~= "" then
                sold = ls
            elseif not shared and own ~= "" then
                sold = own
            elseif lm ~= "" or (flag == "2" or flag == "3") and (m ~= "" or min ~= "") then
                sold = "0"
            end
            if sold then
                sold = asNumber(sold)
                if not sold then
                    return nil
                end
                if sold >= 0 then
                    units, covered, last = units + sold, covered + 1, day
                end
            end
        end
        pos = stop
    end
    counted(s)
    return units, covered, last, oldest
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

-- Where the value of field `k` starts in the packed text of `h`, or nil. The places passed on the way are
-- kept with the scratch copy: one sale chance asks for four of these fields, and each look walked the
-- text from its start (D.decodeField).
function D.coldPlace(s, text, k)
    if not s.places or s.coldText ~= text then
        local colon = type(text) == "string" and find(text, ":", 1, true)
        local good = colon and sub(text, 1, colon - 1) == D.Z_VERSION and byte(text, colon + 1) == 123
        s.coldText, s.places, s.walk = text, {}, good and colon + 2 or nil
    end
    local places, i = s.places, s.walk
    while not places[k] and i and byte(text, i) ~= 125 do
        local name, at = decodeValue(text, i)
        i = name ~= nil and skipValue(text, at) or nil
        if name ~= nil and not places[name] then
            places[name] = at
        end
        s.walk = i
    end
    return places[k]
end

local absent = {}
local function readCold(h, k)
    local s = scratchOf(h)
    local v = s.cold[k]
    if v == nil then
        local text = packedField(h, "z")
        local at = D.coldPlace(s, text, k)
        if at then
            v = decodeValue(text, at)
        end
        if k == "sales" then
            F.Release38.sales(v)
        end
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
    if h.sales then
        F.Release38.sales(h.sales)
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

-- 1 for commodities, 2 for plain items, 3 for gear and the rest.
local function kindOf(key)
    local kind = sub(key, 1, 2)
    return kind == "c:" and 1 or kind == "i:" and 2 or 3
end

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

-- Records too few and too short for a string of their own.
local function tooFew(count, bytes)
    return count < D.SEAL_MIN and bytes < D.CHUNK_BYTES / 8
end

local function waitsIn(c, h, at)
    return D.unread(h) and rawget(h, 1) == c.id * CHUNK_ROOM + at and next(h, 1) == nil
end

-- The records of `c` nobody read yet: their keys, where each starts in the text and how long it is,
-- all their bytes, and whether they are the whole chunk.
local function waitingRecords(c, history)
    local keys, starts, sizes, size = {}, {}, {}, 0
    local at, whole = c.first, true
    for key, bytes in string.gmatch((D.decodeNamed(c.saved, c.index)), "([^\n]*)\n([0-9]+)\n") do
        bytes = tonumber(bytes)
        if waitsIn(c, history[key], at) then
            local n = #keys + 1
            keys[n], starts[n], sizes[n], size = key, at, bytes, size + bytes
        else
            whole = false
        end
        at = at + bytes
    end
    return keys, starts, sizes, size, whole
end

-- Whether every record of `c` still waits under its own key; the keys are added to `keys` then.
local function intact(c, history, keys)
    local at, from = c.id * CHUNK_ROOM + c.first, #keys
    local n = from
    for key, bytes in string.gmatch((D.decodeNamed(c.saved, c.index)), "([^\n]*)\n([0-9]+)\n") do
        local h = history[key]
        if getmetatable(h) ~= UNREAD or rawget(h, 1) ~= at then
            for i = n, from + 1, -1 do
                keys[i] = nil
            end
            return false
        end
        n, at = n + 1, at + tonumber(bytes)
        keys[n] = key
    end
    return true
end

-- The records of `c` that were never read, back into the save. A chunk nobody touched goes in as
-- the string it came from, one that lost records is written again from the text of the others, and
-- few left are read, to join the new chunks. `moved`: the keys the returned string holds.
local function carryChunk(c, history, moved)
    local keys, starts, sizes, size, whole = waitingRecords(c, history)
    local text = not whole and chunkText(c)
    local few = text and #keys < D.CHUNK_ITEMS / 4 and tooFew(#keys, size)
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

-- The records the next visit to the auction house reads first: of the deals, the reviews and the
-- sniper's list of the saved scan. Spread over the house they made it unpack all 165 strings of one,
-- 132 ms as the auction house opened. They are saved in a string of their own.
local function firstKeys(m)
    local keys, last = {}, type(m.last) == "table" and m.last or {}
    local function add(key)
        if type(key) == "string" and type(m.history[key]) == "table" then
            keys[key] = true
        end
    end
    for _, g in pairs(type(last.deals) == "table" and last.deals or {}) do
        add(type(g) == "table" and g.key)
    end
    for _, key in pairs(type(last.hot) == "table" and last.hot or {}) do
        add(key)
    end
    for _, rows in pairs(type(last.reviews) == "table" and last.reviews or {}) do
        for key in pairs(type(rows) == "table" and rows or {}) do
            add(key)
        end
    end
    return keys
end

-- Those of them still unread among other records are read, to be written together. A chunk that is
-- mostly theirs and lost none stays as it is.
local function gatherFirst(history, first)
    local inChunk = {}
    for key in pairs(first) do
        local c = D.unread(history[key]) and chunkOf(history[key])
        if c then
            inChunk[c] = (inChunk[c] or 0) + 1
        end
    end
    for key in pairs(first) do
        local c = D.unread(history[key]) and chunkOf(history[key])
        if c and (c.left < c.total or inChunk[c] < c.left / 2) then
            readRecord(history[key])
        end
    end
end

local function chunkMarket(m, done)
    local history = m.history
    local first = firstKeys(m)
    gatherFirst(history, first)
    local waiting, known = {}, {}
    local total, warm = 0, 0
    for _, h in pairs(history) do
        total = total + 1
        if getmetatable(h) == UNREAD then
            local c = chunkOf(h)
            if c then
                waiting[c] = (waiting[c] or 0) + (next(h, 1) == nil and 1 or 0)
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
    local whole, wholeKeys = {}, {}
    for c, unread in pairs(waiting) do
        done[c] = true
        if unread == c.count and not c.bad and intact(c, history, wholeKeys) then
            whole[c], out[#out + 1] = true, c.saved
        else
            local list = c.bad and last or out
            list[#list + 1] = carryChunk(c, history, moved)
        end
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
    -- After the first keys commodities, then plain items, then gear: the estimates ask about all of
    -- one kind, and then only its strings are unpacked.
    local kinds = { {}, {}, {}, {} }
    for key, h in pairs(history) do
        -- A key the index cannot hold leaves its record in the file as a table.
        if
            type(h) == "table"
            and not (getmetatable(h) == UNREAD and whole[chunkOf(h) or 0])
            and not carried[key]
            and type(key) == "string"
            and not find(key, "\n", 1, true)
        then
            local list = kinds[first[key] and 1 or 1 + kindOf(key)]
            list[#list + 1] = key
        end
    end
    for i, keys in ipairs(kinds) do
        if i == 2 and #parts > 0 then
            flush()
        end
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
    for _, keys in ipairs({ moved, wholeKeys }) do
        for _, key in ipairs(keys) do
            history[key] = nil
        end
    end
    m.hz3 = out[1] and out or nil
    return #moved + #wholeKeys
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

-- The strings written in one session share their letters: one table of them serves all, and the text of
-- the last string's is looked for first.
local chunkBooks, lastSpelling = setmetatable({}, { __mode = "v" }), ""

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
    local spelling = lastSpelling
    if sub(saved, i, i + #spelling - 1) == spelling and spelling ~= "" then
        i = i + #spelling
    else
        i = byte(saved, i) == 123 and skipValue(saved, i)
        spelling = i and sub(saved, c.names1, i - 1)
    end
    c.names = spelling and (chunkBooks[spelling] or chunkNames(saved, c.names1))
    if not c.names then
        return nil
    end
    c.names2, chunkBooks[spelling], lastSpelling = i - 1, c.names, spelling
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
    c.total, c.count = c.left, n
    if c.left == 0 then
        chunks[c.id] = nil
    end
    return n
end

-- Sealed while idle
-- Every record in use since the login was written into the save by the logout: 1.4 seconds of a
-- /reload after a full scan. An idle record goes into a string of m.hz3 while the game runs instead,
-- with others of its kind, and is unread again (D.repackStep). The logout then writes only what was
-- read since. These strings are short: one record read out of a string means the logout writes the
-- rest of it again. As at a logout, the numbers keep the file's four digits.
D.SEAL_ITEMS = 125
-- Fewer records than this get no string of their own, unless they are long ones.
D.SEAL_MIN = 32
D.historyStats.sealed, D.historyStats.moved = 0, 0

function D.canSeal()
    return D.PACK_SAVE and F.Compat.canCompress() and F.Compat.canUnpack()
end

-- A string of hz3 as a login lists it: the unread records by key, or nil when it is not whole.
local function listAside(m, saved, count)
    local aside = { history = {} }
    if listChunk(aside, saved) ~= count then
        return nil
    end
    local _, any = next(aside.history)
    chunkOf(any).market = m
    -- In front of the older strings: of an item met twice the first record wins, should this session
    -- end without its logout steps.
    m.hz3 = type(m.hz3) == "table" and m.hz3 or {}
    table.insert(m.hz3, 1, saved)
    return aside.history
end

-- The packed record's text for a string to come, and its fields as they were then. The work is on a
-- copy, so the record stays as it is until its string is ready. False for a record that must stay,
-- and a queue that is ready for its string.
local function queueSeal(queue, key, h)
    if type(key) ~= "string" or find(key, "\n", 1, true) or D.held(h) or not thaw(h) then
        return false
    end
    packWarm(h)
    if getmetatable(h) ~= D.HISTORY_MT then
        return false
    end
    local fields, copy = {}, {}
    for k, v in next, h do
        if type(v) == "table" then
            return false
        end
        fields[k], copy[k] = v, v
    end
    setmetatable(copy, D.HISTORY_MT)
    saveDays[copy], saveCold[copy] = saveDays[h], saveCold[h]
    D.packHistory(copy)
    local kind = kindOf(key)
    local q, ready = queue[kind], nil
    -- The packed fields are written in the letters of now; a letter learned since needs another book.
    if not q or q.letters ~= warmBook.next then
        ready = q
        q = {
            book = newBook(true),
            letters = warmBook.next,
            bytes = 0,
            keys = {},
            records = {},
            fields = {},
            texts = {},
        }
        queue[kind] = q
    end
    local text = encodeRecord(copy, q.book, true)
    if not text then
        return false
    end
    local n = #q.keys + 1
    q.keys[n], q.records[n], q.fields[n], q.texts[n] = key, h, fields, text
    q.bytes = q.bytes + #text
    if n >= D.SEAL_ITEMS or q.bytes >= D.CHUNK_BYTES / 4 then
        queue[kind], ready = nil, q
    end
    return true, ready
end

local function unchanged(h, fields)
    if getmetatable(h) ~= D.HISTORY_MT then
        return false
    end
    for k, v in next, h do
        if fields[k] ~= v then
            return false
        end
    end
    for k in next, fields do
        if rawget(h, k) == nil then
            return false
        end
    end
    return true
end

-- The queued records nobody touched meanwhile, into one string. Returns how many.
local function sealQueue(m, q)
    local history, index, parts, kept, bytes = m.history, {}, {}, {}, 0
    for i, key in ipairs(q.keys) do
        local h, text = q.records[i], q.texts[i]
        if history[key] == h and not D.held(h) and unchanged(h, q.fields[i]) then
            local n = #index
            index[n + 1], index[n + 2], index[n + 3], index[n + 4] = key, "\n", #text, "\n"
            parts[#parts + 1], kept[#kept + 1], bytes = text, key, bytes + #text
        end
    end
    local count = #kept
    if count == 0 or tooFew(count, bytes) then
        return 0
    end
    local records = listAside(m, sealChunk(D.encodeValue(q.book.names), count, index, parts, bytes), count)
    if not records then
        return 0
    end
    for _, key in ipairs(kept) do
        history[key] = records[key]
    end
    D.historyStats.sealed = D.historyStats.sealed + count
    return count
end

-- The next records of a string that lost some, into a short string of their own, by their text. The
-- last few are read, to go with the loose ones. True when none is left to move.
local function splitChunk(m, job)
    local c, history = job.c, m.history
    local text = chunks[c.id] == c and c.market == m and chunkText(c)
    if not text then
        return true
    elseif not job.keys then
        -- Unpacking a long string and listing its records is a slice of its own.
        job.keys, job.starts, job.sizes = waitingRecords(c, history)
        job.i = 1
        return false
    end
    local index, parts, kept, bytes = {}, {}, {}, 0
    while job.keys[job.i] and #parts < D.SEAL_ITEMS and bytes < D.CHUNK_BYTES / 4 do
        local key, at, size = job.keys[job.i], job.starts[job.i], job.sizes[job.i]
        if waitsIn(c, history[key], at) then
            local n = #index
            index[n + 1], index[n + 2], index[n + 3], index[n + 4] = key, "\n", size, "\n"
            parts[#parts + 1], kept[#kept + 1], bytes = sub(text, at, at + size - 1), key, bytes + size
        end
        job.i = job.i + 1
    end
    local count = #kept
    if tooFew(count, bytes) then
        for _, key in ipairs(kept) do
            readRecord(history[key])
        end
    else
        local names = sub(c.saved, c.names1, c.names2)
        local records = listAside(m, sealChunk(names, count, index, parts, bytes), count)
        if not records then
            c.total = c.left
            return true
        end
        for _, key in ipairs(kept) do
            rawset(history[key], 1, rawget(records[key], 1))
        end
        D.historyStats.moved = D.historyStats.moved + count
        c.left = c.left - count
        if c.left == 0 then
            closeChunk(c)
        end
    end
    if job.keys[job.i] then
        return false
    end
    c.total = c.left
    return true
end

local function damagedChunks(m)
    local list = {}
    for _, c in pairs(chunks) do
        if c.market == m and not c.bad and c.left < c.total then
            list[#list + 1] = { c = c }
        end
    end
    return list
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
-- After the window closes, or a minute after a full scan, E.restPass can pack the records of that visit sooner.
-- Leave an item just opened by a tooltip alone until the next pass.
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
    local m = markets[cursor.market]
    cursor.seal, cursor.ending = nil, nil
    if type(m) == "table" and type(m.history) == "table" and D.canSeal() then
        cursor.seal, cursor.first, cursor.damaged = {}, firstKeys(m), damagedChunks(m)
    end
    return m
end

-- A packed record nobody reads: into a string of the save with others of its kind, or, when it stays
-- (the auction house reads it first, or it has no company), compressed on its own.
local function putAway(m, key, h)
    if cursor.seal and not cursor.first[key] then
        local queued, ready = queueSeal(cursor.seal, key, h)
        if ready then
            sealQueue(m, ready)
        end
        if queued then
            return true
        end
    end
    if rawget(h, "cz") == nil and freeze(h) then
        compactRecord(m.history, key, h)
        return true
    end
    return false
end

-- At the end of a house: what is queued, one string a call. True when nothing is.
local function endSeal(m)
    local kind, q = next(cursor.seal)
    if not kind then
        return true
    end
    cursor.seal[kind] = nil
    if readingDepth == 0 and not D.held(m.history) and sealQueue(m, q) == 0 then
        for i, key in ipairs(q.keys) do
            local h = q.records[i]
            if m.history[key] == h and freeze(h) then
                compactRecord(m.history, key, h)
            end
        end
    end
    return false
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
    if cursor.damaged and cursor.damaged[1] and not D.held(history) then
        cursor.turn = (cursor.turn or 0) + 1
        if splitChunk(m, cursor.damaged[#cursor.damaged]) then
            cursor.damaged[#cursor.damaged] = nil
        end
        return 1
    elseif cursor.ending then
        cursor.turn = (cursor.turn or 0) + 1
        if endSeal(m) then
            cursor.market, cursor.key = nil, nil
        end
        return 1
    end
    local key = cursor.key
    if key ~= nil and history[key] == nil then
        key = nil
    end
    while seen < budget do
        local h
        key, h = next(history, key)
        if key == nil then
            cursor.ending = cursor.seal and next(cursor.seal) ~= nil
            if not cursor.ending then
                cursor.market = nil
            end
            cursor.key = nil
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
            local idle = resting and readingDepth == 0 and (not open or not since or at - since >= F.Engine.REST_AFTER)
            if since == false or since and at - since >= D.REPACK_AFTER or idle then
                local done = open and D.packHistory(h, true)
                if loose and packWarm(h) then
                    done = true
                end
                if done then
                    packed = packed + 1
                    if not resting or readingDepth > 0 or not putAway(m, key, h) then
                        compactRecord(history, key, h)
                    end
                else
                    -- An unknown field stays as a table. Do not retry it on every idle pass.
                    opened[h] = at
                end
            end
        elseif
            type(h) == "table"
            and (D.FREEZE or cursor.seal)
            and (rawget(h, "cz") == nil or resting and cursor.seal and not cursor.first[key])
            and getmetatable(h) == D.HISTORY_MT
        then
            -- Packed and unread: put away once it has waited D.FREEZE_AFTER seconds more.
            local since = frostSeen[h]
            if since == nil and not resting then
                frostSeen[h] = at
            elseif (resting or at - since >= D.FREEZE_AFTER) and readingDepth == 0 and not D.held(history) then
                if putAway(m, key, h) then
                    packed = packed + 1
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
    local previous, market, key, turn = cursor, cursor.market, cursor.key, cursor.turn
    local ok, packed = pcall(repackSlice, db, budget, at, ms, resting)
    if not ok then
        cursor.retryAt = at + 5
        F.Engine.watchdogTouch(cursor, "repack", at)
        error(packed, 0)
    end
    cursor.retryAt = nil
    if
        not cursor.market
        or cursor ~= previous
        or cursor.market ~= market
        or cursor.key ~= key
        or cursor.turn ~= turn
    then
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

-- A house whose records another takes over (D.rehome) keeps the chunks that are still open.
function D.moveChunks(from, to)
    for _, c in pairs(chunks) do
        if c.market == from then
            c.market = to
        end
    end
end
