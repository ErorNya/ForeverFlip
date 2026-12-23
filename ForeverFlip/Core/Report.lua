-- The bug report: one block of text to copy into a message, with what a fix usually needs. English
-- only (it is read by the developer), never a character's name, and short enough for a chat post.
local F = ForeverFlip
local U = F.Util
local R = {}
F.Report = R

R.MAX = 1900

-- The character's own name (WoW Forever adds a surname) and the account folder of a Lua error's path
-- stay out.
local function private(text)
    text = tostring(text):gsub("Account[/\\][^/\\]+[/\\]", "Account/…/")
    local first, last
    if UnitName then
        first, last = UnitName("player")
    end
    -- The longer one first: a first name inside the surname would leave the rest of it.
    if type(first) == "string" and type(last) == "string" and #last > #first then
        first, last = last, first
    end
    for i = 1, 2 do
        local name = i == 1 and first or i == 2 and last
        if type(name) == "string" and #name > 1 then
            text = text:gsub((name:gsub("%W", "%%%0")), "(me)")
        end
    end
    return text
end

local function clip(text, limit)
    text = private(text):gsub("[\r\n]+", " / ")
    if #text <= limit then
        return text
    end
    -- Never in the middle of a UTF-8 character.
    local cut = limit
    while cut > 0 and (text:byte(cut + 1) or 0) >= 128 and text:byte(cut + 1) < 192 do
        cut = cut - 1
    end
    return text:sub(1, cut) .. "…"
end

local function changedSettings()
    local out = {}
    for key, value in pairs(F.db.settings) do
        local default = F.Data.DEFAULTS[key]
        local plain = type(value) ~= "table" and type(value) ~= "string"
        if key == "language" or plain and value ~= default then
            out[#out + 1] = key .. "=" .. tostring(value)
        end
    end
    table.sort(out)
    return table.concat(out, ", ")
end

-- Where Forever Flip's window is. Changed settings leaves out tables, and a window left past the
-- screen's edge looked like an auction house that never opened, with nothing in the report to say so.
function R.windowLine()
    local W = F.UI and F.UI.win
    local win = W and W.frame
    if not win then
        return "Window: not made yet"
    end
    local s = F.db.settings
    local function n(v)
        return U.finite(v) and string.format("%.0f", v) or "?"
    end
    local saved = type(s.windowPos) == "table"
            and string.format("%s %s %s", tostring(s.windowPos[1]), n(s.windowPos[3]), n(s.windowPos[4]))
        or "default"
    local state = win:IsShown() and "shown" or W.veiled and "hidden by the setup" or "hidden"
    local welcome = F.UI.welcomeFrame
    if welcome and welcome:IsShown() then
        state = state .. ", setup open"
    end
    local scale = win:GetEffectiveScale()
    return string.format(
        "Window: %s, page %s, mode %s, left %s top %s, scale %s, screen %sx%s, saved %s, edge dock %s",
        state,
        tostring(W.view),
        tostring(s.mode),
        n(win:GetLeft()),
        n(win:GetTop()),
        U.finite(scale) and string.format("%.2f", scale) or "?",
        n(UIParent and UIParent:GetWidth()),
        n(UIParent and UIParent:GetHeight()),
        saved,
        s.windowEdgeDock ~= false and "on" or "off"
    )
end

-- The error event carries no auction ID. Report observations, never a presumed cause.
function R.postRestriction(L)
    local r = F.Trade.lastPostRestriction
    if not r then
        return
    end
    L = L or function(s)
        return s
    end
    local function flag(value)
        return value == nil and "?" or value and L("On") or L("Off")
    end
    return string.format(
        L("HasRestriction %s while posting. Combat lockdown (send/reply) %s/%s, client restriction %s/%s."),
        U.stamp(r.at),
        flag(r.sendLockdown),
        flag(r.replyLockdown),
        r.sendChecked and L("none") or "?",
        r.restriction or r.replyChecked and L("none") or "?"
    )
end

-- "x12 in 3 sessions since 21 Dec 14:05": how often a kept error came, once it came more than once.
local function howOften(e)
    local n, sessions = tonumber(e.n) or 1, tonumber(e.sessions) or 1
    if n < 2 then
        return ""
    end
    return string.format(" x%d%s since %s", n, sessions > 1 and " in " .. sessions .. " sessions" or "", U.stamp(e.at))
end

-- An error raised in a click of the addon's own buttons goes to the game, not to Engine.report. With
-- BugGrabber installed it keeps those: the latest that name this addon and are not listed yet. Its
-- list of local variables can hold names of characters, so only the message and the stack's place.
function R.grabbed(limit)
    local out = {}
    local grabber = BugGrabber
    if type(grabber) ~= "table" or type(grabber.GetDB) ~= "function" then
        return out
    end
    local ok, list = pcall(grabber.GetDB, grabber)
    if not ok or type(list) ~= "table" then
        return out
    end
    local own = {}
    for _, e in ipairs(type(F.db.errors) == "table" and F.db.errors or {}) do
        own[#own + 1] = tostring(e.message)
    end
    for i = #list, 1, -1 do
        local e = list[i]
        local message = type(e) == "table" and type(e.message) == "string" and not U.secret(e.message) and e.message
        local stack = message and type(e.stack) == "string" and not U.secret(e.stack) and e.stack or ""
        local place = stack:match("(ForeverFlip/[%w_/]+%.lua[^\n]*)")
        if message and (message:find("ForeverFlip/", 1, true) or place) then
            local known = false
            for _, text in ipairs(own) do
                known = known or text:find(message, 1, true) ~= nil
            end
            if not known then
                out[#out + 1] = {
                    at = U.finite(e.time) and e.time or nil,
                    n = tonumber(e.counter) or 1,
                    message = message .. (place and " | " .. place or ""),
                }
                if #out >= limit then
                    break
                end
            end
        end
    end
    return out
end

-- The sections in the order they matter: what does not fit is cut from the end.
function R.text()
    local lines = {}
    local function add(line)
        lines[#lines + 1] = line
    end
    local version, build, _, interface = "?", "?", nil, "?"
    if GetBuildInfo then
        version, build, _, interface = GetBuildInfo()
    end
    add(
        string.format(
            "Forever Flip %s, game %s.%s (%s), %s",
            F.version,
            version,
            build,
            tostring(interface),
            GetLocale()
        )
    )
    add("Auction house: " .. F.Engine.scope())
    local restriction = R.postRestriction()
    if restriction then
        add(restriction)
    end
    local last = F.Scan.last
    add(
        last and string.format("Last full scan: %s, %d auctions", U.stamp(last.at), last.total or 0)
            or "Last full scan: none"
    )
    add("Changed settings: " .. clip(changedSettings(), 300))
    add(clip(R.windowLine(), 220))
    add("Other add-ons: " .. clip(table.concat(F.Compat.loadedAddons(), ", "), 250))
    local errors = type(F.db.errors) == "table" and F.db.errors or {}
    add(#errors == 0 and "Errors: none" or "Errors:")
    for i = 1, math.min(3, #errors) do
        local e = errors[i]
        add(
            string.format(
                "  %s %s%s %s",
                U.stamp(e.last or e.at),
                tostring(e.version),
                howOften(e),
                clip(e.message, 200)
            )
        )
    end
    if F.Engine.errorsSkipped then
        add(string.format("  and %d more, too many in one minute to keep", F.Engine.errorsSkipped))
    end
    for _, e in ipairs(R.grabbed(2)) do
        add(string.format("  BugGrabber %s x%d %s", e.at and U.stamp(e.at) or "?", e.n, clip(e.message, 200)))
    end
    for i, b in ipairs(type(F.db.blockedActions) == "table" and F.db.blockedActions or {}) do
        if i > 2 then
            break
        end
        add(clip(string.format("Blocked: %s %s %s", tostring(b.event), tostring(b.func), tostring(b.doing)), 120))
    end
    for i, e in ipairs(F.db.scanLog or {}) do
        if i > 3 then
            break
        end
        add(string.format("Scan %s: %s, %d", U.stamp(e.at), tostring(e.outcome), e.count or 0))
    end
    local requests = {}
    for i = 1, math.min(8, #F.AH.requestLog) do
        local r = F.AH.requestLog[i]
        requests[#requests + 1] = string.format("%s(%s) %ds", r.name, r.by, U.finite(r.at) and F.Engine.clock() - r.at)
    end
    if #requests > 0 then
        add("Auction requests, newest first: " .. table.concat(requests, ", "))
    end
    local history = F.Log.history
    if #history > 0 then
        add("Messages, newest first:")
        for i = #history, math.max(1, #history - 9), -1 do
            add("  " .. clip(history[i].text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), 120))
        end
    end
    local out, size = {}, 0
    for _, line in ipairs(lines) do
        if size + #line + 1 > R.MAX then
            break
        end
        out[#out + 1], size = line, size + #line + 1
    end
    return table.concat(out, "\n")
end
