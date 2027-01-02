-- Forever Flip window: status line, refresh, Buy tab marks and the price history window.
-- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
-- earlier UI files come through UI.shared.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local MESSAGES = S.MESSAGES

-- Status
local PROGRESS = {
    scan_reading = "Reading auctions %d / %d",
    scan_recovering = "Loading item data for the remaining auctions %d / %d",
    scan_finishing = "Evaluating items %d / %d",
}

local BATCH_SCOPES = {
    ["deals:all"] = "All deals",
    ["deals:vendor"] = "Vendor deals",
    ["deals:flip"] = "Resale",
    ["deals:median"] = "Market reset",
    ["deals:shop"] = "Shopping deals",
    ["deals:disenchant"] = "Disenchant",
    sell = "Bags",
    auctions = "My auctions",
    undercuts = "Undercuts",
    shop = "Shopping list",
    bids = "Bids",
    mybids = "My bids",
    journal = "Journal",
    crafting = "Crafting",
    levelling = "Levelling",
    transfer = "Between houses",
}

-- A newer Forever Flip, from the helper's data (Raw.update): put before the idle status line, which
-- does not wrap and is cut at its end.
function UI.updateNote()
    local latest = F.Raw.update()
    return latest
            and ("|cff40ff40" .. string.format(L("Update %s available"), F.Util.brand(latest.version)) .. "|r • ")
        or ""
end

-- The long work running now, as a line and how far it is (0..1): the scan, the quick scan, a batch
-- of price checks, the checks of the player's own auctions. Nil when nothing runs. The tab's status
-- line and the simple window's progress bar both read these.
local function scanWork()
    local key, done, total, early = F.Scan.progress()
    if not key then
        if F.Scan.wanted then
            return L("Full scan queued • waiting for the current request"), 0
        end
        return nil
    end
    if key == "scan_waiting" then
        local seen, read = F.Scan.job.seen or 0, F.Scan.job.index
        if read then
            return string.format(L("Receiving auctions • %d received • %d read"), seen, read), early
        elseif seen > 0 then
            return string.format(L("Receiving auctions • %d received • %d s elapsed"), seen, done), 0
        end
        return string.format(L("Full scan requested • waiting for server • %d s elapsed"), done), 0
    end
    local line = string.format(L(PROGRESS[key]), done, total)
    return line, total > 0 and done / total or 0
end

local function quickWork()
    local quickItems, quickFound, quickLeft = F.Sniper.quickProgress()
    if not quickItems then
        return nil
    end
    local line = quickLeft and string.format(L("Quick scan: %d found • checking, %d left"), quickFound, quickLeft)
        or string.format(L("Quick scan: %d items read • %d found"), quickItems, quickFound)
    local why = F.Sniper.quickPaused()
    if why then
        line = line .. " • " .. L(why)
    end
    return line, 0
end

local function batchWork()
    local done, total, active = F.Deals.batchProgress()
    if not active then
        return nil
    end
    local batch = F.Deals.batch
    local scope = batch.scope
    local line
    if batch.resolving then
        return L("Loading item data…"), 0
    elseif batch.checkingLots then
        local first = batch.listingStart or 0
        done, total = done - first, total - first
        line = string.format(L("Checking listings %d/%d"), done, total)
    elseif batch.bulk then
        if batch.wide then
            line = string.format(L("Matching listings • %d results read"), batch.pre and batch.pre.count or 0)
        else
            done = math.max(done, batch.screened or 0)
            line = string.format(L("Checking prices %d/%d"), done, total)
        end
    else
        line = string.format(L("Checking %s: %d/%d"), L(BATCH_SCOPES[scope] or scope), done, total)
    end
    if F.Deals.batchPaused() then
        line = line .. " • " .. L("paused while you sell or use the game's own page")
    end
    return line, total > 0 and done / total or 0
end

local function ownedWork()
    local left = F.Trade.checksRemaining()
    if left <= 0 then
        return nil
    end
    local total = math.max(F.Trade.checkTotal or left, left)
    return string.format(L("Checking prices of your auctions: %d/%d"), total - left, total), (total - left) / total
end

function UI.common.workProgress(scan, batch)
    local checks = { scan, quickWork, batch, ownedWork }
    return function()
        for _, work in ipairs(checks) do
            local line, share = work()
            if line then
                return line, share
            end
        end
        return nil
    end
end

UI.runningWork = UI.common.workProgress(scanWork, batchWork)

local function quickOffered(cooldown)
    return (cooldown > 0 or not F.Compat.caps.fullScan) and F.Sniper.canQuick()
end

-- What the scan button says when no full scan runs; Simple mode's button says the same.
function UI.scanCaption()
    if F.Scan.wanted then
        return L("Cancel queued scan")
    end
    if F.Scan.busy() then
        return L("Stop scan")
    end
    local cooldown = math.floor(F.Scan.cooldown())
    local quickOffer = quickOffered(cooldown)
    return F.Scan.rebuilding() and L("Rebuilding sales statistics…")
        or F.Sniper.quick and L("Stop quick scan")
        or quickOffer and cooldown > 0 and string.format(
            L("Quick scan (full %d:%02d)"),
            math.floor(cooldown / 60),
            cooldown % 60
        )
        or quickOffer and L("Quick scan")
        or not F.Compat.caps.fullScan and L("No full scan")
        or cooldown > 0 and string.format(L("Full scan in %d:%02d"), math.floor(cooldown / 60), cooldown % 60)
        or L("Full scan")
end

-- Why the scan button counts down, for its tip: the 15 minutes are the account's, so another addon's
-- full scan uses them up too.
function UI.common.scanHint()
    local left = math.floor(F.Scan.cooldown())
    if left <= 0 then
        return L("Reads every auction of this auction house. It starts only when you press it.")
    end
    local by = F.db.scanOther
    local who = type(by) == "string" and string.format(L("%s started the last full scan."), by)
        or by and L("Another addon started the last full scan.")
    return (who and who .. " " or "")
        .. string.format(
            L("The server gives an account one full scan per 15 minutes. The next is possible in %d:%02d."),
            math.floor(left / 60),
            left % 60
        )
        .. " "
        .. L("Quick scan reads the lowest prices meanwhile.")
        .. (
            by
                and not F.db.settings.readOtherScans
                and " " .. L("To use such scans here too, turn on Read other addons' full scans in Settings, Scanning.")
            or ""
        )
end

-- Whether a press of the scan button does something now.
function UI.scanReady()
    if F.Scan.wanted then
        return true
    end
    local op = F.Trade.op
    if op and (op.state == "quote" or op.state == "quoted" or op.state == "awaiting") or F.Trade.postingNow() then
        return false
    end
    if F.Scan.busy() then
        return true -- Stop scan
    end
    local cooldown = math.floor(F.Scan.cooldown())
    -- Pressable when the scan would be sent now (Scan.canStart), or as soon as its turn comes.
    return (
        quickOffered(cooldown)
        or F.Sniper.quick ~= nil
        or cooldown == 0 and (F.Scan.canStart() or F.Scan.canQueue())
    )
            and true
        or false
end

UI.common.scanWork, UI.common.scanCaption, UI.common.scanReady = scanWork, UI.scanCaption, UI.scanReady

-- The scan button fills from the left with a light layer as the scan runs. Between scans its
-- caption counts down to the next full one.
function UI.paintScan()
    local share = 0
    UI.theme.spinIcon(UI.scanButton, F.Scan.busy() or F.Sniper.quick ~= nil)
    if F.Scan.busy() then
        local _, s = scanWork()
        share = s or 0
    end
    local fill = UI.scanFill
    if fill then
        local w = tonumber((UI.scanButton:GetWidth())) or 0
        fill:SetWidth(math.max(1, w * share))
        fill:SetShown(share > 0)
    end
end

-- The scan button grows with a longer caption ("Quick scan (full 15:20)"). The width is measured with
-- zeros for the digits, so the countdown does not move the buttons beside it every second.
local function nameScanButton()
    local b, caption = UI.scanButton, UI.scanCaption()
    local shape = caption:gsub("[0-9]", "0") .. UI.theme.textDelta
    if rawget(b, "captionShape") ~= shape then
        b.captionShape = shape
        b:SetText((caption:gsub("[0-9]", "0")))
        b.fitWidth()
    end
    b:SetText(caption)
end

function UI.refreshStatus()
    UI.refreshHouse()
    UI.paintScan()
    UI.sniperButton:SetText(L("Sniper"))
    UI.theme.variant(UI.sniperButton, F.db.settings.sniper and "on" or nil, true)
    -- Grey like its neighbours away from the auctioneer: the game answers no search there.
    UI.sniperButton:SetEnabled(F.AH.isOpen())
    UI.statusNote = nil
    UI.theme.spinIcon(UI.sniperButton, F.db.settings.sniper and UI.sniperButton:IsEnabled())
    -- The Sniper switch in Settings, Scanning follows this button.
    if UI.syncOptions then
        UI.syncOptions("scan")
    end
    UI.scanButton:SetEnabled(UI.scanReady())
    local batchDone, batchTotal, batchActive, batchFailed = F.Deals.batchProgress()
    if F.Deals.stoppingWork() then
        UI.checkAllCaption(UI.bulkButton, true)
        UI.bulkButton:SetEnabled(true)
    else
        -- During a full scan this reads Check all (pressable: the checks wait for the scan):
        -- Stop would end the scan the player is waiting for.
        UI.checkAllCaption(UI.bulkButton)
        UI.bulkButton:SetEnabled(
            F.AH.isOpen() and not F.Trade.busy() and not F.Scan.blocking() and UI.hasStatusTargets()
        )
    end
    UI.sniperButton.fitWidth()
    UI.bulkButton.fitWidth()
    local op = F.Trade.op
    local job = F.Trade.fightOrder
    if op and op.order and job and job.key == op.key and UI.section == "undercuts" and UI.fightOpen then
        -- The panel of Undercuts shows this price beside the button that pays it.
        UI.common.paintCrumb()
        return
    end
    if op and (op.state == "quote" or op.state == "quoted" or op.state == "awaiting") then
        UI.status:SetText(
            op.state == "quoted" and L("Confirm") .. "  •  " .. UI.quoteText(op)
                or op.state == "quote" and L("Asking the auction house for the price of the purchase...")
                or L("Buying: waiting for the auction house...")
        )
        return
    end
    if F.Trade.postingNow() then
        UI.status:SetText(L(MESSAGES.post_sent))
        return
    end
    local foreground, active = F.Deals.foreground()
    if foreground and not F.Scan.blocking() then
        UI.status:SetText(L(active and "checking..." or "queued"))
        return
    end
    -- What became of the item the player chose goes before the background work: a quick scan writes its
    -- progress here for minutes.
    local lost = UI.common.dealNote()
    local scanLine = scanWork()
    if scanLine then
        UI.status:SetText(lost or scanLine)
        -- During a scan the scan button offers Stop. Check all still checks the page.
        nameScanButton()
        return
    end
    -- While the full scan waits for the server's 15 minutes, the same button offers a quick scan
    -- (one browse of the whole house's lowest prices) and still shows when the full one is free.
    nameScanButton()
    local quickLine = lost or quickWork()
    if quickLine then
        UI.status:SetText(quickLine)
        return
    end
    local batch = F.Deals.batch
    if batchActive then
        local line = batchWork()
        UI.status:SetText(line)
        return
    elseif batch and batchTotal > 0 and UI.completedBatch ~= batch then
        UI.completedBatch, UI.batchSummaryAt = batch, F.Engine.clock()
    end
    -- Check prices of My auctions: its progress belongs up here, with the other running work.
    local ownedLine = ownedWork()
    if ownedLine then
        UI.status:SetText(ownedLine)
        return
    end
    local msg = F.Engine.message
    if msg and msg ~= "scan_done" and F.Engine.clock() - (F.Engine.messageAt or 0) < 20 then
        UI.status:SetText(L(MESSAGES[msg] or msg))
        return
    end
    if batch and UI.completedBatch == batch and F.Engine.clock() - (UI.batchSummaryAt or 0) < 20 then
        local summary = batch.bulk
                and string.format(
                    L("Verified %d • Price only %d • removed %d"),
                    batch.exact or 0,
                    batch.provisional or 0,
                    batch.settled or 0
                )
            or string.format(L("Checked %s: %d/%d"), L(BATCH_SCOPES[batch.scope] or batch.scope), batchDone, batchTotal)
        if batchFailed > 0 then
            -- Still unanswered after the automatic second try (the chat names them).
            summary = summary .. string.format(L(" (%d without an answer)"), batchFailed)
        end
        UI.status:SetText(summary)
        return
    end
    -- Nothing runs: the line says where the player is. The state of the scan and the checks is in its
    -- tip and on the scan card.
    local all, _, checked, _, info = UI.dealCount("all")
    checked = checked or 0
    local hot = F.Scan.hot and #F.Scan.hot or 0
    if UI.selected and F.Deals.pending(UI.selected) then
        UI.status:SetText(L(F.Deals.search and F.Deals.search.key == UI.selected and "checking..." or "queued"))
        return
    elseif F.Deals.search and not F.Sniper.active() then
        UI.status:SetText(string.format(L("Checking deals on the auction house: %d / %d"), checked, all - (info or 0)))
        return
    end
    if F.Sniper.paused() then
        UI.statusNote = L(F.Sniper.paused())
    elseif F.Scan.last and F.db.settings.sniper and hot > 0 and F.AH.isOpen() then
        UI.statusNote = string.format(
            L("Deals: %d • checked: %d • sniper watches %d items, %d checks"),
            all,
            checked,
            hot,
            F.Deals.snipes or 0
        )
    elseif F.Scan.last then
        UI.statusNote = string.format(
            L("Deals: %d • checked: %d • from the scan %s"),
            all,
            checked,
            UI.age(F.Scan.last.at, true)
        )
    else
        UI.statusNote = L("Press Full scan to read the whole auction house.")
    end
    UI.common.paintCrumb()
end

-- Where the player is, at the right of the toolbar: "Deals > All". It stands only while the status
-- line has nothing else to say.
function UI.common.createCrumb(toolbar)
    local th = UI.theme
    local page = toolbar:CreateFontString(nil, "OVERLAY")
    page:SetFontObject(th.strong("ForeverFlipCrumb", 11.4, th.rgb.white))
    page:SetPoint("RIGHT", toolbar, "RIGHT", 0, 0)
    page:SetWordWrap(false)
    local arrow = toolbar:CreateTexture(nil, "OVERLAY")
    arrow.ff = true
    th.asset(arrow, "icon-chevron-right", 14.9)
    arrow:SetPoint("RIGHT", page, "LEFT", -5.3, 0)
    UI.crumb = { page = page, arrow = arrow }
    if hooksecurefunc then
        hooksecurefunc(UI.status, "SetText", function()
            UI.common.showCrumb(false)
        end)
    end
end

function UI.common.showCrumb(on)
    local crumb = UI.crumb
    if not crumb or crumb.on == on then
        return
    end
    crumb.on = on
    crumb.page:SetShown(on)
    crumb.arrow:SetShown(on)
    UI.status:ClearAllPoints()
    UI.status:SetPoint("LEFT", UI.bulkButton, "RIGHT", 12, 0)
    if on then
        UI.status:SetPoint("RIGHT", crumb.arrow, "LEFT", -5.3, 0)
    else
        UI.status:SetPoint("RIGHT", UI.toolbar, "RIGHT", 0, 0)
    end
end

-- The open group and its page.
function UI.common.breadcrumb()
    local id = UI.menuId or UI.currentRoute or ""
    local group = UI.groupOf(id)
    for _, entry in ipairs(group.pages) do
        if entry[1] == id or entry.kids and #entry.kids > 0 and id:sub(1, #entry[1] + 1) == entry[1] .. ":" then
            return L(group.label), L(entry[2])
        end
    end
    return L(group.label)
end

function UI.common.paintCrumb()
    local group, page = UI.common.breadcrumb()
    -- The breadcrumb is the main window's: the simple one shows UI.status only for real messages.
    UI.statusIdle = UI.updateNote() .. group
    UI.status:SetText(UI.statusIdle)
    if page and UI.crumb then
        UI.crumb.page:SetText(page)
        local c, w = UI.theme.rgb.muted, UI.theme.rgb.white
        UI.crumb.arrow:SetVertexColor(c[1], c[2], c[3])
        UI.crumb.page:SetTextColor(w[1], w[2], w[3])
        UI.common.showCrumb(true)
    end
end

-- The open auction house in short, and its colour as the model's faction dot: Alliance blue, Horde
-- red, neutral gold, the server's house of both factions (Retail) white.
local HOUSES = {
    Neutral = { "Neutral AH, 15% cut", "D6B04A" },
    Server = { "Server AH", "ECECF2" },
    Horde = { "Horde AH", "FF9486" },
    Alliance = { "Alliance AH", "9BC0FA" },
}
-- The house as the window's header names it, and its cut for the tip.
function UI.houseShort()
    local side = F.Engine.side()
    local name = HOUSES[side] and side or "Alliance"
    return L(name .. " AH"), UI.pct(F.Market.CUT)
end
function UI.houseName()
    local h = HOUSES[F.Engine.side()] or HOUSES.Alliance
    return L(h[1]), h[2]
end

function UI.refreshHouse()
    if UI.houseBadge then
        local name, color = UI.houseName()
        UI.common.setRowText(UI.houseBadge, "|cff" .. color .. name .. "|r")
    end
    if UI.win and UI.win.refreshHouse then
        UI.win.refreshHouse()
    end
    if UI.menuBadges then
        UI.menuBadges()
    end
end

-- The open auction house is named in the bottom bar (UI.houseName); the summary does not repeat it.
function UI.refreshSummary()
    local last = F.Scan.last
    local s = last and last.stats or {}
    -- One short line per figure, so none wraps in the narrow menu.
    local figures = string.format(
        L("Scan: %s\nAuctions: %d\nItems: %d\nVendor price: %d\nBelow vendor: %d\nSales data: %d"),
        F.Scan.busy() and L("running…") or last and UI.age(last.at, true) or L("Not scanned"),
        last and last.total or 0,
        s.items or 0,
        s.vendorKnown or 0,
        s.belowVendor or 0,
        s.salesReady or 0
    )
    -- Thousands are grouped (402,427), as in the concept.
    figures = figures:gsub("%d%d%d%d+", function(digits)
        local grouped = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse()
        return (grouped:gsub("^,", ""))
    end)
    UI.common.setRowText(UI.summary, figures .. UI.sniperSummary())
    UI.common.paintScanCard()
end

-- Sniper figures for the summary on the left.
function UI.sniperSummary()
    if not F.db.settings.sniper then
        return "\n\n" .. L("Sniper: off")
    end
    if not F.Sniper.active() then
        return "\n\n" .. string.format(L("Sniper: %d checks"), F.Deals.snipes or 0)
    end
    if F.Sniper.paused() then
        return "\n\n" .. L(F.Sniper.paused())
    end
    return "\n\n"
        .. string.format(
            L("Sniper: %d rounds\nRead %d • found %d\nChecks: %d"),
            F.Sniper.rounds,
            F.Sniper.items,
            F.Sniper.found,
            F.Deals.snipes or 0
        )
end

local function refreshToolbar()
    local prior = UI.reuseCounts
    UI.reuseCounts = true
    local ok, err = pcall(function()
        UI.refreshStatus()
        UI.refreshSummary()
    end)
    UI.reuseCounts = prior
    if not ok then
        error(err, 0)
    end
end

function UI.common.recordRefresh(revision, f)
    UI.lastRefreshRevision = revision
    UI.lastRefreshSection = UI.section
    UI.lastRefreshFilter, UI.lastRefreshKey = UI.filter, UI.selected
    UI.lastSearch = F.Deals.search and F.Deals.search.key
    local s = F.db.settings
    UI.lastScope, UI.lastLocale = F.Engine.scope(), F.Locale.current
    UI.lastTextSize, UI.lastCompact = s.textSize, s.compactRows
    UI.lastWidth, UI.lastScale = f:GetWidth(), f:GetEffectiveScale()
    UI.lastMoney, UI.lastAccent = s.moneyStyle, s.accent
    UI.lastSort, UI.lastDescending = UI.dealSort, UI.dealDescending
    UI.lastRoute, UI.lastSettings = F.db.ui and F.db.ui.section, s
    UI.lastBid, UI.lastShop = UI.myBidSelected, UI.shopSelected
    UI.lastBidSearch = UI.myBidSearch and UI.myBidSearch:GetText()
    UI.lastWallet = F.Engine.wallet()
    local t = UI.section == "mybids" and UI.myBidTable or UI.section == "shop" and UI.shopTable
    UI.lastTable, UI.lastOrder, UI.lastReverse = t, t and t.sortIndex, t and t.descending
end

function UI.refresh()
    UI.preparing.job = nil -- the page is drawn now, with or without the prices it was waiting for
    local phase = F.Log.dev() and F.Log.uiStart()
    local revision = F.Engine.version
    F.DealAll.nextRound() -- the deal counts are worked out again (UI.dealCount)
    F.Engine.redrawAt = nil -- the pages drawn now ask again for the times they change (Engine.wakeAt)
    if UI.refreshHousePage then
        UI.refreshHousePage()
    end
    if UI.refreshSimple then
        UI.refreshSimple()
    end
    if UI.refreshMaterialPopup then
        UI.refreshMaterialPopup()
    end
    F.Log.uiTime("trading", phase, UI.section)
    local f = UI.frame
    if not f then
        return
    end
    -- IsVisible also counts the parents: the window keeps its own shown flag inside the auction
    -- house frame after the auction house closes, and a page nobody sees is not drawn (OnShow draws
    -- it when it comes back). Frames without a real IsVisible answer nil: IsShown is asked then.
    local visible = f.IsVisible and f:IsVisible()
    if visible == nil then
        visible = f:IsShown()
    end
    if not visible then
        return
    end
    F.Engine.urgent, F.Engine.dirty, F.Engine.controlsDue = false, false, false
    F.Log.phase("paintPasses")
    phase = phase and F.Log.uiStart()
    if UI.section == "transfer" then
        UI.refreshTransfer()
    elseif UI.section == "deals" then
        UI.refreshDeals()
    elseif UI.section == "shop" then
        UI.refreshShop()
    elseif UI.section == "bids" then
        UI.refreshBids()
    elseif UI.section == "mybids" then
        UI.refreshMyBids()
    elseif UI.section == "sell" then
        UI.refreshSell()
    elseif UI.section == "auctions" then
        UI.refreshAuctions()
    elseif UI.section == "undercuts" then
        UI.refreshUndercuts()
    elseif UI.section == "stats" then
        UI.refreshStats()
    elseif UI.section == "analytics" then
        UI.refreshAnalytics()
    elseif UI.section == "crafting" then
        UI.refreshCrafting()
    elseif UI.section == "levelling" then
        UI.refreshLevelling()
    elseif UI.section == "journal" then
        UI.refreshJournal()
    elseif UI.section == "advisor" then
        UI.refreshAdvisor()
    elseif UI.section == "farm" then
        UI.refreshFarm()
    elseif UI.section == "settings" then
        if UI.settingsTab == "display" then
            UI.standardAuctionButton:SetEnabled(UI.canShowStandardAuction())
        elseif UI.settingsTab == "keys" then
            UI.refreshKeys()
        elseif UI.settingsTab == "scan" then
            UI.refreshShare()
        elseif UI.settingsTab == "messages" then
            UI.refreshMessages()
        elseif UI.settingsTab == "developer" then
            UI.refreshDeveloper()
        end
    end
    UI.recountChips()
    UI.common.fitTables()
    F.Log.uiTime("page", phase, UI.section)
    -- Check all needs the current filter and sort, including the first time this page opens.
    phase = phase and F.Log.uiStart()
    refreshToolbar()
    F.Log.uiTime("toolbar", phase, UI.section)
    UI.common.recordRefresh(revision, f)
    return true
end

-- A background scan can change only the progress bar. Search starts and replies, a change
-- of selection and the expiry of a price still need the rows and their buttons.
local function unchanged()
    local E, s, f = F.Engine, F.db.settings, UI.frame
    local t = UI.section == "mybids" and UI.myBidTable or UI.section == "shop" and UI.shopTable
    return f
        and UI.lastRefreshRevision == E.version
        and UI.lastScope == E.scope()
        and UI.lastLocale == F.Locale.current
        and UI.lastSettings == s
        and UI.lastTextSize == s.textSize
        and UI.lastCompact == s.compactRows
        and UI.lastWidth == f:GetWidth()
        and UI.lastScale == f:GetEffectiveScale()
        and UI.lastMoney == s.moneyStyle
        and UI.lastAccent == s.accent
        and UI.lastSort == UI.dealSort
        and UI.lastDescending == UI.dealDescending
        and UI.lastRoute == (F.db.ui and F.db.ui.section)
        and UI.lastRefreshSection == UI.section
        and UI.lastRefreshFilter == UI.filter
        and UI.lastRefreshKey == UI.selected
        and UI.lastShop == UI.shopSelected
        and UI.lastBid == UI.myBidSelected
        and UI.lastBidSearch == (UI.myBidSearch and UI.myBidSearch:GetText())
        and UI.lastWallet == E.wallet()
        and UI.lastTable == t
        and UI.lastOrder == (t and t.sortIndex)
        and UI.lastReverse == (t and t.descending)
        and UI.lastSearch == (F.Deals.search and F.Deals.search.key)
        and not (E.controlsDue or E.lateDirty or E.urgent or E.redrawAt and E.clock() >= E.redrawAt)
        and not (F.Trade.op or F.Trade.run or UI.materialRun or F.Deals.batch and F.Deals.batch.active)
end

function UI.refreshDeferred()
    if unchanged() then
        F.Log.phase("timerPasses")
        UI.refreshTimers()
        return false
    end
    return UI.refresh()
end

-- Plan and My items price every item in the bags. Before a redraw that no click asked for, and before the menu
-- opens one of them, the items are priced UI.PREPARE_MS or UI.PREPARE_OPEN_MS a frame (Trade.prepareStep) while the
-- page on screen stays as it is. A change in between starts the prices over. After UI.PREPARE_WAIT seconds the next
-- change draws the page all the same, so a scan that changes something in every frame cannot hold it back.
UI.preparing = {} -- the redraw's own { job, since, done }; a menu click has one of its own
UI.PREPARE_MS, UI.PREPARE_OPEN_MS, UI.PREPARE_WAIT = 4, 10, 0.5

-- Which page an id of the menu opens, as Trade.prepareStart names it; nil for every other page.
function UI.preparePage(id)
    local section, view = id:match("^(%a+):?(.*)")
    if section == "sell" then
        return "sell"
    elseif section == "advisor" and (view ~= "" and view or UI.advisorView or "plan") == "plan" then
        return not F.Advisor.planKept() and "plan" or nil
    end
end

-- Prices items for `page`. True while the page has to wait; else `wait.done` holds the prices for it, if any.
function UI.prepare(wait, page, ms)
    local job, now = wait.job, GetTime()
    wait.job, wait.done = nil, nil -- an error below leaves the page to price everything itself
    if not page or F.Trade.busy() or F.Trade.op or F.Trade.run then
        return false
    end
    if not job then
        wait.since = now
    elseif not F.Trade.prepareFits(job, page) then
        if now - wait.since > UI.PREPARE_WAIT then
            return false
        end
        job = nil
    end
    job = job or F.Trade.prepareStart(page)
    -- After a long slice the page is drawn in the next frame, because the two together made the longest one.
    local began = debugprofilestop and debugprofilestop() or 0
    if F.Trade.prepareStep(job, ms) and (debugprofilestop and debugprofilestop() or 0) - began <= ms / 2 then
        wait.done = job.slice
        return false
    end
    wait.job = job
    return true
end

-- Core asks this before it redraws what changed (Engine.update).
function UI.prepareRedraw()
    local f = UI.frame
    local visible = f and f.IsVisible and f:IsVisible()
    if f and visible == nil then
        visible = f:IsShown()
    end
    local due = visible and (F.Engine.controlsDue or not unchanged())
    UI.prepare(UI.preparing, due and UI.preparePage(UI.section) or nil, UI.PREPARE_MS)
end

-- What counts time without an event (the scan cooldown on its button, a message running out, the
-- house pages), redrawn by Core every second while the page itself waits for a change.
function UI.refreshTimers()
    local phase = F.Log.dev() and F.Log.uiStart()
    if UI.refreshHousePage then
        UI.refreshHousePage()
    end
    if UI.refreshSimple then
        UI.refreshSimple(true)
    end
    local f = UI.frame
    local visible = f and f.IsVisible and f:IsVisible()
    if f and visible == nil then
        visible = f:IsShown()
    end
    if visible then
        refreshToolbar()
    end
    F.Log.uiTime("timers", phase, UI.section)
end

-- Deals in the game's Buy tab
-- Rows of the game's browse results get a green mark when the item has a deal now, or when its
-- lowest price is at or below what the sniper would check. Only reads what the game shows.
-- A row is marked when its price is at or below what can still hold a deal (the sniper's threshold:
-- vendor price, resale, shopping list, disenchant), or, in the item list, when the item has a deal.
local function worthMarking(id, price, link)
    if not price or price <= 0 then
        return false
    end
    local key = F.AH.keyFor(id, link)
    if not key and F.AH.kindOf(id) ~= "gear" then
        key = U.key(F.AH.kindOf(id) or "item", id)
    end
    local limit = key and F.Sniper.threshold(key, id, F.Data.market(F.db, F.Engine.scope()).history)
    return limit ~= nil and price <= limit
end

-- The game's lists: browse results (one row per item), the auctions of an item, the price tiers of
-- a commodity.
local BUY_LISTS = {
    { "BrowseResultsFrame", false },
    { "ItemBuyFrame", true },
    { "CommoditiesBuyFrame", true },
}

-- The game's row -> its mark texture. Kept here from the first line that uses it: highlightBrowse
-- runs from the update loop before this section is read.
local marks = setmetatable({}, { __mode = "k" })

function UI.highlightBrowse()
    if not AuctionHouseFrame or not F.db then
        return
    end
    -- Off: the game's rows are not looked at at all. The marks of the rows seen before the switch
    -- were turned off are hidden here, once (hideMarks empties the table), and not twice a second.
    if not F.db.settings.highlight then
        if next(marks) then
            UI.hideMarks()
        end
        return
    end
    -- Forever Flip's page stands over the Buy tab, which the game still counts as shown: nobody sees
    -- its rows, and walking them took 8 ms twice a second.
    if F.Engine.screen().covers then
        return
    end
    for _, spec in ipairs(BUY_LISTS) do
        local frame = rawget(AuctionHouseFrame, spec[1])
        local list = type(frame) == "table" and rawget(frame, "ItemList")
        local box = type(list) == "table" and rawget(list, "ScrollBox")
        if type(box) == "table" and frame:IsShown() then
            UI.markRows(box, spec[2], frame, list)
        end
    end
end

-- The marks in the game's Buy tab must leave its code untouched: the game blames an addon for any
-- protected action (a purchase) whose code read a value the addon wrote or made. Calling the list's
-- own Lua methods (ForEachFrame, GetElementData, GetItemID) or writing a field into its rows did
-- both, and the player buying in the Buy tab sees "Forever Flip has been blocked from an action
-- only available to the Blizzard UI". So the rows come from the game's own method
-- ScrollBox:GetFrames() (the view's list; the widget is not a Lua table, so not ScrollTarget),
-- their data is only read (rawget), and the marks are kept here (in `marks`, above highlightBrowse).

-- Walk the rows of a shared ScrollBox. It is a frame of the client, not a Lua table: a field read
-- with rawget returns nothing, so it is only asked for its own method (tests pass plain tables).
local function eachRow(box, fn)
    local get = rawget(box, "GetFrames")
    if type(get) ~= "function" then
        return
    end
    local ok, frames = pcall(get, box)
    if not ok or type(frames) ~= "table" then
        return
    end
    for _, row in ipairs(frames) do
        fn(row)
    end
end

-- `button.rowData` and `button.elementData`, as the game's own row code reads them (the shared ScrollBox
-- view stores the element data where the frames it made keep their data).
local function rowData(row)
    local data = rawget(row, "rowData")
    if type(data) ~= "table" then
        data = rawget(row, "elementData")
    end
    return data
end

-- The mark of a row of the game's Buy tab (tests and the off switch).
function UI.markOf(row)
    return marks[row]
end

function UI.hideMarks()
    for row, mark in pairs(marks) do
        mark:Hide()
        marks[row] = nil
    end
end

-- The item, price and link of a row; no item for a row of the player's own auctions.
local function rowItem(row, frame, list)
    local data = rowData(row)
    if type(data) ~= "table" or data.containsOwnerItem or (data.numOwnerItems or 0) >= (data.quantity or 1) then
        return nil
    end
    local key = rawget(data, "itemKey")
    local id = type(key) == "table" and rawget(key, "itemID") or rawget(data, "itemID")
    if not id and frame then
        local itemKey = rawget(frame, "itemKey")
        id = type(itemKey) == "table" and rawget(itemKey, "itemID") or rawget(frame, "itemID")
    end
    -- A commodity's price tiers carry no item: the game keeps its ID on the list
    -- (AuctionHouseCommoditiesListMixin:SetItemID), not on the buy frame around it.
    if not id and type(list) == "table" then
        id = rawget(list, "itemID")
    end
    return id, data.minPrice or data.buyoutAmount or data.unitPrice, data.itemLink
end

-- The items of the rows on screen that have a deal. The deals are walked once for all the rows: a
-- walk for each row took 8 ms of the game's time twice a second with 4,500 deals.
local function listedItems(box, frame, list)
    local items = {}
    eachRow(box, function(row)
        local id = rowItem(row, frame, list)
        if id then
            items[id] = false
        end
    end)
    if next(items) then
        for _, d in ipairs(F.Deals.list) do
            if items[d.id] == false then
                items[d.id] = true
            end
        end
    end
    return items
end

function UI.markRows(box, perRow, frame, list)
    local on = F.db.settings.highlight
    local listed = on and not perRow and listedItems(box, frame, list)
    eachRow(box, function(row)
        local id, price, link = rowItem(row, frame, list)
        local mark = marks[row]
        if not mark and not on then
            return
        end
        -- One look at the price per row: the sniper's market history costs too much to ask twice a
        -- second for the same row.
        local deal = on and id and (listed and listed[id] or worthMarking(id, price, link))
        if not mark and deal then
            mark = row:CreateTexture(nil, "OVERLAY")
            marks[row] = mark
            mark:SetColorTexture(0.25, 1, 0.25, 0.9)
            mark:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
            mark:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
            mark:SetWidth(4)
        end
        if mark then
            mark:SetShown(not not deal)
        end
    end)
end

-- Price history window
-- Auctionator contributes to the same 14-day reference as the tooltip. The
-- display range can be longer, using the full history rings for the chart.
local HISTORY_DAYS = F.Scan.DAYS
local theme = UI.theme
-- UITheme.lua is a file 3.4 did not have: half-loaded, this one still loads and the restart message shows.
local rgb = theme and theme.rgb or {}
local HISTORY_WIDTH, HISTORY_HEIGHT = 700.6, 618.1
local BOOK_ROWS, BOOK_WIDTH, ROW_HEIGHT = 16, 235.3, 22.9
local BOOK_TOP, BAR_ROOM = 65.8, 18 -- the first price, and the room its scrollbar takes
-- The cards of the window: the room round them, between them, and the width of the left ones.
local CARD, CARD_WIDTH, INNER = UI.DIALOG_PAD, 428.5, 11.4
local REFERENCE, PRICES = 258.1, 274

local function historyLabel(parent, font, align)
    local label = parent:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(font)
    label:SetJustifyH(align or "LEFT")
    label:SetWordWrap(false)
    return label
end

local function divider(parent, y, inset, color)
    local c = color or rgb.line
    local rule = theme.rect(parent, "BORDER", 0, c)
    rule:SetPoint("TOPLEFT", parent, "TOPLEFT", inset or 1, -y)
    rule:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -(inset or 1), -y)
    rule:SetHeight(1)
    return rule
end

local function referenceLines(key, h, now, imported)
    if imported then
        return { theme.code.word .. L("Auctionator median low") .. "|r  " .. U.money(imported.reference) }
    end
    local lines = { theme.code.word .. L("Market reference (14 days)") .. "|r" }
    if UI.staleData(now) ~= nil then
        lines[#lines + 1] = UI.C.warn .. L("data out of date, not shown") .. "|r"
    else
        for _, row in ipairs(UI.referenceRows(UI.referenceFor(key, h, now))) do
            local ink = row.r == 1 and UI.C.warn or row.g == 1 and UI.C.good or theme.code.muted
            lines[#lines + 1] = ink .. row.left .. (row.right ~= "" and ": |r" .. row.right or "|r")
        end
    end
    return lines
end

-- The whole reference, for the hover of the window's first card: { label, value, ink } a row (ink: a
-- colour code for a row that is a statement with no figure). The caption row of referenceLines is
-- left out.
local function referenceFacts(key, h, now, imported)
    local facts = {}
    if imported then
        facts[1] = { L("Auctionator median low"), U.money(imported.reference) }
        return facts
    end
    if UI.staleData(now) ~= nil then
        facts[1] = { L("data out of date, not shown"), "", UI.C.warn }
        return facts
    end
    local notes = {}
    for _, row in ipairs(UI.referenceRows(UI.referenceFor(key, h, now))) do
        local ink = row.r == 1 and UI.C.warn or row.g == 1 and UI.C.good or nil
        if row.right ~= "" then
            facts[#facts + 1] = { row.left, row.right, ink }
        else
            -- A statement: after the figures, the longest (the external source) last.
            notes[#notes + 1] = { row.left, "", ink or theme.code.muted }
        end
    end
    table.sort(notes, function(a, b)
        return #a[1] < #b[1]
    end)
    local post = UI.postTimeText(h, now)
    local label = L("Best time to post")
    if post:sub(1, #label + 2) == label .. ": " then
        facts[#facts + 1] = { label, post:sub(#label + 3), theme.code.word }
    end
    for _, n in ipairs(notes) do
        facts[#facts + 1] = n
    end
    return facts
end

-- Keep the text helper available to integrations that render the reference outside the popup.
function UI.referenceText(key, h, now)
    return table.concat(referenceLines(key, h, now), "\n")
end
local TIME_PARTS = { "12 AM - 6 AM", "6 AM - 12 PM", "12 PM - 6 PM", "6 PM - 12 AM" }

-- The part of the day to post at. It names no gain: the parts it picked stood 2% over the others.
function UI.postTimeText(h, now)
    local best, flat = F.Market.postTime(h, now)
    local label = L("Best time to post") .. ": "
    if not best then
        return label .. (flat and L("No clear pattern") or L("not enough scans at different times yet"))
    end
    local line = label .. (best.part and L(TIME_PARTS[best.part]) or L("Any time"))
    if best.preliminary then
        return line .. " • " .. L("Site estimate")
    end
    if best.listed then
        local change = string.format("%+d%%", UI.pct(best.listed - 1))
        line = line .. ", " .. string.format(L("listed %s"), change)
    end
    return line
end

-- Price, units at that price and cumulative units share the same columns across all levels.
local function createBook(w)
    local book = CreateFrame("Frame", nil, w)
    book:SetPoint("TOPRIGHT", w, "TOPRIGHT", -CARD, -UI.DIALOG_TOP)
    book:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -CARD, CARD)
    book:SetWidth(BOOK_WIDTH)
    theme.panel(book, rgb.panel, rgb.line)
    local symbol = book:CreateTexture(nil, "ARTWORK")
    symbol.ff = true
    theme.asset(symbol, "icon-layers", 14.9, 15)
    symbol:SetVertexColor(rgb.word[1], rgb.word[2], rgb.word[3])
    symbol:SetPoint("LEFT", book, "TOPLEFT", INNER, -20.2)
    book.title = historyLabel(book, theme.heading("ForeverFlipCardHead", 10.1, rgb.word))
    book.title:SetPoint("LEFT", book, "TOPLEFT", 33.4, -20.2 + theme.TEXT_LIFT)
    book.title:SetPoint("RIGHT", book, "TOPRIGHT", -INNER, -20.2 + theme.TEXT_LIFT)
    book.title:SetText(theme.caps(L("Listed now, by price")))
    local band = theme.rect(book, "BACKGROUND", 0, rgb.panel2)
    band:SetPoint("TOPLEFT", book, "TOPLEFT", 1, -39.5)
    band:SetPoint("TOPRIGHT", book, "TOPRIGHT", -1, -39.5)
    band:SetHeight(26.3)
    -- The captions and rows: narrower while the scrollbar shows.
    local list = CreateFrame("Frame", nil, book)
    list:SetPoint("TOPLEFT", book, "TOPLEFT", 1, -39.5)
    list:SetHeight(BOOK_TOP - 39.5 + ROW_HEIGHT * BOOK_ROWS)
    local headFont = theme.heading("ForeverFlipBookHead", 9.7, rgb.word)
    local function column(caption, side, inset)
        local heading = historyLabel(book, headFont, side)
        heading:SetPoint(side, list, "TOP" .. side, inset, theme.TEXT_LIFT - 13.15)
        heading:SetText(theme.caps(L(caption)))
    end
    column("Price", "LEFT", INNER - 1)
    column("Qty", "RIGHT", 1 - 65.9)
    column("Total", "RIGHT", 1 - INNER)
    local foot = BOOK_TOP + ROW_HEIGHT * BOOK_ROWS
    divider(book, foot)
    local noteFont = theme.text("ForeverFlipBookNote", 10.5, rgb.muted)
    book.age = historyLabel(book, noteFont)
    book.age:SetPoint("LEFT", book, "TOPLEFT", INNER, -foot - 15 + theme.TEXT_LIFT)
    book.note = historyLabel(book, noteFont)
    book.note:SetPoint("TOPLEFT", book, "TOPLEFT", INNER, -foot - 24.8)
    book.note:SetWidth(BOOK_WIDTH - 2 * INNER)
    book.note:SetWordWrap(true)
    book.note:SetSpacing(2)
    book.empty = historyLabel(book, theme.bodyFont(), "CENTER")
    book.empty:SetPoint("CENTER", book, "CENTER", 0, 0)
    book.empty:SetWidth(BOOK_WIDTH - 36)
    book.empty:SetWordWrap(true)
    book.empty:SetText(L("Nothing listed in the data at hand."))
    book.rows = {}
    local levelFont = theme.text("ForeverFlipBookLevel", 10.5, rgb.white)
    for i = 1, BOOK_ROWS do
        local row = CreateFrame("Button", nil, book)
        row:SetHeight(ROW_HEIGHT)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, 39.5 - BOOK_TOP - (i - 1) * ROW_HEIGHT)
        row:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, 39.5 - BOOK_TOP - (i - 1) * ROW_HEIGHT)
        divider(row, 0, 0, rgb.rule)
        row.bar = theme.rect(row, "BACKGROUND", 0, rgb.accentSoft, 0.75)
        row.bar:SetPoint("LEFT", row, "LEFT", 0, 0)
        row.bar:SetHeight(ROW_HEIGHT - 4)
        theme.hoverWash(row)
        row.price = historyLabel(row, levelFont)
        row.price:SetPoint("LEFT", row, "LEFT", INNER - 1, theme.TEXT_LIFT)
        row.units = historyLabel(row, levelFont, "RIGHT")
        row.units:SetPoint("RIGHT", row, "RIGHT", 1 - 65.9, theme.TEXT_LIFT)
        row.units:SetWidth(42)
        row.price:SetPoint("RIGHT", row.units, "LEFT", -2, 0)
        row.total = historyLabel(row, levelFont, "RIGHT")
        row.total:SetPoint("RIGHT", row, "RIGHT", 1 - INNER, theme.TEXT_LIFT)
        row.total:SetWidth(50)
        row:SetScript("OnClick", function(self)
            local level = self.level
            if level and F.Shopping.add(w.key, level.unit, level.total, book.itemName) then
                F.Engine.notify(
                    string.format(L("On the shopping list: up to %d at %s each."), level.total, U.money(level.unit))
                )
            end
        end)
        book.rows[i] = row
    end
    local anchor = CreateFrame("Frame", nil, book)
    anchor:SetSize(1, 1)
    anchor:SetPoint("BOTTOMRIGHT", book, "TOPRIGHT", -20, -BOOK_TOP - 3)
    F.scrollBook(book, anchor, ROW_HEIGHT * BOOK_ROWS - 6, function(scrolls)
        local width = BOOK_WIDTH - 2 - (scrolls and BAR_ROOM or 0)
        list:SetWidth(width)
        for i, row in ipairs(book.rows) do
            local level = book.levels[book.offset + i]
            row.level = level
            row:SetShown(level ~= nil)
            if level then
                local color = F.fakeLevel(book, level) and rgb.red or rgb.white
                row.price:SetTextColor(color[1], color[2], color[3])
                row.price:SetText(U.tableMoney(level.unit))
                row.units:SetText(tostring(level.qty))
                row.total:SetText(tostring(level.total))
                row.bar:SetWidth(math.max(1, width * level.total / book.most))
            end
        end
    end)
    w.book = book
end

function UI.fillBook(w, key)
    if not rawget(w, "book") then
        createBook(w)
    end
    local book = w.book
    local at, listed = F.loadBook(book, key)
    book.scroll(book.offset)
    local any = #book.levels > 0
    book.empty:SetShown(not any)
    book.age:SetText(
        any and L("Last seen") .. " " .. UI.age(at) .. " • " .. string.format(L("%d listed"), listed) or ""
    )
    book.note:SetText(
        any and L("Click a price to add all units at or below it to your shopping list.") .. F.fakeNote(book) or ""
    )
end

-- Resolve only items the player looks at. A full catalogue import at login
-- would cost frames and would duplicate another addon's saved variables.
local imported = {}
local function auctionatorSeries(key, now)
    local entry, epoch = F.Compat.auctionatorPrices(U.parseKey(key), F.Engine.side(), F.Engine.hardcore())
    if not entry then
        return
    end
    local cached = imported[key]
    local today = math.floor((now - epoch) / 86400)
    local utc = math.floor(now / 86400)
    local lows = rawget(entry, "l")
    local low = type(lows) == "table" and rawget(lows, tostring(today))
    if cached and cached.entry == entry and cached.day == today and cached.utc == utc and cached.low == low then
        return cached.history
    end
    local ok, history = pcall(F.Data.auctionatorDays, entry, epoch, now, F.Scan.DAYS)
    if ok and history and history.reference then
        imported[key] = { entry = entry, day = today, utc = utc, low = low, history = history }
        return history
    end
end

local function inHistory(day, today)
    return U.finite(day) and day > today - HISTORY_DAYS and day <= today
end

local function recentQuote(q, today)
    return type(q) == "table" and (not U.finite(q.at) or inHistory(math.floor(q.at / 86400), today))
end

function UI.localHistory(key, h, now)
    if not key then
        return
    end
    -- Saved day records and rings can outlive every price in the displayed window.
    if h then
        local today = math.floor(now / 86400)
        if recentQuote(h.scan, today) or recentQuote(h.shared, today) then
            return
        end
        for _, day in ipairs(h.days or {}) do
            if inHistory(day.d, today) and (day.min or day.m) then
                return
            end
        end
        if
            h.mo and #F.Market.ringPoints(h.mo, today, HISTORY_DAYS) > 0
            or h.hr and #F.Market.ringPoints(h.hr, math.floor(now / 3600), F.Market.HOURS_KEPT) > 0
        then
            return
        end
    end
    local source = auctionatorSeries(key, now)
    if source and h and (h.mo or h.t or h.siteHours or h.sharedDays) then
        -- The month chart can still show earlier FF prices. Keep rings and
        -- time-of-day observations off the cached Auctionator series.
        return {
            days = source.days,
            reference = source.reference,
            source = source.source,
            hr = h.hr,
            mo = h.mo,
            siteHours = h.siteHours,
            sharedDays = h.sharedDays,
            fd = h.fd,
            siteSoldDays = h.siteSoldDays,
            siteSoldHours = h.siteSoldHours,
            localSoldDays = h.localSoldDays,
            t = h.t,
        }
    end
    return source
end

-- A first scan may create a quote with no daily records at all (rare items),
-- or just one day. Keep that quote and fill missing dates on the chart only
-- until FF can draw its own trend. Never mutate the saved or imported tables.
function UI.chartHistory(key, h, now)
    if not h then
        return UI.localHistory(key, h, now)
    end
    local today, byDay, count = math.floor(now / 86400), {}, 0
    local function remember(day)
        if inHistory(day.d, today) and not byDay[day.d] then
            byDay[day.d], count = day, count + 1
        end
    end
    for _, day in ipairs(h.days or {}) do
        if day.min or day.m then
            remember(day)
        end
    end
    if count > 1 then
        return h
    end
    local recorded = count
    for _, q in ipairs({ h.scan or false, h.shared or false }) do
        if q and U.finite(q.at) and (q.market or q.m or q.low or q.min) then
            remember({ d = math.floor(q.at / 86400), m = q.market or q.m or q.low or q.min, min = q.low or q.min })
        end
    end
    for _, point in ipairs(F.Market.ringPoints(h.mo, today, HISTORY_DAYS)) do
        remember({ d = point.d, m = point.v })
    end
    -- Two FF dates need no external lows. A scan or ring point that supplied
    -- the second date still has to reach the chart, even without Auctionator.
    local source = count < 2 and auctionatorSeries(key, now)
    if not source and count == recorded then
        return h
    end
    local display = {
        days = {},
        hr = h.hr,
        mo = h.mo,
        siteHours = h.siteHours,
        sharedDays = h.sharedDays,
        fd = h.fd,
        siteSoldDays = h.siteSoldDays,
        siteSoldHours = h.siteSoldHours,
        localSoldDays = h.localSoldDays,
        -- Preserve demand data when the display-only history is expanded with
        -- external lows. The Sales chart reads these fields as well as days.
        sales = h.sales,
        flow = h.flow,
        scan = h.scan,
        shared = h.shared,
        lots = h.lots,
        lotsAt = h.lotsAt,
        t = h.t,
        externalDays = {},
    }
    for _, day in ipairs(source and source.days or {}) do
        if not byDay[day.d] then
            display.externalDays[day.d] = true
            byDay[day.d] = day
        end
    end
    for d = today - HISTORY_DAYS + 1, today do
        if byDay[d] then
            display.days[#display.days + 1] = byDay[d]
        end
    end
    return display
end

local HOUSE_LABELS = { Alliance = "Alliance AH", Horde = "Horde AH", Neutral = "Neutral AH" }

-- The item's card: its name and house, the three figures of the last two weeks and the four facts of
-- the chart under it. Everything else that is known of the price is in the hover of the figures.
local function createReference(w)
    local card = CreateFrame("Frame", nil, w)
    card:SetPoint("TOPLEFT", w, "TOPLEFT", CARD, -UI.DIALOG_TOP)
    card:SetSize(CARD_WIDTH, REFERENCE)
    theme.panel(card, rgb.panel, rgb.line)
    w.house = historyLabel(card, theme.text("ForeverFlipDialogNote", 10.5, rgb.muted), "RIGHT")
    w.house:SetPoint("RIGHT", card, "TOPRIGHT", -INNER, -20.2 + theme.TEXT_LIFT)
    divider(card, 39.5, INNER, rgb.rule)
    w.factsCaption = historyLabel(card, theme.heading("ForeverFlipCardHead", 10.1, rgb.word))
    w.factsCaption:SetPoint("LEFT", card, "TOPLEFT", INNER, -56.9 + theme.TEXT_LIFT)
    w.factsCaption:SetText(theme.caps(L("Market reference (14 days)")))
    local labelFont = theme.text("ForeverFlipHistoryFactLabel", 11.4, rgb.soft)
    w.figures = {}
    for i = 1, 3 do
        local row = {}
        local mid = -(64.9 + (i - 0.5) * 27.2) + theme.TEXT_LIFT
        row.label = historyLabel(card, labelFont)
        local font = i == 3 and theme.strong("ForeverFlipInsightValue", 11.4, rgb.white)
            or theme.text("ForeverFlipHistoryFactValue", 11.4, rgb.white)
        row.value = historyLabel(card, font, "RIGHT")
        row.value:SetPoint("RIGHT", card, "TOPRIGHT", -INNER, mid)
        row.label:SetPoint("LEFT", card, "TOPLEFT", INNER, mid)
        row.label:SetPoint("RIGHT", row.value, "LEFT", -10, 0)
        divider(card, 64.9 + i * 27.2, INNER, rgb.rule)
        w.figures[i] = row
    end
    w.referenceText = ""
    w.reference = {
        GetText = function()
            return w.referenceText
        end,
    }
    function w.setFacts(facts)
        local plain = {}
        for _, f in ipairs(facts) do
            plain[#plain + 1] = f[1] .. (f[2] ~= "" and ": " .. f[2] or "")
        end
        w.fullFacts = facts
        w.referenceText = L("Market reference (14 days)") .. "\n" .. table.concat(plain, "\n")
    end
    local hit = CreateFrame("Button", nil, card)
    hit:SetPoint("TOPLEFT", 1, -40.5)
    hit:SetPoint("BOTTOMRIGHT", card, "TOPRIGHT", -1, -146.5)
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", function(self)
        if not GameTooltip or not rawget(w, "fullFacts") then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("Market reference (14 days)"), 1, 0.82, 0, 1, true)
        for _, f in ipairs(w.fullFacts) do
            local label = (f[3] or "") .. f[1] .. (f[3] and "|r" or "")
            if f[2] ~= "" then
                GameTooltip:AddDoubleLine(label, f[2], 0.8, 0.8, 0.8, 1, 1, 1)
            else
                GameTooltip:AddLine(label, 0.8, 0.8, 0.8, true)
            end
        end
        UI.tipShow(GameTooltip)
    end)
    hit:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    local facts = CreateFrame("Frame", nil, card)
    facts:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -146.6)
    facts:SetSize(CARD_WIDTH, 110.6)
    w.card, w.metrics = card, facts
end

-- The three figures of the card. A row with nothing to say keeps its name and a dash.
local function fillFigures(w, key, h, now, imported)
    local ref = UI.referenceFor(key, h, now)
    local stale = not imported and UI.staleData(now) ~= nil
    local cheapest, usual = nil, not stale and F.Market.usual(h) or nil
    local current = not stale and ref and ref.current
    if current and U.finite(current.price) then
        cheapest = U.money(current.price)
        -- Against the usual price of the line below, not the 14-day median: the card read -75% beside
        -- two equal prices.
        local change = usual and usual > 0 and current.price / usual - 1
        local share = change and UI.pct(math.abs(change)) or 0
        if share > 0 then
            local signed = (change < 0 and theme.minus() or "+") .. share .. "%"
            cheapest = cheapest .. " • " .. string.format(L("%s vs. usual"), signed)
        end
    end
    local sale = usual and F.Deals.rateOf(key, h, usual, now) or {}
    local rate = not stale and sale.known and UI.dailyCell(sale.perDay, sale, true) or nil
    -- The chart below counts what sold at any price, the rate only what sells at this one.
    local sold = rate and F.Market.soldADay(h, now)
    if sold and sold > (sale.perDay or 0) then
        rate = string.format(L("%s of ~%s sold a day"), rate, UI.perDay(sold))
    end
    local rows = {
        imported and { L("Auctionator median low"), U.money(imported.reference) }
            or { L("Cheapest in your last scan"), cheapest },
        { L("Usual price"), usual and U.money(usual) },
        { rate and string.format(L("Est./day at %s"), U.money(usual)) or L("Est./day"), rate },
    }
    if stale then
        rows[1] = { UI.sentence(L("data out of date, not shown")), "" }
    end
    for i, row in ipairs(w.figures) do
        row.label:SetText(rows[i][1])
        row.value:SetText(rows[i][2] or "—")
    end
end

local function createHistory()
    local w = UI.dialog("ForeverFlipHistory", HISTORY_WIDTH, HISTORY_HEIGHT, "Price history")
    F.moveHistory(w)
    createReference(w)
    -- The chart of the Deals page, with the item's name and the facts in the card over it.
    local view = UI.buildInsight(w, CARD, {
        height = PRICES,
        left = CARD,
        right = CARD_WIDTH + CARD - HISTORY_WIDTH,
        head = w.card,
        facts = w.metrics,
        factsHeight = 110.6,
        window = w,
    })
    view.name:SetPoint("RIGHT", w.house, "LEFT", -10, 0)
    w.view, w.icon, w.title, w.chart, w.ranges = view, view.icon, view.name, view.spark, {}
    for _, b in ipairs(view.ranges) do
        w.ranges[b.range] = b
    end
    return w
end

function UI.showHistory(key, link)
    local h = F.Data.market(F.db, F.Engine.scope()).history[key]
    local now = F.Engine.clock()
    local w = UI.historyFrame
    if not w then
        w = createHistory()
        UI.historyFrame = w
    end
    w.key, w.link = key, link
    local importedHistory = UI.localHistory(key, h, now)
    w.house:SetText(L(HOUSE_LABELS[F.Engine.side()] or ""))
    w.factsCaption:SetShown(not importedHistory)
    fillFigures(w, key, h, now, importedHistory)
    w.setFacts(referenceFacts(key, h, now, importedHistory))
    if importedHistory then
        w.referenceText = L("Auctionator median low") .. " " .. U.money(importedHistory.reference)
    end
    UI.fillBook(w, key)
    UI.common.showWindow(w)
    -- After the window is up: the chart takes its size from the screen.
    UI.fillInsight(w.view, { key = key, link = link, market = true }, h, now)
end

-- Shared with the Classic window (Classic.lua keeps UI.common).
UI.common.ownedWork = ownedWork
UI.common.quickWork = quickWork
