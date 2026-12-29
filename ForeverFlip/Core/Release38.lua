-- Data exchanged with Forever Flip 0x38 (3.8.0). No forecast is calculated
-- here. Older journal entries stay intact for a player who goes back.
local F = ForeverFlip
local R = {}
F.Release38 = R

local names = { allMinSure = "allMinSaleChance", resetMinSure = "resetMinSaleChance" }
local upgraded = setmetatable({}, { __mode = "k" })

function R.setting(key)
    return names[key] or key
end

-- Switches of 0x38 for work that takes a click now, and what the player is told who had one on.
R.GONE = {
    {
        "autoScan",
        "Repeat full scans is gone, because a full scan starts only with a click now. Press Full scan when you want one.",
    },
    {
        "autoVerify",
        "Check deals automatically is gone. Select a deal or press Check all, and Forever Flip checks its price.",
    },
    {
        "rawScans",
        "Keep scans for Forever Flip Sync is gone. To share a full scan, press Send my scan to the community in Settings, Scanning.",
    },
    {
        "shareAuto",
        "Send my scans to the guild is gone. After a full scan press Guild in Settings, Scanning.",
    },
}

-- Up to 0x39b1 every file has the first and the third switch, on or off, and no version since keeps
-- them, so a file with either is opened here for the first time. Returns what was on, or nil.
function R.takeSwitches(s)
    if s.autoScan == nil and s.rawScans == nil then
        return nil
    end
    local on
    for _, switch in ipairs(R.GONE) do
        if s[switch[1]] == true then
            on = on or {}
            on[switch[1]] = true
        end
    end
    s.autoScan, s.rawScans = nil, nil
    return on
end

local function translate(t, saving)
    if type(t) ~= "table" then
        return false
    end
    local found = false
    for old, current in pairs(names) do
        if saving then
            t[old] = t[current]
        elseif t[old] ~= nil then
            -- A player may have changed these values after going back to 0x38.
            t[current], t[old], found = t[old], nil, true
        end
    end
    return found
end

local function settings(s, saving)
    local found = translate(s, saving)
    found = translate(s.settingsUnits, saving) or found
    for _, key in pairs(F.Rules.SLOT_KEYS) do
        local profile = s[key]
        if type(profile) == "table" then
            found = translate(profile, saving) or found
            found = translate(profile.units, saving) or found
        end
    end
    return found
end

-- Only an existing 0x38 profile needs old keys at logout. A new profile
-- never writes them. Read before the defaults fill in missing keys.
function R.open(db)
    if settings(db.settings, false) then
        upgraded[db] = true
    end
end

function R.save(db)
    if upgraded[db] then
        settings(db.settings, true)
    end
end

-- The similarly named sales counter is a quantity of partial purchases,
-- never a percentage. Decode it lazily, only when its item is opened.
function R.sales(s)
    if type(s) == "table" and s.sure ~= nil then
        if s.confirmedUnits == nil then
            s.confirmedUnits = s.sure
        end
        s.sure = nil
    end
    return s
end

function R.counterKey()
    return upgraded[F.db] and "sure" or "confirmedUnits"
end

function R.clearDeal(route)
    route.sure, route.evSure, route.guessedSure, route.wholeSure = nil, nil, nil, nil
    route.sureLow, route.sureHigh = nil, nil
end

-- A 0x38 feed includes a probability for one unit over 48 hours. Validate
-- its wire representation, then return only the rate and hours watched.
R.forecastTag = "fc"
function R.readRate(text, pos, decode)
    local rate, chance, tenths, finish = text:match("^fc%.([0-9A-Za-z]+)%.([0-9A-Za-z]+)%.([0-9A-Za-z]+)()", pos)
    if finish and #chance <= 4 then
        local value = decode(chance)
        if F.Util.finite(value) and value >= 0 and value <= 1e6 then
            return rate, tenths, finish
        end
    end
end
