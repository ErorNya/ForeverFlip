-- Full scans as they came from the server, for the Forever Flip Sync helper. Every auction of a full
-- scan is kept in scan order (which is the order the auctions were created), one line per auction.
-- The last scan stays in memory (R.fresh) until the player sends it (Settings, Scanning): R.send puts
-- it into ForeverFlipRaw and the reload writes the file. The helper uploads it to the community data
-- repository, where it is archived unchanged and summarised for everyone.
--
-- Line format (decimal numbers, empty when unknown):
--   itemID,count,buyout,minBid,bid,timeLeftBand,own,kind,name
-- buyout is for the whole stack; timeLeftBand is 0 (< 30 min) to 3 (> 12 h); own is 1 for the
-- player's own auction when the server tells; kind is c (commodity), i (item) or g (gear), empty
-- while the game has not loaded the item; name is the full item name, for gear only. On Retail it
-- starts with the item level ("@610:Oilskin Vest"), and a caged pet carries its species ("p1155").
local F = ForeverFlip
local U = F.Util
local R = {}
F.Raw = R

R.FORMAT = "FFR1"
-- Sent scans that wait for the helper, for a player who sends from several houses while it is not
-- running. Each one is several megabytes, read at every login and written at every logout: eight of
-- them were 62 of a 114 MB saved file.
R.KEEP = 3
-- The helper and the data repository refuse an older scan (ffscan.py, check).
R.SEND_AGE = 7 * 86400

-- Checksum of a scan ("seal"): the helper and the data repository recompute it and refuse a scan
-- whose lines were changed after the game read them. sync/ffscan.py computes the same numbers.
local P = 2147483647
local byte = string.byte
local POW4, POW3, POW2 = 31 ^ 4, 31 ^ 3, 31 ^ 2
-- Four bytes a step, one remainder per step: h stays below P (2^31), and 31^4 * 2^31 plus the bytes
-- stays below 2^53, so the double holds every step exactly and the result is the byte-by-byte one.
-- Every line of a full scan (up to 290 000) is hashed while it is read: byte by byte it was a third
-- of the reading time.
local function hashPart(text, k, n, h)
    while k + 7 <= n do
        local a, b, c, d, e, f, g, i = byte(text, k, k + 7)
        -- Four bytes at once are exact in WoW's double precision numbers. This keeps the same
        -- byte-wise polynomial while cutting the multiply/modulo work for raw full scans in half.
        h = (h * POW4 + a * POW3 + b * POW2 + c * 31 + d) % P
        h = (h * POW4 + e * POW3 + f * POW2 + g * 31 + i) % P
        k = k + 8
    end
    if k + 3 <= n then
        local a, b, c, d = byte(text, k, k + 3)
        h = (h * POW4 + a * POW3 + b * POW2 + c * 31 + d) % P
        k = k + 4
    end
    while k <= n do
        h = (h * 31 + byte(text, k)) % P
        k = k + 1
    end
    return h
end

function R.hash(text)
    return hashPart(text, 1, #text, 0)
end

local function appendHash(seal, hash)
    return (seal * 1000003 + hash + 1) % P
end

function R.chain(seal, text)
    return appendHash(seal, R.hash(text))
end

-- a * b % P, exact: the plain product of two numbers below P does not fit a double.
local function mulmod(a, b)
    return ((a * math.floor(b / 65536)) % P * 65536 + a * (b % 65536)) % P
end
local unchain -- 1 / 1000003 modulo P
local function inverse()
    if not unchain then
        local result, base, power = 1, 1000003, P - 2
        while power > 0 do
            if power % 2 == 1 then
                result = mulmod(result, base)
            end
            base, power = mulmod(base, base), math.floor(power / 2)
        end
        unchain = result
    end
    return unchain
end

-- Kept scans go to the house `rename(scope)` names (D.rehome, D.joinSides). The seal ends with the
-- scope, so that last step is taken back and made again; a seal that did not match stays wrong.
function R.rehome(rename)
    local moved = false
    local scans = { R.fresh }
    for _, s in ipairs(R.saved()) do
        scans[#scans + 1] = s
    end
    for _, s in ipairs(scans) do
        local new = type(s) == "table" and rename(s.scope)
        if new then
            if s.seal and s.at and s.count then
                local tail = "|" .. s.at .. "|" .. s.count
                local rows = mulmod((s.seal - R.hash(s.scope .. tail) - 1) % P, inverse())
                s.seal = R.chain(rows, new .. tail)
            end
            s.scope, moved = new, true
            s.realm, s.faction = new:match("^(.*)%-([^%-]+)$")
        end
    end
    return moved
end

-- The lines of a scan start empty.
function R.open(j)
    j.raw = {}
    j.rawParts, j.rawLines, j.rawSeal, j.rawWait, j.rawOpen, j.rawPrevious = nil, nil, nil, nil, nil, nil
    j.rawLevels = F.Compat.gearByLevel()
end

-- Lines are joined a slice at a time while the scan is read: joining all lines of a large scan
-- (290 000 auctions, 8 MB) at its end made one long frame of its own.
R.SLICE = 4096

-- Appends one line; a full slice of lines becomes one text (j.rawParts).
local function add(j, line, hash, missing)
    local raw, wait = j.raw, j.rawWait
    local index = #raw + 1
    if missing then
        if not wait then
            wait = { part = j.rawParts and #j.rawParts + 1 or 1, cursor = index }
            j.rawWait = wait
        end
        j.rawOpen = true
    end
    raw[index] = line
    if wait then
        if not wait.tail then
            local part = j.rawParts and #j.rawParts + 1 or 1
            wait.tail = {}
            wait[part] = wait.tail
        end
        wait.tail[index] = hash
    else
        j.rawSeal = appendHash(j.rawSeal or 0, hash or R.hash(line))
    end
    if index >= R.SLICE then
        j.rawParts = j.rawParts or {}
        if j.rawOpen then
            j.rawParts[#j.rawParts + 1] = raw
            j.raw, j.rawOpen = {}, nil
        else
            j.rawParts[#j.rawParts + 1] = U.concat(raw, "\n")
            for i = index, 1, -1 do
                raw[i] = nil
            end
        end
        if wait then
            wait.tail = nil
        end
        j.rawLines = (j.rawLines or 0) + index
    end
end

local smallNumbers = {}
for i = 0, 200 do
    smallNumbers[i] = tostring(i)
end

-- One auction of the scan being read; called for every row, in scan order, before item data loads.
-- `r`: its fields (F.AH.replicateRaw, read once with the row the scan reads), nil when the row could
-- not be read.
local KIND = { commodity = "c", item = "i", gear = "g" }
local function rawLine(j, r)
    local kind = F.AH.kindOf(r.id)
    local prior = j.rawPrevious
    if not prior then
        prior = {}
        j.rawPrevious = prior
    end
    local gearLink = (kind == "gear" or kind == "item" and j.rawLevels) and r.link or nil
    if
        prior.id == r.id
        and prior.count == r.count
        and prior.buyout == r.buyout
        and prior.minBid == r.minBid
        and prior.bid == r.bid
        and prior.band == r.band
        and prior.own == r.own
        and prior.kind == kind
        and prior.link == gearLink
        and prior.line
    then
        r.name = prior.name
        return prior.line, prior.hash, prior.missing
    end
    r.name = kind == "gear" and gearLink and U.linkName(gearLink) or nil
    local name, waits = "", kind == "gear" and (not r.name or r.name == "")
    if r.name then
        name = r.name:gsub("[,\n]", " ")
    end
    if j.rawLevels and gearLink and not waits then
        local key = F.AH.keyFor(r.id, gearLink, nil, r.name)
        local level = U.levelOf(key)
        if level then
            name = "@" .. level .. ":" .. name
        elseif not key then
            -- Without its level the line would stand for every level of the piece: it is read again.
            name, waits = "", true
        elseif kind == "item" then
            name = key:match(":(p%d+)$") or ""
        end
    end
    local line = r.id
        .. ","
        .. (smallNumbers[r.count] or r.count or "")
        .. ","
        .. (r.buyout or "")
        .. ","
        .. (smallNumbers[r.minBid] or r.minBid or "")
        .. ","
        .. (smallNumbers[r.bid] or r.bid or "")
        .. ","
        .. (smallNumbers[r.band] or r.band or "")
        .. ","
        .. (r.own and "1" or "0")
        .. ","
        .. (KIND[kind] or "")
        .. ","
        .. name
    prior.id, prior.count, prior.buyout, prior.minBid = r.id, r.count, r.buyout, r.minBid
    prior.bid, prior.band, prior.own, prior.kind = r.bid, r.band, r.own, kind
    prior.link, prior.name = gearLink, r.name
    prior.missing = not kind or waits
    prior.line, prior.hash = line, not prior.missing and R.hash(line)
    return line, prior.hash, prior.missing
end

function R.capture(j, r, recoverable)
    if not j.raw then
        return
    end
    if not r then
        add(j, "", 0)
        return
    end
    local line, hash, missing = rawLine(j, r)
    add(j, line, hash, recoverable and missing)
end

function R.recover(j, index, r)
    local wait = j.rawWait
    local part, pos = math.floor(index / R.SLICE) + 1, index % R.SLICE + 1
    local hashes = wait and wait[part]
    if not hashes or hashes[pos] ~= false then
        return
    end
    local rows = j.rawParts and j.rawParts[part] or j.raw
    local old = rows[pos]
    local line, hash, missing = rawLine(j, r)
    local prefix = old:sub(-2) == ",," and old:sub(1, -2) or old
    if not missing and line:find(prefix, 1, true) == 1 then
        rows[pos] = line
        hashes[pos] = hash
    end
    return r.name
end

function R.sealRecovered(j, done)
    local wait = j.rawWait
    if not wait then
        return true
    end
    local parts = j.rawParts or {}
    local count = #parts + (#j.raw > 0 and 1 or 0)
    local seal = j.rawSeal or 0
    while wait.part <= count do
        local n = wait.part
        local hashes = wait[n]
        local stop = n <= #parts and R.SLICE or #j.raw
        local rows = parts[n] or j.raw
        for i = wait.cursor, stop do
            local hash = hashes[i]
            if not hash then
                hash = R.hash(rows[i])
                if done and i < stop and i % 256 == 0 and done() then
                    j.rawSeal, wait.cursor = appendHash(seal, hash), i + 1
                    return false
                end
            end
            seal = appendHash(seal, hash)
        end
        wait[n], wait.cursor = nil, 1
        if type(parts[n]) == "table" then
            parts[n] = U.concat(parts[n], "\n")
        end
        wait.part = n + 1
        if done and done() then
            j.rawSeal = seal
            return false
        end
    end
    j.rawSeal, j.rawWait, j.rawOpen = seal, nil, nil
    return true
end

-- Scans the helper has uploaded (it lists them in the ForeverFlip_Shared addon): "scope@time".
function R.uploaded()
    local data = ForeverFlipShared
    return type(data) == "table" and type(data.uploaded) == "table" and data.uploaded or {}
end

-- The newest Forever Flip release of the player's channel (stable or beta, as chosen in the helper),
-- written by the helper: the addon has no internet of its own. {version, beta, page} when it is
-- newer than this build, else nil.
-- Data.lua is read once, at login: the answer is kept for the table it came from.
local checked, newer
function R.update()
    local data = ForeverFlipShared
    local latest = type(data) == "table" and type(data.latest) == "table" and data.latest or nil
    if latest ~= checked then
        checked, newer = latest, latest and U.versionNewer(latest.version, F.version) and latest or nil
    end
    return newer
end

-- The update in words, coloured; nil when there is none.
function R.updateText()
    local latest = R.update()
    if not latest then
        return nil
    end
    local L = F.Locale.text
    return "|cff40ff40"
        .. string.format(
            L("Forever Flip %s is out (you have %s): update it with the Forever Flip Sync helper."),
            U.brand(latest.version) .. (latest.beta and L(" (beta)") or ""),
            U.brand(F.version)
        )
        .. "|r"
end

-- Once at login: an update is said in the chat, so it is seen without opening any window.
function R.announceUpdate()
    local text = R.updateText()
    if text then
        F.Log.add("info", text, { chat = true })
    end
end

-- The scan is processed: its lines become one saved entry.
function R.pack(j)
    if not j.raw then
        return
    end
    -- The slices joined while reading, and the lines after the last of them.
    if j.rawWait then
        R.sealRecovered(j)
    end
    local parts, count = j.rawParts or {}, (j.rawLines or 0) + #j.raw
    if #j.raw > 0 then
        parts[#parts + 1] = U.concat(j.raw, "\n")
    end
    j.rawText = #parts == 1 and parts[1] or U.concat(parts, "\n")
    j.rawLines, j.raw, j.rawParts, j.rawPrevious = count, nil, nil, nil
end

-- The history window only reuses the selected item's chart and order book.
local parsed
function R.clearParsedCache()
    parsed = nil
end

-- True while a house's sales statistics wait to be rebuilt from the kept scans (Scan.planRebuild).
local function rebuildWaits()
    for _, m in pairs(F.db and type(F.db.markets) == "table" and F.db.markets or {}) do
        if not F.Data.statsCurrent(m) then
            return true
        end
    end
    return false
end

-- Takes out of `scans` (the newest first) what the helper reports shared, and past `keep` or the age
-- it accepts the rest; how many went. math.huge: a rebuild still reads them, only shared ones go.
local function dropDone(scans, keep)
    local shared, oldest, before = R.uploaded(), F.Engine.clock() - R.SEND_AGE, #scans
    for i = before, 1, -1 do
        local s = scans[i]
        local old = type(s) ~= "table" or (tonumber(s.at) or 0) < oldest
        if type(s) == "table" and shared[tostring(s.scope) .. "@" .. tostring(s.at)] or old and keep < math.huge then
            table.remove(scans, i)
        end
    end
    while #scans > keep do
        table.remove(scans)
    end
    return before - #scans
end

-- The full scan is worked out: it can be sent now, in place of the one before.
function R.finish(j)
    R.pack(j)
    if not j.rawText then
        return
    end
    local realm, faction = j.scope:match("^(.*)%-([^%-]+)$")
    local count = j.rawLines
    R.fresh = {
        scope = j.scope,
        realm = realm,
        faction = faction,
        at = j.finishAt,
        count = count,
        addon = F.version,
        seal = R.chain(j.rawSeal or 0, j.scope .. "|" .. j.finishAt .. "|" .. count),
        rows = j.rawText,
    }
    j.rawText, j.rawSeal, j.rawLines = nil, nil, nil
end

-- The player sends the last full scan to the community: it goes into the saved data, and the reload
-- that follows writes the file the helper reads. R.unsaved: a scan sent waits for that reload.
function R.send()
    if not R.fresh then
        return R.unsaved == true
    end
    R.clearParsedCache()
    local scans = R.saved()
    ForeverFlipRaw = type(ForeverFlipRaw) == "table" and ForeverFlipRaw or {}
    ForeverFlipRaw.format, ForeverFlipRaw.scans = R.FORMAT, scans
    table.insert(scans, 1, R.fresh)
    R.fresh, R.unsaved = nil, true
    dropDone(scans, R.KEEP)
    return true
end

-- Scans the helper reports shared are dropped at login: each holds several megabytes, in memory and
-- in the saved file, and the Sharing page counted them as still waiting for the helper. Those over
-- R.KEEP and those too old to share go too, once no rebuild is waiting to read them.
function R.prune()
    R.clearParsedCache()
    return dropDone(R.saved(), rebuildWaits() and math.huge or R.KEEP)
end

-- What the helper reports shared: how many scans, and when the newest of them was taken.
function R.sharedSummary()
    local count, newest = 0, nil
    for ident in pairs(R.uploaded()) do
        count = count + 1
        local at = tonumber(tostring(ident):match("@(%d+)$"))
        if at and (not newest or at > newest) then
            newest = at
        end
    end
    return count, newest
end

function R.saved()
    local scans = type(ForeverFlipRaw) == "table" and ForeverFlipRaw.scans
    return type(scans) == "table" and scans or {}
end

-- Community data written by the helper into the ForeverFlip_Shared addon: { generated, scans =
-- { "FF1|..." }, status = { [scope] = { checked_at, published_at, uploaders, reason } } }, merged like scans
-- shared in game. Returns the number of scans merged. R.community keeps, per auction house, how many
-- scans came, how many were merged and how many were the player's own, with the data repository's
-- status, so the Share tab can tell "downloaded" from "published" and say why there is no price.
-- At login it runs a slice a frame (R.startImport): all at once it froze the game for three seconds
-- at every login and /reload, nearly all of it reading the scans' text.
-- `over()`: the frame's time is spent; `rest()`: go on next frame. Without them it runs through.
-- Sync writes these files once per login. Keep each scan's header for the count,
-- signature and sales-only revisions. The next reload reads the full files again.
-- Leave any input replaced during a yield alone, even at the same timestamp.
local function releasePack(data, scans, consumed, sales, applied, bodies)
    if data ~= ForeverFlipShared or data.scans ~= scans then
        return
    end
    -- `imported` is only a compact identity cache for rows whose bodies were
    -- released below.  Scan slots are reused when Sync replaces a pack.  Drop
    -- entries for removed or replaced slots so a long-running client cannot
    -- retain metadata for every pack it has ever seen.
    local imported = type(data.imported) == "table" and data.imported
    if imported then
        for i, old in pairs(imported) do
            if type(i) ~= "number" or i < 1 or i > #scans or type(old) ~= "table" or old.header ~= scans[i] then
                imported[i] = nil
            end
        end
    end
    for i, text in pairs(consumed) do
        if scans[i] == text then
            scans[i] = text:match("^FF[123]|[^|]+|%w+|")
            imported = imported or {}
            data.imported = imported
            imported[i] = { header = scans[i], body = bodies[i] }
        end
    end
    if data.sales == sales then
        for raw, text in pairs(applied) do
            if sales[raw] == text then
                sales[raw] = nil
            end
        end
    end
end

-- The decoder cannot run ahead of the merge. The same row slots serve the next
-- batch only after the history and the sales counter have finished with them.
R.IMPORT_BATCH = 128

-- Check the whole block before merging the first row. The file Sync wrote has
-- a count and a checksum. Older helpers still get content-aware duplicate checks.
local function blockStamp(text, block, over, rest, preview)
    if block ~= nil and (type(block) ~= "table" or block.version ~= 1 or block.bytes ~= #text) then
        return nil
    end
    local sum = 0
    for pos = 1, #text, 8192 do
        sum = hashPart(text, pos, math.min(pos + 8191, #text), sum)
        if over and over() then
            rest()
        end
    end
    if block then
        if sum ~= block.checksum then
            return nil
        end
        local rows, pos, start = 1, text:find(";", 1, true), preview and preview.first
        repeat
            if preview then
                local stop = pos or #text + 1
                if stop - start > 4096 then
                    preview = nil
                elseif (rows - 1) % 32 == 0 then
                    local key = text:sub(start, math.min(stop - 1, start + 32)):match("^([^,]+),")
                    local keys = preview.keys
                    if not key or #keys >= 4096 or #keys > 0 and keys[#keys] >= key then
                        preview = nil
                    else
                        keys[#keys + 1], preview.starts[#keys + 1] = key, start
                    end
                end
                start = stop + 1
            end
            if not pos then
                break
            end
            rows = rows + 1
            pos = text:find(";", pos + 1, true)
            if rows % 32 == 0 and over and over() then
                rest()
            end
        until false
        if rows ~= block.rows then
            return nil
        end
    end
    return #text .. "." .. sum, preview
end

-- The writer of a site pack names its text and its sales by their SHA-256 (ffscan.price_file), so
-- 25 MB need no second checksum here: adding it up took a second of every login, also of one whose
-- pack was merged already. Nil for a pack without such names, whose text is added up as before.
local function revisionStamp(text, revision, part)
    if type(text) ~= "string" or type(revision) ~= "string" then
        return nil
    end
    local digest = part == "sales" and revision:match("^%x+%.(%x+)$") or part ~= "sales" and revision:match("^%x+")
    return digest and #digest == 24 and #text .. "." .. digest or nil
end

local function import(over, rest, job)
    local data = ForeverFlipShared
    if type(data) ~= "table" or type(data.scans) ~= "table" or not F.db then
        return 0
    end
    -- The player's own scans come back among them once uploaded: they are no community price, but
    -- they fill the player's own history where it has no such day (the merge keeps the prices it
    -- has). The helper's list tells them apart; the merge alone knows only the last scan read here.
    local sent = R.uploaded()
    local scans, consumed, applied, complete = data.scans, {}, {}, true
    if job then
        job.total = #scans
    end
    local merged = 0
    local scopes = {}
    local function house(scope)
        scopes[scope] = scopes[scope] or { scans = 0, merged = 0, own = 0, newest = 0 }
        return scopes[scope]
    end
    local series = {} -- scope -> { { at, units = { key = n } } }, for the community's sales
    local function beginMerge(snap, from, revision, previousSiteAt, since)
        local ctx, why = F.Share.mergeBegin(snap, from, from, revision)
        if not ctx then
            return nil, why
        end
        ctx.siteSince = since
        if U.finite(previousSiteAt) then
            local hour = math.floor(previousSiteAt / 3600)
            if hour < math.floor(snap.at / 3600) and hour > math.floor(ctx.now / 3600) - F.Market.HOURS_KEPT then
                ctx.previousSiteAt, ctx.previousSiteHour = previousSiteAt, hour
            end
        end
        ctx.repack = true
        R.merging = ctx -- a logout here forgets this scan again (R.stopImport)
        return ctx
    end
    local official = type(data.official) == "table" and data.official or {}
    local sales = type(data.sales) == "table" and data.sales or {}
    local revisions = type(data.revisions) == "table" and data.revisions or {}
    local accepted, unchanged, now = {}, {}, F.Engine.clock()
    local saleInputs, saleStamps, salesOf = {}, {}, {}
    local rejected = {} -- houses with a scan that did not arrive whole
    -- The same scans as at the last import that ran to its end, every one of them merged since: the
    -- history already holds them and the community's sales made of them. Each login decoded all
    -- twelve again (720 MB of tables, thousands of frames) to merge nothing.
    local heads, bodies, current, inputs, quick = {}, {}, {}, {}, true
    local active = job and F.Engine.scope()
    local firstHouse, later = {}, {}
    local prior = type(F.db.communityBodies) == "table" and F.db.communityBodies or {}
    local seenAt = type(F.db.sharedSeen) == "table" and F.db.sharedSeen or {}
    for i, text in ipairs(scans) do
        inputs[i] = text
        local raw, stamp, first, own
        if type(text) == "string" then
            raw, stamp, first = text:match("^FF[123]|([^|]+)|(%w+)|()")
        end
        local at = stamp and tonumber(stamp, 36)
        local id = tostring(raw) .. "@" .. tostring(at)
        if at and at <= now + F.Share.FUTURE and now - at <= F.Share.MAX_AGE then
            local site = official[raw] == at
            local scope = site and F.Engine.siteScope(raw) or raw
            local realm, side = scope:match("^(.*)%-([^%-]+)$")
            if (site or F.db.settings.shareReceive) and F.Engine.SIDES[side] and F.Engine.sameHouseRealm(realm) then
                own = F.Share.ownScope(scope)
                local m = F.db.markets[own]
                local stale = site and m and U.finite(m.siteAt) and m.siteAt > at and m.siteAt <= now + F.Share.FUTURE
                if not stale then
                    local index = site and data.siteBlocks or not site and data.blocks
                    local block = type(index) == "table" and index[id] or nil
                    local old = type(data.imported) == "table" and data.imported[i]
                    if first > #text and type(old) == "table" and old.header == text then
                        bodies[i] = old.body
                    elseif first <= #text then
                        local revision = site and revisions[raw]
                        local preview
                        if
                            job
                            and type(block) == "table"
                            and type(revision) == "string"
                            and (revision:match("^%x+$") or revision:match("^%x+%.%x+$"))
                            and #text <= 48 * 1024 * 1024
                        then
                            preview = {
                                raw = raw,
                                id = id,
                                at = at,
                                first = first,
                                slot = i,
                                text = text,
                                data = data,
                                version = tonumber(text:sub(3, 3)),
                                scans = scans,
                                meta = block,
                                index = index,
                                rows = block.rows,
                                checksum = block.checksum,
                                revision = revision,
                                keys = {},
                                starts = {},
                            }
                        end
                        bodies[i] = not block and revisionStamp(text, revision) or nil
                        if not bodies[i] then
                            bodies[i], preview = blockStamp(text, block, over, rest, preview)
                        end
                        if preview then
                            job.previews = job.previews or {}
                            if job.previews[own] == nil then
                                job.previews[own] = preview
                            else
                                job.previews[own] = false
                            end
                        end
                    end
                    if not bodies[i] then
                        complete = false
                        rejected[own] = true
                    elseif not site then
                        current[id] = bodies[i]
                    end
                    if
                        bodies[i]
                        and (site or not official[raw])
                        and type(sales[raw]) == "string"
                        and not saleInputs[raw]
                    then
                        saleInputs[raw] = sales[raw]
                        saleStamps[raw] = site and revisionStamp(saleInputs[raw], revisions[raw], "sales")
                            or blockStamp(saleInputs[raw], nil, over, rest)
                    end
                end
            end
        end
        local order = active and active ~= own and later or firstHouse
        order[#order + 1] = i
        heads[#heads + 1] = id .. "=" .. tostring(bodies[i]) .. "/" .. tostring(saleStamps[raw])
        local seen = own and at and official[raw] ~= at and seenAt[own .. "@" .. at]
        if own and at and official[raw] ~= at and not (U.finite(seen) and now - seen <= F.Share.MAX_AGE) then
            quick = false
        end
    end
    local signature = table.concat(heads, ";") .. (F.db.settings.shareReceive and "+" or "-")
    quick = quick and F.db.communitySignature == signature
    -- One trace line per scan the import meets: whether it was skipped or merged, and how much of it
    -- (a whole month opens every item record the house holds, the cost of a login).
    local function note(scope, site, from, at, what, ...)
        F.Log.trace(
            "import.scan",
            "%s %s %s: " .. what,
            tostring(scope),
            site and "site pack" or from,
            date and date("%m-%d %H:%M", at) or tostring(at),
            ...
        )
    end
    -- Why a site pack is merged whole instead of only the days since the last one (`since` below).
    local function wholeMonth(market, at)
        if type(market.siteRevision) ~= "string" or market.siteRevision:sub(1, 4) ~= "30s:" then
            return "no pack was merged whole before (new house, or the last logout trimmed the charts)"
        elseif not U.finite(market.siteAt) then
            return "the last pack's time is unknown"
        elseif market.siteAt >= at then
            return "same scan time as the last pack, new revision"
        elseif at - market.siteAt >= F.Scan.DAYS * 86400 then
            return "the last pack is older than the chart"
        end
        return "no item history yet"
    end
    local function take(text, body)
        if type(text) ~= "string" or not body then
            return
        end
        local raw, stamp = text:match("^FF[123]|([^|]+)|(%w+)|")
        local at = stamp and tonumber(stamp, 36)
        if not at or now - at > F.Share.MAX_AGE or at > now + F.Share.FUTURE then
            return
        end
        local site = official[raw] == at
        if not site and not F.db.settings.shareReceive then
            return
        end
        local scope = site and F.Engine.siteScope(raw) or raw
        local realm, side = scope:match("^(.*)%-([^%-]+)$")
        if not F.Engine.SIDES[side] or not F.Engine.sameHouseRealm(realm) then
            return
        end
        scope = F.Share.ownScope(scope)
        local market = F.Data.market(F.db, scope)
        if site and U.finite(market.siteAt) and market.siteAt > at and market.siteAt <= now + F.Share.FUTURE then
            return
        end
        local info = house(scope)
        if job then
            job.scope = scope
        end
        info.scans = info.scans + 1
        info.newest = math.max(info.newest, at)
        local full = site and type(revisions[raw]) == "string" and revisions[raw] or nil
        local scanRevision = full and (full:match("^(%x+)%.%x+$") or full)
        -- Re-read a pack once if the previous decoder skipped the older daily sale counts.
        local revision = scanRevision and "30s:" .. scanRevision
        local previous = site and market.siteAt == at and market.siteBody or not site and prior[raw .. "@" .. at]
        -- The same revision is the same text, also when an earlier release kept its checksum instead.
        local corrected = previous
            and previous ~= body
            and not (revision and market.siteRevision == revision and body == revisionStamp(text, full))
        local cached = revision
            and not corrected
            and market.siteRevision == revision
            and market.siteAt == at
            and next(market.history)
            and type(F.db.sharedSeen) == "table"
            and F.db.sharedSeen[scope .. "@" .. at]
        if cached then
            accepted[scope] = raw
            unchanged[scope] = full ~= scanRevision
                and market.siteSalesRevision == full
                and (not saleStamps[raw] or not market.siteSalesBody or market.siteSalesBody == saleStamps[raw])
            market.syncScanAt = math.max(market.syncScanAt or 0, at)
            note(scope, site, "", at, "already merged, sales %s", unchanged[scope] and "unchanged" or "read again")
            return true
        end
        if quick and not site then
            -- What the merge of a scan already held does (S.mergeBegin: "duplicate").
            if sent[raw .. "@" .. at] then
                info.own = info.own + 1
            else
                market.syncScanAt = math.max(market.syncScanAt or 0, at)
            end
            note(scope, site, sent[raw .. "@" .. at] and "own" or "community", at, "merged at an earlier login")
            return true
        end
        if job then
            job.phase = "decode"
        end
        local readBefore = F.Data.historyStats.decoded
        local t0 = F.Log.ms()
        local reading = F.Share.decodeBegin(text, site)
        if not reading then
            return
        end
        local snap = reading.snap
        snap.scope = scope
        snap.corrected = corrected
        local own = not site and sent[raw .. "@" .. at]
        local from = own and "own" or "community"
        -- The pack is replaced every hour and holds 30 days of every item. When the previous one was
        -- merged whole (its revision kept: Data.fitSave forgets it when it trims the charts), only the
        -- days since then are read; reading all of them took two minutes and 200 MB at every login.
        local since
        if
            site
            and type(market.siteRevision) == "string"
            and market.siteRevision:sub(1, 4) == "30s:"
            and U.finite(market.siteAt)
            and market.siteAt < at
            and at - market.siteAt < F.Scan.DAYS * 86400
            and next(market.history)
        then
            since = {
                days = math.floor(at / 86400) - math.floor(market.siteAt / 86400),
                hours = math.floor(at / 3600) - math.floor(market.siteAt / 3600),
            }
        end
        -- A site pack a logout cut short continues at the item it stopped at (R.stopImport), when
        -- it is the same pack: same scan, revision, length and content, and the record's month unchanged.
        local resumes = type(F.db.importResume) == "table" and F.db.importResume or {}
        local resumeKey = site
            and full
            and table.concat({ raw, at, full, #text, tostring(body), tostring(market.siteAt) }, "|")
        for key in pairs(resumes) do
            -- Only the entry of this exact pack: an older pack of the house starts over.
            if type(key) ~= "string" or key ~= resumeKey and key:sub(1, #raw + 1) == raw .. "|" then
                resumes[key] = nil
            end
        end
        F.db.importResume = next(resumes) and resumes or nil
        local resume = resumeKey and resumes[resumeKey]
        if type(resume) ~= "table" then
            resume = nil
        elseif
            not (U.finite(resume.pos) and resume.pos >= reading.pos and resume.pos <= #reading.body + 1)
            or not (U.finite(resume.skip) and resume.skip >= 0)
            or not (U.finite(resume.merged) and resume.merged >= 0)
        then
            resume = nil
        else
            reading.pos = resume.pos
        end
        local skip = resume and resume.skip or 0
        local hasSales = saleInputs[raw] ~= nil and (site or not official[raw])
        -- A sale compares two scans. For longer series, keep just the source
        -- offsets until the pair is due, even when Sync supplied it out of order.
        local units = not hasSales and #inputs <= 2 and {} or nil
        reading.unknown = units
        local reader = not (hasSales or units)
            and { body = reading.body, pos = reading.pos, snap = { history = snap.history, items = {} } }
        local ctx, why, finished
        local count, batch = 0, math.max(1, R.IMPORT_BATCH)
        repeat
            if job then
                job.phase = "decode"
            end
            local batchStart = reading.pos
            repeat
                local before = reading.pos
                finished = F.Share.decodeSome(reading, over, batch)
                if not finished and #snap.items < batch then
                    rest(reading.pos ~= before)
                end
            until finished or #snap.items >= batch
            local n = #snap.items
            if n > 0 then
                if job then
                    job.phase = "merge"
                    job.peakRows = math.max(job.peakRows or 0, n)
                end
                if count == 0 then
                    ctx, why = beginMerge(snap, from, revision, site and market.siteAt, since)
                    if ctx then
                        -- The sales are written with the item's prices: a pass of their own went
                        -- through the text of every record a second time.
                        if site and since and type(saleInputs[raw]) == "string" then
                            salesOf[scope] = R.readSales(saleInputs[raw], over, rest)
                            ctx.sales = salesOf[scope]
                        end
                        ctx.resumeKey = resumeKey
                        ctx.failedBefore = resume and resume.failed
                        if resume then
                            ctx.merged, ctx.resumed = resume.merged, resume.merged
                        end
                    end
                end
                if ctx then
                    ctx.i, ctx.batchStart = 1 + math.min(skip, n), batchStart
                    skip = 0
                    local before = ctx.i
                    while not F.Share.mergeSome(ctx, over) do
                        rest(ctx.i ~= before)
                        before = ctx.i
                    end
                end
                count = count + n
                for i = 1, n do
                    local it = snap.items[i]
                    if units and it.key then
                        units[it.key] = U.finite(it.n) and it.n or false
                    end
                    snap.items[i] = nil
                end
                if job then
                    job.rows = (job.rows or 0) + n
                end
                if over and over() then
                    rest()
                end
            end
        until finished
        if count == 0 then
            return
        end
        local ok = ctx and F.Share.mergeEnd(ctx)
        R.merging = nil
        if resumeKey and type(F.db.importResume) == "table" then
            F.db.importResume[resumeKey] = nil
            F.db.importResume = next(F.db.importResume) and F.db.importResume or nil
        end
        note(
            scope,
            site,
            from,
            at,
            "%s, %d of %d items merged, %d records read back, %.1f s from its start%s%s",
            since and string.format("only the %d h since the last pack", since.hours)
                or site and "whole month: " .. wholeMonth(market, at)
                or "whole scan",
            ok or 0,
            count,
            F.Data.historyStats.decoded - readBefore,
            (F.Log.ms() - t0) / 1000,
            ok and "" or ", not merged: " .. tostring(why),
            resume and string.format(", continued after %d items merged before a logout", resume.merged) or ""
        )
        if own then
            info.own = info.own + 1
            if ok then
                info.restored = (info.restored or 0) + 1
            end
        elseif ok and ok > 0 then
            merged = merged + 1
            info.merged = info.merged + 1
        end
        if not (ok and ok > 0) and why ~= "duplicate" then
            return
        end
        if not own then
            market.syncScanAt = math.max(market.syncScanAt or 0, at)
        end
        if site and (ok and ok > 0 or market.siteAt ~= at) then
            market.siteAt, market.siteRevision = at, ok and ok > 0 and revision or nil
            market.siteBody = body
            market.siteSalesRevision = nil
        end
        if hasSales then
            accepted[scope] = raw
            return true
        end
        local list = series[scope] or {}
        series[scope] = list
        list[#list + 1] = { at = at, units = units, reader = reader }
        return true
    end
    -- Give the current house its prices first. Keep each house's scan order
    -- and the input slot numbers used by receipts and same-time corrections.
    local function takeHouse(order, offset)
        for n, i in ipairs(order) do
            local text = inputs[i]
            if job then
                job.phase, job.current = "scan", offset + n
            end
            if scans[i] ~= text then
                complete = false
            elseif take(text, bodies[i]) and job then
                consumed[i] = text
            end
        end
    end
    takeHouse(firstHouse, 0)
    takeHouse(later, #firstHouse)
    if job then
        job.previews = nil
        job.phase = "sales"
    end
    if type(data.status) == "table" then
        for scope, status in pairs(data.status) do
            if type(status) == "table" then
                local info = house(tostring(scope))
                info.publishedAt = tonumber(status.published_at)
                info.checkedAt = tonumber(status.checked_at)
                -- Players whose scans of the house were published: a reason to share one's own.
                info.sharers = tonumber(status.uploaders)
                info.reason = type(status.reason) == "string" and status.reason or nil
            end
        end
    end
    for scope, list in pairs(series) do
        if not accepted[scope] then
            local market = F.db.markets[scope]
            market.siteSalesRevision = nil
            if not R.communitySales(market.history, list, over, rest, rejected[scope]) then
                complete = false
            end
        end
    end
    for scope, raw in pairs(accepted) do
        local text = saleInputs[raw]
        if unchanged[scope] then
            applied[raw] = text
        elseif type(text) == "string" then
            local market = F.db.markets[scope]
            market.siteSalesRevision = nil
            local revision = revisions[raw]
            if R.officialSales(market.history, text, over, rest, official[raw], salesOf[scope]) then
                applied[raw] = text
                if official[raw] and type(revision) == "string" and revision:match("^%x+%.%x+$") then
                    market.siteSalesRevision = revision
                    market.siteSalesBody = saleStamps[raw]
                end
            else
                complete = false
            end
        end
    end
    if job then
        job.phase = "pack"
    end
    R.community = { generated = data.generated, scans = #scans, merged = merged, scopes = scopes }
    F.db.communitySignature = complete and signature or nil
    if complete then
        F.db.communityBodies = current
    end
    -- A failed sales pass needs all the scans to rebuild its pairs. Only the login
    -- job owns the pack. Callers of importCommunity can append scans and replay it.
    if job and complete then
        if job.input then
            F.Data.release(job.input, "Sync")
            job.input = nil
        end
        if not F.Data.held(scans) then
            releasePack(data, scans, consumed, sales, applied, bodies)
        end
    end
    return merged
end

function R.importCommunity()
    return import()
end

-- Only verified input of the running login import can supply an early quote.
-- Keep it off saved history. Its normal merge still checks the player's prices.
function R.siteItem(scope, key, now, h)
    local job, data = R.job, ForeverFlipShared
    local block = job and job.previews and job.previews[scope]
    if not block or type(key) ~= "string" or #key > 32 then
        return
    end
    now = now or F.Engine.clock()
    local market = F.db and F.db.markets[scope]
    local meta = block.meta
    if
        data ~= block.data
        or data.scans ~= block.scans
        or data.scans[block.slot] ~= block.text
        or data.siteBlocks ~= block.index
        or data.siteBlocks[block.id] ~= meta
        or type(data.official) ~= "table"
        or data.official[block.raw] ~= block.at
        or type(data.revisions) ~= "table"
        or data.revisions[block.raw] ~= block.revision
        or meta.version ~= 1
        or meta.rows ~= block.rows
        or meta.bytes ~= #block.text
        or meta.checksum ~= block.checksum
        or now - block.at > F.Share.MAX_AGE
        or block.at > now + F.Share.FUTURE
        or market and U.finite(market.siteAt) and market.siteAt > block.at
        or (market and market.history[key] or nil) ~= h
    then
        return
    end
    local site = F.Engine.siteScope(block.raw)
    local realm, side = site:match("^(.*)%-([^%-]+)$")
    if F.Engine.SIDES[side] and F.Engine.sameHouseRealm(realm) and F.Share.ownScope(site) == scope then
        return F.Share.decodeItem(block, key, h)
    end
end

function R.siteQuote(scope, key, h, now)
    now = now or F.Engine.clock()
    local q = h and h.shared
    if q == nil then
        return R.siteItem(scope, key, now, h)
    end
    local market = F.db.markets[scope]
    if
        type(q) == "table"
        and q.from == "community"
        and U.finite(q.at)
        and U.finite(q.m)
        and q.m > 0
        and market
        and market.siteAt == q.at
        and market.history[key] == h
        and now - q.at <= F.Share.MAX_AGE
        and q.at <= now + F.Share.FUTURE
    then
        return q
    end
end

R.BUDGET = 4 -- milliseconds of a frame the import takes
R.RECORDS = 400 -- records a frame without the profiler

-- A job is created at login even when the helper has no pack. Consumers should avoid expensive
-- derived scans only while there is actual shared input to merge.
function R.importing()
    local data = ForeverFlipShared
    return R.job ~= nil and type(data) == "table" and type(data.scans) == "table" and #data.scans > 0
end

function R.startImport()
    if R.job then
        R.stopImport()
    end
    local count, start, ms = 0, nil, 0
    local function over()
        count = count + 1
        if debugprofilestop then
            return count % 2 == 0 and debugprofilestop() - start >= ms
        end
        return count >= R.RECORDS
    end
    local scans = type(ForeverFlipShared) == "table" and ForeverFlipShared.scans
    local progress = { phase = "scan", current = 0, total = type(scans) == "table" and #scans or 0 }
    if type(scans) == "table" then
        progress.input = F.Data.acquire(scans, "Sync")
    end
    local job = coroutine.create(function()
        import(over, function(advanced)
            if advanced ~= false then
                progress.slices = (progress.slices or 0) + 1
            end
            coroutine.yield()
        end, progress)
    end)
    -- The whole import for the trace: frames, time in them, records read back, memory (DEV mode).
    local cost = { frames = 0, ms = 0, kb = 0, read = F.Data.historyStats.decoded, packed = F.Data.historyStats.packed }
    R.cost = cost
    R.job = progress
    progress.resume = function()
        if R.job ~= progress then
            return
        end
        if not progress.input and type(ForeverFlipShared) == "table" and type(ForeverFlipShared.scans) == "table" then
            progress.input = F.Data.acquire(ForeverFlipShared.scans, "Sync")
        end
        if
            progress.input and (type(ForeverFlipShared) ~= "table" or ForeverFlipShared.scans ~= progress.input.record)
        then
            R.stopImport()
            return
        end
        count, start, ms = 0, debugprofilestop and debugprofilestop(), F.Engine.workSlice(R.BUDGET, 3)
        local t0, kb0 = F.Log.ms(), F.Log.dev() and F.Log.kb()
        local made, _, ok, err
        if kb0 then
            made, _, ok, err = F.Compat.measure(coroutine.resume, job)
        else
            ok, err = coroutine.resume(job)
        end
        cost.frames, cost.ms = cost.frames + 1, cost.ms + F.Log.ms() - t0
        if kb0 then
            cost.kb = cost.kb + math.max(0, made or F.Log.kb() - kb0)
        end
        if not ok then
            -- Where it stopped is in the job's own stack, which is gone once the job is dropped.
            local told, stack = pcall(debugstack or tostring, job, 1, 6, 0)
            R.stopImport(true)
            F.Engine.changed()
            error(tostring(err) .. (debugstack and told and " | " .. tostring(stack) or ""), 0)
        elseif coroutine.status(job) == "dead" then
            if progress.input then
                F.Data.release(progress.input, "Sync")
            end
            progress.resume = nil
            R.job, R.merging = nil, nil
            R.traceCost("done")
            F.Log.traceCensus("import")
            F.Engine.changed()
        end
    end
end

function R.traceCost(how)
    local cost = R.cost
    if not cost then
        return
    end
    R.cost = nil
    F.Log.trace(
        "import.end",
        "%s: %d frames, %.0f ms in them, %d records read back, %d packed again%s",
        how,
        cost.frames,
        cost.ms,
        F.Data.historyStats.decoded - cost.read,
        F.Data.historyStats.packed - cost.packed,
        cost.kb > 0 and string.format(", %.0f KB allocated", cost.kb) or ""
    )
end

-- Every frame while the import runs.
function R.step()
    if R.job then
        local job = R.job
        local marker = tostring(job.phase) .. ":" .. tostring(job.current or 0) .. ":" .. tostring(job.rows or 0)
        if marker ~= job.watchdogMarker or job.slices ~= job.watchdogSlices then
            job.watchdogSlices = job.slices
            job.watchdogMarker = marker
            F.Engine.watchdogTouch(job, job.phase or "import", F.Engine.clock())
        end
        F.Engine.watchdog(job, job.phase or "import", F.Engine.clock(), 120, function()
            -- A stalled import is safe to retry because the input token is released and no
            -- sharedSeen marker is kept by R.stopImport.
            R.stopImport()
            F.Engine.notify("sync_retry")
        end)
        if R.job and R.job.resume then
            R.job.resume()
        end
    end
end

-- Logout in the middle: the scan half merged is not held as merged, so the next login takes it.
-- `failed`: an error in an item ended it. The next import tries that item once more, then leaves it out, so
-- one bad item does not keep the rest of the pack away.
function R.stopImport(failed)
    local ctx = R.merging
    if ctx and F.db and F.db.sharedSeen then
        F.db.sharedSeen[ctx.snap.scope .. "@" .. ctx.snap.at] = nil
    end
    -- A site pack continues where it stopped: the items merged so far are saved with the records.
    if ctx and F.db and ctx.resumeKey and ctx.batchStart then
        F.db.importResume = type(F.db.importResume) == "table" and F.db.importResume or {}
        local done = math.max(0, ctx.i - 1)
        local place = ctx.batchStart .. ":" .. done
        if failed and ctx.failedBefore == place then
            done, failed = done + 1, false
        end
        F.db.importResume[ctx.resumeKey] = {
            pos = ctx.batchStart,
            skip = done,
            merged = ctx.merged,
            failed = failed and place or nil,
        }
    end
    if R.job then
        if R.job.input then
            F.Data.release(R.job.input, "Sync")
        end
        R.job.resume, R.job.previews = nil, nil
        R.traceCost("stopped")
    end
    R.job, R.merging = nil, nil
end

-- The community's sales of each item (h.community = { s, h }): units listed fewer in a scan than in
-- the one before, when the two are at most R.PAIR_GAP apart, summed with the hours between them.
-- Many players' scans of one house watch it every few minutes, where one player's own scans see it
-- only while that player stands at the auction house. Rebuilt from the scans Sync brought each time.
R.PAIR_GAP = 2 * 3600
local function setCommunity(entry, value)
    local pack = value and not F.Data.isOpen(entry)
    if F.Data.setCold(entry, "community", value) then
        if pack and F.Data.isOpen(entry) then
            F.Data.packHistory(entry, true)
        end
        return true
    end
    -- Keep an incoming value visible when a legacy packed record is malformed. The packed text is
    -- left untouched, so the override remains recoverable on the next save or repair.
    rawset(entry, "community", value)
    return false
end

-- `partial`: a scan of the house did not arrive whole, so an item these scans say nothing about keeps the
-- figure it has. So does an item with a damaged row, whose count is unknown (false).
function R.communitySales(history, list, over, rest, partial)
    table.sort(list, function(a, b)
        return a.at < b.at
    end)
    local sold, hours, unknown = {}, {}, {}
    local function counts(point)
        if point.units then
            return point.units
        end
        local reader = point.reader
        reader.units = {}
        while not F.Share.decodeSome(reader, over) do
            rest()
        end
        local units = reader.units
        reader.units = nil
        return units
    end
    local previous
    for i = 2, #list do
        local a, b = list[i - 1], list[i]
        local dt = b.at - a.at
        if dt >= 120 and dt <= R.PAIR_GAP then
            local before, after = previous or counts(a), counts(b)
            previous = after
            for key, n in pairs(before) do
                local remaining = after[key]
                if n == false or remaining == false then
                    unknown[key] = true
                else
                    sold[key] = (sold[key] or 0) + math.max(0, n - (remaining or 0))
                    hours[key] = (hours[key] or 0) + dt / 3600
                end
                if over and over() then
                    rest()
                end
            end
        else
            previous = nil
        end
    end
    local complete = true
    for key, entry in pairs(history) do
        -- Rebuilt, not added to: an item no pair of these scans watched loses an older import's
        -- figure. Only items seen selling are kept: the saved file has a limit (Data.fitSave).
        if type(entry) == "table" then
            local h, s = hours[key], sold[key] or 0
            local figure = h and s > 0 and { s = s, h = math.floor(h * 10 + 0.5) / 10 } or nil
            if (partial or unknown[key]) and entry.community then
                figure = entry.community
            end
            if not setCommunity(entry, figure) then
                complete = false
            end
        end
        if over and over() then
            rest()
        end
    end
    return complete
end

-- Sales counted outside the game from Blizzard's hourly snapshots: "key,units gone,tenths of an
-- hour watched;..." in base 36, the keys escaped as in a shared scan. Items not listed there were
-- not seen selling.
-- `sales`: the same read by R.readSales, with the items the merge has already given theirs.
function R.officialSales(history, text, over, rest, at, sales)
    local complete = true
    sales = sales or R.readSales(text, over, rest)
    for key, packed in pairs(sales) do
        local entry = packed ~= true and history[key]
        if type(entry) == "table" and not setCommunity(entry, R.saleOf(packed, at)) then
            complete = false
        end
        if over and over() then
            rest()
        end
    end
    for key, entry in pairs(history) do
        if type(entry) == "table" and not sales[key] then
            if not setCommunity(entry, nil) then
                complete = false
            end
        end
        if over and over() then
            rest()
        end
    end
    return complete
end

-- An item's units gone and tenths of an hour as one number: a table for each of 30,000 items would
-- only live until the item is written.
function R.saleOf(packed, at)
    return { s = math.floor(packed / 1000), h = packed % 1000 / 10, at = at }
end

function R.readSales(text, over, rest)
    local sales = {}
    for record in text:gmatch("[^;]+") do
        local key, sold, tenths = record:match("^([^,]+),([0-9A-Za-z]+),([0-9A-Za-z]+)$")
        sold, tenths = sold and tonumber(sold, 36), tenths and tonumber(tenths, 36)
        if U.finite(sold) and U.finite(tenths) and sold > 0 and tenths > 0 then
            key = key:gsub("%%(%x%x)", function(h)
                return string.char(tonumber(h, 16))
            end)
            if sold <= 1e9 and tenths <= 260 then
                sales[U.currentKey(key)] = sold * 1000 + tenths
            end
        end
        if over and over() then
            rest()
        end
    end
    return sales
end

-- When Blizzard's data of a house is in the shared data: its time, or nil.
function R.official(scope)
    local data = ForeverFlipShared
    if type(data) == "table" and type(data.official) == "table" then
        local now = F.Engine.clock()
        for raw, at in pairs(data.official) do
            if
                F.Engine.siteScope(raw) == scope
                and U.finite(at)
                and now - at <= F.Share.MAX_AGE
                and at <= now + F.Share.FUTURE
            then
                local market = F.db and F.db.markets and F.db.markets[scope]
                if
                    market
                    and U.finite(market.siteAt)
                    and market.siteAt > at
                    and market.siteAt <= now + F.Share.FUTURE
                then
                    return market.siteAt
                end
                return at
            end
        end
    end
end

-- Reading the raw scans back (the derived sales statistics are rebuilt from them)
-- The raw scans of one auction house, oldest first: a scan saved twice (same time) once, scans of
-- other houses never, entries without rows or time left out.
function R.scansFor(scope)
    local out, seen = {}, {}
    for _, s in ipairs(R.saved()) do
        if
            type(s) == "table"
            and s.scope == scope
            and U.finite(s.at)
            and type(s.rows) == "string"
            and not seen[s.at]
        then
            seen[s.at] = true
            out[#out + 1] = s
        end
    end
    table.sort(out, function(a, b)
        return a.at < b.at
    end)
    return out
end

-- One raw line as { id, count, buyout, band, own, kind, name }; nil for a row the game could not
-- read (an empty line). kind is nil while the item was not loaded (its rows say nothing then).
function R.parse(line)
    local id, count, buyout, band, own, kind, name =
        line:match("^(%d+),(%d*),(%d*),[^,]*,[^,]*,(%d*),(%d?),(%a?),(.*)$")
    id = tonumber(id)
    if not id then
        return nil
    end
    local kinds = { c = "commodity", i = "item", g = "gear" }
    local level, plain = name:match("^@(%d+):(.*)$")
    if level then
        name = plain
    end
    return {
        id = id,
        count = tonumber(count) or 0,
        buyout = tonumber(buyout) or 0,
        band = tonumber(band),
        own = own == "1",
        kind = kinds[kind],
        name = kind == "g" and name ~= "" and name or nil,
        level = tonumber(level),
        species = kind == "i" and tonumber(name:match("^p(%d+)$")) or nil,
    }
end

-- The key the lot of a parsed line is priced under.
function R.keyOf(r)
    if r.level then
        return U.levelKey(r.id, r.level)
    elseif r.species then
        return "i:" .. r.id .. ":p" .. r.species
    end
    return U.key(r.kind, r.id, r.name)
end

-- Whether a parsed line is the version asked for (F.AH.variant). A name stands for every level of the piece.
local function sameVersion(r, wanted)
    if not wanted then
        return true
    elseif wanted:sub(1, 1) == "@" then
        return r.level ~= nil and "@" .. r.level == wanted
    elseif r.kind == "item" then
        return r.species ~= nil and "p" .. r.species == wanted
    end
    return not r.name or U.keyName(r.name) == wanted
end

-- Calls fn(unit, count) for every lot of item `id` in a raw scan's text that is the market's: with a
-- buyout, not the player's own. `name` (optional): only that version of it (F.AH.variant).
local function eachLot(text, id, name, fn)
    local prefix = tostring(id) .. ","
    local function take(start)
        local stop = text:find("\n", start, true)
        local r = R.parse(text:sub(start, (stop or #text + 1) - 1))
        if r and r.id == id and not r.own and r.count > 0 and r.buyout > 0 and sameVersion(r, name) then
            fn(math.floor(r.buyout / r.count + 0.5), r.count)
        end
    end
    if text:sub(1, #prefix) == prefix then
        take(1)
    end
    local pos = 1
    while true do
        local at = text:find("\n" .. prefix, pos, true)
        if not at then
            break
        end
        take(at + 1)
        pos = at + 1
    end
end

-- Compare immutable strings directly, even when a replacement has the same length.
-- Weak scan keys let their row text go when the saved scans disappear. Order matters
-- because scansFor keeps the first copy of each timestamp.
local function cached(scope, id, name)
    local entry = parsed
    if entry and entry.scope == scope and entry.id == id and entry.name == name then
        local count = 0
        for _, scan in ipairs(R.saved()) do
            if type(scan) == "table" and scan.scope == scope then
                count = count + 1
                local old = entry.snapshot[scan]
                if not old or old.index ~= count or old.at ~= scan.at or old.rows ~= scan.rows then
                    entry = nil
                    break
                end
            end
        end
        if entry and count == entry.count then
            return entry
        end
    end
    local snapshot, count = setmetatable({}, { __mode = "k" }), 0
    for _, scan in ipairs(R.saved()) do
        if type(scan) == "table" and scan.scope == scope then
            count = count + 1
            snapshot[scan] = { index = count, at = scan.at, rows = scan.rows }
        end
    end
    parsed = { scope = scope, id = id, name = name, snapshot = snapshot, count = count }
    return parsed
end

local function readPoint(entry, scan, lots)
    local best, units = nil, 0
    eachLot(scan.rows, entry.id, entry.name, function(unit, count)
        best = best and math.min(best, unit) or unit
        units = units + count
        if lots then
            lots[#lots + 1] = { unit = unit, qty = count }
        end
    end)
    if best then
        return { at = scan.at, unit = best, n = units }
    end
end

-- Either the chart or the order book can open first. Keep both results of the
-- newest scan together, including an empty book when only older scans match.
local function readNewest(entry, scans)
    if entry.lots then
        return
    end
    local newest, lots = scans[#scans], {}
    if newest then
        entry.newest = readPoint(entry, newest, lots)
        entry.at = newest.at
    end
    entry.lots = lots
end

-- The cheapest unit price of item `id` in each raw full scan of `scope`, oldest first:
-- { { at, unit, n = units listed }, ... }.
function R.pricePoints(scope, id, name)
    local entry = cached(scope, id, name)
    if not entry.points then
        local scans, points = R.scansFor(scope), {}
        for i = 1, #scans - 1 do
            points[#points + 1] = readPoint(entry, scans[i])
        end
        readNewest(entry, scans)
        points[#points + 1] = entry.newest
        entry.points = points
    end
    return entry.points
end

-- The lots of one item in the newest kept full scan of the house: { { unit, qty } }, and the time
-- of that scan.
function R.lots(scope, id, name)
    local entry = cached(scope, id, name)
    if not entry.lots then
        readNewest(entry, R.scansFor(scope))
    end
    return entry.lots, entry.at
end

-- A reader over the lines of a raw scan: R.readLines(reader, done, fn) calls fn(line) for each
-- line until done() says the frame's budget is spent; true once every line was read.
function R.reader(scan)
    return { text = scan.rows, pos = 1, lines = 0 }
end

function R.readLines(reader, done, fn)
    local text = reader.text
    local n = #text
    while reader.pos <= n do
        local stop = text:find("\n", reader.pos, true)
        local line = text:sub(reader.pos, (stop or n + 1) - 1)
        reader.pos = (stop or n) + 1
        reader.lines = reader.lines + 1
        fn(line)
        if done() then
            return reader.pos > n
        end
    end
    return true
end
