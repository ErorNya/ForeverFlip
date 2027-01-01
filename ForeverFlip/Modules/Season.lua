-- Winter: what the addon does differently from 25 December to 4 January. The coin wears snow, holiday
-- goods are to be sold and not bought to resell, and the closing year can be looked back at.
local F = ForeverFlip
local U = F.Util
local S = {}
F.Season = S

-- Goods only Winter Veil's quests and cooks ask for: on 8 and 9 December 2026, before the event,
-- nobody traded them. Small Egg and Snowball sell all year, so they are not here.
S.GOODS = {
    [17194] = true, -- Holiday Spices
    [17196] = true, -- Holiday Spirits
    [17197] = true, -- Gingerbread Cookie
    [17198] = true, -- Egg Nog
}

-- The local calendar day as month and day in one number: 1225 is 25 December.
local function today(now)
    local t = date("*t", now or F.Engine.clock())
    return t.month * 100 + t.day, t.year
end

function S.on(now)
    local day = today(now)
    return day >= 1225 or day <= 104
end

-- The coin's snow and the greeting; the player can turn them off (Settings, Interface).
function S.look(now)
    return S.on(now) and not (F.db and F.db.settings.winterLook == false)
end

-- Winter Veil ends on 2 January and a resale is planned two days ahead, so from 31 December the goods
-- are no resale. Until 4 January the last day's sales still show the event's buyers.
function S.resaleOff(id, now)
    if not S.GOODS[id] then
        return false
    end
    local day = today(now)
    return day >= 1231 or day <= 104
end

-- Stock bought to resell waits for a better price (Trade.boughtWay). Holiday goods have none to wait for once
-- their last buyers are two days from leaving, and none again before the next December.
function S.resaleOver(id, now)
    if not S.GOODS[id] then
        return false
    end
    local day = today(now)
    return day >= 1231 or day < 1201
end

-- The words of the season for the minimap button, the same as in Sync's window.
function S.greeting(now)
    if not S.look(now) then
        return nil
    end
    return today(now) >= 1225 and "Happy Winter Veil" or "Happy New Year"
end

-- The warning in the goods' tooltip, until the event's last day.
function S.lastDays(id, now)
    local day = today(now)
    return S.GOODS[id] == true and (day >= 1225 or day <= 102)
end

-- Held goods to sell while there are buyers.
function S.sellNow(id, now)
    return S.GOODS[id] == true and S.on(now)
end

-- True once a year, for the first sale of 25 December.
function S.firstSale(now)
    local day, year = today(now)
    if day ~= 1225 or not S.look(now) or F.db.winterSale == year then
        return false
    end
    F.db.winterSale = year
    return true
end

-- The first release came out in November 2026, so the 60 days of daily records and the totals of each
-- item hold all of that year. For a later year they would not: the daily records are too short and the
-- totals carry no date.
S.YEAR = 2026

-- The closing year of every character on this realm: { year, profit, sales, days (with a
-- sale), best = { day, profit }, item = { key, name, profit } }. Nil outside the season.
function S.closing(now)
    local day, year = today(now)
    year = day <= 104 and year - 1 or year
    return S.on(now) and year == S.YEAR and year or nil
end

-- Once, at the first login from 1 to 4 January: what the closing year brought. Nil when there is nothing
-- to be glad of.
function S.newYear(now)
    local year = S.closing(now)
    if not year or today(now) > 104 or not S.look(now) or F.db.winterYear == year then
        return nil
    end
    local y = S.year(now)
    if y.profit <= 0 or y.sales == 0 then
        return nil
    end
    F.db.winterYear = year
    return string.format(
        F.Locale.text("Happy New Year. In %d your sales (%d) brought %s profit. Analytics has the best day and item."),
        year,
        y.sales,
        U.money(y.profit)
    )
end

-- The journal is full and drops its entry `e`. S.year takes January's profits off the items' totals, so
-- what January earned is kept with the item once its entry is gone.
function S.dropped(char, e)
    local s = e.key and char.stats[e.key]
    if s and U.finite(e.profit) and S.closing(e.at) and date("*t", e.at).year > S.YEAR then
        s.january = (s.january or 0) + e.profit
    end
end

function S.year(now)
    local year = S.closing(now)
    if not year then
        return nil
    end
    local r = { year = year, profit = 0, sales = 0, days = 0 }
    local byDay, soldOn, byItem = {}, {}, {}
    for _, who in ipairs(F.Analytics.characters(true)) do
        local c = who.data
        for d, t in pairs(F.Data.readDaily(c)) do
            -- A day's number times 86400 names the player's own date in UTC (Util.localDay).
            if date("!*t", d * 86400).year == year then
                byDay[d] = (byDay[d] or 0) + (t.profit or 0)
                r.profit, r.sales = r.profit + (t.profit or 0), r.sales + (t.sales or 0)
                if (t.sales or 0) > 0 and not soldOn[d] then
                    soldOn[d], r.days = true, r.days + 1
                end
            end
        end
        for key, s in pairs(c.stats or {}) do
            if U.finite(s.profit) then
                local item = byItem[key] or { key = key, name = s.name, profit = 0 }
                item.profit, byItem[key] = item.profit + s.profit - (s.january or 0), item
            end
        end
        -- The totals of an item go on into January: what the journal has from there is taken off.
        for _, e in ipairs(c.journal or {}) do
            local item = e.key and byItem[e.key]
            if item and U.finite(e.profit) and date("*t", e.at or 0).year > year then
                item.profit = item.profit - e.profit
            end
        end
    end
    for d, profit in pairs(byDay) do
        if profit > 0 and (not r.best or profit > r.best.profit or profit == r.best.profit and d < r.best.day) then
            r.best = { day = d, profit = profit }
        end
    end
    for key, item in pairs(byItem) do
        local best = r.item
        if
            item.profit > 0
            and (not best or item.profit > best.profit or item.profit == best.profit and key < best.key)
        then
            r.item = item
        end
    end
    return r
end
