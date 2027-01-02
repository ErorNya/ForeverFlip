-- Sharing full scans with other Forever Flip users. What is sent is the player's price history: per
-- item, the last scan's usual price, cheapest price and units listed, and the daily records of the
-- last S.HISTORY_DAYS days (cheapest price, usual price, units listed, units seen sold), which hold
-- every full scan of those days. Sending each scan would not fit: an addon message carries 255
-- characters and one scan already takes minutes to send. FF1 texts (one scan, as the community data
-- has) are still read. It travels in hidden addon messages
-- to the guild, the group or one player, to every Forever Flip user of the realm over a hidden chat
-- channel (setting shareChannel), or as a text to copy anywhere (export / import).
--
-- On the hidden realm channel the player clicks Server to offer one scan:
--   !H|<scope>|<time>          "I have a scan from <time>"
--                              "|4" after it means packed (FF4), "|4|5" also in sections (FF5)
--   !R|<holder>|<scope>|<time> "<holder>, please send it". The holder sends one copy per format
--                              requested for that offer. "|4", "|5" mean the asker reads FF4, FF5.
-- We still send !Q|<scope>|<time> to ask older versions for newer scans on joining. A question
-- never opens an offer. The shorter FF5 goes first so older readers can get their text too.
--
-- Before a scan goes to the guild, the group or one player, the sender asks who reads what:
--   !V|<id>|<scope>|<time>     "shall I send you this scan?"
--   !W|<id>|5 (or 0)           whispered back: "yes, in sections", or "no, I have it or take none"
-- Versions before 3.8.0 do not answer, so who stays silent is sent the text.
--
-- Received items far from what the player already knows (more than S.TRUST times off the usual
-- price) are left out: one player's silly or edited scan cannot move the prices.
--
-- A received scan of the player's realm is merged into the price history: today's (or that day's)
-- record of each item, the time-of-week pattern, and the usual price when it is newer than the
-- player's own scan (F.Market.usual). It never creates deals by itself: deals still come from the
-- player's own scans and live checks.
local F = ForeverFlip
local U = F.Util
local S = {}
F.Share = S

-- The prefix and channel stay the same across versions so everyone can share prices.
S.PREFIX = "ForeverFlip"
-- FF3: with daily records whose sales are confirmed (not reposts). FF2 has the same form, but its
-- sales were counted before that protection: its prices are read, its sales are not. FF1 (a
-- single scan) is still read.
S.VERSION = 3
-- FF4: an FF3 text packed in blocks, "FF4|<its length>|<block>|<block>...". Versions up to 3.7 cannot
-- read it, so it is sent only for a history too large to go as FF3, which nobody received before: a
-- house of 27,000 items takes 4,300 parts as FF3 and 1,600 packed.
S.PACKED = 4
S.BLOCK = 32768 -- characters of the text in a block
-- The client unpacks a block whole, however large it comes out, and Deflate can make 1 byte into 1,032.
-- A block longer than this is refused: a real one is about 11,000, and no block unpacks past 17 MB.
S.BLOCK_PACKED = 22000
S.PACKED_TEXT = 4800000 -- the most characters a packed text may hold: readers refuse a longer one
S.HISTORY_DAYS = 7
S.CHUNK = 240 -- payload characters per addon message (a message holds 255)
-- Seconds between two messages sent. The client gives each prefix 10 messages, then one a second,
-- and refuses the rest (Enum.SendAddonMessageResult.AddonMessageThrottle): at 0.3 s two parts of a
-- scan in three would be refused.
S.PACE = 1
S.BURST = 8 -- of those 10, sent at once after a pause; two stay for a clock that runs apart from ours
-- Whispers have no such allowance outside instances. This keeps to the 800 bytes a second that
-- ChatThrottleLib allows all addons together, because the server disconnects a client that sends too much.
S.WHISPER_PACE = 0.4
S.SLOW = 60 -- seconds whispers go at S.PACE after the client refused one
S.ANSWER = 5 -- seconds the readers have to answer
S.MAX_AGE = 7 * 86400 -- older scans are not merged
S.FUTURE = 600 -- a scan time further ahead of the clock is not believed
S.TIMEOUT = 300 -- seconds a scan being received waits for its next part
S.MAX_PARTS = 5000 -- the most parts of a text a receiver takes. A house past it goes in sections only
S.CHANNEL = "ForeverFlipPrices" -- the hidden realm channel
S.TRUST = 10 -- a shared price more than this many times off the usual price is left out
S.SAME_SCAN = 600 -- a scan this close to the newest one held adds nothing

S.outbox = {}
local outHead, outTail = 1, 0
S.inbox = {}
S.received = {} -- the latest merged scans: { from, at, items, how }
S.LOG = 12 -- exchanges with other players db.shareLog keeps

-- Two digits at a time, from tables made at the first use: a text to share holds about 40 numbers an
-- item, and a string for every digit was most of what writing it cost.
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local short, padded
local function pairsOfDigits()
    short, padded = {}, {}
    for n = 0, 1295 do
        local high, low = math.floor(n / 36), n % 36
        padded[n] = DIGITS:sub(high + 1, high + 1) .. DIGITS:sub(low + 1, low + 1)
        short[n] = high > 0 and padded[n] or DIGITS:sub(low + 1, low + 1)
    end
end
function S.enc(n)
    n = math.floor(n or 0)
    if n <= 0 then
        return "0"
    end
    if not short then
        pairsOfDigits()
    end
    if n < 1296 then
        return short[n]
    end
    return S.enc(math.floor(n / 1296)) .. padded[n % 1296]
end

function S.dec(s)
    return tonumber(s, 36)
end

local function twoDigits(n)
    if not padded then
        pairsOfDigits()
    end
    return padded[n % 1296]
end

-- Item keys may hold any character of an item name; the separators are escaped, and so are control
-- characters: an addon message cannot carry a NUL.
local function escapedByte(c)
    return string.format("%%%02X", c:byte())
end

local function esc(s)
    return (s:gsub("[%%,;|%z\1-\31\127]", escapedByte))
end

local function unesc(s)
    return (s:gsub("%%(%x%x)", function(h)
        return string.char(tonumber(h, 16))
    end))
end

-- An item key exactly as U.key writes it. "c:10:x", "i:30x" or a key with a NUL would each be one
-- more history entry, kept and shared on.
local function canonical(key)
    if U.numbered(key) then
        return true
    end
    local k = U.parseKey(key)
    if k == nil or key:find("[%z\1-\31\127]") then
        return false
    end
    -- Up to 3.9 a level key carried the name too. U.currentKey takes it off.
    if k.level then
        return k.level > 0 and key:find("^g:" .. k.id .. ":@" .. k.level .. "%f[:%z]") ~= nil
    elseif k.battlePetSpeciesID then
        return k.battlePetSpeciesID > 0 and key == "i:" .. k.id .. ":p" .. k.battlePetSpeciesID
    elseif k.suffix then
        return false
    end
    return key == (k.kind == "gear" and "g:" .. k.id .. ":" .. U.keyName(k.name) or U.key(k.kind, k.id))
end
S.canonical = canonical

-- The item's entry in the snapshot of the scan `last` (`day`: the scan's day), or nil when the scan
-- did not see it and it has no record of the last S.HISTORY_DAYS days.
local function snapItem(key, h, last, day, scratch)
    if type(h) ~= "table" or not canonical(key) then
        return nil
    end
    local seen = type(h.scan) == "table" and not h.scan.recovered and h.scan.at == last.at and U.finite(h.scan.market)
    h = F.Data.plainRecord(h)
    if not h then
        return nil
    end
    local source = rawget(h, "days")
    if source == nil and getmetatable(h) == F.Data.HISTORY_MT then
        F.Data.thaw(h)
        source = F.Data.decodeDays(rawget(h, "dz"), scratch.pool)
        if source then
            F.Data.historyStats.inPlace = F.Data.historyStats.inPlace + 1
        end
    elseif source == nil then
        source = h.days
    end
    local item = scratch.item or { days = {} }
    local days, n = item.days, 0
    for _, d in ipairs(type(source) == "table" and source or {}) do
        local o = day - (d.d or 0)
        -- Never relay an imported observation as the player's own scan.
        -- Legacy records with no source fields predate the split.
        if o >= 0 and o < S.HISTORY_DAYS then
            local m, low = U.dayLm(d), U.dayLmin(d)
            if not U.dayShared(d) then
                m, low = m or d.m, low or d.min
            end
            if U.finite(m) or U.finite(low) then
                n = n + 1
                local row = days[n] or {}
                row.o, row.min, row.m, row.n, row.s = o, low, m, d.n, F.Data.daySales(d)
                days[n] = row
            end
        end
    end
    if not seen and n == 0 then
        return nil
    end
    local today = type(source) == "table" and source[#source]
    local low = seen and (today and today.d == day and U.dayLmin(today) or h.scan.low or h.scan.market) or 0
    item.key, item.m, item.min, item.n = key, seen and h.scan.market or 0, low, seen and (h.units or 0) or 0
    return item, n
end

-- The player's price history: { scope, at, history = true, items = { { key, m, min, n, days } } }.
-- m, min and n are the last full scan's (0 for an item it did not see: its usual price is not
-- claimed as current); days = { { o = days before the scan's day, min, m, n, s } }.
function S.snapshot()
    local last = F.Scan.last
    if not last or not last.at or not F.db or last.partial then
        return nil
    end
    local history = F.Data.market(F.db, last.scope).history
    local items, day = {}, math.floor(last.at / 86400)
    local scratch = { pool = {} }
    F.Data.reading(function()
        for key, h in pairs(history) do
            local it = snapItem(key, h, last, day, scratch)
            if it then
                items[#items + 1] = it
            end
        end
    end)
    table.sort(items, function(a, b)
        return a.key < b.key
    end)
    return { scope = last.scope, at = last.at, items = items, history = true }
end

-- Text form: "FF1|<scope>|<time>|key,usual,cheapest,units;..." with numbers in base 36. FF2 adds
-- ",<days>" to each item: records "o.cheapest.usual.units.sold" joined by "/".
local function record(it, history, count, buffer)
    local text = esc(it.key) .. "," .. S.enc(it.m) .. "," .. S.enc(it.min) .. "," .. S.enc(it.n)
    if not history then
        return text
    end
    local days = buffer or {}
    count = count or (it.days and #it.days or 0)
    for k = 1, count do
        local d = it.days[k]
        days[k] = S.enc(d.o) .. "." .. S.enc(d.min) .. "." .. S.enc(d.m) .. "." .. S.enc(d.n) .. "." .. S.enc(d.s)
    end
    return text .. "," .. table.concat(days, "/", 1, count)
end

local function header(history, scope, at)
    return "FF" .. (history and S.VERSION or 1) .. "|" .. esc(scope) .. "|" .. S.enc(at) .. "|"
end

function S.encode(snap)
    local parts, buffer = {}, {}
    for i, it in ipairs(snap.items) do
        parts[i] = record(it, snap.history, nil, buffer)
    end
    return header(snap.history, snap.scope, snap.at) .. U.concat(parts, ";")
end

-- Base 36 digits as a price: a number above 0, or nil.
local fromBase, huge = tonumber, math.huge
local function price(x)
    local value = x and fromBase(x, 36)
    return value and value > 0 and value < huge and value or nil
end

-- The site's price by UTC hour of day over two weeks: days, then 24 factors x1000. The item keeps
-- the factors as this text and Market.hourWindow reads them for the item a player looks at: as 24
-- numbers an item they were a third of the import and half of an item's packed text.
local HOUR_PROFILE = "^hp%.([0-9A-Za-z]+)%.(" .. ("[0-9A-Za-z]+%."):rep(23) .. "[0-9A-Za-z]+)()"

-- How a day row `o` days back begins inside a pack's text.
local rowStarts = {}
local function rowStart(o)
    local start = rowStarts[o]
    if not start then
        start = "/" .. S.enc(o) .. "."
        rowStarts[o] = start
    end
    return start
end

-- Only website packs carry a full month and the optional "//age.price/..."
-- hourly tail. Keep older prices and hours compact and out of trading records.
-- `since` = { days, hours }: only what a website pack added since the one merged before (days and
-- hours 0..since, and the chart days that left the records since); the rest is already in the history.
-- The pack lists both newest first, so the reading stops at the first older one. The text is read in
-- place: cutting it into records made about 5 KB of garbage an item, 200 MB at a login. The patterns
-- name the characters: %w and %d ask the C library about each one, up to twenty times slower.
local DAY_ROW = "^([0-9A-Za-z]+)%.([0-9A-Za-z]+)%.([0-9A-Za-z]+)%.([0-9A-Za-z]+)%.([0-9A-Za-z]+)()"
local function dayRecords(text, noSales, site, since, pool)
    local days = pool and pool.days or {}
    if pool then
        for i = #days, 1, -1 do
            days[i] = nil
        end
    end
    local rows = pool and pool.rows or {}
    local rowCount = 0
    local chart, hours = nil, nil
    local forecast, soldHours, soldDays, profile, filled
    text = text or ""
    local newDays, newHours = since and since.days, since and since.hours
    local split = site and text:find("//", 1, true)
    local stop = split and split - 1 or #text -- the last character of the day records
    if split then
        local pos, last = split + 2, #text
        while pos <= last do
            local after = text:find("/", pos, true) or last + 1
            local o, m, to = text:match("^([0-9A-Za-z]+)%.([0-9A-Za-z]+)()", pos)
            if (o == "fr" or o == F.Release38.forecastTag) and pos == split + 2 and not noSales then
                local rate, tenths, finish
                if o == "fr" then
                    rate, tenths, finish = text:match("^fr%.([0-9A-Za-z]+)%.([0-9A-Za-z]+)()", pos)
                else
                    rate, tenths, finish = F.Release38.readRate(text, pos, S.dec)
                end
                if finish == after and #rate <= 9 and #tenths <= 5 then
                    rate, tenths = S.dec(rate), S.dec(tenths)
                    if U.finite(rate) and rate <= 1e13 and U.finite(tenths) and tenths > 0 and tenths <= 1e7 then
                        local round = F.Data.round4
                        forecast = { perDay = round(rate / 1e4), hours = round(tenths / 10) }
                    end
                end
            elseif o == "fd" and to == after then
                -- Retail: the days from this age on are another collector's prices, without sales.
                filled = S.dec(m)
            elseif o == "hp" then
                local counted, factors, finish = text:match(HOUR_PROFILE, pos)
                counted = finish == after and S.dec(counted)
                if U.finite(counted) and counted > 0 then
                    profile = { n = counted, f = factors }
                end
            elseif o == "sh" and not noSales then
                local age, qty, finish = text:match("^sh%.([0-9A-Za-z]+)%.([0-9A-Za-z]+)()", pos)
                if finish == after and #age <= 2 and #qty <= 6 then
                    age, qty = S.dec(age), S.dec(qty)
                    if U.finite(age) and age < F.Market.HOURS_KEPT and U.finite(qty) and qty > 0 and qty <= 1e9 then
                        soldHours = soldHours or {}
                        soldHours[age] = qty
                    end
                end
            elseif to == after then
                -- The hours follow one another to the end, up to 24 of them: read in one go.
                local past = false
                while o do
                    local offset, value = fromBase(o, 36), price(m)
                    if newHours and offset > newHours then
                        past = true
                        break
                    end
                    if offset < F.Market.HOURS_KEPT and value then
                        hours = hours or {}
                        hours[offset] = value
                    end
                    o, m, to = text:match("^/([0-9A-Za-z]+)%.([0-9A-Za-z]+)()", after)
                    local ends = o and (to > last or text:byte(to) == 47) -- "/"
                    if not ends or o == "fr" or o == F.Release38.forecastTag or o == "hp" or o == "sh" or o == "fd" then
                        break
                    end
                    after = to
                end
                if past then
                    break
                end
            end
            pos = after + 1
        end
    end
    local limit = site and F.Market.MONTH_KEPT or S.HISTORY_DAYS
    local pos = 1
    while pos <= stop do
        local after = text:find("/", pos, true)
        if not after or after > stop then
            after = stop + 1
        end
        -- Rows between the new days and the chart's are already in the history, about 13 of an
        -- item's 30: the reading goes on at the first chart row that left the records since, if any.
        local first = newDays and text:match("^([0-9A-Za-z]+)%.", pos)
        local skipped = first and S.dec(first)
        if U.finite(skipped) and skipped > newDays and skipped < F.Scan.DAYS then
            local chartRow
            for o = F.Scan.DAYS, F.Scan.DAYS + newDays - 1 do
                chartRow = text:find(rowStart(o), after, true)
                if chartRow and chartRow <= stop then
                    break
                end
                chartRow = nil
            end
            if not chartRow then
                break
            end
            pos = chartRow + 1
            after = text:find("/", pos, true)
            if not after or after > stop then
                after = stop + 1
            end
        end
        local o, min, m, n, s, to = text:match(DAY_ROW, pos)
        local offset = to == after and S.dec(o)
        if newDays and U.finite(offset) and offset >= F.Scan.DAYS + newDays then
            break
        end
        if
            U.finite(offset)
            and offset >= 0
            and offset < limit
            and (not newDays or offset <= newDays or offset >= F.Scan.DAYS)
        then
            if site and offset >= F.Scan.DAYS then
                chart = chart or {}
                chart[offset] = price(m)
                local qty = not noSales and S.dec(s)
                if U.finite(qty) and qty > 0 and qty <= 1e9 then
                    soldDays = soldDays or {}
                    soldDays[offset] = qty
                end
            else
                rowCount = rowCount + 1
                local row = rows[rowCount] or {}
                row.o, row.min, row.m, row.n, row.s =
                    offset, price(min), price(m), S.dec(n) or 0, not noSales and S.dec(s) or 0
                rows[rowCount] = row
                days[#days + 1] = row
            end
        end
        pos = after + 1
    end
    if pool then
        pool.rows = rows
    end
    return days, chart, hours, forecast, soldHours, soldDays, profile, U.finite(filled) and filled or nil
end
S.dayRecords = dayRecords

-- A frame budget: true once `ms` milliseconds (or `count` steps without a timer) are used.
local function budget(ms, count, interval)
    ms = F.Engine.workSlice(ms)
    interval = interval or 8
    local t0 = debugprofilestop and debugprofilestop()
    local n = 0
    return function()
        n = n + 1
        if t0 then
            return n % interval == 0 and debugprofilestop() - t0 >= ms
        end
        return n >= count
    end
end
S.budget = budget

-- Decoding in steps: S.decodeBegin reads the header, S.decodeSome the records (until `done()`).
function S.decodeBegin(text, site)
    if type(text) ~= "string" then
        return nil
    end
    -- Line breaks a chat or editor may add are dropped; item names keep their spaces. The game's
    -- edit box may give a pasted "|" back doubled; a scan's text never holds two in a row.
    -- Each only when there is something to drop, and the end trimmed from the end: "%s+$" is tried at
    -- every space of a megabyte of item names (a tenth of a second a scan).
    if not site and text:find("[\r\n]") then
        text = text:gsub("[\r\n]", "")
    end
    if not site and text:find("||", 1, true) then
        text = text:gsub("||", "|")
    end
    local first, last = text:find("%S"), #text
    while last > 0 and text:find("^%s", last) do
        last = last - 1
    end
    if first and (first > 1 or last < #text) then
        text = text:sub(first, last)
    end
    local version, scope, at, pos = text:match("^FF(%d+)|([^|]+)|(%w+)|()")
    version = tonumber(version)
    if version ~= 1 and version ~= 2 and version ~= 3 then
        return nil
    end
    local snap = { scope = unesc(scope), at = S.dec(at), items = {}, history = version >= 2 or nil }
    snap.oldSales = version == 2 or nil
    snap.site = site or nil
    if not snap.at then
        return nil
    end
    return { snap = snap, body = text, pos = pos }
end

-- Sync borrows these rows for one batch. The caller that imports pasted text still
-- gets ordinary named fields, because it may keep the snapshot after the merge.
local scanSlots = { key = 1, m = 2, min = 3, n = 4, siteHistory = 5, historyText = 6 }
local scanRow = {
    __index = function(row, field)
        local slot = scanSlots[field]
        if slot then
            return rawget(row, slot)
        end
    end,
    __newindex = function(row, field, value)
        rawset(row, scanSlots[field] or field, value)
    end,
}

local ITEM = "^([^,;]+),([0-9A-Za-z]+),([0-9A-Za-z]+),([0-9A-Za-z]+)()"
local ITEM_DAYS = "^([^,;]+),([0-9A-Za-z]+),([0-9A-Za-z]+),([0-9A-Za-z]+),([0-9A-Za-z./]*)()"
local function completeDays(text)
    if not text or text == "" then
        return true
    end
    local pos = 1
    while pos <= #text do
        local nextRow = select(6, text:match(DAY_ROW, pos))
        if nextRow == #text + 1 then
            return true
        end
        if not nextRow or text:byte(nextRow) ~= 47 then
            return false
        end
        pos = nextRow + 1
    end
    return false
end

function S.decodeSome(ctx, done, limit)
    local body = ctx.body
    while ctx.pos <= #body do
        local start = ctx.pos
        local stop = body:find(";", start, true) or (#body + 1)
        ctx.pos = stop + 1
        local key, m, min, n, days, finish
        if ctx.snap.history then
            key, m, min, n, days, finish = body:match(ITEM_DAYS, start)
        else
            key, m, min, n, finish = body:match(ITEM, start)
        end
        if finish ~= stop then
            key, m, min, n, days = nil
        end
        if not key and (ctx.units or ctx.unknown) then
            -- A damaged row of an item: how many are listed is not known, which is not "none".
            local name = body:match("^([^,;]+),", start)
            name = name and unesc(name)
            if name and canonical(name) then
                (ctx.units or ctx.unknown)[U.currentKey(name)] = false
            end
        end
        key = key and unesc(key)
        local valid = key and canonical(key)
        if ctx.strict and (not valid or stop == #body or not completeDays(days)) then
            ctx.damaged = true
            return true
        end
        if valid then
            key = U.currentKey(key)
            local items = ctx.snap.items
            local i = #items + 1
            if ctx.units then
                local units = S.dec(n)
                if U.finite(units) then
                    ctx.units[key] = units
                end
            elseif limit then
                ctx.pool = ctx.pool or {}
                local row = ctx.pool[i]
                if not row then
                    row = setmetatable({ false, false, false, false, false, false }, scanRow)
                    ctx.pool[i] = row
                end
                row[1], row[2], row[3], row[4] = key, S.dec(m), S.dec(min), S.dec(n)
                row[5], row[6] = ctx.snap.site and days or nil, not ctx.snap.site and days or nil
                items[i] = row
                if i >= limit then
                    return ctx.pos > #body
                end
            else
                items[i] = {
                    key = key,
                    m = S.dec(m),
                    min = S.dec(min),
                    n = S.dec(n),
                    siteHistory = ctx.snap.site and days or nil,
                    days = not ctx.snap.site and days and dayRecords(days, ctx.snap.oldSales) or nil,
                }
            end
        end
        if done and done() then
            return false
        end
    end
    return true
end

function S.decode(text)
    local packed = type(text) == "string" and S.unpackBegin(text)
    if packed then
        text = S.unpackSome(packed)
    end
    local ctx = S.decodeBegin(text)
    if not ctx then
        return nil
    end
    S.decodeSome(ctx)
    return ctx.snap
end

-- The realm and the side of a scope ("<realm>-<faction>").
local function realmOf(scope)
    if type(scope) ~= "string" then
        return nil
    end
    return scope:match("^(.*)%-([^%-]+)$")
end

-- One of the auction houses of the player's realm, or of a realm connected to it (they share
-- their houses). Any other text would be a market table that is kept forever (only the scanned
-- house is tidied).
local function house(scope)
    local realm, side = realmOf(scope)
    return F.Engine.sameHouseRealm(realm) and F.Engine.SIDES[side] == true
end

-- The same house under the player's own realm name: a connected realm's scan goes to the market
-- table the player's scans fill. On Retail, so does one an older version named after a faction.
local function ownScope(scope)
    local _, side = realmOf(scope)
    side = F.Compat.caps.factionHouses and side or "Server"
    return F.Engine.realm() .. "-" .. tostring(side)
end
S.ownScope = ownScope

-- The scans the history holds, by "<scope>@<time>" (db.sharedSeen): the player's own full scans and
-- every scan merged. A scan is merged when the history lacks it, whoever made it, and never twice.
-- Kept for S.MAX_AGE, the age past which no scan is merged.
function S.hold(scope, at)
    if not F.db or not scope or not U.finite(at) then
        return
    end
    F.db.sharedSeen = type(F.db.sharedSeen) == "table" and F.db.sharedSeen or {}
    F.db.sharedSeen[scope .. "@" .. at] = F.Engine.clock()
end

-- Whether the history holds the scan, or one the player made himself at that time.
local function held(scope, at)
    scope = ownScope(scope)
    local seen, last = F.db.sharedSeen, F.Scan.last
    return type(seen) == "table" and seen[scope .. "@" .. at] ~= nil
        or last ~= nil and last.scope == scope and math.abs((last.at or 0) - at) < 120
end

-- Merging in steps: S.mergeBegin checks the scan (realm, age, seen before), S.mergeSome merges its
-- items (until `done()`), S.mergeEnd records it. S.merge does it all at once.
function S.mergeBegin(snap, from, how, revision)
    if not snap or not F.db then
        return nil, "invalid"
    end
    local now = F.Engine.clock()
    if not F.Engine.sameHouseRealm((realmOf(snap.scope))) then
        return nil, "other_realm"
    end
    if not house(snap.scope) then
        return nil, "share_invalid"
    end
    snap.scope = ownScope(snap.scope)
    if now - snap.at > S.MAX_AGE or snap.at > now + S.FUTURE then
        return nil, "old"
    end
    F.db.sharedSeen = type(F.db.sharedSeen) == "table" and F.db.sharedSeen or {}
    local id = snap.scope .. "@" .. snap.at
    local existing = F.db.markets[snap.scope]
    local refresh = snap.corrected
        or revision and (not existing or existing.siteRevision ~= revision)
        or snap.site and (not existing or existing.siteAt ~= snap.at)
    local seen = F.db.sharedSeen[id]
    if not U.finite(seen) or now - seen > S.MAX_AGE or seen > now + S.FUTURE then
        seen = nil
    end
    if seen and not refresh then
        return nil, "duplicate"
    end
    local last = F.Scan.last
    if not snap.site and last and last.scope == snap.scope and math.abs((last.at or 0) - snap.at) < 120 then
        return nil, "duplicate" -- the same server scan the player read himself
    end
    F.db.sharedSeen[id] = now
    for k, at in pairs(F.db.sharedSeen) do
        if not U.finite(at) or now - at > S.MAX_AGE or at > now + S.FUTURE then
            F.db.sharedSeen[k] = nil
        end
    end
    S.forgetHeld(now)
    return {
        snap = snap,
        refresh = refresh and seen ~= nil,
        from = from,
        how = how,
        -- The player's own scan, uploaded by the helper and brought back by it (Raw.importCommunity):
        -- its prices are the player's (lm/lmin), and it is no community price.
        own = from == "own",
        now = now,
        history = F.Data.market(F.db, snap.scope).history,
        day = math.floor(snap.at / 86400),
        merged = 0,
        i = 1,
    }
end

-- Units a shared day can have seen sold: each unit listed, at every full scan of the day (one per
-- 15 minutes).
local SCANS_A_DAY = 96
local function sold(s, n)
    if not U.finite(s) or s <= 0 or not U.finite(n) or n <= 0 then
        return nil
    end
    return math.min(s, n * SCANS_A_DAY)
end

-- The most units of an item the player's own scans saw listed (the last scan, and the days of
-- own scans), or nil when they never saw it.
local function ownUnits(h)
    if type(h) ~= "table" then
        return nil
    end
    local most = U.finite(h.units) and h.units > 0 and h.units or nil
    for _, d in ipairs(type(h.days) == "table" and h.days or {}) do
        if type(d) == "table" and U.dayLm(d) and U.finite(d.n) and d.n > 0 then
            most = math.max(most or 0, d.n)
        end
    end
    return most
end

-- What a listed count from `from` is checked against: the player's own count, else one another
-- sender (or the helper's community data) brought, as a second player vouches for a held price.
local function knownUnits(h, from, now)
    local most = ownUnits(h)
    if most then
        return most
    end
    local q = type(h) == "table" and h.shared
    if
        type(q) == "table"
        and q.from ~= from
        and U.finite(q.n)
        and q.n > 0
        and U.finite(q.at)
        and now - q.at <= S.MAX_AGE
    then
        return q.n
    end
end

-- A listed count from another player, checked as its prices are: at most S.TRUST times a count
-- the player already holds (knownUnits). Without one it is left out, and with it the units sold it
-- bounds: a sender's listed count cannot bound the sales the same sender claims.
local function checkedUnits(n, most)
    if not most or not U.finite(n) or n <= 0 then
        return nil
    end
    return math.min(n, most * S.TRUST)
end

-- A price from another player for an item the player has no usual price of has nothing to be checked
-- against, so one sender could set it for everyone who never scanned the item. It waits in
-- db.sharedHeld until a second player's scan brings a price within S.TRUST of it. Prices the player
-- pasted, the helper's community data (already checked against other uploads) and own scans are not held.
local function stranger(ctx)
    return not ctx.own and ctx.from ~= "community" and ctx.how ~= "import"
end

function S.vouched(ctx, key, proposed)
    F.db.sharedHeld = type(F.db.sharedHeld) == "table" and F.db.sharedHeld or {}
    local scope = ctx.snap.scope
    local held = type(F.db.sharedHeld[scope]) == "table" and F.db.sharedHeld[scope] or {}
    F.db.sharedHeld[scope] = held
    local h = held[key]
    if type(h) == "table" and (not U.finite(h.at) or ctx.now - h.at > S.MAX_AGE) then
        h = nil
    end
    if type(h) == "table" and h.from ~= ctx.from and U.finite(h.m) and h.m > 0 then
        if U.finite(proposed) and proposed <= h.m * S.TRUST and proposed * S.TRUST >= h.m then
            held[key] = nil
        end
        return h.m
    end
    if U.finite(proposed) and proposed > 0 and not h then
        held[key] = { m = proposed, from = ctx.from, at = ctx.snap.at }
    end
    return nil
end

-- Drops held prices past S.MAX_AGE, so the saved data does not grow with every item ever offered.
function S.forgetHeld(now)
    if type(F.db.sharedHeld) ~= "table" then
        return
    end
    for scope, held in pairs(F.db.sharedHeld) do
        local left = false
        for key, h in pairs(type(held) == "table" and held or {}) do
            if type(h) ~= "table" or not U.finite(h.at) or now - h.at > S.MAX_AGE then
                held[key] = nil
            else
                left = true
            end
        end
        if not left then
            F.db.sharedHeld[scope] = nil
        end
    end
end

-- The site's units sold on `day` as the day record holds them, or nil without a record.
local function siteSoldOn(h, day)
    for _, d in ipairs(type(h.days) == "table" and h.days or {}) do
        if d.d == day then
            local _, shared = F.Data.daySales(d)
            return U.finite(shared) and shared or 0
        end
    end
    return nil
end

local function trustedPrice(candidate, known)
    return U.finite(candidate)
        and candidate > 0
        and known ~= -1
        and (not U.finite(known) or known <= 0 or (candidate <= known * S.TRUST and candidate * S.TRUST >= known))
end

-- Sync's official rows are sorted by the full key. The import counts every row
-- and records one byte offset per group. Decode only the matching row here.
function S.decodeItem(block, key, h)
    local text, keys, starts = block.text, block.keys, block.starts
    local low, high = 1, #keys
    while low <= high do
        local mid = math.floor((low + high) / 2)
        if keys[mid] <= key then
            low = mid + 1
        else
            high = mid - 1
        end
    end
    local pos, last = starts[high], starts[high + 1] or #text + 1
    while pos and pos < last do
        local stop = text:find(";", pos, true) or #text + 1
        if text:sub(pos, pos + #key) == key .. "," then
            local row = {
                body = text:sub(pos, stop - 1),
                pos = 1,
                snap = { history = block.version >= 2, site = true, items = {} },
            }
            S.decodeSome(row)
            local it = row.snap.items[1]
            local known = h and F.Market.usual(h)
            if
                not it
                or it.key ~= key
                or not trustedPrice(it.m, known)
                or it.m > 1e12
                or not U.finite(it.min)
                or it.min <= 0
                or it.min > it.m
                or not U.finite(it.n)
                or it.n <= 0
                or it.n > 1e9
            then
                return
            end
            local q = {
                at = block.at,
                m = it.m,
                min = trustedPrice(it.min, known) and it.min or nil,
                n = it.n,
                from = "community",
            }
            if block.version == 3 and it.siteHistory then
                local _, _, _, forecast = dayRecords(it.siteHistory, false, true)
                if forecast then
                    q.perDay, q.hours = forecast.perDay, forecast.hours
                end
            end
            return q
        end
        pos = stop + 1
    end
end

-- A stranger's listed count held to what the player's own scans saw (`most`); any other as it is.
local function listedUnits(n, strange, most)
    if strange then
        return checkedUnits(n, most)
    end
    return n
end

-- Most rows of a site pack: the hours since the last pack, of an item that one brought too. The
-- price, the rows of those days, the hours and the forecast go into the item's packed text
-- (Data.hourWrite) with the result the merge below gives, for half of its work. False when the row or
-- the record is of another kind: the merge below then takes it, and nothing was changed.
local function mergeHour(ctx, it, real, back)
    local open, day = F.Data.hourOpen(real, ctx.day, back), ctx.day
    local at, key = ctx.snap.at, it.key
    local lastAt, last = open and tonumber(open.siteAt), open and tonumber(open.m)
    if not open or at <= lastAt or not U.finite(it.n) then
        return false
    end
    -- The usual price as Market.usual picks it: the player's own scan unless the site's is newer.
    local known, own = last, real.scan
    if
        type(own) == "table"
        and U.finite(own.market)
        and own.market > 0
        and not (known > 0 and lastAt > (own.at or 0))
    then
        known = own.market
    end
    if not trustedPrice(it.m, known) or not trustedPrice(it.min, known) then
        return false
    end
    ctx.dayScratch = ctx.dayScratch or { days = {}, rows = {} }
    local days, chart, hours, forecast, soldHours, soldDays, profile =
        dayRecords(it.siteHistory, ctx.snap.oldSales, true, ctx.siteSince, ctx.dayScratch)
    if
        not (hours and forecast and profile)
        or key:byte(1) == 103 and not U.numbered(key) and U.otherLanguage(key) -- "g": gear
    then
        return false
    end
    for _, d in ipairs(days) do
        -- A spike goes on the chart instead (mergeItem).
        if not trustedPrice(d.m, known) then
            return false
        end
    end
    local soldBefore = not soldHours and siteSoldOn(open, day)
    S.mergeDay(open, day, it, false, true)
    for _, d in ipairs(days) do
        d.min, d.s = trustedPrice(d.min, known) and d.min or nil, sold(d.s, d.n)
        S.mergeDay(open, day - d.o, d, false, d.o > 0)
    end
    -- A site without hourly sale records: the day's growth is this hour's (mergeItem).
    if soldBefore and siteSoldOn(open, day) ~= soldBefore then
        return false
    end
    if it.n >= 10 or open.t then
        F.Market.recordTiming(open, it.m, at)
    end
    local sale = ctx.sales and ctx.sales[key]
    if ctx.sales and sale ~= true then
        sale = sale and F.Raw.saleOf(sale, at) or false
    else
        sale = nil
    end
    if not F.Data.hourWrite(open, at, it.m, it.min, it.n, forecast, profile, sale, F.Scan.DAYS) then
        return false
    end
    if sale ~= nil then
        ctx.sales[key] = true
    end
    local M, hour, before = F.Market, math.floor(at / 3600), ctx.previousSiteHour
    if before and not hours[hour - before] and lastAt == ctx.previousSiteAt then
        real.siteHours = M.ringPut(real.siteHours, before, last, M.HOURS_KEPT)
    end
    if soldDays then
        real.siteSoldDays = M.ringMerge(real.siteSoldDays, day, soldDays, M.MONTH_KEPT)
    end
    if soldHours then
        real.siteSoldHours = M.ringMerge(real.siteSoldHours, hour, soldHours, M.HOURS_KEPT)
    end
    if chart then
        real.sharedDays = M.ringMerge(real.sharedDays, day, chart, M.MONTH_KEPT)
    end
    real.siteHours = M.ringMerge(real.siteHours, hour, hours, M.HOURS_KEPT)
    F.Sniper.invalidateHistory(real)
    ctx.merged = ctx.merged + 1
    return true
end

-- One item of a scan or a pack, any kind of row into any kind of record.
local function mergeItem(ctx, it, real, view)
    local snap, history, day, from = ctx.snap, ctx.history, ctx.day, ctx.from
    local packAfter = ctx.repack and not F.Data.isOpen(real)
    local rec = view and it.siteHistory and real and F.Data.mergeView(real, day, view) or nil
    local record = rec or real
    local known = record and F.Market.usual(record)
    if stranger(ctx) and not (U.finite(known) and known > 0) then
        -- nil leaves every price of the item out (see S.vouched); a vouched price checks them.
        known = S.vouched(ctx, it.key, it.m) or -1
    end
    -- The cheapest price is checked on its own and the units sold are bounded: a trusted usual
    -- price carried 1c as the cheapest and 10^12 units sold, and the day records keep the lower
    -- price and the higher count, which own scans never undo. A stranger's listed counts are
    -- checked against the player's own (checkedUnits), so they cannot lift that bound.
    local strange = stranger(ctx)
    local most = strange and knownUnits(record, ctx.from, ctx.now)
    local current = trustedPrice(it.m, known)
        and {
            m = it.m,
            min = trustedPrice(it.min, known) and it.min or nil,
            n = listedUnits(it.n, strange, most),
        }
    local records = it.days
    local chart, hours, forecast, soldHours, soldDays, profile, filled
    if it.historyText then
        ctx.dayScratch = ctx.dayScratch or { days = {}, rows = {} }
        records = dayRecords(it.historyText, snap.oldSales, false, nil, ctx.dayScratch)
    elseif it.siteHistory then
        -- An item the history lacks gets the whole month, not just the new days.
        local since = type(history[it.key]) == "table" and ctx.siteSince or nil
        ctx.dayScratch = ctx.dayScratch or { days = {}, rows = {} }
        records, chart, hours, forecast, soldHours, soldDays, profile, filled =
            dayRecords(it.siteHistory, snap.oldSales, true, since, ctx.dayScratch)
    end
    local days = it.siteHistory and records or {}
    local dayCount = 0
    for _, d in ipairs(records or {}) do
        local min = trustedPrice(d.min, known) and d.min or nil
        if (d.m and trustedPrice(d.m, known)) or (not d.m and min) then
            local n = listedUnits(d.n, strange, most)
            dayCount = dayCount + 1
            if it.siteHistory then
                d.min, d.n, d.s = min, n, sold(d.s, n)
                days[dayCount] = d
            else
                days[dayCount] = { o = d.o, m = d.m, min = min, n = n, s = sold(d.s, n) }
            end
        elseif snap.site and d.m then
            -- A spike outside the trading guard may still be shown on the chart.
            chart = chart or {}
            chart[d.o] = d.m
        end
    end
    if it.siteHistory then
        for i = #days, dayCount + 1, -1 do
            days[i] = nil
        end
    end
    if snap.site and not current and U.finite(it.m) and it.m > 0 then
        chart, hours = chart or {}, hours or {}
        chart[0], hours[0] = it.m, it.m
    end
    -- Gear named in another language matches no lot here (U.otherLanguage): shared scans from
    -- such clients filled the saved data with entries nothing reads.
    if (current or #days > 0 or chart or hours) and (U.numbered(it.key) or not U.otherLanguage(it.key)) then
        local h = record
        if type(h) ~= "table" then
            h = {}
            history[it.key] = h
            F.Scan.historyAdded(history)
            S.historyChanged(history, it.key)
        elseif not snap.site then
            S.noteChange(history, it.key)
        end
        if profile then
            profile.at = snap.at
            h.hp = profile
        end
        if filled then
            h.fd = day - filled
        end
        -- A pack of this very time gave the item its price already: an import cut short, and a corrected pack
        -- read from its start since. The correction replaces it, as after an import that ended.
        local again = ctx.refresh or snap.site and type(h.shared) == "table" and h.shared.at == snap.at
        local soldBefore = snap.site and not soldHours and not again and siteSoldOn(h, day)
        if current then
            if
                not ctx.own
                and (type(h.shared) ~= "table" or snap.at > (h.shared.at or 0) or again and snap.at == h.shared.at)
            then
                local q = h.shared
                -- Not when the pack gives that hour again, as every hourly one does.
                if
                    ctx.previousSiteHour
                    and not (hours and hours[math.floor(snap.at / 3600) - ctx.previousSiteHour])
                    and type(q) == "table"
                    and q.at == ctx.previousSiteAt
                    and q.from == "community"
                then
                    h.siteHours = F.Market.ringPut(h.siteHours, ctx.previousSiteHour, q.m, F.Market.HOURS_KEPT)
                end
                h.shared = { at = snap.at, m = current.m, min = current.min, n = current.n, from = from }
                if forecast then
                    h.shared.perDay, h.shared.hours = forecast.perDay, forecast.hours
                end
            end
            S.mergeDay(h, day, current, ctx.own, snap.site)
            if not again and ((current.n or 0) >= 10 or h.t) then
                F.Market.recordTiming(h, current.m, snap.at)
            end
        end
        -- Earlier days of the sender's history: every full scan of theirs is in them.
        for _, d in ipairs(days) do
            S.mergeDay(h, day - d.o, d, ctx.own, snap.site and (d.o > 0 or not current))
        end
        if soldDays then
            h.siteSoldDays = F.Market.ringMerge(h.siteSoldDays, day, soldDays, F.Market.MONTH_KEPT)
        end
        if soldHours then
            -- Website packs can be incremental.  Keep the hours already
            -- imported and merge the new offsets into that ring.
            h.siteSoldHours =
                F.Market.ringMerge(h.siteSoldHours, math.floor(snap.at / 3600), soldHours, F.Market.HOURS_KEPT)
        elseif soldBefore then
            -- A site without hourly sale records still sends today's units sold with every hourly
            -- update: the growth since the last update are the sales of this hour.
            local soldNow = siteSoldOn(h, day)
            if soldNow and soldNow > soldBefore then
                h.siteSoldHours = F.Market.ringAdd(
                    h.siteSoldHours,
                    math.floor(snap.at / 3600),
                    soldNow - soldBefore,
                    F.Market.HOURS_KEPT
                )
            end
        end
        if chart then
            h.sharedDays = F.Market.ringMerge(h.sharedDays, day, chart, F.Market.MONTH_KEPT)
        end
        if hours then
            h.siteHours = F.Market.ringMerge(h.siteHours, math.floor(snap.at / 3600), hours, F.Market.HOURS_KEPT)
        end
        F.Sniper.invalidateHistory(real or h)
        ctx.merged = ctx.merged + 1
    end
    if rec then
        local sale = ctx.sales and ctx.sales[it.key]
        if ctx.sales and sale ~= true then
            rec.community = sale and F.Raw.saleOf(sale, snap.at) or nil
            ctx.sales[it.key] = true
        end
        F.Data.mergeCommit(rec)
    end
    -- Even a rejected quote can open an item while checking the usual price.
    -- Check ownership here because a page can open a record between slices.
    if packAfter and F.Data.isOpen(history[it.key]) then
        F.Data.packHistory(history[it.key], true)
    end
end

S.MERGE_VIEW, S.MERGE_HOUR = true, true
function S.mergeSome(ctx, done)
    local items, history = ctx.snap.items, ctx.history
    -- Only the hours since the last pack: a packed record is merged through a stand-in that keeps it
    -- packed (Data.mergeView). The first pack after midnight changes yesterday's row and adds today's.
    local view = S.MERGE_VIEW and ctx.snap.site and ctx.siteSince and ctx.siteSince.days
    local hourly = S.MERGE_HOUR and view and not ctx.refresh
    while ctx.i <= #items do
        local it = items[ctx.i]
        local real = history[it.key]
        if not (hourly and real and it.siteHistory and mergeHour(ctx, it, real, view)) then
            mergeItem(ctx, it, real, view)
        end
        ctx.i = ctx.i + 1 -- after the work: an import an error ended goes on with this item
        if done and done() then
            return false
        end
    end
    return true
end

-- db.shareLog, newest first. `what`: "in", "sent", "none" (nobody asked, so nothing went) or "stopped".
-- `takers`: how many players asked for the scan. Whether it reached them the game does not tell.
local function note(what, how, who, items, takers)
    local log = type(F.db.shareLog) == "table" and F.db.shareLog or {}
    F.db.shareLog = log
    table.insert(log, 1, { what = what, how = how, who = who, items = items, takers = takers, t = F.Engine.clock() })
    log[S.LOG + 1] = nil
end
local function noteSend(what, m, items)
    note(what, m.channel, m.channel == "WHISPER" and m.target or nil, items or m.items, m.takers)
end

function S.mergeEnd(ctx)
    local snap, merged = ctx.snap, ctx.merged
    if merged > 0 then
        F.Analytics.onShared(snap.scope, snap.site)
        F.Advisor.onShared(snap.scope, snap.site)
    end
    F.Engine.changed()
    if ctx.own then
        return merged
    end
    table.insert(
        S.received,
        1,
        { from = ctx.from, at = snap.at, scope = snap.scope, items = merged, how = ctx.how, got = ctx.now }
    )
    while #S.received > 10 do
        table.remove(S.received)
    end
    if ctx.how ~= ctx.from then -- what Sync brought is named by its source in both (Raw.lua)
        note("in", ctx.how, ctx.from, merged)
    end
    return merged
end

-- Merges a scan in one go, where S.work takes slices. Returns the number of items merged, or nil and a reason.
function S.merge(snap, from, how)
    local ctx, why = S.mergeBegin(snap, from, how)
    if not ctx then
        return nil, why
    end
    S.mergeSome(ctx)
    return S.mergeEnd(ctx)
end

-- The item's record of `day`, kept in day order (at most F.Scan.DAYS records). `own`: the prices are
-- the player's own (lm/lmin), not the community's (cm/cmin).
function S.mergeDay(h, day, it, own, site)
    local fm, fmin = own and "lm" or "cm", own and "lmin" or "cmin"
    h.days = type(h.days) == "table" and h.days or {}
    for _, d in ipairs(h.days) do
        if d.d == day then
            U.dayOpen(d)
            local mine, shared = F.Data.daySales(d)
            if own and not d.lm then
                d.n = it.n
            end
            if it.min and (not d.min or it.min < d.min) then
                d.min = it.min
            end
            if site and it.m then
                -- Refresh a previous website observation, preserving the player's own scan.
                d.m, d.cm = d.lm or it.m, it.m
            end
            d.m = d.m or it.m
            d.n = d.n or it.n
            -- The day's prices from shared scans alone (own scans write lm/lmin).
            if it.min and (not d[fmin] or it.min < d[fmin]) then
                d[fmin] = it.min
            end
            d[fm] = d[fm] or it.m
            -- Units seen sold that day: the larger count (both saw the same market).
            if U.finite(it.s) and it.s > 0 then
                if own then
                    mine = math.max(mine or 0, it.s)
                else
                    shared = math.max(shared or 0, it.s)
                end
            end
            F.Data.setDaySales(d, mine, shared)
            return
        end
    end
    local pos = #h.days + 1
    for i, d in ipairs(h.days) do
        if d.d > day then
            pos = i
            break
        end
    end
    local rec = {
        d = day,
        min = it.min,
        m = it.m,
        n = it.n,
        s = U.finite(it.s) and it.s > 0 and it.s or nil,
    }
    rec[fm], rec[fmin] = it.m, it.min
    table.insert(h.days, pos, rec)
    F.Data.mergeTrim(h, F.Scan.DAYS)
end

-- Sending
function S.canSend()
    return C_ChatInfo ~= nil and C_ChatInfo.SendAddonMessage ~= nil
end

function S.register()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        -- A refused prefix leaves sharing silent; it must not stop the rest of login.
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, S.PREFIX)
    end
end

-- Build only for a click. Once written, only the offer or transfer owns the encoded data.
S.building = nil
local offer
local BUILD_OWNER = "share-build"
local function releaseBuild(b)
    if b and b.hold then
        F.Data.release(b.hold, BUILD_OWNER)
        b.hold = nil
    end
end

local function stopBuild()
    releaseBuild(S.building)
    S.building = nil
end

-- At logout even a sent question may still have a delayed callback. Its id no longer has a reader.
function S.cancelBuild()
    stopBuild()
    offer, S.asks = nil, {}
    S.outbox, outHead, outTail = {}, 1, 0
end

-- Adding a key can move the other keys in a Lua table. Restart the unfinished walk
-- before using next again, and keep the requests waiting for the result. `key`: the one added or
-- forgotten (Data.keyAdded).
S.historyRevision = setmetatable({}, { __mode = "k" })

-- The items of a house another player's scan or a new record changed, in order, for a list that works
-- out only those again (Advisor.houses). Each reader remembers how far it has read. A log that grew
-- past S.CHANGES starts over; a reader from before that has to work out everything.
S.CHANGES = 3000
local changeLogs = setmetatable({}, { __mode = "k" })
function S.noteChange(history, key)
    local log = changeLogs[history]
    if not log or #log.keys >= S.CHANGES then
        log = { base = log and log.base + #log.keys or 0, keys = {} }
        changeLogs[history] = log
    end
    log.keys[#log.keys + 1] = key or false
end
-- How far the log of a house goes.
function S.changeCount(history)
    local log = changeLogs[history]
    return log and log.base + #log.keys or 0
end
-- Adds the items changed after `from` to `out`. False when the log no longer tells.
function S.changesSince(history, from, out)
    local log = changeLogs[history]
    if not log then
        return from == 0
    elseif from < log.base then
        return false
    end
    for i = from - log.base + 1, #log.keys do
        if not log.keys[i] then
            return false
        end
        out[log.keys[i]] = true
    end
    return true
end

function S.historyChanged(history, key)
    S.historyRevision[history] = (S.historyRevision[history] or 0) + 1
    S.noteChange(history, key)
    F.Data.keyAdded(history, key)
    local b = S.building
    if b and b.history == history and not b.group then
        b.restart = true
        releaseBuild(b)
    end
end

-- Reads the records in place (Data.reading): the text needs every item's days once, and an item
-- unpacked for it stayed in memory until the repack.
local function buildSome(b, last, done)
    while true do
        local key, h = next(b.history, b.cursor)
        if key == nil then
            return true
        end
        b.cursor = key
        local it, n
        if type(key) == "string" then
            it, n = snapItem(key, h, last, b.day, b.scratch)
        end
        if it then
            local line = record(it, true, n, b.scratch.encoded)
            b.count = b.count + 1
            b.bytes = b.bytes + #line + (b.count > 1 and 1 or 0)
            if b.bytes > b.most then
                return true
            end
            local prefix = key:sub(1, 4)
            local group = b.records[prefix]
            if not group then
                group = {}
                b.records[prefix] = group
                b.prefixes[#b.prefixes + 1] = prefix
            end
            group[#group + 1], group[key] = key, line
        end
        if done and done() then
            return false
        end
    end
end

local function orderedText(b, done)
    if not b.group then
        table.sort(b.prefixes)
        b.group, b.out = 1, 0
    end
    while b.group <= #b.prefixes do
        local prefix = b.prefixes[b.group]
        local group = b.records[prefix]
        table.sort(group)
        if b.lastKey and group[1] < b.lastKey then
            b.resort = true
        end
        b.lastKey = group[#group]
        for _, key in ipairs(group) do
            b.out = b.out + 1
            b.keys[b.out] = group[key]
        end
        b.group = b.group + 1
        if done and done() then
            return nil
        end
    end
    if b.resort then
        local n = 0
        for _, group in pairs(b.records) do
            for _, key in ipairs(group) do
                n = n + 1
                b.keys[n] = key
            end
        end
        table.sort(b.keys)
        for i, key in ipairs(b.keys) do
            b.keys[i] = b.records[key:sub(1, 4)][key]
        end
    end
    return b.header .. U.concat(b.keys, ";")
end

-- The FF4 text of b.text, a block a call or more while the frame has time. "" when a block does not pack
-- or nobody would read it for its length.
local function packSome(b, done)
    if #b.text > S.PACKED_TEXT then
        return ""
    end
    b.blocks = b.blocks or { "FF" .. S.PACKED .. "|" .. S.enc(#b.text) }
    local n = #b.blocks
    while (n - 1) * S.BLOCK < #b.text do
        local packed = F.Compat.packText(b.text:sub((n - 1) * S.BLOCK + 1, n * S.BLOCK), true)
        if not packed or #packed > S.BLOCK_PACKED then
            return ""
        end
        n = n + 1
        b.blocks[n] = packed
        if done and done() and (n - 1) * S.BLOCK < #b.text then
            return nil
        end
    end
    return table.concat(b.blocks, "|")
end

-- Unpacks an FF4 text the same way: { text, pos, bytes, out }. Returns the FF3 text once whole, false
-- when it is not one, nil while there is more.
function S.unpackBegin(text)
    local bytes, pos = text:match("^%s*FF" .. S.PACKED .. "|([0-9A-Za-z]+)|()")
    bytes = bytes and #bytes <= 6 and S.dec(bytes)
    if not U.finite(bytes) or bytes < 1 or bytes > S.PACKED_TEXT then
        return nil
    end
    return { text = text, pos = pos, bytes = bytes, out = {} }
end
function S.unpackSome(u, done)
    local blocks = math.ceil(u.bytes / S.BLOCK)
    while #u.out < blocks do
        local stop = u.text:find("|", u.pos, true) or #u.text + 1
        if stop - u.pos > S.BLOCK_PACKED or stop == u.pos then
            return false
        end
        local plain = F.Compat.unpackText((u.text:sub(u.pos, stop - 1):gsub("%s", "")))
        local n = #u.out + 1
        if not plain or #plain ~= math.min(S.BLOCK, u.bytes - (n - 1) * S.BLOCK) then
            return false
        end
        u.out[n], u.pos = plain, stop + 1
        if done and done() and n < blocks then
            return nil
        end
    end
    local text = u.pos > #u.text and table.concat(u.out) or ""
    return text:find("^FF[123]|") and text or false
end

-- What a finished walk is sent as, until `done()`: the FF3 text, packed when it is too long, and the
-- sections. True once all are there.
local function writeSome(b, plain, done)
    if not b.text then
        b.text = orderedText(b, done)
        if not b.text then
            return false
        end
        -- The text holds all of it, and the next steps take seconds: 7 MB for a house of 45,000 items.
        b.records, b.keys = nil, nil
    end
    if not plain and not b.packed then
        b.packed = packSome(b, done)
        if not b.packed then
            return false
        end
    end
    if b.sections == nil and F.Compat.canCompress() then
        b.job = b.job or S.sectionsBegin(b.text)
        b.sections = S.sectionsSome(b.job, done)
        return b.sections ~= nil
    end
    return true
end

-- Returns the scan when ready. Each frame reads a slice unless the caller asks for it all at once.
function S.build(atOnce)
    local last = F.Scan.last
    if not F.db or not last or not last.at or not last.scope or last.partial then
        stopBuild()
        return nil
    end
    local id = last.scope .. "@" .. last.at
    if S.building and S.building.id ~= id then
        -- A scan completed while the player was sending the previous one.
        stopBuild()
        F.Engine.notify("share_changed")
        return nil
    end
    local done = not atOnce and budget(4, 400) or nil
    local b = S.building
    local history = F.Data.market(F.db, last.scope).history
    if not b or b.restart or b.history ~= history or b.cursor ~= nil and rawget(history, b.cursor) == nil then
        releaseBuild(b)
        local prefix = header(true, last.scope, last.at)
        b = {
            id = id,
            header = prefix,
            prefixes = {},
            bytes = #prefix,
            count = 0,
            scratch = { pool = {}, item = { days = {} }, encoded = {} },
            history = history,
            day = math.floor(last.at / 86400),
            -- Sections take a house of any size: a real one of 52,000 items is 4.2 MB as text and 82 sections.
            most = F.Compat.canCompress() and math.huge or S.CHUNK * S.MAX_PARTS,
            keys = {},
            records = {},
            after = b and b.after or {},
        }
        b.hold = F.Data.acquire(history, BUILD_OWNER)
        S.building = b
    end
    if not b.group then
        local ok, complete = pcall(F.Data.reading, buildSome, b, last, done)
        if not ok then
            releaseBuild(b)
            S.building = nil
            error(complete, 0)
        end
        if not complete then
            return nil
        end
    end
    local built = { id = id, scope = last.scope, at = last.at, items = b.count, total = math.ceil(b.bytes / S.CHUNK) }
    local plain = built.total <= S.MAX_PARTS
    if built.items > 0 and b.bytes <= b.most then
        local ok, whole = pcall(writeSome, b, plain, not atOnce and budget(4, 32, 1) or nil)
        if not ok then
            releaseBuild(b)
            S.building = nil
            error(whole, 0)
        end
        if not whole then
            return nil
        end
        if plain then
            built.text = b.text
        elseif b.packed ~= "" then
            built.packed, built.total = true, math.ceil(#b.packed / S.CHUNK)
            built.text = built.total <= S.MAX_PARTS and b.packed or nil
        end
        if b.sections then
            built.sections, built.parts = b.sections, 0
            for _, section in ipairs(b.sections) do
                built.parts = built.parts + math.ceil(#section / S.PART)
            end
        end
    end
    releaseBuild(b)
    F.Log.devTrace(
        "share.build",
        "items=%d parts=%d limit=%d oversized=%s",
        b.count,
        built.total,
        S.MAX_PARTS,
        tostring(built.total > S.MAX_PARTS)
    )
    S.building = nil
    for _, action in ipairs(b.after) do
        local ok, sent, why = pcall(action.run, built)
        if not ok then
            F.Engine.report(sent)
        elseif sent == false then
            F.Engine.notify(why)
        end
    end
    return built
end

-- A small scan can finish on the click. Otherwise step resumes the walk and reports its result.
local function whenBuilt(run, channel)
    local built = S.build()
    if built then
        return run(built)
    end
    if not S.building then
        return false, "no_scan"
    end
    table.insert(S.building.after, { run = run, channel = channel })
    return true, "share_queued"
end

-- Calls run(text) with the last scan for the text window, or run(nil) when it holds no items. Returns the
-- message to show when that did not happen yet. The game's edit box takes "|t" for a code of its own and leaves
-- it out of what the player copies, and until June 2027 a scan's time starts with a "t". "||" is copied as "|".
function S.exportText(run)
    local answered
    whenBuilt(function(built)
        answered = true
        run(built.items > 0 and (built.text or S.encode(S.snapshot())):gsub("|", "||") or nil)
    end)
    return not answered and (S.building and "share_writing" or "no_scan") or nil
end

-- Keep one reference to the scan per destination. A large scan can take over an hour
-- to send, and only the next part needs its own string.
local function queue(built, channel, target, sections)
    local transfer = {
        id = twoDigits(built.at) .. twoDigits(math.random(0, 1295)),
        channel = channel,
        target = target,
        items = built.items,
        text = not sections and built.text or nil,
        total = sections and built.parts or built.total,
        sent = 0,
    }
    if sections then
        transfer.sections, transfer.section, transfer.part = built.sections, 1, 1
    end
    outTail = outTail + 1
    S.outbox[outTail] = transfer
    F.Engine.changed()
    return transfer
end

-- The next message of a scan: a part of its text, or "!5" and a part of a section. Versions before 3.8.0
-- take the "!" for a word of the realm channel they do not know.
local function nextPart(m)
    if not m.sections then
        local from = m.sent * S.CHUNK
        return m.id .. ":" .. S.enc(m.sent + 1) .. ":" .. S.enc(m.total) .. ":" .. m.text:sub(from + 1, from + S.CHUNK)
    end
    local data, from = m.sections[m.section], (m.part - 1) * S.PART
    return "!5"
        .. m.id
        .. twoDigits(m.section)
        .. twoDigits(#m.sections)
        .. twoDigits(m.part)
        .. twoDigits(math.ceil(#data / S.PART))
        .. data:sub(from + 1, from + S.PART)
end

local function partSent(m)
    m.sent = m.sent + 1
    if m.sections then
        m.part = m.part + 1
        if (m.part - 1) * S.PART >= #m.sections[m.section] then
            m.section, m.part = m.section + 1, 1
        end
    end
end

local function outboxCount()
    return math.max(0, outTail - outHead + 1)
end

local function compactOutbox()
    local last = outTail
    if outHead <= 1 or outHead > last then
        return
    end
    local n = 0
    for i = outHead, last do
        n = n + 1
        S.outbox[n] = S.outbox[i]
    end
    for i = n + 1, last do
        S.outbox[i] = nil
    end
    outHead, outTail = 1, n
end

local function pushOutboxFront(message)
    if outHead > 1 then
        outHead = outHead - 1
        S.outbox[outHead] = message
    else
        outTail = outTail + 1
        for i = outTail, 2, -1 do
            S.outbox[i] = S.outbox[i - 1]
        end
        S.outbox[1] = message
    end
end

-- One whisper before the pieces of a scan.
function S.whisperFirst(target, text)
    pushOutboxFront({ channel = "WHISPER", target = target, text = text })
end

function S.messagesLeft()
    local count, items = 0, nil
    for i = outHead, outTail do
        local m = S.outbox[i]
        count = count + (m.total and m.total - m.sent or 1)
        items = items or m.items
    end
    return count, items
end

function S.busy()
    return S.building ~= nil or offer ~= nil or outboxCount() > 0 or next(S.asks) ~= nil
end

-- The scans waiting for their readers' answers, by the id in the question.
S.asks = {}

-- Someone who did not answer may have a version that reads only the text.
local function silentReader(ask)
    if ask.channel == "WHISPER" then
        return ask.answers == 0
    end
    return ask.channel == "GUILD" or not GetNumGroupMembers or ask.answers < GetNumGroupMembers() - 1
end

local function settle(id)
    local ask = S.asks[id]
    if not ask then
        return -- nobody has the name (S.onSystem)
    end
    if F.Engine.clock() < ask.till and silentReader(ask) then
        S.later(0.5, function()
            settle(id)
        end)
        return
    end
    S.asks[id] = nil
    F.Engine.changed()
    local built = ask.built
    local wanted = ask.takers > 0
    local silent, sections = silentReader(ask), wanted and built.sections
    -- The packed text is as long as three copies in sections, and only the two betas of 3.8.0 read it.
    local older = silent and not (built.packed and ask.answers > 0)
    local text = built.text and (older or wanted and not sections)
    if sections then
        queue(built, ask.channel, ask.target, true).takers = ask.takers
    end
    if text then
        local copy = queue(built, ask.channel, ask.target)
        copy.again, copy.takers = sections and true or nil, ask.takers
    elseif not sections then
        noteSend("none", ask, built.items)
        -- Without a text only the sections are left, and whoever reads those answers.
        F.Engine.notify((built.text or ask.answers > 0) and "share_declined" or "share_no_answer")
    end
end

local function askReaders(built, channel, target)
    local id = twoDigits(math.random(0, 1295)) .. twoDigits(math.random(0, 1295))
    S.asks[id] = {
        channel = channel,
        target = target,
        built = built,
        answers = 0,
        takers = 0,
        from = {},
    }
    pushOutboxFront({
        question = id,
        channel = channel,
        target = target,
        text = "!V|" .. id .. "|" .. esc(built.scope) .. "|" .. S.enc(built.at),
    })
    return true, "share_queued"
end

local function tick()
    return GetTime and GetTime() or F.Engine.clock()
end

-- Requests from old clients arrive within 2 s and those for FF5 within 4.5 s. Count from
-- the successful !H, because the client's throttle can hold the announcement for a while.
local function finishOffer()
    local o = offer
    if not o or tick() < o.untilTime then
        return
    end
    offer = nil
    if not o.sections and not o.text then
        noteSend("none", o, o.built.items)
        F.Engine.notify("share_declined")
        return
    end
    if o.sections then
        queue(o.built, "CHANNEL", S.channelID(), true).again = o.text
    end
    if o.text then
        queue(o.built, "CHANNEL", S.channelID())
    end
    S.outbox[outTail].takers = o.takers -- the copy that is not marked `again`
end

local function announce(built)
    local packed = (built.packed or built.sections) and S.PACKED or nil
    local _, message = S.control("H", built.scope, built.at, packed, built.sections and S.SECTIONS or nil)
    if not message then
        return false, "no_channel"
    end
    message.announcement = built
    return true, "share_queued"
end

-- Called by the four Send buttons. Check the destination before reading any history.
function S.send(channel, target)
    if not S.canSend() then
        return false, "error"
    end
    if channel == "CHANNEL" and not (F.db.settings.shareChannel and S.channelID()) then
        return false, "no_channel"
    end
    if channel == "GUILD" and not (IsInGuild and IsInGuild()) then
        return false, "no_guild"
    end
    if (channel == "PARTY" or channel == "RAID") and not (IsInGroup and IsInGroup()) then
        return false, "no_group"
    end
    target = target and target:match("^%s*(.-)%s*$")
    if channel == "WHISPER" and (not target or target == "") then
        return false, "share_name"
    end
    return whenBuilt(function(built)
        if built.items == 0 then
            return false, "no_scan"
        elseif not built.text and not built.sections then
            return false, "share_too_large"
        elseif channel == "CHANNEL" then
            return announce(built)
        elseif F.Compat.canCompress() then
            return askReaders(built, channel, target)
        end
        queue(built, channel, target)
        return true, "share_queued"
    end, channel)
end

-- Enum.SendAddonMessageResult: Success (0); AddonMessageThrottle (3) and ChannelThrottle (8) refuse
-- a message for now, anything else for good. Older clients return nothing, or true.
local function outcome(ok, result)
    local R = Enum and Enum.SendAddonMessageResult or {}
    if not ok then
        return "failed"
    elseif result == nil or result == true or result == (R.Success or 0) then
        return "sent"
    elseif result == (R.AddonMessageThrottle or 3) or result == (R.ChannelThrottle or 8) then
        return "wait"
    end
    return "failed"
end

-- The messages that may go now: one more every S.PACE seconds, up to S.BURST after a pause. A client
-- that does not say whether it refused a message gets one at a time: a lost part ends a scan.
local function spend(now, whisper)
    local tells = Enum and Enum.SendAddonMessageResult
    local most = tells and S.BURST or 1
    local pace = whisper and tells and now >= (S.slowUntil or 0) and S.WHISPER_PACE or S.PACE
    local passed = S.sentAt and math.max(0, now - S.sentAt) / pace or most
    local left = math.min(most, (S.allowance or most) + passed) - 1
    S.allowance, S.sentAt = left, now
    S.nextSend = left >= 1 and now or now + (1 - left) * pace
end

-- One message a call (S.step, every frame) while the allowance lasts, then one per S.PACE seconds.
local function stepOutbox(now)
    if outboxCount() == 0 or now < (S.nextSend or 0) then
        return
    end
    local m = S.outbox[outHead]
    local whisper = m.channel == "WHISPER"
    spend(now, whisper)
    -- A channel's number can change while a message waits (S.toBack): the old one may be General's now.
    local target, how = m.target, "failed"
    if m.channel == "CHANNEL" then
        target = S.channelID()
    end
    if m.channel ~= "CHANNEL" or target then
        local text = m.total and nextPart(m) or m.text
        how = outcome(pcall(C_ChatInfo.SendAddonMessage, S.PREFIX, text, m.channel, target))
    end
    if F.qaSession then
        F.qaSession.sent(how)
    end
    if how == "wait" then
        S.allowance, S.nextSend = 0, now + S.PACE
        S.slowUntil = whisper and now + S.SLOW or S.slowUntil
        return
    end
    if m.total and how == "sent" then
        partSent(m)
    end
    -- A refused part ends this transfer. Later transfers may still complete.
    if not m.total or how == "failed" or m.sent == m.total then
        S.outbox[outHead] = nil
        outHead = outHead + 1
        if outHead > outTail then
            S.outbox, outHead, outTail = {}, 1, 0
        elseif outboxCount() <= 1 then
            -- Keep the public compatibility view contiguous when only one transfer remains. Large
            -- queues still advance by a cursor, while old callers can keep using #outbox and [1].
            compactOutbox()
        end
        if m.question then
            local ask = S.asks[m.question]
            if ask and how == "sent" then
                ask.till = F.Engine.clock() + S.ANSWER
                settle(m.question)
            else
                S.asks[m.question] = nil
                F.Engine.notify("error")
            end
        elseif m.announcement and how == "sent" then
            local wait = S.ANSWER + 2
            offer = { channel = "CHANNEL", built = m.announcement, untilTime = tick() + wait, from = {}, takers = 0 }
            S.later(wait, finishOffer)
        elseif m.total and how == "sent" and not m.again then
            noteSend("sent", m)
            F.Engine.notify("share_sent")
        elseif (m.total or m.announcement) and how ~= "sent" then
            if m.total and not m.again then
                noteSend("stopped", m)
            end
            F.Engine.notify("error")
        end
    end
    F.Engine.dirty = true -- the count of messages left; no price changed
end

-- CHAT_MSG_SYSTEM. The client takes a whisper to any name, and only this line tells that nobody online has
-- it: the whole scan went out, with one such line for each of its messages. In WoW Forever a first name
-- without its surname is nobody's.
function S.onSystem(text)
    if U.secret(text) or type(text) ~= "string" or not S.busy() then
        return
    end
    local pattern = U.globalPattern(ERR_CHAT_PLAYER_NOT_FOUND_S)
    local name = pattern and text:match(pattern)
    if not name then
        return
    end
    local function absent(m)
        return m.channel == "WHISPER" and U.fold(m.target) == U.fold(name)
    end
    local kept, stopped = {}, false
    for i = outHead, outTail do
        local m = S.outbox[i]
        if absent(m) then
            stopped = stopped or m.total ~= nil
            if m.total and not m.again then
                noteSend("stopped", m)
            end
        else
            kept[#kept + 1] = m
        end
    end
    S.outbox, outHead, outTail = kept, 1, #kept
    for id, ask in pairs(S.asks) do
        if absent(ask) then
            S.asks[id], stopped = nil, true
        end
    end
    if stopped then
        F.Engine.notify("share_no_player")
        F.Engine.changed()
    end
end

-- Receiving
function S.isSelf(sender)
    local name = Ambiguate and Ambiguate(sender, "none") or sender
    return F.AH.isPlayer(name) -- with the surname too
end

-- A scan read only in part is not in the history, so it can be received or pasted again.
local function unread(merge)
    F.db.sharedSeen[merge.snap.scope .. "@" .. merge.snap.at] = nil
end

-- The scans arriving in sections, one a sender: { id, sections, missing = sections not here yet, left = not
-- merged yet, parts, last, from, how, merge, broken }.
S.streams = {}

-- `stream` will not bring its whole scan. When its first sections still wait to be merged, mergeSection
-- marks the scan unread.
local function breakStream(stream)
    if not stream.broken then
        stream.broken = true
        if stream.merge then
            unread(stream.merge)
        end
    end
end

local function dropStream(sender)
    local stream = S.streams[sender]
    S.streams[sender] = nil
    if stream and stream.missing > 0 then
        breakStream(stream)
    end
end

local function dropIdleStreams()
    local now = F.Engine.clock()
    for sender, stream in pairs(S.streams) do
        if now - stream.last > S.TIMEOUT then
            dropStream(sender)
        end
    end
    if next(S.streams) then
        S.later(60, dropIdleStreams, "streams")
    end
end

local queuePending
local function onSection(text, channel, sender)
    local id, section, sections, part, parts, data = text:match("^!5(....)(..)(..)(..)(..)(.+)$")
    section, sections, part, parts = S.dec(section or ""), S.dec(sections or ""), S.dec(part or ""), S.dec(parts or "")
    if
        not (section and sections and part and parts)
        or section < 1
        or section > sections
        or sections > S.MOST_SECTIONS
        or part < 1
        or part > parts
        or parts > math.ceil(S.BLOCK_PACKED / S.PART)
    then
        return
    end
    local stream = S.streams[sender]
    if not stream or stream.id ~= id then
        dropStream(sender)
        local name = Ambiguate and Ambiguate(sender, "none") or sender
        stream = { id = id, sections = sections, parts = {}, sender = sender, from = name, how = channel }
        stream.missing, stream.left = sections, sections
        S.streams[sender] = stream
        S.later(60, dropIdleStreams, "streams")
    end
    stream.last = F.Engine.clock()
    local got = stream.parts[section]
    if stream.refused or stream.sections ~= sections or got == false or got and got.total ~= parts then
        return
    end
    got = got or { total = parts, count = 0 }
    stream.parts[section] = got
    if not got[part] then
        got[part], got.count = data, got.count + 1
    end
    if got.count == parts then
        stream.parts[section], stream.missing = false, stream.missing - 1
        queuePending({ stage = "section", stream = stream, data = table.concat(got) })
    end
end

-- CHAT_MSG_ADDON
function S.onMessage(prefix, text, channel, sender)
    if
        prefix ~= S.PREFIX
        or type(text) ~= "string"
        or U.secret(text)
        or (sender ~= nil and U.secret(sender))
        or not F.db
    then
        return
    end
    if type(sender) ~= "string" or sender == "" then
        return
    end
    if text:sub(1, 2) == "!T" then
        S.onCheck(text, sender)
        return
    end
    if S.isSelf(sender) then
        return
    end
    if channel == "CHANNEL" and not F.db.settings.shareChannel then
        return
    end
    local sections = text:sub(1, 2) == "!" .. S.SECTIONS
    if text:sub(1, 1) == "!" and not sections then
        S.onControl(text, sender, channel)
        return
    end
    if not F.db.settings.shareReceive then
        return
    end
    if sections then
        onSection(text, channel, sender)
        return
    end
    local id, seq, total, payload = text:match("^(%w+):(%w+):(%w+):(.*)$")
    seq, total = S.dec(seq or ""), S.dec(total or "")
    if not id or not seq or not total or seq < 1 or seq > total or total > S.MAX_PARTS then
        return
    end
    -- A scan is dropped when its parts stop coming, not after a fixed time: one part a second, a
    -- scan of 1 000 parts takes 17 minutes.
    local now = F.Engine.clock()
    for k, r in pairs(S.inbox) do
        if now - r.last > S.TIMEOUT then
            S.inbox[k] = nil
        end
    end
    local key = sender .. "/" .. id
    local r = S.inbox[key]
    -- All chunks of a transfer must agree on its size. Counting an out-of-range chunk against
    -- the first size could complete a sparse parts table, which table.concat cannot read.
    if r and r.total ~= total then
        return
    end
    if not r then
        -- A sender sends one scan after another: the missing parts of its scan before are not
        -- coming. One scan per sender also bounds what a sender can make this player hold.
        for k, old in pairs(S.inbox) do
            if old.sender == sender then
                S.inbox[k] = nil
            end
        end
        r = { parts = {}, got = 0, total = total, last = now, sender = sender, stream = S.streams[sender] }
        S.inbox[key] = r
        dropStream(sender)
    end
    -- The text for older versions follows the sections: who has the scan does not collect it again. Until
    -- the last section is merged its parts are kept, because that section may turn out damaged.
    if seq == 1 then
        local scope, at = payload:match("^FF%d|([^|]+)|([0-9a-z]+)|")
        r.held = at ~= nil and held(unesc(scope), S.dec(at))
    end
    local stream = r.stream
    if r.held and not (stream and (stream.broken or stream.left > 0 and not stream.refused)) then
        r.last, r.parts, r.got = now, {}, 0
        return
    end
    if not r.parts[seq] then
        r.parts[seq] = payload
        r.got = r.got + 1
        r.last = now
    end
    if r.got >= r.total then
        S.inbox[key] = nil
        local name = Ambiguate and Ambiguate(sender, "none") or sender
        -- Decoded and merged a slice per frame (S.work): a scan of 20 000 items took over 100 ms in
        -- one go, a stall when it arrived.
        queuePending({ text = table.concat(r.parts, "", 1, r.total), from = name, how = channel })
    end
end

-- Received scans waiting to be decoded and merged, and the one being worked.
S.pending = {}
local pendingHead, pendingTail = 1, 0
local function pendingCount()
    return math.max(0, pendingTail - pendingHead + 1)
end
queuePending = function(message)
    pendingTail = pendingTail + 1
    S.pending[pendingTail] = message
end
local function compactPending()
    if pendingHead <= 1 or pendingHead > pendingTail then
        return
    end
    local n = 0
    for i = pendingHead, pendingTail do
        n = n + 1
        S.pending[n] = S.pending[i]
    end
    for i = n + 1, pendingTail do
        S.pending[i] = nil
    end
    pendingHead, pendingTail = 1, n
end

-- The merge of a section that was read: the first checks the scan, the others go on with it.
local function mergeSection(stream, snap)
    local merge = stream.merge
    if not merge then
        merge = not stream.refused and S.mergeBegin(snap, stream.from, stream.how) or nil
        stream.merge, stream.refused = merge, not merge
        if merge and stream.broken then
            unread(merge)
        end
        return merge
    end
    if not house(snap.scope) or ownScope(snap.scope) ~= merge.snap.scope or snap.at ~= merge.snap.at then
        return nil
    end
    snap.scope = merge.snap.scope
    merge.snap, merge.i, merge.now = snap, 1, F.Engine.clock()
    merge.history = F.Data.market(F.db, snap.scope).history
    return merge
end

function S.work()
    local w = S.working
    if not w then
        local next = S.pending[pendingHead]
        if not next then
            return
        end
        S.pending[pendingHead] = nil
        pendingHead = pendingHead + 1
        if pendingHead > pendingTail then
            S.pending, pendingHead, pendingTail = {}, 1, 0
        elseif pendingCount() <= 1 then
            compactPending()
        end
        w = next.stage and next
        if not w then
            local packed = S.unpackBegin(next.text)
            local ctx = packed or S.decodeBegin(next.text)
            if not ctx then
                return
            end
            w = { stage = packed and "unpack" or "decode", ctx = ctx, from = next.from, how = next.how }
        end
        S.working = w
    end
    if w.stage == "unpack" then
        local text = S.unpackSome(w.ctx, budget(4, 1, 1))
        if text == nil then
            return
        end
        w.stage, w.ctx = "decode", text and S.decodeBegin(text)
        if not w.ctx then
            S.working = nil
        end
        return
    end
    local done = budget(4, 400)
    if w.stage == "section" then
        w.ctx = w.ctx or S.sectionBegin(w.data)
        local whole = false
        if w.ctx then
            whole = S.sectionSome(w.ctx, done)
        end
        if whole == nil then
            return
        end
        w.stage, w.ctx = "merge", whole and mergeSection(w.stream, w.ctx.snap)
        if not w.ctx then
            S.working = nil
            -- Refused: the scan is here already, or not wanted. Anything else is a damaged section.
            if not w.stream.refused then
                breakStream(w.stream)
            end
        end
        return
    end
    if w.stage == "decode" then
        -- The days of an item stay text until it is merged: as tables they held 57 MB for one house.
        w.ctx.strict = true
        if not S.decodeSome(w.ctx, done, math.huge) then
            return
        end
        if w.ctx.damaged or #w.ctx.snap.items == 0 then
            -- A paste reserves its time at the click. Let the player paste the whole scan again.
            if w.merge then
                unread(w.merge)
                F.Engine.notify("share_invalid")
            end
            S.working = nil
            return
        end
        w.merge = w.merge or S.mergeBegin(w.ctx.snap, w.from, w.how)
        if not w.merge then
            S.working = nil
            return
        end
        w.stage, w.ctx = "merge", w.merge
        return
    end
    if not S.mergeSome(w.ctx, done) then
        return
    end
    S.working = nil
    local stream = w.stream
    if stream then
        stream.left = stream.left - 1
        if stream.left > 0 then
            F.Engine.changed()
            return
        end
        if S.streams[stream.sender] == stream then
            S.streams[stream.sender] = nil
        end
    end
    if S.mergeEnd(w.ctx) then
        F.Engine.notify("share_received")
    end
end

-- A scan copied from a release before 0x38 lost the "|t" of its time (S.exportText). Nothing else is
-- missing from it, so the "|t" is put back.
local function mendTime(text)
    for side in pairs(F.Engine.SIDES) do
        local head = "^(%s*FF%d|[^|]+%-" .. side .. ")(%w%w%w%w%w|)"
        if text:find(head) then
            return (text:gsub(head, "%1|t%2"))
        end
    end
    return text
end

-- Import of a pasted text. Returns true when it is a scan the history lacks, or nil and a reason. Its
-- items are then read a slice per frame (S.work): the 34,000 of one house took seconds in one go.
function S.import(text)
    if type(text) ~= "string" or U.secret(text) then
        return nil, "share_invalid"
    end
    text = mendTime((text:gsub("||", "|")))
    local packed = S.unpackBegin(text)
    if packed then
        text = S.unpackSome(packed)
    end
    local ctx = S.decodeBegin(text)
    if not ctx or ctx.pos > #ctx.body then
        return nil, "share_invalid"
    end
    local merge, why = S.mergeBegin(ctx.snap, "text", "import")
    if not merge then
        return nil, why
    end
    queuePending({ stage = "decode", ctx = ctx, merge = merge })
    return true
end

-- At logout.
function S.dropUnread()
    local function drop(w)
        local merge = w and (w.merge or w.stream and w.stream.merge)
        if merge then
            unread(merge)
        end
    end
    drop(S.working)
    for i = pendingHead, pendingTail do
        drop(S.pending[i])
    end
    for _, stream in pairs(S.streams) do
        drop(stream)
    end
end

-- The realm channel
S.waits = {} -- delayed answers: { at, run, id }
local firstWait
S.asked = {} -- "<holder>@<time>" -> when a request for it was seen or sent
S.offers = {} -- "<holder>@<time>" -> { at = when it was announced, reads = 4 or 5: packed or in sections }
S.coming = {} -- "<scope>@<time>" -> when a player asked to send it and was told yes

function S.channelID()
    if not GetChannelName then
        return nil
    end
    local id = GetChannelName(S.CHANNEL)
    return not F.Util.secret(id) and id and id > 0 and id or nil
end

-- A channel of the game itself (General, Trade, LocalDefense: PermanentChatChannelType.Zone), as
-- opposed to one the player joined. Unknown is not the game's: a player's channel is never moved.
local function gameChannel(name)
    local info = C_ChatInfo and C_ChatInfo.GetChannelInfoFromIdentifier
    local zone = Enum and Enum.PermanentChatChannelType and Enum.PermanentChatChannelType.Zone
    if not info or not zone or F.Util.secret(name) or type(name) ~= "string" then
        return false
    end
    local ok, channel = pcall(info, name)
    return ok and type(channel) == "table" and channel.channelType == zone or false
end
S.gameChannel = gameChannel

-- The client keeps the numbers of the game's channels (General may be saved as 3), so a join takes
-- the first free one, often 1: ours then changes places with each of the game's channels after it.
-- Those move back towards the numbers they had. A channel the player joined keeps its number: a
-- swap with it moved it (the player's /4 became /3, and /4 went to the hidden channel).
function S.toBack()
    local swap = C_ChatInfo and C_ChatInfo.SwapChatChannelsByChannelIndex
    local current = S.channelID()
    if not S.joined or not swap or not current or not GetChannelList then
        return
    end
    local list = { GetChannelList() } -- number, name, disabled; by number
    for i = 1, #list, 3 do
        local after = list[i]
        if not F.Util.secret(after) and type(after) == "number" and after > current and gameChannel(list[i + 1]) then
            if not pcall(swap, current, after) or S.channelID() ~= after then
                return
            end
            current = after
        end
    end
end

local function ownChannel(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if not F.Util.secret(v) and type(v) == "string" and v:lower():find(S.CHANNEL:lower(), 1, true) then
            return true
        end
    end
    return false
end

-- The channel never shows in a chat window, and its join and leave notices stay out of chat.
function S.hide()
    -- The client's own function, not the chat frame's RemoveChannel: that method writes into the
    -- game's table from addon code, and the game may then block its own calls in the addon's name.
    if RemoveChatWindowChannel then
        for i = 1, (NUM_CHAT_WINDOWS or 10) do
            pcall(RemoveChatWindowChannel, i, S.CHANNEL)
        end
    end
    if not S.filtered then
        local add = ChatFrame_AddMessageEventFilter or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
        if add then
            local function filter(_, _, ...)
                return ownChannel(...)
            end
            add("CHAT_MSG_CHANNEL_NOTICE", filter)
            add("CHAT_MSG_CHANNEL_NOTICE_USER", filter)
            add("CHAT_MSG_CHANNEL", filter)
            S.filtered = true
        end
    end
end

S.JOIN_TRIES = 12

-- Joins the channel (setting shareChannel) and asks who has a newer scan.
function S.join()
    if not F.db or not F.db.settings.shareChannel or not S.canSend() then
        return false
    end
    if not S.channelID() then
        local first = GetChannelList and GetChannelList()
        if F.Util.secret(first) or first ~= 1 then
            if (S.joinTries or 0) < S.JOIN_TRIES then
                S.joinTries = (S.joinTries or 0) + 1
                S.later(5, S.join, "join")
            end
            return false
        end
        local join = JoinTemporaryChannel or JoinChannelByName
        if not join then
            return false
        end
        pcall(join, S.CHANNEL)
    end
    S.hide()
    S.joinTries = 0
    S.joined = true
    S.later(3, function()
        S.toBack()
        S.ask()
    end)
    return true
end

function S.leave()
    offer = nil
    local after = S.building and S.building.after
    if after then
        for i = #after, 1, -1 do
            if after[i].channel == "CHANNEL" then
                table.remove(after, i)
                if #after == 0 then
                    stopBuild()
                end
            end
        end
    end
    local kept = {}
    for i = outHead, outTail do
        if S.outbox[i].channel ~= "CHANNEL" then
            kept[#kept + 1] = S.outbox[i]
        end
    end
    S.outbox, outHead, outTail = kept, 1, #kept
    if S.joined and LeaveChannelByName then
        pcall(LeaveChannelByName, S.CHANNEL)
    end
    S.joined = false
end

-- CHAT_MSG_CHANNEL_NOTICE: the game re-adds a joined channel to the chat windows.
function S.onChannelNotice(notice, _, _, name)
    if not F.Util.secret(notice) and (notice == "YOU_JOINED" or notice == "YOU_CHANGED") then
        if S.joined then
            S.later(2, S.toBack, "toBack")
        elseif F.db and F.db.settings.shareChannel then
            S.later(3, S.join, "join")
        end
    end
    if not F.Util.secret(name) and type(name) == "string" and ownChannel(name) then
        S.hide()
    end
end

function S.later(seconds, run, id)
    if id then
        for _, w in ipairs(S.waits) do
            if w.id == id then
                return
            end
        end
    end
    local at = tick() + seconds
    firstWait = firstWait and math.min(firstWait, at) or at
    S.waits[#S.waits + 1] = { at = at, run = run, id = id }
end

local function runWaits(now)
    local due = {}
    firstWait = nil
    for i = #S.waits, 1, -1 do
        if now >= S.waits[i].at then
            due[#due + 1] = table.remove(S.waits, i)
        elseif not firstWait or S.waits[i].at < firstWait then
            firstWait = S.waits[i].at
        end
    end
    for _, w in ipairs(due) do
        local ok, err = pcall(w.run)
        if not ok then
            F.Engine.report(err)
        end
    end
end

-- The newest scan time of a house the player holds: own scan or a merged shared one.
function S.newest(scope)
    local newest = 0
    local last = F.Scan.last
    if last and last.scope == scope and last.at then
        newest = last.at
    end
    for id in pairs(F.db and F.db.sharedSeen or {}) do
        local s, at = tostring(id):match("^(.*)@(%d+)$")
        local t = tonumber(at) or 0
        if s == scope and t > newest then
            newest = t
        end
    end
    for _, r in ipairs(S.received) do
        if r.scope == scope and (r.at or 0) > newest then
            newest = r.at
        end
    end
    return newest
end

function S.control(kind, ...)
    local id = S.channelID()
    if not id or not F.db or not F.db.settings.shareChannel then
        return false
    end
    local parts = { "!" .. kind }
    for _, v in ipairs({ ... }) do
        parts[#parts + 1] = type(v) == "number" and S.enc(v) or esc(tostring(v))
    end
    -- Control messages go before the pieces of a scan.
    local message = { channel = "CHANNEL", target = id, text = table.concat(parts, "|") }
    pushOutboxFront(message)
    return true, message
end

function S.ask()
    if not F.db or not F.db.settings.shareReceive then
        return
    end
    local scope = F.Engine.scope()
    S.control("Q", scope, S.newest(scope))
end

-- What is kept of the channel's messages, which name anyone, is used for 120 s.
local function forget(list, now)
    for k, t in pairs(list) do
        if now - (type(t) == "table" and t.at or t) > 120 then
            list[k] = nil
        end
    end
end

-- !V: whether this player wants the scan another is about to send.
local function answerSender(id, scope, at, sender)
    local now = F.Engine.clock()
    if not F.Compat.canCompress() or not id:find("^%w+$") or not at or outboxCount() > 20 then
        return
    end
    local wanted = F.db.settings.shareReceive
        and house(scope)
        and now - at <= S.MAX_AGE
        and at <= now + S.FUTURE
        and not held(scope, at)
    if wanted then
        forget(S.coming, now)
        S.coming[ownScope(scope) .. "@" .. at] = now
    end
    S.whisperFirst(sender, "!W|" .. id .. "|" .. (wanted and S.SECTIONS or 0))
end

function S.onControl(text, sender, channel)
    local fields = {}
    for v in (text .. "|"):gmatch("([^|]*)|") do
        fields[#fields + 1] = v
    end
    local kind = fields[1]
    if kind == "!V" then
        answerSender(fields[2] or "", unesc(fields[3] or ""), S.dec(fields[4] or ""), sender)
        return
    elseif kind == "!W" then
        local ask = S.asks[fields[2]]
        if ask and ask.till and not ask.from[sender] then
            ask.from[sender], ask.answers = true, ask.answers + 1
            if (S.dec(fields[3] or "") or 0) >= S.SECTIONS then
                ask.takers = ask.takers + 1
            end
        end
        return
    end
    if channel ~= "CHANNEL" or not F.db.settings.shareChannel then
        return
    end
    if kind == "!G" or kind == "!S" then
        F.FarmShare.onMessage(kind, fields, sender) -- farming news, which older versions pass over
        return
    end
    local now = F.Engine.clock()
    if kind == "!H" then
        local name = Ambiguate and Ambiguate(sender, "none") or sender
        local scope, at = unesc(fields[2] or ""), S.dec(fields[3] or "")
        if not at or not house(scope) or at > now + S.FUTURE or now - at > S.MAX_AGE then
            return
        end
        -- Kept under the player's own realm name: a connected realm's scan is of the same house.
        local own = ownScope(scope)
        if not F.db.settings.shareReceive or own ~= F.Engine.scope() or at <= S.newest(own) + S.SAME_SCAN then
            return
        end
        local ask, id = name .. "@" .. at, own .. "@" .. at
        local reads = F.Compat.canCompress() and S.SECTIONS or S.PACKED
        local offered = math.min(reads, S.dec(fields[5] or "") or S.dec(fields[4] or "") or 0)
        S.offers[ask] = { at = now, reads = offered }
        -- After the older versions, which ask within 2 s: hearing this request would keep them silent.
        S.later((offered == S.SECTIONS and 2.5 or 0) + math.random() * 2, function()
            if
                F.db.settings.shareReceive
                and not (S.asked[ask] and now - S.asked[ask] <= 120)
                and not (S.coming[id] and now - S.coming[id] <= 120)
            then
                S.asked[ask] = now
                S.control("R", name, scope, at, reads)
            end
        end, "R" .. ask)
    elseif kind == "!R" then
        local holder, scope, at = unesc(fields[2] or ""), unesc(fields[3] or ""), S.dec(fields[4] or "")
        if not at then
            return
        end
        forget(S.asked, now)
        forget(S.offers, now)
        -- A request from a version that cannot read the copy this player would get does not bring it, so
        -- it must not keep this player from asking.
        local reads, other = S.dec(fields[5] or "") or 0, S.offers[holder .. "@" .. at]
        if not other or reads >= other.reads then
            S.asked[holder .. "@" .. at] = now
        end
        -- A request can select the format of a live offer, never start a build or a new offer.
        local built = offer and tick() < offer.untilTime and offer.built
        if not built or built.at ~= at or built.scope ~= scope or not F.AH.isPlayer(holder) then
            return
        end
        if reads >= S.SECTIONS and built.sections then
            offer.sections = true
        elseif built.text and (not built.packed or reads >= S.PACKED) then
            offer.text = true
        else
            return
        end
        if not offer.from[sender] then
            offer.from[sender], offer.takers = true, offer.takers + 1
        end
    end
end

-- Asked first, so a frame with nothing due builds no answer list.
local function waitDue(now)
    return #S.waits > 0 and (not firstWait or now >= firstWait)
end

function S.stepDue(now)
    return S.building ~= nil
        or S.working ~= nil
        or pendingHead <= pendingTail
        or outHead <= outTail and now >= (S.nextSend or 0)
        or waitDue(now)
end

function S.step(now)
    if waitDue(now) then
        runWaits(now)
    end
    if S.building then
        S.build()
    end
    stepOutbox(now)
    if S.working or pendingCount() > 0 then
        S.work()
    end
end
