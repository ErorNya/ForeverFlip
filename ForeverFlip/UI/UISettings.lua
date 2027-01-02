-- The Settings pages of the Modern window: cards in two columns, each a heading and rows of a name,
-- a grey line and what changes it. The settings themselves, the drafts behind Save and the profiles
-- are UISettingsForm.lua's.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local L = S.L
local text = S.text
local button = S.button
local editbox = S.editbox
local hint = S.hint
local R = F.Rules
local T = UI.theme
local Form = UI.common.form -- the settings, drafts, profiles and package both windows share
local C = T.rgb

-- The preview's measures in its own pixels, times T.K: a heading and a row, both with the hairline
-- over the row, on every page and on Profile, whose rows are a pixel shorter.
local K = T.K
local EDGE, INSET, GAP = K, 12 * K, 8 * K
local HEAD, ROW, DENSE_HEAD, DENSE_ROW, METRIC_ROW = 33 * K, 44 * K, 32 * K, 43 * K, 36 * K
UI.SET_HEAD, UI.SET_ROW = HEAD, ROW

local sectionIcons = {
    ["Every deal"] = "filter",
    ["Resale limits"] = "coins",
    ["Vendor limits"] = "shopping-bag",
    ["Spending limits"] = "wallet",
    ["Trade alerts"] = "bell",
    ["Filters for Deals"] = "filter",
    ["Checks and buying"] = "check",
    ["Market reset"] = "refresh-cw",
    ["Strategies in All"] = "layers",
    ["Purchase limits"] = "wallet",
    ["Vendor safeguards"] = "shopping-bag",
    ["Price protection"] = "coins",
    ["Inventory reserve"] = "wallet",
    ["My auctions"] = "upload",
    Undercuts = "trending-up",
    ["Market limits"] = "filter",
    Visibility = "eye",
    Scanning = "search",
    ["Sniper and quick scan"] = "crosshair",
    ["Saved deals"] = "clock",
    Professions = "book-open",
    ["Kinds of items"] = "filter",
    ["Scan sharing"] = "upload",
    ["Run card"] = "pickaxe",
    ["While you gather"] = "bell",
    ["Dots on the game's maps"] = "eye",
    ["Farm sharing"] = "upload",
    ["Send my price history"] = "download",
    ["Sync status"] = "database",
    ["Chat tab"] = "chat",
    ["Chat channels"] = "chat",
    Sound = "sound",
    ["Auction notices"] = "bell",
    Appearance = "layout-grid",
    ["UI scale"] = "monitor",
    Setup = "layers",
    Opening = "house",
    ["In the game"] = "settings",
    ["Item tooltip"] = "book-open",
    Demand = "chart-no-axes-column-increasing",
    ["Your data"] = "layers",
    ["Key bindings"] = "keyboard",
    ["Game shortcuts"] = "crosshair",
    ["How to set a key"] = "info",
    ["Saved data"] = "layers",
    ["Hidden from results"] = "filter",
    ["Settings package"] = "upload",
    Reset = "refresh-cw",
    Diagnostics = "settings",
    ["Advisor and Analytics"] = "chart-no-axes-column-increasing",
    Community = "sparkles",
    ["Full scan timing"] = "clock",
    ["Your last scan"] = "search",
    ["Rejected offers"] = "filter",
    ["Resale checks"] = "refresh-cw",
    ["Market reset checks"] = "layers",
    ["Highest price"] = "coins",
    ["Gold and stock"] = "wallet",
    ["Bid checks"] = "gavel",
    ["Other strategies"] = "sparkles",
}

-- The word at the right of a heading: how much a card matters, and in its tooltip why to use it.
local LEVELS = {
    Required = { C.green, "The strategy needs a rule here. A preset or the default already supplies one." },
    Optional = { C.muted, "You can skip this group. Change it only if it helps you play." },
    Advanced = { C.word, "Keep the defaults unless you need this particular rule." },
    Service = { { 0.655, 0.78, 0.925 }, "Use these tools to manage data or investigate a problem." },
}
local PURPOSE = {
    ["Spending limits"] = {
        "Required",
        "One deal limits how much gold a single purchase can use. One item also counts stock you own, so repeated buys of the same item do not tie up your whole wallet.",
    },
    ["Resale limits"] = {
        "Required",
        "Minimum profit screens out small gains after fees and deposits. Return screens out deals that tie up a lot of gold for that gain. Use both if you resell.",
    },
    ["Vendor limits"] = {
        "Optional",
        "Total profit covers the whole stack. Set a per-unit minimum to skip large stacks with tiny margins. Raise return if you want to spend less for the same gain. Skip these extra limits if you rarely sell to vendors.",
    },
    ["Every deal"] = {
        "Advanced",
        "Set a shared minimum only when you want the same profit or return floor across strategies. A higher shared floor overrides the preset. Leave both at 0 to use each strategy's own rules.",
    },
    ["Purchase limits"] = {
        "Optional",
        "Set a gold cap if you want to stop spending after several small purchases in one visit. Leave it at 0 if your profile limits are enough.",
    },
    ["Vendor safeguards"] = {
        "Advanced",
        "Reduce the vendor estimate if you have doubts about the price. Leave units listed only if you want to share a bargain with other buyers. Either choice can reduce profit.",
    },
    ["Market reset"] = {
        "Advanced",
        "Use these limits when buying up cheap listings to resell at a higher price. The item cap limits one market, the day cap limits repeated attempts, and the wallet share protects your remaining gold.",
    },
    ["Filters for Deals"] = {
        "Optional",
        "Ready deals have already passed a check. Hide weak data or raise Sale chance to exclude less certain resales. Use the cost cap to hide expensive offers. These filters work in Simple mode and on every page of Deals except Crafting and Levelling.",
    },
    ["Strategies in All"] = {
        "Optional",
        "Choose which strategies appear on All and in Simple mode. Each strategy keeps its own page and actions in Expert mode.",
    },
    Scanning = {
        "Optional",
        "Full scans start only when you press Full scan. Use Sniper for items close to a deal. Turn off learning if your manual searches should leave price history alone.",
    },
    ["Sniper and quick scan"] = {
        "Optional",
        "What the sniper and the quick scan look at. The full scan and the shopping list are not limited by these.",
    },
    ["Kinds of items"] = {
        "Optional",
        "Skip the kinds you do not trade. They leave the pages of Deals, and the checks go to the rest. What is on the shopping list is still looked for. Profiles do not change these switches.",
    },
    ["Saved deals"] = {
        "Optional",
        "Clearing deals removes offers from Bids and All too. You keep My bids, price history and stock.",
    },
    ["Chat tab"] = {
        "Optional",
        "Open the tab to review messages you missed. Enable auction lines to see when someone undercuts you or an auction comes back.",
    },
    ["Auction notices"] = {
        "Optional",
        "Use a profit threshold to reduce low-value alerts. Sound and taskbar flashes can help while you look away. Move the banner if it covers controls, adjust how long it stays, or increase the repeat interval to reduce duplicates.",
    },
    ["Chat channels"] = {
        "Optional",
        "Keep Errors for troubleshooting, Deals for offers, Trade for transactions and Scan for progress. Turn off channels you never read.",
    },
    Sound = {
        "Optional",
        "Use a sale sound when waiting for gold, an outbid sound when you plan to bid again, an undercut or unsold sound when you want to post again soon, or an error sound when you might miss chat. You can mute each of them.",
    },
    Appearance = {
        "Optional",
        "Choose the money format you read fastest. Compact rows fit more items on screen at the cost of smaller icons. Change language only if you prefer another translation.",
    },
    ["UI scale"] = {
        "Optional",
        "Pixel Perfect uses the native size. Manual accepts a percentage or a scale factor. Change text size to improve readability without scaling the whole window. Reduce motion if movement distracts you.",
    },
    Opening = {
        "Optional",
        "Choose Simple for fewer controls. In Expert, choose which tab opens first and where Forever Flip starts. Open the standard auction house for a single visit without changing your preference.",
    },
    ["In the game"] = {
        "Optional",
        "Mark deals if you use Buy. The merchant window helps when selling to a vendor. The interface and accent change appearance. The minimap button gives quick access. Docking helps position the Modern window.",
    },
    ["Item tooltip"] = {
        "Optional",
        "Use Shift if the extra lines crowd the tooltip. Selling compares current and usual prices. Recommendation adds a suggested action. Turn the whole block off if you only check prices at the auction house.",
    },
    Demand = {
        "Optional",
        "Show sales and Sale chance to judge how quickly an item might sell. The chart and references add price history. Show the faction if you compare houses, timing if you plan when to sell, and warnings if you want to see risks on hover.",
    },
    ["Your data"] = {
        "Optional",
        "Show your stock if you want to check what you own or have listed before buying more.",
    },
    ["Game shortcuts"] = {
        "Optional",
        "Bind only actions you repeat often. Buying, posting and cancelling still need a separate key press for each action.",
    },
    ["Scan sharing"] = {
        "Optional",
        "Send a full scan to the community if you use Forever Flip Sync. Accept scans from other players to fill gaps in your price history.",
    },
    ["Send my price history"] = {
        "Optional",
        "Choose Server, Guild or Group to send your prices once. To send them to one player, enter their name and click Send.",
    },
    ["Settings package"] = {
        "Service",
        "Export your settings before trying new values. Import that copy to restore them or to use them on another computer.",
    },
    ["Hidden from results"] = {
        "Service",
        "Review ignored items and sellers if an offer is missing. Restore Advisor rows if you want to see past suggestions again.",
    },
    Reset = {
        "Service",
        "Reset settings to start over with Balanced. Reset saved data only if you want to discard prices, sales and journal entries.",
    },
    Diagnostics = {
        "Service",
        "Check timings and rejected offers to explain a slow scan or missing deal. Trace records searches and checks. DEV mode adds clicks, events and frame timings for a bug report. Leave it off during normal play.",
    },
    ["Checks and buying"] = {
        "Required",
        "These switches decide whether All and the strategy pages show profile-safe deals or leads that still need a manual check.",
    },
    ["Trade alerts"] = {
        "Optional",
        "Filter small gains out of chat and banners without changing which deals appear. Adjust the banner and sounds in Alerts.",
    },
    ["Resale checks"] = {
        "Advanced",
        "An item is listed only when enough of it was seen sold at the price. Loosen these to see more resales with less proof behind them. Such a deal stands under the others and names the checks it misses.",
    },
    ["Market reset checks"] = {
        "Advanced",
        "A reset buys every cheap auction, so its units must sell before others post under you. Loosen these for more and larger resets, with more of your gold at risk.",
    },
    ["Highest price"] = {
        "Advanced",
        "These keep the price of a sale to what your scans saw. Every profile leaves them on, because a profit at a price nobody pays is not real.",
    },
    ["Gold and stock"] = {
        "Advanced",
        "What your gold, your unsold stock and the carry limit change in the deals you see.",
    },
    ["Bid checks"] = {
        "Optional",
        "Which auctions with a bid the Bids page keeps after a full scan. A longer time left lists more of them, and more buyers can still bid over you.",
    },
    ["Other strategies"] = {
        "Optional",
        "What a trip between houses must return, and whether a character who cannot disenchant looks for items to disenchant.",
    },
    Undercuts = {
        "Optional",
        "Set how far below the lowest price to go. Match at the floor lets you tie another seller without going below your minimum. Skip your own auctions so they never set the price you undercut.",
    },
    ["Price protection"] = {
        "Required",
        "Use minimum profit to cover the price paid and the fees. Deposits already lost do not count. The price floor protects you when a market drops. The higher minimum wins. Wait to leave the item in your bags instead of posting it at your floor.",
    },
    ["My auctions"] = {
        "Optional",
        "Cap the number of active lots for one item. The gain to relist filters out changes too small to cover a lost deposit. Flags only mark auctions for review. Each cancellation needs your input.",
    },
    ["Inventory reserve"] = {
        "Optional",
        "Keep materials for crafting and choose a stack size for buyers. A reserve rounds down to whole units. Turn off protection to sell all units without changing your reserve.",
    },
    ["Market limits"] = {
        "Optional",
        "Ignore unusually high prices so they do not influence your listing. Raise prices only when sales support it and supply is low.",
    },
    Visibility = {
        "Optional",
        "Hide items with no history or prices below your floor to shorten For sale. Your stock stays in your bags.",
    },
}

function UI.dealSettingsLinks(view, vendor, shown)
    if shown and not view.profitSettings then
        local label = vendor and "Vendor limits" or "Resale limits"
        view.profitSettings = button(view.frame, label, 150, function()
            UI.show("settings:presets")
        end)
    end
    if shown then
        local empty = view.empty
        local _, breaks = (empty:GetText() or ""):gsub("\n", "")
        local measured = empty.GetStringHeight and tonumber((empty:GetStringHeight()))
        local offset = -math.max(measured or 0, (breaks + 1) * 17) - 10
        if view.settingsOffset ~= offset then
            view.settingsOffset = offset
            view.profitSettings:ClearAllPoints()
            view.profitSettings:SetPoint("TOP", empty, "TOP", 0, offset)
        end
    end
    view.profitSettings:SetShown(shown)
end

-- Words and controls ------------------------------------------------------------------------
local function words(owner, font, value)
    local fs = text(owner, "GameFontHighlightSmall")
    fs:SetFontObject(font)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    if value then
        fs:SetText(value)
    end
    return fs
end
local function labelFont()
    return T.text("ForeverFlipSettingLabel", 11.4, C.white)
end
local function noteFont()
    return T.text("ForeverFlipSettingDescription", 10.1, C.muted)
end
local function cardNoteFont()
    return T.text("ForeverFlipCardNote", 10.5, C.muted)
end

-- A button of a row: 27 high, its caption 12 from both ends.
local function rowButton(parent, caption, onClick, width)
    local b = button(parent, caption, width or 40, onClick)
    b.labelHeight, b.labelPad, b.minWidth = 31 * K, 28 * K, width or 40
    b.fitWidth()
    return b
end

-- Several choices in one black field, the chosen one violet. `items`: { caption, value }; a caption
-- goes through L unless the item says `plain`. `choose(value)` answers a click on another one.
local SEGMENT = { inset = 4 * K, height = 25.4 * K, gap = 2 * K, pad = 20 * K, frame = 33.4 * K, size = 10.5 }
local UNIT = { inset = 3 * K, height = 24 * K, gap = K, pad = 11.5 * K, frame = 30 * K, size = 10.5, strong = true }
-- Each language under its own name, in letters every look can draw.
function UI.common.languages(tip)
    return {
        { "English", "en", plain = true, own = true, tip = tip },
        { "Українська", "uk", plain = true, own = true, tip = tip },
    }
end
local groups = setmetatable({}, { __mode = "k" })
local function segments(parent, items, choose, kind)
    kind = kind or SEGMENT
    local g = CreateFrame("Frame", nil, parent)
    g:SetHeight(kind.frame)
    T.box(g, "BACKGROUND", 0, "seg-group")
    g.buttons, g.items = {}, items
    for i, item in ipairs(items) do
        local b = button(g, item.plain and "" or item[1], 20, function()
            choose(item[2])
        end)
        if item.plain then
            b:SetText(item[1])
        end
        b.ffSize, b.ffPlain, b.ffOwn = kind.size, not kind.strong, item.own
        b.labelHeight, b.labelPad, b.minWidth = kind.height, item.pad or kind.pad, item.width or 22
        T.variant(b, "seg", true)
        if item.tip then
            hint(b, item[1], item.tip)
        end
        g.buttons[i] = b
    end
    -- A larger text size widens the captions, and the field with them.
    function g.layout()
        local x = kind.inset
        for i, b in ipairs(g.buttons) do
            b.fitWidth()
            b:ClearAllPoints()
            b:SetPoint("LEFT", g, "LEFT", x, 0)
            x = x + (tonumber((b:GetWidth())) or 0) + (i < #g.buttons and kind.gap or kind.inset)
        end
        g:SetWidth(x)
    end
    function g.show(value, enabled)
        for i, b in ipairs(g.buttons) do
            local variant = items[i][2] == value and "seg-on" or "seg"
            if rawget(b, "ffVariant") ~= variant then
                T.variant(b, variant, true)
            end
            b:SetEnabled(enabled ~= false)
        end
        g.value = value
    end
    g.layout()
    groups[g] = true
    return g
end

local function switch(parent, checked)
    local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    box:SetSize(39 * K, 22 * K)
    if box.SetHitRectInsets then
        box:SetHitRectInsets(-6, -6, -8, -8)
    end
    UI.skin("check", box)
    box:SetChecked(checked)
    return box
end

-- The setup window's rows are made of the same controls.
UI.common.segments, UI.common.switch = segments, switch

-- Cards -------------------------------------------------------------------------------------
local function purposeBadge(c, title, mid)
    local entry = PURPOSE[title]
    if not entry then
        return
    end
    local ink = LEVELS[entry[1]][1]
    local b = CreateFrame("Frame", nil, c)
    b:SetHeight(20.1)
    b:SetPoint("RIGHT", c, "TOPRIGHT", -INSET, mid)
    local mark = b:CreateTexture(nil, "ARTWORK")
    T.asset(mark, "icon-info", 11.4, 12)
    mark:SetPoint("RIGHT", 0, 0)
    mark:SetVertexColor(ink[1], ink[2], ink[3])
    local level = words(b, T.strong("ForeverFlipCardLevel" .. entry[1], 10.1, ink), L(entry[1]))
    level:SetPoint("RIGHT", mark, "LEFT", -5.6, T.TEXT_LIFT)
    b:SetWidth((tonumber((level:GetStringWidth())) or 40) + 20.5)
    UI.hoverOnly(b)
    b:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
            GameTooltip:SetText(L(title), 1, 1, 1, 1, true)
            GameTooltip:AddLine(L(entry[1]) .. ". " .. L(LEVELS[entry[1]][2]), ink[1], ink[2], ink[3], true)
            GameTooltip:AddLine(L(entry[2]), 1, 1, 1, true)
            UI.tipShow(GameTooltip)
        end
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    c.badge, b.level = b, entry[1]
    return b
end

-- The next card of a column (side 1 or 2), or one across the page under both (side 0). It grows with
-- the rows given to it, so a column's next card is made after the last row of this one. `note`: the
-- grey words at the right of the heading.
local function block(p, title, side, note)
    local ends = rawget(p, "columnEnds") or { 0, 0 }
    p.columnEnds = ends
    local top = side == 0 and math.max(ends[1], ends[2]) or ends[side]
    top = top > 0 and top + GAP or 0
    local dense = rawget(p, "dense")
    local c = CreateFrame("Frame", nil, p)
    c:SetPoint("TOPLEFT", p, side == 2 and "TOP" or "TOPLEFT", side == 2 and GAP / 2 or 0, -top)
    c:SetPoint("TOPRIGHT", p, side == 1 and "TOP" or "TOPRIGHT", side == 1 and -GAP / 2 or 0, -top)
    T.panel(c, C.panel, C.line)
    local cards = rawget(p, "settingsCards") or {}
    p.settingsCards = cards
    cards[#cards + 1] = c
    c.count, c.designTop, c.side = 0, -top, side
    local depth = title and (dense and DENSE_HEAD or HEAD) or EDGE
    local rules = {}
    local function grow()
        c.contentHeight = depth + EDGE
        c:SetHeight(c.contentHeight)
        if side == 0 then
            ends[1], ends[2] = top + c.contentHeight, top + c.contentHeight
        else
            ends[side] = top + c.contentHeight
        end
    end
    function c.drawRules()
        for _, line in ipairs(rules) do
            T.panelRule(line, c, line.depth, line.left, line.right, C.rule)
        end
        local ink = C.word
        if rawget(c, "headingIcon") then
            c.headingIcon:SetVertexColor(ink[1], ink[2], ink[3])
        end
    end
    -- A hairline `depth` under the card's top, between `left` and `right` of its sides.
    function c.rule(at, left, right)
        local line = c:CreateTexture(nil, "ARTWORK")
        line.depth, line.left, line.right = at, left or INSET, right or -INSET
        rules[#rules + 1] = line
        T.panelRule(line, c, at, line.left, line.right, C.rule)
    end
    if title then
        local mid = -depth / 2
        local icon = c:CreateTexture(nil, "OVERLAY")
        icon.ff = true
        T.asset(icon, "icon-" .. (sectionIcons[title] or "layers"), 14, 15)
        icon:SetPoint("LEFT", c, "TOPLEFT", INSET, mid)
        c.headingIcon = icon
        local t = words(c, T.heading("ForeverFlipCardHead", 10.1, C.word), T.caps(L(title)))
        t:SetPoint("LEFT", c, "TOPLEFT", 30.7, mid + T.TEXT_LIFT)
        c.title = t
        local badge = purposeBadge(c, title, mid)
        local sub = words(c, cardNoteFont(), note or "")
        sub:SetPoint(
            "RIGHT",
            badge or c,
            badge and "LEFT" or "TOPRIGHT",
            badge and -6 or -INSET,
            badge and T.TEXT_LIFT or mid + T.TEXT_LIFT
        )
        sub:SetPoint("LEFT", t, "RIGHT", 10, 0)
        sub:SetJustifyH("RIGHT")
        c.subtitle = sub
        c.drawRules()
    end
    -- Room for something of the card's own; returns the depth it starts at.
    function c.space(height)
        local at = depth
        depth = depth + height
        grow()
        return at
    end
    -- The next row, a hairline above it: its name, its grey line (false for none, "" for one that is
    -- written later). `row.put(control)` stands controls from the row's right end to the left,
    -- `row.pause(on)` greys the row whose setting does nothing now.
    function c.row(label, about, height)
        height = height or rawget(p, "rowHeight") or (dense and DENSE_ROW or ROW)
        c.rule(depth)
        local r = { card = c, mid = -(depth + height / 2 + EDGE / 2) }
        local top = c.space(height)
        c.count = c.count + 1
        if label then
            local name = words(c, labelFont(), L(label))
            r.name, r.label = name, label
            r.found = UI.common.settingRow(p, name, label, about, title)
            if r.found then
                r.found.card, r.found.top, r.found.height = c, top, height
            end
            if about then
                r.note = words(c, noteFont(), L(about))
            end
        end
        local last
        local function place(fs, y)
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", c, "TOPLEFT", INSET, r.mid + y)
            if last then
                fs:SetPoint("RIGHT", last, "LEFT", -10, y)
            else
                fs:SetPoint("RIGHT", c, "TOPRIGHT", -INSET, r.mid + y)
            end
        end
        function r.fit()
            if r.name then
                place(r.name, (r.note and 7.25 or 0) + T.TEXT_LIFT)
            end
            if r.note then
                place(r.note, -7.85 + T.TEXT_LIFT)
            end
        end
        function r.put(control, gap)
            control:ClearAllPoints()
            if last then
                control:SetPoint("RIGHT", last, "LEFT", -(gap or 7 * K), 0)
            else
                control:SetPoint("RIGHT", c, "TOPRIGHT", -INSET, r.mid)
            end
            last = control
            r.last = control
            r.fit()
            return control
        end
        function r.say(value)
            r.note:SetText(value)
        end
        function r.pause(on)
            on = on and true or false
            if r.paused ~= on then
                r.paused = on
                local ink = on and C.muted or C.white
                r.name:SetText(L(label) .. (on and UI.C.warn .. " • " .. L("Paused") .. "|r" or ""))
                r.name:SetTextColor(ink[1], ink[2], ink[3])
            end
        end
        r.fit()
        return r
    end
    -- A grey sentence under the rows.
    function c.hint(value)
        local height = dense and 28 * K or 34 * K
        c.rule(depth)
        local at = c.space(height)
        local line = words(c, cardNoteFont(), L(value))
        line:SetPoint("LEFT", c, "TOPLEFT", INSET, -(at + height / 2) + T.TEXT_LIFT)
        line:SetPoint("RIGHT", c, "TOPRIGHT", -INSET, -(at + height / 2) + T.TEXT_LIFT)
        UI.hoverOnly(line)
        UI.tip(line, nil, value, "ANCHOR_TOP")
        return line
    end
    grow()
    return c
end

-- The next cards of both columns start at one height (the pages the preview lays out as a grid).
local function level(p)
    local ends = p.columnEnds
    ends[1] = math.max(ends[1], ends[2])
    ends[2] = ends[1]
end

-- Redraw even hidden pages when their physical scale changes, leaving unsaved numbers alone.
function UI.refreshSettingPixels()
    for g in pairs(groups) do
        g.layout()
    end
    for _, page in pairs(UI.settingFrames or {}) do
        for _, section in ipairs(rawget(page, "settingsCards") or {}) do
            section.drawRules()
        end
    end
    for _, e in ipairs(Form.boxes) do
        if rawget(e, "mark") then
            e.mark(rawget(e, "marked"))
        end
    end
end

-- Percent and Exact beside the number box `e`; `note(text)` shows the grey line of the unit in use.
local function unitGroup(parent, e, kind, note)
    local group = CreateFrame("Frame", nil, parent)
    group:SetHeight(kind.frame)
    T.box(group, "BACKGROUND", 0, "seg-group")
    local units = Form.unitButtons(e, function(label, _, onClick)
        local b = button(group, label, 20, onClick)
        b.ffSize = kind.size
        b.labelHeight, b.labelPad, b.minWidth = kind.height, kind.pad, label == "%" and 28.1 or 37.3
        T.variant(b, "seg", true)
        return b
    end, function(b, on)
        T.variant(b, on and "seg-on" or "seg", true)
    end, note)
    function group.layout()
        units.percent.fitWidth()
        units.exact.fitWidth()
        units.percent:SetPoint("LEFT", group, "LEFT", kind.inset, 0)
        units.exact:SetPoint("LEFT", units.percent, "RIGHT", kind.gap, 0)
        local width = (tonumber((units.percent:GetWidth())) or 0) + (tonumber((units.exact:GetWidth())) or 0)
        group:SetWidth(width + kind.gap + 2 * kind.inset)
    end
    group.layout()
    groups[group] = true
    return group, units
end
UI.common.unitGroup = unitGroup

-- A number at the right end of a row: its unit, percent or exact, and the box. The grey line names
-- what the number is taken of, follows the unit and ends in what the number is worth now.
local function field(c, key, route)
    local r = c.row(R.field(key).label, "")
    r.name:SetText(r.name:GetText() .. Form.exclusive(key))
    r.found.body = Form.HELP[key]
    local e = editbox(c, 93.1)
    e:SetSize(93.1, 25.5)
    local surface = rawget(e, "ffField")
    if surface then
        surface.m:ClearAllPoints()
        surface.m:SetAllPoints(e)
    end
    e:SetFontObject(T.mono("ForeverFlipSettingValue", 11.4, C.word))
    e:SetJustifyH("RIGHT")
    if e.SetTextInsets then
        e:SetTextInsets(6, 6, 0, 0)
    end
    Form.add(e, key, route)
    local group, units = unitGroup(c, e, UNIT, function(note)
        local worth = Form.worth(e)
        r.say(note .. (worth and " • " .. worth or ""))
    end)
    r.put(e)
    r.put(group, 6 * K)
    function e.mark(wrong)
        T.fieldOutline(e, wrong and C.red or nil)
        local ink = wrong and C.red or C.word
        e:SetTextColor(ink[1], ink[2], ink[3])
    end
    -- A number that does nothing now is dimmed and takes no typing; what was typed in it stays.
    function e.pause(on)
        r.pause(on)
        e:SetEnabled(not on)
        e:SetAlpha(on and 0.5 or 1)
        units.percent:SetEnabled(not on)
        units.exact:SetEnabled(not on)
    end
    e.mark(false)
    e.paintUnit()
    e.row = r
    return e
end

local function fields(c, name, route)
    for _, key in ipairs(Form.FIELDS[name]) do
        field(c, key, route)
    end
end

-- A row with a switch; `body` is its tooltip, `about` the grey line.
local function cardCheck(c, label, body, checked, onClick, about)
    local r = c.row(label, about)
    local box = switch(c, checked)
    r.put(box)
    box:SetScript("OnClick", function(self, ...)
        return F.Log.action("check " .. tostring(label) .. " " .. tostring(self:GetChecked()), onClick, self, ...)
    end)
    box.label, box.row = r.name, r
    if body then
        hint(box, label, body)
        r.found.body = body
    end
    return box
end

-- A row of choices of one saved setting. `after(value)` runs once the setting has it.
local function choiceRow(c, label, about, items, key, after, read)
    local r = c.row(label, about)
    local g
    g = segments(c, items, function(value)
        if g.value == value then
            if g.again then
                g.again(value)
            end
            return
        end
        if key then
            F.db.settings[key] = value
        end
        after(value)
    end)
    r.put(g)
    g.row = r
    function g.sync(paused)
        local value
        if read then
            value = read()
        else
            value = F.db.settings[key]
        end
        g.show(value, not paused)
        r.pause(paused)
    end
    return g
end

-- A row with one word or number at its right end.
local function metric(c, label, page)
    local r = c.row(label, nil, METRIC_ROW)
    local value = words(c, T.mono("ForeverFlipSettingMetric", 12.3, C.word))
    value:SetJustifyH("RIGHT")
    r.put(value)
    if page then
        local link = CreateFrame("Button", nil, c)
        link:SetAllPoints(value)
        link:SetScript("OnEnter", function()
            value:SetTextColor(C.white[1], C.white[2], C.white[3])
        end)
        link:SetScript("OnLeave", function()
            value:SetTextColor(C.word[1], C.word[2], C.word[3])
        end)
        link:SetScript("OnClick", function()
            F.Engine.input()
            UI.show(page)
        end)
        value.link = link
    end
    value.row = r
    return value, r
end

UI.SETTING_PAGES = {}
for i, page in ipairs(UI.groupOf("settings").pages) do
    UI.SETTING_PAGES[i] = page[1] == "settings" and "general" or page[1]:sub(10)
end

function UI.settingTabOf(id)
    -- Names the pages had before; Sharing and Sniper are part of Scanning now.
    if id == "settings:auto" or id == "settings:share" or id == "settings:sniper" then
        return "settings:scan"
    end
    if id == "settings:developer" then
        return id
    end
    if id == "settings" or id == "settings:general" then
        return "settings"
    end
    if type(id) == "string" and id:sub(1, 9) == "settings:" then
        for _, name in ipairs(UI.SETTING_PAGES) do
            if name == id:sub(10) then
                return id
            end
        end
        return "settings"
    end
end

function UI.createSettings(p)
    UI.settingFrames = {}
    local function addPage(name)
        local frame = CreateFrame("Frame", nil, p)
        frame:SetAllPoints(p)
        frame:Hide()
        frame.optionBoxes = {}
        UI.settingFrames[name] = frame
    end
    for _, name in ipairs(UI.SETTING_PAGES) do
        addPage(name)
    end
    addPage("developer")
    local pages = UI.settingFrames
    UI.createSettingsBar(p)
    -- Every page with numbers is made at once: they share one Save and one set of drafts.
    UI.createProfileSettings(pages.presets)
    UI.createBuyingSettings(pages.general)
    UI.createCheckSettings(pages.checks)
    UI.createSellingSettings(pages.safety)
    UI.createScanSettings(pages.scan)
    UI.createMessageSettings(pages.messages)
    UI.createDisplaySettings(pages.display)
    UI.createDeveloperSettings(pages.developer)
    pages.tooltips.build = UI.createTooltipSettings
    pages.farm.build = UI.createFarmSettings
    pages.keys.build = UI.createKeySettings
    pages.data.build = UI.createDataSettings
    UI.loadSettings()
end

-- Profile -----------------------------------------------------------------------------------
local CARD = { ink = { 0.071, 0.071, 0.071 }, about = { 0.737, 0.737, 0.737 }, onText = { 0.882, 0.878, 1 } }
local WARCRAFT_CARD = { ink = { 0.09, 0.067, 0.043 }, about = C.muted, onText = C.soft }
local DANGER = {
    fill = { 0.141, 0.082, 0.102 },
    line = { 0.663, 0.267, 0.345 },
    name = { 1, 0.518, 0.596 },
    onFill = { 0.278, 0.125, 0.169 },
    onLine = { 1, 0.396, 0.49 },
    onName = { 1, 0.824, 0.855 },
}
local function presetCard(strip, name)
    local spec, danger = Form.PRESETS[name], name == "allDeals"
    local plain = T.warcraft and WARCRAFT_CARD or CARD
    local b = CreateFrame("Button", nil, strip)
    b:SetSize(179.6, 80.6)
    if b.RegisterForClicks then
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    local fill = T.rect(b, "BACKGROUND", 0, plain.ink)
    fill:SetAllPoints(b)
    T.border(b, C.line)
    local hover = T.rect(b, "HIGHLIGHT", 0, C.white, 0.05)
    hover:SetAllPoints(b)
    local icon = b:CreateTexture(nil, "OVERLAY")
    T.asset(icon, "icon-" .. spec.icon, 14.9, 15)
    icon:SetPoint("CENTER", b, "TOPLEFT", 15.35, -15.35)
    -- The tick says which profile is in use without the colour.
    local tick = b:CreateTexture(nil, "OVERLAY")
    T.asset(tick, "icon-check", 14.9, 15)
    tick:SetPoint("CENTER", b, "TOPRIGHT", -15.35, -15.35)
    local label = words(b, T.strong("ForeverFlipProfileName", 12.3, C.white), L(UI.PRESET_LABELS[name]))
    label:SetPoint("LEFT", b, "TOPLEFT", 29.9, -15.35 + T.TEXT_LIFT)
    label:SetPoint("RIGHT", b, "TOPRIGHT", -24, -15.35 + T.TEXT_LIFT)
    local about = words(b, T.text("ForeverFlipProfileDetail", 10.1, C.white), L(spec.about))
    about:SetPoint("LEFT", b, "TOPLEFT", 7.9, -32.7 + T.TEXT_LIFT)
    about:SetPoint("RIGHT", b, "TOPRIGHT", -4, -32.7 + T.TEXT_LIFT)
    UI.hoverOnly(about)
    local limits = words(b, T.text("ForeverFlipProfileNumbers", 10.5, C.white), Form.presetLimits(name))
    limits:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 7.9, 8.4)
    limits:SetHeight(32)
    limits:SetWidth(163.8)
    limits:SetWordWrap(true)
    limits:SetJustifyV("BOTTOM")
    limits:SetSpacing(3.8)
    b.limits = limits
    function b.select(on)
        b.selected = on
        local ground = danger and (on and DANGER.onFill or DANGER.fill) or on and C.accentSoft or plain.ink
        local line = danger and (on and DANGER.onLine or DANGER.line) or on and C.blue or C.line
        local ink = danger and (on and DANGER.onName or DANGER.name) or on and C.word or C.white
        local body = on and (danger and DANGER.onName or plain.onText)
        fill:SetColorTexture(ground[1], ground[2], ground[3], 1)
        T.border(b, line)
        tick:SetShown(on)
        icon:SetVertexColor(ink[1], ink[2], ink[3])
        tick:SetVertexColor(ink[1], ink[2], ink[3])
        label:SetTextColor(ink[1], ink[2], ink[3])
        local grey, soft = body or plain.about, body or C.soft
        about:SetTextColor(grey[1], grey[2], grey[3])
        limits:SetTextColor(soft[1], soft[2], soft[3])
    end
    b:SetScript("OnClick", function(_, mouse)
        F.Engine.input()
        if mouse == "RightButton" then
            UI.showWhy(name)
        else
            UI.applyPreset(name)
        end
    end)
    b:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L(UI.PRESET_LABELS[name]), 1, 0.82, 0, 1, true)
            GameTooltip:AddLine(UI.presetTip(name), 1, 1, 1, true)
            if rawget(self, "selected") then
                GameTooltip:AddLine(L("This profile is in use."), 0.52, 0.79, 0.44, true)
            end
            UI.tipShow(GameTooltip)
        end
    end)
    b:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    return b
end

-- Violet words that open something, with a small icon after them.
local function linkButton(parent, caption, iconName, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(20)
    local label = words(b, T.text("ForeverFlipSettingLink", 11.4, C.word), L(caption))
    label:SetPoint("LEFT", 0, T.TEXT_LIFT)
    local mark = b:CreateTexture(nil, "ARTWORK")
    T.asset(mark, "icon-" .. iconName, 12.3, 12)
    mark:SetPoint("LEFT", label, "RIGHT", 6.6, -T.TEXT_LIFT)
    local function ink(color)
        label:SetTextColor(color[1], color[2], color[3])
        mark:SetVertexColor(color[1], color[2], color[3])
    end
    ink(C.word)
    function b.layout()
        b:SetWidth((tonumber((label:GetStringWidth())) or 60) + 18.9)
    end
    b.layout()
    groups[b] = true
    b:SetScript("OnClick", function()
        F.Engine.input()
        onClick()
    end)
    function b.light(on)
        ink(on and C.white or C.word)
    end
    return b
end
local function lightOnHover(b)
    b:HookScript("OnEnter", function()
        b.light(true)
    end)
    b:HookScript("OnLeave", function()
        b.light(false)
    end)
end

-- My profiles: a place, its name, what it holds, and the two actions.
local function profileSlots(p)
    local c = block(p, nil, 0)
    c.space(39.8)
    local mid = -20.8
    local icon = c:CreateTexture(nil, "ARTWORK")
    icon.ff = true
    T.asset(icon, "icon-layers", 14.9, 15)
    icon:SetPoint("LEFT", c, "TOPLEFT", INSET, mid)
    c.headingIcon = icon
    c.drawRules()
    local title = words(c, T.strong("ForeverFlipSettingSlots", 12.3, C.white), L("My profiles"))
    title:SetPoint("LEFT", c, "TOPLEFT", 31.6, mid + T.TEXT_LIFT)
    local places = {}
    for i = 1, #R.SLOTS do
        places[i] = { tostring(i), i, plain = true, width = 28.1 }
    end
    local g = segments(c, places, function(slot)
        UI.profileName:ClearFocus() -- a name being typed is the place's it was typed for
        UI.profileSlot = slot
        UI.refreshPreset()
        UI.updateSave()
    end)
    g:SetPoint("LEFT", title, "RIGHT", 7.6, -T.TEXT_LIFT)
    for i, b in ipairs(g.buttons) do
        b.dot = T.dot(b, 3.5, C.green)
        b.dot:SetPoint("LEFT", b:GetFontString() or b, "RIGHT", 2.5, 0)
        b:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(Form.slotName(i), 1, 0.82, 0, 1, true)
                local first, second = Form.slotSummary(i)
                GameTooltip:AddLine(UI.personalProfile(i) and first .. "\n" .. second or L("Empty"), 1, 1, 1, true)
                UI.tipShow(GameTooltip)
            end
        end)
    end
    local name = editbox(c, 129.8)
    name:SetSize(129.8, 25.5)
    local surface = rawget(name, "ffField")
    if surface then
        surface.m:ClearAllPoints()
        surface.m:SetAllPoints(name)
    end
    name:SetPoint("LEFT", g, "RIGHT", 7.9, 0)
    name:SetFontObject(T.text("ForeverFlipSettingSlotName", 11.4, C.white))
    name:SetTextInsets(7.5, 6, 0, 0)
    name:SetMaxLetters(R.NAME_LETTERS)
    local ghost = words(name, T.text("ForeverFlipSettingSlotGhost", 11.4, C.muted))
    ghost:SetPoint("LEFT", 7.5, T.TEXT_LIFT)
    local function showGhost()
        ghost:SetShown((name:GetText() or "") == "")
    end
    name:SetScript("OnTextChanged", showGhost)
    name:SetScript("OnEnterPressed", name.ClearFocus)
    name:HookScript("OnEditFocusLost", function(self)
        Form.nameSlot(UI.profileSlot, self:GetText())
    end)
    hint(name, "Profile name", "Up to 24 letters. The name shows here and in the settings package.")
    UI.profileName = name
    UI.useMineButton = rowButton(c, "Apply", UI.useMyProfile)
    UI.useMineButton:SetPoint("RIGHT", c, "TOPRIGHT", -INSET, mid)
    hint(UI.useMineButton, "Apply", "Restores the limits, units and switches saved in this place.")
    UI.rememberButton = rowButton(c, "Remember", UI.rememberProfile)
    UI.rememberButton:SetPoint("RIGHT", UI.useMineButton, "LEFT", -6.2, 0)
    UI.rememberButton:SetMotionScriptsWhileDisabled(true)
    hint(
        UI.rememberButton,
        "Remember",
        "Saves the current limits, units and switches of Profile, Buying, Deal checks and Selling in this place. Save or discard typed numbers first."
    )
    local lines = {}
    for i = 1, 2 do
        lines[i] = words(c, cardNoteFont())
        lines[i]:SetPoint("LEFT", name, "RIGHT", 8.8, 0)
    end
    lines[1]:SetFontObject(cardNoteFont())
    function UI.refreshSlots()
        local slot = UI.profileSlot
        local first, second = Form.slotSummary(slot)
        local filled = UI.personalProfile(slot) ~= nil
        g.show(slot)
        for i, b in ipairs(g.buttons) do
            b.dot:SetShown(UI.personalProfile(i) ~= nil)
        end
        if not name:HasFocus() then
            name:SetText(Form.givenName(slot) or "")
        end
        ghost:SetText(string.format(L("Profile %d"), slot))
        showGhost()
        local ink = filled and C.white or C.muted
        lines[1]:SetText(first)
        lines[1]:SetTextColor(ink[1], ink[2], ink[3])
        lines[2]:SetText(second or "")
        for i, line in ipairs(lines) do
            local y = (second and (i == 1 and 6.8 or -6.8) or 0) + T.TEXT_LIFT
            line:ClearAllPoints()
            line:SetPoint("LEFT", name, "RIGHT", 8.8, y)
            line:SetPoint("RIGHT", UI.rememberButton, "LEFT", -10, y)
        end
        local caption = L(filled and "Update" or "Remember")
        if UI.rememberButton:GetText() ~= caption then
            UI.rememberButton:SetText(caption)
            UI.rememberButton.fitWidth()
        end
    end
end

function UI.createProfileSettings(p)
    p.dense = true
    local strip = block(p, nil, 0)
    strip.space(122.8)
    local mark = strip:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("LEFT", strip, "TOPLEFT", INSET, -18.8)
    local status = words(strip, T.strong("ForeverFlipProfileStatus", 14, C.white))
    status:SetPoint("LEFT", strip, "TOPLEFT", 30.7, -18.8 + T.TEXT_LIFT)
    UI.profileStatus = status
    local applies =
        words(strip, T.text("ForeverFlipProfileApplies", 10.5, C.soft), L("Also sets Buying, Checks, Selling, Lots."))
    applies:SetPoint("LEFT", status, "RIGHT", 8, 0)
    UI.presetTrading = linkButton(strip, "Buying rules", "chevron-right", function()
        UI.show("settings")
    end)
    UI.presetTrading:SetPoint("RIGHT", strip, "TOPRIGHT", -INSET, -18.8)
    lightOnHover(UI.presetTrading)
    UI.whyButton = linkButton(strip, "Why these values", "info", function()
        UI.showWhy()
    end)
    UI.whyButton:SetPoint("RIGHT", UI.presetTrading, "LEFT", -7.9, 0)
    hint(
        UI.whyButton,
        "Why these values",
        "What the profile in use sets, which of it was measured and how deals are worked out. Right-click a profile to read about that one."
    )
    lightOnHover(UI.whyButton)
    UI.presetButtons = {}
    for i, name in ipairs(UI.PRESET_ORDER) do
        local b = presetCard(strip, name)
        b:SetPoint("TOPLEFT", strip, "TOPLEFT", INSET + (i - 1) * 184.9, -36.8)
        UI.presetButtons[name] = b
    end
    function UI.refreshPreset()
        local active = UI.currentPreset()
        status:SetText(Form.presetName(active))
        local spec = Form.PRESETS[active]
        T.asset(mark, "icon-" .. (spec and spec.icon or "layers"), 14, 15)
        mark:SetVertexColor(C.word[1], C.word[2], C.word[3])
        for key, b in pairs(UI.presetButtons) do
            b.select(active == key)
        end
        UI.refreshSlots()
    end
    profileSlots(p)

    -- Every deal first, then each kind's own limits, so one screen says which limit holds a deal.
    local route = "settings:presets"
    local every = block(p, "Every deal", 1)
    fields(every, "every", route)
    every.hint("Each deal must also meet the limits for its strategy.")
    fields(block(p, "Resale limits", 1), "resale", route)
    fields(block(p, "Trade alerts", 1, L("Banner and chat")), "alerts", route)
    local spending = block(p, "Spending limits", 2)
    fields(spending, "spending", route)
    UI.walletNote = spending.subtitle
    fields(block(p, "Vendor limits", 2), "vendor", route)
    p:SetScript("OnShow", function()
        UI.walletNote:SetText(L("Wallet") .. " • " .. Form.noteMoney(F.Engine.wallet()))
        UI.refreshPreset()
    end)
end

-- Switches ----------------------------------------------------------------------------------
-- What the preview words shorter than Form.SWITCHES: the name, the grey line (false for none).
local WORDS = {
    shareReceive = { "Accept scans from other players", false },
    shareChannel = { "Join the realm channel", false },
}
-- A switch of one saved setting; its words are Form.SWITCHES unless given here.
local function choice(p, c, key, label, about, hintText)
    local shared = not label and Form.SWITCHES[key]
    if shared then
        label, about, hintText = shared[1], shared[2], shared[3]
        if WORDS[key] then
            label, about = WORDS[key][1], WORDS[key][2]
        end
    end
    hintText = hintText or about or nil
    local box = cardCheck(c, label, hintText and Form.body(key, hintText), UI.optionChecked(key), function(b)
        UI.optionSet(key, b:GetChecked() and true or false)
        b:SetChecked(UI.optionChecked(key))
        UI.refresh()
    end, about)
    box.label:SetText(box.label:GetText() .. Form.exclusive(key))
    box.setting = key
    p.optionBoxes[#p.optionBoxes + 1] = box
    return box
end

local function choices(p, c, ...)
    for i = 1, select("#", ...) do
        choice(p, c, (select(i, ...)))
    end
end

local function syncChecks(frame)
    for _, box in ipairs(frame.optionBoxes) do
        box:SetChecked(UI.optionChecked(box.setting))
    end
end

-- A switch changed outside Settings (the Sniper button over the pages) shows here as well.
function UI.syncOptions(page)
    local frame = UI.settingFrames and UI.settingFrames[page]
    if frame and frame:IsVisible() then
        syncChecks(frame)
    end
end

-- Where the settings of a card work: "Deals • 1 • All".
local function place(...)
    local out = {}
    for i = 1, select("#", ...) do
        local part = select(i, ...)
        out[i] = type(part) == "number" and tostring(part) or L(part)
    end
    return table.concat(out, " • ")
end

-- Buying ------------------------------------------------------------------------------------
function UI.createBuyingSettings(p)
    local route = "settings"
    -- Four headings in each column end above the Save bar only with lower rows.
    p.dense, p.rowHeight = true, 41 * K
    local filters = block(p, "Filters for Deals", 1, place("Deals", "shared"))
    choices(p, filters, "allReadyOnly", "allHideWeak")
    fields(filters, "filters", route)
    choices(p, block(p, "Checks and buying", 1, place("Deals", "shared")), "profileLimits", "reviewLeads")
    fields(block(p, "Market reset", 1, place("Deals", 3, "Market reset")), "reset", route)
    fields(block(p, "Purchase limits", 1, place("Deals", "shared")), "purchase", route)

    -- Seven strategies in two columns; what the switches do stands in the eighth cell.
    local strategies = block(p, "Strategies in All", 2)
    local width, step = 218.4, 227.2
    UI.strategySwitches = {}
    local at = 0
    local function cell(i)
        local left = (i - 1) % 2 * step
        if left == 0 then
            at = strategies.space(ROW)
        end
        strategies.rule(at, INSET + left, left == 0 and -(INSET + step) or -INSET)
        return INSET + left, -(at + ROW / 2 + EDGE / 2)
    end
    for i, strategy in ipairs(R.STRATEGIES) do
        local key = strategy[1]
        local x, mid = cell(i)
        local box = switch(strategies, F.db.settings[key] ~= false)
        box:SetPoint("RIGHT", strategies, "TOPLEFT", x + width, mid)
        box:SetScript("OnClick", function(self)
            F.Engine.input()
            F.db.settings[key] = self:GetChecked() and true or false
            UI.refreshStrategySwitches()
            UI.refresh()
        end)
        local name = words(strategies, labelFont(), L(strategy[2]))
        name:SetPoint("LEFT", strategies, "TOPLEFT", x, mid + T.TEXT_LIFT)
        name:SetPoint("RIGHT", box, "LEFT", -8, T.TEXT_LIFT)
        box.label = name
        UI.common.settingRow(p, name, strategy[2], nil, "Strategies in All")
        hint(box, strategy[2], Form.STRATEGY_TIP)
        UI.strategySwitches[key] = box
    end
    local x, mid = cell(#R.STRATEGIES + 1)
    local note = words(strategies, noteFont(), L(Form.STRATEGY_NOTE))
    note:SetWordWrap(true)
    note:SetSpacing(3)
    note:SetPoint("LEFT", strategies, "TOPLEFT", x, mid)
    note:SetWidth(width)
    UI.strategyCount = strategies.subtitle
    choices(p, block(p, "Kinds of items", 2, place("Deals", "shared")), unpack(Form.SNIPER_KINDS))
    fields(block(p, "Vendor safeguards", 2, place("Deals", 5, "To vendor")), "safeguards", route)
    UI.refreshStrategySwitches()
end

-- Deal checks -------------------------------------------------------------------------------
-- What a found offer must pass (Market.CHECKS), by strategy in the order of the Deals tabs.
function UI.createCheckSettings(p)
    local route = "settings:checks"
    -- Twelve rows and three headings in each column end above the Save bar only with lower rows.
    p.dense, p.rowHeight = true, 41 * K
    local resale = block(p, "Resale checks", 1, place("Deals", 2, "Resale"))
    fields(resale, "resaleChecks", route)
    choices(p, resale, "resaleSeenOnly", "resaleNeedsData", "skipNeverSold")
    local stock = block(p, "Gold and stock", 1, place("Deals", "shared"))
    choices(p, stock, "hideOverGold", "countHeld", "lowerUnsold", "carryLimit")
    local other = block(p, "Other strategies", 1)
    fields(other, "otherChecks", route)
    choices(p, other, "disenchantKnown")

    local reset = block(p, "Market reset checks", 2, place("Deals", 3, "Market reset"))
    fields(reset, "resetChecks", route)
    choices(p, reset, "resetNeedsGain")
    choices(p, block(p, "Highest price", 2), "capUsual", "capPaid", "capGap", "capSources")
    local bids = block(p, "Bid checks", 2, place("Deals", 4, "Bids"))
    local name, about, body = unpack(Form.BID_TIME)
    local time = choiceRow(bids, name, about, Form.BID_TIMES, "bidTime", Form.setBidTime)
    time.row.found.body = body
    UI.hoverOnly(time.row.note)
    hint(time.row.note, name, body)
    UI.bidTimeChoice = time
    fields(bids, "bidChecks", route)
end

function UI.refreshStrategySwitches()
    for key, b in pairs(UI.strategySwitches) do
        b:SetChecked(F.db.settings[key] ~= false)
    end
    UI.strategyCount:SetText(Form.strategyCount() .. " • " .. place("Deals", 1, "All"))
end

-- Selling -----------------------------------------------------------------------------------
function UI.createSellingSettings(p)
    local route = "settings:safety"
    local price = block(p, "Price protection", 1, place(1, "For sale"))
    fields(price, "price", route)
    choices(p, price, "belowMin")
    local reserve = block(p, "Inventory reserve", 2, place(1, "For sale"))
    fields(reserve, "reserve", route)
    level(p)
    local listings = block(p, "My auctions", 1, place(2, "My auctions"))
    fields(listings, "listings", route)
    choices(p, listings, "flagStale")
    local undercuts = block(p, "Undercuts", 2, place(3, "Undercuts"))
    fields(undercuts, "undercuts", route)
    choices(p, undercuts, "matchPrice", "matchLowest", "skipOwn")
    level(p)
    local market = block(p, "Market limits", 1, place(3, "Undercuts"))
    fields(market, "market", route)
    choices(p, market, "adaptivePrice")
    choices(p, block(p, "Visibility", 2, place(4, "Hidden")), "sellHideNoHistory", "sellHideBelowFloor")
end

-- Alerts: Forever Flip's chat tab (Log.lua), which categories also go to the general chat, the deal
-- notice and the sounds.
function UI.createMessageSettings(p)
    local route = "settings:messages"
    local tab = block(p, "Chat tab", 1)
    local shown = tab.row("Forever Flip tab", "")
    UI.logTabButton = shown.put(rowButton(tab, "Show tab", function()
        F.Log.show()
        UI.refreshMessages()
    end))
    hint(
        UI.logTabButton,
        "Chat tab",
        "Errors, deals, sales and scan notes go to the Forever Flip tab of your chat. It is made once; if you close it, make it again here or with /ff log."
    )
    UI.logTabState = shown.note
    choice(p, tab, "tellAuctions", "Chat lines about my auctions", "Sales, undercuts and returned auctions")

    local notices = block(p, "Auction notices", 1)
    choice(
        p,
        notices,
        "alerts",
        "Deal notifications",
        "Banner, sound and chat entry",
        "Off: no banner and no sound. The deal still has its line in the Forever Flip chat tab."
    )
    UI.noticeSound = choice(p, notices, "alertSound", "Deal sound", "When a deal appears")
    UI.noticeFlash = choice(p, notices, "alertFlash", "Flash the taskbar", "When a deal appears")
    -- "Left" is already the word for what is left of something in the translations.
    local english = F.Locale.current ~= "uk"
    UI.noticePosition = choiceRow(
        notices,
        "Position",
        false,
        {
            { english and "Left" or L("Left side"), "LEFT", plain = true },
            { "Top", "TOP" },
            { "Bottom", "BOTTOM" },
            { "Right", "RIGHT" },
            {
                "Manual",
                "MANUAL",
                tip = "Drag the notice to any place on the screen, then press Done. Press Manual again to move it.",
            },
        },
        "alertPosition",
        function(value)
            UI.refreshMessages()
            if value == "MANUAL" then
                UI.common.placeDealNotice()
            else
                UI.showDealNotice(L("New deal"), 10525)
            end
        end
    )
    function UI.noticePosition.again(value)
        if value == "MANUAL" then
            UI.common.placeDealNotice()
        end
    end
    UI.noticeTime = field(notices, "alertDuration", route)
    UI.noticeRepeat = field(notices, "alertRepeatMinutes", route)
    local threshold = notices.row("Profit threshold", "Shared with your profile")
    UI.alertPresets = threshold.put(rowButton(notices, "Open Profile", function()
        UI.show("settings:presets")
    end))

    local echo = block(p, "Chat channels", 2)
    UI.logEchoBoxes = {}
    for _, category in ipairs(F.Log.ECHOED) do
        UI.logEchoBoxes[category] = cardCheck(
            echo,
            F.Log.LABELS[category],
            "Also prints these lines in the general chat.",
            F.Log.echoes(category),
            function(self)
                F.Log.setEcho(category, self:GetChecked())
            end
        )
    end
    local sound = block(p, "Sound", 2)
    choice(p, sound, "soundSold", "Sound for a sale", false, "A coin sound when the game says an auction sold")
    choice(p, sound, "soundOutbid", "Sound when outbid", false, "Review the auction in My bids.")
    choice(
        p,
        sound,
        "soundUndercut",
        "Sound for an undercut",
        false,
        "When a check or a scan finds another seller below you"
    )
    choice(
        p,
        sound,
        "soundExpired",
        "Sound for an unsold auction",
        false,
        "When the game says your auction ended without a buyer"
    )
    UI.logSoundBox = cardCheck(sound, "Sound for errors", nil, F.Log.soundOn(), function(self)
        F.db.settings.logSound = self:GetChecked() and true or false
    end)
    p:SetScript("OnShow", UI.refreshMessages)
end

function UI.refreshMessages()
    if not UI.logEchoBoxes then
        return
    end
    for category, box in pairs(UI.logEchoBoxes) do
        box:SetChecked(F.Log.echoes(category))
    end
    syncChecks(UI.settingFrames.messages)
    local off = not F.db.settings.alerts
    for _, box in ipairs({ UI.noticeSound, UI.noticeFlash }) do
        box:SetEnabled(not off)
        box.row.pause(off)
    end
    UI.noticePosition.sync(off)
    UI.noticeTime.pause(off)
    UI.noticeRepeat.pause(off)
    if UI.dealNotice and off then
        UI.dealNotice:Hide()
    end
    UI.logSoundBox:SetChecked(F.Log.soundOn())
    UI.traceBox:SetChecked(F.Log.tracing())
    UI.devBox:SetChecked(F.Log.dev())
    UI.logTabState:SetText(
        L(F.Log.chatFrame() and "Deals, sales, errors and scan notes" or "There is no Forever Flip tab now.")
    )
end

-- Diagnostics (Data, Open diagnostics) ----------------------------------------------------------
function UI.createDeveloperSettings(p)
    local dev = block(p, "Diagnostics", 1)
    UI.traceBox = cardCheck(
        dev,
        "Trace searches, checks and slow moments",
        "Saves what each search and Check all waited for and every moment the game waited for Forever Flip. /ff trace shows it; the whole trace is in the saved file.",
        F.Log.tracing(),
        function(self)
            F.Log.setTracing(self:GetChecked())
            UI.refreshMessages()
        end
    )
    UI.devBox = cardCheck(
        dev,
        "DEV mode",
        "Also saves every game event, click, opened page and the time of each part of a frame. For finding a freeze; the trace keeps the last 5000 lines.",
        F.Log.dev(),
        function(self)
            F.Log.setDev(self:GetChecked())
            UI.refreshMessages()
        end,
        "Include clicks, events and frame timings"
    )
    local function report(title, command)
        return function()
            UI.showText(L(title), table.concat(F.Log.traceCommand(command), "\n"))
        end
    end
    -- What the addon costs the game (memory, time per frame, each process) and how long each of the
    -- player's clicks took until the window answered; the processes are measured in DEV mode.
    local reports = {
        { "Show trace", report("Trace", "100"), "traceShowButton" },
        {
            "Clear trace",
            function()
                F.Log.clearTrace()
            end,
            "traceClearButton",
        },
        { "Timings", report("Timings", "stats"), "timingButton" },
        { "Slow searches", report("Slow searches", "slow"), "slowButton" },
        { "Bug report…", UI.showReport, "reportButton" },
        { "Addon load", report("Addon load", "load"), "loadButton" },
        { "Player actions", report("Player actions", "actions"), "actionsButton" },
        {
            "Back to Data",
            function()
                UI.show("settings:data")
            end,
            "backToData",
        },
    }
    dev.rule(dev.contentHeight - EDGE)
    local top = dev.space(133.5)
    for i, spec in ipairs(reports) do
        local b = rowButton(dev, spec[1], spec[2], 219.7)
        b:SetPoint(
            "TOPLEFT",
            dev,
            "TOPLEFT",
            INSET + (i - 1) % 2 * 225.9,
            -(top + 3.5 + math.floor((i - 1) / 2) * 33.36)
        )
        UI[spec[3]] = b
    end

    UI.scanMetrics = {}
    local function facts(c, list)
        for _, fact in ipairs(list) do
            UI.scanMetrics[fact[2]] = metric(c, fact[1])
        end
    end
    facts(block(p, "Full scan timing", 1), {
        { "Queued before sending", "queue" },
        { "Waiting for the complete list", "answer" },
        { "Reading item data", "read" },
        { "Evaluating deals", "evaluate" },
        { "Unread auctions", "skipped" },
    })
    facts(block(p, "Your last scan", 2), {
        { "Items with sales data", "salesReady" },
        { "Items below vendor price", "belowVendor" },
        { "Vendor deals", "vendorDeals" },
        { "Resale", "resaleDeals" },
        { "Market reset", "resetDeals" },
        { "Resets with zero or unknown sales", "resetNoSales" },
    })
    facts(block(p, "Rejected offers", 2), {
        { "Vendor • profit per unit too low", "unit" },
        { "Vendor • units left for others", "leave" },
        { "Vendor • total profit too low", "total" },
        { "Vendor • return too low", "roi" },
        { "Resale • no price gap", "no_gap" },
        { "Resale • insufficient sales", "sales" },
        { "Resale and reset • deposit increased", "depositDrops" },
    })
    p:SetScript("OnShow", function()
        UI.refreshMessages()
        UI.refreshDeveloper()
    end)
end

function UI.refreshDeveloper()
    local last = F.Scan.last
    local stats = last and last.stats or {}
    local reasons = stats.resaleReasons
    local vendor = stats.vendorReasons
    local timing = stats.timing
    for key, label in pairs(UI.scanMetrics) do
        local value = stats[key]
        if timing and timing[key] then
            value = string.format(L("%d s"), timing[key])
        elseif key == "skipped" then
            value = last and last.skipped
        elseif key == "sales" and reasons then
            value = (reasons.collecting or 0) + (reasons.not_selling or 0) + (reasons.thin or 0)
        elseif key == "no_gap" and reasons then
            value = reasons.no_gap or 0
        elseif vendor and (key == "unit" or key == "leave" or key == "total" or key == "roi") then
            value = vendor[key] or 0
        end
        label:SetText(value and (type(value) == "number" and UI.common.grouped(value) or tostring(value)) or "—")
    end
end

-- The clean start (Settings > Data, /ff reset): asked first, then everything but the settings
-- is left out of the file at the reload (Core, PLAYER_LOGOUT).
function UI.confirmReset()
    UI.common.ask("FOREVERFLIP_RESET", {
        title = L("Reset all Forever Flip data?"),
        item = {
            glyph = "database",
            name = L("Every character"),
            detail = L("Prices, sales history, journals, positions and the shopping list"),
        },
        note = L("This data is forgotten for good. Settings stay. The interface reloads now."),
        accept = "Reset",
        danger = true,
        onAccept = function()
            F.resetPending = true
            UI.common.reload()
        end,
    })
end

-- The foot -----------------------------------------------------------------------------------
-- One Save for the numbers of every page. A page with numbers always shows it; another page shows
-- it while something typed elsewhere waits.
local EDIT_PAGES = {
    presets = true,
    general = true,
    checks = true,
    safety = true,
    scan = true,
    messages = true,
    display = true,
}

function UI.createSettingsBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    UI.settingsBar = bar
    bar:SetHeight(UI.PAGE_FOOT)
    bar:SetPoint("BOTTOMLEFT")
    bar:SetPoint("BOTTOMRIGHT")
    bar:SetFrameLevel((parent:GetFrameLevel() or 1) + 20)
    bar:Hide()
    T.panel(bar, C.panel, C.line)
    local function action(caption, width, onClick)
        local b = button(bar, caption, width, onClick)
        b.labelHeight, b.labelPad, b.minWidth = UI.PAGE_ROW, 24.6, width
        b.fitWidth()
        return b
    end
    UI.saveButton = action("Save", 112.4, UI.saveSettings)
    UI.saveButton:SetPoint("RIGHT", bar, "RIGHT", -8.8, 0)
    T.variant(UI.saveButton, "primary", true)
    T.buttonIcon(UI.saveButton, "check")
    -- Off while no box was changed; the hover says why, so it works on the disabled button too.
    UI.saveButton:SetMotionScriptsWhileDisabled(true)
    UI.saveButton:SetScript("OnEnter", function(self)
        if GameTooltip then
            local changed = self:IsEnabled()
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L(changed and "Save" or "Nothing to save"), 1, 0.82, 0, 1, true)
            GameTooltip:AddLine(
                L(
                    changed and "Saves the numbers you changed on every page, with their units."
                        or "No number was changed. Switches and profiles are saved at once."
                ),
                1,
                1,
                1,
                true
            )
            UI.tipShow(GameTooltip)
        end
    end)
    UI.saveButton:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    UI.discardButton = action("Discard", 92.2, UI.discardChanges)
    UI.discardButton:SetPoint("RIGHT", UI.saveButton, "LEFT", -7.9, 0)
    hint(UI.discardButton, "Discard", "Discard unsaved numbers on all Settings pages.")
    UI.draftLabel = words(bar, T.text("ForeverFlipSettingDraft", 11.4, C.muted))
    UI.draftLabel:SetPoint("LEFT", bar, "LEFT", 14.1, T.TEXT_LIFT)
    UI.draftLabel:SetPoint("RIGHT", UI.discardButton, "LEFT", -14, T.TEXT_LIFT)
end

function UI.updateSave()
    local bar = UI.settingsBar
    if not bar then
        return
    end
    local status, count = Form.status()
    UI.saveButton:SetEnabled(count > 0)
    UI.discardButton:SetEnabled(count > 0)
    if UI.rememberButton then
        UI.rememberButton:SetEnabled(count == 0)
        UI.useMineButton:SetEnabled(UI.personalProfile() ~= nil)
    end
    UI.draftLabel:SetText(status)
    if UI.settingsTab then
        bar:SetShown(EDIT_PAGES[UI.settingsTab] or count > 0)
    end
end

-- The client did not hand over any saved data. On a first install that is normal; otherwise the
-- file was not read, and playing on would overwrite it at logout. The player decides.
function UI.noSavedData()
    UI.common.ask("FOREVERFLIP_NO_DATA", {
        title = L("Forever Flip found no saved data."),
        note = L(
            "First time? Press Continue.\n\nUsed it before? The game did not read the file: press Reload. Playing on would replace your history at logout."
        ),
        accept = "Reload",
        cancel = "Continue",
        glyph = "info",
        keep = true,
        onAccept = UI.common.reload,
    })
end

-- Some pages are drawn when they are first asked for.
function UI.common.buildSettings(page)
    local build = rawget(page, "build")
    if build then
        build(page)
        page.build = nil
    end
end

-- Which Settings page shows (UI.SETTING_PAGES); UI.show calls it for settings:<page>.
function UI.setSettingsFrame(id)
    local frames = UI.settingFrames
    if not frames[id] then
        id = "general"
    end
    local active = frames[id]
    UI.common.buildSettings(active)
    UI.settingsTab = id
    for name, frame in pairs(frames) do
        if name ~= id then
            frame:Hide()
        end
    end
    active:Show()
    UI.pages.settings.ffFilterList = active
    UI.refreshGeneralSettings()
    for _, c in ipairs(rawget(active, "settingsCards") or {}) do
        c.drawRules()
    end
end

-- Key bindings: click a button, press the key. Right-click clears; Escape cancels.
UI.common.KEEP_TIP =
    "Works on an item in your bags and in Forever Flip's lists. It takes a key, or a left or right click with Alt held. It starts as Alt + Left-click."
UI.common.KEY_HELP =
    "Click a shortcut, then press a key, a mouse button or turn the wheel. You can hold Shift, Ctrl or Alt. Right-click to clear it or press Escape to cancel. The game's Key Bindings window has them too."
UI.BINDINGS = {
    { "FOREVERFLIP_BUY", "Buy or confirm the selected deal" },
    { "FOREVERFLIP_BUY_NEXT", "Buy the next best deal" },
    { "FOREVERFLIP_POST", "Post next bought" },
    { "FOREVERFLIP_CANCEL", "Cancel the next undercut auction" },
    { "FOREVERFLIP_SCAN", "Full scan" },
    { "FOREVERFLIP_KEEP", "Allow or forbid selling and posting", UI.common.KEEP_TIP },
    { "FOREVERFLIP_FARM_SKIP", "Farm run: skip the stop" },
    { "FOREVERFLIP_FARM_CARD", "Farm run: show or hide its card" },
}
local MODIFIER_KEYS = {
    LSHIFT = true,
    RSHIFT = true,
    LCTRL = true,
    RCTRL = true,
    LALT = true,
    RALT = true,
    UNKNOWN = true,
}

function UI.bindingKey(command)
    return GetBindingKey and GetBindingKey(command) or nil
end

-- The game takes no binding on the left and right mouse buttons, so a click that keeps an item is a
-- setting of ours beside the game's key (Engine.keepClick). The last one set is the one that works.
local KEEP = "FOREVERFLIP_KEEP"
local CLICK_WORDS = { ALT = "Alt", CTRL = "Ctrl", SHIFT = "Shift", BUTTON1 = "Left-click", BUTTON2 = "Right-click" }
-- "ALT-BUTTON1" as "Alt + Left-click".
function UI.common.clickText(click)
    local out = {}
    for part in tostring(click):gmatch("[^%-]+") do
        out[#out + 1] = L(CLICK_WORDS[part] or part)
    end
    return table.concat(out, " + ")
end

-- What a shortcut's button says: the key, the click, or both for a key set before clicks could be.
local function shortcutText(command)
    local key, click = UI.bindingKey(command), command == KEEP and F.db.settings.keepClick
    click = click and UI.common.clickText(click)
    return click and key and click .. ", " .. key or click or key or L("Not bound")
end

-- Binds `key` to `command` in the character's (or account's) binding set; nil key clears it.
function UI.setBinding(command, key)
    if InCombatLockdown and InCombatLockdown() then
        F.Engine.notify("combat")
        return false
    end
    local old = UI.bindingKey(command)
    while old do
        SetBinding(old)
        local again = UI.bindingKey(command)
        if again == old then
            break
        end
        old = again
    end
    local click = command == KEEP and key and key:find("BUTTON[12]$") and key or false
    if command == KEEP then
        F.db.settings.keepClick = click
    end
    if key and not click then
        SetBinding(key, command)
        if not UI.bindingKey(command) then
            F.Engine.notify("key_refused")
        end
    end
    if SaveBindings and GetCurrentBindingSet then
        SaveBindings(GetCurrentBindingSet())
    end
    F.Engine.changed()
    return true
end

-- The capture ends without a key: the key page was left, or the auction house closed with it.
function UI.cancelCapture()
    UI.capturing = nil
    if UI.keyCatcher then
        UI.keyCatcher:Hide()
    end
end

-- A mouse button while a shortcut waits. The left and right ones belong to the game: without Alt they
-- press the shortcut under the pointer, or end the wait.
local function capturedMouse(mouse)
    local command, click = UI.capturing, F.Compat.clickName(mouse)
    if not command then
        return
    elseif click then
        if command == KEEP and click:find("^ALT") then
            UI.onCapturedKey(click, true)
        else
            F.Engine.notify(command == KEEP and "click_needs_alt" or "click_is_the_games")
        end
    elseif mouse == "LeftButton" or mouse == "RightButton" then
        UI.cancelCapture()
        for _, b in ipairs(UI.keyButtons) do
            if b:IsMouseOver() and (mouse == "RightButton" or b.command ~= command) then
                b:GetScript("OnClick")(b, mouse)
                break
            end
        end
        UI.refresh()
    elseif command == KEEP then
        F.Engine.notify("click_needs_alt") -- the bags hear only the left and the right button
    else
        UI.onCapturedKey("BUTTON" .. (mouse:match("%d+") or 3))
    end
end

function UI.captureKey(command)
    if InCombatLockdown and InCombatLockdown() then
        F.Engine.notify("combat")
        return
    end
    -- A text box with the cursor in it takes every key before the catcher does.
    local typing = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if typing and typing.ClearFocus then
        typing:ClearFocus()
    end
    UI.capturing = command
    local c = UI.keyCatcher
    if not c then
        -- A child of the key page that still covers the whole screen: when the page goes (another
        -- page, the game's own tab, the auction house closed) the catcher goes with it, and the next
        -- key the player presses walks or casts again instead of being bound and saved.
        c = CreateFrame("Frame", nil, UI.settingFrames.keys)
        c:SetAllPoints(UIParent)
        c:SetFrameStrata("TOOLTIP")
        if c.EnableKeyboard then
            c:EnableKeyboard(true)
        end
        if c.SetPropagateKeyboardInput then
            c:SetPropagateKeyboardInput(false)
        end
        c:SetScript("OnKeyDown", function(_, key)
            UI.onCapturedKey(key)
        end)
        c:SetScript("OnKeyUp", UI.refreshKeys) -- a modifier let go
        c:EnableMouse(true)
        c:SetScript("OnMouseDown", function(_, mouse)
            capturedMouse(mouse)
        end)
        c:EnableMouseWheel(true)
        c:SetScript("OnMouseWheel", function(_, delta)
            if UI.capturing == KEEP then
                F.Engine.notify("click_needs_alt")
            else
                UI.onCapturedKey(delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN")
            end
        end)
        if c.EnableGamePadButton then
            c:EnableGamePadButton(true)
            c:SetScript("OnGamePadButtonDown", function(_, key)
                UI.onCapturedKey(key)
            end)
        end
        -- The game runs OnHide when a parent hides too. The catcher then hides by its own flag as
        -- well, or it would come back with the page and swallow a key with nothing waiting for it.
        c:SetScript("OnHide", UI.cancelCapture)
        UI.keyCatcher = c
    end
    c:Show()
    UI.refresh()
end

-- `named`: the key already has its modifiers in its name.
function UI.onCapturedKey(key, named)
    local command = UI.capturing
    if not command or MODIFIER_KEYS[key] then
        UI.refreshKeys() -- the button shows the modifiers held
        return
    end
    UI.capturing = nil
    if UI.keyCatcher then
        UI.keyCatcher:Hide()
    end
    if key ~= "ESCAPE" then
        UI.setBinding(command, named and key or F.Compat.withModifiers(key))
    end
    UI.refresh()
end

function UI.common.bindKeyButton(key, command, index)
    if key.RegisterForClicks then
        key:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    key:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            UI.setBinding(command, nil)
        else
            UI.captureKey(command)
        end
    end)
    key.command = command
    UI.keyButtons[index] = key
end

function UI.createKeySettings(p)
    -- These are the shortcuts handled by UI.dealKey while Deals has keyboard focus. The game's own
    -- bindings beside them are edited on their own.
    local shortcuts = block(p, "Key bindings", 1, L("On the Deals page"))
    for _, spec in ipairs({
        { "Buy / Confirm", "Enter" },
        { "Next deal", "Down" },
        { "Previous deal", "Up" },
        { "Ignore item", "Delete" },
        { "Cancel", "Escape" },
    }) do
        local r = shortcuts.row(spec[1])
        local key = CreateFrame("Frame", nil, shortcuts)
        key:SetSize(74.6, 25.4)
        T.box(key, "BACKGROUND", 0, "keycap")
        local label = words(key, T.mono("ForeverFlipLocalKey", 11.4, C.white), spec[2])
        label:SetPoint("CENTER", 0, T.TEXT_LIFT)
        r.put(key)
    end
    local keys = block(p, "Game shortcuts", 2)
    UI.keyButtons = {}
    for i, b in ipairs(UI.BINDINGS) do
        local r = keys.row(b[2])
        local key = rowButton(keys, "Not bound", function()
            UI.captureKey(b[1])
        end, 140)
        T.variant(key, "key", true)
        UI.common.bindKeyButton(key, b[1], i)
        r.put(key)
        UI.hoverOnly(r.name)
        UI.tip(r.name, nil, b[3] or b[2], "ANCHOR_TOP")
    end
    local how = block(p, "How to set a key", 0)
    how.rule(how.contentHeight - EDGE)
    local at = how.space(41.6)
    UI.keyText = words(how, T.text("ForeverFlipKeyHint", 12.3, C.soft), L(UI.common.KEY_HELP))
    UI.keyText:SetWordWrap(true)
    UI.keyText:SetSpacing(4)
    UI.keyText:SetPoint("TOPLEFT", how, "TOPLEFT", INSET, -at - 13)
    UI.keyText:SetPoint("TOPRIGHT", how, "TOPRIGHT", -INSET, -at - 13)
    -- The words take a second line at a larger text size or in a longer translation.
    local function fitHint()
        local h = tonumber((UI.keyText:GetStringHeight())) or 0
        how.contentHeight = at + math.max(41.6, h + 26) + EDGE
        how:SetHeight(how.contentHeight)
    end
    p:SetScript("OnShow", function()
        fitHint()
        UI.refreshKeys()
    end)
    fitHint()
end

function UI.refreshKeys()
    for _, b in ipairs(UI.keyButtons or {}) do
        if UI.capturing == b.command then
            local held = F.Compat.withModifiers("")
            b:SetText(
                UI.C.gold .. (held ~= "" and UI.common.clickText(held) .. " + …" or L("Press a key…")) .. "|r"
            )
        else
            b:SetText(shortcutText(b.command))
        end
    end
end

-- Scanning ----------------------------------------------------------------------------------
-- Scans, what runs between them, and sharing their history with other players.
function UI.createScanSettings(p)
    -- Three blocks on the right and Sync status under them end above the Save bar only with lower rows.
    p.dense, p.rowHeight = true, 40 * K
    local scanning = block(p, "Scanning", 1)
    choices(p, scanning, "sniper", "learnBrowsing", "readOtherScans")
    fields(scanning, "scan", "settings:scan")
    choice(p, scanning, "backgroundSearch")
    local expiry = block(p, "Saved deals", 1)
    choice(p, expiry, "clearDeals")
    local minutes = editbox(expiry, 78)
    minutes:SetSize(78, 25.5)
    minutes:SetTextInsets(6, 7, 0, 0)
    minutes:SetFontObject(T.mono("ForeverFlipSettingValue", 11.4, C.word))
    expiry.row("Keep for (minutes)").put(minutes)
    Form.dealMinutes(minutes)
    choices(p, expiry, "clearDealsOnQuit", "clearDealsOnSwitch")
    fields(block(p, "Sniper and quick scan", 2), "sniper", "settings:scan")
    local sharing = block(p, "Scan sharing", 2)
    UI.shareCommunityRow = sharing.row("Send my scan to the community", "")
    UI.shareCommunity = UI.shareCommunityRow.put(rowButton(sharing, "Send", UI.common.sendScan))
    UI.shareCommunity:SetMotionScriptsWhileDisabled(true)
    UI.tip(UI.shareCommunity, "Send my scan to the community", Form.communityHint, "ANCHOR_TOP")
    choices(p, sharing, "shareReceive", "shareChannel")

    local send = block(p, "Send my price history", 2)
    local sendTo = Form.sendScan
    local to = send.row("Send to", "Last seven days and the latest scan")
    UI.shareGroup = to.put(rowButton(send, "Group", function()
        sendTo((IsInRaid and IsInRaid()) and "RAID" or "PARTY")
    end))
    UI.shareGuild = to.put(rowButton(send, "Guild", function()
        sendTo("GUILD")
    end))
    UI.shareServer = to.put(rowButton(send, "Server", function()
        sendTo("CHANNEL")
    end))
    -- What is sent, in the row's tooltip instead of a paragraph on the page.
    UI.hoverOnly(to.note)
    hint(
        to.note,
        "Send my price history",
        "What is shared is your price history of the last 7 days (every full scan of those days, by day: cheapest and usual price, units listed and seen sold) and the prices of your last scan. Received history fills the other player's days and sales data and gives a fresh usual price when theirs is older. It never creates deals by itself, and the other player needs Forever Flip too."
    )
    local player = send.row("Player")
    UI.shareWhisper = player.put(rowButton(send, "Send", function()
        sendTo("WHISPER", UI.shareName:GetText())
    end))
    local name = editbox(send, 170)
    name:SetSize(170, 25.5)
    local surface = rawget(name, "ffField")
    if surface then
        surface.m:ClearAllPoints()
        surface.m:SetAllPoints(name)
    end
    name:SetTextInsets(6, 7, 0, 0)
    name:SetJustifyH("RIGHT")
    name:SetFontObject(T.mono("ForeverFlipSettingPlayer", 11.4, C.word))
    local ghost = words(name, T.mono("ForeverFlipSettingPlayerGhost", 11.4, C.muted), L("Player name"))
    ghost:SetPoint("RIGHT", -7, T.TEXT_LIFT)
    name:SetScript("OnTextChanged", function(self)
        ghost:SetShown((self:GetText() or "") == "")
    end)
    UI.shareName = player.put(name)
    UI.shareExport = send.row("Export as text").put(rowButton(send, "Export", function()
        UI.exportScan()
    end))
    UI.shareImport = send.row("Import text").put(rowButton(send, "Import", function()
        UI.importScan()
    end))

    level(p)
    local status = block(p, "Sync status", 0)
    status.rule(status.contentHeight - EDGE)
    local at = status.space(49.8)
    UI.shareStatusPage, UI.shareLines = status, {}
    for i = 1, 4 do
        local cell = CreateFrame("Frame", nil, status)
        cell:SetSize(223.2, 40)
        cell:SetPoint("TOPLEFT", status, "TOPLEFT", INSET + (i - 1) * 232, -at - 5)
        cell.label = words(cell, cardNoteFont())
        cell.label:SetPoint("LEFT", cell, "TOPLEFT", 0, -11.8 + T.TEXT_LIFT)
        cell.value = words(cell, T.figure("ForeverFlipSettingShare", 11.4, C.word))
        cell.value:SetPoint("LEFT", cell, "TOPLEFT", 0, -27.5 + T.TEXT_LIFT)
        cell.value:SetPoint("RIGHT", cell, "TOPRIGHT", 0, -27.5 + T.TEXT_LIFT)
        UI.hoverOnly(cell)
        UI.shareLines[i] = cell
    end
    p:SetScript("OnShow", UI.refreshShare)
end

-- groups: { { label, { value, ... } }, ... } of Form.shareGroups. Four cells show the short of it, each
-- with its whole facts in the tooltip; an update or a send in progress stands in the heading.
-- UI.shareStatus keeps everything as plain text.
local function showShare(list)
    local plain, facts = {}, {}
    for n, group in ipairs(list) do
        plain[n] = L(group[1]) .. "  " .. table.concat(group[2], "\n  ")
        facts[group[1]] = table.concat(group[2], "\n")
    end
    UI.shareStatus = table.concat(plain, "\n")
    for i, cell in ipairs(Form.shareCells()) do
        local shown = UI.shareLines[i]
        shown.label:SetText(L(cell[1]))
        shown.value:SetText(cell[2])
        shown:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(L(cell[1]), 1, 0.82, 0, 1, true)
                GameTooltip:AddLine(facts[cell[1]] or cell[2], 1, 1, 1, true)
                UI.tipShow(GameTooltip)
            end
        end)
        shown:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end
    local busy = facts.Update or facts.Sending and L("Sending") .. " • " .. facts.Sending
    UI.shareStatusPage.subtitle:SetText(busy or "")
end

function UI.refreshShare()
    showShare(Form.shareGroups())
    Form.refreshSend()
end

-- A settings page shown again, or the settings changed as a whole: every switch and every box
-- nobody has typed in shows the saved value.
function UI.refreshGeneralSettings()
    if not UI.settingFrames then
        return -- changed from another page before Settings was opened
    end
    for _, frame in pairs(UI.settingFrames) do
        syncChecks(frame)
    end
    UI.refreshStrategySwitches()
    UI.bidTimeChoice.sync()
    UI.refreshMessages()
    if UI.refreshTooltipSettings then
        UI.refreshTooltipSettings()
    end
    Form.refresh()
end

-- Interface ---------------------------------------------------------------------------------
local function accentRow(c)
    local r = c.row("Accent colour", "The colour of links, choices and charts")
    local swatches, last = {}, nil
    local side, gap = 23 * K, 7 * K
    local names = { "violet", "emerald", "amber", "cyan", "rose" }
    local labels = { "Violet", "Emerald", "Amber", "Cyan", "Rose" }
    for i = #names, 1, -1 do
        local name = names[i]
        local b = CreateFrame("Button", nil, c)
        b:SetSize(side, side)
        T.rect(b, "BACKGROUND", 0, T.swatch(name)):SetAllPoints(b)
        local glow = T.rect(b, "HIGHLIGHT", 0, C.white, 0.15)
        glow:SetAllPoints(b)
        -- The chosen one stands in a white frame two pixels off its edge.
        local ring = CreateFrame("Frame", nil, b)
        ring:SetPoint("TOPLEFT", -2.6, 2.6)
        ring:SetPoint("BOTTOMRIGHT", 2.6, -2.6)
        T.border(ring, C.white)
        b.ring = ring
        UI.tip(b, nil, labels[i])
        b:SetScript("OnClick", function()
            F.Engine.input()
            if F.db.settings.accent == name then
                return
            end
            F.db.settings.accent = name
            T.applyPreferences()
            UI.refreshSettingPixels()
            UI.loadSettings({})
            UI.syncAppearance()
            UI.refresh()
        end)
        if last then
            b:SetPoint("RIGHT", last, "LEFT", -gap, 0)
        else
            b:SetPoint("RIGHT", c, "TOPRIGHT", -INSET, r.mid)
        end
        last, swatches[name] = b, b
    end
    UI.accentSwatches = swatches
    return function()
        for name, b in pairs(swatches) do
            b.ring:SetShown((F.db.settings.accent or "violet") == name)
        end
    end
end

function UI.createDisplaySettings(p)
    local syncs = {}
    local function sync()
        for _, fn in ipairs(syncs) do
            fn()
        end
        syncChecks(p)
    end
    local function changed()
        F.Engine.emit("inventoryChanged")
        sync()
        UI.refresh()
    end

    local appearance = block(p, "Appearance", 1)
    UI.moneyChoice = choiceRow(
        appearance,
        "Money",
        false,
        { { "Coins", "coins" }, { "Letters", "letters" }, { "Short", "short" } },
        nil,
        function(style)
            F.db.settings.moneyStyle = style
            UI.tipCache = nil
            T.refreshUnits()
            changed()
        end,
        function()
            return F.db.settings.moneyStyle or "coins"
        end
    )
    choice(
        p,
        appearance,
        "compactRows",
        "Compact rows",
        "Smaller icons and less space between items",
        "Reduces the height of standard table rows by 5 and shrinks their item icons. More items fit when space allows. Text size and window scale stay the same."
    )
    if F.Season.on() then
        choice(p, appearance, "winterLook", "Winter look", "Until 4 January", UI.common.WINTER_TIP)
    end
    UI.languageChoice = choiceRow(
        appearance,
        "Language",
        "Applies after /reload",
        UI.common.languages(),
        nil,
        function(language)
            UI.common.setLanguage(language)
            sync()
        end,
        function()
            return (F.db.settings.language or F.Locale.current) == "uk" and "uk" or "en"
        end
    )
    -- After Later, a click on the chosen one offers the reload again.
    UI.languageChoice.again = UI.common.setLanguage

    local scale = block(p, "UI scale", 1)
    UI.scaleMode = choiceRow(
        scale,
        "Scale mode",
        false,
        {
            { "Manual", false, tip = "Use the last manual scale for all Forever Flip windows." },
            {
                "Pixel Perfect",
                true,
                tip = "Match each interface pixel to a physical pixel. The window shrinks only when it cannot fit on screen.",
            },
        },
        nil,
        function(exact)
            UI.setPixelPerfect(exact)
        end,
        function()
            return F.db.settings.pixelPerfect == true
        end
    )
    UI.scaleManual, UI.scaleAuto = UI.scaleMode.buttons[1], UI.scaleMode.buttons[2]
    UI.scaleBox = field(scale, "uiScalePercent", "settings:display")
    UI.textSize = choiceRow(
        scale,
        "Text size",
        false,
        { { "Small", "small" }, { "Normal", "normal" }, { "Large", "large" } },
        nil,
        function(size)
            F.db.settings.textSize = size
            T.applyPreferences()
            UI.refreshSettingPixels()
            changed()
        end,
        function()
            return F.db.settings.textSize or "normal"
        end
    )
    UI.reduceMotionBox = cardCheck(
        scale,
        "Reduce motion",
        "Open the auction house and switch pages without animation.",
        F.db.settings.reduceMotion,
        function(box)
            F.db.settings.reduceMotion = box:GetChecked() == true
            if F.db.settings.reduceMotion and UI.win.stopTransition then
                UI.win.stopTransition()
            end
            UI.refreshStatus()
        end
    )
    UI.safeColorsBox = cardCheck(
        scale,
        "Colour-blind colours",
        "Shows good in blue and bad in orange, because green and red can look the same.",
        F.db.settings.safeColors,
        function(box)
            F.db.settings.safeColors = box:GetChecked() == true
            T.applyPreferences()
            changed()
        end
    )
    choices(p, scale, "windowLock")
    function UI.syncUIScale()
        local percent, mode, ratio = UI.displayScalePercent()
        UI.scaleMode.sync()
        UI.scaleBox.pause(mode ~= nil)
        if Form.read(UI.scaleBox) == "same" and not UI.scaleBox:HasFocus() then
            Form.load(UI.scaleBox)
        end
        -- What the window takes on the screen now, which the typed number does not say.
        local w, h = UI.win.size()
        UI.scaleBox.now = ratio
                and string.format("%d × %d px", math.floor(w * ratio + 0.5), math.floor(h * ratio + 0.5))
            or string.format("%d%%", percent)
        if mode then
            UI.scaleBox.row.say(L(mode) .. " • " .. UI.scaleBox.now)
        elseif UI.uiScaleLimit() < 130 and percent >= UI.uiScaleLimit() then
            UI.scaleBox.row.say(L("Maximum size for this screen") .. " • " .. UI.scaleBox.now)
        end
    end
    syncs[#syncs + 1] = UI.syncUIScale

    local setup = block(p, "Setup", 1)
    local after = setup.row("Show setup after updates", "You can open setup here at any time.")
    UI.setupBox = after.put(switch(setup, not F.db.hideWelcomeAfterUpdate))
    UI.setupBox:SetScript("OnClick", function(self)
        F.Engine.input()
        F.db.hideWelcomeAfterUpdate = not self:GetChecked() or nil
    end)
    hint(UI.setupBox, "Show setup after updates", "After an update the setup window opens once, with what is new.")
    after.put(rowButton(setup, "Open setup", function()
        UI.showWelcome()
    end))
    syncs[#syncs + 1] = function()
        UI.setupBox:SetChecked(not F.db.hideWelcomeAfterUpdate)
    end

    local opening = block(p, "Opening", 2)
    UI.startMode = choiceRow(
        opening,
        "Start in",
        false,
        { { "Expert", false }, { "Simple", true } },
        nil,
        function(simple)
            F.db.settings.openSimple = simple
            changed()
        end,
        function()
            return F.db.settings.openSimple and true or false
        end
    )
    UI.startTabChoice = choiceRow(
        opening,
        "Expert starting tab",
        false,
        { { "Buy", "buy" }, { "Forever Flip", "codex" } },
        nil,
        function(tab)
            F.db.settings.startTab = tab
            changed()
        end,
        function()
            return F.db.settings.startTab or "codex"
        end
    )
    UI.startPage = choiceRow(
        opening,
        "Start page",
        false,
        { { "Last", "last" }, { "Deals", "deals:all" }, { "Shopping list", "shop" }, { "Selling", "sell:sale" } },
        nil,
        function(page)
            F.db.settings.openPage = page ~= "last" and page or nil
            changed()
        end,
        function()
            return F.db.settings.openPage or "last"
        end
    )
    local visit = opening.row("Auction house", "For this visit only")
    local standard = visit.put(rowButton(opening, "Open standard auction", UI.showStandardAuction))
    standard:SetMotionScriptsWhileDisabled(true)
    hint(standard, "Open standard auction", "Use the game's auction window. Select its Forever Flip tab to return.")
    UI.standardAuctionButton = standard
    syncs[#syncs + 1] = function()
        local simple = F.db.settings.openSimple and true or false
        UI.moneyChoice.sync()
        UI.languageChoice.sync()
        UI.textSize.sync()
        UI.startMode.sync()
        UI.startTabChoice.sync(simple)
        UI.startPage.sync(simple or F.db.settings.startTab == "buy")
        UI.reduceMotionBox:SetChecked(F.db.settings.reduceMotion)
        UI.safeColorsBox:SetChecked(F.db.settings.safeColors)
        standard:SetEnabled(UI.canShowStandardAuction())
    end

    local game = block(p, "In the game", 2)
    choice(p, game, "highlight", "Mark deals in the Buy tab", false, "Mark deals in the game's Buy tab")
    choice(p, game, "merchantCompare", "Compare with merchants", false, UI.common.COMPARE_TIP)
    choice(
        p,
        game,
        "merchantWindow",
        "Forever Flip merchant window",
        false,
        "Open merchants on Forever Flip's window. Off: the game's own window, with a Forever Flip button beside it."
    )
    choice(
        p,
        game,
        "mailWindow",
        "Auction mail window",
        false,
        "List your auction letters beside the mailbox. Off: only the Take auction mail button on the mailbox."
    )
    local look = choiceRow(
        game,
        "Interface",
        "Applies after /reload",
        {
            { "Modern", "modern" },
            {
                "Warcraft",
                "warcraft",
                tip = "The Modern window in the stone, bronze and gold of the game's own frames, with the game's fonts",
            },
            { "Classic 3.5", "classic", tip = UI.common.CLASSIC_TIP },
        },
        nil,
        function(style)
            UI.common.setInterface(style)
            sync()
        end,
        UI.common.interfaceStyle
    )
    look.again = UI.common.setInterface
    UI.modernButton, UI.warcraftButton, UI.classicButton = look.buttons[1], look.buttons[2], look.buttons[3]
    syncs[#syncs + 1] = look.sync
    -- The Warcraft look is always the game's gold: the swatches would change nothing there.
    if not T.warcraft then
        syncs[#syncs + 1] = accentRow(game)
    end
    choice(p, game, "minimapButton", "Minimap button", "Show a quick entry point", "Show Forever Flip on the minimap")
    choice(
        p,
        game,
        "windowEdgeDock",
        "Allow edge docking",
        "Not in Classic 3.5",
        "Let the window tuck partly offscreen like TSM. Right-click its header to restore it."
    )
    UI.syncAppearance = sync
    p:SetScript("OnShow", sync)
end

-- Farm --------------------------------------------------------------------------------------
-- The card of a run, the dots on the game's own maps, and what other players are told.
function UI.createFarmSettings(p)
    local dots, world
    local function sync()
        syncChecks(p)
        world.sync()
        dots.sync()
    end
    local run = block(p, "Run card", 1)
    choices(p, run, "farmPanel", "farmSmall", "farmLock", "farmCombat")
    run.row("Position", "Back to the lower right corner").put(rowButton(run, "Reset", UI.common.farmRun.home))
    choices(p, block(p, "While you gather", 1), "farmSkip", "farmCrowded", "farmTip")
    local maps = block(p, "Dots on the game's maps", 2)
    world = choiceRow(
        maps,
        "World map",
        "Dots in the zone",
        UI.common.farmMap.WORLD_CHOICES,
        nil,
        UI.common.farmMap.chooseWorld,
        UI.common.farmMap.worldMode
    )
    dots = choiceRow(
        maps,
        "Minimap",
        "Dots around you",
        UI.common.farmMap.CHOICES,
        nil,
        UI.common.farmMap.choose,
        UI.common.farmMap.mode
    )
    choices(p, maps, "farmCan")
    choices(p, block(p, "Other addons", 2), "farmAddons")
    choices(p, block(p, "Farm sharing", 2), "farmShare")
    UI.syncFarm = sync
    p:SetScript("OnShow", sync)
end

-- Tooltips ----------------------------------------------------------------------------------
function UI.createTooltipSettings(p)
    local switches, card = {}, nil
    local function option(key, caption, about, tip, default)
        switches[key] = cardCheck(card, caption, tip, false, function(box)
            F.db.settings[key] = box:GetChecked() and true or false
            UI.tipCache = nil
            UI.refresh()
        end, about)
        switches[key].defaultValue = default ~= false
    end
    local refreshOptions
    card = block(p, "Item tooltip", 1)
    -- Off, only while Shift is held, or always: the two saved switches this has always been.
    UI.tooltipMode = choiceRow(
        card,
        "Forever Flip lines",
        "Choose when the block appears",
        { { "Off", "off" }, { "Only with Shift", "shift" }, { "Always", "always" } },
        nil,
        function(mode)
            F.db.settings.tooltipPrices = mode ~= "off"
            if mode ~= "off" then
                F.db.settings.tooltipShift = mode == "shift"
            end
            UI.tipCache = nil
            refreshOptions()
            UI.refresh()
        end,
        function()
            local s = F.db.settings
            return s.tooltipPrices == false and "off" or s.tooltipShift and "shift" or "always"
        end
    )
    option(
        "tooltipSelling",
        "Selling",
        "Vendor, lowest, median and sales reach",
        "Vendor, lowest, median and sales reach"
    )
    option("tooltipRecommendation", "Recommendation", false, "Where the item brings the most")
    card = block(p, "Demand", 1)
    option(
        "tooltipDemand",
        "Demand",
        "Sales a day, recent sales and Sale chance",
        "Sales a day, recent sales and Sale chance"
    )
    option("tooltipChart", "Price history line", false, "The usual price of the last days")
    option(
        "tooltipHeading",
        "Faction heading",
        "Show the house or faction line",
        "The auction house the prices are from"
    )
    option(
        "tooltipTimes",
        "Best and worst time",
        "Show time-of-day data when history is strong",
        "Hours the item is cheap and dear"
    )
    option(
        "tooltipReferences",
        "References",
        "Show community, median and trend references",
        "Community price, 14-day median and trend"
    )
    option("tooltipWarnings", "Warnings", "Show market and stock warnings", "Flooded, many sellers, price fell")
    card = block(p, "Your data", 2)
    option("tooltipStock", "Your stock", "What you hold, sold and have on sale", "What you hold, sold and have on sale")
    if not F.AH.isRetail() then
        option(
            "tooltipLevelling",
            "Levelling",
            "Which professions level on the item, and at what skill",
            "Which professions level on the item, and at what skill"
        )
    end
    card.hint("References and warnings appear automatically when the data is strong enough.")
    choices(p, block(p, "Professions", 2), "professionPanel")
    function refreshOptions()
        UI.tooltipMode.sync()
        syncChecks(p)
        local off = F.db.settings.tooltipPrices == false
        for key, box in pairs(switches) do
            local value = F.db.settings[key]
            if value == nil then
                value = box.defaultValue
            end
            box:SetChecked(value)
            -- Nothing of the block shows while it is off.
            box:SetEnabled(not off)
            box.row.pause(off)
        end
    end
    UI.tooltipSwitches, UI.refreshTooltipSettings = switches, refreshOptions
    p:SetScript("OnShow", refreshOptions)
    refreshOptions()
end

-- Data --------------------------------------------------------------------------------------
-- What the saved file holds, what is hidden from the lists, settings as text, and the two clean
-- starts (the settings, or everything else).
function UI.createDataSettings(p)
    local WIDE = 119.4
    local saved = block(p, "Saved data", 1)
    UI.dataValues = {}
    for i = 1, 6 do
        local value, r = metric(saved, "")
        UI.dataValues[i] = { r.name, value }
    end
    UI.safetyText = saved.subtitle
    UI.hoverOnly(UI.safetyText)

    local hidden = block(p, "Hidden from results", 2)
    local function hiddenRow(label, caption, tip, onClick)
        local r = hidden.row(label, "")
        local b = r.put(rowButton(hidden, caption, onClick, WIDE))
        hint(b, label, tip)
        return b, r
    end
    local items, itemRow = hiddenRow("Ignored items", "View items", "Show ignored items", function()
        UI.show("shop:hidden")
    end)
    local sellers, sellerRow = hiddenRow(
        "Ignored sellers",
        "View sellers",
        "The sellers whose auctions are left out of deals on this auction house.",
        function()
            UI.showSellers()
        end
    )
    -- Rows removed from Advisor's tabs by right-click (Advisor.hideRow) come back here.
    local restore, restoreRow = hiddenRow(
        "Advisor suggestions",
        "Bring back",
        "Shows again every row you removed from Advisor by right-click, and counts the stock you removed there or on By item.",
        function()
            F.Advisor.hiddenRows(true)
            F.Engine.notify("saved")
            UI.refresh()
            p:GetScript("OnShow")(p)
        end
    )
    UI.ignoredItems, UI.ignoredSellers = items, sellers
    UI.advisorRestore, UI.advisorRestoreLabel = restore, restoreRow.note
    local tools = block(p, "Diagnostics", 2)
    UI.diagnosticsButton =
        tools.row("Scan report", "Timings and rejected offers").put(rowButton(tools, "Open diagnostics", function()
            UI.show("settings:developer")
        end, WIDE))
    level(p)

    local package = block(p, "Settings package", 1)
    UI.exportSettingsButton = package
        .row("Export settings", "Copy saved values, units and profiles")
        .put(rowButton(package, "Export", UI.exportSettings, WIDE))
    hint(
        UI.exportSettingsButton,
        "Export settings",
        "Opens your settings as text to copy. It has no prices, gold, names or key bindings in it."
    )
    UI.importSettingsButton = package
        .row("Import settings", "Restore a saved package")
        .put(rowButton(package, "Import", UI.importSettings, WIDE))
    hint(
        UI.importSettingsButton,
        "Import settings",
        "Paste a package here. A line with a wrong value stops the import and changes nothing. Language, look and sharing stay as they are."
    )
    local resets = block(p, "Reset", 2)
    local cleared = resets.row("Saved data", "Clear prices, sales and journal entries")
    UI.resetDataButton = cleared.put(rowButton(resets, "Reset all data…", UI.confirmReset, WIDE))
    T.variant(UI.resetDataButton, "alert", true)
    hint(
        UI.resetDataButton,
        "Saved data",
        "Forgets every price, sale, journal and position and starts learning the market anew. Your settings stay. The interface reloads."
    )
    UI.resetSettingsButton = resets
        .row("All settings", "Restore Balanced and clear profile slots")
        .put(rowButton(resets, "Reset settings…", UI.confirmResetSettings, WIDE))
    hint(UI.resetSettingsButton, "All settings", Form.RESET_SETTINGS_TIP)
    level(p)

    local other = block(p, "Advisor and Analytics", 1, L("Set on each page"))
    metric(other, "Advisor", "advisor:plan"):SetText(L("Filters and hidden rows"))
    metric(other, "Analytics", "analytics"):SetText(L("Date range and scope"))
    local community = block(p, "Community", 2)
    local help = community.row("Help", "Read the guide or ask other players")
    UI.discordButton = rowButton(community, "Discord", function()
        UI.common.showLink("discord")
    end)
    T.variant(UI.discordButton, "primary", true)
    T.buttonIcon(UI.discordButton, "sparkles")
    UI.discordButton.labelPad = 45.6
    UI.discordButton.fitWidth()
    help.put(UI.discordButton)
    UI.guideButton = help.put(rowButton(community, "Guide", function()
        UI.showGuide()
    end))
    local sync = community.row("Forever Flip Sync", "Get seven days of prices")
    UI.githubButton = rowButton(community, "GitHub", function()
        UI.common.showLink("github")
    end, WIDE)
    T.buttonIcon(UI.githubButton, "download")
    sync.put(UI.githubButton)
    UI.communityNote = sync.note

    -- The rows stay after a reset, with nothing to open or bring back.
    p:SetScript("OnShow", function()
        local n = #F.Shopping.blockedKeys()
        itemRow.say(n == 1 and L("1 item") or string.format(L("%d items"), n))
        items:SetEnabled(n > 0)
        n = #F.Sellers.names()
        sellerRow.say(n == 1 and L("1 seller") or string.format(L("%d sellers"), n))
        sellers:SetEnabled(n > 0)
        n = F.Advisor.hiddenRows()
        restoreRow.say(n == 0 and L("All visible") or string.format(L("%d hidden"), n))
        restore:SetEnabled(n > 0)
        UI.refreshSafety()
    end)
end

function UI.refreshSafety()
    if not UI.safetyText then
        return
    end
    local rows, notes = Form.dataFacts()
    local empty = true
    for i, row in ipairs(rows) do
        UI.dataValues[i][1]:SetText(L(row[1]))
        UI.dataValues[i][2]:SetText(row[2])
        empty = empty and (row[2] == "0" or row[2] == L("No scans"))
    end
    UI.resetDataButton:SetEnabled(not empty)
    -- The heading says how many notes there are; its tooltip holds them.
    local first = empty and L("Run a full scan to collect prices.")
        or notes[1]
        or L("Sell an item to any merchant once and its real price is used from then on.")
    UI.safetyText:SetText(empty and first or notes[1] and string.format(L("Notes: %d"), #notes) or "")
    UI.tip(UI.safetyText, "Saved data", notes[1] and table.concat(notes, "\n") or first, "ANCHOR_TOP")
end
