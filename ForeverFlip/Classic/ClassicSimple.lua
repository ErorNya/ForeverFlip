-- ForeverFlip v3.5.0-beta.1 (UI/UISimple.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- ForeverFlip's simple mode: a small window beside the auction house with the three everyday
    -- jobs (buy, sell, my auctions) and one big button for each, and the welcome page of the first
    -- opening. Expert mode is the ForeverFlip tab. The buttons do what the tab's buttons do (F.Trade,
    -- F.Deals); nothing is bought, posted or cancelled without a click. Its look is the game's own, as
    -- the tab's: the portrait window, red buttons, the auction house's list art.
    local UI = ForeverFlip.UI
    local S = UI.shared
    local F = S.F
    local U = S.U
    local L = S.L
    local MESSAGES = S.MESSAGES
    local icon = S.icon
    local nameOf = S.nameOf
    local button = S.button
    local inset = S.inset
    local text = S.text

    -- As tall as the auction house (800 x 538), so the two stand as one pair of windows.
    local WIDTH, HEIGHT, ROWS, ROW = 400, 538, 9, 36
    local GUTTER = 26 -- the scrollbar and its gap

    -- A button of the game's, that redraws the window after its click.
    local function action(parent, caption, width, onClick)
        return button(parent, caption, width, function(self)
            onClick(self)
            UI.refresh()
        end)
    end

    -- A movable window with the frame the auction house itself has: portrait, title, close button.
    local function window(name, width, height, title)
        local w = CreateFrame("Frame", name, UIParent, "PortraitFrameTemplate")
        UI.skin("portrait", w)
        w:SetSize(width, height)

        w:SetFrameStrata("HIGH")
        w:SetClampedToScreen(true)
        w:EnableMouse(true)
        w:SetMovable(true)
        w:RegisterForDrag("LeftButton")
        local portrait = rawget(w, "PortraitContainer")
        if portrait and portrait.portrait then
            UI.common.coin(portrait.portrait)
        end
        local bar = rawget(w, "TitleContainer")
        local caption = bar and bar.TitleText
        if not caption then
            caption = text(w, "GameFontNormal")
            caption:SetPoint("TOP", w, "TOP", 0, -5)
        end
        caption:SetText(title)
        -- Our own handler: the template's goes through the game's panel manager.
        w.close = rawget(w, "CloseButton") or button(w, "X", 24, function() end)
        w.close:SetScript("OnClick", function()
            w:Hide()
        end)
        w:SetScript("OnDragStart", w.StartMoving)
        w:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local x, y = self:GetLeft(), self:GetTop()
            if x and y and self.remember then
                F.db.settings[self.remember] = { x = x, y = y }
            end
        end)
        UI.skin("window", w)
        UI.padWindow(w)
        return w
    end
    S.window = window -- the Farm window of the open world is one of these

    -- The auction house's height and scale, whatever the player or another add-on made them.
    local function matchHouse(w)
        local house = AuctionHouseFrame
        if not house then
            return
        end
        local _, height = house:GetSize()
        if U.finite(height) and height >= HEIGHT then
            w:SetHeight(height)
        end
        local own = house.GetEffectiveScale and house:GetEffectiveScale()
        local root = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()
        if U.finite(own) and U.finite(root) and own > 0 and root > 0 then
            w:SetScale(own / root)
        end
    end

    local function place(w)
        matchHouse(w)
        local at = F.db.settings[w.remember]
        w:ClearAllPoints()
        if type(at) == "table" then
            w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", at.x, at.y)
        elseif AuctionHouseFrame then
            w:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 8, 0)
        else
            w:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
    end

    -- Modes -------------------------------------------------------------------------------------------
    function UI.simpleMode()
        return F.db.settings.mode ~= "expert"
    end

    -- Settings, Interface, Start in. A profile that never chose starts as it was left.
    function UI.startsExpert()
        local simple = F.db.settings.openSimple
        if simple == nil then
            return not UI.simpleMode()
        end
        return not simple
    end

    -- The game's own Buy tab, as if the player had clicked it: our tab gives way to it.
    local function showBuyTab()
        local house = AuctionHouseFrame
        local tab = house and rawget(house, "BuyTab")
        if tab and F.AH.isOpen() then
            -- Other addons hook the Buy tab's click: their error must not stop the switch.
            pcall(tab.Click, tab)
        end
    end

    -- "simple" opens the small window beside the game's Buy tab; "expert" the ForeverFlip tab.
    function UI.setMode(mode)
        F.db.settings.mode = mode == "expert" and "expert" or "simple"
        if UI.simpleMode() then
            if UI.common.releaseDealView then
                UI.common.releaseDealView()
            end
            showBuyTab()
            -- Away from the auction house the choice is only kept: the window comes with the house.
            if F.AH.isOpen() then
                UI.showSimple()
                -- Classic's Buy-tab switch can redraw the hidden Deals page once more. Release the
                -- page-only order after that redraw as well.
                if UI.common.releaseDealView then
                    UI.common.releaseDealView()
                end
            end
            return
        end
        if UI.simple then
            UI.simple:Hide()
        end
        if UI.common.releaseSimpleRows then
            UI.common.releaseSimpleRows()
        end
        if UI.common.releaseDealView then
            UI.common.releaseDealView()
        end
        if F.AH.isOpen() then
            UI.openFromButton()
        end
    end

    -- Welcome -----------------------------------------------------------------------------------------
    local STEPS = {
        { "INV_Misc_Spyglass_03", "1. Scan", "Forever Flip reads the whole auction house, once in 15 minutes." },
        { "INV_Misc_Coin_02", "2. Buy", "It lists lots cheaper than what they sell for. You check and buy." },
        { "INV_Misc_Bag_10", "3. Sell", "It prices your items and posts them, one click each." },
    }

    -- Its text is set while it is built, so each language has a window of its own, made when it is first
    -- asked for. `picked`: the language chosen in it, saved however the window closes.
    local welcomes, switching, opened, picked = {}, false, nil, nil
    local function welcomeClosed()
        if switching then
            return
        end
        local spoken = UI.common.settleLanguage(picked)
        picked = nil
        if spoken then
            UI.common.askReload(spoken)
        end
    end

    local speak
    local function buildWelcome()
        local w = window(
            "ForeverFlipWelcome" .. (next(welcomes) and F.Locale.current or ""),
            460,
            420,
            L("Welcome to Forever Flip")
        )
        w:SetFrameStrata("DIALOG")
        w:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        local page = inset(w, "auctionhouse-background-index")
        page:SetPoint("TOPLEFT", w, "TOPLEFT", 6, -64)
        page:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -6, 40)
        for i, step in ipairs(STEPS) do
            local y = -16 - (i - 1) * 60
            local picture = page:CreateTexture(nil, "ARTWORK")
            picture:SetTexture("Interface\\Icons\\" .. step[1])
            picture:SetSize(36, 36)
            picture:SetPoint("TOPLEFT", page, "TOPLEFT", 16, y)
            local head = text(page, "GameFontNormalLarge")
            head:SetPoint("TOPLEFT", page, "TOPLEFT", 64, y)
            head:SetText(L(step[2]))
            local body = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            body:SetJustifyH("LEFT")
            body:SetPoint("TOPLEFT", page, "TOPLEFT", 64, y - 20)
            body:SetPoint("RIGHT", page, "RIGHT", -14, 0)
            body:SetText(L(step[3]))
        end
        local promise = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        promise:SetPoint("TOPLEFT", page, "TOPLEFT", 16, -206)
        promise:SetPoint("RIGHT", page, "RIGHT", -16, 0)
        promise:SetJustifyH("LEFT")
        promise:SetText(
            L(
                "Nothing is bought, posted or cancelled without your click. Sales speed is learned from your own scans, so it fills in over the first days."
            )
        )
        local ask = text(page, "GameFontNormal")
        ask:SetPoint("BOTTOM", page, "BOTTOM", 0, 14)
        ask:SetText(L("How do you want to work? You can switch at any time."))
        -- A new profile starts in Simple, so the choice made here is also where the next visit starts.
        local function choose(mode)
            w:Hide()
            if F.db.settings.openSimple ~= nil then
                F.db.settings.openSimple = mode == "simple"
            end
            UI.setMode(mode)
            welcomeClosed()
        end
        w.simpleChoice = action(w, "Simple mode", 180, function()
            choose("simple")
        end)
        w.simpleChoice:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 8, 9)
        w.expertChoice = action(w, "Expert mode", 180, function()
            choose("expert")
        end)
        w.expertChoice:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -8, 9)
        w.languageButtons = {}
        for i, language in ipairs(UI.common.languages()) do
            local b = action(w, "", 90, function()
                speak(language[2])
            end)
            b:SetText(language[1])
            b:SetEnabled(language[2] ~= F.Locale.current)
            b:SetPoint("TOPRIGHT", w, "TOPRIGHT", i == 1 and -104 or -10, -32)
            w.languageButtons[language[2]] = b
        end
        w:HookScript("OnHide", welcomeClosed)
        return w
    end

    local function openWelcome()
        local language, old = F.Locale.current, UI.welcomeFrame
        welcomes[language] = welcomes[language] or buildWelcome()
        UI.welcomeFrame = welcomes[language]
        if old and old ~= UI.welcomeFrame then
            switching = true
            old:Hide()
            switching = false
        end
        UI.common.showWindow(UI.welcomeFrame)
    end

    function speak(language)
        picked = language ~= opened and language or nil
        UI.common.previewLanguage(language)
        openWelcome()
    end

    function UI.showWelcome()
        opened = UI.common.savedLanguage()
        openWelcome()
    end

    -- The auction house opened (UI.attach): the welcome the first time, else the window of the mode.
    function UI.auctionHouseShown()
        if not F.db.introSeen then
            F.db.introSeen = true
            UI.showWelcome()
            return
        end
        local s = F.db.settings
        s.mode = UI.startsExpert() and "expert" or "simple"
        if UI.simpleMode() then
            UI.showSimple()
        elseif s.startTab ~= "buy" and UI.tab then
            -- The house picks its Buy tab while it opens: ours is chosen once that is done.
            local function open()
                if F.AH.isOpen() and not UI.simpleMode() then
                    if s.openPage then
                        UI.show(s.openPage)
                    end
                    UI.openFromButton()
                end
            end
            if C_Timer and C_Timer.After then
                C_Timer.After(0, open)
            else
                open()
            end
        end
    end

    function UI.auctionHouseClosed()
        UI.common.stopTabChecks()
        if UI.common.releaseDealView then
            UI.common.releaseDealView()
        else
            UI.common.releaseDealReaders()
        end
        UI.common.clearMaterialRun()
        if UI.simple then
            UI.simple:Hide()
        end
        if UI.common.releaseSimpleRows then
            UI.common.releaseSimpleRows()
        end
        if UI.welcomeFrame then
            UI.welcomeFrame:Hide()
        end
    end

    -- The simple window --------------------------------------------------------------------------------
    local state = { tab = "buy", offset = 0 }
    UI.simpleState = state

    local function dealRows(tick)
        -- DealAll applies the same Buying filters as Expert's All page.  Formatting
        -- is deferred to the visible rows in refreshRows so a large scan does not
        -- create one table and several strings for every hidden deal.
        return UI.common.simpleDeals(tick)
    end

    local function sellRows(list)
        local out, counts = {}, F.Trade.bagCounts()
        for _, item in ipairs(list) do
            -- What a click posts at; without a fresh price the Sell page's estimate, marked "~".
            local price = F.Trade.clickPrice(item)
            local quote = not price and F.Trade.quote(item.key, item.id)
            local guess = quote and U.finite(quote.post) and quote.post > 0 and "~ " .. U.money(quote.post)
            out[#out + 1] = {
                key = item.key,
                link = item.link,
                detail = string.format(L("%d in your bags"), counts[item.key] or 0),
                value = price and U.money(price) or guess or L("price not checked"),
                good = price ~= nil,
            }
        end
        return out
    end

    local function auctionRows()
        local out = {}
        for _, a in ipairs(F.Trade.owned or {}) do
            local word, listedFirst = UI.common.ownedWord(a)
            out[#out + 1] = {
                key = a.key or ("i:" .. a.id),
                sold = a.sold,
                link = a.link,
                detail = string.format(L("%d at %s each"), a.qty, U.money(a.price or 0)),
                value = L(word),
                good = listedFirst,
            }
        end
        return out
    end

    local TABS = {
        {
            id = "buy",
            label = "Buy",
            amount = "Profit",
            rows = dealRows,
            empty = "No deals yet. Scan the auction house.",
        },
        {
            id = "sell",
            label = "Sell",
            amount = "Price each",
            empty = "Nothing in your bags to post.",
        },
        {
            id = "auctions",
            label = "My auctions",
            amount = "Status",
            rows = auctionRows,
            empty = "You have no auctions.",
        },
        { id = "farm", label = "Farm", new = true },
    }

    local tabOf, select_, readSellPrices, bindTab = UI.common.simpleControls(TABS, state)

    local function say(why)
        if why then
            F.Engine.notify(why)
        end
    end

    local function primary()
        if state.tab == "farm" then
            UI.simple.farm.press()
            return
        end
        if state.tab == "buy" then
            if state.selected then
                UI.buyDeal(state.selected, "all")
            end
        elseif state.tab == "sell" then
            local approve = rawget(UI.simple, "approve")
            local _, why = F.Trade.postAll(true, approve or nil)
            say(why)
        else
            local _, why = F.Trade.cancelNextUndercut()
            say(why)
        end
    end

    local function secondary()
        UI.common.checkSimple(state)
    end

    -- A tab with the art of the tab's menu entries, laid out as the game's category buttons: the button
    -- is 21 high, its plate 32 (the art has an empty strip below), the selection and highlight 21. A
    -- plate stretched over the button drew the caption low and the selection below the other tabs.
    local function tabButton(parent, caption, font)
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(90, 21)
        local function art(layer, atlas, high, out)
            local t = b:CreateTexture(nil, layer)
            t:SetAtlas(atlas)
            t:SetHeight(high)
            t:SetPoint("TOPLEFT", b, "TOPLEFT", -out, 0)
            t:SetPoint("TOPRIGHT", b, "TOPRIGHT", out, 0)
            return t
        end
        art("BACKGROUND", "auctionhouse-nav-button", 32, 2)
        b.selected = art("ARTWORK", "auctionhouse-nav-button-select", 21, 0)
        b.selected:SetBlendMode("ADD")
        art("HIGHLIGHT", "auctionhouse-nav-button-highlight", 21, 0)
        b.label = text(b, font or "GameFontNormal")
        b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.label:SetText(caption)
        return b
    end
    S.tabButton = tabButton

    -- Shift-click, as on the game's own items: into the chat line while one is typed, else the item's
    -- name goes into the auction house's search box and the Buy tab searches for it.
    local function lookUp(key, link)
        local item = U.parseKey(key)
        local itemLink = link or (item and select(2, U.itemInfo(item.id)))
        if F.Compat.typingChat() then
            if itemLink then
                F.Compat.insertLink(itemLink)
            end
            return
        end
        local name = U.linkName(itemLink) or (item and U.itemInfo(item.id))
        if not name or not F.AH.isOpen() then
            return
        end
        showBuyTab()
        local bar = AuctionHouseFrame and rawget(AuctionHouseFrame, "SearchBar")
        local box = bar and rawget(bar, "SearchBox")
        if box then
            box:SetText(name)
        end
        F.AH.playerBrowse(name)
    end
    UI.common.lookUp = lookUp

    local function createRow(page, i)
        local r = CreateFrame("Button", nil, page)
        r:SetSize(WIDTH - 20 - GUTTER, ROW)
        r:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -50 - (i - 1) * ROW)
        local function art(layer, atlas)
            local t = r:CreateTexture(nil, layer)
            t:SetAtlas(atlas)
            UI.common.rowWash(t, r, GUTTER)
            return t
        end
        if i % 2 == 0 then
            art("BACKGROUND", "auctionhouse-rowstripe-1")
        end
        art("HIGHLIGHT", "auctionhouse-ui-row-highlight"):SetBlendMode("ADD")
        r.mark = r:CreateTexture(nil, "ARTWORK")
        UI.common.classicSelection(r.mark, r, GUTTER)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(28, 28)
        r.icon:SetPoint("LEFT", r, "LEFT", 6, 0)
        r.value = text(r, "GameFontHighlight")
        r.value:SetPoint("RIGHT", r, "RIGHT", -8, 0)
        r.value:SetJustifyH("RIGHT")
        r.name = text(r, "GameFontHighlight")
        r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 44, -4)
        r.name:SetPoint("RIGHT", r.value, "LEFT", -8, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r.detail = text(r, "GameFontDisableSmall")
        r.detail:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 44, 4)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.keepRow = r -- takes the click that keeps an item (Engine.keepRow)
        r:SetScript("OnClick", function(self, mouse)
            F.Engine.input()
            if F.Engine.keepRow(self, mouse) or F.historyClick(self, mouse) then
                return
            end
            if self.key and IsModifiedClick and IsModifiedClick("CHATLINK") then
                lookUp(self.key, self.link)
                return
            end
            select_(self.key)
            UI.refresh()
        end)
        r:SetScript("OnEnter", function(self)
            if self.key then
                UI.showTooltip(self, self.key, self.link)
            end
        end)
        r:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        return r
    end

    -- The Farm tab (UI.common.farmSheet): as many of the same rows as fit over its figures, the place under the name.
    local FARM_ROWS = 6
    local function farmList(area, sheet)
        local rows, offset, shown = {}, 0, nil
        local function wheel(_, delta)
            offset = offset - delta
            UI.refresh()
        end
        local top = CreateFrame("Frame", nil, area)
        top:SetPoint("TOPLEFT")
        top:SetSize(WIDTH - 20 - GUTTER, 1)
        local bar = UI.scrollBar(area, top, FARM_ROWS * ROW, function(to)
            offset = to
            UI.refresh()
        end, wheel)
        sheet.wheel = wheel
        for i = 1, FARM_ROWS do
            local r = createRow(area, i)
            r.keepRow = nil
            r:SetPoint("TOPLEFT", area, "TOPLEFT", 0, -(i - 1) * ROW)
            r.place = r.detail
            r.detail = text(r, "GameFontHighlightSmall")
            r.value:ClearAllPoints()
            r.value:SetPoint("TOPRIGHT", r, "TOPRIGHT", -8, -4)
            r.detail:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -8, 4)
            r.place:SetPoint("RIGHT", r.detail, "LEFT", -8, 0)
            r.place:SetJustifyH("LEFT")
            r.place:SetWordWrap(false)
            r:SetScript("OnClick", function(self)
                F.Engine.input()
                F.FarmView.choose(shown.view, self.id)
                UI.refresh()
            end)
            rows[i] = r
        end
        local empty = area:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        empty:SetPoint("LEFT", 30, 20)
        empty:SetPoint("RIGHT", -30, 20)
        sheet.rows, sheet.empty = rows, empty
        return function(content)
            if not shown or shown.view ~= content.view then
                offset = 0
            end
            shown = content
            local list = content.rows
            offset = math.max(0, math.min(offset, #list - FARM_ROWS))
            for i, r in ipairs(rows) do
                local e = list[i + offset]
                r:SetShown(e ~= nil)
                r.key = e and e.key or nil
                if e then
                    UI.common.farm.shortRow(r, e, content.on)
                    r.name:SetText(e.name .. (r.units ~= "" and " " .. UI.C.good .. r.units .. "|r" or ""))
                end
            end
            bar.update(offset, #list, FARM_ROWS)
            empty:SetText(content.empty or "")
            empty:SetShown(#list == 0)
        end
    end

    local function createFarm(w, panel)
        local frame = CreateFrame("Frame", nil, panel)
        local height = HEIGHT - 88 - 40 - 38
        frame:SetPoint("TOPLEFT", 4, -33)
        frame:SetSize(WIDTH - 20, height)
        frame:Hide()
        local sheet = UI.common.farm.sheet(UI.common.farm.classicKit({
            frame = frame,
            width = WIDTH - 20,
            height = height,
            views = { "all", "gather", "vendors", "map", "run", "runs" },
            tab = 21,
            under = 40,
            facts = 23,
            say = 34,
            line = 22,
            gap = 3,
            short = true,
            list = farmList,
            sell = function()
                state.tab, state.offset = "sell", 0
                UI.refresh()
            end,
            setMain = function(spec)
                w.main:SetText(spec and spec.label or L("Start run"))
                w.main:SetEnabled(spec ~= nil and not spec.off)
            end,
        }))
        return sheet
    end

    local function refreshFarm(w)
        w.say:SetText(L("Pick what to farm."))
        w.sub:SetText(UI.houseName())
        UI.common.refreshProgress(w)
        w.scan:SetText(UI.common.scanCaption())
        w.scan:SetEnabled(UI.scanReady())
        for _, t in ipairs(TABS) do
            w.tabs[t.id].selected:SetShown(t.id == "farm")
        end
        w.main.gate(nil)
        w.farm.refresh()
    end

    local function progressBar(w)
        local back = CreateFrame("Frame", nil, w)
        back:SetPoint("TOPLEFT", w, "TOPLEFT", 8, -64)
        back:SetPoint("TOPRIGHT", w, "TOPRIGHT", -8, -64)
        back:SetHeight(20)
        local shade = back:CreateTexture(nil, "BACKGROUND")
        shade:SetAllPoints()
        shade:SetColorTexture(0, 0, 0, 0.6)
        local bar = CreateFrame("StatusBar", nil, back)
        bar:SetPoint("TOPLEFT", back, "TOPLEFT", 2, -2)
        bar:SetPoint("BOTTOMRIGHT", back, "BOTTOMRIGHT", -2, 2)
        bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        bar:SetStatusBarColor(0.8, 0.6, 0.05)
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
        bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bar.text:SetPoint("LEFT", bar, "LEFT", 6, 0)
        bar.text:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
        bar.text:SetWordWrap(false)
        return bar
    end

    -- The game takes one post for each press of a button or key, never several. A notch of the wheel
    -- over the button counts as a press, so while the mouse is there rolling posts item after item. The
    -- binding is a temporary one of our own frame: nothing in the player's key bindings changes.
    local function wheelPost(w)
        local press = CreateFrame("Button", "ForeverFlipWheelPost", w)
        press:RegisterForClicks("AnyDown")
        press:SetScript("OnClick", function()
            -- A turn of the wheel posts within the limits only: Approve once takes a click of its own.
            if not rawget(w, "approve") then
                w.main:Click()
            end
        end)
        local function fighting()
            return InCombatLockdown and InCombatLockdown()
        end
        function w.holdWheel()
            if state.tab ~= "sell" or fighting() or not SetOverrideBindingClick then
                return
            end
            w:EnableMouseWheel(false) -- or the window would take the wheel to scroll its list
            for _, key in ipairs({ "MOUSEWHEELUP", "MOUSEWHEELDOWN" }) do
                SetOverrideBindingClick(press, true, key, "ForeverFlipWheelPost", "LeftButton")
            end
            if GameTooltip then
                GameTooltip:SetOwner(w.main, "ANCHOR_TOP")
                local approve = rawget(w, "approve")
                local wheel = L("Roll the mouse wheel here: one item is posted per notch.")
                GameTooltip:SetText(approve and approve.text or wheel, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end
        function w.releaseWheel()
            w:EnableMouseWheel(true)
            if ClearOverrideBindings and not fighting() then
                ClearOverrideBindings(press)
            end
            if GameTooltip then
                GameTooltip:Hide()
            end
        end
        -- Bindings cannot be cleared once combat locks them: this event comes just before.
        press:SetScript("OnEvent", function()
            w.releaseWheel()
        end)
        press:RegisterEvent("PLAYER_REGEN_DISABLED")
        w.wheelPress = press
    end

    local function createSimple()
        local w = window("ForeverFlipSimple", WIDTH, HEIGHT, "Forever Flip")
        w.remember = "simpleAt"
        w.scan = action(w, "Full scan", 150, function()
            UI.scanClick()
        end)
        w.scan:SetPoint("TOPRIGHT", w, "TOPRIGHT", -8, -32)
        UI.tip(w.scan, "Full scan", UI.common.scanHint, "ANCHOR_BOTTOM")
        w.say = text(w, "GameFontNormal")
        w.say:SetPoint("TOPLEFT", w, "TOPLEFT", 66, -30)
        w.say:SetPoint("RIGHT", w.scan, "LEFT", -6, 0)
        w.say:SetJustifyH("LEFT")
        w.say:SetWordWrap(false)
        w.sub = text(w, "GameFontHighlightSmall")
        w.sub:SetPoint("TOPLEFT", w, "TOPLEFT", 66, -46)
        w.sub:SetPoint("RIGHT", w.scan, "LEFT", -6, 0)
        w.sub:SetJustifyH("LEFT")
        w.sub:SetWordWrap(false)

        w.progress = progressBar(w)

        local panel = inset(w, "auctionhouse-background-index")
        panel:SetPoint("TOPLEFT", w, "TOPLEFT", 6, -88)
        panel:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -6, 40)
        w.tabs = {}
        -- My auctions is twice as long as Buy: each tab takes the room its words need.
        local bar, list = CreateFrame("Frame", nil, panel), {}
        bar:SetPoint("TOPLEFT", 4, -8)
        bar:SetSize(WIDTH - 20, 21)
        for i, t in ipairs(TABS) do
            local b = tabButton(panel, L(t.label))
            bindTab(b, t.id, i)
            if t.new then
                UI.common.newPlate(b, true)
                UI.common.newTip(b)
            end
            w.tabs[t.id], list[i] = b, b
        end
        UI.common.farm.spread(list, bar, 0, 0, WIDTH - 20, 2, 16)
        local page = CreateFrame("Frame", nil, panel)
        page:SetAllPoints(panel)
        w.list = page
        local header = CreateFrame("Frame", nil, page)
        header:SetSize(WIDTH - 20 - GUTTER, 16)
        header:SetPoint("TOPLEFT", page, "TOPLEFT", 4, -34)
        w.column = text(header, "GameFontNormalSmall")
        w.column:SetPoint("LEFT", header, "LEFT", 6, 0)
        w.amount = text(header, "GameFontNormalSmall")
        w.amount:SetPoint("RIGHT", header, "RIGHT", -8, 0)
        local function wheel(_, delta)
            state.offset = math.max(0, state.offset - delta)
            UI.refresh()
        end
        w.bar = UI.scrollBar(page, header, ROWS * ROW, function(offset)
            state.offset = offset
            UI.refresh()
        end, wheel)
        w.rows = {}
        for i = 1, ROWS do
            w.rows[i] = createRow(page, i)
        end
        w:EnableMouseWheel(true)
        w:SetScript("OnMouseWheel", function(_, delta)
            if state.tab == "farm" then
                w.farm.wheel(w, delta)
            else
                wheel(w, delta)
            end
        end)
        w.empty = page:CreateFontString(nil, "OVERLAY", "GameFontDisableLarge")
        w.empty:SetPoint("LEFT", page, "LEFT", 30, 20)
        w.empty:SetPoint("RIGHT", page, "RIGHT", -30, 20)
        w.message = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        w.message:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 10, 8)
        w.message:SetPoint("RIGHT", page, "RIGHT", -10, 0)
        w.message:SetJustifyH("CENTER")

        w.expert = action(w, "Expert mode", 110, function()
            UI.setMode("expert")
        end)
        w.expert:SetPoint("BOTTOMLEFT", w, "BOTTOMLEFT", 8, 9)
        w.main = action(w, "Buy", 150, primary)
        w.main:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -8, 9)
        w.second = action(w, "Check all", 116, secondary)
        w.second:SetPoint("RIGHT", w.main, "LEFT", -4, 0)
        w.farm = createFarm(w, panel)
        wheelPost(w)
        UI.common.gatePost(w.main)
        -- The button is greyed while a post is on its way: the wheel must still be held and released.
        if w.main.SetMotionScriptsWhileDisabled then
            w.main:SetMotionScriptsWhileDisabled(true)
        end
        w.main:SetScript("OnEnter", function()
            w.holdWheel()
            if state.tab == "buy" and state.selected then
                state.hover = state.selected
                F.Trade.prepareBuy(state.selected, "all")
            end
        end)
        w.main:SetScript("OnLeave", function()
            w.releaseWheel()
            state.hover = nil
        end)
        w:SetScript("OnHide", function()
            w.releaseWheel()
            state.hover, state.asked = nil, nil
            if UI.common.releaseSimpleRows then
                UI.common.releaseSimpleRows()
            else
                state.visible = nil
            end
            select_(nil)
        end)
        UI.simple = w
        return w
    end

    function UI.showSimple()
        local w = UI.simple or createSimple()
        place(w)
        UI.common.showWindow(w)
        UI.refresh()
    end

    local function advice(rows)
        local last = F.Scan.last
        if F.Scan.busy() then
            return L("Scanning the auction house...")
        elseif not last then
            return L("Start with a full scan.")
        elseif rows == 0 then
            -- With deals waiting for a check the list itself says to press Check all.
            return not state.visible[1] and L("Nothing to do here right now.") or ""
        elseif state.tab == "buy" then
            return state.selected and L("Press Buy when it is ready.") or L("Pick a deal below.")
        elseif state.tab == "sell" then
            return L("One item per click or wheel notch.")
        end
        return L("Each click cancels one undercut auction.")
    end

    local refreshProgress = UI.common.refreshProgress

    local function refreshRows(w, rows)
        state.offset = math.max(0, math.min(state.offset, #rows - ROWS))
        local found = false
        for _, e in ipairs(rows) do
            found = found or e.key == state.selected
        end
        if state.selected and not found then
            select_(nil)
        end
        for i, r in ipairs(w.rows) do
            local e = rows[i + state.offset]
            if e then
                local item = U.parseKey(e.key)
                r.key, r.link = e.key, e.link
                r.icon:SetTexture(icon(item.id))
                r.name:SetText((nameOf(e.key, e.link):gsub("|h%[(.-)%]|h", "|h%1|h")))
                local detail = e.detail
                local value = e.value
                local good = e.good
                if state.tab == "buy" then
                    detail = string.format(L("Buy %d for %s"), e.qty or 1, U.money(e.cost or 0))
                    value = U.finite(e.profit) and "+" .. U.money(e.profit) or ""
                    good = true
                end
                r.detail:SetText(detail)
                r.value:SetText((good and UI.C.good or UI.C.gold) .. value .. "|r")
                r.mark:SetShown(e.key == state.selected)
                r:Show()
            else
                r.key, r.link = nil, nil
                r:Hide()
            end
        end
        w.bar.update(state.offset, #rows, ROWS)
        w.column:SetText(
            #rows > ROWS
                    and string.format(
                        "%s " .. UI.C.dim .. "(%d-%d / %d)|r",
                        L("Item"),
                        state.offset + 1,
                        state.offset + ROWS,
                        #rows
                    )
                or L("Item")
        )
    end

    local function refreshActions(w, list)
        local stop = F.Deals.stoppingWork()
        w.second:SetText(L(stop and "Stop" or "Check all"))
        w.second:SetEnabled(
            stop and true
                or #state.visible > 0 and F.AH.isOpen() and not F.Trade.busy() and not F.Scan.blocking() and true
                or false
        )
        if state.tab ~= "sell" then
            w.main.gate(nil)
        end
        if state.tab == "buy" then
            local caption, ready = UI.buyState(state.selected and F.Deals.forPurchase(state.selected, "all"))
            w.main:SetText(caption)
            w.main:SetEnabled(ready)
        elseif state.tab == "sell" then
            local posts = UI.common.nextPosts(w.approve, list)
            w.main:SetText(
                w.approve and L("Approve once")
                    or posts and string.format(L("Post next (%d)"), #list)
                    or L("Check prices, then post")
            )
            w.main.gate((w.approve or #list > 0) and not F.Trade.posting, posts)
        else
            local n = #F.Trade.undercutList()
            w.main:SetText(string.format(L("Cancel undercut (%d)"), n))
            w.main:SetEnabled(n > 0)
        end
    end

    -- A page of Farm in this window (UI.common.farm.openAt). False while the window is not the one in use.
    function UI.common.openSimpleFarm(view)
        local w = UI.simple
        if not (w and w:IsShown()) then
            return false
        end
        state.tab, state.offset, w.farm.view = "farm", 0, view
        UI.refresh()
        return true
    end

    function UI.refreshSimple(tick)
        local w = UI.simple
        if not (w and w:IsShown()) then
            return
        end
        local farming = state.tab == "farm"
        w.farm.frame:SetShown(farming)
        w.list:SetShown(not farming)
        w.second:SetShown(not farming)
        if farming then
            state.visible, state.deals, w.approve = {}, nil, false
            refreshFarm(w)
            return
        end
        -- The Sell tab's items, read from the bags once for the whole refresh.
        local list, kept
        if state.tab == "sell" then
            list, kept = F.Trade.toPostAll(true)
        end
        w.approve = list and UI.common.approvePost(list, kept) or false
        -- Items only the selling limits keep back stand after the others: Approve once posts them.
        local all = list
        if list and kept[1] then
            all = {}
            for _, part in ipairs({ list, kept }) do
                for _, item in ipairs(part) do
                    all[#all + 1] = item
                end
            end
        end
        readSellPrices(all)
        local tab = tabOf(state.tab)
        if tab.id ~= "buy" then
            state.deals = nil
        end
        local rows, buying
        if all then
            rows = sellRows(all)
        else
            rows, buying = tab.rows(tick)
        end
        -- The rows of My auctions carry a key made for their icon and name, so Check all reads the auctions.
        state.visible = UI.common.simpleKeys(tab.id == "auctions" and F.Trade.owned or rows, buying and buying.unready)
        w.say:SetText(advice(#rows))
        w.sub:SetText(UI.houseName())
        refreshProgress(w)
        w.scan:SetText(UI.common.scanCaption())
        w.scan:SetEnabled(UI.scanReady())
        for _, t in ipairs(TABS) do
            w.tabs[t.id].selected:SetShown(t.id == state.tab)
        end
        refreshRows(w, rows)
        w.amount:SetText(L(tab.amount))
        w.empty:SetText(UI.common.simpleEmptyText(tab, buying))
        w.empty:SetShown(#rows == 0)
        local message = F.Engine.message
        if message and F.Engine.clock() - (F.Engine.messageAt or 0) < 20 then
            w.message:SetText(L(MESSAGES[message] or message))
        else
            w.message:SetText("")
        end

        refreshActions(w, list)
    end
end)
