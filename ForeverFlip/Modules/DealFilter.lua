-- The quick filter over a list of deals: "silk >5g roi>30 vendor". A word is looked for in the name
-- and in the kind of the deal, a comparison is set against one of its figures, and a deal has to pass
-- all of them. Pure: the page gives the figures, nothing here asks the game.
local F = ForeverFlip
local U = F.Util
local Filter = {}
F.DealFilter = Filter

-- What stands before the sign, in both languages of the addon; nothing means the profit.
local FIELDS = {
    profit = { "", "profit", "прибуток" },
    roi = { "roi", "return", "дохід" },
    cost = { "cost", "сума" },
    each = { "each", "price", "ціна" },
    qty = { "qty", "к-ть", "кількість" },
    saleChance = { "chance", "шанс" },
    day = { "day", "день" },
}
local MONEY = { profit = true, cost = true, each = true }
-- Leave these until last because an uncached estimate needs the item's history.
local WORKED_OUT = { saleChance = true, day = true }
local FIELD_OF = {}
for field, names in pairs(FIELDS) do
    for _, name in ipairs(names) do
        FIELD_OF[name] = field
    end
end

-- "5з20с" as a Ukrainian player types it.
local COINS = { ["з"] = "g", ["с"] = "s", ["м"] = "c" }
local function amount(field, text)
    if MONEY[field] then
        return U.parseMoney(text:gsub("[\208\209][\128-\191]", COINS), true)
    end
    return tonumber((text:gsub("%%$", ""):gsub(",", ".")))
end

-- nil for an empty text. A comparison it cannot read stays a word: it then matches no name, and the
-- empty list tells the player so instead of showing everything.
function Filter.parse(text)
    local out = { words = {}, terms = {}, late = {} }
    for word in U.searchText(text or ""):gmatch("%S+") do
        local name, sign, value = word:match("^([^<>=]*)([<>]=?)(.+)$")
        local field = name and FIELD_OF[name]
        local limit = field and amount(field, value)
        if limit then
            local terms = WORKED_OUT[field] and out.late or out.terms
            terms[#terms + 1] = { field = field, sign = sign, limit = limit }
        else
            out.words[#out.words + 1] = word
        end
    end
    return (out.words[1] or out.terms[1] or out.late[1]) and out or nil
end

local function holds(value, sign, limit)
    if not U.finite(value) then
        return false -- not known: it cannot be said to pass
    elseif sign == ">" then
        return value > limit
    elseif sign == "<" then
        return value < limit
    elseif sign == ">=" then
        return value >= limit
    end
    return value <= limit
end

local function allHold(terms, figure)
    for _, term in ipairs(terms) do
        if not holds(figure(term.field), term.sign, term.limit) then
            return false
        end
    end
    return true
end

-- `about()` gives the text the words are looked for in, `figure(field)` a figure of the deal. Sale chance and
-- Est./day are asked last whatever the player typed first, because they take the longest.
function Filter.matches(filter, about, figure)
    if not allHold(filter.terms, figure) then
        return false
    end
    if filter.words[1] then
        local text = U.searchText(about())
        for _, word in ipairs(filter.words) do
            if not text:find(word, 1, true) then
                return false
            end
        end
    end
    return allHold(filter.late, figure)
end
