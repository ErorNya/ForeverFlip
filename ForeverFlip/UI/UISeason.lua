-- The season in the windows of both looks: the snow on the coin and the card of the closing year.
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L

local coins = {}

function UI.common.coinFile()
    return "Interface\\AddOns\\ForeverFlip\\Media\\" .. (F.Season.look() and "Logo-winter" or "Logo")
end

-- Every coin of the addon is painted here, so the switch in Settings changes the ones already drawn.
function UI.common.coin(texture)
    coins[#coins + 1] = texture
    texture:SetTexture(UI.common.coinFile(), nil, nil, "TRILINEAR")
end

-- Snowflakes that stand still, faint enough to read a word over them: { x from the right edge, y, size }.
local flakes = {}
function UI.common.flakes(parent, spots)
    for _, spot in ipairs(spots) do
        local t = parent:CreateTexture(nil, "ARTWORK")
        t.ff = true
        t:SetTexture("Interface\\AddOns\\ForeverFlip\\Media\\Snowflake", nil, nil, "TRILINEAR")
        t:SetVertexColor(0.84, 0.87, 1, 0.2)
        t:SetSize(spot[3], spot[3])
        t:SetPoint("CENTER", parent, "RIGHT", spot[1], spot[2])
        t:SetShown(F.Season.look())
        flakes[#flakes + 1] = t
    end
end

-- A line under the name in the minimap button's tooltip.
function UI.common.greet(tip)
    local words = F.Season.greeting()
    if words then
        tip:AddLine(L(words), 0.72, 0.84, 1)
    end
end

function UI.common.paintCoins()
    for _, texture in ipairs(coins) do
        texture:SetTexture(UI.common.coinFile(), nil, nil, "TRILINEAR")
    end
    for _, texture in ipairs(flakes) do
        texture:SetShown(F.Season.look())
    end
    if UI.broker then
        UI.broker.icon = UI.common.coinFile()
    end
end

-- Analytics, "2026 in gold": the closing year in one small window.
function UI.common.showYear()
    local y = F.Season.year()
    if not y then
        return
    end
    local title = string.format(L("%d in gold"), y.year)
    local days = string.format(L("%d sales on %d days"), y.sales, y.days)
    -- Coins are pictures, which a copied text cannot hold: `money` writes the sums for the window or the copy.
    local function best(money)
        local lines = {}
        if y.best then
            lines[1] =
                string.format(L("Best day: %s, %s profit."), UI.common.dayMonth(y.best.day), money(y.best.profit))
        end
        if y.item then
            local name = S.nameOf(y.item.key, nil, y.item.name)
            lines[#lines + 1] =
                string.format(L("Best item: %s, %s profit."), U.linkTitle(name) or name, money(y.item.profit))
        end
        return lines
    end
    local note = best(U.money)
    note[#note + 1] = L("All your characters on this realm, since you installed Forever Flip.")
    UI.common.ask("FOREVERFLIP_YEAR", {
        name = "Analytics",
        title = title,
        item = { glyph = "coins", name = string.format(L("Profit %s"), U.money(y.profit)), detail = days },
        note = table.concat(note, "\n"),
        glyph = "trending-up",
        cancel = "Close",
        accept = "Copy text",
        onAccept = function()
            local copy = best(U.plainMoney)
            table.insert(copy, 1, "Forever Flip, " .. title)
            table.insert(copy, 2, string.format(L("Profit %s"), U.plainMoney(y.profit)) .. ", " .. days)
            UI.showText(title, table.concat(copy, "\n"))
        end,
    })
end

UI.common.WINTER_TIP =
    "Snow on the Forever Flip coin, snowflakes in the window and greetings for Winter Veil and the New Year."
UI.common.YEAR_TIP = "Your profit, sales, best day and best item of the year. Here until 4 January."
