-- The foot of the side menu: the last scan in four figures, the sniper's state, and the links to
-- Discord and Sync.
local UI = ForeverFlip.UI
local S = UI.shared
local F, L = S.F, S.L

local PAD = 13.2
local card

local function line(parent, font, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(font)
    fs:SetWordWrap(false)
    fs:SetJustifyH(justify or "LEFT")
    return fs
end

local function link(parent, icon, caption, which, tip)
    local th = UI.theme
    local b = CreateFrame("Button", nil, parent)
    local mark = b:CreateTexture(nil, "ARTWORK")
    mark.ff = true
    th.asset(mark, "icon-" .. icon, 14)
    local label = line(b, th.text("ForeverFlipCommunity", 11.4, th.rgb.soft))
    label:SetText(L(caption))
    local out = b:CreateTexture(nil, "ARTWORK")
    out.ff = true
    th.asset(out, "icon-arrow-up-right", 10.5)
    th.hoverWash(b)
    -- The mark, the name and the arrow stand in the middle of the link together.
    label:SetPoint("CENTER", b, "CENTER", 1.8, 0)
    mark:SetPoint("RIGHT", label, "LEFT", -5.3, 0)
    out:SetPoint("LEFT", label, "RIGHT", 5.3, 0)
    b:SetScript("OnClick", function()
        UI.common.showLink(which)
    end)
    UI.tip(b, caption, tip, "ANCHOR_TOP")
    b.mark, b.out = mark, out
    return b
end

function UI.common.createScanCard(left)
    local th = UI.theme
    local C, layout = th.rgb, th.expert
    -- Every figure, a line each, for the card's tip and for reports.
    UI.summary = line(left, th.text("ForeverFlipSummaryLabel", 10.5, C.muted))
    UI.summary:SetPoint("BOTTOMLEFT", left, "BOTTOMLEFT", 0, 0)
    UI.summary:Hide()

    card = CreateFrame("Frame", nil, left)
    card:SetPoint("BOTTOMLEFT", left, "BOTTOMLEFT", 0, layout.community + layout.cardGap)
    card:SetSize(layout.sidebar, layout.card)
    th.panel(card, C.panel, C.line)
    card:EnableMouse(true)
    card:SetScript("OnEnter", function(self)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("Last scan"), 1, 0.82, 0, 1, true)
        for text in ((UI.summary:GetText() or "") .. "\n"):gmatch("(.-)\n") do
            local name, value = text:match("^(.-):%s+(.+)$")
            if name then
                GameTooltip:AddDoubleLine(name, value, 0.8, 0.8, 0.8, 1, 1, 1)
            elseif text ~= "" then
                GameTooltip:AddLine(text, 1, 1, 1, true)
            end
        end
        UI.tipShow(GameTooltip)
    end)
    card:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    card.title = line(card, th.strong("ForeverFlipScanTitle", 11.4, C.white))
    card.title:SetPoint("LEFT", card, "TOPLEFT", PAD, -21.1)
    card.title:SetText(L("Last scan"))
    card.age = line(card, th.text("ForeverFlipScanAge", 10.5, C.muted), "RIGHT")
    card.age:SetPoint("RIGHT", card, "TOPRIGHT", -PAD, -21.6)
    card.age:SetPoint("LEFT", card.title, "RIGHT", 6, 0)

    card.figures = {}
    for i, caption in ipairs({ "Auctions", "Items", "Checked", "Ready" }) do
        local x, y = PAD + (i - 1) % 2 * 86.4, -50.3 - math.floor((i - 1) / 2) * 45.7
        local name = line(card, th.text("ForeverFlipScanLabel", 10.5, C.muted))
        name:SetPoint("LEFT", card, "TOPLEFT", x, y)
        name:SetPoint("RIGHT", card, "TOPLEFT", x + 84, y)
        name:SetText(L(caption))
        local value = line(card, th.strong("ForeverFlipScanValue", 12.3, C.white))
        value:SetPoint("LEFT", card, "TOPLEFT", x, y - 18)
        value:SetPoint("RIGHT", card, "TOPLEFT", x + 84, y - 18)
        card.figures[i] = value
    end

    local rule = th.rect(card, "ARTWORK", 0, C.rule)
    rule:SetHeight(1)
    rule:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", PAD, 39.6)
    rule:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -PAD, 39.6)
    local dot = card:CreateTexture(nil, "ARTWORK")
    dot.ff = true
    dot:SetTexture(th.PATH .. "dot")
    dot:SetSize(6, 6)
    dot:SetPoint("CENTER", card, "BOTTOMLEFT", PAD + 3, 20.9)
    card.sniper = line(card, th.text("ForeverFlipScanSniper", 11.4, C.soft))
    card.sniper:SetPoint("LEFT", card, "BOTTOMLEFT", PAD + 13.1, 20.9)
    card.sniper:SetPoint("RIGHT", card, "BOTTOMRIGHT", -PAD, 20.9)
    UI.sniperDot = dot
    -- Beside the sniper's state while a kept full scan waits for the file Sync reads.
    local save = CreateFrame("Button", nil, card)
    save:SetSize(22, 22)
    save:SetPoint("CENTER", card, "BOTTOMRIGHT", -PAD - 5, 20.9)
    local mark = save:CreateTexture(nil, "ARTWORK")
    mark.ff = true
    th.asset(mark, "icon-upload", 14)
    mark:SetPoint("CENTER")
    mark:SetVertexColor(C.word[1], C.word[2], C.word[3])
    th.hoverWash(save)
    save:SetScript("OnClick", UI.common.saveScan)
    UI.tip(save, "Save the scan for Sync", UI.common.saveScanHint, "ANCHOR_TOP")
    save:Hide()
    card.save = save

    local row = CreateFrame("Frame", nil, left)
    row:SetPoint("BOTTOMLEFT", left, "BOTTOMLEFT", 0, 0)
    row:SetSize(layout.sidebar, layout.community)
    local discord = link(row, "discord", "Discord", "discord", "Copy the invite to the Forever Flip Discord.")
    local sync = link(row, "github", "Sync", "github", "Copy the link to Forever Flip Sync on GitHub.")
    discord:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    discord:SetPoint("BOTTOMRIGHT", row, "BOTTOM", 0, 0)
    sync:SetPoint("TOPLEFT", row, "TOP", 0, 0)
    sync:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
    local divider = th.rect(row, "ARTWORK", 0, C.line)
    divider:SetSize(1, 12)
    divider:SetPoint("CENTER", row, "CENTER", 0, 0)
    card.links = { discord, sync }
    UI.scanCard = card
    UI.common.paintScanLinks()
end

function UI.common.paintScanLinks()
    local C = UI.theme.rgb
    for i, b in ipairs(card and card.links or {}) do
        local mark = i == 1 and C.word or C.white
        b.mark:SetVertexColor(mark[1], mark[2], mark[3])
        b.out:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    end
end

-- What the menu above leaves free: the card, the links and the space between them.
function UI.common.scanCardRoom()
    local layout = UI.theme.expert
    return layout.card + layout.community + layout.cardGap + 8
end

-- A window too short for the menu and the card keeps the menu.
function UI.common.fitScanCard()
    if card then
        local height = tonumber((UI.leftPanel:GetHeight())) or 0
        card:SetShown(height <= 0 or height >= UI.common.scanCardRoom() + UI.theme.expert.menuStep * 2)
    end
end

local function grouped(n)
    local digits = tostring(math.floor(tonumber(n) or 0)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (digits:gsub("^,", ""))
end

local function sniperLine()
    if not F.db.settings.sniper then
        return L("Sniper off")
    end
    local why = F.Sniper.paused()
    return why and L(why) or F.Sniper.active() and L("Sniper running") or L("Sniper on")
end

function UI.common.paintScanCard()
    if not card then
        return
    end
    local C, last = UI.theme.rgb, F.Scan.last
    local all, _, checked, ready, info = UI.dealCount("all")
    local set = UI.common.setRowText
    set(card.title, F.Log.dev() and "|cffffb347" .. L("DEV MODE") .. "|r" or L("Last scan"))
    set(card.age, F.Scan.busy() and L("running…") or last and UI.age(last.at, true) or L("Not scanned"))
    set(card.figures[1], grouped(last and last.total))
    set(card.figures[2], grouped(last and last.stats and last.stats.items))
    -- Bids and trips in All are checked on their own pages.
    set(card.figures[3], string.format(L("%d of %d"), checked or 0, (all or 0) - (info or 0)))
    set(card.figures[4], grouped(ready))
    set(card.sniper, sniperLine())
    local waits = UI.common.scanWaits()
    card.save:SetShown(waits)
    card.sniper:SetPoint("RIGHT", card, "BOTTOMRIGHT", waits and -PAD - 20 or -PAD, 20.9)
    local tint = F.db.settings.sniper and (F.Sniper.paused() and C.amber or C.green) or C.muted
    UI.sniperDot:SetVertexColor(tint[1], tint[2], tint[3])
end

-- What the sniper's button does and how it stands, for its tip.
UI.common.sniperHint = "Watches the auction house for new deals while it is open. Press to turn it on or off."
