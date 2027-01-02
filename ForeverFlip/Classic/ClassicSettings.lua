-- ForeverFlip v3.5.0-beta.1 (UI/UISettings.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- ForeverFlip window: Settings pages.
    -- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
    -- earlier UI files come through UI.shared.
    local UI = ForeverFlip.UI
    local S = UI.shared
    local F = S.F
    local L = S.L
    local text = S.text
    local button = S.button
    local editbox = S.editbox
    local hint = S.hint
    local R = F.Rules
    local Form = UI.common.form -- the settings, drafts, profiles and package both windows share

    -- Settings page ------------------------------------------------------------------------------------
    -- The pages and the names of Modern's Settings, in the game's own frame art: a gold heading with a
    -- thin line under it per section, white labels, boxes and buttons on the right edge of the column.
    -- What a number is taken of is in its tooltip, because two columns leave no room under the name.
    local COL = { 12, 326 }
    local WIDTH = 296
    local ROW, CHECK, HEAD = 26, 24, 24

    -- A section heading at (x, y); `width` nil spans to the right edge of the page.
    local function heading(p, label, x, y, width)
        local t = text(p, "GameFontNormal")
        t:SetPoint("TOPLEFT", p, "TOPLEFT", x, y)
        t:SetText(L(label))
        local line = p:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 0.82, 0, 0.25)
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", p, "TOPLEFT", x, y - 16)
        if width then
            line:SetWidth(width)
        else
            line:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, y - 16)
        end
        return t
    end

    -- A row's faint stripe, as the auction house's lists have.
    local function stripe(p, y, height)
        local t = p:CreateTexture(nil, "BACKGROUND")
        t:SetAtlas("auctionhouse-rowstripe-1")
        t:SetPoint("TOPLEFT", p, "TOPLEFT", 6, y)
        t:SetPoint("TOPRIGHT", p, "TOPRIGHT", -6, y)
        t:SetHeight(height)
        return t
    end

    -- A check box with a one-line label; the setting's long text is its tooltip.
    local function checkRow(p, x, y, label, body, checked, onClick)
        local box = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
        UI.skin("check", box)
        box:SetSize(26, 26)
        box:SetPoint("TOPLEFT", p, "TOPLEFT", x - 4, y)
        box:SetChecked(checked)
        box:SetScript("OnClick", function(self, ...)
            return F.Log.action("check " .. tostring(label) .. " " .. tostring(self:GetChecked()), onClick, self, ...)
        end)
        local t = text(p, "GameFontHighlight")
        t:SetPoint("LEFT", box, "RIGHT", 2, 1)
        t:SetWordWrap(false)
        t:SetText(L(label))
        box.label = t
        if body then
            hint(box, label, body)
        end
        return box
    end

    -- A column of sections from the top of the page; every call moves `y` down by what it drew.
    local function column(p, side, top, width)
        local c = { x = COL[side], y = top or -6 }
        width = width or WIDTH
        function c.heading(label)
            c.section = label
            c.y = c.y - (c.used and 6 or 0)
            local t = heading(p, label, c.x, c.y, width)
            c.y, c.used = c.y - HEAD, true
            return t
        end
        function c.label(label)
            local t = text(p, "GameFontHighlight")
            t:SetPoint("LEFT", p, "TOPLEFT", c.x + 2, c.y - 10)
            t:SetWordWrap(false)
            t:SetJustifyH("LEFT")
            t:SetText(L(label))
            return t, UI.common.settingRow(p, t, label, nil, c.section)
        end
        -- Moves on to the next row and returns the y of the one it leaves.
        function c.next(step)
            local y = c.y
            c.y = y - (step or ROW)
            return y
        end
        function c.check(label, body, checked, onClick, step)
            local box = checkRow(p, c.x + 2, c.y, label, body, checked, onClick)
            box.label:SetWidth(width - 30)
            box.label:SetJustifyH("LEFT")
            UI.common.settingRow(p, box.label, label, nil, c.section).body = body
            c.next(step or CHECK)
            return box
        end
        -- A switch of one saved setting, by its key; its words are Form.SWITCHES unless given here.
        function c.switch(key, label, body, step)
            local words = Form.SWITCHES[key]
            if words then
                label, body = words[1], L(words[2]) .. ".\n\n" .. Form.body(key, L(words[3]))
            end
            local box = c.check(label, body, UI.optionChecked(key), function(self)
                UI.optionSet(key, self:GetChecked() and true or false)
                self:SetChecked(UI.optionChecked(key))
                UI.refresh()
            end, step)
            box.label:SetText(box.label:GetText() .. Form.exclusive(key))
            box.setting = key
            p.optionBoxes[#p.optionBoxes + 1] = box
            return box
        end
        -- A number: its unit, percent or exact, and the box.
        function c.field(key, route)
            local name, found = c.label(R.FIELDS[key].label)
            name:SetText(name:GetText() .. Form.exclusive(key))
            found.body = Form.HELP[key]
            local y = c.next()
            local e = editbox(p, 62)
            e:SetPoint("TOPRIGHT", p, "TOPLEFT", c.x + width, y)
            e:SetJustifyH("RIGHT")
            Form.add(e, key, route)
            local units = Form.unitButtons(e, function(caption, w, onClick)
                local b = button(p, caption, w, onClick)
                b:SetHeight(20)
                -- The unit in use is the disabled one, as with every choice of this window, and
                -- still says so on hover.
                b:SetMotionScriptsWhileDisabled(true)
                return b
            end, function(b, on)
                b:SetEnabled(not on)
            end)
            units.exact:SetPoint("RIGHT", e, "LEFT", -8, 0)
            units.percent:SetPoint("RIGHT", units.exact, "LEFT", -2, 0)
            name:SetPoint("RIGHT", units.percent, "LEFT", -6, 0)
            function e.mark(wrong)
                e:SetTextColor(1, wrong and 0.38 or 1, wrong and 0.38 or 1)
                name:SetTextColor(1, wrong and 0.38 or 1, wrong and 0.38 or 1)
            end
            e.paintUnit()
            return e
        end
        function c.fields(name, route)
            for _, key in ipairs(Form.FIELDS[name]) do
                c.field(key, route)
            end
        end
        -- Buttons laid out from the right edge: { label, width, onClick }, in reading order.
        function c.buttons(label, list)
            local name = label and c.label(label)
            local y = c.next()
            local made, right = {}, nil
            for i = #list, 1, -1 do
                local b = button(p, list[i][1], list[i][2], list[i][3])
                b:SetHeight(22)
                if right then
                    b:SetPoint("RIGHT", right, "LEFT", -3, 0)
                else
                    b:SetPoint("TOPRIGHT", p, "TOPLEFT", c.x + width, y)
                end
                made[i], right = b, b
                if not name then
                    UI.common.settingRow(p, b, list[i][1], nil, c.section)
                end
            end
            if name then
                name:SetPoint("RIGHT", right, "LEFT", -6, 0)
            end
            return made
        end
        return c
    end

    -- The pages in menu order (UI.GROUPS has the same ids as settings:<id>).
    UI.SETTING_PAGES = {
        "presets",
        "general",
        "checks",
        "safety",
        "scan",
        "messages",
        "display",
        "tooltips",
        "farm",
        "keys",
        "data",
    }

    -- The window at 110% leaves the pages less room than they are drawn for, so they undo the part
    -- above 100%: nothing leaves the window and the text keeps its size.
    function UI.fitSettings()
        local scale = math.min(1, 1 / UI.windowScale())
        for _, frame in pairs(UI.settingFrames or {}) do
            frame:SetScale(scale)
        end
        if UI.settingsBar then
            UI.settingsBar:SetScale(scale)
        end
    end

    function UI.createSettings(p)
        UI.settingFrames = {}
        for _, id in ipairs(UI.SETTING_PAGES) do
            local frame = CreateFrame("Frame", nil, p)
            frame:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
            frame:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
            frame.optionBoxes = {}
            frame:SetScript("OnShow", function()
                UI.refreshGeneralSettings()
            end)
            UI.settingFrames[id] = frame
        end
        local pages = UI.settingFrames
        UI.createSettingsBar(p)
        UI.createPresetSettings(pages.presets)
        UI.createBuyingSettings(pages.general)
        UI.createCheckSettings(pages.checks)
        UI.createSellingSettings(pages.safety)
        UI.createScanSettings(pages.scan)
        UI.createMessageSettings(pages.messages)
        UI.createDisplaySettings(pages.display)
        UI.createTooltipSettings(pages.tooltips)
        UI.createFarmSettings(pages.farm)
        UI.createKeySettings(pages.keys)
        UI.createDataSettings(pages.data)
        UI.fitSettings()
        UI.loadSettings()
        UI.setSettingsFrame("presets")
    end

    -- Save and Discard for the numbers of every page, and the actions of a profile at the right.
    function UI.createSettingsBar(p)
        local bar = CreateFrame("Frame", nil, p)
        UI.settingsBar = bar
        bar:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
        bar:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
        bar:SetHeight(34)
        local line = bar:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 0.82, 0, 0.25)
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, 0)
        line:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, 0)
        UI.saveButton = button(bar, "Save", 80, UI.saveSettings)
        UI.saveButton:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 6)
        UI.discardButton = button(bar, "Discard", 80, UI.discardChanges)
        UI.discardButton:SetPoint("LEFT", UI.saveButton, "RIGHT", 4, 0)
        hint(UI.discardButton, "Discard", "Discard unsaved numbers on all Settings pages.")
        -- Off while no box was changed; the hover says why, so it works on the disabled button too.
        UI.saveButton:SetMotionScriptsWhileDisabled(true)
        UI.discardButton:SetMotionScriptsWhileDisabled(true)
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
                GameTooltip:Show()
            end
        end)
        UI.saveButton:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        UI.useMineButton = button(bar, "Use mine", 84, UI.useMyProfile)
        UI.useMineButton:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -8, 6)
        hint(UI.useMineButton, "Use mine", "Restores the limits, units and switches saved as My profile.")
        UI.rememberButton = button(bar, "Remember", 84, UI.rememberProfile)
        UI.rememberButton:SetPoint("RIGHT", UI.useMineButton, "LEFT", -4, 0)
        hint(
            UI.rememberButton,
            "Remember",
            "Saves the current limits, units and switches of Profile, Buying, Deal checks and Selling as My profile."
        )
        UI.whyButton = button(bar, "Why these values", 118, function()
            UI.showWhy()
        end)
        UI.whyButton:SetPoint("RIGHT", UI.rememberButton, "LEFT", -4, 0)
        hint(
            UI.whyButton,
            "Why these values",
            "What the profile in use sets, which of it was measured and how deals are worked out. Right-click a profile to read about that one."
        )
        UI.draftLabel = text(bar, "GameFontHighlightSmall")
        UI.draftLabel:SetPoint("LEFT", UI.discardButton, "RIGHT", 8, 0)
        UI.draftLabel:SetJustifyH("LEFT")
        UI.draftLabel:SetWordWrap(false)
    end

    -- Pages with numbers always show the bar; another page shows it while something typed waits.
    local EDIT_PAGES = {
        presets = true,
        general = true,
        checks = true,
        safety = true,
        scan = true,
        messages = true,
    }

    function UI.updateSave()
        if not UI.settingsBar then
            return
        end
        local status, count = Form.status()
        UI.saveButton:SetEnabled(count > 0)
        UI.discardButton:SetEnabled(count > 0)
        UI.rememberButton:SetEnabled(count == 0)
        UI.useMineButton:SetEnabled(UI.personalProfile() ~= nil)
        UI.draftLabel:SetText(status)
        if UI.settingsTab then
            UI.settingsBar:SetShown(EDIT_PAGES[UI.settingsTab] or count > 0)
        end
    end

    -- Which Settings page shows (UI.SETTING_PAGES); UI.show calls it for settings:<page>.
    function UI.setSettingsFrame(id)
        if not UI.settingFrames or not UI.settingFrames[id] then
            id = "general"
        end
        UI.settingsTab = id
        for key, frame in pairs(UI.settingFrames or {}) do
            if key ~= id then
                frame:Hide()
            end
        end
        local profile = id == "presets"
        for _, b in ipairs({ UI.whyButton, UI.rememberButton, UI.useMineButton }) do
            b:SetShown(profile)
        end
        UI.draftLabel:SetPoint(
            "RIGHT",
            profile and UI.whyButton or UI.settingsBar,
            profile and "LEFT" or "RIGHT",
            -8,
            0
        )
        UI.settingFrames[id]:Show()
        UI.updateSave()
    end

    -- Shown again, or the settings changed as a whole: every switch and every box nobody has typed in
    -- shows the saved value, and the duration buttons the current one.
    function UI.refreshGeneralSettings()
        if not UI.settingFrames then
            return -- changed from another page before Settings was opened
        end
        for _, frame in pairs(UI.settingFrames) do
            for _, box in ipairs(frame.optionBoxes) do
                box:SetChecked(UI.optionChecked(box.setting))
            end
        end
        UI.refreshStrategySwitches()
        for _, b in ipairs(UI.settingDurations or {}) do
            b:SetText(L(UI.durationLabel(b.value)))
            b:SetEnabled(F.db.settings.duration ~= b.value)
        end
        for _, b in ipairs(UI.settingBidTimes) do
            b:SetEnabled(F.db.settings.bidTime ~= b.value)
        end
        UI.refreshMessages()
        if UI.syncDisplay then
            UI.syncDisplay()
        end
        UI.refreshPreset()
        Form.refresh()
    end

    function UI.createPresetSettings(p)
        heading(p, "Choose a trading profile", 12, -6)
        UI.profileStatus = text(p, "GameFontHighlightSmall")
        UI.profileStatus:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -8)
        UI.profileStatus:SetJustifyH("RIGHT")
        UI.presetButtons = {}
        for i, name in ipairs(UI.PRESET_ORDER) do
            local spec, x = Form.PRESETS[name], 12 + (i - 1) * 124
            local b = button(p, UI.PRESET_LABELS[name], 118, nil)
            b:SetPoint("TOPLEFT", p, "TOPLEFT", x, -30)
            if b.RegisterForClicks then
                b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            end
            b:SetScript("OnClick", function(_, mouse)
                F.Engine.input()
                if mouse == "RightButton" then
                    UI.showWhy(name)
                else
                    UI.applyPreset(name)
                end
            end)
            UI.tip(b, UI.PRESET_LABELS[name], UI.presetTip(name))
            local about = text(p, "GameFontHighlightSmall")
            about:SetPoint("TOPLEFT", p, "TOPLEFT", x + 2, -56)
            about:SetSize(116, 64)
            about:SetJustifyH("LEFT")
            about:SetJustifyV("TOP")
            local tone = name == "allDeals" and UI.C.bad or UI.C.soft
            about:SetText(tone .. L(spec.about) .. "|r\n" .. Form.presetSummary(name):gsub(" • ", "\n"))
            -- The tick says which profile is in use without the colour.
            b.tick = p:CreateTexture(nil, "OVERLAY")
            b.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            b.tick:SetSize(20, 20)
            b.tick:SetPoint("LEFT", b, "LEFT", 2, 0)
            UI["presetPage_" .. name] = b
            UI.presetButtons[name] = b
        end
        function UI.refreshPreset()
            local current = UI.currentPreset()
            UI.profileStatus:SetText(string.format(L("Active • %s"), L(UI.PRESET_LABELS[current] or "Custom")))
            for name, b in pairs(UI.presetButtons) do
                b.selected = name == current
                b.tick:SetShown(b.selected)
                if b.LockHighlight then
                    b[b.selected and "LockHighlight" or "UnlockHighlight"](b)
                end
            end
        end
        local route = "settings:presets"
        local left, right = column(p, 1, -122), column(p, 2, -122)
        for _, card in ipairs({
            { "Every deal", "every" },
            { "Resale limits", "resale" },
            { "Trade alerts", "alerts" },
        }) do
            left.heading(card[1])
            left.fields(card[2], route)
        end
        right.heading("Spending limits")
        right.fields("spending", route)
        right.heading("Vendor limits")
        right.fields("vendor", route)
    end

    function UI.createBuyingSettings(p)
        local route = "settings"
        local left, right = column(p, 1), column(p, 2)
        left.heading("Filters for Deals")
        left.switch("allReadyOnly")
        left.switch("allHideWeak")
        left.fields("filters", route)
        left.heading("Checks and buying")
        UI.profileLimitsBox = left.switch("profileLimits")
        left.switch("reviewLeads")
        left.heading("Market reset")
        left.fields("reset", route)
        left.heading("Purchase limits")
        left.fields("purchase", route)
        right.heading("Strategies in All")
        UI.strategyCount = text(p, "GameFontHighlightSmall")
        UI.strategyCount:SetPoint("TOPRIGHT", p, "TOPLEFT", COL[2] + WIDTH, -8)
        UI.strategySwitches = {}
        -- Two to a row, so the kinds of items fit under them.
        local pair = { column(p, 2, right.y, 146), column(p, 2, right.y, 146) }
        pair[2].x = COL[2] + 150
        pair[1].section, pair[2].section = right.section, right.section
        for i, strategy in ipairs(R.STRATEGIES) do
            local key = strategy[1]
            UI.strategySwitches[key] = pair[(i - 1) % 2 + 1].check(strategy[2], Form.STRATEGY_TIP, true, function(self)
                F.db.settings[key] = self:GetChecked() and true or false
                UI.refreshStrategySwitches()
                UI.refresh()
            end)
        end
        right.y = pair[1].y
        right.heading("Kinds of items")
        for _, key in ipairs(Form.SNIPER_KINDS) do
            right.switch(key)
        end
        right.heading("Vendor safeguards")
        right.fields("safeguards", route)
    end

    function UI.refreshStrategySwitches()
        for key, b in pairs(UI.strategySwitches) do
            b:SetChecked(F.db.settings[key] ~= false)
        end
        UI.strategyCount:SetText(Form.strategyCount())
    end

    -- What a found offer must pass (Market.CHECKS), by strategy in the order of the Deals tabs.
    function UI.createCheckSettings(p)
        local route = "settings:checks"
        local left, right = column(p, 1), column(p, 2)
        local function switches(c, ...)
            for i = 1, select("#", ...) do
                c.switch((select(i, ...)))
            end
        end
        left.heading("Resale checks")
        left.fields("resaleChecks", route)
        switches(left, "resaleSeenOnly", "resaleNeedsData", "skipNeverSold")
        left.heading("Gold and stock")
        switches(left, "hideOverGold", "countHeld", "lowerUnsold", "carryLimit")
        left.heading("Other strategies")
        left.fields("otherChecks", route)
        switches(left, "disenchantKnown")
        right.heading("Market reset checks")
        right.fields("resetChecks", route)
        switches(right, "resetNeedsGain")
        right.heading("Highest price")
        switches(right, "capUsual", "capPaid", "capGap", "capSources")
        right.heading("Bid checks")
        local times = {}
        for i, item in ipairs(Form.BID_TIMES) do
            times[i] = {
                item[1],
                48,
                function()
                    Form.setBidTime(item[2])
                end,
            }
        end
        UI.settingBidTimes = right.buttons(Form.BID_TIME[1], times)
        for i, b in ipairs(UI.settingBidTimes) do
            b.value = Form.BID_TIMES[i][2]
            hint(b, Form.BID_TIME[1], Form.BID_TIME[3])
        end
        right.fields("bidChecks", route)
    end

    function UI.createSellingSettings(p)
        local route = "settings:safety"
        local left, right = column(p, 1), column(p, 2)
        left.heading("Price protection")
        left.fields("price", route)
        left.switch("belowMin")
        left.heading("My auctions")
        left.fields("listings", route)
        left.switch("flagStale")
        -- The duration of new posts, the same setting as the Duration buttons of the Selling page.
        local periods = {}
        for i, period in ipairs({ 1, 2, 3, 0 }) do
            periods[i] = {
                UI.durationLabel(period),
                i == 4 and 50 or 34,
                function()
                    UI.common.setDuration(period)
                    UI.refreshGeneralSettings()
                    UI.refresh()
                end,
            }
        end
        UI.settingDurations = left.buttons("Auction duration, h", periods)
        for i, period in ipairs({ 1, 2, 3, 0 }) do
            UI.settingDurations[i].value = period
            hint(
                UI.settingDurations[i],
                "Auction duration, h",
                "How long new posts stay up. Best picks it from the item's sales. The Selling page has the same buttons."
            )
        end
        left.heading("Market limits")
        left.fields("market", route)
        left.switch("adaptivePrice")
        right.heading("Inventory reserve")
        right.fields("reserve", route)
        right.heading("Undercuts")
        right.fields("undercuts", route)
        right.switch("matchPrice")
        right.switch("matchLowest")
        right.switch("skipOwn")
        right.heading("Visibility")
        right.switch("sellHideNoHistory")
        right.switch("sellHideBelowFloor")
    end

    -- Scans, what runs between them, and sharing their history with other players.
    function UI.createScanSettings(p)
        local left, right = column(p, 1), column(p, 2)
        left.heading("Scanning")
        UI.sniperBox = left.switch("sniper")
        left.switch("learnBrowsing")
        left.switch("readOtherScans")
        left.fields("scan", "settings:scan")
        left.heading("Background work")
        left.switch("backgroundSearch")
        left.heading("Saved deals")
        left.switch("clearDeals")
        left.label("Keep for (minutes)")
        local minutes = editbox(p, 62)
        minutes:SetPoint("TOPRIGHT", p, "TOPLEFT", left.x + 270, left.next())
        Form.dealMinutes(minutes)
        left.switch("clearDealsOnQuit")
        left.switch("clearDealsOnSwitch")
        right.heading("Scan sharing")
        UI.shareCommunity = right.buttons(nil, { { "Send my scan to the community", 286, UI.common.sendScan } })[1]
        UI.shareCommunity:SetMotionScriptsWhileDisabled(true)
        UI.tip(UI.shareCommunity, "Send my scan to the community", Form.communityHint, "ANCHOR_TOP")
        right.switch("shareReceive")
        right.switch("shareChannel")

        local send = right.heading("Send my price history")
        -- What is sent, in the heading's tooltip instead of a paragraph on the page.
        local about = CreateFrame("Frame", nil, p)
        about:SetAllPoints(send)
        hint(
            about,
            "Send my price history",
            "What is shared is your price history of the last 7 days (every full scan of those days, by day: cheapest and usual price, units listed and seen sold) and the prices of your last scan. Received history fills the other player's days and sales data and gives a fresh usual price when theirs is older. It never creates deals by itself, and the other player needs Forever Flip too."
        )
        local to = right.buttons("Send to", {
            {
                "Server",
                72,
                function()
                    Form.sendScan("CHANNEL")
                end,
            },
            {
                "Guild",
                68,
                function()
                    Form.sendScan("GUILD")
                end,
            },
            {
                "Group",
                68,
                function()
                    Form.sendScan((IsInRaid and IsInRaid()) and "RAID" or "PARTY")
                end,
            },
        })
        UI.shareServer, UI.shareGuild, UI.shareGroup = to[1], to[2], to[3]
        local name = right.buttons("Player:", {
            {
                "Send",
                80,
                function()
                    Form.sendScan("WHISPER", UI.shareName:GetText())
                end,
            },
        })
        UI.shareWhisper = name[1]
        UI.shareName = editbox(p, 110)
        UI.shareName:SetPoint("RIGHT", UI.shareWhisper, "LEFT", -8, 0)
        local textButtons = right.buttons(nil, {
            {
                "Export as text",
                140,
                UI.exportScan,
            },
            {
                "Import text",
                140,
                UI.importScan,
            },
        })
        UI.shareExport, UI.shareImport = textButtons[1], textButtons[2]
        right.heading("Sniper and quick scan")
        right.fields("sniper", "settings:scan")
        local below = math.min(left.y, right.y)
        heading(p, "Sync status", 12, below)
        UI.shareStatusPage, UI.shareTop = p, below - HEAD
        UI.shareLines = {}
        p:SetScript("OnShow", function()
            UI.refreshGeneralSettings()
            UI.refreshShare()
        end)
    end

    -- The status as a table of two columns: a gold name and its facts beside it on one line. The
    -- tooltip has the facts one under the other for a line too long for the page.
    local SHARE_LINE, SHARE_LABEL = 18, 116
    local function shareLine(n)
        local row = UI.shareLines[n]
        if row then
            return row
        end
        local p = UI.shareStatusPage
        local y = UI.shareTop - (n - 1) * SHARE_LINE
        row = {}
        row.band = p:CreateTexture(nil, "BACKGROUND")
        row.band:SetColorTexture(1, 1, 1, 0.04)
        row.band:SetPoint("TOPLEFT", p, "TOPLEFT", 8, y + 3)
        row.band:SetPoint("TOPRIGHT", p, "TOPRIGHT", -8, y + 3)
        row.band:SetHeight(SHARE_LINE)
        row.label = text(p, "GameFontNormal")
        row.label:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
        row.label:SetWidth(SHARE_LABEL - 8)
        row.label:SetWordWrap(false)
        row.value = text(p, "GameFontHighlight")
        row.value:SetPoint("TOPLEFT", p, "TOPLEFT", 14 + SHARE_LABEL, y)
        row.value:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, y)
        row.value:SetJustifyH("LEFT")
        row.value:SetWordWrap(false)
        UI.hoverOnly(row.value)
        UI.shareLines[n] = row
        return row
    end

    function UI.refreshShare()
        local groups, plain = Form.shareGroups(), {}
        for n, group in ipairs(groups) do
            local row = shareLine(n)
            row.label:SetText(L(group[1]))
            row.value:SetText(table.concat(group[2], UI.C.dim .. " • |r"))
            UI.tip(row.value, group[1], table.concat(group[2], "\n"), "ANCHOR_TOP")
            row.band:SetShown(n % 2 == 1)
            row.label:Show()
            row.value:Show()
            plain[n] = L(group[1]) .. "  " .. table.concat(group[2], "\n  ")
        end
        for i = #groups + 1, #UI.shareLines do
            local row = UI.shareLines[i]
            row.band:Hide()
            row.label:Hide()
            row.value:Hide()
        end
        UI.shareStatus = table.concat(plain, "\n")
        Form.refreshSend()
    end

    function UI.createMessageSettings(p)
        local route = "settings:messages"
        local left, right = column(p, 1), column(p, 2)
        local function setting(column_, field, key, label, body)
            UI[field] = column_.check(label, body, F.db.settings[key] ~= false, function(self)
                F.db.settings[key] = self:GetChecked() and true or false
            end)
        end
        left.heading("Chat tab")
        UI.logTabButton = left.buttons(nil, {
            {
                "Show the Forever Flip tab",
                WIDTH,
                function()
                    F.Log.show()
                    UI.refreshMessages()
                end,
            },
        })[1]
        UI.logTabState = left.label("")
        left.next(20)
        UI.logTabState:SetWidth(WIDTH - 4)
        hint(
            UI.logTabButton,
            "Forever Flip tab",
            "Errors, deals, sales and scan notes go to the Forever Flip tab of your chat. It is made once; if you close it, make it again here or with /ff log."
        )
        setting(
            left,
            "tellAuctionsBox",
            "tellAuctions",
            "Chat lines about my auctions",
            "Show a line with the price when one of your auctions sells, and one when it is undercut or returns to your bags."
        )
        left.heading("Also in the general chat")
        UI.logEchoBoxes = {}
        for i, category in ipairs(F.Log.ECHOED) do
            UI.logEchoBoxes[category] = checkRow(
                p,
                (i - 1) % 2 == 0 and 14 or 162,
                left.y,
                "|cff" .. F.Log.COLORS[category] .. L(F.Log.LABELS[category]) .. "|r",
                nil,
                F.Log.echoes(category),
                function(self)
                    F.Log.setEcho(category, self:GetChecked())
                end
            )
            if i % 2 == 0 or i == #F.Log.ECHOED then
                left.next(CHECK)
            end
        end
        left.heading("Sound")
        setting(
            left,
            "soundSoldBox",
            "soundSold",
            "Sound for a sale",
            "Play a coin sound when the game says one of your auctions sold."
        )
        setting(left, "soundOutbidBox", "soundOutbid", "Sound when outbid", "Play an alarm when someone outbids you.")
        -- Two in a row, because the page has no room for one more line.
        for i, sound in ipairs({
            { "soundUndercut", "Undercut", "When a check or a scan finds another seller below you" },
            { "soundExpired", "Expired", "When the game says your auction ended without a buyer" },
        }) do
            local key = sound[1]
            UI[key .. "Box"] = checkRow(
                p,
                i == 1 and 14 or 162,
                left.y,
                sound[2],
                sound[3],
                F.db.settings[key] ~= false,
                function(self)
                    F.db.settings[key] = self:GetChecked() and true or false
                end
            )
        end
        left.next(CHECK)
        UI.logSoundBox = left.check("Sound for errors", nil, F.Log.soundOn(), function(self)
            F.db.settings.logSound = self:GetChecked() and true or false
        end)

        right.heading("Auction notices")
        setting(right, "alertsBox", "alerts", "Deal banner", "Show a notice when a checked deal can be bought.")
        setting(right, "alertSoundBox", "alertSound", "Deal sound", "Play a sound when a deal notice appears.")
        setting(
            right,
            "alertFlashBox",
            "alertFlash",
            "Flash the taskbar",
            "Flash the taskbar when a deal notice appears."
        )
        local places = { "LEFT", "TOP", "BOTTOM", "RIGHT" }
        local list = {}
        for i, place in ipairs({ { "Left", 50 }, { "Top", 45 }, { "Bottom", 58 }, { "Right", 52 } }) do
            list[i] = {
                place[1],
                place[2],
                function()
                    F.db.settings.alertPosition = places[i]
                    UI.refreshMessages()
                end,
            }
        end
        UI.alertPositionButtons = {}
        for i, b in ipairs(right.buttons("Position", list)) do
            UI.alertPositionButtons[places[i]] = b
        end
        UI.alertPositionButtons.MANUAL = right.buttons("Own position", {
            {
                "Manual",
                60,
                function()
                    F.db.settings.alertPosition = "MANUAL"
                    UI.refreshMessages()
                    UI.common.placeDealNotice()
                end,
            },
        })[1]
        UI.tip(
            UI.alertPositionButtons.MANUAL,
            "Manual",
            "Drag the notice to any place on the screen, then press Done. Press Manual again to move it."
        )
        right.field("alertDuration", route)
        right.field("alertRepeatMinutes", route)
        UI.alertPresets = right.buttons("Minimum profit for an alert", {
            {
                "Profile",
                90,
                function()
                    UI.show("settings:presets")
                end,
            },
        })[1]
        local y = math.min(left.y, right.y) - 6
        heading(p, "Diagnostics", 12, y)
        y = y - HEAD
        -- Developer diagnostics remain reachable through the old settings:developer alias. They
        -- share this page, because Classic has no page of their own in its menu.
        UI.traceBox = checkRow(
            p,
            14,
            y,
            "Trace",
            "Saves what each search and Check all waited for and every moment the game waited for ForeverFlip. /ff trace shows it; the whole trace is in the saved file.",
            F.Log.tracing(),
            function(self)
                F.Log.setTracing(self:GetChecked())
                UI.refreshMessages()
            end
        )
        UI.devBox = checkRow(
            p,
            162,
            y,
            "DEV trace",
            "Also saves every game event, click, opened page and the time of each part of a frame. For finding a freeze; the trace keeps the last 5000 lines.",
            F.Log.dev(),
            function(self)
                F.Log.setDev(self:GetChecked())
                UI.refreshMessages()
            end
        )
        UI.traceShowButton = button(p, "Show trace", 110, function()
            for _, line in ipairs(F.Log.traceCommand("")) do
                F.Log.add("info", line, { chat = true, raw = true })
            end
        end)
        UI.traceShowButton:SetPoint("TOPLEFT", p, "TOPLEFT", 12, y - 28)
        UI.traceClearButton = button(p, "Clear trace", 110, function()
            F.Log.clearTrace()
            UI.refreshMessages()
        end)
        UI.traceClearButton:SetPoint("LEFT", UI.traceShowButton, "RIGHT", 6, 0)
        local function toChat(command)
            return function()
                for _, line in ipairs(F.Log.traceCommand(command)) do
                    F.Log.add("info", line, { chat = true, raw = true })
                end
            end
        end
        -- The addon's memory and time per frame with each process, and how long each click took
        -- until the window answered; the processes are measured in DEV mode.
        UI.loadButton = button(p, "Addon load", 110, toChat("load"))
        UI.loadButton:SetPoint("LEFT", UI.traceClearButton, "RIGHT", 6, 0)
        UI.actionsButton = button(p, "Player actions", 110, toChat("actions"))
        UI.actionsButton:SetPoint("LEFT", UI.loadButton, "RIGHT", 6, 0)
    end

    -- The clean start (Settings > Data, /ff reset): asked first, then everything but the settings
    -- is left out of the file at the reload (Core, PLAYER_LOGOUT).
    function UI.confirmReset()
        local function reset()
            F.resetPending = true
            UI.common.reload()
        end
        if not StaticPopupDialogs or not StaticPopup_Show then
            return
        end
        StaticPopupDialogs.FOREVERFLIP_RESET = {
            text = L(
                "Reset all Forever Flip data?\n\nPrices, sales history, journals, positions and the shopping list of every character are forgotten for good. Settings stay. The interface reloads now."
            ),
            button1 = L("Reset"),
            button2 = L("Cancel"),
            OnAccept = reset,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
        StaticPopup_Show("FOREVERFLIP_RESET")
    end

    function UI.refreshMessages()
        local s = F.db.settings
        for category, box in pairs(UI.logEchoBoxes) do
            box:SetChecked(F.Log.echoes(category))
        end
        UI.logSoundBox:SetChecked(F.Log.soundOn())
        UI.alertsBox:SetChecked(s.alerts ~= false)
        UI.alertSoundBox:SetChecked(s.alertSound ~= false)
        UI.alertFlashBox:SetChecked(s.alertFlash == true)
        UI.tellAuctionsBox:SetChecked(s.tellAuctions ~= false)
        UI.soundSoldBox:SetChecked(s.soundSold ~= false)
        UI.soundOutbidBox:SetChecked(s.soundOutbid ~= false)
        UI.soundUndercutBox:SetChecked(s.soundUndercut ~= false)
        UI.soundExpiredBox:SetChecked(s.soundExpired ~= false)
        for place, b in pairs(UI.alertPositionButtons) do
            b:SetEnabled(place == "MANUAL" or place ~= (s.alertPosition or "BOTTOM"))
        end
        UI.traceBox:SetChecked(F.Log.tracing())
        UI.devBox:SetChecked(F.Log.dev())
        UI.logTabState:SetText(
            F.Log.chatFrame() and L("The tab is open.") or UI.C.dim .. L("There is no Forever Flip tab now.") .. "|r"
        )
    end

    -- The client did not hand over any saved data. On a first install that is normal; otherwise the
    -- file was not read, and playing on would overwrite it at logout. The player decides.
    function UI.noSavedData()
        if not StaticPopupDialogs or not StaticPopup_Show then
            F.Log.add(
                "info",
                L("No saved data was loaded. If you used Forever Flip before, type /reload now."),
                { chat = true }
            )
            return
        end
        StaticPopupDialogs.FOREVERFLIP_NO_DATA = {
            text = L(
                "Forever Flip found no saved data.\n\nFirst time? Press Continue.\n\nUsed it before? The game did not read the file: press Reload. Playing on would replace your history at logout."
            ),
            button1 = L("Reload"),
            button2 = L("Continue"),
            OnAccept = UI.common.reload,
            timeout = 0,
            whileDead = true,
            hideOnEscape = false,
        }
        StaticPopup_Show("FOREVERFLIP_NO_DATA")
    end

    -- Key bindings: click a button, press the key. Right-click clears; Escape cancels.
    UI.BINDINGS = {
        { "FOREVERFLIP_BUY", "Buy or confirm the selected deal" },
        { "FOREVERFLIP_BUY_NEXT", "Buy the next best deal, step by step" },
        { "FOREVERFLIP_POST", "Post next bought (then Post all)" },
        { "FOREVERFLIP_CANCEL", "Cancel the next undercut auction" },
        { "FOREVERFLIP_SCAN", "Full scan" },
        { "FOREVERFLIP_KEEP", "Allow or forbid selling and posting", UI.common.KEEP_TIP },
        { "FOREVERFLIP_FARM_SKIP", "Farm run: skip the stop" },
        { "FOREVERFLIP_FARM_CARD", "Farm run: show or hide its card" },
    }

    function UI.bindingKey(command)
        return GetBindingKey and GetBindingKey(command) or nil
    end

    function UI.createKeySettings(p)
        heading(p, "Key bindings", 12, -6)
        UI.keyButtons = {}
        for i, b in ipairs(UI.BINDINGS) do
            local y = -28 - (i - 1) * 30
            if i % 2 == 1 then
                stripe(p, y + 2, 30)
            end
            local label = text(p, "GameFontHighlight")
            label:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y - 7)
            label:SetWordWrap(false)
            label:SetText(L(b[2]))
            UI.common.settingRow(p, label, b[2], b[3], "Key bindings")
            local key = button(p, "", 170, function()
                UI.captureKey(b[1])
            end)
            key:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, y - 2)
            label:SetPoint("RIGHT", key, "LEFT", -8, 0)
            label:SetJustifyH("LEFT")
            UI.common.bindKeyButton(key, b[1], i)
        end
        local below = -28 - #UI.BINDINGS * 30
        heading(p, "How to set a key", 12, below - 14)
        UI.keyText = text(p, "GameFontHighlight")
        UI.keyText:SetPoint("TOPLEFT", p, "TOPLEFT", 14, below - 38)
        UI.keyText:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, below - 38)
        UI.keyText:SetSpacing(4)
        UI.keyText:SetText(L(UI.common.KEY_HELP))
    end

    -- Interface: what Forever Flip adds to the game's own windows, and how it looks. Only what this
    -- window follows is here: accent, text size, compact rows and the opening mode are Modern's.
    function UI.createDisplaySettings(p)
        local left, right = column(p, 1), column(p, 2)
        local syncs = {}
        local function choose(c, label, key, values, apply)
            local list = {}
            for i, pair in ipairs(values) do
                list[i] = {
                    pair[1],
                    pair[3],
                    function()
                        apply(pair[2])
                        UI.syncDisplay()
                    end,
                }
            end
            local made = c.buttons(label, list)
            syncs[#syncs + 1] = function()
                for i, b in ipairs(made) do
                    b:SetEnabled(key() ~= values[i][2])
                end
            end
            return made
        end
        left.heading("Appearance")
        choose(left, "Money", function()
            return F.db.settings.moneyStyle or "coins"
        end, { { "Coins", "coins", 58 }, { "Letters", "letters", 62 }, { "Short", "short", 54 } }, function(
            style
        )
            F.db.settings.moneyStyle = style
            UI.tipCache = nil
            F.Engine.emit("inventoryChanged")
            UI.refresh()
        end)
        local sizes = {}
        for i, scale in ipairs(UI.SCALES) do
            sizes[i] = { string.format("%d%%", UI.pct(scale)), scale, 52 }
        end
        UI.scaleButtons = choose(left, "Window size", UI.windowScale, sizes, function(scale)
            F.db.settings.windowScale = scale
            UI.applyScale()
            UI.refresh()
        end)
        local languages = choose(left, "Language", function()
            return F.db.settings.language or F.Locale.current
        end, { { "English", "en", 80 }, { "Українська", "uk", 90 } }, UI.common.setLanguage)
        for _, b in ipairs(languages) do
            hint(
                b,
                "Language (applies after /reload)",
                "Forever Flip's own language. The interface reloads to apply it; the game's language does not change."
            )
        end
        left.label("Interface")
        left.next(20)
        local y = left.next()
        syncs[#syncs + 1] = F.interfaceOptions(p, button)
        for i, b in ipairs({ UI.modernButton, UI.warcraftButton, UI.classicButton }) do
            b:ClearAllPoints()
            b:SetSize(({ 66, 70, 86 })[i], 22)
        end
        UI.classicButton:SetPoint("TOPRIGHT", p, "TOPLEFT", COL[1] + WIDTH, y)
        UI.warcraftButton:SetPoint("RIGHT", UI.classicButton, "LEFT", -3, 0)
        UI.modernButton:SetPoint("RIGHT", UI.warcraftButton, "LEFT", -3, 0)
        left.switch("reduceMotion", "Reduce motion", "Open the auction house and switch pages without animation.")
        left.switch(
            "safeColors",
            "Colour-blind colours",
            "Shows good in blue and bad in orange, because green and red can look the same."
        )
        if F.Season.on() then
            left.switch("winterLook", "Winter look", UI.common.WINTER_TIP)
        end

        right.heading("In the game")
        right.switch("highlight", "Mark deals in the Buy tab", "Mark deals in the game's Buy tab")
        right.switch("merchantCompare", "Compare with merchants", UI.common.COMPARE_TIP)
        right.switch(
            "merchantWindow",
            "Forever Flip merchant window",
            "Open merchants on Forever Flip's window. Off: the game's own window, with a Forever Flip button beside it."
        )
        right.switch(
            "minimapButton",
            "Minimap button",
            "A button on the minimap; where the game has an add-on list by the minimap, Forever Flip is in it either way"
        )
        right.switch("windowLock")
        right.heading("Opening")
        choose(right, "Start in", function()
            return not UI.startsExpert()
        end, { { "Expert", false, 74 }, { "Simple", true, 74 } }, function(simple)
            F.db.settings.openSimple = simple
        end)
        right.label("Expert starting tab")
        right.next(20)
        choose(right, nil, function()
            return F.db.settings.startTab or "codex"
        end, { { "Buy", "buy", 60 }, { "Forever Flip", "codex", 92 } }, function(tab)
            F.db.settings.startTab = tab
        end)
        right.label("Start page")
        right.next(20)
        choose(right, nil, function()
            return F.db.settings.openPage or "last"
        end, {
            { "Last", "last", 56 },
            { "Deals", "deals:all", 56 },
            { "Shopping list", "shop", 94 },
            { "Selling", "sell:sale", 60 },
        }, function(page)
            F.db.settings.openPage = page ~= "last" and page or nil
        end)
        function UI.syncDisplay()
            for _, sync in ipairs(syncs) do
                sync()
            end
        end
    end

    -- Each line of the item tooltip has a switch of its own.
    function UI.createTooltipSettings(p)
        local left, right = column(p, 1), column(p, 2)
        local switches = {}
        local function sync()
            for key, box in pairs(switches) do
                local value = F.db.settings[key]
                box:SetChecked(value == nil and key ~= "tooltipShift" or value == true)
                -- Nothing below the first switch shows while it is off.
                box:SetEnabled(key == "tooltipPrices" or F.db.settings.tooltipPrices ~= false)
            end
        end
        local function option(c, key, label, body)
            switches[key] = c.check(label, body, false, function(self)
                F.db.settings[key] = self:GetChecked() and true or false
                UI.tipCache = nil
                sync()
                UI.refresh()
            end)
        end
        left.heading("Item tooltip")
        option(left, "tooltipPrices", "Forever Flip lines", "The whole block in the tooltips of items")
        option(left, "tooltipShift", "Only while holding Shift", "Keeps short tooltips until you hold the key")
        option(left, "tooltipSelling", "Selling", "Vendor, lowest, median and sales reach")
        option(left, "tooltipRecommendation", "Recommendation", "Where the item brings the most")
        left.heading("Your data")
        option(left, "tooltipStock", "Your stock", "What you hold, sold and have on sale")
        right.heading("Demand")
        option(right, "tooltipDemand", "Demand", "Sales a day, recent sales and Sale chance")
        option(right, "tooltipHeading", "Faction heading", "The auction house the prices are from")
        option(right, "tooltipTimes", "Best and worst time", "Hours the item is cheap and dear")
        option(right, "tooltipReferences", "References", "Community price, 14-day median and trend")
        option(right, "tooltipWarnings", "Warnings", "Flooded, many sellers, price fell")
        if not F.AH.isRetail() then
            option(right, "tooltipLevelling", "Levelling", "Which professions level on the item, and at what skill")
        end
        right.heading("Professions")
        right.switch("professionPanel")
        UI.tooltipSwitches = switches
        p:SetScript("OnShow", function()
            UI.refreshGeneralSettings()
            sync()
        end)
        sync()
    end

    -- The card of a run, the dots on the game's own maps, and what other players are told.
    function UI.createFarmSettings(p)
        local left, right = column(p, 1), column(p, 2)
        left.heading("Run card")
        left.switch("farmPanel")
        left.switch("farmSmall")
        left.switch("farmLock")
        left.switch("farmCombat")
        left.buttons("Position", { { "Reset", 70, UI.common.farmRun.home } })
        left.heading("While you gather")
        left.switch("farmSkip")
        left.switch("farmCrowded")
        left.switch("farmTip")
        local function row(heading, choices, choose, read)
            right.heading(heading)
            local buttons, line = {}, {}
            -- Six choices are too wide for one line of the column, so they stand in two of three.
            local grid = #choices > 5 and 3
            for i, choice in ipairs(choices) do
                line[#line + 1] = {
                    choice[1],
                    grid and 96 or ({ run = 74, ore = 46, herb = 54, both = 50, off = 46 })[choice[2]],
                    function()
                        choose(choice[2])
                        UI.syncFarm()
                    end,
                }
                if #line == grid or i == #choices then
                    for _, b in ipairs(right.buttons(nil, line)) do
                        buttons[#buttons + 1] = b
                    end
                    line = {}
                end
            end
            return function()
                for i, choice in ipairs(choices) do
                    buttons[i]:SetEnabled(read() ~= choice[2])
                end
            end
        end
        local M = UI.common.farmMap
        local world = row("Dots on the world map", M.WORLD_CHOICES, M.chooseWorld, M.worldMode)
        local mini = row("Dots on the minimap", M.CHOICES, M.choose, M.mode)
        right.switch("farmCan")
        right.heading("Other addons")
        right.switch("farmAddons")
        right.heading("Farm sharing")
        right.switch("farmShare")
        function UI.syncFarm()
            world()
            mini()
            for _, box in ipairs(p.optionBoxes) do
                box:SetChecked(UI.optionChecked(box.setting))
            end
        end
        p:SetScript("OnShow", function()
            UI.refreshGeneralSettings()
            UI.syncFarm()
        end)
        UI.syncFarm()
    end

    -- Data: what the saved file holds, what is hidden from the lists, settings as text, and the two
    -- clean starts (the settings, or everything else).
    function UI.createDataSettings(p)
        local left, right = column(p, 1), column(p, 2)
        left.heading("Saved data")
        UI.dataValues = {}
        for i = 1, 6 do
            local name = left.label("")
            local value = text(p, "GameFontHighlight")
            value:SetPoint("RIGHT", p, "TOPLEFT", COL[1] + WIDTH, left.y - 10)
            name:SetPoint("RIGHT", value, "LEFT", -6, 0)
            UI.dataValues[i] = { name, value }
            left.next(18)
        end
        UI.safetyText = text(p, "GameFontHighlightSmall")
        UI.safetyText:SetPoint("TOPLEFT", p, "TOPLEFT", COL[1] + 2, left.y - 4)
        UI.safetyText:SetSize(WIDTH - 4, 26)
        UI.safetyText:SetJustifyH("LEFT")
        UI.safetyText:SetJustifyV("TOP")
        UI.hoverOnly(UI.safetyText)
        left.next(30)
        left.heading("Settings package")
        local package = left.buttons(nil, {
            { "Export settings", 146, UI.exportSettings },
            { "Import settings", 146, UI.importSettings },
        })
        UI.exportSettingsButton, UI.importSettingsButton = package[1], package[2]
        hint(
            package[1],
            "Export settings",
            "Opens your settings as text to copy. It has no prices, gold, names or key bindings in it."
        )
        hint(
            package[2],
            "Import settings",
            "Paste a package here. A line with a wrong value stops the import and changes nothing. Language, look and sharing stay as they are."
        )

        -- Rows stay with nothing in them, their buttons off.
        right.heading("Hidden from results")
        local function hiddenRow(label, body, names, bringBack)
            local b
            b = right.buttons(label, {
                {
                    "Bring back",
                    100,
                    function()
                        bringBack()
                        F.Engine.notify("saved")
                        UI.refresh()
                        p:GetScript("OnShow")(p)
                    end,
                },
            })[1]
            local count = text(p, "GameFontHighlight")
            count:SetPoint("RIGHT", b, "LEFT", -8, 0)
            function b.sync()
                local list = names()
                count:SetText(type(list) == "table" and #list or list)
                b:SetEnabled((type(list) == "table" and #list or list) > 0)
                local shown = {}
                for i = 1, type(list) == "table" and math.min(#list, 15) or 0 do
                    shown[i] = list[i]
                end
                hint(b, label, L(body) .. (shown[1] and "\n\n" .. table.concat(shown, "\n") or ""))
            end
            return b
        end
        UI.ignoredItems = hiddenRow("Ignored items", "Shows every ignored item in the lists again.", function()
            local names = {}
            for i, item in ipairs(F.Shopping.blockedKeys()) do
                names[i] = S.nameOf(item.key, nil, item.name)
            end
            return names
        end, function()
            for _, item in ipairs(F.Shopping.blockedKeys()) do
                F.Shopping.unblock(item.key)
            end
        end)
        UI.ignoredSellers = hiddenRow(
            "Ignored sellers",
            "Counts the auctions of every ignored seller of this auction house again.",
            F.Sellers.names,
            function()
                for _, name in ipairs(F.Sellers.names()) do
                    F.Sellers.set(name, false, F.Engine.scope())
                end
            end
        )
        UI.advisorRestore = hiddenRow(
            "Advisor suggestions",
            "Shows again every row you removed from Advisor by right-click, and counts the stock you removed there or on By item.",
            F.Advisor.hiddenRows,
            function()
                F.Advisor.hiddenRows(true)
            end
        )
        right.heading("Reset")
        UI.resetDataButton = right.buttons("Saved data", { { "Reset all data...", 150, UI.confirmReset } })[1]
        hint(
            UI.resetDataButton,
            "Saved data",
            "Forgets every price, sale, journal and position and starts learning the market anew. Your settings stay. The interface reloads."
        )
        UI.resetSettingsButton =
            right.buttons("All settings", { { "Reset settings...", 150, UI.confirmResetSettings } })[1]
        hint(UI.resetSettingsButton, "All settings", Form.RESET_SETTINGS_TIP)
        right.heading("Diagnostics")
        UI.diagnosticsButton = right.buttons("Trace and load", {
            {
                "Alerts",
                100,
                function()
                    UI.show("settings:messages")
                end,
            },
        })[1]
        right.heading("Advisor and Analytics")
        local pages = right.buttons("Filters and dates", {
            {
                "Advisor",
                84,
                function()
                    UI.show("advisor:plan")
                end,
            },
            {
                "Analytics",
                84,
                function()
                    UI.show("analytics")
                end,
            },
        })
        hint(pages[1], "Advisor", "Each page keeps its own")
        hint(pages[2], "Analytics", "Each page keeps its own")

        left.heading("Community")
        local about = text(p, "GameFontHighlightSmall")
        about:SetPoint("TOPLEFT", p, "TOPLEFT", COL[1] + 2, left.y - 2)
        about:SetSize(WIDTH - 4, 28)
        about:SetJustifyH("LEFT")
        about:SetJustifyV("TOP")
        about:SetText(UI.common.communityText())
        left.next(32)
        local links = left.buttons(nil, {
            {
                "Guide",
                90,
                function()
                    UI.showGuide()
                end,
            },
            {
                "Discord",
                90,
                function()
                    UI.common.showLink("discord")
                end,
            },
            {
                "GitHub",
                90,
                function()
                    UI.common.showLink("github")
                end,
            },
        })
        UI.guideButton, UI.discordButton, UI.githubButton = links[1], links[2], links[3]
        p:SetScript("OnShow", function()
            for _, b in ipairs({ UI.ignoredItems, UI.ignoredSellers, UI.advisorRestore }) do
                b.sync()
            end
            UI.refreshGeneralSettings()
            UI.refreshSafety()
        end)
    end

    function UI.refreshSafety()
        if not UI.safetyText then
            return
        end
        local rows, notes = Form.dataFacts()
        for i, row in ipairs(rows) do
            UI.dataValues[i][1]:SetText(L(row[1]))
            UI.dataValues[i][2]:SetText(row[2])
        end
        local first = notes[1] or L("Sell an item to any merchant once and its real price is used from then on.")
        UI.safetyText:SetText(UI.C.soft .. first .. (notes[2] and " …" or "") .. "|r")
        UI.tip(UI.safetyText, "Saved data", notes[1] and table.concat(notes, "\n") or first, "ANCHOR_TOP")
    end
end)
