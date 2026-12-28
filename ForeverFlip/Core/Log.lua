-- Forever Flip's messages: notifications, diagnostics and information in a chat tab of their own
-- ("ForeverFlip", made once in the player's chat dock), so the general chat stays the player's and
-- the messages do not depend on the auction house window.
--   F.Log.add(category, text, opts)   category: error, deal, trade, scan, info
--   opts.chat = true                  also print it to the chat (a slash command's answer: the player
--                                     asked for it); opts.raw = true prints the text as it is
-- The history is kept in memory (F.Log.history, the last F.Log.KEEP lines) for this session; a tab
-- made during the session gets it all.
-- Settings (nil means the default, so an older saved file needs no migration):
--   logEcho    { [category] = true }: categories also printed to the general chat (default: errors
--              only, so an error is never lost when the tab is closed)
--   logSound   a sound for an error (default: on), at most once in SOUND_GAP seconds
--   soundSold  a coin sound when the game says one of the player's auctions sold (default: on)
--   soundOutbid an alarm when the player is outbid (default: on)
--   soundUndercut, soundExpired  a check or a scan found an own auction undercut; one ended unsold (default: on)
--   logTabMade the tab was made once: a tab the player closed is not made again by itself (/ff log
--              or Settings, Messages makes it again)
-- A line repeated within REPEAT_GAP seconds counts up (x2, x3) on its entry instead of adding one,
-- and is neither printed nor sounded again.
local F = ForeverFlip

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local Log = {}
F.Log = Log

Log.KEEP = 300
Log.REPEAT_GAP = 60
Log.SOUND_GAP = 10
Log.TAB = "Forever Flip"
-- The categories the player can also send to the general chat (Settings, Messages). Info is not one:
-- its lines are answers to the player's slash commands, which reach the chat always (opts.chat).
Log.ECHOED = { "error", "deal", "trade", "scan" }
Log.LABELS = { error = "Errors", deal = "Deals", trade = "Trade", scan = "Scan", info = "Info" }
Log.COLORS = { error = "ff4040", deal = "ffd100", trade = "40ff40", scan = "4fa3ff", info = "ffffff" }
Log.history = {}

local function clock()
    if F.Engine and F.Engine.clock then
        return F.Engine.clock()
    end
    return time and time() or 0
end

local function settings()
    return F.db and type(F.db.settings) == "table" and F.db.settings or nil
end

-- Is `category` also printed to the chat? Errors are, unless the player turned them off.
function Log.echoes(category)
    local s = settings()
    local echo = s and s.logEcho
    if type(echo) ~= "table" then
        return category == "error"
    end
    return echo[category] == true
end

function Log.setEcho(category, on)
    local s = settings()
    if not s then
        return
    end
    if type(s.logEcho) ~= "table" then
        s.logEcho = { error = true }
    end
    s.logEcho[category] = on and true or false
end

function Log.soundOn()
    local s = settings()
    return not (s and s.logSound == false)
end

local function chatLine(entry)
    if entry.raw then
        return entry.text
    end
    if entry.category == "error" then
        return "|cffff4040Forever Flip error:|r " .. entry.text
    end
    if entry.text:find("^Forever Flip") then
        return entry.text
    end
    return "Forever Flip: " .. entry.text
end

-- One line of the tab: the time, the line in its category's colour, the repeat count.
function Log.format(entry)
    local at = date and date("%H:%M:%S", entry.at) or tostring(entry.at)
    local count = (entry.count or 1) > 1 and string.format(" (x%d)", entry.count) or ""
    return string.format("|cff999999%s|r |cff%s%s|r%s", at, Log.COLORS[entry.category] or "ffffff", entry.text, count)
end

-- A line for the chat (the player asked for it, or is told something) and the message window.
function Log.say(text)
    Log.add("info", text, { chat = true, raw = true })
end

function Log.add(category, text, opts)
    if text == nil then
        return
    end
    text = tostring(text)
    category = Log.COLORS[category] and category or "info"
    opts = opts or {}
    local now = clock()
    local last = Log.history[#Log.history]
    if last and last.category == category and last.text == text and now - last.at <= Log.REPEAT_GAP then
        -- The same line again: counted on its entry. A slash command's answer still reaches the chat,
        -- since the player asked for it again.
        last.count, last.at = (last.count or 1) + 1, now
        if opts.chat then
            print(chatLine(last))
        end
        return last
    end
    local entry = { at = now, category = category, text = text, count = 1, raw = opts.raw }
    Log.history[#Log.history + 1] = entry
    while #Log.history > Log.KEEP do
        table.remove(Log.history, 1)
    end
    if opts.chat or (not opts.private and Log.echoes(category)) then
        print(chatLine(entry))
    end
    if category == "error" then
        if Log.soundOn() and PlaySound and now - (Log.soundAt or -math.huge) >= Log.SOUND_GAP then
            Log.soundAt = now
            pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959)
        end
    end
    Log.append(entry)
    -- A slash command's answer (raw) is not traced: /ff trace would copy the trace into itself.
    if not opts.raw then
        Log.trace("log." .. category, "%s", text)
    end
    if F.Engine and F.Engine.changed then
        F.Engine.changed()
    end
    return entry
end

-- Sounds of events (Log.sound): the setting that turns each off, its sound and the fallback id.
-- The deal sound follows `alerts` (Deals.alert also flashes the icon and writes on the screen).
Log.EVENT_SOUNDS = {
    deal = { setting = "alerts", kit = "AUCTION_WINDOW_OPEN", id = 5274, gap = 0 },
    sold = { setting = "soundSold", kit = "LOOT_WINDOW_COIN_SOUND", id = 120 },
    outbid = { setting = "soundOutbid", kit = "ALARM_CLOCK_WARNING_3", id = 12889 },
    -- Check prices reads one own item a second, so its undercuts come one after another: one sound for them all.
    undercut = { setting = "soundUndercut", kit = "MAP_PING", id = 3175, gap = 60 },
    expired = { setting = "soundExpired", kit = "AUCTION_WINDOW_CLOSE", id = 5275 },
}
-- Several sales a second (a stack sold in parts) make one sound; each deal has its own (Deals.alert
-- already keeps one deal from sounding again).
Log.EVENT_GAP = 3
Log.eventAt = {}

-- Plays the sound of `kind` unless its setting is off or it sounded within EVENT_GAP seconds.
-- Returns true when it played.
function Log.sound(kind)
    local e = Log.EVENT_SOUNDS[kind]
    local s = settings()
    if not e or not PlaySound or (s and s[e.setting] == false) then
        return false
    end
    local now = clock()
    if now - (Log.eventAt[kind] or -math.huge) < (e.gap or Log.EVENT_GAP) then
        return false
    end
    Log.eventAt[kind] = now
    pcall(PlaySound, SOUNDKIT and SOUNDKIT[e.kit] or e.id)
    return true
end

-- The last line's text (for a test or a status), or nil.
function Log.last(category)
    for i = #Log.history, 1, -1 do
        local e = Log.history[i]
        if not category or e.category == category then
            return e.text
        end
    end
end

function Log.clear()
    Log.history = {}
    local tab = Log.chatFrame()
    if tab and tab.Clear then
        tab:Clear()
    end
    if F.Engine and F.Engine.changed then
        F.Engine.changed()
    end
end

-- Chat tab
-- The chat window named Log.TAB (Forever Flip) that is open (shown, or docked behind another tab), or nil.
local function chatWindow(name)
    if type(GetChatWindowInfo) ~= "function" then
        return
    end
    local max = Constants and Constants.ChatFrameConstants and Constants.ChatFrameConstants.MaxChatWindows
    for i = 2, max or NUM_CHAT_WINDOWS or 10 do
        local ok, title, _, _, _, _, _, shown, _, docked = pcall(GetChatWindowInfo, i)
        local frame = _G["ChatFrame" .. i]
        if
            ok
            and not F.Util.secret(title)
            and title == name
            and (shown or docked)
            and frame
            and frame ~= ChatFrame1
            and frame ~= DEFAULT_CHAT_FRAME
            and frame.AddMessage
        then
            return frame, i
        end
    end
end

function Log.chatFrame()
    return (chatWindow(Log.TAB))
end

local function previousTab()
    return chatWindow("ForeverFlip")
end

function Log.append(entry)
    local tab = Log.chatFrame()
    if tab then
        tab:AddMessage(Log.format(entry))
    end
end

-- Makes the tab when there is none (docked beside General, listening to no chat channel) and fills
-- it with this session's history; `select` brings it to the front. Returns the tab, or nil (no free
-- chat window, or in combat).
function Log.makeTab(select)
    local tab = Log.chatFrame()
    if not tab then
        if InCombatLockdown and InCombatLockdown() then
            Log.awaitingTab = true
            return
        end
        local old, id = previousTab()
        if old then
            if type(FCF_SetWindowName) == "function" then
                pcall(FCF_SetWindowName, old, Log.TAB)
            elseif type(SetChatWindowName) == "function" then
                if pcall(SetChatWindowName, id, Log.TAB) then
                    local label = _G["ChatFrame" .. id .. "Tab"]
                    if label and label.SetText then
                        pcall(label.SetText, label, Log.TAB)
                    end
                end
            end
            tab = Log.chatFrame()
        end
        if not tab then
            if type(FCF_OpenNewWindow) ~= "function" then
                return
            end
            if type(FCF_GetNextOpenChatWindowIndex) == "function" then
                local ok, nextID = pcall(FCF_GetNextOpenChatWindowIndex)
                if not ok or not nextID or nextID <= 1 then
                    return
                end
            end
            local previous = SELECTED_CHAT_FRAME
            pcall(FCF_OpenNewWindow, Log.TAB, true)
            tab = Log.chatFrame()
            if
                not select
                and previous
                and previous ~= SELECTED_CHAT_FRAME
                and type(FCF_SelectDockFrame) == "function"
            then
                pcall(FCF_SelectDockFrame, previous)
            end
            if not tab then
                return
            end
        end
        for _, e in ipairs(Log.history) do
            tab:AddMessage(Log.format(e))
        end
    end
    local s = settings()
    if s then
        s.logTabMade = true
    end
    Log.awaitingTab = nil
    if select and tab.isDocked and type(FCF_SelectDockFrame) == "function" then
        pcall(FCF_SelectDockFrame, tab)
    end
    return tab
end

-- /ff log: the tab, made again if it was closed, in front.
function Log.show()
    if not Log.makeTab(true) then
        print(
            "Forever Flip: " .. F.Locale.text("No free chat window for the Forever Flip tab: close one and try again.")
        )
    end
end

-- After the saved data is read; the tab itself is made a moment after entering the world, once the
-- game has restored the player's own chat windows, and only the first time.
function Log.init()
    local s = settings()
    if s then
        s.logShown = nil -- the old message window's setting
    end
end

function Log.entered()
    local s = settings()
    if s and F.Share and F.Share.later then
        F.Share.later(3, function()
            if Log.chatFrame() or not s.logTabMade or previousTab() or Log.awaitingTab then
                Log.makeTab(false)
            end
        end, "logtab")
    end
end

-- Trace
-- A saved timeline of what the addon does, read afterwards to find why something took long: game
-- events, searches (sent, held back and by what, answered, timed out), Check all batches and their
-- stalls, frame parts slower than Log.SLOW_MS, and the messages above. Saved in ForeverFlipData:
--   trace       the last Log.TRACE_KEEP lines, plain strings "MM-DD HH:MM:SS t=<GetTime> event ...";
--               a line repeated within 5 seconds counts up (xN) instead of adding one
--   traceStats  { [kind] = { n, total, max, maxAt } }: running times in milliseconds or seconds
--               (the kind says which), e.g. search.ms, wait.throttle.ms, part.Scan.step.ms
--   traceSlow   the Log.SLOW_KEEP slowest searches: { ms, key, name, why, at }
-- settings.trace = false turns it off (/ff trace off), and a new profile starts so (Data.START). Kinds are a fixed set; keys go only into
-- lines and traceSlow, so the saved file stays small.
Log.TRACE_KEEP = 2000
-- DEV mode writes every event and action: a test of every page and button needs the longer reach.
Log.DEV_TRACE_KEEP = 5000
Log.SLOW_MS = 50
Log.SLOW_KEEP = 25
Log.REPEAT_TRACE = 5
-- Keep the skipped service counts in this session. Saving them would mix several logins.
Log.skipped = {}
Log.phases = {}
Log.jobs = {}
-- Session-only cache telemetry. It stores counters and cardinalities, never keys or payloads, and is
-- capped so diagnostics themselves cannot become a source of memory growth.
Log.cacheStats = {}
Log.CACHE_KEEP = 64
function Log.cache(name, hit, size, lifetime)
    if not Log.dev() or type(name) ~= "string" or name == "" then
        return
    end
    local s = Log.cacheStats[name]
    if not s then
        local count = 0
        for _ in pairs(Log.cacheStats) do
            count = count + 1
        end
        if count >= Log.CACHE_KEEP then
            return
        end
        s = { hits = 0, misses = 0, samples = 0, size = 0, lifetime = 0 }
        Log.cacheStats[name] = s
    end
    if hit then
        s.hits = s.hits + 1
    else
        s.misses = s.misses + 1
    end
    if finite(size) and size >= 0 then
        s.size = size
    end
    if F.Util.finite(lifetime) and lifetime >= 0 then
        s.lifetime = s.lifetime + lifetime
        s.samples = s.samples + 1
    end
end

-- A step may finish a job or change its phase. Charge the slice to the work it started with.
local scanPhases = {
    waiting = "Full scan waiting for the server",
    reading = "Full scan reading auctions",
    recovering = "Full scan loading item data",
    unread = "Full scan recording unread items",
    finishing = "Full scan pricing items",
}
local importPhases = {
    scan = "Checking price packs",
    decode = "Reading price packs",
    merge = "Merging prices",
    sales = "Updating sales",
    pack = "Packing imported history",
}

function Log.jobPhase(name)
    if name == "Scan.step" then
        local job = F.Scan.job
        return job and scanPhases[job.state]
    elseif name == "Raw.step" then
        local job = F.Raw.job
        return job and importPhases[job.phase]
    elseif name == "Sniper.step" or name == "Sniper.readBacklog" then
        return F.Sniper.quick and "Quick scan"
    elseif name == "Deals.step" then
        local batch = F.Deals.batch
        if batch and batch.active then
            return "Check all"
        end
    elseif name == "Data.repack" then
        return "Packing idle history"
    elseif name == "gc.assist" then
        return "Lua collection"
    elseif name == "UI.refresh" then
        return "Refresh"
    end
end

-- Keep numbers for this session only. Lua memory includes every addon, even during a scan.
-- `kb`: what the slice allocated.
function Log.jobSlice(phase, start, finish, before, after, deadline, kb)
    local s = Log.jobs[phase]
    if not s then
        s = { calls = 0, ms = 0, slowest = 0, peak = 0, late = 0, kb = 0 }
        Log.jobs[phase] = s
    end
    s.kb = s.kb + math.max(0, kb or 0)
    local ms = finish - start
    s.calls, s.ms = s.calls + 1, s.ms + ms
    s.slowest, s.peak = math.max(s.slowest, ms), math.max(s.peak, before, after)
    if deadline and finish > deadline then
        s.late = s.late + finish - math.max(start, deadline)
    end
end

function Log.phase(name)
    if Log.dev() then
        Log.phases[name] = (Log.phases[name] or 0) + 1
        Log.stat("ui." .. name, 1)
    end
end

-- Milliseconds of a precise clock (debugprofilestop, else GetTime).
function Log.ms()
    if debugprofilestop then
        return debugprofilestop()
    end
    return (GetTime and GetTime() or clock()) * 1000
end

function Log.tracing()
    local s = settings()
    return type(F.db) == "table" and not (s and s.trace == false)
end

function Log.dev()
    local s = settings()
    return s ~= nil and s.dev == true and Log.tracing()
end

function Log.setDev(on)
    local s = F.db.settings
    s.dev = on and true or nil
    if on then
        s.trace = nil
        F.Engine.freezeConstants()
    else
        s.trace = false
        Log.waiting, Log.loadAt = nil, nil
    end
end

function Log.setTracing(on)
    local s = F.db.settings
    if on then
        s.trace = nil
    else
        Log.setDev(false)
    end
end

-- A trace for repairs (each click, status message, posting decision): only in DEV mode.
function Log.devTrace(event, fmt, ...)
    if Log.dev() then
        Log.trace(event, fmt, ...)
    end
end

-- Kilobytes of Lua memory the game's interface holds now, every addon's together. The difference
-- around one call is what that call allocated, unless the collector ran meanwhile (then it is
-- negative and counts as nothing).
function Log.kb()
    return collectgarbage and collectgarbage("count") or 0
end

-- Work the modules count as they go: item records read back from their saved strings and packed
-- again (Data.historyStats), and Sale chance worked out anew instead of taken from its cache
-- (Deals.chanceComputed). Three numbers, so a measurement builds no table.
function Log.work()
    local h = F.Data and F.Data.historyStats
    local saleChance = F.Deals and F.Deals.chanceComputed
    return h and h.decoded or 0, h and h.packed or 0, saleChance or 0
end

-- The work done since Log.work() answered d0, p0, s0: counted under `name` (records.<name>,
-- packed.<name>, saleChance.<name>) and returned as words for a trace line, "" when there was none.
function Log.workSince(name, d0, p0, s0)
    if not d0 then
        return ""
    end
    local d1, p1, s1 = Log.work()
    local read, packed, saleChance = d1 - d0, p1 - p0, s1 - s0
    if read <= 0 and packed <= 0 and saleChance <= 0 then
        return ""
    end
    local out = ""
    if read > 0 then
        Log.stat("records." .. name, read)
        out = out .. string.format(", %d records read back", read)
    end
    if packed > 0 then
        Log.stat("packed." .. name, packed)
        out = out .. string.format(", %d records packed", packed)
    end
    if saleChance > 0 then
        Log.stat("saleChance." .. name, saleChance)
        out = out .. string.format(", %d Sale chance worked out", saleChance)
    end
    return out
end

-- The start of a measured stage of the window (Log.uiTime): its time, with the memory and the work
-- counted at that moment, so the stage's line says what it allocated and read back.
local uiMarks, uiMarkCount = {}, 0
function Log.uiStart()
    local ms = Log.ms()
    if uiMarkCount >= 64 then
        uiMarks, uiMarkCount = {}, 0
    end
    local d, p, s = Log.work()
    uiMarks[ms], uiMarkCount = { Log.kb(), d, p, s }, uiMarkCount + 1
    return ms
end

function Log.uiTime(stage, start, page)
    if not start then
        return
    end
    local elapsed = Log.ms() - start
    if elapsed < 0 then
        return
    end
    local key = "ui." .. stage
    if stage == "page" or stage == "switch" then
        key = key .. "." .. (page or "other")
    end
    local mark = uiMarks[start]
    local kb = mark and math.max(0, Log.kb() - mark[1])
    local work = mark and Log.workSince(key, mark[2], mark[3], mark[4]) or ""
    Log.stat(key .. ".ms", elapsed, kb)
    if elapsed >= 12 or stage == "switch" then
        Log.trace(
            "ui.time",
            "%s %s %.1f ms%s, %d deals, %d queued%s",
            tostring(page),
            stage,
            elapsed,
            kb and string.format(", %.0f KB", kb) or "",
            #F.Deals.list,
            #F.Deals.requests,
            work
        )
    end
end

-- The statistics kind of a player's action: its words without numbers, so "Buy (3)" and "Buy (4)"
-- add up, and short, so an item name in a label cannot grow the saved file.
local function actionKind(what)
    return "action." .. tostring(what):gsub("%d+", "#"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):sub(1, 48)
end

-- DEV mode: the player's last action until the window has drawn its answer (Log.settle).
Log.SETTLE_MAX = 2
Log.waiting = nil

-- Log.action runs fn(...) and traces it as `what` with its time: always when it took Log.SLOW_MS
-- or more (the game waited for it), every time in DEV mode, with the memory it allocated. It
-- returns what fn returned.
local function finishAction(what, start, kb0, d0, p0, s0, ...)
    local spent = Log.ms() - start
    local kb = kb0 and math.max(0, Log.kb() - kb0)
    local kind = kb and actionKind(what)
    local work = kind and Log.workSince(kind, d0, p0, s0) or ""
    if spent >= Log.SLOW_MS then
        Log.stat("slowaction.ms", spent)
        Log.trace("slowaction", "%s %.0f ms, %.0f KB%s", what, spent, kb or 0, work)
    elseif kb then
        Log.trace("action", "%s %.0f ms, %.0f KB%s", what, spent, kb, work)
    end
    if kb then
        Log.stat(kind .. ".ms", spent, kb)
        Log.waiting = {
            what = what,
            start = start,
            ms = spent,
            kb0 = kb0,
            d0 = d0,
            p0 = p0,
            s0 = s0,
            at = GetTime and GetTime() or clock(),
        }
    end
    return ...
end

-- Called after each frame's update: once the window has no repaint left, the player's last action
-- is traced with the time from the click to the drawn answer (what the player waited for). An
-- answer still not drawn after Log.SETTLE_MAX seconds is traced as it stands.
function Log.settle(dirty)
    local w = Log.waiting
    if not w then
        return
    end
    local now = GetTime and GetTime() or clock()
    if dirty and now - w.at < Log.SETTLE_MAX then
        return
    end
    Log.waiting = nil
    local total = Log.ms() - w.start
    local kb = math.max(0, Log.kb() - w.kb0)
    local kind = actionKind(w.what) .. ".drawn"
    local work = Log.workSince(kind, w.d0, w.p0, w.s0)
    Log.stat(kind .. ".ms", total, kb)
    Log.trace(
        "action.drawn",
        "%s %.0f ms until drawn (%.0f ms in its handler), %.0f KB%s%s",
        w.what,
        total,
        w.ms,
        kb,
        work,
        dirty and ", still not drawn" or ""
    )
end

local function raise(ok, ...)
    if ok then
        return ...
    end
    error((...), 0)
end

-- DEV mode: an error in a click, a key or a slash command is written to the trace with its stack,
-- then raised again for the game to report. (Errors of events and frame parts are traced by the
-- messages they make.)
function Log.guard(what, fn, ...)
    if not Log.dev() then
        return fn(...)
    end
    local args, n = { ... }, select("#", ...)
    return raise(xpcall(function()
        return fn(unpack(args, 1, n))
    end, function(err)
        local stack = debugstack and debugstack(2, 6, 0) or ""
        Log.trace("error", "%s: %s | %s", what, tostring(err), (stack:gsub("\n", " <- ")))
        return err
    end))
end

function Log.action(what, fn, ...)
    if not Log.tracing() then
        return fn(...)
    end
    local kb0 = Log.dev() and Log.kb()
    local d0, p0, s0
    if kb0 then
        d0, p0, s0 = Log.work()
    end
    return finishAction(what, Log.ms(), kb0, d0, p0, s0, Log.guard(what, fn, ...))
end

local traceLast -- { text, line, count, at } of the newest line, for counting repeats

function Log.trace(event, fmt, ...)
    if not Log.tracing() then
        return
    end
    local text = tostring(event)
    if fmt ~= nil then
        local ok, s = pcall(string.format, fmt, ...)
        text = text .. " " .. (ok and s or tostring(fmt))
    end
    local db = F.db
    if type(db.trace) ~= "table" then
        db.trace = {}
    end
    local list = db.trace
    local now = clock()
    local last = traceLast
    if last and last.text == text and now - last.at <= Log.REPEAT_TRACE and list[#list] == last.line then
        last.count, last.at = last.count + 1, now
        last.line = last.base .. string.format(" (x%d)", last.count)
        list[#list] = last.line
        return
    end
    local stamp = date and date("%m-%d %H:%M:%S", now) or tostring(now)
    local base = string.format("%s t=%.3f %s", stamp, GetTime and GetTime() or now, text)
    traceLast = { text = text, base = base, line = base, count = 1, at = now }
    list[#list + 1] = base
    local keep = Log.dev() and math.max(Log.TRACE_KEEP, Log.DEV_TRACE_KEEP) or Log.TRACE_KEEP
    if #list > keep then
        -- A tenth is cut at once: cutting one line would copy the whole list on every new line.
        local kept = {}
        for i = #list - math.floor(keep * 0.9) + 1, #list do
            kept[#kept + 1] = list[i]
        end
        db.trace = kept
    end
end

-- Adds one measurement of `kind` to the running statistics, and the kilobytes it allocated when
-- they were measured (DEV mode).
function Log.stat(kind, value, kb)
    if not Log.tracing() or type(value) ~= "number" or value ~= value then
        return
    end
    local db = F.db
    if type(db.traceStats) ~= "table" then
        db.traceStats = {}
    end
    local s = db.traceStats[kind]
    if type(s) ~= "table" then
        s = { n = 0, total = 0, max = 0 }
        db.traceStats[kind] = s
    end
    s.n, s.total = s.n + 1, s.total + value
    if value > s.max then
        s.max, s.maxAt = value, clock()
    end
    if type(kb) == "number" and kb == kb then
        kb = math.max(0, kb)
        s.kb = (s.kb or 0) + kb
        if kb > (s.maxKb or 0) then
            s.maxKb = kb
        end
    end
end

-- Remembers a slow search among the Log.SLOW_KEEP slowest: `ms`, its key and why it took long.
function Log.slow(ms, key, why)
    if not Log.tracing() then
        return
    end
    local db = F.db
    if type(db.traceSlow) ~= "table" then
        db.traceSlow = {}
    end
    local list = db.traceSlow
    local smallest = list[#list]
    if #list >= Log.SLOW_KEEP and smallest and smallest.ms >= ms then
        return
    end
    local item = F.Util and F.Util.parseKey and F.Util.parseKey(key)
    local name = item and F.Compat and F.Compat.itemInfo(item.id)
    list[#list + 1] = { ms = math.floor(ms + 0.5), key = key, name = name, why = why, at = clock() }
    table.sort(list, function(a, b)
        return a.ms > b.ms
    end)
    while #list > Log.SLOW_KEEP do
        list[#list] = nil
    end
end

function Log.clearTrace()
    if type(F.db) == "table" then
        F.db.trace, F.db.traceStats, F.db.traceSlow = {}, {}, {}
    end
    Log.skipped, Log.phases, Log.jobs, Log.cacheStats = {}, {}, {}, {}
    Log.cpuReset()
    traceLast = nil
end

local function statLine(kind, s)
    local line = string.format(
        "%s: %d times, average %.1f, longest %.1f, total %.0f",
        kind,
        s.n,
        s.n > 0 and s.total / s.n or 0,
        s.max,
        s.total
    )
    if finite(s.kb) then
        line = line .. string.format(", %.0f KB allocated (%.1f a time, most %.0f)", s.kb, s.kb / s.n, s.maxKb or 0)
    end
    return line
end

-- Counts of work (Log.workSince), not times: listed only when asked for by their prefix.
local function workKind(kind)
    return kind:sub(1, 8) == "records." or kind:sub(1, 7) == "packed." or kind:sub(1, 11) == "saleChance."
end

-- The statistics as lines, the kind with the most of `by` first (total time, or "kb"); with
-- `prefix`, only the kinds that start with it; at most `limit`.
function Log.statLines(by, prefix, limit)
    local out = {}
    local stats = type(F.db) == "table" and type(F.db.traceStats) == "table" and F.db.traceStats or {}
    local kinds = {}
    for kind, s in pairs(stats) do
        local wanted = prefix and kind:sub(1, #prefix) == prefix or not prefix and not workKind(kind)
        if wanted and (by ~= "kb" or finite(s.kb)) then
            kinds[#kinds + 1] = kind
        end
    end
    local field = by == "kb" and "kb" or "total"
    table.sort(kinds, function(a, b)
        return (stats[a][field] or 0) > (stats[b][field] or 0)
    end)
    for i, kind in ipairs(kinds) do
        if limit and i > limit then
            break
        end
        out[#out + 1] = statLine(kind, stats[kind])
    end
    return out
end

-- The addon's load as the game measures it: its Lua memory (UpdateAddOnMemoryUsage walks every
-- addon, so only on request or once in Log.LOAD_EVERY seconds in DEV mode) and, where the client
-- has the addon profiler, its time per frame. Fields are nil when the client does not answer.
Log.LOAD_EVERY = 30
local function metric(name, which)
    local P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    if not (P and M and M[which] and P.GetAddOnMetric) then
        return nil
    end
    local ok, v
    if name then
        ok, v = pcall(P.GetAddOnMetric, name, M[which])
    else
        ok, v = pcall(P.GetOverallMetric, M[which])
    end
    if ok and finite(v) then
        return v
    end
end

function Log.load(passive)
    local name = F.addonName or "ForeverFlip"
    -- Read the game's frame rate before the memory refresh, which can stall a frame.
    local r = { fps = F.Compat.frameRate() }
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        local ok, kb = pcall(function()
            if not passive then
                UpdateAddOnMemoryUsage()
            end
            return GetAddOnMemoryUsage(name)
        end)
        r.kb = ok and finite(kb) and kb or nil
    end
    r.lua = Log.kb()
    local P = C_AddOnProfiler
    r.profiler = P and P.IsEnabled and select(2, pcall(P.IsEnabled)) == true or false
    r.recent, r.session, r.peak =
        metric(name, "RecentAverageTime"), metric(name, "SessionAverageTime"), metric(name, "PeakTime")
    r.all = metric(nil, "RecentAverageTime")
    r.over5, r.over10, r.over50, r.over100 =
        metric(name, "CountTimeOver5Ms"),
        metric(name, "CountTimeOver10Ms"),
        metric(name, "CountTimeOver50Ms"),
        metric(name, "CountTimeOver100Ms")
    return r
end

local function loadSummary(r)
    local L = F.Locale.text
    local out = {}
    if r.fps then
        out[#out + 1] = string.format(L("Game frame rate now: %.1f FPS."), r.fps)
    end
    if r.kb then
        out[#out + 1] =
            string.format(L("Forever Flip memory: %.1f MB (all addons' Lua: %.1f MB)."), r.kb / 1024, r.lua / 1024)
    else
        out[#out + 1] = string.format(L("All addons' Lua memory: %.1f MB."), r.lua / 1024)
    end
    local packed = F.Data and F.Data.historyStats
    if packed then
        -- How often item records were read back from their packed strings and packed again.
        out[#out + 1] = string.format(
            L("Item records: %d read back from the saved strings, %d packed again this session."),
            packed.decoded,
            packed.packed
        )
    end
    if r.recent then
        out[#out + 1] = string.format(
            L("Processor: %.2f ms a frame lately (%s of all addons), %.2f this session, longest frame %.0f ms."),
            r.recent,
            r.all and r.all > 0 and string.format("%.0f%%", 100 * r.recent / r.all) or "?",
            r.session or 0,
            r.peak or 0
        )
        out[#out + 1] = string.format(
            L("Frames over 5 / 10 / 50 / 100 ms: %d / %d / %d / %d."),
            r.over5 or 0,
            r.over10 or 0,
            r.over50 or 0,
            r.over100 or 0
        )
    else
        out[#out + 1] = L("The game's addon profiler does not answer in this client: only the times below.")
    end
    return out
end

-- DEV mode, once in Log.LOAD_EVERY seconds: the load into the trace, so a slow moment can be read
-- against how the memory and the time per frame grew.
-- What the time since the last sample went on: each statistic's growth since then (windowBase holds
-- n, total and KB per kind, its tables reused). The frame update is the sum of its parts and the
-- drawn time of an action includes its handler, so both stay out of the lists; kinds in seconds
-- too. Lines: the frames, the kinds by time, by memory, and the records read back, packed and the
-- Sale chance worked out, by whom.
Log.WINDOW_TOP = 6
local windowBase, windowStats
local function windowLines(stats)
    local first = windowBase == nil
    if first or windowStats ~= stats then
        -- The first sample, or the trace was cleared since (a new statistics table): from nothing.
        windowBase, windowStats = {}, stats
    end
    local base = windowBase
    local rows, work = {}, {}
    local frames
    for kind, s in pairs(stats) do
        local b = base[kind]
        if not b then
            b = { 0, 0, 0 }
            base[kind] = b
        end
        if s.n < b[1] then
            b[1], b[2], b[3] = 0, 0, 0 -- the trace was cleared since
        end
        local n, total, kb = s.n - b[1], s.total - b[2], (s.kb or 0) - b[3]
        b[1], b[2], b[3] = s.n, s.total, s.kb or 0
        if not first and n > 0 then
            if kind == "frame.update.ms" then
                frames = { n = n, total = total, kb = kb }
            elseif kind:find("^records%.") or kind:find("^packed%.") or kind:find("^saleChance%.") then
                work[#work + 1] = { kind = kind, total = total }
            elseif kind:sub(-3) == ".ms" and kind ~= "frame.gap.ms" and not kind:find("%.drawn%.ms$") then
                rows[#rows + 1] = { kind = kind:sub(1, -4), n = n, total = total, kb = kb }
            end
        end
    end
    if first then
        return {}
    end
    local function top(field, unit)
        table.sort(rows, function(a, b)
            return a[field] > b[field]
        end)
        local parts = {}
        for i = 1, math.min(Log.WINDOW_TOP, #rows) do
            local r = rows[i]
            if r[field] <= 0 then
                break
            end
            parts[#parts + 1] = string.format("%s %.0f %s (%dx)", r.kind, r[field], unit, r.n)
        end
        return table.concat(parts, ", ")
    end
    local out = {}
    if frames then
        out[#out + 1] = string.format(
            "frames %d, update %.2f ms and %.1f KB a frame",
            frames.n,
            frames.total / frames.n,
            frames.kb / frames.n
        )
    end
    local byTime, byKb = top("total", "ms"), top("kb", "KB")
    if byTime ~= "" then
        out[#out + 1] = "time " .. byTime
    end
    if byKb ~= "" then
        out[#out + 1] = "memory " .. byKb
    end
    if #work > 0 then
        table.sort(work, function(a, b)
            return a.total > b.total
        end)
        local parts = {}
        for i = 1, math.min(Log.WINDOW_TOP * 2, #work) do
            parts[#parts + 1] = string.format("%s %d", work[i].kind, work[i].total)
        end
        out[#out + 1] = "work " .. table.concat(parts, ", ")
    end
    return out
end

-- Updating the game's addon-memory table is synchronous and walks every loaded addon. Defer the
-- refresh while a long local job is active so DEV diagnostics do not add a 150 ms frame hitch to
-- a scan or import. The explicit `trace load` command still refreshes now.
local function loadBusy()
    if F.Raw and F.Raw.importing and F.Raw.importing() then
        return true
    end
    if F.Scan and F.Scan.busy and F.Scan.busy() then
        return true
    end
    return F.Advisor and F.Advisor.housesJob ~= nil or false
end

function Log.sampleLoad(now, background)
    if not Log.dev() or (Log.loadAt and now - Log.loadAt < Log.LOAD_EVERY) then
        return
    end
    if loadBusy() then
        Log.loadDeferred = true
        return
    end
    Log.loadAt, Log.loadDeferred = now, nil
    local started = Log.ms()
    -- Refreshing every addon's memory can freeze the auction window for 150 ms.
    -- The trace command still takes a fresh sample on request.
    local r = Log.load(background and (F.AH.isOpen() or F.Engine.transitioning))
    Log.stat("dev.sampleLoad.ms", Log.ms() - started)
    local grew = Log.lastLoad and r.kb and Log.lastLoad.kb and r.kb - Log.lastLoad.kb
    Log.lastLoad = r
    local packed = F.Data and F.Data.historyStats
    Log.trace(
        "load",
        "memory %s KB (%s), lua %.0f KB, %s ms a frame, peak %s ms%s%s%s",
        r.kb and string.format("%.0f", r.kb) or "?",
        grew and string.format("%+.0f", grew) or "first",
        r.lua,
        r.recent and string.format("%.2f", r.recent) or "?",
        r.peak and string.format("%.0f", r.peak) or "?",
        r.fps and string.format(", game %.1f FPS", r.fps) or "",
        packed
                and string.format(
                    ", records %d read back, %d packed, %d read in place",
                    packed.decoded,
                    packed.packed,
                    packed.inPlace or 0
                )
            or "",
        F.Raw and F.Raw.job and ", shared import running" or ""
    )
    local stats = type(F.db.traceStats) == "table" and F.db.traceStats or {}
    for _, line in ipairs(windowLines(stats)) do
        Log.trace("load.window", "%s", line)
    end
end

local function countKeys(t)
    local n = 0
    if type(t) == "table" then
        for _ in pairs(t) do
            n = n + 1
        end
    end
    return n
end

-- Count weak tables and short-lived readers only on request. Counting them
-- during every lookup would turn a sweep over all prices into a nested walk.
local function cacheSize(name, previous)
    if name == "site" or name == "peer" then
        local slots = name == "site" and F.Deals.siteChanceCache or F.Deals.itemPeerCache
        local count = 0
        for _, prices in pairs(slots) do
            count = count + countKeys(prices)
        end
        return count
    elseif name == "owned" then
        return F.Trade.ownedIndexSize()
    elseif name == "names" then
        return countKeys(F.UI.shownNames)
    elseif name == "row-icons" then
        return F.UI.common.iconCount()
    elseif name == "decoder" then
        return F.Data.scratchSize()
    elseif name == "saleChance" then
        return countKeys(F.Deals.chanceCache)
    end
    return previous
end

local function sessionLines(out, L)
    local scan = F.Scan.job or F.Scan.last
    local backlog = math.max(0, #F.Sniper.backlog - F.Sniper.backlogAt + 1)
    out[#out + 1] = string.format(
        L("Scan groups: %d. Preset groups: %d. Browse rows left: %d. Candidates: %d."),
        countKeys(scan and scan.groups),
        countKeys(scan and scan.profileGroups),
        backlog,
        #F.Sniper.candidates
    )
    local quick, batch = F.Sniper.quick, F.Deals.batch
    local waiting = 0
    if quick and quick.pending then
        for _, versions in pairs(quick.pending) do
            waiting = waiting + countKeys(versions)
        end
    end
    local job = F.Scan.job
    if job and (job.state == "unread" or job.state == "finishing") then
        job = nil -- the rows still in waitLeft have already timed out
    end
    local unresolved = job and (job.waitLeft or 0) or 0
    if job and job.recoverRows then
        unresolved = unresolved + (job.recoverCount or #job.recoverRows) - job.recoverRowAt + 1
    elseif job and job.deferred then
        unresolved = unresolved + #job.deferred
    end
    local missing = batch and batch.missingIDs and #batch.missingIDs or 0
    if batch and batch.resolving then
        local r = batch.resolving
        missing = missing + r.left + r.count - r.cursor + 1
    end
    out[#out + 1] = string.format(
        L("Full scan: %d rows waiting, %d unread items. Quick scan: %d rows waiting. Check all: %d unresolved items."),
        unresolved,
        countKeys(scan and scan.unread),
        waiting,
        missing
    )
    local scans = type(ForeverFlipRaw) == "table" and ForeverFlipRaw.scans
    local count, bytes = 0, 0
    if type(scans) == "table" then
        for _, record in ipairs(scans) do
            if type(record) == "table" and type(record.rows) == "string" then
                count, bytes = count + 1, bytes + #record.rows
            end
        end
    end
    out[#out + 1] = string.format(L("Raw scans: %d (%d bytes)."), count, bytes)
    local shared = type(ForeverFlipShared) == "table" and ForeverFlipShared
    local scanBytes, saleBytes = 0, 0
    if shared and type(shared.scans) == "table" then
        for _, text in pairs(shared.scans) do
            if type(text) == "string" then
                scanBytes = scanBytes + #text
            end
        end
    end
    if shared and type(shared.sales) == "table" then
        for _, text in pairs(shared.sales) do
            if type(text) == "string" then
                saleBytes = saleBytes + #text
            end
        end
    end
    out[#out + 1] = string.format(L("Price packs in memory: %d scan bytes, %d sales bytes."), scanBytes, saleBytes)
    local phases = {}
    for phase in pairs(Log.jobs) do
        phases[#phases + 1] = phase
    end
    table.sort(phases)
    for _, phase in ipairs(phases) do
        local s = Log.jobs[phase]
        out[#out + 1] = string.format(
            L(
                "%s: %d steps, %.1f ms total, %.1f ms longest, %.1f ms over budget, %.1f MiB allocated. All addons' Lua peaked at %.1f MiB."
            ),
            L(phase),
            s.calls,
            s.ms,
            s.slowest,
            s.late,
            s.kb / 1024,
            s.peak / 1024
        )
    end
    if next(Log.skipped) then
        local names = {}
        for name, skipped in pairs(Log.skipped) do
            names[#names + 1] = name .. " " .. skipped
        end
        table.sort(names)
        out[#out + 1] = string.format(L("Idle frames skipped by service: %s."), table.concat(names, ", "))
    end
end

-- Rough 64-bit Lua 5.1 sizes for occupied slots only. Allocator overhead, spare
-- capacity, metatables and the contents of functions/userdata are out of scope.
-- Visit raw keys and values once per root. The temporary stack and set die here.
function Log.estimateBytes(root)
    local seen, stack = {}, {}
    local bytes, tables, strings, longest = 0, 0, 0, 0
    local function visit(value)
        local kind = type(value)
        if (kind ~= "table" and kind ~= "string") or seen[value] then
            return
        end
        seen[value] = true
        if kind == "table" then
            tables = tables + 1
            bytes = bytes + 56
            stack[#stack + 1] = value
        else
            strings = strings + 1
            longest = math.max(longest, #value)
            bytes = bytes + 24 + #value + 1
        end
    end
    visit(root)
    while #stack > 0 do
        local t = stack[#stack]
        stack[#stack] = nil
        local n = 0
        while rawget(t, n + 1) ~= nil do
            n = n + 1
        end
        for key, value in next, t do
            local array = type(key) == "number" and key >= 1 and key <= n and key % 1 == 0
            bytes = bytes + (array and 16 or 40)
            visit(key)
            visit(value)
        end
    end
    return bytes, tables, strings, longest
end

-- The item records each house holds in memory (Data.census): open ones were read back as tables and
-- are most of the addon's memory; packed ones are one string each. With the other large lists.
function Log.memoryLines(deep)
    local L = F.Locale.text
    local out = { L("Item records in memory (open: read back as tables; packed: kept as saved text):") }
    local census = F.Data and F.Data.census and F.Data.census(F.db) or {}
    local bytes = 0
    for _, c in ipairs(census) do
        bytes = bytes + (c.packedBytes or 0)
        out[#out + 1] = "  "
            .. string.format(
                L("%s: %d items, %d open (%d day rows), %d packed, %d with other tables open, %d unread blocks"),
                c.scope,
                c.items,
                c.open,
                c.dayRows,
                c.packedDays,
                c.cold,
                c.chunks
            )
        if (c.unread or 0) > 0 then
            out[#out + 1] = "  " .. string.format(L("Not read yet: %d items."), c.unread)
        end
        if (c.frozen or 0) > 0 then
            out[#out + 1] = "  "
                .. string.format(L("Compressed while unused: %d items, %d bytes."), c.frozen, c.frozenBytes)
        end
        if Log.dev() then
            out[#out + 1] = string.format(
                L(
                    "  Packed bytes: days %d, estimates %d, item fields %d, scans %d, unread blocks %d. Largest string: %d bytes."
                ),
                c.dayBytes,
                c.coldBytes,
                c.warmBytes,
                c.scanBytes,
                c.chunkBytes,
                c.largest
            )
        end
    end
    local job = F.Raw and F.Raw.job
    if job and job.total and job.total > 0 and importPhases[job.phase] then
        out[#out + 1] = string.format(L("%s. Scan %d of %d."), L(importPhases[job.phase]), job.current, job.total)
    end
    out[#out + 1] = string.format(L("Packed history: %d bytes."), bytes)
    out[#out + 1] = string.format(
        L("Deals listed: %d. Sale chance kept for %d items. Item versions: %d open, %d packed. Trace: %d lines."),
        F.Deals and #F.Deals.list or 0,
        countKeys(F.Deals and F.Deals.chanceCache),
        countKeys(type(F.db) == "table" and F.db.itemKeys),
        countKeys(type(F.db) == "table" and F.db.itemKeysZ),
        type(F.db) == "table" and type(F.db.trace) == "table" and #F.db.trace or 0
    )
    local queue = F.AH and F.AH.queueStats and F.AH.queueStats()
    if queue then
        out[#out + 1] = string.format(
            L("Item requests: %d queued, %d in flight, %.0f ms waiting."),
            queue.queued or 0,
            queue.inFlight or 0,
            queue.waitMs or 0
        )
        out[#out + 1] = string.format(
            L("Items queued: %d. Duplicates skipped: %d. Moved to background: %d. Completed: %d. Retried: %d."),
            queue.enqueued or 0,
            queue.deduplicated or 0,
            queue.demoted or 0,
            queue.completed or 0,
            queue.retried or 0
        )
    end
    if Log.dev() and next(Log.cacheStats) then
        local names = {}
        for name in pairs(Log.cacheStats) do
            names[#names + 1] = name
        end
        table.sort(names)
        out[#out + 1] = L("Cache counts for this session. Age is measured at lookup.")
        for _, name in ipairs(names) do
            local c = Log.cacheStats[name]
            c.size = cacheSize(name, c.size)
            local age = c.samples > 0 and string.format(L("%.1f s"), c.lifetime / c.samples) or "-"
            out[#out + 1] = string.format(
                "  " .. L("%s: %d hits, %d misses, %d entries, average age %s"),
                name,
                c.hits,
                c.misses,
                c.size,
                age
            )
        end
    end
    if Log.dev() then
        sessionLines(out, L)
        if deep then
            local function estimate(name, root)
                if type(root) == "table" then
                    out[#out + 1] = string.format(
                        L("%s uses about %d bytes in %d tables and %d strings. Longest string is %d bytes."),
                        name,
                        Log.estimateBytes(root)
                    )
                end
            end
            estimate("ForeverFlipData", F.db)
            estimate("ForeverFlipRaw", ForeverFlipRaw)
            estimate("ForeverFlipShared", ForeverFlipShared)
        end
    end
    return out
end

-- DEV mode: the census in the trace at a moment worth comparing (the shared import's end, logout).
function Log.traceCensus(when)
    if not Log.dev() or not (F.Data and F.Data.census) then
        return
    end
    for _, c in ipairs(F.Data.census(F.db)) do
        Log.trace(
            "census",
            "%s %s: %d items, %d not read, %d open (%d day rows), %d packed, %d with other tables open, %d unread blocks, %d packed bytes",
            when,
            c.scope,
            c.items,
            c.unread,
            c.open,
            c.dayRows,
            c.packedDays,
            c.cold,
            c.chunks,
            c.packedBytes
        )
    end
end

-- The load report: the addon as the game measures it, then its own processes by time and by the
-- memory they allocate. The processes are measured in DEV mode.
function Log.loadLines()
    local L = F.Locale.text
    local out = loadSummary(Log.load())
    if not Log.dev() then
        out[#out + 1] = L("Turn on DEV mode to measure each process.")
    end
    out[#out + 1] = L("Processes by time (ms):")
    for _, line in ipairs(Log.statLines("total", nil, 25)) do
        out[#out + 1] = "  " .. line
    end
    out[#out + 1] = L("Processes by memory allocated:")
    for _, line in ipairs(Log.statLines("kb", nil, 15)) do
        out[#out + 1] = "  " .. line
    end
    out[#out + 1] = L("Item records read back, by process:")
    for _, line in ipairs(Log.statLines("total", "records.", 10)) do
        out[#out + 1] = "  " .. line
    end
    out[#out + 1] = L("Sale chance worked out anew, by process:")
    for _, line in ipairs(Log.statLines("total", "saleChance.", 10)) do
        out[#out + 1] = "  " .. line
    end
    for _, line in ipairs(Log.memoryLines()) do
        out[#out + 1] = line
    end
    return out
end

-- The player's last actions, newest last: the time in the handler and until the window drew it.
function Log.actionLines(count)
    local L = F.Locale.text
    local list = type(F.db) == "table" and type(F.db.trace) == "table" and F.db.trace or {}
    local found = {}
    for i = #list, 1, -1 do
        local line = list[i]
        if
            line:find(" action%.drawn ")
            or line:find(" action ")
            or line:find(" slowaction ")
            or line:find(" ui%.time ")
        then
            found[#found + 1] = line
            if #found >= count then
                break
            end
        end
    end
    local out = { L("Player actions, newest last:") }
    for i = #found, 1, -1 do
        out[#out + 1] = "  " .. found[i]
    end
    out[#out + 1] = L("Slowest actions:")
    for _, line in ipairs(Log.statLines("total", "action.", 15)) do
        out[#out + 1] = "  " .. line
    end
    return out
end

-- Where the processor time of this session went, kept always (not only in DEV mode) because a
-- player reports "high CPU" after the fact: the frame update by part, the events by name, and the
-- frames that took long with what ran in them. Session numbers only, a few table updates a call.
Log.FRAME_MS = 1000 / 60
Log.HEAVY_MS = 33
local ledger, frames, heavy, framePart, frameMs, frameParts = nil, nil, nil, {}, {}, 0
function Log.cpuReset()
    ledger = { part = {}, event = {} }
    frames = { n = 0, total = 0, max = 0, over17 = 0, over33 = 0, over50 = 0, over100 = 0 }
    heavy = {}
    frameParts = 0
end
Log.cpuReset()

function Log.cpuNote(kind, name, ms)
    local list = ledger[kind]
    local e = list[name]
    if not e then
        e = { n = 0, total = 0, max = 0 }
        list[name] = e
    end
    e.n, e.total = e.n + 1, e.total + ms
    if ms > e.max then
        e.max = ms
    end
    if kind == "part" and ms >= 1 and frameParts < 8 then
        frameParts = frameParts + 1
        framePart[frameParts], frameMs[frameParts] = name, ms
    end
end

function Log.frameStart()
    frameParts = 0
end

-- What the player was doing while a heavy frame ran: the job states, as short words.
local function activity()
    local words = {}
    local scan = F.Scan and F.Scan.job
    if scan then
        words[#words + 1] = "scan:" .. tostring(scan.state)
    end
    if F.Deals and F.Deals.batch and F.Deals.batch.active then
        words[#words + 1] = "check-all"
    end
    if F.Sniper and (F.Sniper.quick or F.db and F.db.settings and F.db.settings.sniper) then
        words[#words + 1] = "sniper"
    end
    if F.Raw and F.Raw.job then
        words[#words + 1] = "import"
    end
    local ui = F.UI
    if ui and ui.frame and ui.frame.IsShown and ui.frame:IsShown() then
        words[#words + 1] = "window:" .. tostring(ui.section)
    end
    return #words > 0 and table.concat(words, " ") or "idle"
end

local lastHeavyTrace = 0
-- The whole frame update took `ms`: counted, and when it was long, kept with its parts.
function Log.frameEnd(ms)
    frames.n, frames.total = frames.n + 1, frames.total + ms
    if ms > frames.max then
        frames.max = ms
    end
    if ms < Log.FRAME_MS then
        return
    end
    frames.over17 = frames.over17 + 1
    if ms < Log.HEAVY_MS then
        return
    end
    frames.over33 = frames.over33 + 1
    if ms >= 50 then
        frames.over50 = frames.over50 + 1
    end
    if ms >= 100 then
        frames.over100 = frames.over100 + 1
    end
    local parts = {}
    for i = 1, frameParts do
        parts[i] = string.format("%s %.0f ms", framePart[i], frameMs[i])
    end
    local what = #parts > 0 and table.concat(parts, ", ") or "nothing measured in the frame update"
    local now = clock()
    heavy[#heavy + 1] = { at = now, ms = ms, parts = what, doing = activity() }
    if #heavy > 12 then
        table.remove(heavy, 1)
    end
    -- Saved too, so the answer is there after a reload; one line a second at most.
    if now - lastHeavyTrace >= 1 then
        lastHeavyTrace = now
        Log.trace("heavyframe", "%.0f ms: %s (%s)", ms, what, heavy[#heavy].doing)
    end
end

local function ledgerLines(kind, limit, out, L)
    local names = {}
    for name in pairs(ledger[kind]) do
        names[#names + 1] = name
    end
    table.sort(names, function(a, b)
        return ledger[kind][a].total > ledger[kind][b].total
    end)
    for i, name in ipairs(names) do
        if i > limit then
            break
        end
        local e = ledger[kind][name]
        out[#out + 1] = string.format(
            L("  %s: %d times, %.0f ms in all, %.2f ms a time, longest %.0f ms"),
            name,
            e.n,
            e.total,
            e.total / e.n,
            e.max
        )
    end
    return #names
end

-- The processor report: what the game measures for the addon, what the frame update and the events
-- account for, the busiest parts, the heaviest frames and the other addons' peaks.
function Log.cpuLines()
    local L = F.Locale.text
    local out = {}
    local r = Log.load()
    for _, line in ipairs(loadSummary(r)) do
        out[#out + 1] = line
    end
    if r.session and frames.n > 0 then
        local events = 0
        for _, e in pairs(ledger.event) do
            events = events + e.total
        end
        local measured = (frames.total + events) / frames.n
        out[#out + 1] = string.format(
            L(
                "The game counts %.2f ms a frame for Forever Flip this session; its frame update and events explain %.2f. The rest is clicks, tooltips, window scripts and the game calling back."
            ),
            r.session,
            measured
        )
    end
    out[#out + 1] = string.format(
        L(
            "Frame update: %d frames, %.2f ms on average, longest %.0f ms. Over 17 / 33 / 50 / 100 ms: %d / %d / %d / %d."
        ),
        frames.n,
        frames.n > 0 and frames.total / frames.n or 0,
        frames.max,
        frames.over17,
        frames.over33,
        frames.over50,
        frames.over100
    )
    out[#out + 1] = L("Busiest parts of the frame update (this session):")
    if ledgerLines("part", 14, out, L) == 0 then
        out[#out + 1] = L("  none yet")
    end
    out[#out + 1] = L("Busiest game events:")
    if ledgerLines("event", 8, out, L) == 0 then
        out[#out + 1] = L("  none yet")
    end
    out[#out + 1] = L("Heaviest frames, newest last (what ran in them, and what was going on):")
    if #heavy == 0 then
        out[#out + 1] = L("  none: no frame update took 33 ms or more")
    end
    for _, h in ipairs(heavy) do
        local stamp = date and date("%m-%d %H:%M:%S", h.at) or tostring(h.at)
        out[#out + 1] = string.format("  %s %.0f ms: %s (%s)", stamp, h.ms, h.parts, h.doing)
    end
    for _, which in ipairs({ "PeakTime", "SessionAverageTime" }) do
        local top = F.Compat.topAddons(which, 5)
        if top and #top > 0 then
            local items = {}
            for _, a in ipairs(top) do
                items[#items + 1] = string.format("%s %.1f", a[1], a[2])
            end
            out[#out + 1] = string.format(
                L("Addons by %s (ms): %s"),
                which == "PeakTime" and L("longest frame") or L("average a frame"),
                table.concat(items, ", ")
            )
        end
    end
    return out
end

-- /ff trace [cpu|stats|slow|load|memory|actions|clear|on|off|<lines>]: the answer, as lines for the chat.
function Log.traceCommand(arg)
    local L = F.Locale.text
    local db = F.db
    arg = arg or ""
    if arg == "clear" then
        Log.clearTrace()
        return { L("Trace cleared.") }
    end
    if arg == "on" or arg == "off" then
        Log.setTracing(arg == "on")
        return { arg == "off" and L("Trace off.") or L("Trace on.") }
    end
    if arg == "cpu" then
        return Log.cpuLines()
    end
    if arg == "load" then
        return Log.loadLines()
    end
    if arg == "actions" then
        return Log.actionLines(60)
    end
    if arg == "memory" then
        return Log.memoryLines(true)
    end
    if arg == "dev" then
        Log.setDev(not Log.dev())
        return { db.settings.dev and L("DEV mode on: every action is traced.") or L("DEV mode off.") }
    end
    local out = {}
    if not Log.tracing() then
        out[1] = L("The trace is off, so nothing new is recorded. Type /ff trace on, then repeat what was slow.")
    end
    if arg == "" then
        for _, line in ipairs(Log.cpuLines()) do
            out[#out + 1] = line
        end
    end
    if arg == "stats" or arg == "" then
        out[#out + 1] = L("Times (ms unless the kind says s):")
        for _, line in ipairs(Log.statLines()) do
            out[#out + 1] = "  " .. line
        end
    end
    if arg == "slow" then
        for _, line in ipairs(Log.cpuLines()) do
            out[#out + 1] = line
        end
    end
    if arg == "slow" or arg == "" then
        out[#out + 1] =
            L("Slowest searches (their time includes the wait for the server and the throttle, not processor time):")
        for i, s in ipairs(type(db.traceSlow) == "table" and db.traceSlow or {}) do
            if i > 10 then
                break
            end
            out[#out + 1] = string.format("  %d ms %s %s: %s", s.ms, s.name or "", s.key or "", s.why or "")
        end
    end
    local count = tonumber(arg) or (arg == "" and 20 or 0)
    local list = type(db.trace) == "table" and db.trace or {}
    if count > 0 then
        out[#out + 1] =
            string.format(L("Last %d of %d trace lines (all are in the saved file):"), math.min(count, #list), #list)
        for i = math.max(1, #list - count + 1), #list do
            out[#out + 1] = "  " .. list[i]
        end
    end
    return out
end
