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
    sure = { "sure", "шанс" },
    day = { "day", "день" },
}
local MONEY = { profit = true, cost = true, each = true }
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
    local out = { words = {}, terms = {} }
    for word in U.searchText(text or ""):gmatch("%S+") do
        local name, sign, value = word:match("^([^<>=]*)([<>]=?)(.+)$")
        local field = name and FIELD_OF[name]
        local limit = field and amount(field, value)
        if limit then
            out.terms[#out.terms + 1] = { field = field, sign = sign, limit = limit }
        else
            out.words[#out.words + 1] = word
        end
    end
    return (out.words[1] or out.terms[1]) and out or nil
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

-- `about` is the text the words are looked for in; `figure(field)` gives a figure of the deal, asked
-- only for the fields the filter names.
function Filter.matches(filter, about, figure)
    about = U.searchText(about)
    for _, word in ipairs(filter.words) do
        if not about:find(word, 1, true) then
            return false
        end
    end
    for _, term in ipairs(filter.terms) do
        if not holds(figure(term.field), term.sign, term.limit) then
            return false
        end
    end
    return true
end
