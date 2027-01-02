ForeverFlip = ForeverFlip or {}
local F = ForeverFlip
F.version = "4.0.0-beta.1"

-- The ways stock is bought and sold, in the one order every page lists them (Deals, Journal and
-- profit, the Selling note). `id` is the saved name (positions, lots, the log: old names kept, so
-- "flip" is Resale and "median" is Market reset), `label` the page's name, `note` the word on
-- Selling -> My items, `page` the Deals page that buys it (nil: made by the player's own work).
-- In the model's order (Deals' tabs, the Journal's chips, Profit by strategy): Resale, Market reset,
-- Bids, To vendor, Between houses, Disenchant, Crafting, Levelling.
F.STRATEGIES = {
    { id = "flip", label = "Resale", note = "resale", page = "deals:flip" },
    { id = "median", label = "Market reset", note = "market reset", page = "deals:median" },
    { id = "bid", label = "Bids", note = "bid", page = "bids" },
    { id = "vendor", label = "To vendor", note = "vendor deal", page = "deals:vendor" },
    { id = "transfer", label = "Between houses", note = "between houses", page = "transfer" },
    { id = "disenchant", label = "Disenchant", note = "disenchant", page = "deals:disenchant" },
    { id = "craft", label = "Crafting", note = "crafting", page = "crafting" },
    { id = "level", label = "Levelling", note = "levelling", page = "levelling" },
}
F.STRATEGY = {}
for i, st in ipairs(F.STRATEGIES) do
    st.order = i
    F.STRATEGY[st.id] = st
end
local U = {}
F.Util = U

-- Display name. The addon folder and the sharing protocol use ForeverFlip.
U.name = "Forever Flip"

-- Only the newest scan has this in-memory layout. The history itself keeps its
-- normal keys so lazy reads, old saves and extensions can still walk its fields.
local scanSchema = { "at", "market", "above", "was", "wasAt", "low", "recovered" }
local scanSlot = {}
for i, key in ipairs(scanSchema) do
    scanSlot[key] = i
end
local scanTag = "FF:scan:1"
local scanMeta = {
    __index = function(t, key)
        local slot = scanSlot[key]
        if slot then
            return rawget(t, slot)
        end
    end,
    __newindex = function(t, key, value)
        rawset(t, scanSlot[key] or key, value)
    end,
}

function U.scanRow(at, market, above, previous, previousAt)
    return setmetatable({ at, market, above, previous, previousAt, nil, nil, scanTag }, scanMeta)
end

-- An interrupted logout can leave a row without its metatable. Check the tag
-- and the layout before touching it. A regular scan, including an extension
-- this build cannot read, passes through unchanged.
function U.namedScan(scan)
    if type(scan) ~= "table" or rawget(scan, 8) ~= scanTag then
        return scan
    end
    if getmetatable(scan) ~= scanMeta then
        if getmetatable(scan) ~= nil or not U.finite(scan[1]) or not U.finite(scan[2]) then
            return scan
        end
        for i = 3, 7 do
            local value = scan[i]
            if
                value ~= nil
                and not (
                    i == 3 and type(value) == "table"
                    or i == 7 and type(value) == "boolean"
                    or i >= 4 and i <= 6 and U.finite(value)
                )
            then
                return scan
            end
        end
        for key in pairs(scanSlot) do
            if rawget(scan, key) ~= nil then
                return scan
            end
        end
    end
    local named = {}
    for k, value in pairs(scan) do
        if k ~= 8 then
            named[scanSchema[k] or k] = value
        end
    end
    return named
end

-- A saved list must stay dense and oldest first. Move the surviving tail once even when
-- a scan adds hundreds of sales. For one extra entry the client's native shift is faster.
function U.keepNewest(list, limit)
    local tail = #list
    local head = tail - limit + 1
    if head == 2 then
        table.remove(list, 1)
    elseif head > 2 then
        for i = 1, limit do
            list[i] = list[head]
            head = head + 1
        end
        for i = tail, limit + 1, -1 do
            list[i] = nil
        end
    end
end

-- The player's calendar day at `at` as a number: times 86400 and read as UTC it names that date. The player's
-- own days are counted by it (profit, gold, buys a day), because an evening in California is the next day in
-- UTC. Price days stay UTC days: they are shared with other players and the site. The date is counted from
-- its year, month and day, with January and February at the end of the year before, so a leap day comes last.
function U.localDay(at)
    if not at or at < 86400 then
        return 0
    end
    local t = date("*t", math.floor(at))
    local y, m = t.year, t.month
    if m <= 2 then
        y, m = y - 1, m + 12
    end
    local leap = math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400)
    return 365 * y + leap + math.floor((153 * (m - 3) + 2) / 5) + t.day - 1 - 719468
end

-- The fixed judgements of the addon, in one place. They are not settings (the player never sees
-- them), but each is a choice about money that could be one: change them here, never in a module.
--   routeGain, routeChance, routeFair: when held stock goes to a vendor instead of the auction house
--     (Market.routeVerdict);
--   keepDays: how long stock bought for the auction house keeps that way (Trade.boughtWay);
--   planReturn: the least return a crafting plan buys materials for (Crafting.plan);
--   gapShare: Analytics counts a lot as cheap under this share of the market price;
--   trendMove: Analytics counts a price as rising or falling past this change.
U.TUNING = {
    routeGain = 0.1,
    routeChance = 0.5,
    routeFair = 0.5,
    keepDays = 14,
    planReturn = 0.05,
    gapShare = 0.95,
    trendMove = 0.05,
}

-- True when the client hides the value from addons (a "secret" value: chat text on newer clients).
-- Such a value cannot be read, compared or indexed without an error.
function U.secret(v)
    if type(issecretvalue) ~= "function" then
        return false
    end
    local ok, secret = pcall(issecretvalue, v)
    return not ok or secret == true
end

-- "3.1.0" or "3.1.0-beta.2" as {major, minor, patch, stage, n}: alpha < beta < rc < the release.
-- nil when the text is not a version.
local STAGES = { alpha = 0, beta = 1, rc = 2, [""] = 3 }
function U.parseVersion(text)
    local a, b, c, rest = tostring(text or ""):match("^v?(%d+)%.(%d+)%.(%d+)(.*)$")
    if not a then
        return nil
    end
    local stage, n = "", 0
    if rest ~= "" then
        local s, num = rest:match("^%-(%a+)%.?(%d+)$")
        if not s or not STAGES[s] then
            return nil
        end
        stage, n = s, tonumber(num)
    end
    return { tonumber(a), tonumber(b), tonumber(c), STAGES[stage], n }
end

-- The version as players see it, from 3.4 on: 3.4.0 is "0x34", up to "0x99". A beta ends in "b":
-- 3.5.0-beta.1 is "0x35b", the next one "0x35b2". The numbers stay underneath: updaters compare them.
function U.brand(version)
    local major, minor, patch, rest = tostring(version):match("^(%d)%.(%d)%.(%d+)(.*)$")
    if not major or major * 10 + minor < 34 then
        return tostring(version)
    end
    local beta = rest:match("^%-beta%.(%d+)$")
    if beta then
        rest = beta == "1" and "b" or "b" .. beta
    end
    return "0x" .. major .. minor .. (patch ~= "0" and "." .. patch or "") .. rest
end

-- True when version `a` is newer than version `b` (false when either is not a version).
function U.versionNewer(a, b)
    local x, y = U.parseVersion(a), U.parseVersion(b)
    if not x or not y then
        return false
    end
    for i = 1, 5 do
        if x[i] ~= y[i] then
            return x[i] > y[i]
        end
    end
    return false
end

-- A copy of `list` in the order of `rank` ({ [key] = row }, as Engine.screen().order gives it):
-- what the player sees top to bottom first, the rest after it in the list's own order.
-- `keyOf(entry)` gives an entry's key (entry.key when not given). Nil rank: the list as it is.
function U.inOrder(list, rank, keyOf)
    local out = {}
    for i, e in ipairs(list or {}) do
        out[i] = e
    end
    if type(rank) ~= "table" then
        return out
    end
    local pos, rows = {}, {}
    for i, e in ipairs(out) do
        local key
        if keyOf then
            key = keyOf(e)
        elseif type(e) == "table" then
            key = e.key
        else
            key = e
        end
        pos[e], rows[e] = i, key ~= nil and rank[key] or nil
    end
    table.sort(out, function(a, b)
        local ra, rb = rows[a], rows[b]
        if ra and rb and ra ~= rb then
            return ra < rb
        end
        if (ra == nil) ~= (rb == nil) then
            return ra ~= nil
        end
        return pos[a] < pos[b]
    end)
    return out
end

-- A secret number (a value the game keeps from addons, as some tooltip values in an instance on
-- WoW Forever) cannot even be compared: it is no number the addon can use.
-- The scan calls this for every field of every item (a fifth of a full scan's time went into the
-- call to U.secret): the secret check runs only on a client that has secret values, and asks it
-- without the protected call, because a number is something it always answers about.
local type, huge, lowest = type, math.huge, -math.huge
function U.finite(n)
    if type(n) ~= "number" then
        return false
    end
    local hidden = issecretvalue
    if hidden ~= nil and hidden(n) then
        return false
    end
    return n > lowest and n < huge -- false for what is not a number (0/0) too
end

function U.clamp(n, lo, hi)
    return math.max(lo, math.min(hi, n))
end

-- A Lua pattern for one of the game's message templates ("You won an auction for %s"): the %s
-- becomes a capture, everything else matches literally. nil when the template is missing.
-- Built once per template: the mailbox matches every mail against five subjects on each inbox
-- update and each paced take.
local globalPatterns = {}
function U.globalPattern(template)
    if type(template) ~= "string" then
        return nil
    end
    local pattern = globalPatterns[template]
    if not pattern then
        local s = template:gsub("%%s", "\1"):gsub("[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0"):gsub("\1", "(.+)")
        pattern = "^" .. s .. "$"
        globalPatterns[template] = pattern
    end
    return pattern
end

-- Gear keys keep the client's spelling outside ASCII. A locale-dependent string.lower
-- can change individual bytes of UTF-8 names in the Windows simulator.
function U.keyName(text)
    if not text:find("[\128-\255]") then
        return string.lower(text)
    end
    return (text:gsub("[A-Z]", string.lower))
end

-- Lower case for comparing names, including accented and Cyrillic capitals.
local SMALL = { ["\210\144"] = "\210\145" }
for b = 128, 158 do
    if b ~= 151 then -- the multiplication sign sits between the capitals
        SMALL["\195" .. string.char(b)] = "\195" .. string.char(b + 32)
    end
end
for b = 128, 175 do
    local small = b < 144 and "\209" .. string.char(b + 16)
        or b < 160 and "\208" .. string.char(b + 32)
        or "\209" .. string.char(b - 32)
    SMALL["\208" .. string.char(b)] = small
end
function U.fold(text)
    text = U.keyName(text or "")
    if not text:find("[\195\208\210]") then
        return text
    end
    return (text:gsub("[\195\208\210][\128-\175]", SMALL))
end

-- The order of two names in a list: "bolt" stands between "Axe" and "Club".
function U.nameBefore(a, b)
    local x, y = U.fold(a), U.fold(b)
    if x == y then
        return a < b
    end
    return x < y
end

-- Lua 5.1's string.upper uses the host locale on each byte, including UTF-8 continuation bytes.
-- The capitals of the languages the addon speaks: the ASCII letters and the Cyrillic ones.
local capitals = {}
for byte = string.byte("a"), string.byte("z") do
    capitals[string.char(byte)] = string.char(byte - 32)
end
for i = 0, 31 do
    -- U+0430..U+044F over U+0410..U+042F.
    local small = i < 16 and string.char(208, 176 + i) or string.char(209, 112 + i)
    capitals[small] = string.char(208, 144 + i)
end
for small, capital in pairs({ ["і"] = "І", ["ї"] = "Ї", ["є"] = "Є", ["ґ"] = "Ґ" }) do
    capitals[small] = capital
end
local function raised(text)
    return (text:gsub("[a-z]", capitals):gsub("[\208-\210][\128-\191]", capitals))
end
function U.caps(text)
    if type(text) ~= "string" or not text:find("[a-z\208-\210]") then
        return text
    end
    if not text:find("|", 1, true) then
        return raised(text)
    end
    local keep = {}
    local function hold(x)
        keep[#keep + 1] = x
        return "\1" .. #keep .. "\2"
    end
    text = text:gsub("|T.-|t", hold):gsub("|A.-|a", hold):gsub("|H.-|h", hold)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", hold):gsub("|cn[%w_]+:", hold):gsub("|[rhn]", hold)
    text = raised(text)
    return (text:gsub("\1(%d+)\2", function(i)
        return keep[tonumber(i)]
    end))
end

-- At most `limit` bytes of a text, never ending in the middle of a letter: half a letter is drawn as an empty square.
function U.cut(text, limit)
    while limit > 0 and (text:byte(limit + 1) or 0) >= 128 and text:byte(limit + 1) < 192 do
        limit = limit - 1
    end
    return text:sub(1, limit)
end

-- Lower case without accents, for the search boxes only: "epee" finds "Épée" and "еж" finds "Ёж".
-- Never for a key or to tell two names apart: names that differ by an accent alone become the same.
local PLAIN = {}
for plain, letters in pairs({
    a = "àáâãäåāăąĀĂĄ",
    ae = "æ",
    c = "çćčĆČ",
    d = "ďđĎĐ",
    e = "èéêëēęěĒĘĚ",
    g = "ğĞ",
    i = "ìíîïīıĪİ",
    l = "łŁ",
    n = "ñńňŃŇ",
    o = "òóôõöøōőŌŐ",
    oe = "œŒ",
    r = "řŘ",
    s = "śşšŚŞŠ",
    ss = "ß",
    t = "ťŤ",
    u = "ùúûüūůűŪŮŰ",
    y = "ýÿŸ",
    z = "źżžŹŻŽ",
    ["е"] = "ё",
}) do
    for letter in letters:gmatch("[\195-\209][\128-\191]") do
        PLAIN[letter] = plain
    end
end

function U.searchText(text)
    text = U.fold(text)
    if text:find("[\195-\209]") then
        text = text:gsub("[\195-\197\209][\128-\191]", PLAIN)
    end
    return text
end

-- Which ending number goes with a name of this client's language: F.db.gearEndings[id][n] = name
-- (lower case), the pairs in use; F.db.gearPending the pairs learned since D.adoptEndings last ran
-- (U.learnEnding puts most of them in use at once).
-- The reverse (name -> number) is built per item when first asked.
local reverse, reverseOf = {}, nil
local function numbersOf(id)
    local all = F.db and F.db.gearEndings
    if type(all) ~= "table" then
        return nil
    end
    if reverseOf ~= all then
        reverse, reverseOf = {}, all
    end
    local r = reverse[id]
    if r == nil then
        r = {}
        local endings = type(all[id]) == "table" and all[id] or {}
        for n, name in pairs(endings) do
            r[name] = n
        end
        -- Sync lowercases Unicode. Keep exact names and skip ambiguous aliases.
        local aliases = {}
        for n, name in pairs(endings) do
            if name:find("[\128-\255]") then
                local folded = U.fold(name)
                if not r[folded] then
                    aliases[folded] = aliases[folded] == nil and n or false
                end
            end
        end
        for name, n in pairs(aliases) do
            if n then
                r[name] = n
            end
        end
        reverse[id] = r
    end
    return r
end

function U.endingNumber(id, name)
    local r = numbersOf(id)
    return r and r[name]
end

function U.endingName(id, number)
    local all = F.db and F.db.gearEndings
    local e = type(all) == "table" and all[id]
    return type(e) == "table" and e[number] or nil
end

-- Fixed numeric slots avoid rebuilding a full string-keyed Lua 5.1 table on
-- eviction. Check the ID and variant on every hit, including gear endings.
local keyIDs, keyVariants, keyValues, keyCount, keyEndings = {}, {}, {}, 0, nil
local KEY_CACHE_KEEP = 4096

-- The keys written by name this session, because the ending's number was not known.
local named = {}

-- Which item each step of U.itemRevision named an ending of. Without it an index of the whole house
-- was built again for one name: the estimates of 52,000 gear records took 470 frames each time the
-- pointer met a new ending.
local learnedAt = {}

-- After D.adoptEndings changed the pairs.
U.itemRevision = 0
function U.endingsChanged()
    reverse, reverseOf = {}, nil
    keyIDs, keyVariants, keyValues, keyCount, keyEndings = {}, {}, {}, 0, F.db and F.db.gearEndings
    learnedAt = {}
    U.itemRevision = U.itemRevision + 1
end

-- The IDs of the items whose endings were named since `revision`; nil when all pairs changed meanwhile.
function U.learnedSince(revision)
    local ids = {}
    for at = revision + 1, U.itemRevision do
        local id = learnedAt[at]
        if not id then
            return nil
        end
        ids[#ids + 1] = id
    end
    return ids
end

-- The ending number an item link tells: one of its bonus IDs is in the table of endings
-- (F.Static.suffixOf); a link with none that carries the item's plain name has no ending (0).
function U.endingFromLink(id, link)
    local body = type(link) == "string" and link:match("item:([%-%d:]+)")
    if not body then
        return nil
    end
    local fields, n = {}, 0
    for field in (body .. ":"):gmatch("([^:]*):") do
        n = n + 1
        fields[n] = field
    end
    local table_ = F.Static and F.Static.suffixOf
    for i = 14, 13 + (tonumber(fields[13]) or 0) do
        local number = table_ and table_[tonumber(fields[i]) or 0]
        if number then
            return number
        end
    end
    local name, base = U.linkName(link), U.itemInfo(id)
    if name and base and U.keyName(name) == U.keyName(base) then
        return 0
    end
    return nil
end

-- Whether an earlier session saved something under the key: stock with its cost, the shopping list, the
-- items kept from sale and the ignore list, or a price history.
local function savedUnder(key)
    local db = F.db
    for _, field in ipairs({ "shopping", "hiddenSell", "ignored" }) do
        if db[field] and db[field][key] then
            return true
        end
    end
    for _, char in pairs(db.chars) do
        if char.positions and char.positions[key] then
            return true
        end
    end
    for _, market in pairs(db.markets) do
        if market.history and market.history[key] then
            return true
        end
    end
    return false
end

function U.learnEnding(id, number, name)
    if not F.db or not number or type(name) ~= "string" or name == "" then
        return
    end
    name = U.keyName(name)
    if U.endingNumber(id, name) then
        return
    end
    F.db.gearPending = type(F.db.gearPending) == "table" and F.db.gearPending or {}
    F.db.gearPending[id] = F.db.gearPending[id] or {}
    F.db.gearPending[id][number] = name
    -- An ending nobody wrote by name yet gets its numbered key from its first lot on. It waited for the
    -- next login before, and in a full scan 2,656 of 27,628 kinds of gear stood apart from their history
    -- and the site's prices, so none of them became a deal. One written by name keeps that key until the
    -- login moves it, because purchases, posts and lists of this session hold it.
    local all, key = F.db.gearEndings, "g:" .. id .. ":"
    if type(all) ~= "table" or named[key .. name] or named[key .. U.fold(name)] or savedUnder(key .. name) then
        return
    end
    local active = type(all[id]) == "table" and all[id] or {}
    if active[number] == nil then
        active[number], all[id], reverse[id] = name, active, nil
        U.itemRevision = U.itemRevision + 1
        learnedAt[U.itemRevision] = id
    end
end

-- The item level a Retail gear key names, or nil.
function U.levelOf(key)
    local level = type(key) == "string" and key:match("^g:%d+:@(%d+)")
    return level and tonumber(level) or nil
end
function U.levelKey(id, level)
    return "g:" .. id .. ":@" .. level
end

-- The key of `t` that stands for `key`: itself, or on Retail the entry of the whole item. Up to 3.9 every level of
-- a piece shared one key, and a list still names gear without a level: such an entry holds for each of them, as one
-- for a pet cage does for every species.
function U.covering(t, key)
    if type(key) ~= "string" or t[key] ~= nil then
        return key
    end
    local id, level = key:match("^g:(%d+):@(%d+)$")
    if level then
        local whole = "g:" .. id .. ":#0"
        if t[whole] ~= nil then
            return whole
        end
        local base = U.itemInfo(tonumber(id))
        whole = base and "g:" .. id .. ":" .. U.keyName(base)
        return whole and t[whole] ~= nil and whole or key
    end
    local cage = key:match("^(i:%d+):p%d+$")
    return cage and t[cage] ~= nil and cage or key
end

-- The key of a Retail piece at every level (U.covering), as a list names it without a level. Others stay.
function U.wholeKey(key)
    local id = U.levelOf(key) and tonumber(key:match("^g:(%d+)"))
    local base = id and U.itemInfo(id)
    return base and U.key("gear", id, base) or key
end

-- Whether the key names Retail gear without its level (U.covering).
function U.wholeGear(key)
    local item = F.Compat.gearByLevel() and U.parseKey(key)
    if not item or item.kind ~= "gear" or item.level then
        return false
    end
    if item.suffix == 0 then
        return true
    end
    local base = U.itemInfo(item.id)
    return base ~= nil and U.keyName(base) == item.name
end

-- Item keys are strings:
--   "c:<itemID>"          commodity (stackable goods, bought by quantity)
--   "i:<itemID>"          plain item (bags, recipes, ...), one auction per purchase
--   "g:<itemID>:#<n>"     gear: on WoW Forever one item ID has several endings ("of the Wolf");
--                         <n> is the game's number of the ending (itemSuffix, 0 for none), the same
--                         in every client language.
--   "g:<itemID>:<name>"   gear whose ending number is not known yet: the full name in lower case.
--                         It moves to the numbered key at the login after the number was learned
--                         (D.adoptEndings).
--   "g:<itemID>:@<level>" gear on Retail, where one item ID is sold at many item levels. Up to 3.9 the
--                         Buy page added the name (":@610:oilskin vest"); D.adoptEndings shortens those.
--   "i:<itemID>:p<n>"     a caged battle pet: <n> is its species.
function U.key(kind, id, name)
    local variant = kind == "commodity"
    if kind == "gear" then
        if keyEndings ~= (F.db and F.db.gearEndings) then
            U.endingsChanged()
        end
        variant = U.keyName(name or "")
    end
    local slot = type(id) == "number" and id % KEY_CACHE_KEEP + 1 or 1
    local hit = keyIDs[slot] == id and keyVariants[slot] == variant
    if not hit then
        local value
        if kind == "gear" then
            local number = U.endingNumber(id, variant)
            value = "g:" .. id .. ":" .. (number and "#" .. number or variant)
            if not number then
                named[value] = true
            end
        else
            value = (variant and "c:" or "i:") .. id
        end
        if not keyValues[slot] then
            keyCount = keyCount + 1
        end
        keyIDs[slot], keyVariants[slot], keyValues[slot] = id, variant, value
    end
    if F.Log and F.Log.cache and F.Log.dev() then
        F.Log.cache("item-key", hit, keyCount)
    end
    return keyValues[slot]
end

-- A numbered gear key, whatever this client knows of its name.
function U.numbered(key)
    return type(key) == "string" and key:find("^g:%d+:#%d+$") ~= nil
end

-- A key written by name (a shared scan, an old string) as this client writes it now.
function U.currentKey(key)
    local id, name = tostring(key):match("^g:(%d+):([^#].*)$")
    local level = name and (name:match("^@(%d+)$") or name:match("^@(%d+):"))
    if level then
        return U.levelKey(id, level)
    end
    if id then
        return U.key("gear", tonumber(id), name)
    end
    return key
end

-- An ID-only index keeps the full key and reads the ending only if it needs the name.
function U.keyID(key)
    if type(key) == "string" then
        return tonumber((key:match("^[cig]:(%d+)")))
    end
end

-- A level key names no piece by its words. The item's own name is read only when it is asked for, because
-- asking the game for the name of an item it has not loaded sends a request to the server.
local byLevel = {
    __index = function(item, field)
        return field == "name" and U.keyName(U.itemInfo(rawget(item, "id")) or "") or nil
    end,
}

function U.parseKey(key)
    if type(key) ~= "string" then
        return nil
    end
    local tag, id, rest = key:match("^(%a):(%d+):?(.*)$")
    id = tonumber(id)
    if not id then
        return nil
    end
    local kind = tag == "c" and "commodity" or tag == "g" and "gear" or tag == "i" and "item" or nil
    if not kind then
        return nil
    end
    local item = { kind = kind, id = id }
    local species = rest and rest:match("^p(%d+)$")
    if species then
        item.battlePetSpeciesID = tonumber(species)
    end
    if kind == "gear" then
        local level, variant = rest:match("^@(%d+):?(.*)$")
        if level then
            item.level = tonumber(level)
            if variant == "" then
                return setmetatable(item, byLevel)
            end
            rest = variant
        end
        local number = tonumber(rest:match("^#(%d+)$"))
        item.suffix = number
        -- A numbered key whose name this client has not seen yet matches no lot: "".
        if number then
            item.name = U.endingName(id, number) or ""
        else
            item.name = rest
        end
    end
    return item
end

-- A gear key carries the item's name in the client's language. Entries written under another one (a
-- scan on an English client, a shared scan from a player's) match no lot here: their finds were all
-- gone at their check (65 of 72 checks of one Check all). Told by the script: Cyrillic and CJK clients
-- name every item in it, the others never do.
local FAR_SCRIPT = "[\208-\211\227-\237]"
local FAR_LOCALES = { ruRU = true, koKR = true, zhCN = true, zhTW = true }
function U.otherLanguage(key)
    local id, name = tostring(key):match("^g:(%d+):(.+)$")
    if not name or name:find("^@%d+$") then
        return false
    end
    local number = tonumber(name:match("^#(%d+)$"))
    if number then
        -- Not named in this client's language yet: nothing here can match it either.
        return U.endingName(tonumber(id), number) == nil
    end
    return (name:find(FAR_SCRIPT) ~= nil) ~= (FAR_LOCALES[GetLocale and GetLocale() or "enUS"] == true)
end

-- A day and time as the lists show them.
function U.stamp(at)
    return date and date("%d.%m %H:%M", at) or tostring(at)
end

-- The name in an item link as the game writes it. Retail puts the icon of the crafting quality behind it
-- ("Algari Mana Oil |A:Professions-ChatIcon-Quality-Tier3:17:15::1|a"). Nil for the empty brackets of an item the
-- game has not loaded: taken for a name, they left the Buy page's rows blank.
function U.linkTitle(link)
    local title = type(link) == "string" and link:match("|h%[(.-)%]|h")
    return title and title ~= "" and title or nil
end

-- The name alone, for keys, searches and comparisons.
function U.linkName(link)
    local title = U.linkTitle(link)
    if title and title:find("|A", 1, true) then
        title = title:gsub("%s*|A.-|a", "")
    end
    return title
end

-- WoW Forever lists every price to the copper, gear and single items too: until mid-November 2026
-- it refused a copper buyout on them, since then most of them have one (78,145 of 119,769 gear
-- buyouts in a full scan of 8 December). Retail takes whole silver only (told by its version,
-- AH.readPriceStep): its server drops a copper price without an answer.
U.priceGrid = 1
function U.stepDown(price)
    if not U.finite(price) or price <= 0 then
        return 0
    end
    local s = U.priceGrid
    return math.floor(price / s) * s
end

function U.stepUp(price)
    if not U.finite(price) or price <= 0 then
        return 0
    end
    local s = U.priceGrid
    return math.ceil(price / s) * s
end

-- The highest legal price strictly below `price`.
function U.below(price)
    local s = U.priceGrid
    return math.max(0, (math.ceil(price / s) - 1) * s)
end

-- Money as shown: digits with gold, silver and copper coins (as the game shows money). Without
-- the coin textures (U.coins = false) the letters g, s and c in their colours. Keep the coin below cap height so the amount stays prominent.
U.coins = true
-- The Classic window's columns are narrow and set in the game's own font: its coins stand close to
-- their figures, and a sum with gold in it leaves the copper out.
U.closeCoins = false
local COIN = {
    g = "|TInterface\\MoneyFrame\\UI-GoldIcon:9:9:1:0|t",
    s = "|TInterface\\MoneyFrame\\UI-SilverIcon:9:9:1:0|t",
    c = "|TInterface\\MoneyFrame\\UI-CopperIcon:9:9:1:0|t",
}
local LETTER = { g = "|cffffd100%sg|r", s = "|cffc7c7cf%ss|r", c = "|cffeda55f%sc|r" }

local function moneyStyle()
    return F.db and F.db.settings and F.db.settings.moneyStyle
end

-- An amount in copper as gold, silver and copper, and back.
function U.splitMoney(copper)
    return math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
end

function U.joinMoney(gold, silver, copper)
    return (gold or 0) * 10000 + (silver or 0) * 100 + (copper or 0)
end

-- A share as a whole percent: 0.055 is 6.
function U.percent(share)
    return math.floor((share or 0) * 100 + 0.5)
end

function U.shortMoney(copper)
    local whole = math.floor(math.abs(copper) + 0.5)
    local sign = copper < 0 and "-" or ""
    if whole < 100 then
        return sign .. whole .. "c"
    end
    local gold = whole >= 10000
    local scale = gold and 10000 or 100
    local fraction = string.format(gold and "%04d" or "%02d", whole % scale):gsub("0+$", "")
    return sign .. math.floor(whole / scale) .. (fraction ~= "" and "." .. fraction or "") .. (gold and "g" or "s")
end

-- Prices repeat in several columns. Reuse a fixed number of slots, including the icon
-- strings in the comparison because changing text size can replace them in place.
local moneySlots = {}
local SPACE = "\194\160" -- a line never breaks between a figure and its coin
local function denomination(value, unit, icons)
    local n = tostring(value)
    if unit == "g" and value >= 1000 then
        n = n:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    end
    return icons and n .. (U.closeCoins and "" or SPACE) .. icons[unit] or string.format(LETTER[unit], n)
end

-- Only the coins a sum has: "5g 4s", never "5g 04s 00c". From a thousand gold the copper goes,
-- unless the caller wants the exact sum, so that long sums fit their column.
local function formatMoney(copper, icons, exact)
    if not U.finite(copper) then
        return "?"
    end
    local style = moneyStyle()
    if style == "short" then
        return U.shortMoney(copper)
    end
    local whole = math.floor(math.abs(copper) + 0.5)
    local slot = (whole + (exact and 73 or 0)) % 257
    local entry = moneySlots[slot]
    local coins = U.coins and (style or "coins") == "coins" and icons or nil
    if
        entry
        and entry.amount == copper
        and entry.exact == exact
        and entry.coins == coins
        and (not coins or entry.g == coins.g and entry.s == coins.s and entry.c == coins.c)
    then
        return entry.text
    end
    local g, s, c = U.splitMoney(whole)
    if g >= (U.closeCoins and 1 or 1000) and not exact then
        c = 0
    end
    local text, gap = copper < 0 and whole > 0 and "-" or "", ""
    local between = coins and not U.closeCoins and SPACE .. " " or " "
    if g > 0 then
        text, gap = text .. denomination(g, "g", coins), between
    end
    if s > 0 then
        text, gap = text .. gap .. denomination(s, "s", coins), between
    end
    if c > 0 or (g == 0 and s == 0) then
        text = text .. gap .. denomination(c, "c", coins)
    end
    if not entry then
        entry = {}
        moneySlots[slot] = entry
    end
    entry.amount, entry.exact, entry.text = copper, exact, text
    entry.coins, entry.g, entry.s, entry.c = coins, coins and coins.g, coins and coins.s, coins and coins.c
    return text
end

function U.money(copper)
    return formatMoney(copper, U.moneyIcons or COIN)
end

function U.tableMoney(copper, inline)
    -- The Merchant lists prices beside the item name on the text baseline.
    local icons = not inline and U.rowMoneyIcons or U.moneyIcons
    return formatMoney(copper, icons or COIN)
end

-- A summary value uses the same units and rounding as the table. The
-- larger type needs its own 0.86-em coin rather than the 11px row coin.
function U.tileMoney(copper)
    return formatMoney(copper, U.tileMoneyIcons or COIN)
end

-- Keep the same denomination, signs and money preferences at every size.
function U.noteMoney(copper)
    return formatMoney(copper, U.noteMoneyIcons or COIN)
end

function U.insightMoney(copper)
    return formatMoney(copper, U.insightMoneyIcons or COIN)
end

function U.largeMoney(copper)
    return formatMoney(copper, U.largeMoneyIcons or COIN)
end

-- The whole wallet, copper included, as the concept's balance shows it (10g 82s 90c).
function U.wallet(copper)
    return formatMoney(copper, U.largeMoneyIcons or COIN, true)
end

function U.exactMoney(copper, row)
    return formatMoney(copper, (row and U.rowMoneyIcons or U.moneyIcons) or COIN, true)
end

-- Money without colour codes or coins, for edit boxes and text ("1g 20s 5c").
function U.plainMoney(copper)
    if not U.finite(copper) then
        return "?"
    end
    if moneyStyle() == "short" then
        return U.shortMoney(copper)
    end
    local whole = math.floor(math.abs(copper) + 0.5)
    local g, s, c = U.splitMoney(whole)
    local text, gap = copper < 0 and "-" or "", ""
    if g > 0 then
        text, gap = text .. g .. "g", " "
    end
    if s > 0 then
        text, gap = text .. gap .. s .. "s", " "
    end
    if c > 0 or gap == "" then
        text = text .. gap .. c .. "c"
    end
    return text
end
U.tradeMoney = U.plainMoney

local COPPER = { g = 10000, s = 100, c = 1 }
local SMALLER = { g = "s", s = "c" }

-- Parses "1g 20s 5c", "20s", "1.5g" or a bare number of silver. A number after the last coin is
-- the next smaller coin: "5g 50" and "1g50" are 5g 50s and 1g 50s (the 50 was dropped, and a post
-- typed as 5g 50 went up at 5 gold). No price is negative: "-5g" is nil, not 5 gold. A comma before
-- each three digits groups thousands, as U.money writes them (1,250g); any other is a decimal point.
local function ungroup(number)
    local groups = number:match("^[1-9]%d?%d?(,.+)$")
    if groups and groups:gsub(",%d%d%d", "") == "" then
        return (number:gsub(",", ""))
    end
end
function U.parseMoney(text, strict)
    if type(text) ~= "string" then
        return nil
    end
    text = text:lower():gsub("%d[%d,]*", ungroup):gsub(",", ".")
    if text:find("-", 1, true) then
        return nil
    end
    local total, last, rest = 0, nil, 1
    for before, amount, unit, after in text:gmatch("()([%d%.]+)%s*([gsc])()") do
        if strict and (text:sub(rest, before - 1):find("%S") or last and COPPER[unit] >= COPPER[last]) then
            return nil
        end
        local n = tonumber(amount)
        if not n then
            return nil
        end
        total = total + n * COPPER[unit]
        last, rest = unit, after
    end
    local tail = text:match("^%s*([%d%.]+)%s*$", rest)
    if tail then
        local n, unit = tonumber(tail), "s" -- a bare number alone is silver
        if last then
            unit = SMALLER[last] -- after copper there is no smaller coin
        end
        if not n or not unit then
            return nil
        end
        total = total + n * COPPER[unit]
    elseif not last or strict and text:sub(rest):find("%S") then
        return nil
    end
    if not U.finite(total) or strict and math.abs(math.floor(total + 0.5) - total) > 0.00001 then
        return nil
    end
    return math.floor(total + 0.5)
end

-- table.concat(list, sep) for long texts (a full scan's lines). Lua 5.1's table.concat copies each
-- byte about log2(size / 512) times: joining 11 MB of scan lines left over 100 MB of throwaway
-- strings for the collector. One `..` over many strings builds its result in one go: joining 64 at
-- a time, a slice of 4096 lines is copied twice.
local function cat64(
    a1,
    a2,
    a3,
    a4,
    a5,
    a6,
    a7,
    a8,
    a9,
    a10,
    a11,
    a12,
    a13,
    a14,
    a15,
    a16,
    a17,
    a18,
    a19,
    a20,
    a21,
    a22,
    a23,
    a24,
    a25,
    a26,
    a27,
    a28,
    a29,
    a30,
    a31,
    a32,
    a33,
    a34,
    a35,
    a36,
    a37,
    a38,
    a39,
    a40,
    a41,
    a42,
    a43,
    a44,
    a45,
    a46,
    a47,
    a48,
    a49,
    a50,
    a51,
    a52,
    a53,
    a54,
    a55,
    a56,
    a57,
    a58,
    a59,
    a60,
    a61,
    a62,
    a63,
    a64
)
    return a1
        .. a2
        .. a3
        .. a4
        .. a5
        .. a6
        .. a7
        .. a8
        .. a9
        .. a10
        .. a11
        .. a12
        .. a13
        .. a14
        .. a15
        .. a16
        .. a17
        .. a18
        .. a19
        .. a20
        .. a21
        .. a22
        .. a23
        .. a24
        .. a25
        .. a26
        .. a27
        .. a28
        .. a29
        .. a30
        .. a31
        .. a32
        .. a33
        .. a34
        .. a35
        .. a36
        .. a37
        .. a38
        .. a39
        .. a40
        .. a41
        .. a42
        .. a43
        .. a44
        .. a45
        .. a46
        .. a47
        .. a48
        .. a49
        .. a50
        .. a51
        .. a52
        .. a53
        .. a54
        .. a55
        .. a56
        .. a57
        .. a58
        .. a59
        .. a60
        .. a61
        .. a62
        .. a63
        .. a64
end
local function catSep64(
    s,
    tail,
    a1,
    a2,
    a3,
    a4,
    a5,
    a6,
    a7,
    a8,
    a9,
    a10,
    a11,
    a12,
    a13,
    a14,
    a15,
    a16,
    a17,
    a18,
    a19,
    a20,
    a21,
    a22,
    a23,
    a24,
    a25,
    a26,
    a27,
    a28,
    a29,
    a30,
    a31,
    a32,
    a33,
    a34,
    a35,
    a36,
    a37,
    a38,
    a39,
    a40,
    a41,
    a42,
    a43,
    a44,
    a45,
    a46,
    a47,
    a48,
    a49,
    a50,
    a51,
    a52,
    a53,
    a54,
    a55,
    a56,
    a57,
    a58,
    a59,
    a60,
    a61,
    a62,
    a63,
    a64
)
    return a1
        .. s
        .. a2
        .. s
        .. a3
        .. s
        .. a4
        .. s
        .. a5
        .. s
        .. a6
        .. s
        .. a7
        .. s
        .. a8
        .. s
        .. a9
        .. s
        .. a10
        .. s
        .. a11
        .. s
        .. a12
        .. s
        .. a13
        .. s
        .. a14
        .. s
        .. a15
        .. s
        .. a16
        .. s
        .. a17
        .. s
        .. a18
        .. s
        .. a19
        .. s
        .. a20
        .. s
        .. a21
        .. s
        .. a22
        .. s
        .. a23
        .. s
        .. a24
        .. s
        .. a25
        .. s
        .. a26
        .. s
        .. a27
        .. s
        .. a28
        .. s
        .. a29
        .. s
        .. a30
        .. s
        .. a31
        .. s
        .. a32
        .. s
        .. a33
        .. s
        .. a34
        .. s
        .. a35
        .. s
        .. a36
        .. s
        .. a37
        .. s
        .. a38
        .. s
        .. a39
        .. s
        .. a40
        .. s
        .. a41
        .. s
        .. a42
        .. s
        .. a43
        .. s
        .. a44
        .. s
        .. a45
        .. s
        .. a46
        .. s
        .. a47
        .. s
        .. a48
        .. s
        .. a49
        .. s
        .. a50
        .. s
        .. a51
        .. s
        .. a52
        .. s
        .. a53
        .. s
        .. a54
        .. s
        .. a55
        .. s
        .. a56
        .. s
        .. a57
        .. s
        .. a58
        .. s
        .. a59
        .. s
        .. a60
        .. s
        .. a61
        .. s
        .. a62
        .. s
        .. a63
        .. s
        .. a64
        .. tail
end
-- Kept between calls: a list grown for each slice of a scan was garbage of its own.
local joinParts = {}
-- Rows of lots as one string
-- Lots kept for minutes (a full scan's cheapest rows, a price check's answer) cost a small table
-- each, 31 MB for 40 rows of 3,000 items. U.packRows writes them as one string and U.unpackRows
-- reads them back the same: price, units, auction ID, time band, seller and the pooled sellers of
-- equal prices. A row with any other field (an item's link) is not packed: nil.
local ROW_SEP, FIELD_SEP, NAME_SEP = "\1", "\2", "\3"
local ROW_FIELDS = {
    unit = true,
    qty = true,
    auctionID = true,
    band = true,
    owner = true,
    owners = true,
    priceOwners = true,
}

local function plainName(v)
    return v == false or type(v) == "string" and v ~= "" and not v:find("[\1\2\3]")
end

local function packNames(list)
    if type(list) ~= "table" or #list == 0 then
        return nil
    end
    local out, n = {}, #list
    for i = 1, n do
        local v = list[i]
        if not plainName(v) then
            return nil
        end
        out[i] = v or ""
    end
    for k in pairs(list) do
        if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then
            return nil
        end
    end
    return table.concat(out, NAME_SEP)
end

local function packNumber(v)
    if v == nil then
        return ""
    end
    if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
        return nil
    end
    if math.floor(v) == v and v > -1e14 and v < 1e14 then
        return tostring(v)
    end
    return string.format("%.17g", v)
end

-- The scan already holds triples of price, units and seller. Write the same text as packRows
-- without making a table per lot. Only the last price can have sellers past the scan depth.
function U.packScanLots(lots)
    local out, n = {}, 0
    for i = 1, #lots, 3 do
        local unit, qty, owner = packNumber(lots[i]), packNumber(lots[i + 1]), lots[i + 2]
        if not (unit and qty and plainName(owner)) then
            return nil
        end
        n = n + 1
        out[n] = unit .. FIELD_SEP .. qty .. FIELD_SEP .. FIELD_SEP .. FIELD_SEP .. (owner or "") .. FIELD_SEP
    end
    if lots.owners or lots.priceOwners then
        local names = packNames(lots.owners or lots.priceOwners.owners)
        if not names then
            return nil
        end
        out[n] = out[n] .. (lots.owners and "c" or "p") .. NAME_SEP .. names
    end
    return table.concat(out, ROW_SEP)
end

function U.packRows(rows)
    if type(rows) ~= "table" then
        return nil
    end
    local out, n = {}, #rows
    for k in pairs(rows) do
        if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then
            return nil
        end
    end
    for i = 1, n do
        local row = rows[i]
        if type(row) ~= "table" or type(row.unit) ~= "number" or type(row.qty) ~= "number" then
            return nil
        end
        for k in pairs(row) do
            if not ROW_FIELDS[k] then
                return nil
            end
        end
        local unit, qty = packNumber(row.unit), packNumber(row.qty)
        local id, band = packNumber(row.auctionID), packNumber(row.band)
        if not (unit and qty and id and band) then
            return nil
        end
        if row.owner ~= nil and not (type(row.owner) == "string" and plainName(row.owner)) then
            return nil
        end
        local tail = ""
        if row.owners ~= nil then
            local names = packNames(row.owners)
            if not names or row.priceOwners ~= nil then
                return nil
            end
            tail = "c" .. NAME_SEP .. names
        elseif row.priceOwners ~= nil then
            local pooled = row.priceOwners
            if type(pooled) ~= "table" or next(pooled) ~= "owners" or next(pooled, "owners") ~= nil then
                return nil
            end
            local names = packNames(pooled.owners)
            if not names then
                return nil
            end
            tail = "p" .. NAME_SEP .. names
        end
        out[i] = unit
            .. FIELD_SEP
            .. qty
            .. FIELD_SEP
            .. id
            .. FIELD_SEP
            .. band
            .. FIELD_SEP
            .. (row.owner or "")
            .. FIELD_SEP
            .. tail
    end
    return table.concat(out, ROW_SEP)
end

local function unpackNames(s)
    local list = {}
    for name in (s .. NAME_SEP):gmatch("([^\3]*)\3") do
        list[#list + 1] = name ~= "" and name or false
    end
    return list
end

function U.unpackRows(s)
    local rows = {}
    if s == "" then
        return rows
    end
    for line in (s .. ROW_SEP):gmatch("([^\1]*)\1") do
        local unit, qty, id, band, owner, tail = line:match("^([^\2]*)\2([^\2]*)\2([^\2]*)\2([^\2]*)\2([^\2]*)\2(.*)$")
        local row = {
            unit = tonumber(unit),
            qty = tonumber(qty),
            auctionID = tonumber(id),
            band = tonumber(band),
            owner = owner ~= "" and owner or nil,
        }
        local kind, names = tail:match("^([cp])\3(.*)$")
        if kind == "c" then
            row.owners = unpackNames(names)
        elseif kind == "p" then
            row.priceOwners = { owners = unpackNames(names) }
        end
        rows[#rows + 1] = row
    end
    return rows
end

function U.concat(list, sep)
    local n = #list
    if n <= 1 then
        return n == 1 and tostring(list[1]) or ""
    end
    sep = sep or ""
    local fragments, k = joinParts, 0
    local last = n - n % 64
    local appendToFirst = n > 64 and n < 128
    if appendToFirst then
        k = 1
        fragments[k] = sep
    end
    for i = appendToFirst and 65 or 1, last, 64 do
        k = k + 1
        fragments[k] = catSep64(sep, i + 63 == n and "" or sep, unpack(list, i, i + 63))
    end
    for i = last + 1, n do
        k = k + 1
        fragments[k] = list[i]
        if i < n and sep ~= "" then
            k = k + 1
            fragments[k] = sep
        end
    end
    while k > 1 do
        local full = k + (64 - k % 64) % 64
        for i = k + 1, full do
            fragments[i] = ""
        end
        local m = 0
        for i = 1, full, 64 do
            m = m + 1
            fragments[m] = cat64(unpack(fragments, i, i + 63))
        end
        for i = m + 1, full do
            fragments[i] = nil
        end
        k = m
    end
    local text = fragments[1]
    fragments[1] = nil
    if appendToFirst then
        return catSep64(sep, text, unpack(list, 1, 64))
    end
    return tostring(text)
end

-- Daily price records (h.days) keep the day's prices (m, min) and, per source, those of shared
-- scans (cm, cmin) and of the player's own (lm, lmin). Most records have one source, whose prices
-- are then the record's own. Such a record is saved without that pair and with a number in the
-- list position (1: shared, 2: own, 3: both): a shared record has four named keys, and the
-- client gives it four slots instead of eight (D.fitSave packs them at logout). Read the source
-- prices through these, and open a record before changing its m or min.
local SOURCE = { cm = 1, cmin = 1, lm = 2, lmin = 2 }
local function packed(d, bit)
    local flag = d[1]
    return flag == bit or flag == 3
end
function U.dayField(d, field)
    local v = d[field]
    if v == nil then
        local bit = SOURCE[field]
        if bit and packed(d, bit) then
            return (field == "cm" or field == "lm") and d.m or d.min
        end
    end
    return v
end
function U.dayShared(d)
    return d.cm ~= nil or d.cmin ~= nil or packed(d, 1)
end
function U.dayCm(d)
    return U.dayField(d, "cm")
end
function U.dayLm(d)
    return U.dayField(d, "lm")
end
function U.dayLmin(d)
    return U.dayField(d, "lmin")
end
function U.dayOpen(d)
    local flag = d[1]
    if flag == 1 or flag == 2 or flag == 3 then
        d[1] = nil
        if flag ~= 2 then
            if d.cm == nil then
                d.cm = d.m
            end
            if d.cmin == nil then
                d.cmin = d.min
            end
        end
        if flag ~= 1 then
            if d.lm == nil then
                d.lm = d.m
            end
            if d.lmin == nil then
                d.lmin = d.min
            end
        end
    end
    return d
end
function U.dayPack(d)
    if d[1] ~= nil then
        return
    end
    local flag = 0
    if d.cm ~= nil and d.cm == d.m and d.cmin == d.min then
        flag = 1
    end
    if d.lm ~= nil and d.lm == d.m and d.lmin == d.min then
        flag = flag + 2
    end
    if flag > 0 then
        if flag ~= 2 then
            d.cm, d.cmin = nil, nil
        end
        if flag ~= 1 then
            d.lm, d.lmin = nil, nil
        end
        d[1] = flag
    end
end

function U.copy(t)
    if type(t) ~= "table" then
        return t
    end
    local out = {}
    for k, v in pairs(t) do
        out[k] = U.copy(v)
    end
    return out
end

-- The name in a saved or copied text; nil for what stood in for it while the game had not loaded the
-- item yet: its number ("item:4278") or its key.
function U.realName(name, key)
    if type(name) ~= "string" or name == "" or name == key or name:find("^item:%d+$") then
        return nil
    end
    return name
end

-- GetItemInfo moved to C_Item on the WoW Forever client; the global may be missing.
-- The call itself is the capability adapter's (Compat.itemInfo).
function U.itemInfo(id)
    return F.Compat.itemInfo(id)
end
