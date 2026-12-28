local F = ForeverFlip
local U, L = F.Util, F.Locale.text
local BUILD = "unmarked"
local simulated = _G.FOREVERFLIP_SIMULATION == true
local Q = {}
F.QA = Q

function Q.registered(event)
    local ok, value = pcall(F.frame.IsEventRegistered, F.frame, event)
    if ok and not U.secret(value) and type(value) == "boolean" then
        return value
    end
end

local session, sinceLogin, before = nil, 0, {}
function Q.startupErrors()
    return session and session.report.errorsBeforeStart or sinceLogin
end

local function say(text)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("FF QA  " .. text)
    end
end

local function keep(list, value, limit)
    if #list == limit then
        table.remove(list, 1)
    end
    list[#list + 1] = value
end

local function stamp()
    return math.floor((GetTime() - session.start) * 1000 + 0.5)
end

-- Chat text, links, sender names and the arguments of a failed call can all occur in a Lua error.
local function diagnostic(message)
    local result = { message = "Lua error", stack = {} }
    if U.secret(message) or type(message) ~= "string" then
        return result
    end
    local text = message:sub(1, 4096)
    for _, kind in ipairs({
        "attempt to index",
        "attempt to call",
        "attempt to perform arithmetic",
        "attempt to compare",
        "bad argument",
        "invalid value",
        "stack overflow",
        "secret value",
        "Script ran too long",
        "assertion failed",
    }) do
        if text:find(kind, 1, true) then
            result.message = kind
            break
        end
    end
    for file, line in text:gsub("\\", "/"):gmatch("ForeverFlip/%w+/([%w_]+%.lua)[%]\"']*:(%d+)") do
        result.stack[#result.stack + 1] = file:sub(1, 48) .. ":" .. line:sub(1, 6)
        if #result.stack == 6 then
            break
        end
    end
    return result
end

local function failure(err)
    local trace = ""
    if debugstack then
        local ok, stack = pcall(debugstack, 2, 8, 0)
        if ok and not U.secret(stack) and type(stack) == "string" then
            trace = stack
        end
    end
    if not U.secret(err) and type(err) == "string" then
        trace = err:sub(1, 1024) .. "\n" .. trace
    end
    return diagnostic(trace)
end

local function logError(source, problem)
    local r = session.report
    r.errorCount = r.errorCount + 1
    problem.atMs, problem.source = stamp(), source
    keep(r.errors, problem, 12)
end

if simulated or BUILD ~= "unmarked" then
    Q.capture = function(err)
        sinceLogin = sinceLogin + 1
        pcall(function()
            if session and F.qaSession then
                logError("engine", diagnostic(err))
            elseif before and #before < 3 then
                before[#before + 1] = diagnostic(err)
            end
        end)
    end
end

local phases = { waiting = 1, reading = 2, recovering = 3, unread = 4, finishing = 5 }
local function watchScan()
    local s, job = session, F.Scan.job
    local state = "idle"
    if job then
        state = phases[job.state] and job.state or "unknown"
    end
    if job == s.job and state == s.phase then
        return
    end
    local backwards = job and job == s.job and phases[state] and phases[s.phase] and phases[state] < phases[s.phase]
    local row = { atMs = stamp(), from = s.phase or "unobserved", to = state, newJob = job ~= nil and job ~= s.job }
    if backwards or state == "unknown" then
        row.status = "FAIL"
        row.expected = "known phase, no reversal within one job"
        s.report.invariantFailures = s.report.invariantFailures + 1
    end
    keep(s.report.transitions, row, 32)
    s.phase, s.job = state, job
end

local function event(name, elapsed, first)
    local r = session.report
    local stat = r.handlers[name]
    if not stat then
        stat = { count = 0, totalMs = 0, maxMs = 0 }
        r.handlers[name] = stat
    end
    elapsed = math.max(0, elapsed)
    stat.count, stat.totalMs, stat.maxMs = stat.count + 1, stat.totalMs + elapsed, math.max(elapsed, stat.maxMs)
    if name == "CHAT_MSG_ADDON" and not U.secret(first) and first == F.Share.PREFIX then
        r.messages.received = r.messages.received + 1
    elseif
        (name == "ADDON_ACTION_BLOCKED" or name == "ADDON_ACTION_FORBIDDEN")
        and not U.secret(first)
        and first == "ForeverFlip"
    then
        r.blockedActions = r.blockedActions + 1
    end
    local last = r.events[#r.events]
    if last and last.event == name then
        last.count, last.endMs = last.count + 1, stamp()
    else
        keep(r.events, { event = name, atMs = stamp(), count = 1 }, 48)
    end
    watchScan()
end

local function sample()
    local r = session.report
    local load = F.Log.load(true)
    local row = { atMs = stamp(), fps = load.fps, profiler = load.profiler, cachedAddonKiB = load.kb }
    if collectgarbage then
        row.luaKiB = load.lua
        r.firstLuaKiB = r.firstLuaKiB or load.lua
        r.luaDeltaKiB = load.lua - r.firstLuaKiB
        local last = r.samples[#r.samples]
        r.risingSamples = last and last.luaKiB and last.luaKiB < load.lua and r.risingSamples + 1 or 0
        if r.risingSamples >= 3 then
            r.growthObserved = true
        end
    end
    if load.profiler then
        row.recentMs, row.peakMs = load.recent, load.peak
    end
    if issecurevariable then
        row.tainted = F.Engine.tainted()
    end
    keep(r.samples, row, 32)
    session.nextSample = GetTime() + 30
end

local function stress(add)
    for _, count in ipairs({ 256, 2048, 8192 }) do
        local done, net, reference = 0, 0, 0
        add("stress", "stress.lots-" .. count, 0, function()
            local start = F.Log.ms()
            for i = done + 1, math.min(done + 128, count) do
                local unit, quantity = 1 + (i * 37) % 10000, 1 + i % 26
                net = net + F.Market.net(unit, quantity, 0.05)
                reference = reference + math.ceil(unit * quantity * 19 / 20)
                done = i
                if i % 16 == 0 and F.Log.ms() - start >= 1 then
                    break
                end
            end
            return net - reference, nil, done < count, done, count
        end)
    end
end

local function finish(state)
    local s = session
    s.report.run.state, s.report.run.endMs = state, stamp()
    s.queue = nil
    say(string.format(L("%d of %d checks complete. Use /ff qa results."), s.report.run.done, #s.report.run.tests))
end

local unavailable = {
    ["event-query-unavailable"] = true,
    ["build-unavailable"] = true,
    ["addon-messages-unavailable"] = true,
    ["codec-unavailable"] = true,
}

local function step()
    local s, run = session, session.report.run
    local index = run.done + 1
    local test = run.tests[index]
    local start = F.Log.ms()
    local ok, actual, reason, more, rows, goal = xpcall(s.queue[index], failure)
    local elapsed = math.max(0, F.Log.ms() - start)
    test.totalMs = test.totalMs + elapsed
    test.peakMs = math.max(test.peakMs, elapsed)
    if ok and test.category == "stress" then
        test.rows, test.goal = rows, goal
        if more then
            return
        end
    end
    if not ok then
        local problem = type(actual) == "table" and actual or { message = "Lua error" }
        logError(test.id, problem)
        test.actual, test.error, test.status = "exception", problem.message, "FAIL"
    elseif U.secret(actual) then
        test.actual, test.status = "restricted", "BLOCKED"
    else
        -- A broken probe may return a saved table, a player name or a cyclic object.
        if type(actual) == "boolean" or U.finite(actual) then
            test.actual = actual
        else
            test.actual = type(actual)
        end
        if not U.secret(reason) and unavailable[reason] then
            test.reason = reason
        end
        test.status = test.reason and "BLOCKED" or actual == test.expected and "PASS" or "FAIL"
    end
    run.done = index
    if index == #s.queue then
        finish("complete")
    end
end

local function tick(elapsed, updateMs)
    local s = session
    local frames = s.report.frames
    frames.count = frames.count + 1
    frames.worstMs = math.max(frames.worstMs, elapsed * 1000)
    if updateMs then
        frames.maxEngineMs = math.max(frames.maxEngineMs or 0, updateMs)
        frames.engineMs = (frames.engineMs or 0) + updateMs
    end
    if elapsed > 0.05 then
        frames.over50Ms = frames.over50Ms + 1
    end
    if F.Engine.dirty then
        s.dirtySince = s.dirtySince or GetTime()
    elseif s.dirtySince then
        frames.maxRedrawWaitMs = math.max(frames.maxRedrawWaitMs, (GetTime() - s.dirtySince) * 1000)
        s.dirtySince = nil
    end
    watchScan()
    local combat = F.Compat.combatLockdown()
    if combat == nil then
        frames.unknownCombat = (frames.unknownCombat or 0) + 1
    end
    if combat then
        frames.inCombat = frames.inCombat + 1
    else
        if GetTime() >= s.nextSample then
            sample()
        end
        if s.queue then
            step()
        end
    end
end

local function safe(callback)
    return function(...)
        local ok, err = pcall(callback, ...)
        if not ok then
            F.qaSession = nil
            session.job, session.queue = nil, nil
            session.report.monitor = "FAIL"
            if session.report.run and session.report.run.state == "running" then
                session.report.run.state = "interrupted"
            end
            logError("monitor", diagnostic(err))
            say(L("QA stopped after an error. Use /ff qa errors."))
        end
    end
end

local function start()
    local version, build, interface
    if GetBuildInfo then
        local ok, v, b, _, i = pcall(GetBuildInfo)
        if ok and not (U.secret(v) or U.secret(b) or U.secret(i)) then
            version, build, interface = v, b, i
        end
    end
    local r = {
        schema = "foreverflip.qa.1",
        origin = simulated and "simulated" or "client-reported",
        addon = F.version,
        sourceBuild = BUILD,
        client = version,
        clientBuild = build,
        interface = interface,
        locale = GetLocale and GetLocale(),
        language = F.Locale.current,
        layout = F.UI.loadedInterface,
        started = time(),
        preciseTimer = debugprofilestop ~= nil,
        monitor = "active",
        manual = "REQUIRES IN-GAME VALIDATION",
        errorsBeforeStart = sinceLogin,
        startup = before or {},
        errors = {},
        errorCount = 0,
        events = {},
        handlers = {},
        transitions = {},
        samples = {},
        risingSamples = 0,
        messages = { received = 0, sent = 0, wait = 0, failed = 0 },
        frames = { count = 0, worstMs = 0, over50Ms = 0, maxRedrawWaitMs = 0, inCombat = 0 },
        blockedActions = 0,
        invariantFailures = 0,
    }
    before = nil
    session = { start = GetTime(), report = r, nextSample = 0 }
    F.qaSession = {
        event = safe(event),
        tick = safe(tick),
        sent = safe(function(outcome)
            r.messages[outcome] = r.messages[outcome] + 1
        end),
    }
    watchScan()
end

local function launch(which)
    local tests, queue = {}, {}
    local function add(category, id, expected, fn)
        if which == category or which == id or which == "all" and category ~= "stress" then
            tests[#tests + 1] =
                { id = id, category = category, expected = expected, status = "NOT RUN", totalMs = 0, peakMs = 0 }
            queue[#queue + 1] = fn
        end
    end
    Q.cases(add)
    stress(add)
    if #queue == 0 then
        return false
    end
    session.queue = queue
    session.report.run =
        { command = "/ff qa run " .. which, state = "running", startMs = stamp(), done = 0, tests = tests }
    return true
end

-- Only the bounded report goes through here. Empty lists must remain arrays, even without the client codec.
local arrays = {
    startup = true,
    events = true,
    transitions = true,
    samples = true,
    errors = true,
    tests = true,
    stack = true,
    tainted = true,
}
local function json(value, field)
    if type(value) == "string" then
        local text = value:gsub('[%z\1-\31"\\]', function(c)
            return string.format("\\u%04x", string.byte(c))
        end)
        return '"' .. text .. '"'
    elseif type(value) == "boolean" or U.finite(value) then
        return tostring(value)
    elseif type(value) ~= "table" then
        return "null"
    end
    local out = {}
    if arrays[field] then
        for i, item in ipairs(value) do
            out[i] = json(item)
        end
        return "[" .. table.concat(out, ",\n") .. "]"
    end
    for key, item in pairs(value) do
        out[#out + 1] = json(key) .. ":" .. json(item, key)
    end
    table.sort(out)
    return "{" .. table.concat(out, (not field or field == "handlers") and ",\n" or ",") .. "}"
end

local function status(r)
    if r.errorCount > 0 or r.invariantFailures > 0 or r.monitor == "FAIL" then
        return "FAIL"
    end
    if not r.run then
        return "NOT RUN"
    end
    local state = r.run.state == "complete" and "PASS" or "NOT RUN"
    if r.blockedActions > 0 and state == "PASS" then
        state = "BLOCKED"
    end
    for _, test in ipairs(r.run.tests) do
        if test.status == "FAIL" then
            return "FAIL"
        elseif test.status == "BLOCKED" and state == "PASS" then
            state = "BLOCKED"
        end
    end
    return state
end

local function show(arg)
    local r = session.report
    r.durationMs, r.automated = stamp(), status(r)
    local result
    if arg == "metrics" then
        result = {
            frames = r.frames,
            handlers = r.handlers,
            samples = r.samples,
            luaDeltaKiB = r.luaDeltaKiB,
            growthObserved = r.growthObserved,
            messages = r.messages,
        }
    elseif arg == "results" then
        result = { run = r.run, automated = r.automated, transitions = r.transitions }
    elseif arg == "errors" then
        result = {
            errors = r.errors,
            startup = r.startup,
            errorsBeforeStart = r.errorsBeforeStart,
            blockedActions = r.blockedActions,
            invariantFailures = r.invariantFailures,
        }
    elseif arg == "export" then
        result = r
    else
        return false
    end
    if F.Compat.combatLockdown() then
        say(L("Open the QA report after combat."))
    elseif F.UI.exportFrame and F.UI.exportFrame:IsShown() and rawget(F.UI.exportFrame, "onImport") then
        say(L("Close the import window first."))
    else
        session.title, session.text = L("QA report. Press Ctrl+A, then Ctrl+C to copy."), json(result)
        F.UI.showText(session.title, session.text)
    end
    return true
end

local function command(arg)
    if not Q.capture then
        say(L("QA needs a developer build."))
        return
    end
    local which = arg:match("^run%s+([%w%.%-]+)$")
    if arg == "off" then
        local old, w = session, F.UI.exportFrame
        F.qaSession, session = nil, nil
        if
            old
            and old.text
            and w
            and not rawget(w, "onImport")
            and w.title:GetText() == old.title
            and w.box:GetText() == old.text
        then
            w.box:SetText("")
            w:Hide()
        end
        say(L("QA off. The session report was cleared."))
        return
    elseif arg == "on" and not session then
        start()
    elseif not session then
        say(L("Start a developer session with /ff qa on."))
        return
    elseif arg == "cancel" and session.queue then
        finish("cancelled")
        return
    elseif which and not session.queue and F.qaSession then
        if not launch(which) then
            say(L("Unknown QA check. Use /ff qa help."))
            return
        end
    elseif show(arg) then
        return
    elseif arg ~= "status" and arg ~= "on" and not which then
        say(L("/ff qa run all | smoke | contracts | data | regression | transfer | stress | <id>"))
        say(L("/ff qa status | cancel | results | errors | metrics | export | off"))
        return
    end
    local run = session.report.run
    if run then
        local test = session.queue and run.tests[run.done + 1]
        local progress = test and test.id or status(session.report)
        if test and test.rows then
            progress = progress .. " " .. test.rows .. "/" .. test.goal
        end
        say(string.format(L("%d of %d checks complete. %s"), run.done, #run.tests, progress))
    else
        say(L("QA is recording. Use /ff qa run all or /ff qa help."))
    end
    if session.queue and F.Compat.combatLockdown() then
        say(L("QA checks pause in combat."))
    end
end

function Q.command(arg)
    local ok, problem = xpcall(function()
        command(arg)
    end, failure)
    if not ok then
        if session then
            logError("command", type(problem) == "table" and problem or { message = "Lua error" })
        end
        say(L("QA command failed. Use /ff qa errors."))
    end
end
