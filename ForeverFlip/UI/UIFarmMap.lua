-- Places of ore and herbs, and merchants, on a map: the map pages of the Farm tab, the game's own world map and the
-- minimap, which shows no merchants.
-- Everything is a plain texture of ours in a frame of ours. The game's map is never asked through its own Lua
-- methods: it tells by its events when it opens and which zone it shows.
local F = ForeverFlip
local UI, U = F.UI, F.Util
local Farm, T, V, P, R = F.Farm, F.FarmTrip, F.FarmView, F.FarmPlan, F.FarmRoute
local Compat = F.Compat
local M = {}
UI.common.farmMap = M

local min, max, sqrt = math.min, math.max, math.sqrt
local MARKS = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-mapmarks"
local ARROW = "Interface\\AddOns\\ForeverFlip\\Media\\Codex-arrow"
-- The maps of the game are brown, green, sand and snow, so the places are blue and pink: neither is the colour of a
-- ground. Both stay apart for colour-blind players, and a merchant differs by his shape too.
local COLOURS = {
    ore = { 0.071, 0.847, 1 },
    herb = { 1, 0.31, 0.765 },
    shop = { 1, 0.78, 0.18 },
    little = { 1, 0.78, 0.18 }, -- a merchant who brings too little for the way: a smaller mark
    idle = { 0.72, 0.65, 0.53 }, -- a merchant with nothing that pays
    line = { 1, 0.97, 0.88 },
    way = { 0.6, 1, 0.2 }, -- from the player to where the arrow leads; nothing on the ground of a map is that bright
    hole = { 0.125, 0.129, 0.114 },
    white = { 1, 1, 1 },
}
M.COLOURS = COLOURS
-- The cells of Codex-mapmarks: a dot and a plate with a dark rim, which shows on any ground, and a plain disc. `more`
-- is how much bigger the cell is than what is coloured in it.
local CELLS = {
    dot = { at = 0, more = 32 / 22 },
    shop = { at = 1, more = 32 / 24 },
    plate = { at = 2, more = 32 / 24 },
    disc = { at = 3, more = 32 / 30 },
}

local function cut(texture, cell)
    texture:SetTexCoord(cell.at / 4, (cell.at + 1) / 4, 0, 1)
end

-- The same mark in a line of text: beside the map it says what the colour is.
function M.sign(kind)
    local bag = kind == "shop" or kind == "little" or kind == "idle"
    local cell, c, size = CELLS[bag and "shop" or "dot"], COLOURS[kind] or COLOURS.ore, kind == "little" and 10 or 13
    return string.format(
        "|T%s:%d:%d:0:0:128:32:%d:%d:0:32:%d:%d:%d|t ",
        MARKS,
        size,
        size,
        cell.at * 32,
        cell.at * 32 + 32,
        c[1] * 255,
        c[2] * 255,
        c[3] * 255
    )
end

local function L(text)
    return F.Locale.text(text)
end

-- Drawing
-- Dots, lines and short words on a frame, kept and used again: draw.start(), then the pieces, then draw.finish().
-- Places are counted in the frame's own units from its top left corner, or from its middle with `centre`.
-- `text(parent, font)` makes the words.
function M.canvas(frame, centre, text)
    local corner = centre and "CENTER" or "TOPLEFT"
    local dots, lines, words, draw = {}, {}, {}, { dots = 0, lines = 0, words = 0 }
    function draw.start()
        draw.dots, draw.lines, draw.words = 0, 0, 0
    end
    -- On a dark plate with `plate`, or bare on a dot. `scale` undoes what the game enlarged the frame by.
    function draw.word(x, y, value, plate, scale)
        draw.words = draw.words + 1
        local word = words[draw.words]
        if not word then
            word =
                { plate = frame:CreateTexture(nil, "ARTWORK", nil, 6), label = text(frame, "GameFontHighlightSmall") }
            word.plate:SetColorTexture(0.06, 0.06, 0.06, 0.8)
            word.plate:SetPoint("TOPLEFT", word.label, "TOPLEFT", -5, 3)
            word.plate:SetPoint("BOTTOMRIGHT", word.label, "BOTTOMRIGHT", 5, -3)
            words[draw.words] = word
        end
        word.label:SetText(value)
        word.label:SetTextScale(scale or 1)
        word.label:SetPoint("CENTER", frame, corner, x, -y)
        word.label:Show()
        word.plate:SetShown(plate == true)
    end
    -- `size` is that of the coloured part; `kind` is one of CELLS, a dot without it.
    function draw.dot(x, y, size, colour, alpha, level, kind)
        draw.dots = draw.dots + 1
        local dot = dots[draw.dots]
        if not dot then
            dot = frame:CreateTexture(nil, "ARTWORK")
            dot:SetTexture(MARKS, nil, nil, "TRILINEAR")
            dots[draw.dots] = dot
        end
        local cell = CELLS[kind or "dot"]
        if dot.cell ~= cell then
            dot.cell = cell
            cut(dot, cell)
        end
        size, level, alpha = size * cell.more, level or 1, alpha or 1
        -- Each of these crosses into the game, and a redraw changes one of them for most dots, or none.
        if dot.level ~= level then
            dot.level = level
            dot:SetDrawLayer("ARTWORK", level)
        end
        if dot.colour ~= colour or dot.alpha ~= alpha then
            dot.colour, dot.alpha = colour, alpha
            dot:SetVertexColor(colour[1], colour[2], colour[3], alpha)
        end
        if dot.size ~= size then
            dot.size = size
            dot:SetSize(size, size)
        end
        if dot.atX ~= x or dot.atY ~= y then
            dot.atX, dot.atY = x, y
            dot:SetPoint("CENTER", frame, corner, x, -y)
        end
        if not dot.on then
            dot.on = true
            dot:Show()
        end
        return dot
    end
    -- A light line with a dark one under it, which stays in sight over snow as over a forest.
    function draw.line(x1, y1, x2, y2, thick, alpha, colour)
        draw.lines = draw.lines + 1
        local pair = lines[draw.lines]
        if not pair then
            pair = { frame:CreateLine(nil, "ARTWORK", nil, -2), frame:CreateLine(nil, "ARTWORK", nil, -1) }
            lines[draw.lines] = pair
        end
        for i, line in ipairs(pair) do
            local c = i == 1 and COLOURS.hole or colour or COLOURS.line
            line:SetColorTexture(c[1], c[2], c[3], (alpha or 0.9) * (i == 1 and 0.6 or 1))
            line:SetThickness(i == 1 and thick * 2.4 or thick)
            line:SetStartPoint(corner, frame, x1, -y1)
            line:SetEndPoint(corner, frame, x2, -y2)
            line:Show()
        end
    end
    function draw.finish()
        for i = draw.dots + 1, #dots do
            if dots[i].on then
                dots[i].on = false
                dots[i]:Hide()
            end
        end
        for i = draw.lines + 1, #lines do
            lines[i][1]:Hide()
            lines[i][2]:Hide()
        end
        for i = draw.words + 1, #words do
            words[i].label:Hide()
            words[i].plate:Hide()
        end
    end
    function draw.clear()
        draw.start()
        draw.finish()
    end
    return draw
end

local function apart(a, b)
    local x, y = a.x - b.x, a.y - b.y
    return sqrt(x * x + y * y)
end

-- The part of a line inside a frame of that size: a route into the next zone leaves the map over its edge.
local function clip(x1, y1, x2, y2, wide, high)
    local from, to, dx, dy = 0, 1, x2 - x1, y2 - y1
    for _, side in ipairs({ { -dx, x1 }, { dx, wide - x1 }, { -dy, y1 }, { dy, high - y1 } }) do
        local p, q = side[1], side[2]
        if p == 0 then
            if q < 0 then
                return nil
            end
        elseif p < 0 then
            from = max(from, q / p)
        else
            to = min(to, q / p)
        end
    end
    if from < to then
        return x1 + from * dx, y1 + from * dy, x1 + to * dx, y1 + to * dy
    end
end

-- The stops of a loop with the way between them; `stops` has false for one on another continent. `o`: map, what,
-- size (of a dot), thick (of the line), x, y (units to a yard), wide, high (of the frame), at (the next stop),
-- passed = { [index] = "1" or "0" }, route = true for the player's own, whose way back to the start is faint,
-- numbers = true to write their order on them, on a long way on every tenth. A merchant on it is a bag.
local LONG = 30
function M.drawLoop(draw, stops, o)
    local n = #stops
    for i = 1, n > 1 and n or 0 do
        local a, b = stops[i], stops[i % n + 1]
        if a and b and (n > 2 or i == 1) then
            local x1, y1, x2, y2 = clip(a.x * o.x, a.y * o.y, b.x * o.x, b.y * o.y, o.wide, o.high)
            if x1 then
                draw.line(x1, y1, x2, y2, o.thick, o.route and i == n and n > 2 and 0.3 or 0.9)
            end
        end
    end
    for i, s in ipairs(stops) do
        local x, y = s and s.x * o.x or -1, s and s.y * o.y or -1
        local inside = x >= 0 and y >= 0 and x <= o.wide and y <= o.high
        local group = inside and T.groupAt(o.map, o.what, s)
        local colour = COLOURS[group] or COLOURS.ore
        if inside and o.numbers and (n <= LONG or i == 1 or i % 10 == 0) then
            draw.dot(x, y, o.size * 2, colour, 1, 3)
            draw.dot(x, y, o.size * 1.6, COLOURS.hole, 1, 4, "disc")
            draw.word(x, y, tostring(i))
        elseif inside and i == o.at then
            draw.dot(x, y, o.size * 1.8, COLOURS.white, 1, 3)
            draw.dot(x, y, o.size * 1.3, colour, 1, 4, "disc")
        elseif inside then
            local shop = group == "shop"
            draw.dot(x, y, o.size * (shop and 1.5 or 1), colour, 1, 1, shop and "shop" or nil)
            if o.passed and o.passed[i] then
                draw.dot(x, y, o.size * 0.5, COLOURS.hole, 1, 2, "disc")
            end
        end
    end
end

-- What is met on the way to a goal, in a word.
M.SIGNS = {
    climb = "Climb",
    cave = "Cave entrance",
    out = "Way out",
    swim = "Water",
    ship = "Ship",
    zeppelin = "Zeppelin",
    tram = "Tram",
    lift = "Lift",
    portal = "Portal",
}

-- The way from the player to the goal (T.track). `o`: x, y, wide, high as for a loop, thick, size, scale. The next thing on
-- it has its word beside it, the later ones a dot.
function M.drawWay(draw, way, o)
    for i = 2, way and #way or 0 do
        local a, b = way[i - 1], way[i]
        local x1, y1, x2, y2 = clip(a.x * o.x, a.y * o.y, b.x * o.x, b.y * o.y, o.wide, o.high)
        if x1 then
            draw.line(x1, y1, x2, y2, o.thick, b.gap and 0.35 or 1, COLOURS.way)
        end
    end
    for i, s in ipairs(way and way.signs or {}) do
        local x, y = s.x * o.x, s.y * o.y
        if x >= 0 and y >= 0 and x <= o.wide and y <= o.high then
            draw.dot(x, y, o.size, COLOURS.way, 1, 5)
            draw.dot(x, y, o.size * 0.45, COLOURS.white, 1, 6, "disc")
            if i == 1 then
                draw.word(x, y + o.size * 2, L(M.SIGNS[s.kind]), true, o.scale)
            end
        end
    end
end

-- Every place of a zone. A place only one player reported is drawn faint.
function M.drawPlaces(draw, places, o)
    for _, p in ipairs(places) do
        draw.dot(
            p.x * o.x,
            p.y * o.y,
            o.size,
            COLOURS[p.group] or COLOURS.ore,
            (o.alpha or 1) * (p.n == 1 and 0.5 or 1)
        )
    end
end

-- Merchants stand over the places, those with goods that pay over the others.
function M.drawShops(draw, shops, o)
    for _, kind in ipairs({ "idle", "little", "shop" }) do
        for _, s in ipairs(shops) do
            if kind == (s.visit and (s.visit.worth and "shop" or "little") or "idle") then
                local large = kind == "shop"
                local size = (large and 14 or 11) * o.scale
                draw.dot(s.x * o.wide, s.y * o.high, size, COLOURS[kind], 1, large and 3 or 2, "shop")
            end
        end
    end
end

-- The merchants in yards, for the pointer: { x, y, shop }.
local function stands(shops, wide, high)
    local out = {}
    for i, s in ipairs(shops or {}) do
        out[i] = { x = s.x * wide, y = s.y * high, shop = s }
    end
    return out
end

-- Places a few pixels apart are one dot: the thickest zone has a thousand of them, one over another.
-- { x, y, group, places, n = 1 when one player reported them all, from = the addon when only others know them,
-- of = { places } }.
local joined, columns = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
function M.join(places, near)
    local kept = joined[places]
    if kept and kept.near == near then
        return kept
    end
    local p, out = columns[places], { near = near }
    if not p then
        p = { n = #places, x = {}, y = {}, k = {} }
        for i, e in ipairs(places) do
            p.x[i], p.y[i], p.k[i] = e.x, e.y, e.group
        end
        columns[places] = p
    end
    for _, group in ipairs({ "herb", "ore" }) do
        for _, s in
            ipairs(R.stops(p, function(k)
                return k == group
            end, near, true))
        do
            local of, reported, from = s.of, 1, places[s.of[1]].from
            for i, at in ipairs(of) do
                of[i] = places[at]
                reported = places[at].n == 1 and reported or nil
                from = places[at].from and from
            end
            s.group, s.places, s.n, s.from = group, s.n, reported, from
            out[#out + 1] = s
        end
    end
    joined[places] = out
    return out
end

-- Keep both skills when small and rich veins share a dot. One recording nearby is enough for that kind.
local function addOnce(items, item)
    for i, old in ipairs(items) do
        if old.id == item.id and old.need == item.need then
            if item.seen or item.nearby and not old.seen or old.seen == nil then
                items[i] = item
            end
            return
        end
    end
    items[#items + 1] = item
end

-- What grows at a joined dot, each once.
local function itemsOf(dot)
    if not dot.items then
        dot.items = {}
        for _, p in ipairs(dot.of) do
            for _, item in ipairs(p.items) do
                addOnce(dot.items, item)
            end
        end
    end
    return dot
end

-- The spot under the pointer, `x` and `y` in yards.
function M.near(spots, x, y, reach)
    local best, at, d = nil, nil, reach * reach
    for i = 1, #spots do
        local s = spots[i]
        if s then
            local dx, dy = s.x - x, s.y - y
            local n = dx * dx + dy * dy
            if n <= d then
                best, at, d = s, i, n
            end
        end
    end
    return best, at
end

-- What grows at a stop of the loop, for its tooltip.
function M.spotAt(map, what, stop)
    local items = {}
    for _, p in
        ipairs(T.places(map, function(id)
            return Farm.takes(what, id)
        end))
    do
        if apart(p, stop) <= R.JOIN then
            for _, item in ipairs(p.items) do
                if Farm.takes(what, item.id) then
                    addOnce(items, item)
                end
            end
        end
    end
    if not items[1] and type(what) == "number" then
        items[1] = { id = what }
    end
    return { x = stop.x, y = stop.y, items = items, places = stop.n }
end

function M.tip(owner, map, spot, state, more, hint)
    local card = V.dot(map, spot, state)
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
    GameTooltip:SetText(more or card.head, 1, 0.82, 0)
    if more then
        GameTooltip:AddLine(card.head, 1, 1, 1)
    end
    for _, line in ipairs(card.lines) do
        GameTooltip:AddDoubleLine(line[1], line[2], 0.75, 0.75, 0.8, 1, 1, 1)
    end
    if hint then
        GameTooltip:AddLine(hint, 0.56, 0.85, 0.48)
    end
    UI.tipShow(GameTooltip)
end

-- What a merchant has that pays, for his tooltip. `still`: on a map where a click on him does nothing.
-- As a stop of a route he has its number, `title`, over his name, and `hint` says what a click does there.
function M.tipShop(owner, shop, still, title, hint)
    local card = V.shopCard(shop)
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR")
    GameTooltip:SetText(title or card.head, 1, 0.82, 0)
    if title then
        GameTooltip:AddLine(card.head, 1, 1, 1)
    end
    for _, line in ipairs(card.lines) do
        GameTooltip:AddDoubleLine(line[1], line[2] or "", 0.75, 0.75, 0.8, 1, 1, 1)
    end
    hint = hint or not still and card.hint
    if hint then
        GameTooltip:AddLine(hint, 0.56, 0.85, 0.48)
    end
    UI.tipShow(GameTooltip)
end

-- A stop of a loop or route: what grows there, or the merchant.
local function tipStop(owner, map, what, stop, state, title, hint)
    if stop.npc then
        local shop = V.shopOf(stop.npc) or { npc = stop.npc, name = stop.name }
        M.tipShop(owner, shop, true, title, hint)
    else
        M.tip(owner, map, M.spotAt(map, stop.group or what, stop), state, title, hint)
    end
end

-- Where the pointer is on a frame, as shares of its width and height.
local function pointer(frame)
    local x, y = GetCursorPosition()
    local scale, left, top = frame:GetEffectiveScale(), frame:GetLeft(), frame:GetTop()
    local wide, high = frame:GetSize()
    if not (U.finite(x) and U.finite(scale) and scale > 0 and left and top and wide and wide > 0 and high > 0) then
        return nil
    end
    return (x / scale - left) / wide, (top - y / scale) / high
end

-- The Map page of the Farm tab
-- A zone or a continent as the game draws it, with the places, the route and the merchants of the page on it. It is
-- walked through as the game's own: a left click goes in, a right click goes back out. The wheel enlarges it at the
-- pointer, and then the left button drags it. `text(parent, font)` makes a font string in the look of the window.
-- The panel is the window onto the map, `sheet` is the map in its enlarged size; words that stay in place go on
-- `panel.over`.
local STEP, STEPS = 1.25, 7 -- a notch of the wheel, and how many there are: 4.8 times at most
local DRAG = 5 -- pixels the pointer moves before a click is a drag, as on the game's own map
function M.panel(parent, text)
    local panel = CreateFrame("Button", nil, parent)
    panel:SetClipsChildren(true)
    local back = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
    back:SetAllPoints()
    back:SetColorTexture(COLOURS.hole[1], COLOURS.hole[2], COLOURS.hole[3], 1)
    local sheet = CreateFrame("Frame", nil, panel)
    local top = CreateFrame("Frame", nil, sheet)
    top:SetAllPoints()
    top:SetFrameLevel((panel:GetFrameLevel() or 1) + 2)
    panel.over = CreateFrame("Frame", nil, panel)
    panel.over:SetAllPoints()
    panel.over:SetFrameLevel((panel:GetFrameLevel() or 1) + 6)
    local draw, lead = M.canvas(top, nil, text), M.canvas(top, nil, text)
    local light = sheet:CreateTexture(nil, "ARTWORK")
    light:SetBlendMode("ADD")
    light:Hide()
    local me = top:CreateTexture(nil, "ARTWORK", nil, 5)
    me:SetTexture(ARROW, nil, nil, "TRILINEAR")
    me:SetSize(18, 18)
    me:Hide()
    local pieces, pins, shown, spots, shops = {}, {}, nil, {}, {}
    panel.pins, panel.pieces, panel.draw, panel.light, panel.me, panel.lead = pins, pieces, draw, light, me, lead
    panel:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    -- The room on the page, the size of the sheet, how far the wheel went, the corner of the window on the map (0-1),
    -- and where the left button took hold of it.
    local room, sw, sh = { 1, 1 }, 1, 1
    local notch, zoom, left, up = 0, 1, 0, 0
    local held, moved
    local overID, lastX, lastY

    local function whole()
        notch, zoom, left, up, held = 0, 1, 0, 0, nil
    end

    -- Puts the map under the window, which never looks past its edge.
    local function place()
        left, up = max(0, min(1 - 1 / zoom, left)), max(0, min(1 - 1 / zoom, up))
        sheet:SetPoint("TOPLEFT", panel, "TOPLEFT", -left * sw, up * sh)
        for i, spot in ipairs(shown.pins) do
            local x, y = (spot.x - left) * zoom, (spot.y - up) * zoom
            pins[i]:EnableMouse(x >= 0 and y >= 0 and x <= 1 and y <= 1)
        end
        lastX, lastY = nil, nil
    end

    local function drag()
        local x, y = pointer(panel)
        if not (x and shown and IsMouseButtonDown("LeftButton")) then
            held = nil
            return
        end
        local w, h = panel:GetSize()
        local dx, dy = held.x - x, held.y - y
        moved = moved or (dx * w) ^ 2 + (dy * h) ^ 2 > DRAG ^ 2
        if moved then
            left, up = held.left + dx / zoom, held.up + dy / zoom
            place()
        end
    end

    -- Where the player stands, while the map shows it.
    local wait = 0
    local function paintMe()
        local x, y = Compat.spotOn(shown and shown.map)
        me:SetShown(x ~= nil)
        if x then
            me:SetPoint("CENTER", top, "TOPLEFT", x * sw, -y * sh)
            me:SetRotation(Compat.facing() or 0)
        end
        -- The way moves with the player, the places stay as they are.
        local way = shown and T.track(shown.map)
        lead.start()
        if way then
            local wide, high = T.sheet(shown.map)
            M.drawWay(lead, way, { x = sw / wide, y = sh / high, wide = sw, high = sh, thick = 2.5, size = 8 })
        end
        lead.finish()
    end
    top:SetScript("OnUpdate", function(_, elapsed)
        if held then
            drag()
        end
        wait = wait + (elapsed or 0)
        if wait >= 0.1 then
            wait = 0
            paintMe()
        end
    end)

    local function paintArt(art, scale)
        for i, piece in ipairs(art or {}) do
            local tex = pieces[i]
            if not tex then
                tex = sheet:CreateTexture(nil, "BACKGROUND")
                pieces[i] = tex
            end
            tex:SetDrawLayer("BACKGROUND", min(7, i <= 12 and -7 or -6))
            tex:SetTexture(piece[1], nil, nil, "TRILINEAR")
            tex:SetTexCoord(0, piece[6], 0, piece[7])
            tex:SetSize(piece[4] * scale, piece[5] * scale)
            tex:SetPoint("TOPLEFT", sheet, "TOPLEFT", piece[2] * scale, -piece[3] * scale)
            tex:Show()
        end
        for i = #(art or {}) + 1, #pieces do
            pieces[i]:Hide()
        end
    end

    local function pin(i)
        local p = pins[i]
        if not p then
            p = CreateFrame("Frame", nil, top)
            p:SetSize(24, 24)
            p.dot = p:CreateTexture(nil, "ARTWORK")
            p.dot:SetTexture(MARKS, nil, nil, "TRILINEAR")
            cut(p.dot, CELLS.plate)
            p.dot:SetAllPoints()
            p.dot:SetVertexColor(COLOURS.shop[1], COLOURS.shop[2], COLOURS.shop[3], 1)
            p.n = text(p, "GameFontHighlightSmall")
            p.n:SetPoint("CENTER", 0, 0)
            p.n:SetTextColor(0.05, 0.04, 0.02)
            p.shade = p:CreateTexture(nil, "BACKGROUND")
            p.shade:SetColorTexture(0.06, 0.06, 0.06, 0.85)
            p.label = text(p, "GameFontHighlightSmall")
            p.about = text(p, "GameFontHighlightSmall")
            p:EnableMouse(true)
            p:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self.spot.name, 1, 0.82, 0)
                GameTooltip:AddLine(self.spot.text, 1, 1, 1)
                UI.tipShow(GameTooltip)
            end)
            p:SetScript("OnLeave", function()
                GameTooltip:Hide()
            end)
            pins[i] = p
        end
        return p
    end

    local function paint()
        local map, width, height = shown, room[1], room[2]
        local wide, high = T.sheet(map.map)
        -- The picture gives the shape: what lies on it is counted in shares of its sides.
        local across, down, art = Compat.mapArt(map.map)
        local ratio = (across or wide) / (down or high)
        local w = min(width, height * ratio)
        local h = w / ratio
        sw, sh = w * zoom, h * zoom
        panel:SetSize(w, h)
        sheet:SetSize(sw, sh)
        panel.art = art ~= nil
        paintArt(art, sw / (across or w))
        light:Hide()
        draw.start()
        -- Behind a loop the other places stay faint, so the way stands out.
        local o = { map = map.map, what = map.what, x = sw / wide, y = sh / high, wide = sw, high = sh }
        local faint = map.tap ~= "route"
        -- The map of the small window has half the room, so its marks are a little smaller.
        o.scale = max(0.75, min(1, w / 640))
        spots = {}
        for i, places in ipairs({ map.closed or spots, map.places or spots }) do
            local dots = M.join(places, 5 * wide / sw)
            o.size, o.alpha = (faint and 5 or 7) * o.scale, (faint and 0.45 or 1) * (i == 1 and 0.4 or 1)
            M.drawPlaces(draw, dots, o)
            for _, dot in ipairs(dots) do
                spots[#spots + 1] = dot
            end
        end
        shops = stands(map.shops, wide, high)
        M.drawShops(draw, map.shops or {}, o)
        o.size, o.thick, o.at, o.passed = 9, 1.5, map.at, map.passed
        o.route, o.numbers = map.route, map.route and not map.passed
        M.drawLoop(draw, map.stops, o)
        for _, zone in ipairs(map.zones or {}) do
            if zone.shown > 0 then
                draw.word(zone.x * sw, zone.y * sh, Farm.count(zone.shown), true)
            end
        end
        draw.finish()
        paintMe()
        -- The words of a pin stand beside it, on the side with room and free of the words before them. Merchants
        -- of one house stand too close for that: the later one keeps its number, the page names it.
        local taken = {}
        for i, spot in ipairs(map.pins) do
            taken[i] = { spot.x * sw - 12, spot.x * sw + 12, spot.y * sh, i }
        end
        for i, spot in ipairs(map.pins) do
            local p = pin(i)
            local x, y = spot.x * sw, spot.y * sh
            p:SetPoint("CENTER", top, "TOPLEFT", x, -y)
            p.spot = spot
            p.n:SetText(spot.n)
            p.label:SetText(spot.name)
            p.about:SetText(UI.C.soft .. spot.text .. "|r")
            local long = max(tonumber((p.label:GetStringWidth())) or 0, tonumber((p.about:GetStringWidth())) or 0)
            local side
            for _, right in ipairs(spot.x > 0.6 and { false, true } or { true, false }) do
                local from = right and x + 20 or x - 20 - long
                local free = from >= 0 and from + long <= sw
                for _, t in ipairs(taken) do
                    free = free
                        and (t[4] == i or from > t[2] or from + long < t[1] or math.abs(t[3] - y) > (t[4] and 28 or 38))
                end
                if side == nil and free then
                    side = right
                    taken[#taken + 1] = { from - 6, from + long + 6, y }
                end
            end
            for _, part in ipairs({ p.label, p.about, p.shade }) do
                part:SetShown(side ~= nil)
            end
            if side ~= nil then
                p.shade:ClearAllPoints()
                p.shade:SetSize(long + 12, 34)
                p.shade:SetPoint(side and "LEFT" or "RIGHT", p, side and "RIGHT" or "LEFT", side and 4 or -4, 0)
                p.label:SetPoint("TOPLEFT", p.shade, "TOPLEFT", 6, -4)
                p.about:SetPoint("BOTTOMLEFT", p.shade, "BOTTOMLEFT", 6, 4)
            end
            p:Show()
        end
        for i = #map.pins + 1, #pins do
            pins[i]:Hide()
        end
        place()
    end

    -- `map` = the page's map, or nil to empty the panel; `width` and `height` are the room for it. Another map starts
    -- whole, the same one stays as the player enlarged it.
    function panel.show(map, width, height)
        if not (map and shown and shown.map == map.map) then
            whole()
        end
        shown, room = map, { width, height }
        if map then
            paint()
        else
            draw.clear()
            lead.clear()
        end
    end

    -- What lies under the pointer: "stop" (of the way, with its number), "shop" (a merchant), "dot" (a place) or
    -- "zone" (one to open).
    local function under(x, y)
        local wide, high = T.sheet(shown.map)
        local unit = wide / max(1, sw) -- yards to a pixel
        local stop, at = M.near(shown.stops, x * wide, y * high, 10 * unit)
        if stop then
            return "stop", stop, at
        end
        local shop = M.near(shops, x * wide, y * high, 9 * unit)
        if shop then
            return "shop", shop
        end
        local dot = M.near(spots, x * wide, y * high, 7 * unit)
        if dot then
            return "dot", dot
        end
        for _, zone in ipairs(shown.zones or {}) do
            if zone.shown > 0 and apart(zone, { x = x, y = y }) * wide < 14 * unit then
                return "zone", zone
            end
        end
        local map = Compat.mapAt(shown.map, x, y)
        if map and map ~= shown.map then
            for _, zone in ipairs(shown.zones or {}) do
                if zone.map == map then
                    return "zone", zone
                end
            end
            local name = Compat.mapInfo(map)
            return "zone", { map = map, name = name or "", new = true }
        end
    end

    local function glow(x, y)
        local on = Compat.mapLight(shown.map, x, y)
        light:SetShown(on ~= nil)
        if not on then
            return
        end
        light:SetSize(on.wide * sw, on.high * sh)
        light:ClearAllPoints()
        if U.finite(on.file) and on.file > 0 then
            light:SetTexture(on.file, nil, nil, "TRILINEAR")
            light:SetTexCoord(0, on.right, 0, on.bottom)
            light:SetPoint("TOPLEFT", sheet, "TOPLEFT", on.x * sw, -on.y * sh)
        else
            light:SetAtlas(on.atlas, true, "TRILINEAR")
            light:SetSize(on.wide * sw, on.high * sh)
            light:SetPoint("CENTER", sheet, "TOPLEFT", (on.x + on.wide / 2) * sw, -(on.y + on.high / 2) * sh)
        end
    end

    local function tipZone(self, zone)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        GameTooltip:SetText(zone.name, 1, 0.82, 0)
        if zone.all then
            local words = zone.shops and "Merchants: %s" or "Places: %s"
            GameTooltip:AddLine(string.format(L(words), Farm.count(zone.shown)), 1, 1, 1)
            if zone.all > zone.shown then
                local more = string.format(L("%s more need a skill you do not have"), Farm.count(zone.all - zone.shown))
                GameTooltip:AddLine(more, 0.75, 0.75, 0.8)
            end
        end
        GameTooltip:AddLine(L("Left click: open. Right click: back out."), 0.56, 0.85, 0.48)
        UI.tipShow(GameTooltip)
    end

    local function leave(self)
        overID, lastX, lastY = nil, nil, nil
        light:Hide()
        if GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end
    local function watch(self)
        local x, y = pointer(panel)
        if not (x and shown) or x < 0 or y < 0 or x > 1 or y > 1 or held and moved then
            return leave(self)
        elseif x == lastX and y == lastY then
            return
        end
        lastX, lastY = x, y
        x, y = left + x / zoom, up + y / zoom
        local kind, spot, at = under(x, y)
        local id = kind and kind .. ":" .. (spot.map or "") .. ":" .. (at or spot.x or "") .. ":" .. (spot.y or "")
        if kind == "stop" or kind == "dot" or kind == "shop" then
            light:Hide()
        else
            glow(x, y)
        end
        if id == overID then
            return
        end
        overID = id
        if kind == "stop" then
            local title = string.format(L("Stop %s of %s"), at, #shown.stops)
            local own = spot.of or spot -- a stop of the next zone is drawn here and known there
            local hint = shown.tap == "route" and L("Click to take it off your route.") or nil
            tipStop(self, own.map or shown.map, shown.what, own, nil, title, hint)
        elseif kind == "dot" then
            M.tip(
                self,
                shown.map,
                itemsOf(spot),
                nil,
                nil,
                shown.tap == "route" and L("Click to add it to your route.") or nil
            )
        elseif kind == "shop" then
            M.tipShop(self, spot.shop)
        elseif kind == "zone" then
            tipZone(self, spot)
        elseif GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
    end
    panel.under, panel.watch = under, watch
    panel:SetScript("OnEnter", function(self)
        self:SetScript("OnUpdate", watch)
    end)
    panel:SetScript("OnLeave", function(self)
        self:SetScript("OnUpdate", nil)
        leave(self)
    end)

    -- The spot under the pointer stays where it is.
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(self, delta)
        local to = max(0, min(STEPS, notch + (delta > 0 and 1 or -1)))
        local x, y = pointer(panel)
        if not (shown and x) or to == notch then
            return
        end
        local was = zoom
        notch, zoom = to, STEP ^ to
        left, up = left + x / was - x / zoom, up + y / was - y / zoom
        leave(self)
        paint()
        held = held and { x = x, y = y, left = left, up = up }
    end)
    panel:SetScript("OnMouseDown", function(_, button)
        local x, y = pointer(panel)
        held, moved = nil, false
        if button == "LeftButton" and zoom > 1 and x then
            held = { x = x, y = y, left = left, up = up }
        end
    end)
    -- The page opens with the whole map, as the game's own does.
    panel:SetScript("OnShow", function()
        if shown and zoom > 1 then
            whole()
            paint()
        end
    end)

    local function click(x, y)
        local kind, spot = under(x, y)
        if kind == "stop" and shown.tap == "stop" then
            local id = V.stopID(spot)
            V.stop = V.stop ~= id and id or nil
        elseif shown.tap == "route" and (kind == "stop" or kind == "dot") then
            local own = kind == "stop" and spot.of or spot
            if not T.toggle(own.map or shown.map, own.x, own.y, own.group, 1) then
                F.Engine.notify(string.format(L("A route holds %s stops."), T.MOST))
            end
        elseif kind == "shop" and spot.shop.visit then
            V.showMap(shown.map, "vendor", { npc = spot.shop.npc })
        elseif kind == "zone" then
            V.goTo(spot.map)
        end
    end
    panel:SetScript("OnClick", function(self, button)
        held = nil
        if not shown or moved then
            return
        end
        F.Engine.input()
        if button == "RightButton" then
            V.goOut()
        else
            local x, y = pointer(panel)
            if x then
                click(left + x / zoom, up + y / zoom)
            end
        end
        leave(self)
        F.Engine.changed(true)
        UI.common.farm.refresh()
    end)
    return panel
end

-- The game's own maps
-- The world map has room for the places, the merchants and the run together, the minimap shows one of them.
M.SHOWN = { "run", "ore", "herb", "both", "off" }
M.WORLD = { "both", "ore", "herb", "shop", "run", "off" }
-- The same for a row of buttons, where long words do not fit.
M.CHOICES = { { "This run", "run" }, { "Ore", "ore" }, { "Herbs", "herb" }, { "Both", "both" }, { "Off", "off" } }
M.WORLD_CHOICES = {
    { "All", "both" },
    { "Ore", "ore" },
    { "Herbs", "herb" },
    { "Merchants", "shop" },
    { "This run", "run" },
    { "Off", "off" },
}
M.WORDS = { run = "This run", ore = "Ore", herb = "Herbs", shop = "Merchants", both = "Ore and herbs", off = "Nothing" }

function M.mode()
    local mode = F.db.settings.farmDots
    return M.WORDS[mode] and mode or "run"
end

function M.worldMode()
    local mode = F.db.settings.farmWorld
    return M.WORDS[mode] and mode or "both"
end

local function onlyMine()
    return F.db.settings.farmCan ~= false
end

-- What a map shows, asked again when the choice, the places or the run change, not for every frame. Each of the two
-- maps keeps its own: the world map is often open on another zone.
-- The stops of the run. A route of the player's own shows on every map it passes, a loop only on that of its zone.
-- `plan`: without a run, the route he is putting together.
local function loopOn(map, laid, plan)
    local run, trail = Farm.run(), T.trail
    if plan and not run then
        local text = Farm.saved().route or ""
        if text == "" then
            return nil
        elseif laid.trail ~= text or laid.map ~= map then
            laid.trail, laid.map, laid.route, laid.at, laid.passed = text, map, true, nil, {}
            laid.stops = T.project(T.route(), nil, map)
        end
        return laid
    end
    if not run or not trail or #trail.stops == 0 or not run.way and run.map ~= map then
        return nil
    elseif laid.trail ~= trail or laid.map ~= map then
        laid.trail, laid.map, laid.what, laid.route = trail, map, run.what, run.way ~= nil
        laid.stops = run.way and T.project(trail.stops, run.map, map) or trail.stops
    end
    laid.at, laid.passed = trail.at, trail.passed
    return laid
end

-- The places of the chosen kind.
local function placesOn(map, mode, kept)
    local key = table.concat({ map, mode, tostring(onlyMine()), T.version, F.FarmShare.version, P.skills }, " ")
    if kept.key ~= key then
        local places, hidden = T.places(map, function(id, need)
            local group = Farm.group(id)
            return (mode == "both" or mode == group)
                and (group == "ore" or group == "herb")
                and (not onlyMine() or P.can(id, need))
        end)
        local shown = {}
        for _, p in ipairs(places) do
            -- GatherMate2 and GatherLite put their own icons on these maps.
            if not p.pins then
                shown[#shown + 1] = p
            end
        end
        kept.key, kept.map, kept.places, kept.hidden = key, map, shown, hidden
    end
    return kept
end

local miniLoop, miniPlaces, worldLoop, worldPlaces = {}, {}, {}, {}
local function content(map)
    local mode = M.mode()
    if not map or mode == "off" or Compat.mapClosed() then
        return nil
    elseif mode == "run" then
        return loopOn(map, miniLoop)
    end
    return placesOn(map, mode, miniPlaces)
end
M.content = content

-- How many places of the chosen kind "Only what I can gather" hides in a zone.
local function hiddenHere(map, mode)
    local n = 0
    if not map or mode == "run" or mode == "shop" or mode == "off" then
        return 0
    end
    for _, p in ipairs(T.all(map)) do
        if not p.pins and (mode == "both" or p.group == mode) then
            local can = false
            for _, item in ipairs(p.items) do
                can = can or P.can(item.id, item.need)
            end
            n = n + (can and 0 or 1)
        end
    end
    return n
end

-- World map
local world
local function shownMap()
    local frame = WorldMapFrame
    return type(frame) == "table" and rawget(frame, "mapID") or nil
end

-- How much the game enlarged the map: a dot keeps its size on the screen.
local function zoomOf(frame)
    local own, screen = tonumber((frame:GetEffectiveScale())), tonumber((UIParent:GetEffectiveScale()))
    return max(0.1, own or 1) / max(0.1, screen or 1)
end

-- The way is drawn by itself, because it moves with the player while the places stay.
local function paintLead()
    local map = shownMap()
    local way = map and M.worldMode() ~= "off" and not Compat.mapClosed() and T.track(map)
    local w, h = tonumber((world:GetWidth())), tonumber((world:GetHeight()))
    world.lead.start()
    if way and w and h and w > 0 then
        local wide, high = T.sheet(map)
        local zoom = zoomOf(world)
        local o =
            { x = w / wide, y = h / high, wide = w, high = h, thick = 3 / zoom, size = 9 / zoom, scale = 1 / zoom }
        M.drawWay(world.lead, way, o)
    end
    world.lead.finish()
end

local function paintWorld()
    if not world or not world:IsVisible() then
        return
    end
    paintLead()
    local map, mode = shownMap(), M.worldMode()
    M.paintSwitch(mode ~= "off")
    local wide, high = T.sheet(map)
    local w, h = world:GetSize()
    local shows = map and mode ~= "off" and not Compat.mapClosed()
    local loop = shows and loopOn(map, worldLoop, true) or nil
    local places = shows and mode ~= "run" and mode ~= "shop" and placesOn(map, mode, worldPlaces) or nil
    local shops = shows and (mode == "both" or mode == "shop") and V.shops(map).list or {}
    if not (loop or places or shops[1]) or not U.finite(w) or w <= 0 then
        world.on = nil
        world.draw.clear()
        world.say:SetText("")
        return
    end
    local zoom = zoomOf(world)
    world.zoom = zoom
    -- Places a few pixels apart are one dot: a zone can have a thousand of them.
    local spots = places and M.join(places.places, 5 / zoom * wide / w) or nil
    world.on = { map = map, loop = loop, spots = spots, shops = stands(shops, wide, high) }
    local o = { map = map, x = w / wide, y = h / high, wide = w, high = h, thick = 2 / zoom }
    world.draw.start()
    if spots then
        -- Behind a loop the other places stay faint, so the way stands out.
        o.size, o.alpha = (loop and 6 or 8) / zoom, loop and 0.55 or 1
        M.drawPlaces(world.draw, spots, o)
    end
    o.scale = 1 / zoom
    M.drawShops(world.draw, shops, o)
    if loop then
        o.size, o.what, o.at, o.passed, o.route = 11 / zoom, loop.what, loop.at, loop.passed, loop.route
        M.drawLoop(world.draw, loop.stops, o)
    end
    world.draw.finish()
    local nothing = places and #places.places == 0 and (places.hidden or 0) > 0 and onlyMine() and not shops[1]
    world.say:SetText(
        nothing and L('Everything here needs a skill you do not have. Untick "Only what I can gather" to see it.') or ""
    )
end

local since = 0
local function watchWorld(self, elapsed)
    since = since + (elapsed or 0)
    if since < 0.05 then
        return
    end
    since = 0
    local x0, y0 = Compat.spotOn(shownMap())
    local walk = F.FarmWalk
    if x0 ~= self.x0 or y0 ~= self.y0 or walk.version ~= self.way then
        self.x0, self.y0, self.way = x0, y0, walk.version
        paintLead()
    end
    local on = self.on
    if not on then
        return
    end
    if math.abs(zoomOf(self) - (self.zoom or 0)) > 0.02 then
        paintWorld()
    end
    local parent = self:GetParent()
    local x, y = pointer(self)
    local spot, at
    local loop = on.loop
    local wide, high = T.sheet(on.map)
    if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 and parent and parent:IsMouseOver() then
        local reach = 8 / (self.zoom or 1) * wide / max(1, self:GetWidth() or 1)
        if loop then
            spot, at = M.near(loop.stops, x * wide, y * high, reach)
        end
        if not spot then
            spot, at =
                M.near(on.shops, x * wide, y * high, reach) or M.near(on.spots or {}, x * wide, y * high, reach), nil
        end
    end
    if spot == self.over then
        return
    end
    self.over = spot
    if not spot then
        if GameTooltip:IsOwned(self) then
            GameTooltip:Hide()
        end
        return
    end
    if spot.shop then
        M.tipShop(self, spot.shop, true)
        return
    elseif not at then
        M.tip(self, on.map, itemsOf(spot))
        return
    end
    local state = at == loop.at and "next" or loop.passed[at] and "done" or nil
    local own = loop.route and spot.of or spot
    tipStop(self, own.map or on.map, loop.what, own, state)
end

-- Over the ground, under the pins: the game draws explored ground on level 2002 of its map, the areas of quests up to
-- 2009 and the first pins on 2014 (WorldMapMixin:AddStandardDataProviders). Below that an explored zone hid every dot.
local LEVEL = 2010

-- The button on the world map, under the game's own in the upper right corner: a click hides and shows everything of
-- ours there, a right click chooses what it shows.
local switch, before
function M.addSwitch(frame, scroll)
    local above = 0
    for _, name in ipairs({ "WorldMapTrackingOptionsButton", "WorldMapTrackingPinButton" }) do
        above = above + (type(rawget(frame, name)) == "table" and 1 or 0)
    end
    switch = CreateFrame("Button", nil, frame)
    switch:SetSize(32, 32)
    switch:SetFrameStrata("HIGH")
    switch:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -4, -2 - 32 * above)
    switch.back = switch:CreateTexture(nil, "BACKGROUND")
    switch.back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    switch.back:SetVertexColor(0, 0, 0, 0.8)
    switch.back:SetSize(25, 25)
    switch.back:SetPoint("CENTER")
    switch.icon = switch:CreateTexture(nil, "ARTWORK")
    switch.icon:SetTexture("Interface\\Icons\\Trade_Mining")
    switch.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    switch.icon:SetSize(18, 18)
    switch.icon:SetPoint("CENTER")
    switch.ring = switch:CreateTexture(nil, "OVERLAY")
    switch.ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    switch.ring:SetSize(54, 54)
    switch.ring:SetPoint("TOPLEFT")
    switch:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    switch:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    switch:SetScript("OnClick", function(self, button)
        F.Engine.input()
        if button == "RightButton" and MenuUtil and MenuUtil.CreateContextMenu then
            GameTooltip:Hide()
            MenuUtil.CreateContextMenu(self, M.addMenu(shownMap, true))
            return
        end
        local mode = M.worldMode()
        before = mode ~= "off" and mode or before
        M.chooseWorld(mode ~= "off" and "off" or before or "both")
        self:GetScript("OnEnter")(self)
    end)
    switch:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(L("Forever Flip: ore, herbs, merchants and your run"), 1, 0.82, 0)
        GameTooltip:AddLine(L(M.worldMode() == "off" and "Click: show them" or "Click: hide them"), 1, 1, 1)
        GameTooltip:AddLine(L("Right click: choose what the map shows"), 1, 1, 1)
        UI.tipShow(GameTooltip)
    end)
    switch:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    M.switch = switch
end

function M.paintSwitch(on)
    if switch then
        switch.icon:SetDesaturated(not on)
        switch.icon:SetAlpha(on and 1 or 0.55)
    end
end

local function openWorld()
    if not world then
        local frame = WorldMapFrame
        local scroll = type(frame) == "table" and rawget(frame, "ScrollContainer")
        local canvas = type(scroll) == "table" and rawget(scroll, "Child")
        if not canvas then
            return
        end
        world = CreateFrame("Frame", nil, canvas)
        world:SetAllPoints()
        world:SetFrameLevel(LEVEL)
        world:EnableMouse(false)
        world.draw = M.canvas(world)
        world.lead = M.canvas(world, false, function(parent, font)
            return parent:CreateFontString(nil, "OVERLAY", font)
        end)
        world.say = world:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        world.say:SetPoint("BOTTOM", world, "BOTTOM", 0, 14)
        world:SetScript("OnUpdate", watchWorld)
        M.world = world
        M.addSwitch(frame, scroll)
    end
    world:Show()
    paintWorld()
end

-- Minimap
local mini, me
local SIZE, RIM = 8, 0.9
local function hideMini()
    if mini then
        mini.draw.clear()
        me = nil
    end
end

-- The part of a line inside a circle round the middle.
local function within(x1, y1, x2, y2, r)
    local dx, dy = x2 - x1, y2 - y1
    local a, b, c = dx * dx + dy * dy, x1 * dx + y1 * dy, x1 * x1 + y1 * y1 - r * r
    local root = b * b - a * c
    if a == 0 or root <= 0 then
        return nil
    end
    root = sqrt(root)
    local from, to = max(0, (-b - root) / a), min(1, (-b + root) / a)
    if from < to then
        return x1 + from * dx, y1 + from * dy, x1 + to * dx, y1 + to * dy
    end
end

-- The places within reach of the minimap for the next 50 yards: a zone has a thousand, and the minimap asks
-- twenty times a second.
local around = {}
local function placesAround(places, x, y, radius)
    if around.of ~= places or around.radius ~= radius or math.abs(x - around.x) > 50 or math.abs(y - around.y) > 50 then
        around = { of = places, radius = radius, x = x, y = y }
        local reach = (radius + 71) * (radius + 71)
        for i = 1, #places do
            local p = places[i]
            if (p.x - x) * (p.x - x) + (p.y - y) * (p.y - y) <= reach then
                around[#around + 1] = p
            end
        end
    end
    return around
end

local function paintMini(force)
    local map, x, y = Farm.here.map, nil, nil
    if map and not Farm.here.dungeon then
        x, y = Compat.spotOn(map)
    end
    local wide, high = T.size(map)
    local on = x and wide and content(map)
    local way = x and wide and M.mode() ~= "off" and not Compat.mapClosed() and T.track(map)
    local radius = (on or way) and Compat.minimapRadius()
    if not radius or radius <= 0 then
        return hideMini()
    end
    local walk = F.FarmWalk
    local turn = Compat.minimapTurns() and Compat.facing() or 0
    local last = me
    if
        not force
        and last
        and last.on == on
        and last.radius == radius
        and last.at == (on and on.at)
        and last.way == walk.version
        and math.abs(last.x - x) * wide < 0.4
        and math.abs(last.y - y) * high < 0.4
        and math.abs(last.turn - turn) < 0.01
    then
        return
    end
    me = { on = on, radius = radius, at = on and on.at, way = walk.version, x = x, y = y, turn = turn }
    local half = (tonumber((mini:GetWidth())) or 140) / 2
    local cos, sin, scale = math.cos(turn), math.sin(turn), half / radius
    local draw = mini.draw
    draw.start()
    local function place(p)
        local east, south = p.x - x * wide, p.y - y * high
        return (east * cos - south * sin) * scale, (east * sin + south * cos) * scale
    end
    for i = 2, way and #way or 0 do
        local x1, y1 = place(way[i - 1])
        local x2, y2 = place(way[i])
        x1, y1, x2, y2 = within(x1, y1, x2, y2, half * RIM)
        if x1 then
            draw.line(x1, y1, x2, y2, 2, way[i].gap and 0.35 or 1, COLOURS.way)
        end
    end
    for i, s in ipairs(on and (on.stops or placesAround(on.places, x * wide, y * high, radius)) or {}) do
        local east, south = s and s.x - x * wide or math.huge, s and s.y - y * high or 0
        local far = s and sqrt(east * east + south * south) or math.huge
        local next = s and on.stops and i == on.at
        if far <= radius * RIM or next then
            -- Facing counts against the clock from north, and the picture turns the other way under the player.
            local right, down = east * cos - south * sin, east * sin + south * cos
            local k = far > radius * RIM and radius * RIM / far or 1
            local px, py = right * scale * k, down * scale * k
            local group = on.stops and T.groupAt(on.map, on.what, s) or s.group
            local colour = COLOURS[group] or COLOURS.ore
            if next then
                draw.dot(px, py, SIZE * 1.8, COLOURS.white, 1, 3)
                draw.dot(px, py, SIZE * 1.3, colour, 1, 4, "disc")
            else
                draw.dot(px, py, SIZE, colour, s.n == 1 and not on.stops and 0.5 or 1)
                if on.passed and on.passed[i] then
                    draw.dot(px, py, SIZE * 0.5, COLOURS.hole, 1, 2, "disc")
                end
            end
        end
    end
    draw.finish()
end

-- Twenty times a second while the player moves, and once when he stands; nothing at all while there is nothing
-- to show.
local still, wait = false, 0
local function moveMini(_, elapsed)
    wait = wait + (elapsed or 0)
    if wait < 0.05 then
        return
    end
    wait = 0
    local moving = (Compat.speed() or 0) > 0 or Compat.minimapTurns()
    if moving or not still then
        still = not moving
        paintMini()
    end
end

-- Whether the minimap has anything to follow; the frame sleeps without it.
function M.wake()
    local on = Minimap ~= nil
        and not Farm.here.dungeon
        and (content(Farm.here.map) ~= nil or M.mode() ~= "off" and T.goal() ~= nil)
    if on and not mini then
        mini = CreateFrame("Frame", nil, Minimap)
        mini:SetAllPoints()
        mini:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 2)
        mini:EnableMouse(false)
        mini.draw = M.canvas(mini, true)
        M.mini = mini
    end
    if mini then
        mini:SetScript("OnUpdate", on and moveMini or nil)
        still = false
        if on then
            paintMini(true)
        else
            hideMini()
        end
    end
    paintWorld()
end

function M.choose(mode)
    F.db.settings.farmDots = mode
    F.Engine.changed(true)
    M.wake()
end

function M.chooseWorld(mode)
    F.db.settings.farmWorld = mode
    F.Engine.changed(true)
    M.wake()
end

-- The menus of the game's own two buttons for what a map shows. `onWorld`: the one of the world map.
local function addMenu(map, onWorld)
    local read, choose = M.mode, M.choose
    if onWorld then
        read, choose = M.worldMode, M.chooseWorld
    end
    return function(_, root)
        if not root or not root.CreateRadio then
            return
        end
        root:CreateDivider()
        root:CreateTitle("Forever Flip")
        for _, mode in ipairs(onWorld and M.WORLD or M.SHOWN) do
            root:CreateRadio(
                L(onWorld and mode == "both" and "Ore, herbs, merchants and the run" or M.WORDS[mode]),
                function()
                    return read() == mode
                end,
                function()
                    choose(mode)
                end
            )
        end
        local n = hiddenHere(map(), read())
        local caption = n > 0 and string.format(L("Only what I can gather (%s hidden)"), n)
            or L("Only what I can gather")
        root:CreateCheckbox(caption, onlyMine, function()
            UI.optionSet("farmCan", not onlyMine())
            F.Engine.changed(true)
        end)
        if read() == "run" and not Farm.run() then
            root:CreateTitle(L("No run is on, so This run shows nothing."))
        end
    end
end

local ready
function M.start()
    if ready then
        return
    end
    ready = true
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("WorldMapOnShow", openWorld, M)
        EventRegistry:RegisterCallback("MapCanvas.MapSet", function()
            if world and world:IsVisible() then
                world.over = nil
                paintWorld()
            end
        end, M)
        EventRegistry:RegisterCallback("WorldMapOnHide", function()
            if world then
                world:Hide()
            end
        end, M)
    end
    if Menu and Menu.ModifyMenu then
        pcall(Menu.ModifyMenu, "MENU_WORLD_MAP_TRACKING", addMenu(shownMap, true))
        pcall(
            Menu.ModifyMenu,
            "MENU_MINIMAP_TRACKING",
            addMenu(function()
                return Farm.here.map
            end)
        )
    end
    for _, event in ipairs({ "farmRun", "farmStop", "farmWay", "farmWalk", "farmZone" }) do
        F.Engine.listen(event, M.wake)
    end
    -- Which merchants pay is known once the plan is worked out.
    F.Engine.listen("farmPlan", paintWorld)
    M.wake()
end

local function firstWords(line)
    local words = Compat.readable(line) and line.leftText
    return type(words) == "string" and not Compat.secret(words) and words or nil
end

-- The tooltip of a vein or plant: its price and the player's own rate, under the game's lines.
local function onObject(tooltip, data)
    if tooltip ~= GameTooltip or not F.db or not Compat.readable(data) then
        return
    end
    local name = Compat.readable(data.lines) and firstWords(data.lines[1])
    local material = name and Farm.saved().names[name]
    T.sees(material)
    if F.db.settings.farmTip == false then
        return
    end
    for _, l in ipairs(material and V.vein(material) or {}) do
        tooltip:AddDoubleLine(l[1], l[2], 0.75, 0.75, 0.8, 1, 1, 1)
    end
end

-- What the pointer shows on the minimap: a line for each dot under it, some with a picture before the name.
local function onDot(_, data)
    if not F.db or not Farm.run() or not Compat.readable(data) or not Compat.readable(data.lines) then
        return
    end
    for _, line in ipairs(data.lines) do
        for name in (firstWords(line) or ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gmatch("[^\n]+") do
            T.sees(Farm.saved().names[name:match("^%s*(.-)%s*$")])
        end
    end
end
M.onObject, M.onDot, M.addMenu = onObject, onDot, addMenu

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Object then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Object, function(tooltip, data)
        F.Engine.try("farm tooltip", onObject, tooltip, data)
    end)
    if Enum.TooltipDataType.MinimapMouseover then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.MinimapMouseover, function(tooltip, data)
            F.Engine.try("farm minimap tooltip", onDot, tooltip, data)
        end)
    end
end

M.ARROW = ARROW
