-- Forever Flip outside the auction house: the add-on compartment entry and the minimap button with
-- the launcher they open, the page in the game's Options and the bug report window.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local button = S.button

local function label(parent, font, x, y, value)
    local t = parent:CreateFontString(nil, "OVERLAY", font)
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    t:SetPoint("RIGHT", parent, "RIGHT", -x, 0)
    t:SetJustifyH("LEFT")
    t:SetText(value)
    return t
end

function UI.showReport()
    UI.showText("report", F.Report.text())
end

-- The short guide (/ff guide, the Guide button by Discord and GitHub): what the numbers mean, the
-- kinds of deals and the risks before a purchase, in the words of the pages. { heading, paragraphs }.
UI.GUIDE = {
    {
        "Getting started",
        {
            "Open the auction house and choose the Forever Flip tab. Full scan reads every auction in 3 to 4 minutes and can run once every 15 minutes. Deals then lists the lots that cost less than they usually sell for.",
            "Click a row and Forever Flip checks its live price first. Buy works only after that check. Nothing is bought, posted or cancelled without your click.",
        },
    },
    {
        "What the numbers mean",
        {
            "Profit: what is left after you sell, once the price you paid, the auction house cut and the deposit are taken off.",
            "Return: the profit as a share of what you pay.",
            "Sells at: the price you can list at once the cheap lots are bought.",
            "Median AH price: the middle asking price of the last scan. Asking is not selling.",
            "Est./day: how many units sold a day near that price on your realm.",
            "Sale chance shows how likely the whole batch is to sell at the listed price before the auction expires.",
        },
    },
    {
        "Kinds of deals",
        {
            "Resale: buy below the next seller and list again. Market reset: buy every lot under the usual price and relist alone.",
            "To vendor: a merchant pays at once. Buy only when the game's own tooltip shows a sell price.",
            "Disenchant: the value is the average of many disenchants. One item can roll below its price, and Chance of a loss says how often.",
            "Bids: auctions about to end. Shopping list: the items and prices you set.",
        },
    },
    {
        "Review only",
        {
            "The item misses one of your limits: minimum profit, minimum return, disenchant risk or the share of your gold a deal may spend. The row says which. Lower that limit in Settings, or use Approve once on To vendor and Disenchant.",
        },
    },
    {
        "Before you buy",
        {
            "Low Est./day and low sale chance: your gold stays in stock for days.",
            "Many cheap sellers left after your purchase: expect to be undercut.",
            "Items anyone gets for free and a merchant buys for a copper, like crates and grey drops: other sellers go down to the merchant price. Ignore item keeps them off the list.",
            "One deal, under Settings > Profile > Spending limits, sets how much of your gold a single purchase may take.",
        },
    },
    {
        "Selling",
        {
            "Selling, For sale lists what you bought. Post next bought and Post all post at the price Forever Flip works out. Undercuts reposts only when the new price still pays.",
        },
    },
    {
        "Settings worth a look",
        {
            "Start with Balanced under Settings > Profile. All Deals removes the profit, return and spending limits, so nothing holds back a bad purchase.",
            "Search in the background: turn it off when another addon needs the auction house to itself. Tooltips: show prices only while you hold Shift.",
        },
    },
    {
        "Help",
        {
            "/ff bug copies a report to paste on Discord or GitHub. /ff guide opens this guide again.",
        },
    },
}

function UI.guideText()
    local out = {}
    for _, section in ipairs(UI.GUIDE) do
        out[#out + 1] = "|cffffd100" .. L(section[1]) .. "|r"
        for _, paragraph in ipairs(section[2]) do
            out[#out + 1] = L(paragraph)
        end
        out[#out + 1] = ""
    end
    return table.concat(out, "\n")
end

function UI.showGuide()
    UI.showText("guide", UI.guideText())
end

-- Opening
function UI.openOptions()
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    if UI.optionsCategory and Settings and Settings.OpenToCategory then
        local ok = pcall(Settings.OpenToCategory, UI.optionsCategory:GetID())
        return ok
    end
    return false
end

-- The launcher: what is worth changing away from the auction house, the links and the way to the rest.
local QUICK = {
    { "tooltipPrices", "Price lines in item tooltips", "Show the latest, usual and suggested selling prices." },
    { "alerts", "Deal notifications", "Show a banner and play a sound when a deal reaches your limits." },
    { "minimapButton", "Minimap button", "Open Forever Flip from the minimap." },
}

local function openSettings()
    if F.AH.isOpen() then
        if UI.simpleMode() then
            UI.setMode("expert")
        end
        UI.win.show("codex")
        UI.show("settings")
    elseif not UI.openOptions() then
        F.Log.say("Forever Flip: " .. L("open the auction house and use the Forever Flip tab."))
    end
end

local function buildLauncher()
    local T, C = UI.theme, UI.theme.rgb
    local PAD, ROW = UI.DIALOG_PAD, 47.4
    local w = UI.dialog("ForeverFlipLauncher", 491.7, 332.8, "Launcher")
    w:Hide()
    local function words(parent, font, x, y, value)
        local fs = S.text(parent, "GameFontHighlight")
        fs:SetFontObject(font)
        fs:SetPoint("LEFT", parent, "TOPLEFT", x, y + T.TEXT_LIFT)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        fs:SetText(value)
        return fs
    end
    words(w, T.heading("ForeverFlipBookHead", 9.7, C.word), PAD, -70.4, T.caps(L("Quick settings")))
    local card = CreateFrame("Frame", nil, w)
    card:SetPoint("TOPLEFT", PAD, -83.7)
    card:SetPoint("TOPRIGHT", -PAD, -83.7)
    card:SetHeight(#QUICK * ROW + 1.8)
    T.panel(card, C.panel, C.line)
    w.boxes = {}
    for i, option in ipairs(QUICK) do
        local top = -0.9 - (i - 1) * ROW
        if i > 1 then
            local rule = T.rect(card, "BORDER", 0, C.rule)
            rule:SetHeight(1)
            rule:SetPoint("TOPLEFT", 10.6, top)
            rule:SetPoint("TOPRIGHT", -10.6, top)
        end
        local box = CreateFrame("CheckButton", nil, card, "UICheckButtonTemplate")
        box:SetSize(34.2, 19.3)
        box:SetPoint("RIGHT", card, "TOPRIGHT", -10.6, top - ROW / 2)
        box.setting = option[1]
        UI.skin("check", box)
        box:SetScript("OnClick", function(self)
            F.Engine.input()
            UI.optionSet(self.setting, self:GetChecked() and true or false)
            F.Engine.changed()
        end)
        words(card, T.text("ForeverFlipDialogState", 12.3, C.white), 10.6, top - 16.6, L(option[2]))
        local note = words(card, T.text("ForeverFlipDialogInfo", 10.5, C.muted), 10.6, top - 32, L(option[3]))
        note:SetPoint("RIGHT", card, "TOPRIGHT", -54.8, top - 32 + T.TEXT_LIFT)
        UI.hoverOnly(note)
        w.boxes[i] = box
    end
    local function link(caption, which, icon)
        local b = button(w, caption, 227.4, function()
            UI.common.showLink(which)
        end)
        b.fitWidth, b.labelHeight = nil, 28.1
        b:SetSize(227.4, 28.1)
        T.buttonIcon(b, icon)
        return b
    end
    w.discordButton = link("Discord", "discord", "chat")
    w.discordButton:SetPoint("TOPLEFT", PAD, -234.7)
    w.githubButton = link("GitHub", "github", "arrow-up-right")
    w.githubButton:SetPoint("TOPRIGHT", -PAD, -234.7)
    local foot = UI.dialogFoot(w)
    w.welcome = UI.dialogButton(button(foot, "Welcome window", 116.5, function()
        w:Hide()
        UI.showWelcome()
    end))
    w.welcome:SetPoint("LEFT", 12.3, 0)
    w.settings = UI.dialogButton(
        button(foot, "Open Settings", 119, function()
            w:Hide()
            openSettings()
        end),
        true
    )
    w.settings.labelPad = 45.7
    T.buttonIcon(w.settings, "settings")
    foot.buttons({ w.settings })
    w:SetScript("OnShow", function(self)
        for _, box in ipairs(self.boxes) do
            box:SetChecked(UI.optionChecked(box.setting))
        end
    end)
    UI.launcher = w
    return w
end

function UI.showLauncher()
    local w = UI.launcher or buildLauncher()
    if w:IsShown() then
        w:Hide()
        return
    end
    w:GetScript("OnShow")(w)
    UI.common.showWindow(w)
end

-- The window away from the auction house, or closed again if it is open there. False when there is
-- nothing to show yet: the setup comes with the first visit, and an account the auction house is
-- closed to has no data.
local awayRoute, openedAway
function UI.openAway()
    local W = UI.win
    if W.away then
        W.hide()
        return true
    elseif F.AH.isOpen() or not F.db.introSeen or F.Compat.limitedAccount() then
        return false
    end
    W.setAway(true)
    if not UI.frame then
        UI.create(true)
    end
    openedAway = true
    -- As at the auction house: the page is drawn once, after the window is there to measure it.
    W.show("codex", nil, true)
    UI.show(awayRoute or "analytics", true)
    W.refreshHouse()
    return true
end

-- The auction house opened: it starts on the page of the last visit, not on the one read meanwhile.
function UI.leaveAway()
    UI.win.setAway(false)
    if openedAway then
        openedAway, UI.section = nil, nil
    end
end

function UI.common.keepAwayRoute(id)
    awayRoute = id
end

-- The Forever Flip tab while the auction house is open, else the window on its own (UI.openAway).
function UI.openFromButton(mouse)
    if mouse == "RightButton" then
        UI.showLauncher()
    elseif not F.AH.isOpen() then
        if not UI.openAway() then
            UI.showLauncher()
        end
    elseif UI.simpleMode() then
        UI.setMode("expert")
    else
        UI.win.show("codex")
    end
end

function UI.launcherTooltip(owner)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText("Forever Flip " .. U.brand(F.version), 1, 0.82, 0)
    UI.common.greet(GameTooltip)
    local last = F.Scan.last
    GameTooltip:AddLine(
        last and string.format(L("Last full scan: %s"), UI.age(last.at)) or L("No full scan yet."),
        0.9,
        0.9,
        0.9
    )
    GameTooltip:AddLine(
        L("Click: open Forever Flip. Away from the auction house it shows your statistics."),
        0.7,
        0.7,
        0.7,
        true
    )
    GameTooltip:AddLine(L("Right-click: the launcher."), 0.7, 0.7, 0.7, true)
    UI.tipShow(GameTooltip)
end

-- The add-on compartment (the TOC names these three).
function ForeverFlip_OnCompartmentClick(_, mouse)
    if not F.Engine.restartFirst() then
        UI.openFromButton(mouse)
    end
end
function ForeverFlip_OnCompartmentEnter(_, owner)
    if not F.Engine.staleFiles then
        UI.launcherTooltip(owner)
    end
end
function ForeverFlip_OnCompartmentLeave()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

-- Minimap button
-- Without a choice of the player's it shows only where the client has no add-on compartment.
function UI.minimapWanted()
    local chosen = F.db.settings.minimapButton
    if chosen == nil then
        return AddonCompartmentFrame == nil
    end
    return chosen == true
end

local function place(b)
    local angle = math.rad(tonumber(F.db.settings.minimapAngle) or 200)
    local radius = (Minimap:GetWidth() or 140) / 2 + 6
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function drag(b)
    local x, y = GetCursorPosition()
    local cx, cy = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    F.db.settings.minimapAngle = math.deg(math.atan2(y / scale - cy, x / scale - cx))
    place(b)
end

function UI.updateMinimap()
    if not Minimap or not F.db then
        return
    end
    local b = UI.minimapButton
    if not UI.minimapWanted() then
        if b then
            b:Hide()
        end
        return
    end
    if not b then
        b = CreateFrame("Button", "ForeverFlipMinimapButton", Minimap)
        b:SetSize(26, 26)
        b:SetFrameStrata("MEDIUM")
        b:SetFrameLevel(8)
        local icon = b:CreateTexture(nil, "ARTWORK")
        UI.common.coin(icon)
        icon:SetAllPoints()
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnClick", function(_, mouse)
            UI.openFromButton(mouse)
        end)
        b:SetScript("OnDragStart", function(self)
            self:SetScript("OnUpdate", drag)
        end)
        local function stopDrag(self)
            self:SetScript("OnUpdate", nil)
        end
        b:SetScript("OnDragStop", stopDrag)
        b:SetScript("OnHide", stopDrag)
        b:SetScript("OnEnter", function(self)
            UI.launcherTooltip(self)
        end)
        b:SetScript("OnLeave", ForeverFlip_OnCompartmentLeave)
        UI.minimapButton = b
    end
    place(b)
    b:Show()
end

-- Where players talk and get help (Discord), and where problems are reported and Forever Flip Sync
-- is downloaded (GitHub). The game opens no web pages, so a link is shown selected for Ctrl+C.
-- In UI.common: the Classic window keeps it.
UI.common.LINKS = {
    discord = "https://discord.gg/4GCQkCXE2S",
    github = "https://github.com/ErorNya/ForeverFlip/releases/latest",
}
UI.common.COMMUNITY_TEXT = "Get help on Discord or download Forever Flip Sync from GitHub."
-- The community line, translated, with the name Forever Flip Sync in its own colour: a player
-- asked for the app's name to stand out in it.
UI.common.SYNC_COLOR = "|cffF3C75A"
function UI.common.communityText()
    local line = L(UI.common.COMMUNITY_TEXT)
    return (line:gsub("Forever Flip Sync", UI.common.SYNC_COLOR .. "Forever Flip Sync|r"))
end
local LINK_TITLES = { discord = "Forever Flip Discord", github = "Forever Flip on GitHub" }
local LINK_NOTES = {
    discord = "Talk with players and get help. Press Ctrl+C to copy the link, then open it in your browser.",
    github = "Report a problem, or download Forever Flip Sync, the app that updates prices every hour. Press Ctrl+C to copy the link, then open it in your browser.",
}
function UI.common.showLink(which)
    local url = UI.common.LINKS[which]
    if not url then
        return
    end
    local asked = UI.common.ask("FOREVERFLIP_LINK", {
        name = "Link",
        title = L(LINK_TITLES[which]),
        note = L(LINK_NOTES[which]),
        glyph = which,
        url = url,
        cancel = "Close",
    })
    if not asked then
        F.Log.add("info", L(LINK_NOTES[which]) .. " " .. url, { chat = true, raw = true })
    end
end

-- Two buttons, Discord and GitHub, the second at `x`, `y` from the top left of `p`, with the text
-- that says what each is for above them. Returns the lowest y used.
function UI.common.communityLinks(p, button, x, y)
    local head = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    head:SetPoint("TOPLEFT", p, "TOPLEFT", x, y)
    head:SetText(L("Community"))
    local about = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    about:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
    about:SetPoint("RIGHT", p, "RIGHT", -x, 0)
    about:SetJustifyH("LEFT")
    about:SetText(UI.common.communityText())

    local discord = button(p, "Discord", 150, function()
        UI.common.showLink("discord")
    end)
    discord:SetPoint("TOPLEFT", p, "TOPLEFT", x, y - 46)
    local github = button(p, "GitHub", 150, function()
        UI.common.showLink("github")
    end)
    github:SetPoint("LEFT", discord, "RIGHT", 8, 0)
    local guide = button(p, "Guide", 150, function()
        UI.showGuide()
    end)
    guide:SetPoint("LEFT", github, "RIGHT", 8, 0)
    p.discordButton, p.githubButton, p.guideButton = discord, github, guide
    return y - 46 - 22
end

-- Options -> AddOns -> Forever Flip
local OPTIONS = {
    { "tooltipPrices", "Price history from the scans in item tooltips" },
    { "highlight", "Mark deals in the game's Buy tab" },
    { "alerts", "Sound and screen notice when a deal can be bought" },
    {
        "tellAuctions",
        "Chat lines when an auction of yours sells, is undercut or is back in your bags",
    },
    { "minimapButton", "A button on the minimap" },
}

local function buildOptions(p)
    UI.theme.panelArt(p)
    label(p, "GameFontNormalLarge", 16, -16, "Forever Flip " .. U.brand(F.version))
    label(
        p,
        "GameFontHighlightSmall",
        16,
        -40,
        L("Prices, limits, keys and the rest are on the Forever Flip tab at the auction house, under Settings.")
    )
    p.boxes = {}
    local y = -70
    for _, option in ipairs(OPTIONS) do
        local box = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
        box:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
        box.setting = option[1]
        UI.skin("check", box)
        box:SetScript("OnClick", function(self)
            UI.optionSet(self.setting, self:GetChecked() and true or false)
            F.Engine.changed()
        end)
        label(p, "GameFontHighlight", 46, y - 8, L(option[2]))
        p.boxes[#p.boxes + 1] = box
        y = y - 28
    end
    local report = button(p, "Bug report...", 150, UI.showReport)
    report:SetPoint("TOPLEFT", p, "TOPLEFT", 16, y - 12)
    local messages = button(p, "Message window", 150, function()
        F.Log.show()
    end)
    messages:SetPoint("LEFT", report, "RIGHT", 8, 0)
    local welcome = button(p, "Welcome window", 150, UI.showWelcome)
    welcome:SetPoint("LEFT", messages, "RIGHT", 8, 0)
    UI.common.communityLinks(p, button, 16, y - 56)
end

function UI.registerOptions()
    if UI.optionsFrame or not (Settings and Settings.RegisterCanvasLayoutCategory) then
        return
    end
    local p = CreateFrame("Frame")
    p:Hide()
    p:SetScript("OnShow", function(self)
        if not rawget(self, "boxes") then
            buildOptions(self)
        end
        for _, box in ipairs(self.boxes) do
            box:SetChecked(UI.optionChecked(box.setting))
        end
    end)
    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, p, "Forever Flip")
    if ok and category then
        Settings.RegisterAddOnCategory(category)
        UI.optionsFrame, UI.optionsCategory = p, category
    end
end

-- Data displays subscribe to the broker; the addon never requires a display.
function UI.updateBroker()
    local broker = UI.broker
    if not broker then
        return
    end
    local last = F.Scan.last
    local age = last and last.at and UI.age(last.at, true) or UI.common.none()
    local gold, deals = F.Engine.wallet(), #F.Deals.shown()
    if
        broker.gold == gold
        and broker.deals == deals
        and broker.scanAge == age
        and UI.brokerLocale == F.Locale.current
        and UI.brokerMoney == F.db.settings.moneyStyle
    then
        return
    end
    UI.brokerLocale, UI.brokerMoney = F.Locale.current, F.db.settings.moneyStyle
    broker.gold, broker.deals, broker.scanAge = gold, deals, age
    broker.text = string.format(L("%s • %d deals • scan %s"), U.noteMoney(broker.gold), broker.deals, age)
end

function UI.initBroker()
    local lib = LibStub and LibStub("LibDataBroker-1.1", true)
    if not lib or UI.broker then
        return
    end
    UI.broker = lib:NewDataObject("Forever Flip", {
        type = "data source",
        label = "Forever Flip",
        icon = UI.common.coinFile(),
        text = "Forever Flip",
        OnClick = function(_, mouse)
            UI.openFromButton(mouse)
        end,
        OnTooltipShow = function(tip)
            tip:AddLine("Forever Flip", 1, 0.82, 0)
            UI.common.greet(tip)
            tip:AddLine(UI.broker and UI.broker.text or L("No full scan yet."))
            tip:AddLine(L("Click: open Forever Flip. Away from the auction house it shows your statistics."))
            tip:AddLine(L("Right-click: the launcher."))
        end,
    })
    if UI.broker then
        UI.updateBroker()
        if C_Timer and C_Timer.NewTicker then
            C_Timer.NewTicker(5, UI.updateBroker)
            return
        end
        local ticker, elapsed = CreateFrame("Frame"), 0
        ticker:SetScript("OnUpdate", function(_, dt)
            elapsed = elapsed + dt
            if elapsed >= 5 then
                elapsed = 0
                UI.updateBroker()
            end
        end)
    end
end

-- PLAYER_ENTERING_WORLD (Core).
function UI.enteredWorld()
    UI.registerOptions()
    UI.updateMinimap()
    UI.initBroker()
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.drag = drag
UI.common.label = label
