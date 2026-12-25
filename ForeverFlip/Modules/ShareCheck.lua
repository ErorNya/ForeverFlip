-- /ff client: whether the game delivers what a scan is sent in (ShareSections.lua). The tests only play the
-- server, so this client whispers to itself, through the queue and at the pace of a scan.
local F = ForeverFlip
local S = F.Share

local COUNT = 30
local WAIT = 40 -- seconds until a whisper that is not back counts as lost

-- Whisper number `n`: 255 bytes, the most a message holds. All values but 0 are among those of any two.
local function sample(n)
    local bytes = {}
    for i = 1, 251 do
        bytes[i] = string.char((n * 7 + i) % 255 + 1)
    end
    return string.format("!T%02d", n) .. table.concat(bytes)
end

local function finish(check)
    if S.checking == check then
        S.checking = nil
        check.slow = GetTime() < (S.slowUntil or 0)
        check.done(check)
    end
end

-- Calls done({ sent, came, whole, seconds, known, answered, slow }) when every whisper is back or the wait is
-- over. False when this client sends none, or is being checked already.
function S.checkWhispers(done)
    if S.checking or not S.canSend() then
        return false
    end
    local check = { sent = COUNT, came = 0, whole = 0, seconds = 0, start = GetTime(), done = done }
    S.checking = check
    for n = COUNT, 1, -1 do
        S.whisperFirst(F.Engine.characterName(), sample(n))
    end
    S.later(WAIT, function()
        finish(check)
    end)
    return true
end

function S.onCheck(text, sender)
    local check, n = S.checking, tonumber(text:sub(3, 4))
    if not check or not n then
        return
    end
    if n == 0 then
        check.answered = true
    else
        check.came = check.came + 1
        check.whole = check.whole + (text == sample(n) and 1 or 0)
        check.seconds = GetTime() - check.start
        if check.came == 1 then
            -- A reader answers the name its message came from.
            check.known = S.isSelf(sender)
            S.whisperFirst(sender, sample(0))
        end
    end
    if check.answered and check.came >= check.sent then
        finish(check)
    end
end
