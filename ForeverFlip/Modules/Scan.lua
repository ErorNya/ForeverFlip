-- Full scan: ReplicateItems returns every auction of the house (often 200 000 and more) once
-- per 15 minutes. The rows are read in small steps per frame, grouped per item key, and every
-- item is evaluated for a vendor deal and a resale from the scan data. Found deals are then
-- verified one by one with an exact search (F.Deals).
local F = ForeverFlip
local U = F.Util
local M = F.Market
local S = {}
F.Scan = S

-- The server allows one full scan per 15 minutes, counted from each call, answered or not: a call
-- sooner is not answered and starts the 15 minutes again. In game, retries a minute after an
-- unanswered call kept the scan away (04:08, 04:14, 04:23 unanswered, 04:38 read), and a call
-- exactly 15:00 after the last one was not answered while 15:02 was. Hence 15 minutes and 20 seconds.
S.COOLDOWN = F.Compat.REPLICATE_COOLDOWN
S.RECOVER = 30 -- seconds without any item's data arriving before the rows still waiting are given up
S.RECOVER_MAX = 300 -- the longest the deferred rows are waited for, however slowly the data arrives
-- A few rows left (S.RECOVER_FEW or fewer) are given up after S.RECOVER_FEW_IDLE seconds without
-- news: on Retail every full scan ended with about 30 rows whose item data never came, and the
-- progress stood at 271810 / 271839 for the whole S.RECOVER. Such rows count as unread.
S.RECOVER_FEW = 100
S.RECOVER_FEW_IDLE = 5
S.PREFETCH = 400
-- The most milliseconds a frame for reading the full scan's list, within the share of the frame it
-- may use (E.WAITED_SHARE): 6 read 200 000 auctions in about a minute at 60 frames a second.
-- While the player clicks or a price check is waited for, READ_SOFT_MS (a purchase: 2).
-- The evaluation after it has the same limits, because the player waits for the deals just as much.
S.READ_MS = 12
S.READ_SOFT_MS = 6
S.PACK_MS = 6 -- milliseconds a frame for packing the item records after the deals are shown
S.MISSING_AGE = 900 -- seconds a failed item data load is believed (the item does not exist)
S.DAYS = 14 -- daily records kept per item (price, cheapest, units listed and sold)
-- Seconds to wait for the server's answer to a full scan. Since WoW Forever launched the answer
-- can take minutes (ForeverForge waits 2, auxForever 0.8.2 waits 10), and it grows when the server
-- is busy: in game 2, then 4, then over 5 minutes in a row, and the scan given up at 5 minutes was
-- followed by seven hours of calls left unanswered. 10 minutes, then the next try once the window
-- counted from that call passed (S.cooldown), never sooner.
S.ANSWER_WAIT = 600
-- After each call left unanswered in a row the next waits 5 more minutes (up to 30 in all), so a
-- slow or busy server is not called again while its own wait runs; an answer resets it.
S.MISS_STEP = 300
S.MISS_MAX = 1800
-- Only complete lists are read. A list still growing at the end of the wait gets more time, up to
-- S.GROW_WAIT from the call; a part left at the end is not used at all (scan_partial): its missing
-- lots read as bought, and its items as gone from the house.
S.GROW_WAIT = 900

local function clock()
    return F.Engine.clock()
end

-- Time budget for one frame: milliseconds with the profiler, else a fixed amount of work.
-- `every`: the clock is read after that many steps (10 by default: a row is cheap). The end of a
-- scan reads it after each item, whose sales comparison and evaluation can take far longer than a
-- row: ten such items made one long frame. `soft`: the cap while the player clicks (E.workSlice).
local function budget(ms, fallback, every, soft)
    ms = F.Engine.workSlice(ms, soft)
    every = every or 10
    local start = debugprofilestop and debugprofilestop()
    local n = 0
    return function()
        n = n + 1
        if start then
            return n % every == 0 and debugprofilestop() - start >= ms
        end
        return n >= fallback
    end
end

function S.window()
    local misses = math.max(0, tonumber(F.db.scanMisses) or 0)
    return math.min(S.MISS_MAX, S.COOLDOWN + misses * S.MISS_STEP)
end

function S.cooldown()
    return math.max(0, S.window() - (clock() - (F.db.lastScan or 0)))
end

function S.busy()
    return S.job ~= nil
end

-- Does the scan hold back searches and posts? While it waits for the server's answer: letting the
-- sniper go on during the wait was tried, and in game the answer then did not come at all
-- (auxForever holds its sniper back for the same reason). Reading the answer is local work.
function S.blocking()
    return S.job ~= nil and S.job.state == "waiting"
end

-- Rows are being read or worked out: the player waits for this (E.WAITED_SHARE). They are read from the
-- moment the first of them arrive (readArriving), while the scan still counts as waiting.
function S.reading()
    return S.job ~= nil and (S.job.state ~= "waiting" or S.job.index ~= nil)
end

-- The scan log: the last 20 requests and how each ended (shown by /ff diag).
-- `other`: another addon asked for it (its name, or true).
function S.log(outcome, count, other)
    local p = F.db.scanPending
    F.db.scanLog = type(F.db.scanLog) == "table" and F.db.scanLog or {}
    table.insert(F.db.scanLog, 1, {
        at = p and p.at or clock(),
        ended = clock(),
        outcome = outcome,
        count = count or F.AH.replicateCount(),
        other = other,
    })
    while #F.db.scanLog > 20 do
        table.remove(F.db.scanLog)
    end
end

-- Somebody else's request started the account's 15 minutes at this moment. `by`: the addon that sent
-- it, when known. F.db.scanOther tells the button why it waits.
local function othersWindow(by)
    F.db.lastScan = math.max(F.db.lastScan or 0, clock())
    F.db.scanOther = by or true
    F.Engine.changed()
end

-- The client has no call that says whether the server would answer a full scan now: the wait is
-- counted from the last request. A list in the client that no request known here explains came from
-- one this addon did not see (it was switched off, or another addon kept the function from before
-- our hook). When it was sent is unknown, so the whole wait counts from now. After a request that was
-- not read to the end, a list of another size can be its late answer. So can one after another
-- addon's request that was seen: S.known is empty then.
local function countUnseen()
    if S.cooldown() > 0 then
        return
    end
    local count = F.AH.replicateCount()
    local last = type(F.db.scanLog) == "table" and F.db.scanLog[1]
    local known = S.known or last and last.count
    if
        U.finite(count)
        and count > 0
        and count ~= known
        and not (last and last.outcome ~= "read")
        and (S.known or not F.db.scanOther)
    then
        F.Log.trace("scan.unseen", "%d auctions in the client, %s known", count, tostring(known))
        othersWindow()
    end
    S.known = count
end

-- The request is over (read, given up or thrown away): nothing to wait for after a reopen.
local function settle(outcome, count)
    if F.db.scanPending then
        S.log(outcome, count)
    end
    F.db.scanPending = nil
    S.known = F.AH.replicateCount()
    -- Calls left unanswered in a row lengthen the wait before the next (S.window).
    if outcome == "no answer" then
        F.db.scanMisses = (tonumber(F.db.scanMisses) or 0) + 1
    elseif outcome == "read" or outcome == "empty list" then
        F.db.scanMisses = nil
    end
end

local function remember(j)
    F.db.scanPending = {
        at = j.at,
        scope = j.scope,
        base = j.base,
        baseMark = j.baseMark,
        queued = j.queued,
    }
end

local function startBlocker()
    if S.rebuild then
        return "rebuilding"
    end
    if S.job then
        return "busy"
    end
    if not F.AH.isOpen() then
        return "closed"
    end
    -- A client without the full scan API (C_AuctionHouse.ReplicateItems) says so instead of failing.
    if not F.Compat.caps.fullScan then
        return "unavailable"
    end
    countUnseen()
    if S.cooldown() > 0 then
        return "cooldown"
    end
    if
        F.Trade.busy()
        or F.Trade.postingNow()
        or F.Deals.searching()
        or F.Deals.preFlight()
        or F.Sniper.inFlight()
        or F.AH.queryHeld("browse", 1)
    then
        return "busy"
    end
end

-- Would S.start send now? The same checks without sending anything and without spending the
-- stuck-throttle allowance (AH.available only watches), so the Full scan button can be greyed out
-- while a press would only fail (cooldown, a purchase or search in flight, server busy). The
-- click still runs S.start, which checks again.
function S.canStart()
    local blocker = startBlocker()
    if blocker then
        return false, blocker
    end
    if F.AH.available and not F.AH.available() then
        return false, "throttled"
    end
    return true
end

-- Whether a click on Full scan can wait for its turn: a search, a check or the auction house's own
-- pause between two messages is in the way, never the player's purchase or post. In the first seconds
-- after opening, the checks of the player's own auctions nearly always are, and a button greyed out
-- then read as a scan that does not work.
function S.canQueue()
    local ok, why = S.canStart()
    return not ok
        and (why == "busy" or why == "throttled")
        and not S.job
        and not F.Trade.busy()
        and not F.Trade.postingNow()
end

S.WANT = 20 -- seconds a clicked full scan waits for its turn

-- The Full scan button: sent at once, or as soon as the search in flight ends. Meanwhile no other
-- search starts but the player's own clicks (Deals.step, Deals.holding).
function S.request()
    if S.wanted then
        return false, "scan_queued"
    end
    local ok, why = S.start()
    if ok or not S.canQueue() then
        return ok, why
    end
    S.wanted = clock() + S.WANT
    F.Log.trace("scan.queue", "%s", why)
    F.Engine.changed()
    return false, "scan_queued"
end

local function sendWanted()
    if not F.AH.isOpen() or S.job or S.cooldown() > 0 then
        S.wanted = nil
    elseif clock() > S.wanted then
        S.wanted = nil
        F.Engine.notify("busy") -- the click is not dropped without a word
    elseif S.canStart() then
        local queued = math.max(0, clock() - (S.wanted - S.WANT))
        S.wanted = nil
        local ok, why = S.start(queued)
        if not ok then
            F.Engine.notify(why)
        end
    else
        return
    end
    F.Engine.changed()
end

function S.start(queued)
    local blocker = startBlocker()
    if blocker then
        return false, blocker
    end
    -- Not a peek: a throttle stuck on "not ready" is released after a few seconds (AH.ready).
    if not F.AH.ready() then
        return false, "throttled"
    end
    -- The job exists before the request: the answer event may come during the call itself.
    local base = F.AH.replicateCount()
    S.job = {
        state = "waiting",
        at = clock(),
        queued = queued or 0,
        scope = F.Engine.scope(),
        base = base,
        baseMark = F.AH.replicateMark(base),
        last = -1,
    }
    local before, pending = F.db.lastScan, F.db.scanPending
    F.db.lastScan = clock()
    S.late, S.awaited = nil, nil
    S.job.requests = F.AH.requestCount()
    F.AH.claimQuery(S.job, "replicate", "full", 1)
    remember(S.job)
    F.Log.trace("scan.request", "queued %d s", S.job.queued)
    local ok = pcall(F.AH.replicate)
    if not ok then
        F.AH.releaseQuery(S.job)
        F.db.lastScan = before -- nothing reached the server
        F.db.scanPending = pending
        S.job = nil
        return false, "error"
    end
    F.db.scanOther = nil
    F.Engine.changed()
    return true
end

-- The auction house opened again (also after /reload): the player's request sent before, not answered
-- or not read yet, is waited for again. An answer that came meanwhile is in the client's list. A scan
-- the player stopped is not taken up, nor one another addon sent (0x38 waited for those too).
function S.resume(scope)
    local p = F.db.scanPending
    if S.job or type(p) ~= "table" then
        return false
    elseif p.other then
        settle("closed while waiting")
        return false
    end
    local age = clock() - (p.at or 0)
    if p.scope ~= scope or age > S.ANSWER_WAIT + (p.answered and 600 or 0) or age < 0 then
        if p.scope ~= scope then
            -- Its answer can still come while this house is open: that list is not this house's.
            S.foreign = { scope = p.scope, at = p.at }
        end
        settle(p.answered and "closed while reading" or "closed while waiting")
        return false
    end
    S.job = {
        state = "waiting",
        at = p.at,
        queued = tonumber(p.queued) or 0,
        readAt = tonumber(p.readAt),
        -- An answer that already arrived is in the client: its wait counts from the reopening.
        -- Counted from the call, such a request (kept 10 minutes longer above) was given up on the
        -- first frame.
        waitFrom = p.answered and clock() or nil,
        scope = scope,
        base = p.base,
        -- An answer that already arrived is read at once (any list differs from this mark).
        baseMark = p.answered and "resumed" or p.baseMark,
        last = -1,
        resumed = true,
    }
    F.AH.claimQuery(S.job, "replicate", "full", 1)
    F.Engine.notify("scan_resumed")
    return true
end

-- WoW Forever does not always send REPLICATE_ITEM_LIST_UPDATE (seen in game): the scan is
-- also taken once the number of replicated auctions changed and stopped growing for a second.
-- The server sends the list in parts (1024, 2048, 24576 ... auctions), with pauses between them
-- that can last seconds: reading after one quiet second read a part (in game: 1024 of 300 000).
-- The answer is taken once the list differs from the one before the request and has not changed
-- for S.SETTLE seconds; a list far smaller than the house's last full scan waits longer (S.SHORT
-- quiet seconds, or the end of the wait).
S.SETTLE = 5
-- WoW Forever sends 1024 auctions at a time, so a list of any other size already holds the last of
-- them (S.isPart): it is only watched this long. The count is compared once more after the reading.
S.SETTLE_LAST = 2
S.SHORT = 60
-- An answer of 0 auctions is taken as a refusal only after it stays empty this long (S.onReplicate).
S.EMPTY_WAIT = 60

-- The size of a complete list of this house: the largest complete scan of the last day (saved as
-- `peak`), else the last scan of the last day. Measuring against the last scan alone let partial
-- answers pass once one had been taken (in game: 28 672, 30 720, 73 728 of about 250 000 auctions,
-- read one after the other). An older scan is no measure: a house that shrank to under half of it
-- meanwhile would have every later list rejected as a part, and none read again.
S.PEAK_AGE = 86400
-- The largest complete list of the last day, or nil.
function S.freshPeak(market)
    local peak = market.peak
    if type(peak) == "table" and U.finite(peak.total) and clock() - (peak.at or 0) <= S.PEAK_AGE then
        return peak.total
    end
end
-- A whole number of the server's 1024-auction parts: the answer is certainly not complete.
function S.isPart(n)
    -- The 1024-row paging pattern is a Forever server behaviour. Retail can return a
    -- complete list whose size happens to be divisible by 1024, so never reject it from
    -- that coincidence. Retail completeness is reported by its own API/event state.
    if F.AH.isRetail and F.AH.isRetail() then
        return false
    end
    return U.finite(n) and n > 0 and n % S.PART == 0
end
function S.reference(scope)
    local market = F.Data.market(F.db, scope)
    local best = S.freshPeak(market) or 0
    local last = S.last and S.last.scope == scope and S.last or market.last
    local total = type(last) == "table" and not last.partial and last.total or nil
    if U.finite(total) and total > best and clock() - (last.at or 0) <= S.PEAK_AGE then
        best = total
    end
    return best
end

-- A part of the answer: a list far smaller than a complete one of this house, or one whose size is
-- a whole number of the server's 1024-auction parts. In game every part read so far was such a
-- multiple (36 864, 54 272, 64 512, 88 064, 122 880, 185 344) while complete lists were not
-- (188 401); a complete list lands on a multiple once in 1024 scans and then is not read at all (the
-- next scan is).
-- A house changes little between two scans 15 minutes apart: a list under 75% of the last complete
-- scan of the last 3 hours is a part (in game 185 980 of 283 783 stopped for a minute and was read
-- as a smaller house). With no complete scan that recent (after a break the house may have changed
-- more), a list under half of the largest of the day is.
S.PART = 1024
S.SHORT_SHARE = 0.75
S.RECENT = 3 * 3600
S.STALE_SHARE = 0.5
function S.isShort(scope, n)
    if not U.finite(n) or n <= 0 then
        return false
    end
    if S.isPart(n) then
        return true
    end
    local market = F.Data.market(F.db, scope)
    local last = S.last and S.last.scope == scope and S.last or market.last
    if
        type(last) == "table"
        and not last.partial
        and U.finite(last.total)
        and last.total > 0
        and clock() - (last.at or 0) <= S.RECENT
    then
        return n < last.total * S.SHORT_SHARE
    end
    local ref = S.reference(scope)
    return ref > 0 and n < ref * S.STALE_SHARE
end

local function polled(j, now)
    if now - (j.polled or 0) < 1 then
        return false
    end
    j.polled = now
    local n = F.AH.replicateCount()
    local mark = F.AH.replicateMark(n)
    if mark ~= j.lastMark then
        j.quietSince = now
    end
    -- Rows the client has held for a second or more, of the new list: they can be read (readArriving).
    j.arrived = (j.seen or 0) > 0 and math.min(j.last, n) or 0
    j.last, j.lastMark = n, mark
    if n <= 0 or mark == j.baseMark then
        return false
    end
    -- Only a list other than the one before the call counts as seen: the last scan's list, still
    -- in the client, made every unanswered call look like a list that kept changing (no miss
    -- counted, so the wait before the next call never grew).
    j.seen = math.max(j.seen or 0, n)
    local quiet = now - (j.quietSince or now)
    local whole = not (F.AH.isRetail and F.AH.isRetail()) and not S.isPart(n)
    if quiet < (whole and S.SETTLE_LAST or S.SETTLE) then
        return false
    end
    -- A part is never read, however long it stays the same: the rest is waited for (S.step ends
    -- the wait and drops it). A house that really shrinks does so a little between two scans.
    return not S.isShort(j.scope, n)
end

local function stopReprice()
    local work = S.repricing
    if work and work.hold then
        F.Data.release(work.hold, "reprice")
        work.hold = nil
    end
    if work and work.liveHold then
        F.Data.release(work.liveHold, "reprice")
    end
    S.repricing = nil
end

local function releaseGroups(j)
    if j and j.groupHold then
        F.Data.release(j.groupHold, "scan")
        j.groupHold = nil
    end
end

-- Nothing of the list is read yet: whatever was read of an earlier one is dropped.
local function openRows(j)
    j.index = 0
    j.groups, j.order, j.endings, j.deferred, j.materials = {}, {}, {}, {}, 0
    j.row, j.keys, j.ownerTags, j.links = {}, {}, {}, {}
    j.read, j.skipped, j.own, j.retainedRows = 0, 0, 0, 0
    j.named, j.unreadable, j.missing, j.bids, j.keptRows = nil, nil, nil, nil, nil
    j.waitBy, j.waitHead, j.waitTail, j.waitLeft = nil, nil, nil, nil
    -- Units of the player's own lots per item key; items with a row waiting for item data (ingest).
    j.ownUnits, j.held = {}, {}
    j.anchors, j.anchorOwners = {}, {}
    -- One scan keeps to the settings it began with (Settings, Scanning and Deal checks).
    j.keepRows, j.bidTime = M.check(F.db.settings, "scanRows"), M.check(F.db.settings, "bidTime")
    F.AH.refreshPlayer()
    j.lots = F.AH.canTrackLots()
    F.Raw.open(j)
    releaseGroups(j)
    j.groupHold = F.Data.acquire(j.groups, "scan")
end

-- The list ended or was replaced before it was whole: the rows read so far belong to nothing.
local function dropRows(j)
    releaseGroups(j)
    j.index, j.arrived = nil, 0
    j.groups, j.order, j.endings, j.deferred, j.anchors, j.anchorOwners = nil, nil, nil, nil, nil, nil
    j.waitBy, j.waitHead, j.waitTail, j.waitLeft, j.bids = nil, nil, nil, nil, nil
    F.Raw.open(j)
end

-- Were the rows read while the list arrived still in their places when it was whole? One row in
-- S.ANCHOR was marked as it was read. The game does not say that a growing list keeps its order, or
-- that a row has its seller from the start (without one the player's own lots pass for another
-- seller's), so both are looked at and never taken for granted.
S.ANCHOR = 512
local function rowsMoved(j)
    for n, mark in ipairs(j.anchors) do
        local owner = j.anchorOwners[n]
        local now, ownerNow = F.AH.replicateAnchor((n - 1) * S.ANCHOR)
        if now ~= mark or owner and ownerNow and owner ~= ownerNow then
            return true
        end
    end
    return false
end

local function beginReading(j, total)
    F.AH.releaseQuery(j)
    S.awaited = nil -- the list read now is the one another addon waited for too
    j.readAt = j.readAt or clock()
    if F.db.scanPending then
        F.db.scanPending.answered = true
        F.db.scanPending.readAt = j.readAt
    end
    j.state, j.total = "reading", total
    F.Engine.dirty = true
    j.prefetch = nil
    -- Every caller holds a part back (S.isShort): what is read here is the whole list.
    local early = j.index or 0
    if early > total or early > 0 and rowsMoved(j) then
        -- The list was rearranged under the reader: all of it is read again, and no later scan of
        -- this session starts early.
        S.moves = true
        F.Log.trace("scan.moved", "%d rows read early are read again", early)
        early = 0
    end
    if early == 0 then
        openRows(j)
    end
    j.anchors, j.anchorOwners = nil, nil
    F.Log.trace(
        "scan.read",
        "%d auctions after %d s, %d of them read while they arrived",
        total,
        j.readAt - (j.at or j.readAt),
        early
    )
end

-- What the 15 seconds after the last auction are spent on: the rows still waiting, and how often the
-- client had dropped an item it already loaded, so that it was asked for again.
local function traceWait(j, name)
    if F.Log.dev() then
        local q = F.AH.queueStats()
        F.Log.trace(
            name,
            "%d rows wait for item data, %d read by the kind kept; items asked %d, again %d, queued %d",
            j.waitLeft or 0,
            j.keptRows or 0,
            q.sent,
            q.again,
            q.queued
        )
    end
end

-- The auction house closed: the scan stops, but its request stays remembered (S.resume). A list
-- already read is finished all the same: that is local work, and its request is settled already
-- (beginFinish), so nothing would read it again. `clicked`: the player stopped it, so it is over and
-- does not go on by itself when the auction house opens again.
function S.stop(clicked)
    if S.repricing then
        if S.repricing.settingsChanged then
            S.repricing.last.resumeLimits = true
        end
        stopReprice()
    end
    if S.wanted then
        S.wanted = nil
        F.Engine.notify("scan_cancelled")
    end
    local j = S.job
    if not j or j.state == "finishing" then
        return
    end
    F.AH.releaseQuery(j)
    releaseGroups(j)
    S.job = nil
    if clicked then
        settle("stopped")
        F.Engine.notify("scan_stopped")
    elseif j.other then
        -- The list stays in the client: the next visit to this house reads it from the start.
        S.awaited = { at = j.at, by = j.other, scope = j.scope, baseMark = "stopped" }
    else
        F.Engine.notify(j.state == "waiting" and "scan_paused" or "scan_paused_reading")
    end
end

-- AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED right after our own request: the server threw the request
-- away, so nothing will answer it. The next try is allowed in 10 seconds.
function S.onDropped()
    local j = S.job
    if j and j.state == "waiting" and clock() - (j.at or 0) <= 3 then
        -- The event has no request id. Keep the operation evidence for diagnostics
        -- and allow a retry without treating a foreign drop as a confirmed answer.
        S.ambiguous = { at = clock(), scope = j.scope, token = j.at }
        -- Keep the wait alive until an owned response or the normal timeout. A
        -- foreign request can have caused this event.
        F.Engine.notify("scan_ambiguous")
    end
end

-- AUCTION_HOUSE_SHOW_ERROR: "internal auction error" within S.REFUSE_WAIT seconds of our request,
-- with nothing else sent since, is the server refusing the scan: waiting ten minutes for it would
-- only hold everything else back. The error names no request, so anything less certain is left to
-- the normal wait. The server's 15 minutes still count from the call. A list that comes all the same
-- is read (S.onReplicate).
S.REFUSE_WAIT = 10
function S.onError(code)
    local j = S.job
    local codes = Enum and Enum.AuctionHouseError
    if not (j and codes and codes.DatabaseError and code == codes.DatabaseError) then
        return
    end
    if j.state ~= "waiting" or j.resumed or (j.seen or 0) > 0 then
        return
    end
    if clock() - (j.at or 0) > S.REFUSE_WAIT or j.requests ~= F.AH.requestCount() then
        return
    end
    F.AH.releaseQuery(j)
    S.job = nil
    S.late, S.lateScope = j.at, j.scope
    settle("refused by the server", 0)
    F.Engine.notify("scan_refused")
end

-- The list of a scan another addon asked for is read here too, unless Settings, Scanning, "Read other
-- addons' full scans" (readOtherScans) is off. Nothing is held back while it is on its way: this
-- is no job of ours until the list is whole (watchOther), so the player's own searches and the quick
-- scan go on. `list`: the list is known to have arrived, so any list in the client is the new one.
local function awaitOther(by, list)
    if not F.db.settings.readOtherScans then
        return
    end
    local base = not list and F.AH.replicateCount() or nil
    S.awaited = {
        at = clock(),
        by = by or true,
        -- A call from the opening event comes before the house is known: the first look fills it in.
        scope = F.AH.isOpen() and F.Engine.scope() or nil,
        baseMark = base and F.AH.replicateMark(base) or "arrived",
    }
end

local function watchOther(now)
    local w = S.awaited
    if not w or not F.AH.isOpen() then
        return
    end
    w.scope = w.scope or now - w.at <= 5 and F.Engine.scope() or nil
    if
        not F.db.settings.readOtherScans
        or not w.scope
        or now - w.at > ((w.seen or 0) > 0 and S.GROW_WAIT or S.ANSWER_WAIT)
    then
        S.awaited = nil
        return
    end
    -- Another house's list says nothing about this one, and one long job runs at a time.
    if w.scope ~= F.Engine.scope() or S.rebuild or F.Sniper.quick or not polled(w, now) then
        return
    end
    S.awaited, S.otherAt, S.known = nil, nil, w.last
    S.job = { state = "waiting", at = w.at, waitFrom = now, scope = w.scope, other = w.by }
    beginReading(S.job, w.last)
    F.Engine.notify("scan_other_read")
end

-- Another addon called ReplicateItems (Core: E.hookReplicate); `by` is its name when the client tells.
-- A full scan is asked for here only after a click on Full scan. Each call starts the
-- server's 15 minutes again, also one made while a scan of ours runs or before the auction house
-- window shows (addons that scan on their own send it from the opening event), so the button counts
-- down from this one.
function S.onOtherScan(by)
    local answered = clock() - (F.db.lastScan or 0) >= S.COOLDOWN
    F.Log.trace("scan.other", "%s", tostring(by or "?"))
    othersWindow(by)
    S.late = nil
    if S.job then
        return
    end
    S.known = nil
    awaitOther(by)
    -- A call inside the window counted from the call before is not answered: nothing to rest for.
    if answered then
        S.otherAt = clock()
        F.Engine.notify("scan_other")
    end
end

-- Another addon's full scan is on its way. The sniper rests meanwhile, because the answer did not come
-- at all while it searched (S.blocking); what the player clicks goes on.
S.OTHER_WAIT = 60
function S.othersTurn()
    return S.otherAt ~= nil and clock() - S.otherAt < S.OTHER_WAIT
end

-- Seconds until the server gives another full scan, when the last one was surely answered: that wait
-- is not a guess, so /ff rescan does not lift it. 0 otherwise.
function S.answeredWait()
    local last = type(F.db.scanLog) == "table" and F.db.scanLog[1]
    if last and last.outcome == "read" and U.finite(last.at) then
        return math.max(0, S.COOLDOWN - math.max(0, clock() - last.at))
    end
    return 0
end

function S.onReplicate()
    local j = S.job
    if j and (j.state ~= "waiting" or not F.AH.ownsQuery(j)) then
        return
    end
    local total = F.AH.replicateCount()
    if not j then
        -- A late event for the scan just read (it was taken by polling) is not a new scan.
        local last = S.last
        if last and last.total == total and clock() - (S.finishedAt or 0) < 300 then
            return
        end
        -- A late answer to a request made at another house (S.resume): the account's window
        -- counted from that call lets no other answer come before its end.
        local foreign = S.foreign
        if foreign and foreign.scope ~= F.Engine.scope() and clock() - (foreign.at or 0) <= S.GROW_WAIT then
            return
        end
        -- The same for a request that was refused or not answered in time there.
        if S.late and S.lateScope ~= F.Engine.scope() and clock() - S.late <= S.GROW_WAIT then
            return
        end
        if not U.finite(total) or total <= 0 then
            return
        end
        if S.late and clock() - S.late <= S.GROW_WAIT and F.AH.isOpen() then
            -- The player's own scan, which the server seemed to refuse or to leave unanswered.
            S.job = { state = "waiting", at = S.late, waitFrom = clock(), scope = F.Engine.scope() }
            S.late = nil
            if S.isShort(S.job.scope, total) then
                S.job.baseMark, S.job.last, S.job.seen = -1, total, total
                F.AH.claimQuery(S.job, "replicate", "full", 1)
                remember(S.job)
            else
                beginReading(S.job, total)
            end
            return
        end
        -- Another addon's list, or one of a scan the player stopped. Only the time counts. The server
        -- gives one list per window, so with no request known in the last minutes this one was sent
        -- without our hook seeing it.
        if clock() - (F.db.lastScan or 0) > S.GROW_WAIT then
            othersWindow()
            F.Engine.notify("scan_other")
            awaitOther(nil, true)
        end
        S.known = total
        if not S.isPart(total) then
            S.otherAt = nil
        end
        return
    end
    if U.finite(total) and total > 0 and S.isShort(j.scope, total) then
        -- The event also comes for a part of the answer: the polling waits for the rest.
        return
    end
    if not U.finite(total) or total <= 0 then
        -- In game the server first clears the list (an event with 0 auctions) and sends the
        -- auctions 10-15 seconds later: giving up here reported "empty list" and then read the real
        -- answer as another addon's scan. The wait goes on; S.step gives up after S.EMPTY_WAIT.
        j.emptyAt = j.emptyAt or clock()
        return
    end
    beginReading(j, total)
end

-- Row i of the list (F.AH.replicateRow); nil when it cannot be read.
local function readRow(i, reuse, links)
    local ok, r = pcall(F.AH.replicateRow, i, reuse, links)
    return ok and r or nil
end

-- Rows waiting for item data are kept per item, in scan order (j.waitBy[id]): an
-- item's rows are read again only once its data has arrived, and only from the first row still
-- waiting. Reading every waiting row again on each pass cost a full pass over the API for
-- 210 000 rows of 150 items (most rows are commodities), took 30 seconds or more a pass in a busy
-- city and reached the end of the wait with most of the list unread.
-- A row whose item is not known yet waits in j.deferred and is read once more when the wait begins
-- (recover). A row of a known item waits only by item: also listing it in j.deferred kept a second
-- index per waiting row (4 MB at 200 000 rows) and nothing read it.
local function enqueueWait(j, list)
    if j.waitTail then
        j.waitTail.next = list
    else
        j.waitHead = list
    end
    j.waitTail = list
end

local function defer(j, i, id)
    if not id then
        j.deferred[#j.deferred + 1] = i
        return
    end
    j.waitBy = j.waitBy or {}
    local list = j.waitBy[id]
    if not list then
        list = { id = id, pos = 1, n = 0 }
        j.waitBy[id] = list
        enqueueWait(j, list)
    end
    -- list.n, not #list: a row read is cleared from the front, and # is not defined on a list
    -- with a gap at its start.
    list.n = list.n + 1
    list[list.n] = i
    j.waitLeft = (j.waitLeft or 0) + 1
end

-- Items whose data the game failed to load (ITEM_DATA_LOAD_RESULT with success false, S.itemFailed)
-- and that C_Item.DoesItemExistByID does not know either: auctions of items the server no longer
-- has. Their rows never become readable, and waiting for them held the end of every scan back by
-- S.RECOVER seconds. Such rows are given up at once and their items count as unread (never sold).
-- Neither sign alone is trusted: a load may fail once, and DoesItemExistByID says false for an
-- item that is merely not cached yet. A successful load later clears the mark (S.itemLoaded).
S.missing = {}
function S.itemFailed(id)
    if type(id) == "number" then
        S.missing[id] = clock()
    end
end
local function missingItem(id)
    local at = id and S.missing[id]
    if not at then
        return false
    end
    if clock() - at > S.MISSING_AGE then
        S.missing[id] = nil
        return false
    end
    return not F.Compat.itemExists(id)
end
-- A row of an item the server does not have: counted as skipped, its item as unread.
local function giveUp(j, id, rows)
    j.skipped = j.skipped + rows
    j.missing = j.missing or {}
    j.missing[id] = true
end

-- On a cold client some items would arrive seconds after the last row. Give the last scan the
-- first free places during the server wait. Do not open the whole saved history just to warm the
-- cache. Rows of a new item still request their ID when ingest reaches them.
local function prefetch(j)
    if j.prefetched or j.index then
        return
    end
    local room = F.AH.prefetchRoom()
    if room <= 0 then
        return
    end
    local p = j.prefetch
    if not p then
        local last = S.last
        local since = clock() - S.PEAK_AGE
        local listed = last and last.scope == j.scope and (last.at or 0) >= since and last.listed
        if not listed then
            j.prefetched = true
            return
        end
        p = { listed = listed, seen = {}, known = {} }
        j.prefetch = p
    end
    local done = budget(2, S.PREFETCH)
    for _ = 1, S.PREFETCH do
        local id
        if not p.listed then
            id = table.remove(p.known)
            if not id then
                j.prefetched, j.prefetch = true, nil
                return
            end
        else
            local source = p.listed
            local key = next(source, p.key and source[p.key] and p.key or nil)
            p.key = key
            if key == nil then
                p.listed, p.seen = nil, nil
            else
                local item = type(key) == "string" and tonumber(key:match("^[gci]:(%d+)"))
                if item and not p.seen[item] then
                    p.seen[item] = true
                    if F.AH.keptKind(item) then
                        p.known[#p.known + 1] = item
                    else
                        id = item
                    end
                end
            end
        end
        if id then
            F.AH.requestItem(id)
            room = room - 1
        end
        if room <= 0 or done() then
            return
        end
    end
end

-- True when the game holds the item's data (else it is asked for, paced by F.AH.requestItem).
local function dataLoaded(id)
    if F.Compat.itemCached(id) == false then
        F.AH.requestItem(id)
        return false
    end
    return true
end

-- One row of the list as read (readRow; nil when it could not be read); false when it has to wait
-- for item data (read again later, S.step).
-- `held`: items with a row waiting in this pass. Their later rows wait too: an item's lots must be
-- read in scan order (lot tracking compares them in that order), and a row read before an earlier
-- one of its item made a lot look partly sold.
local function ingest(j, r, held, mine, name)
    if not r then
        j.skipped = j.skipped + 1
        j.unreadable = (j.unreadable or 0) + 1
        return true
    end
    if not r.complete then
        if missingItem(r.id) then
            giveUp(j, r.id, 1)
            return true
        end
        -- One item can have thousands of lots. Recovery retries the ID if its answer is late.
        if not held[r.id] then
            if not F.AH.itemPending(r.id) then
                F.AH.requestItem(r.id)
            end
            held[r.id] = true
        end
        return false
    end
    if held[r.id] then
        return false
    end
    if not j.named and r.owner and r.owner ~= "" then
        j.named = true -- the list names the sellers: the player's own lots are told apart
    end
    if mine == nil then
        mine = F.AH.isPlayer(r.owner)
    end
    local bid = (r.minBid or 0) > 0 and r.band and r.band <= j.bidTime and not mine
    local buyout = r.buyout > 0 and r.count > 0
    if not bid and not buyout then
        return true
    end
    local key, kind = F.AH.keyFor(r.id, r.link, j.keys, name)
    if bid and key then
        F.Bids.consider(j, key, kind, r)
    end
    if not buyout then
        return true
    end
    if not key then
        held[r.id] = true
        return false
    end
    if mine then
        j.own = j.own + 1
        j.ownUnits[key] = (j.ownUnits[key] or 0) + r.count
        return true
    end
    local g = j.groups[key]
    if not g then
        g = { key = key, kind = kind, id = r.id, link = r.link, lots = {}, buckets = {}, units = 0 }
        if r.kept and not F.AH.itemPending(r.id) then
            F.AH.requestItem(r.id) -- refresh the name and vendor price without holding up this lot
        end
        j.groups[key] = g
        j.order[#j.order + 1] = key
        if kind == "gear" and not F.AH.isRetail() then
            -- The endings of one item, for the rare ones among them. Most items have one: no table for those.
            local same = j.endings[r.id]
            if type(same) == "table" then
                same[#same + 1] = key
            else
                j.endings[r.id] = same and { same, key } or key
            end
        end
        -- Record this scan's material prices before valuing gear, even if the server sent
        -- weapons first. Only swap the group keys, preserving each item's lot order.
        if F.Disenchant.isMaterial(r.id) then
            j.materials = j.materials + 1
            j.order[j.materials], j.order[#j.order] = key, j.order[j.materials]
        end
        if kind ~= "gear" and j.links and r.link and r.link ~= "" then
            j.links[r.id] = r.link
        end
    elseif not g.link then
        g.link = r.link -- its first lots were read before the item loaded
    end
    if r.kept then
        j.keptRows = (j.keptRows or 0) + 1
    end
    local unit = r.buyout / r.count
    M.bucketAdd(g.buckets, unit, r.count)
    -- Lot tracking retains a prefix. Keep price totals for the rest too
    -- because every cheaper listing is in front of a resale.
    if not (j.lots and r.band) or g.seq and #g.seq >= 3 * M.LOTS then
        local p = math.floor(unit + 0.5)
        local extra = g.extraPrices or {}
        extra[p] = (extra[p] or 0) + r.count
        g.extraPrices, g.extraLots = extra, (g.extraLots or 0) + 1
    end
    if j.lots and r.band then
        -- Scan order is creation order: the sequence is what lot-by-lot sales tracking compares.
        local seq = g.seq or {}
        g.seq = seq
        if #seq < 3 * M.LOTS then
            seq[#seq + 1] = math.floor(unit + 0.5)
            seq[#seq + 1] = r.count
            seq[#seq + 1] = r.band
            g.owners = g.owners or {}
            g.owners[#g.owners + 1] = M.ownerTag(r.owner, j.ownerTags)
        end
    end
    g.units = g.units + r.count
    -- Keep the exact price, units and seller together. The false seller keeps the array dense
    -- even when the game gave no name. The order of ties matters to individual auctions.
    local lots = g.lots
    local n = #lots
    if n < j.keepRows * 3 then
        lots[n + 1], lots[n + 2], lots[n + 3] = unit, r.count, r.owner or false
        j.retainedRows = (j.retainedRows or 0) + 1
    else
        if not g.worst then
            local w, at = -1, nil
            for i = 1, n, 3 do
                if lots[i] > w then
                    w, at = lots[i], i
                end
            end
            g.worst, g.worstUnit = at, w
        end
        if unit < g.worstUnit then
            local i = g.worst
            F.Sellers.overflow(g, lots[i], lots[i + 2], lots[i + 1])
            lots[i], lots[i + 1], lots[i + 2] = unit, r.count, r.owner or false
            g.worst = nil
        elseif unit == g.worstUnit then
            F.Sellers.overflow(g, unit, r.owner, r.count)
        end
    end
    j.read = j.read + 1
    return true
end

local function cheaper(a, b)
    return a.unit < b.unit
end

local function vendorResult(stats, deal, reason, why)
    stats.belowVendor = stats.belowVendor + 1
    local reasons = stats.vendorReasons
    if not reasons then
        return
    end
    if F.Deals.route(deal, "vendor") then
        stats.vendorDeals = stats.vendorDeals + 1
    else
        local code = why.vendor or (reason == "blocked" and "blocked" or "other")
        reasons[code] = (reasons[code] or 0) + 1
    end
end

local function countReset(stats, reset, change)
    stats.resetDeals = math.max(0, (stats.resetDeals or 0) + change)
    if reset.weak then
        stats.resetWeak = math.max(0, (stats.resetWeak or 0) + change)
    end
    if (reset.perDay or 0) <= 0 then
        stats.resetNoSales = math.max(0, (stats.resetNoSales or 0) + change)
    end
    if not U.finite(reset.saleChance) then
        stats.resetNoChance = math.max(0, (stats.resetNoChance or 0) + change)
    elseif reset.saleChance < M.SALE_UNLIKELY then
        stats.resetLowChance = math.max(0, (stats.resetLowChance or 0) + change)
    end
end

local function resaleResult(stats, deal, reason, why)
    if F.Deals.route(deal, "flip") then
        stats.resaleDeals = stats.resaleDeals + 1
    else
        local code = why.resale or (reason == "blocked" and "blocked" or "other")
        stats.resaleReasons[code] = (stats.resaleReasons[code] or 0) + 1
    end
    local reset = F.Deals.route(deal, "median")
    if reset then
        countReset(stats, reset, 1)
    end
end

-- Return a vendor price and whether item data is known for this scan. Gear endings
-- share item IDs, so cache definitive lookups for the duration of this scan.
local function scanVendor(j, id)
    local s = F.db and F.db.settings
    local margin = tonumber(s and s.vendorMargin) or 0
    if margin > 0 and F.Market.unit(s, "vendorMargin") == "exact" then
        margin = -margin -- copper taken off, not a percent: another price for the same number
    end
    if j.vendorMargin ~= margin then
        -- Settings can be changed while a large finish is split over frames. Do not
        -- reuse a price calculated with a previous vendor margin.
        j.vendorMargin = margin
        j.vendorPrices, j.vendorKnown = {}, {}
    end
    local prices, known = j.vendorPrices, j.vendorKnown
    if prices and prices[id] ~= nil then
        if j.stats then
            j.stats.vendorCacheHits = (j.stats.vendorCacheHits or 0) + 1
        end
        local value = prices[id]
        return value ~= false and value or nil, true
    end
    if j.stats then
        j.stats.vendorLookups = (j.stats.vendorLookups or 0) + 1
    end
    local value = F.AH.vendorPrice(id)
    F.AH.keepKind(id)
    if value then
        if prices then
            prices[id] = value
        end
        if known then
            known[id] = true
        end
        return value, true
    end
    local isKnown = F.AH.vendorKnown(id)
    if known then
        known[id] = isKnown == true
    end
    if isKnown and prices then
        prices[id] = false
    end
    return nil, isKnown == true
end

S.COMPACT_AT = 512
-- A small number of very deep commodities can cost more than a wide
-- scan. This estimate only turns on reversible row packing. It never evicts
-- an auction or changes which rows feed the sale model.
S.ROW_SOFT_BYTES = 1024 * 1024
local ESTIMATED_ROW_BYTES = 128

-- Only the current item's rows are needed for sorting and evaluation. The scratch rows belong
-- to one frame. Deals keep their own lots and seller lists, and other readers get fresh rows.
local function lotRows(lots, scratch)
    local rows = scratch or {}
    local n = 0
    for i = 1, #lots, 3 do
        n = n + 1
        local row = rows[n]
        if not row then
            row = {}
            rows[n] = row
        end
        row.unit, row.qty, row.owner = lots[i], lots[i + 1], lots[i + 2] or nil
    end
    if lots.owners then
        rows[n].owners = lots.owners
    elseif lots.priceOwners then
        rows[n].priceOwners = lots.priceOwners
    end
    return rows
end

local function clearScratch(rows)
    for i = 1, #rows do
        local r = rows[i]
        r.unit, r.qty, r.owner, r.owners, r.priceOwners = nil, nil, nil, nil, nil
    end
end

local function groupRows(g)
    return g.lots and lotRows(g.lots) or U.unpackRows(g.packedRows)
end

local function openGroup(g, k)
    if k == "rows" then
        local rows = groupRows(g)
        setmetatable(g, nil)
        g.lots = nil
        g.rows, g.packedRows, g.keptUnits, g.keptLow = rows, nil, nil, nil
        return rows
    end
end

local liveGroup = { __index = openGroup }

local function compactGroup(g, single)
    if g.packedRows then
        return
    end
    if g.lots then
        local lots = g.lots
        local packed = U.packScanLots(lots)
        if packed then
            local n, units = #lots / 3, 0
            for i = 1, #lots, 3 do
                units = units + lots[i + 1]
            end
            g.keptUnits, g.keptLow = units, lots[1]
            g.packedRows, g.lots = packed, nil
            setmetatable(g, liveGroup)
            return n
        end
        return
    end
    local rows = g.rows
    if not rows or #rows == 0 or #rows == 1 and not single then
        return
    end
    local packed = U.packRows(rows)
    if packed then
        local count = 0
        for _, r in ipairs(rows) do
            count = count + r.qty
        end
        g.keptUnits, g.keptLow = count, rows[1].unit
        g.packedRows, g.rows = packed, nil
        setmetatable(g, liveGroup)
        return #rows
    end
end

-- Importing a new key can move the other keys in the Lua table. Restart only the
-- unfinished snapshot, before any sales or expiry decisions have been applied.
function S.historyAdded(history)
    local j = S.job
    if j and j.tidyBuild == history then
        j.tidyBuildKey, j.tidyCount = nil, 0
    end
end

-- An ending's price beside the item's others: its cheapest auction, or its usual price where that is lower. One
-- that is asked for far more than it goes for would make any other look cheap.
local function endingPrice(h, low, now)
    local usual = M.usualTarget(h, now)
    local shared = type(h) == "table" and type(h.shared) == "table" and h.shared.m
    return math.min(low, usual or low, U.finite(shared) and shared > 0 and shared or low)
end

-- The prices of the item's other endings in this scan, once `g` is cheap enough beside their auctions alone.
-- Hardly any ending is, and a scan asks about each one with few auctions, so the figures are collected in two
-- tables kept for it.
local endingKeys, endingLows = {}, {}
local function otherEndings(j, g, history, now)
    local same = j.endings[g.id]
    if type(same) ~= "table" or not g.rows[1] or j.ownUnits[g.key] then
        return nil
    end
    local unit, n, dear = g.rows[1].unit, 0, 0
    for _, key in ipairs(same) do
        local other = key ~= g.key and j.groups[key]
        local lots, low = other and rawget(other, "lots"), nil
        if lots then
            for i = 1, #lots, 3 do
                if not low or lots[i] < low then
                    low = lots[i]
                end
            end
        elseif other then
            local rows = rawget(other, "rows")
            low = rawget(other, "keptLow") or rows and rows[1] and rows[1].unit
        end
        if low then
            n = n + 1
            endingKeys[n], endingLows[n] = key, low
            if unit <= low * M.ENDING_SHARE then
                dear = dear + 1
            end
        end
    end
    -- The middle price is dear enough only if half of the prices are.
    if n < M.ENDING_PEERS or dear * 2 < n then
        return nil
    end
    local prices = {}
    for i = 1, n do
        prices[i] = endingLows[i]
    end
    if unit > M.median(prices) * M.ENDING_SHARE then
        return nil
    end
    for i = 1, n do
        prices[i] = F.Data.reading(endingPrice, history[endingKeys[i]], endingLows[i], now)
    end
    return prices
end

local function finish(j, done)
    if j.rawWait and not F.Raw.sealRecovered(j, budget(4, 4, 1)) then
        return false
    end
    if j.rawParts then
        F.Raw.pack(j)
        if done() then
            return false
        end
    end
    local market = F.Data.market(F.db, j.scope)
    local history = market.history
    local now = j.finishAt
    local deals, stats = j.deals, j.stats
    if not j.saleBooks then
        local previous = S.last and S.last.scope == j.scope and S.last.saleBooks
        j.saleBooks = {}
        if previous then
            if (j.unreadable or 0) > 0 then
                j.saleBooks = previous
            elseif j.unread then
                for key, book in pairs(previous) do
                    if j.unread[book.id] then
                        j.saleBooks[key] = book
                    end
                end
            end
        end
    end
    local slice = { why = {}, reviews = j.reviews, waitGear = j.waitGear }
    function slice.endings(g)
        return otherEndings(j, g, history, now)
    end
    local dayPool = j.compact and {}
    local scratch = {}
    while j.cursor <= #j.order do
        local key = j.order[j.cursor]
        j.cursor = j.cursor + 1
        local g = j.groups[key]
        local lots = g.lots
        local keepFlat = (j.compact or j.denseRows) and #lots > 3
        if keepFlat then
            for i = #scratch, #lots / 3 + 1, -1 do
                scratch[i] = nil
            end
        end
        g.rows, g.lots = lotRows(lots, keepFlat and scratch), nil
        g.worst, g.worstUnit = nil, nil
        if #g.rows > 1 then
            table.sort(g.rows, cheaper)
        end
        if g.tailOwners then
            F.Sellers.finishRows(g)
        end
        local complete = not (j.unread and j.unread[g.id])
        local value = complete and M.bucketValue(g.buckets) or nil
        local h = history[key]
        -- Every item of the house gets a history, a single lot too: most gear is listed one at a
        -- time, and without one it had no price, no sales and no Sale chance of its own (an empty
        -- tooltip). A rarely traded item keeps no daily records (below), and S.stale forgets it
        -- after 14 days unseen.
        if complete and not h and g.units >= 1 then
            h = {}
            history[key] = h
            F.Share.historyChanged(history, key)
        end
        local day, low = math.floor(now / 86400), g.rows[1] and g.rows[1].unit
        local soldToday = 0
        local prefix = j.compact and complete and h and F.Data.scanDayPrefix(h, day, S.DAYS, dayPool)
        if complete and h then
            -- Lots first: when they cover the whole item, the flow counts only confirmed sales.
            local confirmed
            if j.lots then
                soldToday, confirmed = S.trackLots(h, g.seq or {}, now, g.owners, key, j.scope, slice)
            end
            M.recordFlow(h, g.buckets, value, now, confirmed)
            -- The cheapest unit of this scan, the market reference's "now" (own lots left out).
            h.scan.low = low
            h.units = g.units
            -- Weekly pattern only for items traded often enough to have one.
            if g.units >= 10 or h.t then
                M.recordTiming(h, value, now, g.units)
            end
            h.days = type(h.days) == "table" and h.days or {}
            if not h.days[1] and (h.hits or 0) <= 0 and g.units < 10 then
                h.days = nil -- a rarely traded item: no daily history kept
            end
        end
        if complete and h and h.days then
            -- How many sellers the scan named, for the "more sellers than usual" warning.
            local sellers, named = 0, {}
            for _, o in ipairs(g.owners or {}) do
                if o > 0 and not named[o] then
                    named[o], sellers = true, sellers + 1
                end
            end
            sellers = sellers > 0 and sellers or nil
            local last = h.days[#h.days]
            if last and last.d == day then
                U.dayOpen(last)
                if low and (not last.min or low < last.min) then
                    last.min = low
                end
                last.m = value or last.m
                last.n = g.units
                last.o = sellers
                F.Data.addDaySales(last, soldToday)
                -- The day's prices from own scans alone (shared scans write cm/cmin).
                if low and (not last.lmin or low < last.lmin) then
                    last.lmin = low
                end
                last.lm = value or last.lm
            else
                h.days[#h.days + 1] =
                    { d = day, min = low, m = value, n = g.units, o = sellers, s = soldToday, lm = value, lmin = low }
                M.trimDays(h, S.DAYS)
            end
            -- The chart's 24 hours and 30 days, one price each (Market.ringPut).
            local price = value or low
            -- One extra hour supplies the baseline for the 24-hour change.
            h.hr = M.ringPut(h.hr, math.floor(now / 3600), price, M.HOURS_KEPT + 1)
            h.mo = M.ringPut(h.mo, day, price, M.MONTH_KEPT)
        end
        -- Price checks keep rows for five minutes. The history already holds the packed lots.
        g.market, g.buckets, g.owners = value, nil, nil
        j.listed[key] = g.units or 1
        stats.items = stats.items + 1
        local vendor, vendorKnown = scanVendor(j, g.id)
        if vendor then
            stats.vendorKnown = stats.vendorKnown + 1
        elseif g.rows[1] and not vendorKnown then
            local waiting = j.waitVendor[g.id] or {}
            j.waitVendor[g.id] = waiting
            g.waitSlot = #waiting + 1
            waiting[g.waitSlot] = g
        end
        g.scope = j.scope
        slice.reviews = complete and j.reviews or nil
        slice.incomplete = not complete or (j.unreadable or 0) > 0
        slice.saleBooks = not slice.incomplete and j.saleBooks or nil
        -- The history keeps M.LOTS lots, so a later reprice could not count the ones past them.
        slice.keepBook = j.lots and g.extraLots
        slice.dayPrefix = prefix
        local deal, reason, medianWhy = F.Deals.evaluate(g, vendor, h, now, slice)
        g.seq, g.extraPrices, g.extraLots = nil, nil, nil
        if vendor and low and low < vendor then
            vendorResult(stats, deal, reason, slice.why)
        end
        resaleResult(stats, deal, reason, slice.why)
        if g.kind == "gear" and (slice.why.resale == "not_selling" or slice.why.resale == "thin") then
            stats.slowGear = (stats.slowGear or 0) + 1
        end
        if medianWhy and medianWhy ~= "off" then
            stats.medianReasons = stats.medianReasons or {}
            stats.medianReasons[medianWhy] = (stats.medianReasons[medianWhy] or 0) + 1
        end
        if h and M.saleability(h, value, now).known then
            stats.salesReady = (stats.salesReady or 0) + 1
        end
        -- Sales measured from one pair of scans only: resale buys at most 2 of them until a second.
        if h and type(h.sales) == "table" and (h.sales.pairs or 0) == 1 then
            stats.onePair = (stats.onePair or 0) + 1
        end
        if deal then
            deals[#deals + 1] = deal
        elseif reason == "collecting" then
            stats.collecting = stats.collecting + 1
        end
        if not deal and reason then
            stats.reasons = stats.reasons or {}
            stats.reasons[reason] = (stats.reasons[reason] or 0) + 1
        end
        local cheap = g.rows[1] and g.rows[1].unit
        -- Keep only potential opportunities after the live listing cache expires.
        -- This index is never used for posting or for a verified purchase.
        if
            complete
            and (
                deal
                or j.reviews.vendor[key]
                or j.reviews.flip[key]
                or j.reviews.disenchant[key]
                or j.waitGear[g.id] and j.waitGear[g.id][key]
                or cheap and (vendor and cheap < vendor or value and cheap < value or not vendorKnown)
            )
        then
            j.profileGroups[key] = g
        end
        local near = deal ~= nil
            or (cheap and vendor and cheap < vendor * 1.25)
            or (cheap and value and cheap < value * 0.7 and g.units >= 3)
        if complete and h then
            h.hits = (h.hits or 0) * 0.9 + (near and 1 or 0)
        end
        if near then
            S.hotInsert(j.hot, { key = key, score = (h and h.hits or 1) + (deal and 5 or 0) })
        end
        if complete then
            F.Sniper.invalidateHistory(h)
        end
        if j.compact then
            -- The daily rows are packed at once: an item has up to 14 tables of them, and the next
            -- item reuses those. The sales tables wait for packLoose, because writing them as text
            -- was half of the time between the last auction read and the deals on screen.
            if h and F.Data.packHistory(h, true, prefix, true) then
                j.packedItems = j.packedItems + 1
            end
            if h then
                j.loose[#j.loose + 1] = key
            end
            if h and dayPool.days and rawget(h, "days") == dayPool.days then
                dayPool = {}
            end
        end
        if keepFlat then
            local units = 0
            for i, row in ipairs(scratch) do
                local k = i * 3
                lots[k - 2], lots[k - 1], lots[k] = row.unit, row.qty, row.owner or false
                units = units + row.qty
            end
            local tail = scratch[#scratch]
            lots.owners, lots.priceOwners = tail.owners, tail.priceOwners
            g.lots, g.rows = lots, nil
            g.keptUnits, g.keptLow = units, low
            setmetatable(g, liveGroup)
            clearScratch(scratch)
            if j.compact and vendorKnown then
                j.wide[#j.wide + 1] = g
            elseif j.denseRows then
                j.packedRows = j.packedRows + (compactGroup(g) or 0)
            end
        end
        if done() then
            return false
        end
    end
    if not j.tidyAt and not j.tidyBuild then
        -- Collect absent keys before removing stale items. Both passes share the frame budget.
        local previous = S.last and S.last.scope == j.scope and S.last or market.last
        j.sweep = j.lots
            and not (
                (j.unreadable or 0) > j.total * 0.005
                or (type(previous) == "table" and (previous.total or 0) > 0 and j.total < previous.total * 0.6)
                or S.isShort(j.scope, j.total)
            )
        j.tidyKeys, j.tidyCount, j.tidyBuild = {}, 0, history
    end
    if j.tidyBuild then
        if j.tidyBuild ~= history or j.tidyBuildKey and not rawget(history, j.tidyBuildKey) then
            j.tidyBuild, j.tidyBuildKey, j.tidyCount = history, nil, 0
        end
        while true do
            local key = next(history, j.tidyBuildKey)
            if key == nil then
                j.tidyBuild, j.tidyBuildKey, j.tidyAt = nil, nil, 1
                break
            end
            j.tidyBuildKey = key
            if not j.groups[key] then
                j.tidyCount = j.tidyCount + 1
                j.tidyKeys[j.tidyCount] = key
            end
            if done() then
                return false
            end
        end
    end
    local keys = j.tidyKeys
    while j.tidyAt <= j.tidyCount do
        local key = keys[j.tidyAt]
        j.tidyAt = j.tidyAt + 1
        local h = history[key]
        if
            type(h) == "table"
            and j.sweep
            and (h.lots or h.pending)
            and not j.groups[key]
            and (h.lotsAt or h.pendingAt or now) < now
        then
            -- Not when rows could not be read at all, or the scan is far smaller than the house's
            -- last one (a partial answer): then a missing item proves nothing.
            local item = U.parseKey(key)
            if not (item and j.unread and j.unread[item.id]) then
                local sold = S.trackLots(h, {}, now, {}, key, j.scope, slice)
                F.Sniper.invalidateHistory(h)
                local days = sold > 0 and F.Data.ownDays(h)
                local today = days and days[#days]
                if today and today.d == math.floor(now / 86400) then
                    F.Data.addDaySales(today, sold)
                end
                h.lots, h.lotsAt = nil, nil
                if h.pending then
                    h.lotsAt = h.pendingAt -- kept for the suspects only, until the next scan
                end
            end
        end
        if h ~= nil and not F.Data.held(h) and F.Data.reading(S.stale, h, now) then
            history[key] = nil
            F.Share.historyChanged(history, key)
        elseif j.compact and F.Data.isOpen(h) and F.Data.packHistory(h, true) then
            j.packedItems = j.packedItems + 1
        end
        if done() then
            return false
        end
    end
    j.tidyKeys = nil
    return F.Bids.rank(j, history, done) ~= nil
end

-- Is the character `owner` one of the realm of `scope`? Owners are "<realm>-<character>", scopes
-- "<realm>[ (HC)]-<faction>", and realm names may hold "-".
local function ofRealm(owner, scope)
    local realm = (tostring(scope):match("^(.*)%-[^%-]*$") or ""):gsub(" %(HC%)$", "")
    return type(owner) == "string" and realm ~= "" and owner:sub(1, #realm + 1) == realm .. "-"
end

-- Compares an item's lots with those of the previous scan and records the sales; keeps this scan's
-- lots for the next comparison. Two steps protect every figure built on sales (sold per day, sale
-- prices, the flow, the daily history and what is shared) from reposts: a lot that got smaller is
-- sold at once; a lot that vanished whole is a suspect (h.pending) and sold only when the next scan
-- shows no new lot of its price and count (M.confirmGone). Returns the units sold, and the confirmed
-- sales by price when the lots cover the whole item (nil otherwise).
-- Units of `key` the player's characters bought on the auction house `scope` (the scan's) after
-- `since` and up to `now`: their purchases took lots too, and are no demand of the market. A purchase
-- at another house or realm took none of these lots. A purchase booked without its house (older
-- versions) counts for the characters of this realm.
function S.ownBought(key, since, now, scope, slice)
    local units = 0
    if not F.db or type(F.db.chars) ~= "table" or not key then
        return units
    end
    scope = scope or F.Engine.scope()
    local bought
    if slice then
        if not slice.bought or slice.untilAt ~= now or slice.scope ~= scope then
            slice.bought, slice.untilAt, slice.scope = {}, now, scope
        end
        if slice.bought[since] then
            return slice.bought[since][key] or 0
        end
        bought = {}
        slice.bought[since] = bought
    end
    -- Read both sources without pruning them. A rebuild may replay older scan times in
    -- order, and a character's overflow can be newer than a merged journal's first entry.
    local function collect(owner, entries, overflow)
        if type(entries) ~= "table" then
            return
        end
        local count = overflow and entries.count or #entries
        local cutoff = overflow and now - F.Data.PURCHASE_KEEP or since
        local sameRealm
        for i = count, 1, -1 do
            local e = overflow and F.Data.purchaseAt(entries, i) or entries[i]
            local at = type(e) == "table" and e.at
            if type(at) == "number" and (at <= since or at < cutoff) then
                break
            end
            if
                type(at) == "number"
                and at <= now
                and (overflow or e.kind == "buy")
                and (e.key == key or bought and type(e.key) == "string")
                and not e.merchant
            then
                if e.scope == nil and sameRealm == nil then
                    sameRealm = ofRealm(owner, scope)
                end
                if (e.scope == scope or e.scope == nil and sameRealm) and type(e.qty) == "number" and e.qty > 0 then
                    if bought then
                        bought[e.key] = (bought[e.key] or 0) + e.qty
                    else
                        units = units + e.qty
                    end
                end
            end
        end
    end
    for owner, c in pairs(F.db.chars) do
        if type(c) == "table" then
            collect(owner, c.journal, false)
            if c.purchaseLedger then
                collect(owner, c.purchaseLedger, true)
            end
        end
    end
    return bought and bought[key] or units
end

-- Takes `units` out of a sale map ({ [price] = units }), cheapest first (purchases take the
-- cheapest lots); returns what is left to take.
local function takeCheapest(map, units)
    local prices = {}
    for price in pairs(map) do
        prices[#prices + 1] = price
    end
    table.sort(prices)
    for _, price in ipairs(prices) do
        if units <= 0 then
            break
        end
        local take = math.min(units, map[price])
        map[price], units = map[price] - take, units - take
        if map[price] <= 0 then
            map[price] = nil
        end
    end
    return units
end

-- Lots that vanished whole, less the player's own purchases (cheapest first).
local function takeOwnFromGone(gone, units)
    if units <= 0 or not gone[1] then
        return gone, units
    end
    local lots = {}
    for i = 1, #gone - 2, 3 do
        lots[#lots + 1] = { gone[i], gone[i + 1], gone[i + 2] }
    end
    table.sort(lots, function(a, b)
        return a[1] < b[1]
    end)
    local out = {}
    for _, lot in ipairs(lots) do
        local take = math.min(units, lot[2])
        units = units - take
        if lot[2] - take > 0 then
            out[#out + 1], out[#out + 2], out[#out + 3] = lot[1], lot[2] - take, lot[3]
        end
    end
    return out, units
end

-- `scope`: the house of the scan (the current one when left out).
function S.trackLots(h, seq, now, owners, key, scope, slice)
    local sold, byPrice, confirmed, fresh, sellers, gone, complete = 0, {}, {}, nil, nil, nil, false
    local undercuts = 0
    local dt = now - (h.lotsAt or 0)
    local compared = h.lots and dt >= 300 and dt <= 3 * 3600
    owners = owners or {}
    local packed = #seq > 0 and M.packLots(seq) or nil
    local tags = packed and M.packOwners(owners) or nil
    if compared and packed == h.lots and tags == h.lotOwners and #seq <= 3 * M.LOTS then
        complete = #seq < 3 * M.LOTS
        fresh = {}
    elseif compared then
        local prev = M.unpackLots(h.lots)
        local _, all, reposted
        _, all, gone, reposted, sellers, undercuts = M.trackSales(prev, seq, dt, M.unpackOwners(h.lotOwners), owners)
        for i = 1, #gone - 2, 3 do
            all[gone[i]] = all[gone[i]] - gone[i + 1]
        end
        for price, units in pairs(all) do
            if units > 0 then
                byPrice[price] = units
            end
        end
        -- The player's own purchases since the last scan are no market demand: they come out of
        -- the lots that vanished first (bought whole), then of the lots bought in part.
        if gone[1] or next(byPrice) then
            local own = S.ownBought(key, h.lotsAt or 0, now, scope, slice)
            if own > 0 then
                gone, own = takeOwnFromGone(gone, own)
                if own > 0 then
                    takeCheapest(byPrice, own)
                end
            end
        end
        fresh = reposted
        complete = #prev < 3 * M.LOTS and #seq < 3 * M.LOTS
    end
    if h.pending then
        if now - (h.pendingAt or 0) <= M.CONFIRM_WITHIN and now > (h.pendingAt or now) then
            if not compared then
                fresh, sellers = M.lotKeys(seq), M.lotSellers(owners)
            end
            M.confirmGone(M.unpackPending(h.pending), fresh, confirmed, sellers)
        end
        h.pending, h.pendingAt = nil, nil
    end
    for price, units in pairs(confirmed) do
        byPrice[price] = (byPrice[price] or 0) + units
    end
    if gone and gone[1] then
        h.pending, h.pendingAt = M.packPending(gone), now
    end
    if compared or next(byPrice) then
        sold = M.recordSales(h, byPrice, compared and dt or 0, now, confirmed, undercuts)
    end
    if packed then
        h.lots, h.lotsAt = packed, now
    end
    h.lotOwners = tags
    return sold, complete and byPrice or nil
end

-- Sales seen between two searches of an item (M.lookSales): checks, own-auction searches, the
-- sniper's and the player's own in the Buy tab. Counted only while full scans leave a gap: within
-- 3 hours of a scan of the item the next scan can compare with that one and would count the same
-- sales again. The looks are kept for the session: S.looks[scope .. key] = { at, version,
-- rows = { price, quantity, minimumBand, ... } }.
S.LOOK_MIN, S.LOOK_MAX = 300, 3 * 3600
S.looks = {}
-- A player can stop checking prices for the rest of the session. Expire the observations
-- in small slices even then, without walking every item when a search answers.
local function pruneLooks(now)
    local looks, key = S.looks, S.pruneKey
    if key and not looks[key] then
        key = nil
    end
    key = key or next(looks)
    for _ = 1, 128 do
        if not key then
            break
        end
        local at, following = looks[key].at, next(looks, key)
        if now - at > S.LOOK_MAX then
            looks[key] = nil
        end
        key = following
    end
    S.pruneKey = key
    if not key then
        S.pruneLooksAt = next(looks) and now + S.LOOK_MIN or nil
    end
end

function S.observeSearch(key, rows, scope, version)
    if not F.db or not scope or not key or not F.AH.canTrackLots() then
        return nil
    end
    local now = F.Engine.clock()
    local id = scope .. "\031" .. key
    local prev = S.looks[id]
    if prev and prev.version == version and now - prev.at < S.LOOK_MIN then
        return nil -- too soon to tell anything: the older look stays the base
    end
    S.pruneLooksAt = S.pruneLooksAt or now + S.LOOK_MAX
    -- Only sales inference needs the totals. Leave the individual lots intact for trading.
    local offsets, seen = {}, {}
    for _, r in ipairs(rows) do
        local i = offsets[r.unit]
        if i then
            seen[i + 1] = seen[i + 1] + r.qty
            if r.band and (seen[i + 2] < 0 or r.band < seen[i + 2]) then
                seen[i + 2] = r.band
            end
        else
            i = #seen + 1
            offsets[r.unit] = i
            seen[i], seen[i + 1], seen[i + 2] = r.unit, r.qty, r.band or -1
        end
    end
    S.looks[id] = { at = now, version = version, rows = seen }
    local dt = prev and now - prev.at
    if not prev or prev.version ~= version or dt > S.LOOK_MAX then
        return nil
    end
    local h = F.Data.market(F.db, scope).history[key]
    if not h or h.lotsAt and now - h.lotsAt <= S.LOOK_MAX then
        return nil
    end
    local byPrice = M.lookSales(prev.rows, seen, dt)
    takeCheapest(byPrice, S.ownBought(key, prev.at, now, scope))
    F.Sniper.invalidateHistory(h)
    return M.recordSales(h, byPrice, dt, now, byPrice)
end

-- Did the last scan leave rows of the item unread (their item data never loaded)? Its count of
-- the item then says nothing.
local function unread(last, key)
    if not (last.unread and next(last.unread)) then
        return false
    end
    local item = U.parseKey(key)
    return item ~= nil and last.unread[item.id] == true
end

-- Did the last scan hold rows without an item ID? Any item it did not see may be in one of them.
local function nameless(last)
    return (last.unreadable or 0) > 0
end

-- Units of an item in a recent full scan (up to 20 minutes old) of this auction house; nil when
-- there is no such scan, or it could not read the item's rows.
-- `maxAge` (optional): how old the scan may be, 20 minutes by default.
function S.listedUnits(key, maxAge)
    local last = S.last
    if
        not last
        or not last.listed
        or last.scope ~= F.Engine.scope()
        or F.Engine.clock() - (last.at or 0) > (maxAge or 1200)
        or unread(last, key)
    then
        return nil
    end
    return last.listed[key] or not nameless(last) and 0 or nil
end

-- True when a recent full scan (up to 20 minutes old) of this auction house saw no lot of the item
-- from another player: nobody sells it, whether or not an exact search answers.
-- `maxAge` (optional): how old the scan may be. With it, a complete scan restored from the saved
-- data (after a reload: no list of what it saw) counts too: the item's history carries the time of
-- the last scan that saw it (h.scan.at), so an item whose history is not of that scan was not seen.
function S.notListed(key, maxAge)
    local last = S.last
    if not last or last.scope ~= F.Engine.scope() or F.Engine.clock() - (last.at or 0) > (maxAge or 1200) then
        return false
    end
    local checked = F.Trade.prices[key]
    if checked and (checked.at or 0) >= (last.at or 0) and checked.rows and checked.rows[1] then
        return false
    end
    if last.listed then
        return not last.listed[key] and not unread(last, key) and not nameless(last)
    end
    if not maxAge or last.partial or unread(last, key) or nameless(last) then
        return false
    end
    local h = F.Data.market(F.db, last.scope).history[key]
    return not (type(h) == "table" and type(h.scan) == "table" and h.scan.at == last.at)
end

local function beginFinish(j, now)
    j.state, j.cursor, j.finishAt = "finishing", 1, now
    j.compact, j.packedItems, j.packedRows = #j.order >= S.COMPACT_AT, 0, 0
    j.loose, j.wide = {}, {}
    j.denseRows = (j.retainedRows or 0) * ESTIMATED_ROW_BYTES >= S.ROW_SOFT_BYTES
    F.Log.devTrace("scan.evaluate", "%d items, %d auctions, %.0f KB Lua", #j.order, j.read, F.Log.kb())
    j.row, j.keys, j.ownerTags, j.held, j.links = nil, nil, nil, nil, nil
    j.waitBy, j.waitHead, j.waitTail, j.deferred = nil, nil, nil, nil
    -- Items the server does not have count as unread: their lots are not booked as sold.
    if j.missing then
        j.unread = j.unread or {}
        for id in pairs(j.missing) do
            j.unread[id] = true
        end
    end
    j.deals, j.waitVendor, j.hot, j.listed, j.waitGear = {}, {}, {}, {}, {}
    -- One full scan can contain many gear endings with the same item ID.  Vendor
    -- pricing asks the item API and can inspect the merchant tooltip, so doing it
    -- once per ending needlessly stretches the finishing phase.  The cache is
    -- scoped to this job and is rebuilt for every scan, keeping settings and item
    -- data changes from leaking into later scans.
    j.vendorPrices, j.vendorKnown = {}, {}
    j.reviews = F.Deals.reviewIndex()
    j.profileGroups = {}
    j.stats = {
        items = 0,
        vendorKnown = 0,
        vendorLookups = 0,
        vendorCacheHits = 0,
        belowVendor = 0,
        collecting = 0,
        salesReady = 0,
        reasons = {},
        vendorDeals = 0,
        vendorReasons = {},
        resaleDeals = 0,
        resaleReasons = {},
        resetDeals = 0,
        depositDrops = 0,
        resetWeak = 0,
        resetNoSales = 0,
        resetNoChance = 0,
        resetLowChance = 0,
    }
    -- The history is written from here on: the request is over, so nothing reads the list again
    -- (S.resume after a reload) and books its sales a second time.
    settle("read", j.total)
    if j.other then
        S.log("read", j.total, j.other)
        F.db.scanLog[1].at = j.at
    end
end

-- Units of the player's own auctions per item key when the scan was read (S.last.ownUnits): the
-- lots the scan named as the player's, or, when it names no sellers, the player's auction list of
-- that moment (lots posted later are not in the scan's counts).
local function ownUnitsAt(j)
    if j.named then
        return j.ownUnits
    end
    local units = {}
    for _, a in ipairs(F.Trade.owned or {}) do
        if a.key and not a.sold then
            units[a.key] = (units[a.key] or 0) + (a.qty or 1)
        end
    end
    return units
end

local function releaseRebuild(job)
    if job and job.hold then
        F.Data.release(job.hold, "rebuild")
        job.hold = nil
    end
end

function S.releaseReads()
    stopReprice()
    releaseGroups(S.job)
    releaseRebuild(S.rebuild)
end

-- Reuse recent rows after a wallet or preset change. Keep live checks and
-- purchases made since the scan intact.
function S.scheduleReprice(last, settingsChanged, forceOld)
    if last.offersExpired then
        return
    end
    local listed = {}
    for _, d in ipairs(F.Deals.list) do
        listed[d.key] = d
    end
    local previous = S.repricing
    forceOld = forceOld or previous and previous.last == last and previous.forceOld
    stopReprice()
    S.repricing = {
        last = last,
        hold = last.profileGroups and F.Data.acquire(last.profileGroups, "reprice"),
        liveHold = last.groups and not (forceOld and last.profileGroups) and F.Data.acquire(last.groups, "reprice"),
        listed = listed,
        settingsChanged = settingsChanged or previous and previous.last == last and previous.settingsChanged,
        forceOld = forceOld,
    }
end

-- Whether a changed limit can find deals the last scan left out: its rows are in memory until the
-- next scan or /reload. True without a scan of this house too, when there is nothing to miss.
function S.canReprice()
    local last = S.last
    return S.job ~= nil
        or not last
        or last.scope ~= F.Engine.scope()
        or not last.offersExpired and (last.groups or last.profileGroups) ~= nil
end

function S.onSettings(keepVendor, forceOld)
    local last = S.last
    if F.Trade.op and F.Trade.op.route and not (keepVendor and F.Trade.op.route == "vendor") then
        F.Trade.cancel()
    end
    local loaded = not S.job
        and last
        and last.scope == F.Engine.scope()
        and not last.offersExpired
        and (last.groups or forceOld and last.profileGroups)
    local fresh = loaded and clock() - last.at <= 300
    for _, d in ipairs(F.Deals.list) do
        for route in F.Deals.eachRoute(d) do
            if not (keepVendor and route.mode == "vendor") then
                route.verified = nil
                route.limitsChanged = true
            end
        end
    end
    if last and last.reviews then
        for _, rows in pairs(last.reviews) do
            for _, d in pairs(rows) do
                if not (keepVendor and d.mode == "vendor") then
                    d.limitsChanged = true
                end
            end
        end
    end
    F.Engine.changed()
    if not fresh then
        -- A deal the sniper or a search found after the scan has no rows in it to price again.
        F.Deals.applyLimits()
    end
    if fresh or forceOld and loaded then
        -- Preset changes must immediately update the visible Deals table from
        -- the loaded scan.  No new auction-house scan is needed.
        S.scheduleReprice(last, true, forceOld)
    elseif S.job and S.job.state == "finishing" then
        S.job.limitsChanged = true
    end
end

function S.onMoney()
    local last = S.last
    if not last or not last.groups then
        return
    end
    local wallet, previous = F.Engine.wallet(), last.wallet
    last.wallet = wallet
    if S.job or not previous or wallet <= previous or clock() - last.at > 300 then
        return
    end
    S.scheduleReprice(last)
end

-- A newer exact answer still supersedes the scan after the live posting cache expires.
local function checkedGroup(last, key)
    local checked = last.checkedGroups and last.checkedGroups[key]
    if checked then
        return checked
    end
    local profile = last.profileGroups and last.profileGroups[key]
    if profile and profile.checked then
        return S.unpackGroup(profile)
    end
end

-- Compare the actual cursors. A paused job can have a long gap between
-- frames without stalling if its last slice moved forward.
local function stalled(job, phase, stamp, index, detail, seconds)
    if job.progressIndex ~= index or job.progressDetail ~= detail then
        job.progressIndex, job.progressDetail = index, detail
        F.Engine.watchdogTouch(job, phase, stamp)
        return false
    end
    return F.Engine.watchdog(job, phase, stamp, seconds or 120)
end

local function reprice()
    local work = S.repricing
    if not work then
        return
    end
    local last = work.last
    local groups = work.forceOld and last.profileGroups or last.groups
    if
        last ~= S.last
        or not groups
        or last.scope ~= F.Engine.scope()
        or not work.forceOld and clock() - last.at > 300
    then
        stopReprice()
        return
    end
    if stalled(work, "reprice", clock(), work.cursor) then
        -- The last published offers remain available throughout a fresh pass.
        S.scheduleReprice(last, work.settingsChanged, work.forceOld)
        return
    end
    local history = F.Data.market(F.db, last.scope).history
    local done = budget(2, 100)
    -- With unreadable rows no item is known to have all its lots.
    local slice = { why = {}, fromScan = (last.unreadable or 0) == 0 }
    while true do
        local key, group = next(groups, work.cursor)
        if not key then
            stopReprice()
            if last.reviews then
                F.Engine.changed()
            end
            return
        end
        work.cursor = key
        local listed = work.listed and work.listed[key]
        local checked = checkedGroup(last, key)
        if
            not (last.purchased and last.purchased[key]) and (checked or not (last.unread and last.unread[group.id]))
        then
            group = checked or S.unpackGroup(group)
            local prices = listed
            local vendor = F.Deals.route(listed, "vendor")
            if vendor and vendor.verified and vendor.rows then
                prices = vendor
            end
            if work.settingsChanged and prices and prices.rows and (not checked or prices.verified) then
                group = {
                    key = key,
                    id = group.id,
                    kind = group.kind,
                    scope = last.scope,
                    market = group.market,
                    link = prices.link,
                    rows = prices.rows,
                }
            end
            slice.reviews = last.reviews
            local deal = group.rows[1]
                and F.Data.reading(F.Deals.evaluate, group, F.AH.vendorPrice(group.id), history[key], last.at, slice)
            if deal or listed then
                local live = F.Deals.get(key, "all")
                if
                    not live
                    or not (live.verified or live.quick or live.provisional) and live.found == last.at
                    or work.settingsChanged and live == listed and not (live.quick or live.provisional)
                then
                    if deal then
                        local old = F.Deals.route(live, "vendor")
                        local vendorRoute = F.Deals.route(deal, "vendor")
                        if
                            old
                            and old.verified
                            and vendorRoute
                            and group.rows == old.rows
                            and vendorRoute.cost == old.cost
                            and vendorRoute.qty == old.qty
                        then
                            vendorRoute.verified, vendorRoute.rows = old.verified, old.rows
                        end
                        F.Deals.add(deal, last.scope)
                    elseif live then
                        F.Deals.remove(key)
                    end
                end
            end
        end
        if done() then
            return
        end
    end
end

-- Called every frame while a scan runs.
-- One frame of the recovery: the items whose data arrived have their waiting rows read, in scan
-- order, under the frame's budget. Returns true once no row waits. Each item that gets all its
-- rows read moves the end of the wait on (S.RECOVER after it, at most S.RECOVER_MAX in all).
local function recover(j, now)
    if not j.recoverRows and j.deferred and #j.deferred > 0 then
        -- Rows whose item was not known when read (and a job that kept only the list of rows): read
        -- once more and grouped by item, in the same bounded slices as the normal recovery. The
        -- list can hold hundreds of thousands of row indexes, so doing this in one frame would undo
        -- the recovery budget before it even starts. A row still without an item is skipped.
        j.recoverRows, j.recoverRowAt, j.recoverCount = j.deferred, 1, #j.deferred
        j.deferred = {}
        if not j.waitBy then
            j.waitLeft = 0
        end
    end
    if j.recoverRows then
        local rows, done = j.recoverRows, budget(4, 200)
        j.recoverCount = j.recoverCount or #rows
        while j.recoverRowAt <= j.recoverCount do
            local i = rows[j.recoverRowAt]
            rows[j.recoverRowAt] = nil
            j.recoverRowAt = j.recoverRowAt + 1
            local r = readRow(i, j.row)
            if r and r.id then
                defer(j, i, r.id)
            else
                j.skipped = j.skipped + 1
            end
            if done() then
                return false
            end
        end
        j.recoverRows, j.recoverRowAt, j.recoverCount = nil, nil, nil
    end
    -- No more rows can join a bucket. Rotate only unfinished buckets, up to one
    -- pass per frame. A long run of completed items cannot delay the next ready one.
    local done = budget(4, 200)
    local tail = j.waitTail
    while j.waitHead do
        local list = j.waitHead
        local id = list.id
        j.waitHead, list.next = list.next, nil
        if not j.waitHead then
            j.waitTail = nil
        end
        if missingItem(id) then
            -- The server does not have the item: its waiting rows are given up at once.
            local rows = list.n - list.pos + 1
            giveUp(j, id, rows)
            j.waitLeft = j.waitLeft - rows
            list.pos = list.n + 1
            j.waitBy[id] = nil
            F.Engine.changed()
        elseif dataLoaded(id) then
            local held = {}
            local before = list.pos
            while list.pos <= list.n do
                local index = list[list.pos]
                local row, mine, name
                if j.rawWait then
                    local ok, fields, recovered = pcall(F.AH.replicateRaw, index, j.row, j.links)
                    if ok and fields then
                        row = recovered
                        if row and row.id == id and row.complete then
                            mine, name = fields.own, F.Raw.recover(j, index, fields)
                        end
                    end
                else
                    row = readRow(index, j.row, j.links)
                end
                if not row or row.id ~= id then
                    giveUp(j, id, 1)
                elseif not ingest(j, row, held, mine, name) then
                    break -- this row still waits; the item's later rows wait behind it
                end
                list[list.pos] = nil
                list.pos = list.pos + 1
                j.waitLeft = j.waitLeft - 1
                j.recoverNews = now
                if list.pos <= list.n and done() then
                    enqueueWait(j, list)
                    j.recoverUntil = math.min(j.recoverCap or math.huge, now + S.RECOVER)
                    F.Engine.changed()
                    return false
                end
            end
            if list.pos > list.n then
                j.waitBy[id] = nil
                j.recoverUntil = math.min(j.recoverCap or math.huge, now + S.RECOVER)
            end
            if list.pos ~= before then
                F.Engine.changed()
            end
        end
        if list.pos <= list.n then
            enqueueWait(j, list)
        end
        if list == tail or done() then
            break
        end
    end
    return (j.waitLeft or 0) <= 0
end

-- Rebuild of the derived sales statistics
-- When a house's statistics were built by older formulas (F.Data.STATS_VERSION), the raw full scans
-- still kept for it (ForeverFlipRaw, F.Raw.scansFor) are replayed, oldest first, through the same
-- lot comparison as a live scan (S.trackLots, M.recordFlow) into separate tables per item; once the
-- replay of the house is complete they replace the old ones (F.Data.commitStats), which are kept
-- for a week (F.Data.rollbackStats). The observations are only read: prices, listed units, days,
-- the raw scans and every journal stay as they are. A slice per frame; full scans wait for it.
-- What a replay cannot see: sellers (raw lines carry none, so a lot its seller posted again at a new
-- price counts as sold, M.trackSales) and scans the helper already uploaded.
S.REBUILD_MS = 4

function S.rebuilding()
    return S.rebuild ~= nil
end

-- Houses whose statistics are older than the formulas; called once, on the first frame with data.
function S.planRebuild(now)
    S.rebuildChecked = true
    if not F.db or type(F.db.markets) ~= "table" then
        return
    end
    F.Data.dropStatsBackups(F.db, now)
    local scopes = {}
    for scope, m in pairs(F.db.markets) do
        if type(m) == "table" and not F.Data.statsCurrent(m) then
            if F.Raw.scansFor(scope)[1] then
                scopes[#scopes + 1] = scope
            else
                -- Nothing to replay: the tables stay as they are (not marked legacy: the house has
                -- no rebuilt item to tell them from).
                m.statsVersion = F.Data.STATS_VERSION
            end
        end
    end
    table.sort(scopes)
    if scopes[1] then
        releaseRebuild(S.rebuild)
        S.rebuild = { scopes = scopes, at = 0 }
    end
end

local function nextHouse(job)
    job.at = job.at + 1
    local scope = job.scopes[job.at]
    if not scope then
        S.rebuild = nil
        return
    end
    local market = F.Data.market(F.db, scope)
    job.scope, job.market = scope, market
    job.watchdog, job.progressIndex, job.progressDetail = nil, nil, nil
    job.scans, job.scanAt = F.Raw.scansFor(scope), 0
    job.shadows, job.scan, job.lines = {}, nil, 0
    job.scannedAt = market.scannedAt
    job.hold = F.Data.acquire(market.history, "rebuild")
end

-- The rows of one raw scan, grouped per item like a live scan reads them (S.ingest): the player's
-- own lots, bid-only lots and items the history does not know are left out.
local function readRaw(job, line)
    local s = job.scan
    s.lines = s.lines + 1
    local r = F.Raw.parse(line)
    if not r then
        s.unreadable = s.unreadable + 1
        return
    end
    if not r.kind or (r.kind == "gear" and not r.name) then
        s.unread[r.id] = true
        return
    end
    if r.own or r.buyout <= 0 or r.count <= 0 then
        return
    end
    local key = F.Raw.keyOf(r)
    if type(job.market.history[key]) ~= "table" then
        return
    end
    local g = s.groups[key]
    if not g then
        g = { id = r.id, seq = {}, owners = {}, buckets = {}, units = 0 }
        s.groups[key] = g
        s.order[#s.order + 1] = key
    end
    local unit = r.buyout / r.count
    M.bucketAdd(g.buckets, unit, r.count)
    if r.band and #g.seq < 3 * M.LOTS then
        local seq = g.seq
        seq[#seq + 1] = math.floor(unit + 0.5)
        seq[#seq + 1] = r.count
        seq[#seq + 1] = r.band
        g.owners[#g.owners + 1] = 0
    end
    g.units = g.units + r.count
end

local function shadowOf(job, key)
    local w = job.shadows[key]
    if not w then
        w = { daySold = {} }
        job.shadows[key] = w
    end
    return w
end

local function noteSold(w, at, sold)
    if sold and sold > 0 then
        local day = math.floor(at / 86400)
        w.daySold[day] = (w.daySold[day] or 0) + sold
    end
end

-- The new history may be a copy made halfway through a write. Undo it before a logout can save it.
local function undoWrite(job)
    if job.commit then
        F.Data.restoreStats(job.market.history, job.commit.backup)
        job.commit = nil
    end
end

local function restartHouse(job)
    undoWrite(job)
    releaseRebuild(job)
    job.at, job.scope = job.at - 1, nil
end

local function commitRebuild(job, done)
    local c = job.commit
    if job.market.history ~= c.history then
        restartHouse(job)
    elseif F.Data.commitStats(c, done) then
        job.commit, job.scope = nil, nil
        releaseRebuild(job)
    end
end

-- Some items of a house have their rebuilt statistics and the others not yet. A scan would add its
-- sales to both and a logout would save them so: the rest follows at once.
function S.settleRebuild()
    if S.rebuild and S.rebuild.commit then
        S.rebuildStep(function()
            return false
        end)
    end
end

-- One slice of the rebuild. `done` (optional): the frame's budget, as S.step's.
function S.rebuildStep(done)
    local job = S.rebuild
    if not job or not F.db then
        return
    end
    -- Putting an item in place can unpack a string of the save first: the time is looked at after each.
    done = done or budget(S.REBUILD_MS, 2000, job.commit and 1)
    local ok, err = pcall(function()
        if not job.scope then
            nextHouse(job)
            return
        end
        if job.commit then
            commitRebuild(job, done)
            return
        end
        local s = job.scan
        if s and stalled(job, "rebuild." .. s.state, clock(), job.scanAt, s.reader and s.reader.pos or s.cursor) then
            -- A partial replay must never replace a complete set of statistics.
            error("no progress in " .. s.state, 0)
        end
        if not s then
            job.scanAt = job.scanAt + 1
            local raw = job.scans[job.scanAt]
            if not raw then
                -- Replayed: replace the old tables, unless a live scan of the house finished
                -- meanwhile (its sales went into the old ones): then the house starts over.
                if job.market.scannedAt ~= job.scannedAt or job.market.history ~= job.hold.record then
                    restartHouse(job)
                else
                    job.commit = F.Data.startCommit(job.market, job.shadows, clock(), {
                        at = clock(),
                        scans = #job.scans,
                        from = job.scans[1] and job.scans[1].at or nil,
                        to = job.scans[#job.scans] and job.scans[#job.scans].at or nil,
                    })
                end
                return
            end
            job.scan = {
                at = raw.at,
                reader = F.Raw.reader(raw),
                groups = {},
                order = {},
                unread = {},
                unreadable = 0,
                lines = 0,
                state = "read",
                cursor = 1,
            }
            return
        end
        if s.state == "read" then
            if F.Raw.readLines(s.reader, done, function(line)
                readRaw(job, line)
            end) then
                s.state, s.reader = "apply", nil
            end
            return
        end
        local slice = {}
        if s.state == "apply" then
            while s.cursor <= #s.order do
                local key = s.order[s.cursor]
                s.cursor = s.cursor + 1
                local g = s.groups[key]
                if not s.unread[g.id] then
                    local w = shadowOf(job, key)
                    local sold, confirmed = S.trackLots(w, g.seq, s.at, g.owners, key, job.scope, slice)
                    M.recordFlow(w, g.buckets, M.bucketValue(g.buckets), s.at, confirmed)
                    noteSold(w, s.at, sold)
                end
                if done() then
                    return
                end
            end
            -- Items that left the house, as S.finish's sweep: not after a scan with unreadable
            -- rows, nor one far smaller than the scan before it (a part of the answer).
            s.sweep = s.unreadable <= s.lines * 0.005 and not (job.lines > 0 and s.lines < job.lines * 0.6)
            s.state, s.keys, s.cursor = "sweep", {}, 1
            for key in pairs(job.shadows) do
                s.keys[#s.keys + 1] = key
            end
            return
        end
        while s.sweep and s.cursor <= #s.keys do
            local key = s.keys[s.cursor]
            s.cursor = s.cursor + 1
            local w = job.shadows[key]
            local item = U.parseKey(key)
            if
                not s.groups[key]
                and (w.lots or w.pending)
                and (w.lotsAt or w.pendingAt or s.at) < s.at
                and not (item and s.unread[item.id])
            then
                noteSold(w, s.at, S.trackLots(w, {}, s.at, {}, key, job.scope, slice))
                w.lots, w.lotsAt = nil, nil
                if w.pending then
                    w.lotsAt = w.pendingAt
                end
            end
            if done() then
                return
            end
        end
        job.lines, job.scan = s.lines, nil
    end)
    if not ok then
        local restored, why = pcall(undoWrite, job)
        if not restored then
            -- Even a failed restore must let logout finish. Keep the originals for /ff stats rollback.
            job.market.statsBackup = job.commit.backup
            job.commit = nil
            err = tostring(err) .. " (restore failed: " .. tostring(why) .. ")"
        end
        releaseRebuild(job)
        if job.market then
            job.market.statsError = tostring(err)
        end
        F.Engine.report("Scan.rebuild: " .. tostring(err))
        job.scope, job.scan = nil, nil
    end
end

local beforeScan

local function depositRejection(last, d, reset)
    local stats = last.stats
    if not stats or not d or d.found ~= last.at or d.limitsChanged or d.quick or d.rows then
        return
    end
    local reasons
    if reset then
        countReset(stats, d, -1)
        stats.medianReasons = stats.medianReasons or {}
        reasons = stats.medianReasons
    else
        stats.resaleDeals = math.max(0, (stats.resaleDeals or 0) - 1)
        reasons = stats.resaleReasons
    end
    if reasons then
        reasons.deposit = (reasons.deposit or 0) + 1
    end
    stats.depositDrops = (stats.depositDrops or 0) + 1
end

local function rememberDeposit(last, d)
    if d and d.id and (not d.vendor or d.pendingDeposit) and d.risk then
        last.pendingDeposits = last.pendingDeposits or {}
        local keys = last.pendingDeposits[d.id]
        if not keys then
            keys = {}
            last.pendingDeposits[d.id] = keys
        end
        keys[d.key] = true
    end
end

function S.watchDeposit(d)
    local scope = F.Engine.scope()
    if S.last and S.last.scope == scope then
        rememberDeposit(S.last, d)
    else
        if not beforeScan or beforeScan.scope ~= scope then
            beforeScan = { scope = scope }
        end
        rememberDeposit(beforeScan, d)
    end
end

local function trackDeposits(last)
    beforeScan = nil
    for _, d in ipairs(F.Deals.list) do
        rememberDeposit(last, F.Deals.route(d, "flip"))
        rememberDeposit(last, F.Deals.route(d, "median"))
    end
    for _, d in pairs(last.reviews and last.reviews.flip or {}) do
        rememberDeposit(last, d)
    end
    if last.pendingDeposits then
        local prices = last.checkDeposits or {}
        for id in pairs(last.pendingDeposits) do
            prices[id] = true
        end
        last.checkDeposits = prices
    end
end

local function checkDeposits(last)
    local prices, done, slice = last.checkDeposits, budget(1, 25), {}
    for id in pairs(prices) do
        prices[id] = nil
        S.itemLoaded(id, slice)
        if done() then
            return
        end
    end
    last.checkDeposits = nil
end

local function savedReview(last, key, h, slice)
    local scan = type(h) == "table" and h.scan
    if
        type(scan) ~= "table"
        or scan.at ~= last.at
        or h.lotsAt ~= last.at
        or type(h.lots) ~= "string"
        or not U.finite(scan.low)
        or scan.low <= 0
        or last.restoreReviews.checked[key]
        or last.purchased and last.purchased[key]
        or last.ownUnits[key]
        or F.Shopping.blocked(key)
    then
        return
    end
    local item = U.parseKey(key)
    if not item or last.restoreReviews.gearOnly and item.kind ~= "gear" then
        return
    end
    local raw = F.db.vendor[item.id]
    if not U.finite(raw) or last.unread and last.unread[item.id] or U.otherLanguage(key) then
        return
    end
    local de = item.kind == "gear" and F.Disenchant.active() and (F.Disenchant.value(item.id) or 0) > scan.low
    if
        not de
        and (
            last.restoreReviews.gearOnly
            or raw <= scan.low and (not U.finite(scan.market) or scan.market <= scan.low or M.watched(h))
        )
    then
        return
    end
    local seq, rows, units = M.unpackLots(h.lots), {}, 0
    for i = 1, #seq, 3 do
        local unit, qty = seq[i], seq[i + 1]
        if not U.finite(unit) or unit <= 0 or not U.finite(qty) or qty <= 0 then
            return
        end
        units = units + qty
        rows[#rows + 1] = { unit = unit, qty = qty }
    end
    if units ~= h.units or not rows[1] then
        return
    end
    table.sort(rows, cheaper)
    if rows[1].unit ~= scan.low or S.ownBought(key, last.at, slice.now, last.scope, slice) > 0 then
        return
    end
    local g = { key = key, id = item.id, kind = item.kind, market = scan.market, rows = rows, scope = last.scope }
    if last.restoreReviews.gearOnly then
        F.Deals.lateDisenchant(g, last, true)
        return
    end
    F.Deals.evaluate(g, F.AH.vendorPrice(item.id), h, last.at, slice)
    for _, rowsByKey in pairs(slice.reviews) do
        if rowsByKey[key] then
            rowsByKey[key].recovered = true
        end
    end
end

local function restoreReviews(last)
    local work = last.restoreReviews
    if
        last.scope ~= F.Engine.scope()
        or clock() - last.at > S.LOOK_MAX
        or (F.Sellers.revision or 0) ~= work.sellers
    then
        last.restoreReviews = nil
        return
    end
    local history = F.Data.market(F.db, last.scope).history
    if work.cursor and not history[work.cursor] then
        last.restoreReviews = nil
        return
    end
    local done = budget(1, 200, 4)
    local slice = { reviewsOnly = true, reviews = last.reviews, why = {}, now = clock() }
    while true do
        local key, h = next(history, work.cursor)
        if not key then
            last.restoreReviews = nil
            F.Engine.changed()
            return
        end
        work.cursor = key
        savedReview(last, key, h, slice)
        if done() then
            return
        end
    end
end

-- Rows kept past five minutes
-- After five minutes a scan keeps the cheapest rows only of the items that may still be a deal
-- (last.profileGroups), so a change of preset can price them again without a new scan. That is
-- most items of a house (the cheapest lot is mostly below the item's value): 40 rows of 3,000
-- commodities held 31 MB as small tables. Each item's rows are then packed into one string
-- (Util.packRows) a few milliseconds a frame, and read back one item at a time (S.unpackGroup).
-- A row with anything but its price, units and sellers is kept as it was.
-- A kept group as the scan left it: its rows read back when packed.
function S.unpackGroup(g)
    if not g.packedRows and not g.lots then
        return g
    end
    local out = {}
    for k, v in pairs(g) do
        if k ~= "packedRows" and k ~= "lots" then
            out[k] = v
        end
    end
    out.rows = groupRows(g)
    return out
end

-- The cheapest lots kept of an item by the scan of time `at`, nil once they are gone from memory.
function S.cheapestLots(key, at)
    local last = S.last
    if not last or last.scope ~= F.Engine.scope() or last.at ~= at then
        return nil
    end
    local g = last.groups and last.groups[key] or last.profileGroups and last.profileGroups[key]
    return g and S.unpackGroup(g).rows
end

function S.packProfile(g)
    -- Other consumers may still hold the live group and need its lazy rows.
    local packed = g.packedRows or g.lots and U.packScanLots(g.lots) or U.packRows(rawget(g, "rows"))
    if not packed then
        return g
    end
    return {
        key = g.key,
        kind = g.kind,
        id = g.id,
        scope = g.scope,
        market = g.market,
        link = g.link,
        checked = g.checked,
        packedRows = packed,
    }
end

-- A slice of the packing, once the rows for posting prices are gone (last.groups).
local function packProfiles(last)
    local groups = last.profileGroups
    local done = budget(2, 200)
    while true do
        local key, g = next(groups, last.packCursor)
        if not key then
            last.packCursor, last.packed = nil, true
            return
        end
        local profile = S.packProfile(g)
        groups[key] = profile
        local waiting = last.waitVendor and last.waitVendor[g.id]
        if waiting then
            -- An exact check may have replaced this group or removed another suffix.
            if waiting[g.waitSlot] == g then
                waiting[g.waitSlot] = profile
            else
                for i, old in ipairs(waiting) do
                    if old.key == key then
                        waiting[i] = profile
                        break
                    end
                end
            end
        end
        last.packCursor = key
        if done() then
            return
        end
    end
end

local function expired(last)
    return last and clock() - (last.at or 0) > 300
end

-- Reads the list up to row `total` within the frame's budget. True once it got there. `arriving`:
-- the rest of the list is still on its way. A row that cannot be read yet is then tried again in a
-- later frame, and one row in S.ANCHOR is marked (rowsMoved).
local function readRows(j, total, arriving)
    local done = budget(S.READ_MS, 800, nil, S.READ_SOFT_MS)
    while j.index < total do
        local i = j.index
        local r, mine, name
        -- The raw line and the row from one read of the auction (F.AH.replicateRaw).
        local ok, fields, row = pcall(F.AH.replicateRaw, i, j.row, j.links)
        if ok and fields then
            F.Raw.capture(j, fields, true)
            r, mine, name = row, fields.own, fields.name
        elseif arriving then
            return false
        else
            F.Raw.capture(j, nil)
        end
        if arriving and i % S.ANCHOR == 0 then
            local n = i / S.ANCHOR + 1
            local mark, owner = F.AH.replicateAnchor(i)
            j.anchors[n], j.anchorOwners[n] = mark, owner or false
        end
        j.index = i + 1
        if not ingest(j, r, j.held, mine, name) then
            defer(j, i, r and r.id)
        end
        if done() then
            return j.index >= total
        end
    end
    return true
end

-- The server takes about 25 seconds to send a full house, 1024 auctions at a time, and reading
-- them took as long again once the last had come. The rows that have been here for a second are read
-- meanwhile. Searches stay held back until the list is whole (S.blocking).
local function readArriving(j)
    local ready = j.arrived or 0
    if S.moves or j.index and ready < j.index and F.AH.replicateCount() < j.index then
        if j.index then
            dropRows(j) -- cleared by the server, or another list
        end
        return
    end
    if ready <= 0 then
        return
    end
    if not j.index then
        openRows(j)
    end
    j.firstReadAt, j.prefetch = j.firstReadAt or j.readAt or clock(), nil
    readRows(j, ready, true)
end

-- The wait is over without a list to read.
local function endWait(j)
    F.AH.releaseQuery(j)
    releaseGroups(j)
    S.job = nil
end

-- A price check or a visit to Selling can open the rows again. After closing, pack those too,
-- including single lots. Keep the five-minute posting prices and the profile index independent.
local groupLists = { "groups", "checkedGroups", "profileGroups" }
function S.compactClosed()
    local last = S.last
    if
        last
        and not last.closedPack
        and (last.groups or last.checkedGroups or last.profileGroups and not last.packed)
    then
        last.closedPack = { list = 1 }
    end
end

local function packClosed(last)
    if F.AH.isOpen() then
        last.closedPack = nil
        return
    end
    if InCombatLockdown and InCombatLockdown() or F.Trade.busy() or F.Trade.postingNow() then
        return
    end
    local p, done = last.closedPack, budget(2, 50, 1)
    while groupLists[p.list] do
        local groups = last[groupLists[p.list]]
        if groups and F.Data.held(groups) then
            return
        end
        local key = groups and next(groups, p.key and groups[p.key] and p.key or nil)
        if key then
            local g = groups[key]
            if F.Data.held(g) then
                return
            end
            compactGroup(g, true)
            p.key = key
            if done() then
                return
            end
        else
            p.list, p.key = p.list + 1, nil
        end
    end
    last.closedPack = nil
    F.Engine.gc.asked = "rest"
end

-- A closed house may still have a list to finish or pack, or a saved review to restore.
function S.stepDue()
    if S.job or S.loose or S.wanted or S.repricing or S.rebuild or not S.rebuildChecked then
        return true
    end
    -- Another addon's list is looked at once a second (polled), so the frames between cost nothing.
    if S.awaited and F.AH.isOpen() and clock() - (S.awaited.polled or 0) >= 1 then
        return true
    end
    if S.pruneLooksAt and clock() > S.pruneLooksAt then
        return true
    end
    local last = S.last
    if not last then
        return false
    end
    if last.closedPack or last.restoreReviews or last.checkDeposits and last.scope == F.Engine.scope() then
        return true
    end
    if last.groups or last.checkedGroups or last.profileGroups and not last.packed then
        return expired(last)
    end
    return false
end

-- Sales tables of the last scan's items still to be packed.
function S.packing()
    return S.loose ~= nil
end

-- Packs what a scan left in the item records (finish), a slice a frame once its deals are shown. An
-- item another job holds, or one opened again later, is left to the idle pass (Data.repackStep).
local function packLoose()
    local p = S.loose
    local done = budget(S.PACK_MS, 50, 1)
    while p.keys[p.at] do
        local key = p.keys[p.at]
        p.at = p.at + 1
        if F.Data.settle(p.history, key, F.Deals.get(key) ~= nil) then
            p.items = p.items + 1
        end
        if done() then
            return
        end
    end
    -- The cheapest lots of each item, kept for price checks. Packing them while the deals were worked
    -- out was a twelfth of that time.
    while p.groups[p.group] do
        p.rows = p.rows + (compactGroup(p.groups[p.group]) or 0)
        p.group = p.group + 1
        if done() then
            return
        end
    end
    S.loose = nil
    F.Engine.gc.asked = "rest"
    F.Engine.changed() -- the scan can be sent to the community now (UI.common.canSendScan)
    F.Log.devTrace("scan.packed", "%d histories, %d rows, %.0f KB Lua", p.items, p.rows, F.Log.kb())
end

local function stepScan()
    if S.pruneLooksAt and clock() > S.pruneLooksAt then
        pruneLooks(clock())
    end
    if S.wanted then
        sendWanted()
    end
    if not S.rebuildChecked and F.db then
        S.planRebuild(clock())
    end
    if S.rebuild and not S.job then
        S.rebuildStep()
    elseif S.job then
        S.settleRebuild()
    end
    local last = S.last
    if expired(last) then
        -- Both posting-price reuse and money-gain repricing expire after five minutes.
        -- Gear with outstanding item data retains only its keys. Its rows
        -- live in the same compact profile used for later preset changes.
        if S.repricing and not S.repricing.forceOld then
            stopReprice()
        end
        if (last.groups or last.checkedGroups) and not F.Data.held(last.groups) then
            last.groups, last.checkedGroups = nil, nil
            F.Engine.gc.asked = "rest"
        end
        if last.profileGroups and not last.packed and not F.Data.held(last.profileGroups) then
            packProfiles(last)
        end
    end
    if not S.job then
        watchOther(clock())
    end
    local j = S.job
    if not j then
        if last and last.checkDeposits and last.scope == F.Engine.scope() then
            checkDeposits(last)
        elseif last and last.restoreReviews then
            restoreReviews(last)
        end
        reprice()
        if S.loose and not S.repricing then
            packLoose()
        elseif last and last.closedPack and not S.repricing then
            packClosed(last)
        end
        return
    end
    stopReprice()
    if j.state ~= "finishing" and (j.scope ~= F.Engine.scope() or not F.AH.isOpen() or not F.AH.ownsQuery(j)) then
        S.stop()
        return
    end
    local now = clock()
    local index, detail, timeout
    if j.state == "waiting" then
        index, detail, timeout = j.last, j.seen, S.ANSWER_WAIT + 30
    elseif j.state == "reading" then
        index = j.index
    elseif j.state == "recovering" then
        index, detail, timeout = j.waitLeft, j.recoverRowAt, S.RECOVER_MAX + 30
    elseif j.state == "unread" then
        index, timeout = j.waitHead and j.waitHead.id, 60
    elseif j.rawWait then
        index, detail = j.rawWait.part, j.rawWait.cursor
    else
        index, detail = j.cursor, j.bidRank and j.bidRank.index or j.tidyAt or j.tidyBuildKey
    end
    if stalled(j, j.state, now, index, detail, timeout) then
        -- Only the unfinished key snapshot is safe to rebuild. Never replay
        -- sales already applied or treat unread auctions as missing.
        if j.tidyBuild then
            j.tidyBuildKey, j.tidyCount = nil, 0
        end
        F.Log.trace("scan.watchdog", "%s remains active", tostring(j.state))
    end
    if j.state == "waiting" then
        prefetch(j)
        readArriving(j)
        local growing = j.quietSince and now - j.quietSince < S.SHORT and (j.seen or 0) > 0
        local waited = now - (j.waitFrom or j.at)
        if polled(j, now) then
            beginReading(j, j.last)
        elseif j.emptyAt and (j.seen or 0) == 0 and F.AH.replicateCount() <= 0 and now - j.emptyAt > S.EMPTY_WAIT then
            -- The list stayed empty: the server really refused the call.
            endWait(j)
            settle("empty list", 0)
            F.Engine.notify("scan_empty")
        elseif waited > S.ANSWER_WAIT and growing and waited <= S.GROW_WAIT then
            return -- the list still grows: the rest is on its way
        elseif waited > S.ANSWER_WAIT and (j.seen or 0) > 0 and S.isShort(j.scope, j.last or j.seen) then
            -- Only a part came: not used. The deals and sales of the last complete scan stay.
            endWait(j)
            F.db.lastScan = math.max(F.db.lastScan or 0, j.at)
            settle("partial, not used", j.last or j.seen)
            F.Engine.notify("scan_partial")
        elseif waited > S.ANSWER_WAIT then
            -- No answer: the next try waits the whole window counted from this call (or from a later
            -- call of another addon, S.onOtherScan). Trying sooner starts the server's 15 minutes
            -- again and keeps the answer away. Whether the server sent nothing or a list that kept
            -- changing tells the two cases apart.
            endWait(j)
            S.late, S.lateScope = F.db.lastScan == j.at and j.at or nil, j.scope
            F.db.lastScan = math.max(F.db.lastScan or 0, j.at)
            local seen = j.seen or 0
            settle(seen > 0 and "list kept changing" or "no answer", seen)
            F.Engine.notify(seen > 0 and "scan_unsettled" or "scan_timeout")
        end
        return
    end
    if j.state == "reading" then
        if not readRows(j, j.total) then
            return
        end
        local count = F.AH.replicateCount()
        if U.finite(count) and count > j.total then
            j.total = count -- more came after all: the rest is read too
            return
        end
        j.state, j.recoverUntil, j.recoverCap = "recovering", now + S.RECOVER, now + S.RECOVER_MAX
        j.recoverNews, j.readDone = now, now
        traceWait(j, "scan.waits")
        return
    end
    if j.state == "recovering" then
        if recover(j, now) then
            traceWait(j, "scan.waited")
            beginFinish(j, now)
        elseif j.recoverRows then
            -- Finish identifying the remaining rows before marking timed-out IDs unread.
            return
        elseif
            now >= j.recoverUntil
            or now >= (j.recoverCap or j.recoverUntil)
            or (j.waitLeft or 0) <= S.RECOVER_FEW and now - (j.recoverNews or now) >= S.RECOVER_FEW_IDLE
        then
            -- Nothing arrived for S.RECOVER seconds (S.RECOVER_FEW_IDLE when only a few rows are
            -- left, or S.RECOVER_MAX passed): the rest is unread.
            j.skipped = j.skipped + j.waitLeft
            j.state, j.unread, j.unreadSample = "unread", {}, {}
        end
        return
    end
    if j.state == "unread" then
        -- Missing rows must not count as sales. Even this final pass is bounded for a large
        -- scan whose item information never loaded.
        local done = budget(4, 200)
        while j.waitHead do
            local id = j.waitHead.id
            j.waitHead = j.waitHead.next
            if j.waitBy then
                j.waitBy[id] = nil
            end
            j.unread[id] = true
            if #j.unreadSample < 20 then
                j.unreadSample[#j.unreadSample + 1] = tostring(id)
            end
            if done() then
                return
            end
        end
        F.Log.trace(
            "scan.unread",
            "%d rows unread after %.0f s waiting, items %s",
            j.waitLeft,
            now - ((j.recoverCap or now) - S.RECOVER_MAX),
            table.concat(j.unreadSample, " ")
        )
        beginFinish(j, now)
        return
    end
    if j.state == "finishing" then
        F.Engine.hold(true)
        local finished = finish(j, budget(j.compact and S.READ_MS or 6, 300, 1, S.READ_SOFT_MS))
        F.Engine.hold(false)
        if not finished then
            return
        end
        -- The largest complete list of the last day: a smaller one never lowers it (each part
        -- read as complete lowered the bar for the next, 185 344 down to 36 864 in game).
        local market = F.Data.market(F.db, j.scope)
        -- When this house last had a complete full scan: item tooltips go quiet a day later.
        market.scannedAt = j.finishAt
        -- Held: the helper brings this scan back once uploaded, and it is not merged again.
        F.Share.hold(j.scope, j.finishAt)
        if j.total >= (S.freshPeak(market) or 0) then
            market.peak = { total = j.total, at = j.finishAt }
        end
        F.Log.devTrace(
            "scan.compact",
            "%d histories, %d rows packed, %.0f KB Lua",
            j.packedItems,
            j.packedRows,
            F.Log.kb()
        )
        S.last = {
            at = j.finishAt,
            wallet = F.Engine.wallet(),
            scope = j.scope,
            total = j.total,
            read = j.read,
            skipped = j.skipped,
            own = j.own,
            stats = j.stats,
            waitVendor = j.waitVendor,
            waitGear = j.waitGear,
            checkDeposits = j.loadedPrices,
            reviews = j.reviews,
            -- Units of every item listed in the scan, by key (kept in memory only).
            listed = j.listed,
            saleBooks = j.saleBooks,
            unreadable = j.unreadable,
            -- Items whose rows could not be read: `listed` tells nothing about them.
            unread = j.unread,
            -- Every item's cheapest lots, for 5 minutes: they stand for a price search of an item
            -- to post (T.scanPrice).
            groups = j.groups,
            profileGroups = j.profileGroups,
            -- The scan named the sellers: the player's own lots, if any, were told apart and left
            -- out of `listed`.
            ownersKnown = j.named == true,
            ownUnits = ownUnitsAt(j),
        }
        releaseGroups(j)
        S.job, S.finishedAt = nil, clock()
        S.loose = (j.loose[1] or j.wide[1])
                and {
                    history = market.history,
                    keys = j.loose,
                    at = 1,
                    items = 0,
                    groups = j.wide,
                    group = 1,
                    rows = 0,
                }
            or nil
        -- Each end step is timed: one that stalls the game is named in the trace (slowaction).
        F.Log.action("scan.end.raw", F.Raw.finish, j)
        S.setHot(j.hot)
        if F.Analytics then
            F.Analytics.invalidate()
        end
        F.Log.action("scan.end.deals", F.Deals.replace, j.deals, j.scope, j.unread)
        -- Count the wait from the click through publishing the deals. A growing list may already
        -- be read while the server is sending it, so count that time only once.
        local ready = clock()
        local readAt = j.firstReadAt or j.readAt or j.finishAt
        local readDone = j.readDone or j.finishAt
        j.stats.timing = {
            queue = j.queued or 0,
            answer = math.max(0, readAt - (j.at or readAt)),
            read = math.max(0, readDone - readAt),
            items = math.max(0, j.finishAt - readDone),
            evaluate = math.max(0, ready - j.finishAt),
            total = (j.queued or 0) + math.max(0, ready - (j.at or readAt)),
        }
        for phase, seconds in pairs(j.stats.timing) do
            F.Log.stat("scan." .. phase .. ".s", seconds)
        end
        trackDeposits(S.last)
        if j.limitsChanged then
            S.scheduleReprice(S.last, true, true)
        end
        F.Log.action("scan.end.bids", F.Bids.finish, j, F.Data.market(F.db, j.scope).history)
        -- The scan is put into the saved data on logout and when another house opens (S.save), not
        -- here: the game writes saved data only then, and copying it is the costliest end step.
        F.Engine.notify("scan_done")
        if not j.discardOffers then
            F.Log.action("scan.end.analytics", F.Analytics.onFullScan, j.scope)
        end
        if F.Trade.afterScan then
            local ok, err = pcall(F.Log.action, "scan.end.trade", F.Trade.afterScan)
            if not ok then
                F.Engine.report("scan.end.trade: " .. tostring(err))
            end
        end
        if j.discardOffers then
            S.expireOffers(j.scope)
        end
        if not F.AH.isOpen() then
            S.compactClosed()
        end
        -- Finished after its house closed (S.stop) and another one opened meanwhile, which then
        -- could not restore its own scan (S.restore waits for a running job): it does so now.
        if F.AH.isOpen() and j.scope ~= F.Engine.scope() then
            S.restore(F.Engine.scope())
        end
    end
end

function S.step()
    local ok, err = pcall(stepScan)
    if not ok then
        F.Engine.hold(false)
        -- Do not publish a partially evaluated list after a failed slice.
        local job = S.job
        S.releaseReads()
        if job then
            F.AH.releaseQuery(job)
            S.job = nil
        end
        error(err, 0)
    end
end

-- The last scan, its deals and the items waiting for a vendor price are saved, so a /reload or a
-- new login shows them until the next full scan. Their prices are checked again before buying.
local POOL = 6000
-- The sniper's list: items most often near a deal, best first.
S.HOT = 150
local function hotBefore(a, b)
    if a.score ~= b.score then
        return a.score > b.score
    end
    return a.key < b.key
end

-- Keeps the best HOT entries sorted while a scan is evaluated (no sort of every item at the end).
function S.hotInsert(list, entry)
    local n = #list
    if n >= S.HOT and not hotBefore(entry, list[n]) then
        return
    end
    local lo, hi = 1, n + 1
    while lo < hi do
        local mid = math.floor((lo + hi) / 2)
        if hotBefore(entry, list[mid]) then
            hi = mid
        else
            lo = mid + 1
        end
    end
    table.insert(list, lo, entry)
    if #list > S.HOT then
        list[#list] = nil
    end
end

function S.setHot(list)
    table.sort(list, hotBefore)
    S.hot = {}
    for i = 1, math.min(S.HOT, #list) do
        S.hot[i] = list[i].key
    end
end

local function saveRoute(route)
    local copy = {}
    for key, value in pairs(route) do
        if key == "alt" or key == "median" and type(value) == "table" then
            copy[key] = saveRoute(value)
        elseif key == "others" then
            copy.others = {}
            for i, other in ipairs(value) do
                copy.others[i] = saveRoute(other)
            end
        elseif key ~= "rows" and key ~= "provisional" and key ~= "browseUnit" then
            copy[key] = U.copy(value)
        end
    end
    return copy
end

-- Keep the market snapshot for Selling, sales comparisons and manual sharing.
-- In particular, the five-minute price cache can outlive a three-minute deal.
function S.expireOffers(scope)
    local market = F.db.markets[scope]
    local saved = market and market.last
    if type(saved) == "table" then
        saved.deals, saved.pool, saved.reviews, saved.saleBooks, saved.hot = nil, nil, nil, nil, nil
        saved.offersExpired = true
    end
    if S.job and S.job.scope == scope then
        S.job.discardOffers = true
    end
    local last = S.last
    if last and last.scope == scope then
        stopReprice()
        last.offersExpired, last.restoreReviews, last.resumeLimits = true, nil, nil
        last.waitVendor, last.waitGear, last.profileGroups = {}, nil, nil
        last.pendingDeposits, last.checkDeposits, last.purchased = nil, nil, nil
        last.reviews, last.saleBooks = F.Deals.reviewIndex(), {}
        S.hot = {}
    end
    if beforeScan and beforeScan.scope == scope then
        beforeScan = nil
    end
    F.Bids.expireCandidates(scope)
    F.Deals.expire(scope)
    F.Engine.emit("dealsExpired", scope)
    F.Engine.gc.asked = "rest"
end

function S.save()
    local last = S.last
    if not last or not F.db then
        return
    end
    local pool = {}
    for _, list in pairs(last.waitVendor or {}) do
        for _, waiting in ipairs(list) do
            if #pool < POOL and not (last.purchased and last.purchased[waiting.key]) then
                local g = checkedGroup(last, waiting.key) or S.unpackGroup(waiting)
                pool[#pool + 1] = {
                    key = g.key,
                    kind = g.kind,
                    id = g.id,
                    link = g.link,
                    market = g.market,
                    rows = F.Sellers.prefix(g.rows, g.kind, 3),
                }
            end
        end
    end
    -- Books are immutable. Keep only the ones behind saved deals, never the
    -- scan's full listing cache or a reference to the mutable item history.
    local deals, books = {}, {}
    for _, d in ipairs(F.Deals.list) do
        deals[#deals + 1] = saveRoute(d)
        if last.saleBooks and last.saleBooks[d.key] then
            books[d.key] = last.saleBooks[d.key]
        end
    end
    for key, item in pairs(last.saleBooks or {}) do
        if F.Disenchant.isMaterial(item.id) then
            books[key] = item
        end
    end
    F.Data.market(F.db, last.scope).last = {
        at = last.at,
        total = last.total,
        partial = last.partial,
        read = last.read,
        skipped = last.skipped,
        unread = last.unread,
        unreadable = last.unreadable,
        own = last.own,
        ownersKnown = last.ownersKnown,
        ownUnits = last.ownUnits,
        stats = U.copy(last.stats),
        reviews = U.copy(last.reviews),
        offersExpired = last.offersExpired,
        deals = deals,
        saleBooks = books,
        pool = pool,
        hot = S.hot,
    }
end

local function recoverDealPrice(history, saved, deal, now)
    local key, at = deal.key, saved.at
    local h = history[key]
    if
        h and h.scan
        or saved.partial
        or deal.quick
        or deal.anyEnding
        or not U.finite(at)
        or at <= 0
        or at > now
        or now - at > 14 * 86400
        or not U.finite(deal.found)
        or deal.found < at
        or deal.found > now
        or not U.finite(deal.market)
        or deal.market <= 0
    then
        return
    end
    local item = U.parseKey(key)
    if
        not item
        or item.id ~= deal.id
        or item.kind ~= deal.kind
        or saved.unread and saved.unread[item.id]
        or U.otherLanguage(key)
    then
        return
    end
    if not h then
        h = {}
        F.Share.historyChanged(history, key)
    end
    h.scan = { at = at, market = deal.market, recovered = true }
    history[key] = h
end

local function savedBook(book, scope, key, at)
    if
        type(book) ~= "table"
        or book.scope ~= scope
        or book.key ~= key
        or not U.finite(book.at)
        or not U.finite(at)
        or book.at > at
        or type(book.counts) ~= "table"
        or type(book.history) ~= "table"
        or not U.finite(book.units)
        or not U.finite(book.lots)
        or not U.finite(book.trust)
        or not U.finite(book.cheap)
        or not U.finite(book.id)
        or book.rounds and not U.finite(book.rounds)
    then
        return
    end
    local units = 0
    for p, n in pairs(book.counts) do
        if not U.finite(p) or p <= 0 or not U.finite(n) or n < 1 then
            return
        end
        units = units + n
    end
    local q = book.quote
    if
        q
        and (
            type(q) ~= "table"
            or not U.finite(q.rate)
            or not U.finite(q.at)
            or not U.finite(q.shelf)
            or not U.finite(q.hours)
            or type(q.history) ~= "table"
        )
    then
        return
    end
    if units == book.units then
        return book
    end
end

local function restoreForecast(route)
    if route.mode ~= "flip" and route.mode ~= "median" then
        return
    end
    -- Earlier versions ranked a different quantity or listing period. Never
    -- use that profit or percentage as a prediction for the restored route.
    F.Release38.clearDeal(route)
    local c, p = route.forecast, route.saleChance
    if
        type(c) ~= "table"
        or not U.finite(c.at)
        or c.key ~= route.key
        or p ~= nil and (not U.finite(p) or p < 0 or p > 1)
    then
        route.forecast, route.saleChance, route.chanceParts, route.ev = nil, nil, nil, nil
    end
end

function S.restore(scope)
    if S.job or not F.db then
        return false
    end
    if S.last and S.last.scope == scope then
        if S.last.resumeLimits then
            S.last.resumeLimits = nil
            S.scheduleReprice(S.last, true, true)
        end
        return false
    end
    if S.last then
        -- Another house was open before (a faction house, then a neutral one): its scan, deals
        -- and sniper list must not stay on screen here.
        stopReprice()
        S.save()
        S.last, S.hot = nil, {}
        F.Deals.replace({}, scope)
    elseif not F.Deals.scope then
        -- The sniper checks its finds for the house of the list. Without one they waited for the first full scan.
        F.Deals.scope = scope
    elseif F.Deals.scope ~= scope then
        -- A Quick Scan can have a list before the first full scan.
        F.Deals.replace({}, scope)
    end
    local market = F.Data.market(F.db, scope)
    local saved = market.last
    if type(saved) ~= "table" or type(saved.stats) ~= "table" then
        return false
    end
    local waitVendor = {}
    for _, g in ipairs(saved.pool or {}) do
        g.scope = scope
        waitVendor[g.id] = waitVendor[g.id] or {}
        table.insert(waitVendor[g.id], g)
    end
    if saved.stats.salesReady == nil then
        -- Read in place (Data.reading): counting every item must not leave them unpacked.
        saved.stats.salesReady = F.Data.reading(function()
            local ready = 0
            for _, h in pairs(market.history) do
                if
                    type(h) == "table"
                    and type(h.scan) == "table"
                    and h.scan.at == saved.at
                    and M.saleability(h, h.scan.market, saved.at).known
                then
                    ready = ready + 1
                end
            end
            return ready
        end)
    end
    local reviews = type(saved.reviews) == "table"
        and type(saved.reviews.flip) == "table"
        and type(saved.reviews.vendor) == "table"
        and saved.reviews
    local gearOnly = reviews and type(reviews.disenchant) ~= "table" and F.Disenchant.active()
    if reviews and type(reviews.disenchant) ~= "table" then
        reviews.disenchant = {}
    end
    for _, byKey in pairs(reviews or {}) do
        for key, lead in pairs(byKey) do
            lead.checkedAt = nil
            if not F.Deals.restoreAllowed(lead) then
                byKey[key] = nil
            end
        end
    end
    S.last = {
        at = saved.at,
        scope = scope,
        saleBooks = {},
        total = saved.total or 0,
        partial = saved.partial,
        read = saved.read or 0,
        skipped = saved.skipped or 0,
        unread = type(saved.unread) == "table" and saved.unread or nil,
        unreadable = tonumber(saved.unreadable),
        own = saved.own or 0,
        ownersKnown = saved.ownersKnown == true,
        ownUnits = type(saved.ownUnits) == "table" and saved.ownUnits or {},
        stats = saved.stats,
        offersExpired = saved.offersExpired,
        reviews = reviews or F.Deals.reviewIndex(),
        waitVendor = waitVendor,
    }
    if
        (not reviews or gearOnly)
        and not saved.offersExpired
        and not saved.partial
        and U.finite(saved.at)
        and saved.at <= clock()
        and clock() - saved.at <= S.LOOK_MAX
        and F.db.settings.reviewLeads ~= false
        and #F.Sellers.names() == 0
    then
        S.last.restoreReviews = { checked = {}, sellers = F.Sellers.revision or 0, gearOnly = gearOnly }
    end
    S.hot = type(saved.hot) == "table" and saved.hot or {}
    if type(saved.saleBooks) == "table" then
        for key, item in pairs(saved.saleBooks) do
            S.last.saleBooks[key] = savedBook(item, scope, key, saved.at)
        end
    end
    local deals, now = {}, clock()
    for _, d in ipairs(saved.deals or {}) do
        recoverDealPrice(market.history, S.last, d, now)
        -- A check from an earlier session says nothing about the lots now.
        for route in F.Deals.eachRoute(d) do
            restoreForecast(route)
            route.verified, route.tried, route.provisional, route.rows = nil, nil, nil, nil
        end
        deals[#deals + 1] = F.Deals.restoreAllowed(d)
    end
    F.Deals.replace(deals, scope)
    trackDeposits(S.last)
    return true
end

-- An item not seen in a full scan (or a shared one) for 14 days is forgotten.
function S.stale(h, now)
    local seen = type(h) == "table" and h.scan and h.scan.at or 0
    if now - seen <= 14 * 86400 then
        return false
    end
    if type(h) == "table" and type(h.shared) == "table" and now - (h.shared.at or 0) <= 14 * 86400 then
        return false
    end
    -- A shared snapshot can contain only historical days when its latest scan did not see the
    -- item. Retain those observations for their normal lifetime without claiming a current price.
    local days = type(h) == "table" and type(h.days) == "table" and h.days
    local day = days and days[#days]
    if type(day) == "table" and U.finite(day.d) then
        seen = math.max(seen, day.d * 86400)
    end
    return now - seen > 14 * 86400
end

-- Item data arrived: an item of the last scan without a known vendor price may be a vendor deal.
function S.itemLoaded(id, slice)
    S.missing[id] = nil
    local job = S.job
    if job and (job.waitVendor and job.waitVendor[id] or job.waitGear and job.waitGear[id]) then
        job.loadedPrices = job.loadedPrices or {}
        job.loadedPrices[id] = true
    end
    local last = S.last
    if
        beforeScan
        and beforeScan.pendingDeposits
        and beforeScan.pendingDeposits[id]
        and beforeScan.scope == F.Engine.scope()
    then
        last = beforeScan
    end
    local list = last and last.waitVendor and last.waitVendor[id]
    local gear = last and last.waitGear and last.waitGear[id]
    local pending = last and last.pendingDeposits and last.pendingDeposits[id]
    if not (list or pending or gear) or last.scope ~= F.Engine.scope() then
        return
    end
    if last.checkDeposits then
        last.checkDeposits[id] = nil
    end
    local vendor = F.AH.vendorPrice(id)
    local clientPrice = F.AH.clientVendorPrice(id)
    local known = clientPrice or F.AH.vendorKnown(id)
    if not vendor and not known then
        return
    end
    if pending and known then
        last.pendingDeposits[id] = nil
        for key in pairs(pending) do
            if not (last.purchased and last.purchased[key]) then
                local flip, reset = F.Deals.priceDeposits(key, clientPrice, vendor, last, slice)
                if flip then
                    depositRejection(last, flip, false)
                end
                if reset then
                    depositRejection(last, reset, true)
                end
            end
        end
    end
    if gear and U.itemInfo(id) then
        last.waitGear[id] = nil
        for key in pairs(gear) do
            if not (last.purchased and last.purchased[key] or last.unread and last.unread[id]) then
                local g = checkedGroup(last, key) or last.groups and last.groups[key]
                local profile = not g and last.profileGroups and last.profileGroups[key]
                F.Deals.lateDisenchant(g or profile and S.unpackGroup(profile), last, not last.groups)
            end
        end
    end
    if not list then
        return
    end
    last.waitVendor[id] = nil
    if not vendor then
        return
    end
    last.stats.vendorKnown = last.stats.vendorKnown + #list
    for _, waiting in ipairs(list) do
        local key = waiting.key
        local original = last.groups and last.groups[key]
        local g = checkedGroup(last, key)
            or original and original.rows[1] == waiting.rows[1] and original
            or S.unpackGroup(waiting)
        if g.rows[1] and g.rows[1].unit < vendor and not (last.purchased and last.purchased[key]) then
            local why = {}
            local deal, reason = F.Deals.lateVendor(g, vendor, last.at, why, last.reviews)
            vendorResult(last.stats, deal, reason, why)
            local old = F.Deals.get(key, "all")
            if deal and not (old and (old.verified or old.provisional or old.quick)) then
                F.Deals.addVendor(old, deal, last.scope)
            end
        end
    end
end

-- Progress for the status bar: text key, done, total.
function S.progress()
    local j = S.job
    if not j then
        return nil
    end
    if j.state == "waiting" then
        -- Fourth: how much of the list is read already, against the size of a whole one.
        local share = (j.index or 0) / math.max(1, j.seen or 0, S.reference(j.scope))
        return "scan_waiting", math.floor(clock() - (j.waitFrom or j.at)), S.ANSWER_WAIT, share
    elseif j.state == "reading" then
        return "scan_reading", j.index, j.total
    elseif j.state == "recovering" or j.state == "unread" then
        local deferred = j.recoverRows and j.recoverCount - j.recoverRowAt + 1 or #(j.deferred or {})
        return "scan_recovering", j.total - (j.waitLeft or 0) - deferred, j.total
    end
    return "scan_finishing", j.cursor - 1, #j.order
end
