-- The Farm pages of the Classic window, and a small window of their own for the open world: the Classic
-- window is a tab of the game's auction house, so away from it there was nothing to open.
ForeverFlip.UI.common.classicFarm = true -- by this name filesMissing (Core.lua) asks for the file
ForeverFlip.classicWindow(function()
    local UI = ForeverFlip.UI
    local S = UI.shared
    local F, U, L = S.F, S.U, S.L
    local text, button = S.text, S.button
    local V = F.FarmView
    local C = UI.common.farm

    V.NONE = UI.common.none()

    local FONTS = { strong = "GameFontNormal", text = "GameFontHighlightSmall", small = "GameFontHighlightSmall" }

    -- The controls of the game's own look for UI.common.farmSheet; `more` = what differs between the windows.
    local function kit(more)
        local o = {
            text = function(parent, kind)
                return text(parent, FONTS[kind])
            end,
            button = function(parent, words, click)
                return button(parent, words, 90, click)
            end,
            -- The auction house's category button, as wide as its words need.
            tab_ = function(parent, words, click)
                local b = S.tabButton(parent, words, "GameFontNormalSmall")
                b:SetScript("OnClick", click)
                function b.choose(on)
                    b.selected:SetShown(on)
                end
                return b
            end,
            -- As the period buttons of Analytics: the chosen one is off.
            chip = function(parent, _, click)
                local b = button(parent, "Time", 58, click)
                b:SetHeight(20)
                function b.say(words)
                    b:SetWidth(120) -- the sheet cuts it to the words after; in less room they would shrink
                    b:SetText(words)
                end
                function b.choose(on)
                    b:SetEnabled(not on)
                end
                return b
            end,
            check = function(parent, click)
                local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
                box:SetSize(24, 24)
                UI.skin("check", box)
                box:SetScript("OnClick", click)
                return box
            end,
        }
        for key, value in pairs(more) do
            o[key] = value
        end
        return o
    end
    UI.common.farm.classicKit = kit

    local function bind(row, key)
        row.key = key
    end
    local function lists(columns, rows)
        return function(area)
            return (C.tableList(area, columns, rows, { bind = bind }))
        end
    end

    -- The table of the shared pages with this window's widths: { [field] = width }, in the order of C.COLUMNS.
    local function columns(widths)
        local out = {}
        for kind, wide in pairs(widths) do
            local list = {}
            for _, column in ipairs(C.COLUMNS[kind]) do
                if column.field == "name" or wide[column.field] then
                    local align = column.field == "status" and "LEFT" or nil
                    list[#list + 1] = { column[1], wide[column.field], align, column[4], field = column.field }
                end
            end
            out[kind] = list
        end
        return out
    end

    -- The pages in the auction house window -----------------------------------------------------------
    -- Narrower than on Deals, because the names of patterns, places and merchants are long.
    local PAGE = columns({
        deals = { qty = 46, cost = 74, ask = 74, profit = 80, day = 52, chance = 78, status = 90 },
        zones = { cost = 90, profit = 100, minutes = 70, status = 100 },
        places = { best = 130, profit = 120, status = 100 },
        servers = { ask = 80, house = 150, there = 80, day = 62, chance = 90 },
    })
    local WIDTH, HEIGHT = 642, 430
    local page
    function UI.createFarm(p)
        local frame = CreateFrame("Frame", nil, p)
        frame:SetPoint("TOPLEFT")
        frame:SetSize(WIDTH, HEIGHT)
        page = C.sheet(kit({
            frame = frame,
            width = WIDTH,
            height = HEIGHT,
            side = 170,
            under = 24,
            facts = 25,
            say = 26,
            line = 22,
            place = true,
            wholeGold = true,
            list = lists(PAGE, 14),
            go = function(view)
                UI.show("farm:" .. view)
            end,
            sell = function()
                UI.show("sell:sale")
            end,
        }))
        UI.farmSheet = page
    end

    function UI.refreshFarm()
        page.view = UI.farmView or "all"
        page.refresh()
        UI.farmState = page
    end

    -- The window for the open world -------------------------------------------------------------------
    local SMALL = columns({
        deals = { qty = 56, ask = 84, profit = 92, status = 92 },
        zones = { profit = 100, minutes = 66, status = 96 },
        places = { best = 110, profit = 110, status = 90 },
        servers = { ask = 84, house = 130, there = 84 },
    })
    local AWAY, ROWS = 520, 13

    -- My results of Analytics (F.Analytics.results) as a page of the same sheet.
    SMALL.results = {
        { "Name", field = "name" },
        { "Profit", 92, field = "profit" },
        { "Earned", 84, field = "earned" },
        { "Sold", 66, field = "sold" },
        { "Return", 84, field = "roi" },
    }
    V.days.results = 7
    function C.CELLS.earned(row)
        return C.money(row.earned)
    end
    function C.CELLS.sold(row)
        return tostring(row.sold)
    end
    function C.CELLS.roi(row)
        return row.roi and string.format("%+d%%", U.percent(row.roi)) or UI.common.none()
    end

    local function results()
        local days = V.days.results
        local r = F.Analytics.results(days)
        local rows = {}
        for i, e in ipairs(r.items or {}) do
            local item = U.parseKey(e.key)
            rows[i] = {
                id = e.key,
                key = e.key,
                kind = "loot",
                item = item and item.id,
                name = S.nameOf(e.key, nil, e.name),
                profit = e.profit,
                counts = true,
                earned = e.earned > 0 and e.earned or nil,
                sold = e.sales,
                roi = e.roi,
            }
        end
        local sum = U.money(math.abs(r.profit))
        local word = r.profit >= 0 and UI.C.good .. L("Earned") .. " " .. sum .. "|r"
            or UI.C.bad .. L("Lost") .. " " .. sum .. "|r"
        return {
            view = "results",
            rows = rows,
            columns = "results",
            count = string.format(L("Items: %s"), #rows),
            profit = r.profit,
            span = "days",
            facts = {},
            buttons = {},
            empty = L("No sales or losses in this period yet."),
            say = days == 1 and string.format(L("%s today"), word)
                or string.format(L("%s in %d days (%s a day)"), word, days, U.money(math.floor(math.abs(r.perDay)))),
            hint = string.format(L("Spent on purchases: %s (%d buys)"), U.money(r.spent), r.buys),
        }
    end

    local PARTS = {
        { id = "farm", label = "Farm", views = { "all", "gather", "vendors", "map", "run", "runs" } },
        { id = "analytics", label = "Analytics", views = { "results", "loot" } },
    }
    local away

    -- A tab under the window, like the ones of the game's own windows.
    local function lowerTab(w, i, part)
        local ok, tab = pcall(CreateFrame, "Button", "ForeverFlipFarmTab" .. i, w, "PanelTabButtonTemplate")
        if not ok then
            tab = CreateFrame("Button", "ForeverFlipFarmTab" .. i, w, "CharacterFrameTabButtonTemplate")
        end
        tab:SetText(L(part.label))
        UI.skin("tab", tab)
        tab:SetPoint(
            "TOPLEFT",
            i == 1 and w or w.lower[i - 1],
            i == 1 and "BOTTOMLEFT" or "TOPRIGHT",
            i == 1 and 12 or 3,
            i == 1 and 2 or 0
        )
        if PanelTemplates_TabResize then
            pcall(PanelTemplates_TabResize, tab, 0)
        end
        tab:SetScript("OnClick", function()
            F.Engine.input()
            w.part = part
            UI.refreshFarmAway()
        end)
        w.lower[i] = tab
        return tab
    end

    local function createAway()
        local w = S.window("ForeverFlipFarm", AWAY, AWAY, "Forever Flip")
        w.remember = "farmAt"
        if UISpecialFrames then
            table.insert(UISpecialFrames, "ForeverFlipFarm") -- Escape closes it
        end
        local back = S.inset(w, "auctionhouse-background-index")
        back:SetPoint("TOPLEFT", 6, -58)
        back:SetPoint("BOTTOMRIGHT", -6, 6)
        w.lower = {}
        for i, part in ipairs(PARTS) do
            local frame = CreateFrame("Frame", nil, back)
            frame:SetPoint("TOPLEFT", w, "TOPLEFT", 12, -32)
            frame:SetSize(AWAY - 24, AWAY - 44)
            part.frame = frame
            part.sheet = C.sheet(kit({
                frame = frame,
                width = AWAY - 24,
                height = AWAY - 44,
                views = part.views,
                tabLeft = 50,
                tab = 21,
                side = 150,
                under = 46,
                facts = 27,
                say = 40,
                line = 22,
                place = true,
                list = lists(SMALL, ROWS),
                page = function(view)
                    return view == "results" and results() or V.page(view)
                end,
                sell = function()
                    F.Engine.notify(L("Sell opens at the auction house."))
                end,
            }))
            lowerTab(w, i, part)
        end
        w.part = PARTS[1]
        w:SetScript("OnShow", function()
            UI.refreshFarmAway()
        end)
        w:Hide()
        away = w
        UI.farmAway = w
        return w
    end

    function UI.refreshFarmAway()
        local w = away
        if not (w and w:IsShown()) then
            return
        end
        for i, part in ipairs(PARTS) do
            part.frame:SetShown(part == w.part)
            local change = part == w.part and PanelTemplates_SelectTab or PanelTemplates_DeselectTab
            if change then
                change(w.lower[i])
            end
        end
        w.part.sheet.refresh()
    end

    -- Opens a page of it; without one the window opens where it was, or closes.
    function UI.openFarmAway(view)
        local w = away or createAway()
        if view then
            V.opened(view)
            w.part = view == "loot" and PARTS[2] or PARTS[1]
            w.part.sheet.view = view
        elseif w:IsShown() then
            w:Hide()
            return
        end
        if not w:IsShown() then
            local at = F.db.settings[w.remember]
            w:ClearAllPoints()
            if type(at) == "table" then
                w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at.x, at.y)
            else
                w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
            end
            UI.common.showWindow(w)
        end
        UI.refreshFarmAway()
    end

    -- A run, its loot or a new word about a zone, while the window is open in the world.
    for _, event in ipairs({ "farmPlan", "farmRun", "farmLoot", "farmWay", "farmOthers" }) do
        F.Engine.listen(event, function()
            if away and away:IsShown() then
                UI.refreshFarmAway()
            end
        end)
    end
end)
