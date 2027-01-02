-- The card of a run on the screen: an arrow to the next stop, what the run is worth so far, the last stops and the
-- few questions a run can ask. Both windows use it; Classic draws it with the game's own frame and buttons.
-- Clicks go through it to the game, except on the arrow (it moves the card) and the buttons.
local UI = ForeverFlip.UI
local S = UI.shared
local F, U, L = S.F, S.U, S.L
-- Classic has a button and icons of its own, so they are read when used.
local function button(...)
    return UI.shared.button(...)
end
local function icon(id)
    return UI.shared.icon(id)
end
local Farm, T, V, P = F.Farm, F.FarmTrip, F.FarmView, F.FarmPlan
local R = {}
UI.common.farmRun = R

local WIDTH, HEIGHT, STRIP = 336, 116, 36
local INK = {
    good = { 0.565, 0.847, 0.482 },
    warn = { 1, 0.792, 0.443 },
    bad = { 1, 0.58, 0.525 },
    soft = { 0.69, 0.69, 0.69 },
    grey = { 0.353, 0.353, 0.353 },
    off = { 0.49, 0.49, 0.49 },
    white = { 0.93, 0.93, 0.93 },
    mark = { 0.2, 0.2, 0.2 },
    ring = { 0.416, 0.416, 0.416 },
}
local CROWD = { quiet = "good", some = "warn", busy = "bad", none = "soft" }

local function set()
    return F.db.settings
end

-- A text in the look of the window: its own font in the Modern one, the game's in Classic.
local function words(parent, size, ink, strong)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local theme = UI.theme
    if theme then
        local key = "ForeverFlipRun" .. (strong and "Strong" or "") .. tostring(size):gsub("%.", "_")
        fs:SetFontObject((strong and theme.strong or theme.text)(key, size, theme.rgb.white))
    else
        local file, _, flags = fs:GetFont()
        if file then
            fs:SetFont(file, size, flags or "")
        end
    end
    fs:SetTextColor(ink[1], ink[2], ink[3])
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function dye(text, ink)
    text:SetTextColor(ink[1], ink[2], ink[3])
end

local function fill(texture, ink)
    texture:SetColorTexture(ink[1], ink[2], ink[3], 1)
end

local function ground(frame, ink)
    local theme = UI.theme
    if theme then
        theme.panel(frame, ink or theme.rgb.panel, theme.rgb.line)
    elseif frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        local c = ink or { 0.05, 0.05, 0.05 }
        frame:SetBackdropColor(c[1], c[2], c[3], 0.95)
    end
end

local function plate(parent)
    return CreateFrame("Frame", nil, parent, not UI.theme and BackdropTemplateMixin and "BackdropTemplate" or nil)
end

-- What the card says
local function groupOf(what)
    return type(what) == "number" and Farm.group(what) or what
end

local STANDS = { ore = 2770, herb = 2447, both = 2770, cloth = 2589, fish = 6291, skin = 2318 }
local COINS = 133784
local function iconOf(run)
    local buy, shop = T.errand(), T.shop()
    local good = shop and shop.offer and shop.offer.id or buy and buy.items[1]
    if good then
        return icon(good)
    elseif run.what == "shop" then
        return COINS -- to the auction house with what was bought
    elseif type(run.what) == "number" then
        return icon(run.what)
    end
    for key in pairs(run.loot) do
        local id = tonumber(tostring(key):match("^%a+:(%d+)"))
        if id and (run.got[id] or Farm.takes(run.what, id)) then
            return icon(id)
        end
    end
    return icon(STANDS[run.what] or 2770)
end

local function mailbox()
    local box = T.nearestBox("mail")
    return box and box.zone, box and Farm.count(math.floor(box.yards + 0.5))
end

local function finish()
    Farm.finish()
    V.newRun()
    UI.common.farm.openAt("run")
end
R.finish = finish

local function money(copper)
    return U.tableMoney(V.round(copper))
end

local ASK = {}
function ASK.paused(run)
    local buttons = {
        { L("Resume"), Farm.resume, true },
        run.paused == "left" and { L("Finish"), finish } or nil,
    }
    if run.paused == "left" and not Farm.mine(run) then
        return L("A run of another character"),
            L("Resume starts the same one for this character. The other run waits on the Run page."),
            buttons,
            true
    elseif run.paused == "left" then
        return L("Paused since you left the game"),
            string.format(
                L("Your loot and %s min are kept. /reload does not stop a run, only leaving the game does."),
                math.floor(run.secs / 60 + 0.5)
            ),
            buttons,
            true
    end
    return L("Paused"), L("Time and gold an hour do not count."), buttons, true
end

function ASK.full()
    local zone, yards = mailbox()
    local lead = zone and { L("Lead me there"), T.toMail, true } or nil
    return L("Your bags are full"),
        zone and string.format(L("The nearest mailbox is in %s, %s yards."), zone, yards) or L(
            "Make room for more, or finish the run."
        ),
        { lead or { L("Finish"), finish, true }, lead and { L("Finish"), finish } or nil }
end

function ASK.time(run)
    local zone = mailbox()
    local worth = string.format(L("This run is worth %s."), money((Farm.worthNow())))
    return string.format(L("%s minutes are up"), math.floor(run.limit / 60 + 0.5)),
        zone and worth .. " " .. string.format(L("The nearest mailbox is in %s."), zone) or worth,
        {
            { L("Finish"), finish, true },
            {
                L("10 min more"),
                function()
                    run.limit = run.secs + 600
                    F.Engine.emit("farmRun")
                end,
            },
            { L("No limit"), Farm.noLimit },
        },
        true
end

function ASK.crowded(run)
    local rate = Farm.rateOf(run.map, run.what)
    local others = F.FarmShare.others(run.map, run.what)
    local head
    local loop = T.trail and #T.trail.stops or 0
    if others and others >= T.BUSY then
        head = string.format(L("%s others farm here now"), others)
    elseif loop > 0 and run.empty >= loop then
        head = string.format(L("The whole loop was empty: %s stops"), loop)
    else
        local part = T.odds(run.map, run.what)
        local usual = part and 1 / part or rate and (rate.found or 0) > 0 and rate.stops / rate.found or 3
        head = string.format(
            L("%s empty stops in a row, usually %s or %s"),
            run.empty,
            math.max(1, math.floor(usual) - 1),
            math.max(2, math.floor(usual))
        )
    end
    local buttons = {
        {
            L("Stay here"),
            function()
                run.stay = true
                F.Engine.emit("farmRun")
            end,
        },
    }
    local other = P.elsewhere(run)
    if T.layered() then
        table.insert(buttons, 1, {
            L("Other layer"),
            function()
                run.layer = "wanted"
                F.Engine.emit("farmRun")
            end,
            not other,
        })
    end
    if not other then
        local note = T.layered() and "Someone may farm the same way. Another layer of this zone has veins of its own."
            or "Someone may farm the same way. No better zone is known now."
        return head, L(note), buttons
    end
    local minutes = P.time()
    local hour = (other.about or "") .. money((other.profit or 0) * 60 / (minutes > 0 and minutes or 60))
    local place = Farm.placeName(other.map)
    table.insert(buttons, 1, {
        string.format(L("Switch to %s"), place),
        function()
            P.switch(other)
        end,
        true,
    })
    local text = P.crowd(other.map, other.what).cls == "quiet" and L("%s in %s pays %s an hour and it is quiet there.")
        or L("%s in %s pays %s an hour.")
    return head, string.format(text, other.name, place, hour), buttons
end

-- The game alone moves a player to another layer, when he joins the group of someone who is there.
function ASK.layer(run)
    local stay = {
        L("Stay here"),
        function()
            run.layer, run.stay = nil, true
            F.Engine.emit("farmRun")
        end,
    }
    if run.layer == "soon" then
        return L("The game moves you to another layer"),
            L("Click its message over the chat to go at once. It waits while you fight."),
            { stay },
            true
    end
    local text = L("Join the group of someone on another layer, and the game offers to move you there.")
    if T.called() then
        return L("Asked in General"), text, { stay }, true
    elseif not F.Compat.generalChannel() then
        return L("Another layer has other veins"), text, { stay }, true
    end
    return L("Another layer has other veins"),
        text .. "\n" .. string.format(L('Says in General: "%s"'), T.layerCall()),
        { { L("Ask in General"), T.callLayer, true }, stay },
        true
end

-- Why a good the merchant has is not worth buying: the headline, and the text with its name and price.
local WHY = {
    poor = { "It does not pay now", "%s costs %s here and sells for about %s." },
    gold = { "Not enough gold", "%s costs %s here. That is over your gold or your spending limits." },
    rare = { "Too few sales", "%s costs %s here and sells too rarely to buy it now." },
}

function ASK.shop()
    local shop = T.shop()
    local why = WHY[shop.kind]
    if why then
        local quote = Farm.quoteID(shop.item)
        return L(why[1]),
            string.format(L(why[2]), Farm.nameOf(shop.item), money(shop.price), quote.ask and money(quote.ask) or "?"),
            { { L("OK"), T.shopDone, true } },
            true
    elseif shop.kind ~= "stock" then
        local out = shop.kind == "out"
        local loop = Farm.run().what ~= "shop"
        local head = out and (loop and "Sold out. On to the loop." or "Sold out")
            or (loop and "Not sold here. On to the loop." or "Not sold here")
        return L(head),
            L(
                out and "The addon remembers it and asks again when it is likely back."
                    or "The addon will not send you here for it in the next 30 days."
            ),
            { { L("OK"), T.shopDone, true } },
            true
    end
    local offer = shop.offer
    local name = offer.name or Farm.nameOf(offer.id)
    local each = U.tableMoney(math.floor(offer.each or 0))
    local text = offer.shop and string.format(L("%s is on your shopping list."), name)
        or string.format(L(offer.dust and "%s: +%s each when disenchanted." or "%s: +%s each."), name, each)
    if offer.left > 0 then
        text = text .. " " .. string.format(L("In stock: %s"), offer.left) .. "."
    end
    local cost = U.tableMoney(math.ceil(offer.unit * offer.qty))
    return string.format(L("Worth buying here: %s"), shop.count),
        text,
        {
            {
                string.format(L("Buy %s for %s"), offer.qty, cost),
                function()
                    local ok, reason = F.Merchant.buy(offer)
                    if not ok and reason then
                        F.Engine.notify(reason)
                    end
                end,
                true,
            },
            { L("Skip"), T.shopDone },
        }
end

function ASK.track(run)
    local off = T.untracked()
    return string.format(L("%s is off"), off and off.name or ""),
        L("Without it the game marks nothing on the minimap."),
        {
            {
                L("Turn it on"),
                function()
                    F.Compat.track(off.index, true)
                    F.Engine.emit("farmRun")
                end,
                true,
            },
            {
                L("Not now"),
                function()
                    run.blind = true
                    F.Engine.emit("farmRun")
                end,
            },
        },
        true
end
R.ASK = ASK

-- Its place
-- Until it is moved the card stands in the lower right corner, where the game shows its tooltips: clear of the menu
-- and the bags along the bottom and of the action bars some players keep along the side.
local function corner()
    local right, up = 12, 90
    local wide, scale = UIParent:GetWidth(), UIParent:GetEffectiveScale()
    for _, name in ipairs({ "MicroMenuContainer", "BagsBar", "MultiBarRight", "MultiBarLeft" }) do
        local bar = _G[name]
        if type(bar) == "table" and bar.GetRect and bar:IsVisible() then
            local left, low, w, h = bar:GetRect()
            local own = bar:GetEffectiveScale()
            if U.finite(left) and U.finite(low) and U.finite(w) and U.finite(h) and U.finite(own) then
                local by = own / scale
                left, low, w, h = left * by, low * by, w * by, h * by
                if w >= h and left + w > wide - WIDTH and low < 90 then
                    up = math.max(up, math.min(low + h + 8, 200))
                elseif w < h and left > wide - 200 and low < up + HEIGHT then
                    right = math.max(right, wide - left + 8)
                end
            end
        end
    end
    return right, up
end

local function stand(w)
    local at = set().farmPlace
    w:ClearAllPoints()
    if type(at) == "table" and tonumber(at[1]) and tonumber(at[2]) then
        w:SetPoint("CENTER", UIParent, "CENTER", tonumber(at[1]), tonumber(at[2]))
    else
        local right, up = corner()
        w:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -right, up)
    end
end

local function drop(w)
    w:StopMovingOrSizing()
    if w.SetUserPlaced then
        w:SetUserPlaced(false)
    end
    local x, y = w:GetCenter()
    local midX, midY = UIParent:GetCenter()
    if U.finite(x) and U.finite(y) and U.finite(midX) and U.finite(midY) then
        set().farmPlace = { math.floor(x - midX + 0.5), math.floor(y - midY + 0.5) }
    end
    stand(w)
    R.refresh()
end

-- The card moves by any part of it that is not a button.
local function handle(w, part)
    part:EnableMouse(true)
    part:RegisterForDrag("LeftButton")
    part:SetScript("OnDragStart", function()
        if set().farmLock ~= true then
            w:StartMoving()
        end
    end)
    part:SetScript("OnDragStop", function()
        drop(w)
    end)
end

local function openMap()
    local run = Farm.run()
    if run then
        UI.common.farm.openRunMap(run)
    end
end

local card
local function pressed(act)
    return function()
        F.Engine.input()
        act()
        R.refresh()
    end
end

local function build()
    local theme = UI.theme
    local w = CreateFrame(
        "Frame",
        "ForeverFlipRun",
        UIParent,
        not theme and BackdropTemplateMixin and "BackdropTemplate" or nil
    )
    w:SetFrameStrata("MEDIUM")
    w:SetSize(WIDTH, HEIGHT)
    w:SetMovable(true)
    w:SetClampedToScreen(true)
    ground(w)
    w.edge = w:CreateTexture(nil, "ARTWORK", nil, 1)
    local inset = theme and 1 or 4
    w.edge:SetPoint("TOPLEFT", inset, -inset)
    w.edge:SetPoint("BOTTOMLEFT", inset, inset)
    w.edge:SetWidth(3)

    handle(w, w)
    w.through, w.known = false, false

    local grip = CreateFrame("Button", nil, w)
    grip.back = grip:CreateTexture(nil, "BACKGROUND", nil, 2)
    grip.back:SetAllPoints()
    grip.back:SetColorTexture(0.055, 0.055, 0.055, theme and 1 or 0.6)
    handle(w, grip)
    UI.tip(grip, nil, "Drag to move the card. Settings > Farm locks it.")
    w.grip = grip
    w.arrow = grip:CreateTexture(nil, "ARTWORK")
    w.arrow:SetTexture(UI.common.farmMap.ARROW, nil, nil, "TRILINEAR")
    w.arrow:SetPoint("CENTER")

    w.dist = words(w, 25, INK.white, true)
    w.worth = words(w, 16, INK.good, true)
    w.worth:SetJustifyH("RIGHT")
    w.icon = w:CreateTexture(nil, "ARTWORK")
    w.name = words(w, 12, INK.white)
    w.rate = words(w, 12, INK.soft)
    w.rate:SetJustifyH("RIGHT")
    w.crowd = words(w, 12, INK.soft)
    w.time = words(w, 12, INK.soft)
    w.time:SetJustifyH("RIGHT")
    w.marks = {}
    local row = CreateFrame("Frame", nil, w)
    row:SetHeight(8)
    w.row = row
    for i = 1, Farm.LAST do
        local rim = row:CreateTexture(nil, "ARTWORK", nil, 1)
        local hole = row:CreateTexture(nil, "ARTWORK", nil, 2)
        hole:SetColorTexture(0.09, 0.09, 0.09, 1)
        hole:SetPoint("TOPLEFT", rim, "TOPLEFT", 1, -1)
        hole:SetPoint("BOTTOMRIGHT", rim, "BOTTOMRIGHT", -1, 1)
        w.marks[i] = { rim = rim, hole = hole }
    end

    -- The question under the card, with its answers.
    local ask = plate(w)
    handle(w, ask)
    ask.head = words(ask, 13, INK.white, true)
    ask.head:SetWordWrap(true)
    ask.head:SetPoint("TOPLEFT", 12, -10)
    ask.head:SetWidth(WIDTH - 24)
    ask.text = words(ask, 12, INK.soft)
    ask.text:SetWordWrap(true)
    ask.text:SetPoint("TOPLEFT", ask.head, "BOTTOMLEFT", 0, -4)
    ask.text:SetWidth(WIDTH - 24)
    ask.buttons = {}
    for i = 1, 3 do
        ask.buttons[i] = button(ask, "OK", 60, function()
            local b = ask.buttons[i]
            if b.act then
                F.Engine.input()
                b.act()
                R.refresh()
            end
        end)
    end
    w.ask = ask

    -- What a run can be told, shown while the pointer is over the card.
    local bar = CreateFrame("Frame", nil, w)
    bar:SetSize(WIDTH, 26)
    bar.buttons = {
        button(bar, "Skip stop", 60, pressed(T.skip)),
        button(bar, "Map", 50, pressed(openMap)),
        button(
            bar,
            "Pause",
            60,
            pressed(function()
                local run = Farm.run()
                if run and run.paused then
                    Farm.resume()
                else
                    Farm.pause("you")
                end
            end)
        ),
        button(
            bar,
            "Smaller",
            60,
            pressed(function()
                set().farmSmall = set().farmSmall ~= true
            end)
        ),
        button(bar, "Finish", 60, pressed(finish)),
    }
    for _, list in ipairs({ ask.buttons, bar.buttons }) do
        for _, b in ipairs(list) do
            b.labelPad = 14
            if theme then
                b:SetHeight(24)
                theme.variant(b, nil, true)
            end
        end
    end
    bar:Hide()
    w.bar = bar
    w:Hide()
    R.frame = w
    return w
end

-- Shares the width of the card between the buttons, each at least as wide as its words.
local function spread(list, from, y, whole)
    local need, shown = 0, {}
    for _, b in ipairs(list) do
        if b:IsShown() then
            shown[#shown + 1] = b
            b.share = (UI.labelWidth and tonumber((UI.labelWidth(b))) or 46) + 12
            need = need + b.share
        end
    end
    local gap = 4
    local spare = math.max(0, (whole - gap * (#shown - 1) - need) / math.max(1, #shown))
    local x = from
    for _, b in ipairs(shown) do
        b:ClearAllPoints()
        b:SetPoint("BOTTOMLEFT", x, y)
        b:SetWidth(b.share + spare)
        x = x + b.share + spare + gap
    end
end

local function arrange(w, small)
    if w.small == small then
        return
    end
    w.small = small
    w:SetHeight(small and STRIP or HEIGHT)
    local grip = w.grip
    grip:ClearAllPoints()
    grip.back:SetShown(not small)
    grip:SetPoint("LEFT", small and 8 or 11, 0)
    grip:SetSize(small and 28 or 70, small and 30 or 90)
    w.arrow:SetSize(small and 24 or 54, small and 24 or 54)
    for _, part in ipairs({ w.dist, w.worth, w.icon, w.name, w.crowd, w.time }) do
        part:ClearAllPoints()
    end
    w.name:SetShown(not small)
    w.rate:SetShown(not small)
    w.row:SetShown(not small)
    local theme = UI.theme
    if theme then
        w.dist:SetFontObject(theme.strong("ForeverFlipRunDist" .. (small and "S" or ""), small and 16 or 25))
        w.worth:SetFontObject(theme.strong("ForeverFlipRunWorth" .. (small and "S" or ""), small and 13 or 16))
    else
        for fs, size in pairs({ [w.dist] = small and 15 or 25, [w.worth] = small and 13 or 16 }) do
            local file, _, flags = fs:GetFont()
            if file then
                fs:SetFont(file, size, flags)
            end
        end
    end
    if small then
        w.dist:SetPoint("LEFT", grip, "RIGHT", 6, 0)
        w.icon:SetSize(20, 20)
        w.icon:SetPoint("LEFT", grip, "RIGHT", 84, 0)
        w.worth:SetPoint("LEFT", w.icon, "RIGHT", 7, 0)
        w.time:SetPoint("RIGHT", -10, 0)
        w.crowd:SetPoint("RIGHT", w.time, "LEFT", -10, 0)
        return
    end
    local left = 92
    w.worth:SetPoint("TOPRIGHT", -12, -13)
    w.dist:SetPoint("TOPLEFT", left, -9)
    w.dist:SetPoint("RIGHT", w.worth, "LEFT", -8, 0)
    w.icon:SetSize(18, 18)
    w.icon:SetPoint("TOPLEFT", left, -42)
    w.rate:ClearAllPoints()
    w.rate:SetPoint("RIGHT", w, "TOPRIGHT", -12, -51)
    w.name:SetPoint("LEFT", w.icon, "RIGHT", 6, 0)
    w.name:SetPoint("RIGHT", w.rate, "LEFT", -8, 0)
    w.row:SetPoint("TOPLEFT", left, -69)
    w.row:SetPoint("RIGHT", -12, 0)
    local wide = (WIDTH - left - 12 - 3 * (Farm.LAST - 1)) / Farm.LAST
    for i, m in ipairs(w.marks) do
        m.rim:SetSize(wide, 6)
        m.rim:SetPoint("TOPLEFT", (i - 1) * (wide + 3), 0)
    end
    w.time:SetPoint("BOTTOMRIGHT", -12, 12)
    w.crowd:SetPoint("BOTTOMLEFT", left, 12)
    w.crowd:SetPoint("RIGHT", w.time, "LEFT", -8, 0)
end

-- What to look out for on the way, with the yards to it; at a landing what to do there.
local AHEAD = {
    climb = "Climb starts in %s yd",
    cave = "Cave entrance in %s yd",
    out = "Way out in %s yd",
    swim = "Water in %s yd",
    ship = "Ship in %s yd",
    zeppelin = "Zeppelin in %s yd",
    tram = "Tram in %s yd",
    lift = "Lift in %s yd",
    portal = "Portal in %s yd",
}
local TAKE = {
    ship = "Wait for the ship",
    zeppelin = "Wait for the zeppelin",
    tram = "Take the tram",
    lift = "Take the lift",
    portal = "Go through the portal",
}

-- The last line of the card: how soon an empty stop is left, the next thing on the way, else how busy the zone is. A crowd goes first. The strip has
-- room for a word, and only once it is near.
local function foot(w, run)
    local at, crowd = T.now, w.zone
    local sign = not run.paused and at and not at.here and at.sign
    local left = T.trail and T.trail.leftAt
    if not run.paused and at and at.here and at.wait then
        dye(w.crowd, INK.white)
        w.crowd:SetText(string.format(L(w.small and "next in %s s" or "Empty? Next in %s s"), at.wait))
    elseif left and not run.paused and F.Engine.uptime() - left < 5 then
        dye(w.crowd, INK.white)
        w.crowd:SetText(L(w.small and "empty" or "Empty, on to the next"))
    elseif sign and not (crowd and crowd.cls == "busy") and (not w.small or at.ahead < 100) then
        dye(w.crowd, INK.white)
        w.crowd:SetText(
            w.small and L(UI.common.farmMap.SIGNS[sign])
                or TAKE[sign] and at.ahead < 15 and L(TAKE[sign])
                or string.format(L(AHEAD[sign]), Farm.count(math.ceil(at.ahead)))
        )
    elseif crowd then
        dye(w.crowd, INK[CROWD[crowd.cls] or "soft"])
        w.crowd:SetText(crowd.cls == "quiet" and L("quiet here") or w.small and "" or crowd.t)
    end
end

-- The arrow and the distance: drawn while the player moves, the rest once a second and at every event.
local function point(w, run)
    local at = T.now
    local far = at and at.dist
    local ink = run.paused and INK.grey or at and (at.facing or at.here) and INK.good or INK.warn
    if not far then
        w.arrow:SetRotation(0)
        ink = INK.grey
        w.dist:SetText(w.known and L("Explore") or UI.common.none())
    elseif at.here then
        w.arrow:SetRotation(0)
        w.dist:SetText(L(groupOf(run.what) == "cloth" and at.kind == "node" and "Fight here" or "Here"))
    else
        w.arrow:SetRotation(at.turn or 0)
        if not at.turn then
            ink = INK.grey
        end
        w.dist:SetText(string.format(L("%s yd"), Farm.count(math.ceil(far))))
    end
    w.arrow:SetVertexColor(ink[1], ink[2], ink[3])
    foot(w, run)
end

local function fillMarks(w, run)
    local got, trail = run.marks or "", T.trail
    for i, m in ipairs(w.marks) do
        local mark = got:sub(i, i)
        local ink = mark == "1" and INK.warn or mark == "0" and INK.ring or i == #got + 1 and INK.white or INK.mark
        fill(m.rim, ink)
        m.hole:SetShown(mark == "0")
    end
    local _, had = got:gsub("1", "")
    local part = T.odds(run.map, run.what)
    local note = #got > 0
            and string.format(
                L("Last %s stops: %s had something, %s were empty. Lap %s, %s stops to go"),
                #got,
                had,
                #got - had,
                trail and trail.lap or 1,
                trail and math.max(0, #trail.stops - trail.at + 1) or 0
            )
        or w.known and string.format(
            L("Keep gathering here. The loop appears once you have %s stops."),
            F.FarmRoute.LEAST
        )
        or nil
    if part and part < 0.67 then
        local usual = string.format(L("Usually 1 stop in %s has something."), math.floor(1 / part + 0.5))
        note = note and note .. "\n" .. usual or usual
    end
    w.row.note = note
end

local function fillAsk(w, run)
    local kind = Farm.question()
    local ask = w.ask
    ask:SetShown(kind ~= nil)
    if not kind then
        ask.kind = nil
        return
    end
    local head, note, buttons, calm = ASK[kind](run)
    ask.kind = kind
    local theme = UI.theme
    if ask.calm ~= (calm or false) then
        ask.calm = calm or false
        ground(ask, calm and { 0.114, 0.11, 0.157 } or { 0.165, 0.137, 0.078 })
    end
    dye(ask.head, calm and INK.white or INK.warn)
    ask.head:SetText(head)
    ask.text:SetText(note)
    for i, b in ipairs(ask.buttons) do
        local spec = buttons[i]
        b:SetShown(spec ~= nil)
        b.act = spec and spec[2]
        if spec then
            b:SetText(spec[1])
            if theme then
                theme.variant(b, spec[3] and "primary" or nil, true)
            end
        end
    end
    local tall = (tonumber((ask.head:GetStringHeight())) or 16) + (tonumber((ask.text:GetStringHeight())) or 15)
    ask:SetSize(WIDTH, tall + 10 + 4 + 10 + 26 + 10)
    spread(ask.buttons, 12, 10, WIDTH - 24)
end

-- The buttons and the question hang under the card, or over it near the lower edge of the screen.
local function hang(w)
    local low, need = tonumber((w:GetBottom())), 0
    for _, part in ipairs({ w.ask, w.bar }) do
        need = need + (part:IsShown() and (tonumber((part:GetHeight())) or 0) + 4 or 0)
    end
    -- The usual room even when less is needed, so that the boxes do not jump from side to side.
    local over = low ~= nil and low < math.max(170, need)
    local last = w
    for _, part in ipairs({ w.ask, w.bar }) do
        if part:IsShown() then
            part:ClearAllPoints()
            if over then
                part:SetPoint("BOTTOMLEFT", last, "TOPLEFT", 0, 4)
            else
                part:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -4)
            end
            last = part
        end
    end
end

local function goalName(run, goal)
    if not goal or goal.kind == "node" then
        return P.whatName(run.what)
    elseif goal.kind == "mail" or goal.kind == "house" then
        return goal.name .. ", " .. Farm.placeName(goal.map)
    end
    return goal.name
end

local onUpdate
function R.refresh()
    local run = F.db and Farm.run()
    if not run or set().farmPanel == false then
        if card then
            card:Hide()
        end
        -- A run without its card still says once that it needs something.
        local kind = run and Farm.question() or nil
        if kind and kind ~= R.told and kind ~= "track" then
            F.Log.add("info", (ASK[kind](run)), { chat = true })
        end
        R.told = kind
        return
    end
    if set().farmCombat == true and (R.fighting or F.Compat.combatLockdown()) then
        if card then
            card:Hide()
        end
        return
    end
    if not card then
        card = build()
        card:SetScript("OnUpdate", onUpdate)
    end
    local w = card
    local fresh = not w:IsShown()
    if fresh then
        stand(w)
        w.since = F.Engine.uptime()
        w:Show()
    end
    arrange(w, set().farmSmall == true)
    -- A locked card lets every click through, a free one the right button, which turns the camera.
    local free = set().farmLock ~= true
    w:EnableMouse(free)
    w.grip:EnableMouse(free)
    w.through = w.through or F.Compat.passRight(w)
    local goal = T.goal()
    w.known = not goal and T.known(run.map, run.what) or false
    -- On the way to merchants alone there are no stops to count and nobody to share veins with.
    local errand = run.what == "shop"
    local crowd = errand and { cls = "none", t = Farm.placeName(goal and goal.map or run.map) }
        or P.crowd(run.map, run.what)
    local personal = Farm.personal(run.what)
    w.row:SetShown(not w.small and not errand and not personal)
    w.bar.buttons[1]:SetEnabled(not personal or goal ~= nil)
    local worth, hour = Farm.worthNow()
    fill(w.edge, run.paused and INK.off or INK[CROWD[crowd.cls] or "soft"])
    dye(w.worth, worth > 0 and INK.good or INK.soft)
    w.worth:SetText((worth > 0 and "+" or "") .. money(worth))
    w.icon:SetTexture(iconOf(run))
    w.name:SetText(goalName(run, goal))
    if goal and goal.kind == "shop" then
        -- On the way a guess, at his window the sum of its rows.
        local shop = T.shop()
        local there, buy = T.merchant == goal.npc, T.errand()
        local gain = buy and buy.gain or 0
        w.rate:SetText(
            there and (shop and shop.gain and string.format(L("%s here"), U.tableMoney(shop.gain)) or "")
                or gain > 0 and string.format(L("maybe %s"), money(gain))
                or ""
        )
    elseif errand or goal and goal.kind == "mail" then
        w.rate:SetText("")
    elseif personal and not hour then
        w.rate:SetText(L("Measuring…"))
    elseif w.known then
        w.rate:SetText(string.format(L("%s of %s stops"), w.known, F.FarmRoute.LEAST))
    else
        w.rate:SetText(hour and string.format(L("%s an hour"), money(hour)) or L("first stops"))
    end
    w.zone = crowd
    local clock = V.clock(run.limit and math.max(0, run.limit - run.secs) or run.secs)
    if w.small then
        w.time:SetText(clock)
    elseif not run.limit then
        w.time:SetText(string.format(L("%s, no limit"), clock))
    elseif run.secs >= run.limit then
        w.time:SetText(L("time is up"))
    else
        w.time:SetText(string.format(L("%s left"), clock))
    end
    if not w.small and not errand then
        fillMarks(w, run)
    end
    point(w, run)
    fillAsk(w, run)
    local buttons = w.bar.buttons
    buttons[3]:SetText(L(run.paused and "Resume" or "Pause"))
    buttons[4]:SetText(L(w.small and "Bigger" or "Smaller"))
    spread(buttons, 0, 0, WIDTH)
    hang(w)
end

-- Twenty times a second while something moves. The buttons show under the pointer, and for the first seconds of
-- the first run, so a new player sees that they are there.
local rest = 0
function onUpdate(w, elapsed)
    rest = rest + (elapsed or 0)
    if rest < 0.05 then
        return
    end
    rest = 0
    local run = Farm.run()
    if not run then
        return
    end
    local facing = F.Compat.facing()
    if (F.Compat.speed() or 0) > 0 or facing ~= w.faced then
        w.faced = facing
        if not run.paused then
            T.aim()
            point(w, run)
        end
    end
    local over = w:IsMouseOver(6, w.bar:IsShown() and -34 or -6, -6, 6)
        or w.bar:IsShown() and w.bar:IsMouseOver(6, -6, -6, 6)
        or w.ask:IsShown() and w.ask:IsMouseOver(6, -6, -6, 6)
    local new = #Farm.saved().sessions == 0 and F.Engine.uptime() - (w.since or 0) < 8
    local show = over == true or new
    if show ~= w.bar:IsShown() then
        w.bar:SetShown(show)
        hang(w)
    end
    local note = w.row:IsShown() and w.row:IsMouseOver(4, -4, 0, 0) == true and w.row.note
    if note and not GameTooltip:IsOwned(w.row) then
        GameTooltip:SetOwner(w.row, "ANCHOR_TOP")
        GameTooltip:SetText(note, 1, 1, 1, 1, true)
        UI.tipShow(GameTooltip)
    elseif not note and GameTooltip:IsOwned(w.row) then
        GameTooltip:Hide()
    end
end

function R.skip()
    if Farm.run() then
        T.skip()
        R.refresh()
    end
end

function R.toggle()
    set().farmPanel = set().farmPanel == false
    R.refresh()
end

function R.home()
    set().farmPlace = false
    if card then
        stand(card)
    end
end

function R.start()
    if R.ready then
        return
    end
    R.ready = true
    for _, event in ipairs({ "farmRun", "farmStop", "farmLoot", "farmTick", "farmOthers", "farmWay" }) do
        F.Engine.listen(event, R.refresh)
    end
    -- The fight is told a moment before the client counts it as one.
    F.Engine.listen("combat", function(on)
        R.fighting = on
        R.refresh()
    end)
    R.refresh()
end
