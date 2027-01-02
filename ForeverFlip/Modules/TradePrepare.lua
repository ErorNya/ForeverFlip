-- The ways to sell what is in the bags, worked out over the frames before Advisor > Plan or My items is drawn.
-- With 80 kinds of items that is four fifths of a redraw of Plan, and the game waited 30 ms for it in one frame.
-- Adds to F.Trade and loads after TradeVendor.lua.
local F = ForeverFlip
local U = F.Util
local T = F.Trade
local bagCounts = T.shared.bagCounts

-- { ways, quotes } of the redraw under way, which T.sellWay and T.quote read. Core sets it just before the
-- redraw and takes it back after it, so a click always works its prices out anew.
T.prepared = nil

-- What the page will ask for. An item left out is priced while the page is drawn: that costs time and never shows
-- a wrong price. Plan also lists the purchases held and what a merchant gets, whose counts hold bound copies.
local function wanted(plan)
    local out, seen = {}, {}
    local positions = F.Engine.char().positions
    local function add(items, merchant)
        local counts = bagCounts(items)
        for _, b in ipairs(items) do
            if not (merchant and b.bound) and not T.hidden(b.key) then
                local key, count = b.key, counts[b.key]
                local id = key .. "|" .. count
                if not seen[id] then
                    seen[id] = true
                    out[#out + 1] = { key = key, id = b.id, count = count }
                    local p = merchant and positions[key]
                    if p and p.mode == "vendor" then
                        out[#out + 1] = { key = key, id = b.id, count = count, loose = true }
                    end
                end
            end
        end
    end
    add(F.AH.bagRows())
    if plan then
        add(F.AH.merchantItems(), true)
        for key, p in pairs(positions) do
            local item = type(p) == "table" and U.parseKey(key)
            if item then
                out[#out + 1] = { key = key, id = item.id }
            end
        end
    end
    return out
end

-- Everything a price is made of moves one of these.
local function stamp(job)
    local scope = F.Engine.scope()
    return job.version == F.Engine.version
        and job.scope == scope
        and job.market == F.db.markets[scope]
        and job.owner == F.Engine.owner()
        and job.settings == F.db.settings
end

-- `page`: "plan" or "sell".
function T.prepareStart(page)
    local scope = F.Engine.scope()
    return {
        page = page,
        version = F.Engine.version,
        scope = scope,
        market = F.db.markets[scope],
        owner = F.Engine.owner(),
        settings = F.db.settings,
        wanted = wanted(page == "plan"),
        next = 1,
        slice = { quotes = {}, ways = {} },
    }
end

-- Whether nothing has changed since the first price: prices of two different moments never meet on a page.
function T.prepareFits(job, page)
    return job.page == page and stamp(job)
end

local function some(job, ms)
    local stop = debugprofilestop and debugprofilestop() + ms
    while job.wanted[job.next] do
        local w = job.wanted[job.next]
        job.next = job.next + 1
        if w.count then
            T.sellWay(w.key, w.id, w.count, job.slice, w.loose)
        else
            T.quote(w.key, w.id, job.slice)
        end
        if stop and debugprofilestop() >= stop then
            break
        end
    end
    return job.wanted[job.next] == nil
end

-- Prices items for `ms` milliseconds; true when all are done. Plan reads the packed records without opening them, as
-- its redraw does (Advisor's cached), and My items opens them for the redraws that follow.
function T.prepareStep(job, ms)
    if job.page == "plan" then
        return F.Data.reading(some, job, ms)
    end
    return some(job, ms)
end
