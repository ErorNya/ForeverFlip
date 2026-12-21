-- ForeverFlip v3.5.0-beta.1 (UI/UISettings.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- ForeverFlip window: Settings pages.
    -- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
    -- earlier UI files come through UI.shared.
    local UI = ForeverFlip.UI
    local S = UI.shared
    local F = S.F
    local U = S.U
    local L = S.L
    local text = S.text
    local button = S.button
    local editbox = S.editbox
    local hint = S.hint

    -- Settings page ------------------------------------------------------------------------------------
    -- Eight pages, opened from the menu (UI.GROUPS): Profile, Trading, Scanning, Alerts,
    -- Interface, Shortcuts, Sharing and Data.
    -- Settings pages share one look: a gold heading with a thin line under it per section, white
    -- labels, fields and buttons aligned on the right edge, and the full explanation in tooltips.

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

    -- An option of the Automation and Display pages: a check box, its name, and what it does in grey
    -- under it, so the page explains itself without a hover. 40 px high.
    local OPTION_STEP = 40
    local function optionRow(p, y, label, body, checked, onClick)
        local box = checkRow(p, 14, y, label, nil, checked, onClick)
        box.label:ClearAllPoints()
        box.label:SetPoint("TOPLEFT", p, "TOPLEFT", 38, y - 5)
        box.label:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, y - 5)
        box.label:SetJustifyH("LEFT")
        local about = text(p, "GameFontHighlightSmall")
        about:SetPoint("TOPLEFT", p, "TOPLEFT", 38, y - 21)
        about:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, y - 21)
        about:SetJustifyH("LEFT")
        about:SetWordWrap(false)
        about:SetText(UI.C.soft .. L(body) .. "|r")
        box.about = about
        return box
    end

    local function settingBox(page, field, x, y, width, index, boxes)
        local label = text(page, "GameFontHighlight")
        label:SetPoint("TOPLEFT", page, "TOPLEFT", x, y - 4)
        label:SetWidth(width - 100)
        label:SetWordWrap(false)
        label:SetText(L(field[2]))
        local e = editbox(page, 86)
        e:SetPoint("TOPRIGHT", page, "TOPLEFT", x + width, y)
        e:SetJustifyH("RIGHT")
        e.field = field
        hint(e, field[2], field[5])
        e:SetScript("OnTextChanged", UI.updateSave)
        boxes[index] = e
        return e
    end

    -- The pages in menu order (UI.GROUPS has the same ids as settings:<id>).
    UI.SETTING_PAGES = { "presets", "general", "auto", "messages", "display", "keys", "share", "data" }

    function UI.createSettings(p)
        UI.settingFrames = {}
        for _, id in ipairs(UI.SETTING_PAGES) do
            local frame = CreateFrame("Frame", nil, p)
            frame:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
            frame:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
            UI.settingFrames[id] = frame
        end
        UI.createPresetSettings(UI.settingFrames.presets)
        UI.createGeneralSettings(UI.settingFrames.general)
        UI.createAutoSettings(UI.settingFrames.auto)
        UI.createMessageSettings(UI.settingFrames.messages)
        UI.createDisplaySettings(UI.settingFrames.display)
        UI.createKeySettings(UI.settingFrames.keys)
        UI.createShareSettings(UI.settingFrames.share)
        UI.createDataSettings(UI.settingFrames.data)
        UI.setSettingsFrame("presets")
    end

    -- Keep profile choices and the personal profile actions together in their own subsection.
    function UI.createPresetSettings(p)
        p.settingsCards = {}
        heading(p, "Profile", 12, -6)
        UI.profileStatus = text(p, "GameFontHighlightSmall")
        UI.profileStatus:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -8)
        UI.profileStatus:SetJustifyH("RIGHT")
        local about = text(p, "GameFontHighlightSmall")
        about:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -30)
        about:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -30)
        about:SetJustifyH("LEFT")
        about:SetText(L("Choose a preset, then adjust the limits below."))
        local last
        UI.presetButtons = {}
        for _, name in ipairs(UI.PRESET_ORDER) do
            local b = button(p, UI.PRESET_LABELS[name] or name, 110, function()
                UI.applyPreset(name)
            end)
            if last then
                b:SetPoint("LEFT", last, "RIGHT", 4, 0)
            else
                b:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -64)
            end
            UI.tip(b, UI.PRESET_LABELS[name], UI.presetTip(name))
            UI["presetPage_" .. name] = b
            UI.presetButtons[name] = b
            last = b
        end
        UI.rememberButton = button(p, "Remember", 100, UI.rememberProfile)
        UI.rememberButton:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -100)
        hint(UI.rememberButton, "Remember", "Save the current numeric limits as My profile.")
        UI.useMineButton = button(p, "Use mine", 100, UI.useMyProfile)
        UI.useMineButton:SetPoint("LEFT", UI.rememberButton, "RIGHT", 4, 0)
        hint(UI.useMineButton, "Use mine", "Restore the numeric limits saved as My profile.")
        UI.profileLimitsBox = checkRow(
            p,
            14,
            -280,
            "Only deals within profile limits",
            "Selecting a profile hides offers below its profit and return limits. Turn this off to review them.",
            F.db.settings.profileLimits == true,
            function(self)
                UI.optionSet("profileLimits", self:GetChecked() == true)
                UI.refresh()
            end
        )
        UI.reviewLeadsBox = checkRow(
            p,
            14,
            -306,
            "Show leads for review",
            "Separate rows in Resale and To vendor. Check the price before a deal can qualify. Review rows cannot be bought.",
            F.db.settings.reviewLeads == true,
            function(self)
                UI.optionSet("reviewLeads", self:GetChecked() == true)
                UI.refresh()
            end
        )
        function UI.refreshPreset()
            local current = UI.currentPreset()
            local label = current and UI.PRESET_LABELS[current] or "Custom"
            UI.profileStatus:SetText(string.format(L("Active · %s"), L(label)))
            UI.profileLimitsBox:SetChecked(F.db.settings.profileLimits == true)
            UI.reviewLeadsBox:SetChecked(F.db.settings.reviewLeads == true)
            UI.rememberButton:SetEnabled(not UI.settingsChanged())
            UI.useMineButton:SetEnabled(UI.personalProfile() ~= nil)
        end
        p:HookScript("OnShow", UI.refreshPreset)
        UI.refreshPreset()
    end

    function UI.createMessageSettings(p)
        heading(p, "Chat tab", 12, -4)
        local about = text(p, "GameFontHighlight")
        about:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -28)
        about:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -28)
        about:SetJustifyH("LEFT")
        about:SetText(
            L(
                "Errors, deals, sales and scan notes go to the ForeverFlip tab of your chat. It is made once; if you close it, make it again here or with /ff log."
            )
        )
        UI.logTabButton = button(p, "Show the ForeverFlip tab", 190, function()
            F.Log.show()
            UI.refreshMessages()
        end)
        UI.logTabButton:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -66)
        UI.logTabState = text(p, "GameFontHighlightSmall")
        UI.logTabState:SetPoint("LEFT", UI.logTabButton, "RIGHT", 10, 0)

        -- The Classic window has no scrollable settings body. Keep the two small groups of
        -- checkboxes in a grid so Alerts still fits at the game's fixed height.
        heading(p, "Also in the general chat", 12, -100)
        UI.logEchoBoxes = {}
        for i, category in ipairs(F.Log.ECHOED) do
            local column = (i - 1) % 2
            local row = math.floor((i - 1) / 2)
            local box = checkRow(
                p,
                column == 0 and 14 or 330,
                -122 - row * 26,
                "|cff" .. F.Log.COLORS[category] .. L(F.Log.LABELS[category]) .. "|r",
                nil,
                F.Log.echoes(category),
                function(self)
                    F.Log.setEcho(category, self:GetChecked())
                end
            )
            UI.logEchoBoxes[category] = box
        end
        local y = -176
        heading(p, "Auction notices", 12, y)
        local alertRows = {
            { "alertsBox", "Deal banner", "Show a notice when a checked deal can be bought.", "alerts" },
            { "alertSoundBox", "Deal sound", "Play a sound when a deal notice appears.", "alertSound" },
            { "alertFlashBox", "Flash the taskbar", "Flash the taskbar when a deal notice appears.", "alertFlash" },
            {
                "tellAuctionsBox",
                "My auction chat",
                "Show a line when one of your auctions is undercut or returns to your bags.",
                "tellAuctions",
            },
            {
                "soundSoldBox",
                "Sale sound",
                "Play a coin sound when the game says one of your auctions sold.",
                "soundSold",
            },
            { "soundOutbidBox", "Outbid sound", "Play an alarm when someone outbids you.", "soundOutbid" },
        }
        for i, row in ipairs(alertRows) do
            local column = (i - 1) % 2
            local line = math.floor((i - 1) / 2)
            local key = row[4]
            local initial = F.db.settings[key] ~= false
            UI[row[1]] = checkRow(
                p,
                column == 0 and 14 or 330,
                y - 22 - line * 26,
                row[2],
                row[3],
                initial,
                function(self)
                    F.db.settings[key] = self:GetChecked() and true or false
                end
            )
        end
        y = y - 108
        local function choiceRow(label, key, values, rowY)
            local labelText = text(p, "GameFontHighlightSmall")
            labelText:SetPoint("TOPLEFT", p, "TOPLEFT", 14, rowY - 5)
            labelText:SetText(L(label))
            local buttons = {}
            local right
            for i = #values, 1, -1 do
                local pair = values[i]
                local b = button(p, pair[1], pair[3] or 62, function()
                    F.db.settings[key] = pair[2]
                    UI.refreshMessages()
                end)
                if right then
                    b:SetPoint("RIGHT", right, "LEFT", -4, 0)
                else
                    b:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, rowY)
                end
                b:SetHeight(24)
                buttons[pair[2]] = b
                right = b
            end
            labelText:SetPoint("RIGHT", right, "LEFT", -8, 0)
            return buttons
        end
        UI.alertPositionButtons = choiceRow("Position", "alertPosition", {
            { "Left", "LEFT", 50 },
            { "Top", "TOP", 45 },
            { "Bottom", "BOTTOM", 58 },
            { "Right", "RIGHT", 52 },
        }, y)
        UI.alertDurationButtons = choiceRow("Duration", "alertDuration", {
            { "2 s", 2, 45 },
            { "4 s", 4, 45 },
            { "8 s", 8, 45 },
        }, y - 30)
        UI.alertRepeatButtons = choiceRow("Repeat after", "alertRepeatMinutes", {
            { "5 min", 5, 58 },
            { "10 min", 10, 62 },
            { "30 min", 30, 62 },
        }, y - 60)
        -- Leave one control-height gap after the repeat row before the diagnostics row.
        y = y - 96
        UI.logSoundBox = checkRow(p, 14, y, "Sound for errors", nil, F.Log.soundOn(), function(self)
            F.db.settings.logSound = self:GetChecked() and true or false
        end)
        -- Developer diagnostics remain reachable through the old settings:developer alias. They
        -- share this compact row to retain the old Classic controls without a scroll bar.
        UI.traceBox = checkRow(
            p,
            230,
            y,
            "Trace",
            "Saves what each search and Check all waited for and every moment the game waited for ForeverFlip. /ff trace shows it; the whole trace is in the saved file.",
            F.Log.tracing(),
            function(self)
                if self:GetChecked() then
                    F.db.settings.trace = nil
                else
                    F.db.settings.trace = false
                end
                UI.refreshMessages()
            end
        )
        UI.devBox = checkRow(
            p,
            330,
            y,
            "DEV trace",
            "Also saves every game event, click, opened page and the time of each part of a frame. For finding a freeze; the trace keeps the last 5000 lines.",
            F.Log.dev(),
            function(self)
                F.db.settings.dev = self:GetChecked() and true or nil
                if F.db.settings.dev then
                    F.db.settings.trace = nil
                end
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

        p:SetScript("OnShow", UI.refreshMessages)
    end

    -- The clean start (Settings > Data, /ff reset): asked first, then everything but the settings
    -- is left out of the file at the reload (Core, PLAYER_LOGOUT).
    function UI.confirmReset()
        local function reset()
            F.resetPending = true
            if ReloadUI then
                ReloadUI()
            end
        end
        if not StaticPopupDialogs or not StaticPopup_Show then
            return
        end
        StaticPopupDialogs.FOREVERFLIP_RESET = {
            text = L(
                "Reset all ForeverFlip data?\n\nPrices, sales history, journals, positions and the shopping list of every character are forgotten for good. Settings stay. The interface reloads now."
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
        if not UI.logEchoBoxes then
            return
        end
        for category, box in pairs(UI.logEchoBoxes) do
            box:SetChecked(F.Log.echoes(category))
        end
        UI.logSoundBox:SetChecked(F.Log.soundOn())
        if UI.alertsBox then
            UI.alertsBox:SetChecked(F.db.settings.alerts ~= false)
            UI.alertSoundBox:SetChecked(F.db.settings.alertSound ~= false)
            UI.alertFlashBox:SetChecked(F.db.settings.alertFlash == true)
            UI.tellAuctionsBox:SetChecked(F.db.settings.tellAuctions ~= false)
            UI.soundSoldBox:SetChecked(F.db.settings.soundSold ~= false)
            UI.soundOutbidBox:SetChecked(F.db.settings.soundOutbid ~= false)
            local function select(buttons, value)
                for choice, b in pairs(buttons or {}) do
                    b:SetEnabled(choice ~= value)
                end
            end
            select(UI.alertPositionButtons, F.db.settings.alertPosition or "BOTTOM")
            select(UI.alertDurationButtons, tonumber(F.db.settings.alertDuration) or 4)
            select(UI.alertRepeatButtons, tonumber(F.db.settings.alertRepeatMinutes) or 10)
        end
        UI.traceBox:SetChecked(F.Log.tracing())
        UI.devBox:SetChecked(F.Log.dev())
        UI.logTabState:SetText(
            F.Log.chatFrame() and L("The tab is open.") or UI.C.dim .. L("There is no ForeverFlip tab now.") .. "|r"
        )
    end

    -- Limits (once the Safety page, now a section of General): the vendor price margin, the spending
    -- limit and the lots left for others, in two columns from `top`. What ForeverFlip learned is on the
    -- Data page (UI.refreshSafety). The page's Save saves these boxes too (UI.saveSafety).
    -- { setting, short label, column, row, full explanation (tooltip) }
    local LIMIT_FIELDS = {
        {
            "vendorMargin",
            "Vendor price margin, %",
            1,
            0,
            "Vendor prices of deals count less by this safety margin, %",
        },
        {
            "spendLimit",
            "Gold per visit (0 = no limit)",
            2,
            0,
            "Gold one auction house visit may spend on deals (0 = no limit)",
        },
        { "leaveLots", "Units left for others", 1, 1, "Cheap units of a vendor deal left for other buyers" },
    }

    function UI.createSafetySettings(p, top, COL, WIDTH)
        heading(p, "Trading limits", COL[1], top, COL[2] + WIDTH - COL[1])
        UI.safetyBoxes = {}
        for i, f in ipairs(LIMIT_FIELDS) do
            local x, y = COL[f[3]], top - 22 - f[4] * 26
            settingBox(p, f, x, y, WIDTH, i, UI.safetyBoxes)
        end
        UI.loadSafety()
    end

    function UI.updateSave()
        local changed = UI.settingsChanged()
        if UI.saveButton then
            UI.saveButton:SetEnabled(changed)
        end
        if UI.presetSave and UI.presetSave ~= UI.saveButton then
            UI.presetSave:SetEnabled(changed)
        end
        if UI.discardButton then
            UI.discardButton:SetEnabled(changed)
        end
        if UI.rememberButton then
            UI.rememberButton:SetEnabled(not changed)
        end
        if UI.settingsBar and UI.settingsTab then
            local edits = UI.settingsTab == "general" or UI.settingsTab == "presets"
            UI.settingsBar:SetShown(UI.settingsTab ~= "presets" and (edits or changed))
        end
    end

    -- What the saved file holds (Settings, Data): the items with prices on this house and on all, the
    -- journal and the stock of this character, the last full scan, and what the last logout left out.
    function UI.dataSummary()
        local lines = {}
        local here, houses, all = 0, 0, 0
        local scope = F.Engine.scope()
        for id, m in pairs(F.db.markets or {}) do
            if type(m) == "table" and type(m.history) == "table" then
                houses = houses + 1
                local n = 0
                for _ in pairs(m.history) do
                    n = n + 1
                end
                all = all + n
                if id == scope then
                    here = n
                end
            end
        end
        local c = F.Engine.char()
        local held = 0
        for _ in pairs(c.positions or {}) do
            held = held + 1
        end
        lines[#lines + 1] = string.format(
            L(
                "Saved: prices of %d items on this auction house (%d on %d houses); journal %d entries, %d items in stock."
            ),
            here,
            all,
            houses,
            #(c.journal or {}),
            held
        )
        local last = tonumber(F.db.lastScan)
        lines[#lines + 1] = last and last > 0 and string.format(L("Last full scan: %s."), UI.age(last))
            or L("No full scan yet: prices come with the first one.")
        local dropped = F.db.fitDropped
        if type(dropped) == "table" and (tonumber(dropped.items) or 0) > 0 then
            lines[#lines + 1] = string.format(
                L("At the last logout %d items seen longest ago were left out, so the saved file stays loadable."),
                dropped.items
            )
        end
        return lines
    end

    function UI.refreshSafety()
        if not UI.safetyText then
            return
        end
        local lines = UI.dataSummary()
        local seen = 0
        for _ in pairs(F.db.vendorSeen or {}) do
            seen = seen + 1
        end
        local differ = F.Merchant.differences()
        lines[#lines + 1] = string.format(
            L("Vendor prices confirmed at merchants: %d; different from the game's item data: %d."),
            seen,
            #differ
        )
        for i = 1, math.min(2, #differ) do
            local d = differ[i]
            local name = U.itemInfo(d.id) or ("item " .. d.id)
            lines[#lines + 1] =
                string.format("  %s: %s (%s %s)", name, U.money(d.seen), L("game says"), U.money(d.client))
        end
        lines[#lines + 1] = L("Sell an item to any merchant once and its real price is used from then on.")
        local bands, learned = 0, 0
        for _, b in pairs(F.db.deSeen or {}) do
            bands = bands + 1
            if (b.n or 0) >= F.Disenchant.LEARN then
                learned = learned + 1
            end
        end
        lines[#lines + 1] = string.format(
            L("Own disenchants: %d item bands seen, %d used instead of the table (from %d disenchants each)."),
            bands,
            learned,
            F.Disenchant.LEARN
        )
        local limit = tonumber(F.db.settings.spendLimit) or 0
        if limit > 0 then
            lines[#lines + 1] = string.format(
                L("Spent on deals this visit: %s of %s."),
                U.money(F.Engine.spent or 0),
                U.money(limit * 10000)
            )
        end
        if (F.AH.forced or 0) > 0 then
            lines[#lines + 1] = string.format(
                L("The auction house throttle was stuck %d times; ForeverFlip went on after 5 seconds."),
                F.AH.forced
            )
        end
        UI.safetyText:SetText(table.concat(lines, "\n"))
    end

    -- The client did not hand over any saved data. On a first install that is normal; otherwise the
    -- file was not read, and playing on would overwrite it at logout. The player decides.
    function UI.noSavedData()
        if not StaticPopupDialogs or not StaticPopup_Show then
            F.Log.add(
                "info",
                L("No saved data was loaded. If you used ForeverFlip before, type /reload now."),
                { chat = true }
            )
            return
        end
        StaticPopupDialogs.FOREVERFLIP_NO_DATA = {
            text = L(
                "ForeverFlip found no saved data.\n\nFirst time? Press Continue.\n\nUsed it before? The game did not read the file: press Reload. Playing on would replace your history at logout."
            ),
            button1 = L("Reload"),
            button2 = L("Continue"),
            OnAccept = function()
                if ReloadUI then
                    ReloadUI()
                end
            end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = false,
        }
        StaticPopup_Show("FOREVERFLIP_NO_DATA")
    end

    -- Which Settings page shows (UI.SETTING_PAGES); UI.show calls it for settings:<page>.
    function UI.setSettingsFrame(id)
        if not UI.settingFrames or not UI.settingFrames[id] then
            id = "general"
        end
        UI.settingsTab = id
        if UI.placeSettingsBar then
            UI.placeSettingsBar(id)
        end
        for key, frame in pairs(UI.settingFrames or {}) do
            if key == id then
                frame:Show()
            else
                frame:Hide()
            end
        end
    end

    -- Key bindings: click a button, press the key. Right-click clears; Escape cancels.
    UI.BINDINGS = {
        { "FOREVERFLIP_BUY", "Buy or confirm the selected deal" },
        { "FOREVERFLIP_BUY_NEXT", "Buy the next best deal (check, buy, confirm)" },
        { "FOREVERFLIP_POST", "Post next bought (then Post all)" },
        { "FOREVERFLIP_CANCEL", "Cancel the next undercut auction" },
        { "FOREVERFLIP_SCAN", "Full scan" },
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
            local key = button(p, "", 170, function()
                UI.captureKey(b[1])
            end)
            key:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, y - 2)
            UI.common.bindKeyButton(key, b[1], i)
        end
        local below = -28 - #UI.BINDINGS * 30
        heading(p, "How to set a key", 12, below - 14)
        UI.keyText = text(p, "GameFontHighlight")
        UI.keyText:SetPoint("TOPLEFT", p, "TOPLEFT", 14, below - 38)
        UI.keyText:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, below - 38)
        UI.keyText:SetSpacing(4)
        UI.keyText:SetText(
            L(
                "Click a button, then press the key (with Shift, Ctrl or Alt if you like). Right-click clears a key; Escape cancels. The same keys are in the game's Key Bindings window under AddOns."
            )
        )
    end

    -- Sharing full scans with other players.
    function UI.createShareSettings(p)
        heading(p, "Automatic", 12, -6)
        -- Short labels; the whole sentence is the tooltip.
        local function toggle(row, setting, label, body)
            return checkRow(p, 14, -26 - row * 26, label, body, F.db.settings[setting], function(self)
                F.db.settings[setting] = self:GetChecked() and true or false
            end)
        end
        toggle(
            0,
            "shareReceive",
            "Accept scans from guild and group",
            "Accept full scans shared by guild and group members"
        )
        toggle(1, "shareAuto", "Send my scans to the guild", "Send my full scans to the guild after each scan")
        toggle(
            2,
            "rawScans",
            "Keep scans for ForeverFlip Sync",
            "Keep my full scans for the ForeverFlip Sync helper (community data)"
        )
        local channel = toggle(
            3,
            "shareChannel",
            "Share with the whole realm",
            "Share full scans with every ForeverFlip user of the realm"
        )
        channel:HookScript("OnClick", function(self)
            if self:GetChecked() then
                F.Share.join()
            else
                F.Share.leave()
            end
        end)

        local send = heading(p, "Send my price history", 12, -140)
        -- What is sent, in the heading's tooltip instead of a paragraph on the page.
        local about = CreateFrame("Frame", nil, p)
        about:SetAllPoints(send)
        hint(
            about,
            "Send my price history",
            "What is shared is your price history of the last 7 days (every full scan of those days, by day: cheapest and usual price, units listed and seen sold) and the prices of your last scan. Received history fills the other player's days and sales data and gives a fresh usual price when theirs is older. It never creates deals by itself, and the other player needs ForeverFlip too."
        )
        local to = text(p, "GameFontHighlight")
        to:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -168)
        to:SetText(L("Send to:"))
        UI.shareGuild = button(p, "Guild", 90, function()
            local _, why = F.Share.send("GUILD")
            F.Engine.notify(why)
        end)
        UI.shareGuild:SetPoint("LEFT", to, "RIGHT", 10, 0)
        UI.shareGroup = button(p, "Group", 90, function()
            local _, why = F.Share.send((IsInRaid and IsInRaid()) and "RAID" or "PARTY")
            F.Engine.notify(why)
        end)
        UI.shareGroup:SetPoint("LEFT", UI.shareGuild, "RIGHT", 4, 0)
        UI.shareWhisper = button(p, "Send", 80, function()
            local _, why = F.Share.send("WHISPER", UI.shareName:GetText())
            F.Engine.notify(why)
        end)
        UI.shareWhisper:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, -163)
        UI.shareName = editbox(p, 120)
        UI.shareName:SetPoint("RIGHT", UI.shareWhisper, "LEFT", -8, 0)
        local whisper = text(p, "GameFontHighlight")
        whisper:SetPoint("RIGHT", UI.shareName, "LEFT", -10, 0)
        whisper:SetText(L("Player:"))
        UI.shareExport = button(p, "Export as text", 140, function()
            local snap = F.Share.snapshot()
            if not snap then
                F.Engine.notify("no_scan")
                return
            end
            UI.showText(
                L("Last full scan as text: press Ctrl+A, then Ctrl+C, and send it to a friend."),
                F.Share.encode(snap)
            )
        end)
        UI.shareExport:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -194)
        UI.shareImport = button(p, "Import text", 140, function()
            UI.showText(L("Paste a shared scan (Ctrl+V), then press Import."), "", function(textValue)
                local merged, why = F.Share.import(textValue)
                F.Engine.notify(merged and "share_received" or why)
                return merged ~= nil
            end)
        end)
        UI.shareImport:SetPoint("LEFT", UI.shareExport, "RIGHT", 4, 0)

        heading(p, "Status", 12, -232)
        UI.shareStatusPage = p
        UI.shareLines = {}
    end

    -- The status as a table of two columns: gold labels in one column, the facts beside them, one fact
    -- a line, so no line runs over into the next (one string with the label in front wrapped
    -- "Full scans waiting for the helper" under the label). A faint band marks every second group.
    local SHARE_TOP, SHARE_LINE, SHARE_LABEL = -256, 20, 116
    local function shareLine(n)
        local row = UI.shareLines[n]
        if row then
            return row
        end
        local p = UI.shareStatusPage
        local y = SHARE_TOP - (n - 1) * SHARE_LINE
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
        row.value:SetWordWrap(false)
        UI.shareLines[n] = row
        return row
    end

    local function grey(s)
        return UI.C.dim .. s .. "|r"
    end

    -- groups: { { label, { value, ... } }, ... }. UI.shareStatus keeps the same as plain text.
    local function showShare(groups)
        local n, plain = 0, {}
        for g, group in ipairs(groups) do
            for i, value in ipairs(group[2]) do
                n = n + 1
                local row = shareLine(n)
                row.label:SetText(i == 1 and L(group[1]) or "")
                row.value:SetText(value)
                row.band:SetShown(g % 2 == 1)
                row.label:Show()
                row.value:Show()
                plain[#plain + 1] = (i == 1 and L(group[1]) or "") .. "  " .. value
            end
        end
        for i = n + 1, #UI.shareLines do
            local row = UI.shareLines[i]
            row.band:Hide()
            row.label:Hide()
            row.value:Hide()
        end
        UI.shareStatus = table.concat(plain, "\n")
    end

    function UI.refreshShare()
        local groups = {}
        local update = F.Raw.updateText()
        if update then
            groups[#groups + 1] = { "Update", { update } }
        end
        local left, items = F.Share.messagesLeft()
        if items then
            groups[#groups + 1] = { "Sending", { string.format(L("%d items, %d messages left"), items, left) } }
        end
        local community = F.Raw.community
        local official = F.Raw.official(F.Engine.scope())
        if official then
            groups[#groups + 1] =
                { "Blizzard", { string.format(L("Auction data of this house from %s"), UI.age(official)) } }
        elseif community and community.generated then
            -- Downloaded (by the helper, read at /reload) and published (by the data repository) are two
            -- different moments; each is shown with its own time.
            local here = community.scopes and community.scopes[F.Engine.scope()]
            local facts = {
                string.format(L("%d scans, downloaded by the helper %s"), community.scans, UI.age(community.generated)),
            }
            if here and here.publishedAt then
                facts[#facts + 1] = string.format(L("published %s"), UI.age(here.publishedAt))
            end
            groups[#groups + 1] = { "Community", facts }
            local house
            if here and here.reason then
                house = grey(string.format(L("No community price yet: %s."), here.reason))
            elseif not here or here.scans == 0 then
                house = grey(L("No community price yet: no scan of this auction house is published."))
            elseif here.own >= here.scans then
                house = grey(L("No community price yet: only your own scans are published, and you have them."))
            else
                house = string.format(
                    L("%d scans by others, %d new, the newest %s"),
                    here.scans - here.own,
                    here.merged,
                    UI.age(here.newest)
                )
            end
            local houseFacts = { house }
            -- How many players' scans the community price rests on: each one more makes it better.
            if here and here.sharers and here.sharers > 0 then
                houseFacts[#houseFacts + 1] = string.format(L("%d players share scans of this house"), here.sharers)
                if not F.db.settings.rawScans then
                    houseFacts[#houseFacts + 1] =
                        grey(L("Add yours: turn on Keep my full scans for the ForeverFlip Sync helper"))
                end
            end
            groups[#groups + 1] = { "This house", houseFacts }
        else
            groups[#groups + 1] = { "Community", { grey(L("none: run the ForeverFlip Sync helper to get it")) } }
        end
        -- What the helper did with the player's own scans (it lists the ones it shared, read at /reload).
        local shared, newest = F.Raw.sharedSummary()
        local own = {}
        if shared > 0 then
            own[#own + 1] =
                string.format(L("Shared by the helper: %d of your scans, the newest %s"), shared, UI.age(newest))
        end
        if F.db.settings.rawScans then
            local saved = F.Raw.saved()
            own[#own + 1] = #saved > 0 and string.format(L("Full scans waiting for the helper: %d"), #saved)
                or L("all are shared")
        end
        if #own > 0 then
            groups[#groups + 1] = { "My scans", own }
        end
        if #F.Share.received > 0 then
            local got = {}
            for i = 1, math.min(3, #F.Share.received) do
                local r = F.Share.received[i]
                got[#got + 1] = string.format(L("%s (%d items, %s)"), r.from, r.items, UI.age(r.at))
            end
            groups[#groups + 1] = { "Received", got }
        else
            groups[#groups + 1] = { "Received", { grey(L("nothing yet")) } }
        end
        showShare(groups)
        local busy = #F.Share.outbox > 0
        UI.shareGuild:SetEnabled(not busy and F.Scan.last ~= nil)
        UI.shareGroup:SetEnabled(not busy and F.Scan.last ~= nil)
        UI.shareWhisper:SetEnabled(not busy and F.Scan.last ~= nil)
        UI.shareExport:SetEnabled(F.Scan.last ~= nil)
    end

    function UI.createGeneralSettings(p)
        -- { setting, short label, kind, column, full explanation (tooltip) }
        local fields = {
            { "vendorMinProfit", "Vendor deal", "money", 1, "Minimum profit of a vendor deal, per unit" },
            { "minProfit", "Resale", "money", 1, "Minimum profit of a resale" },
            { "minROI", "Resale return, %", "percent", 1, "Minimum resale return, %" },
            {
                "sellMinReturn",
                "Selling, % over cost",
                "percent",
                1,
                "Least a sale of your stock brings over its real cost (price paid plus deposits lost on reposts), %: posts never go below it",
            },
            { "spendShare", "One deal, % of money", "percent", 2, "Money one deal may use, %" },
            { "itemShare", "One item, % of money", "percent", 2, "Money one item may hold (stock and new resale), %" },
            { "alertMinProfit", "Sound notice from", "money", 1, "Smallest profit with a sound notice" },
            {
                "undercutPercent",
                "Undercut, %",
                "percent",
                2,
                "How far below the cheapest other seller your posts go, %. 0 = one price step below them. Used when you post and when Undercuts reposts.",
            },
            {
                "minPricePercent",
                "Never post below, %",
                "percent",
                2,
                "Minimum posting price as a percentage of the usual price. 0 = only the break-even price of your stock limits it.",
            },
            {
                "maxPricePercent",
                "Ignore sellers above, %",
                "percent+",
                2,
                "When the cheapest seller asks more than this % of the usual price, post at the usual price instead of just under them. 0 = always follow the cheapest seller.",
            },
            -- The Market reset's own limits (also on its Deals page): sections 3 and 4, under Limits.
            { "medianItemGold", "Per item, g", "gold", 3, "Gold one item may take in this strategy" },
            { "medianDayGold", "Per day, g", "gold", 3, "Gold this strategy may spend in a day (0 turns it off)" },
            {
                "medianShare",
                "% of gold",
                "percent",
                4,
                "Share of the money on hand this strategy may use, % (0 turns it off)",
            },
            {
                "vendorMinDeal",
                "Total profit per deal",
                "money",
                1,
                "Minimum total profit across the entire vendor deal",
            },
            { "vendorMinROI", "Minimum return, %", "percent", 1, "Minimum return on the entire vendor deal" },
            {
                "dealMinProfit",
                "Every deal",
                "money",
                1,
                "Every deal, whatever its kind, must bring at least this much in all. It raises the resale, vendor, disenchant and bid limits that are lower. 0 = off",
            },
            {
                "dealMinROI",
                "Every deal, return %",
                "percent",
                1,
                "Every deal must return at least this share of its cost. It raises the resale and vendor returns that are lower. 0 = off",
            },
        }
        -- The eight thresholds a preset sets live on the Presets page, under its buttons.
        local presetPage = UI.settingFrames and UI.settingFrames.presets
        local inPreset = {}
        for key in pairs(presetPage and F.Data.PRESETS.careful or {}) do
            inPreset[key] = true
        end
        -- The Every deal limits stand beside each kind's own, under the vendor ones.
        if presetPage then
            inPreset.dealMinProfit, inPreset.dealMinROI = true, true
        end
        local COL = { 12, 326 }
        local WIDTH = 296
        heading(p, "Deal rules", COL[1], -6, WIDTH)
        heading(p, "Selling prices", COL[2], -6, WIDTH)
        UI.settingBoxes = {}
        UI.generalBoxes = UI.settingBoxes
        local rows = { 0, 0 }
        local presetRows = { 0, 0 }
        for i, f in ipairs(fields) do
            if inPreset[f[1]] then
                local col = (f[1]:find("^vendor") or f[1]:find("^deal")) and 2 or 1
                -- Leave a clear band below the profile buttons before the first draft field.
                settingBox(presetPage, f, COL[col], -138 - presetRows[col] * 26, WIDTH, i, UI.settingBoxes)
                presetRows[col] = presetRows[col] + 1
            elseif f[4] <= 2 then
                settingBox(p, f, COL[f[4]], -30 - rows[f[4]] * 26, WIDTH, i, UI.settingBoxes)
                rows[f[4]] = rows[f[4]] + 1
            end
        end

        -- Limits under the profit and money boxes, then the Market reset and the posting duration.
        local top = -30 - math.max(rows[1], rows[2]) * 26 - 8
        UI.createSafetySettings(p, top, COL, WIDTH)
        top = top - 22 - 2 * 26 - 8
        heading(p, "Market reset", COL[1], top, WIDTH)
        heading(p, "Posting", COL[2], top, WIDTH)
        rows = { 0, 0 }
        for i, f in ipairs(fields) do
            if f[4] > 2 then
                local col = f[4] - 2
                settingBox(p, f, COL[col], top - 22 - rows[col] * 26, WIDTH, i, UI.settingBoxes)
                rows[col] = rows[col] + 1
            end
        end
        -- The duration of new posts, the same setting as the Duration buttons of the Selling page.
        local y = top - 22 - rows[2] * 26
        local durationLabel = text(p, "GameFontHighlight")
        durationLabel:SetPoint("TOPLEFT", p, "TOPLEFT", COL[2], y - 4)
        durationLabel:SetText(L("Auction duration, h"))
        UI.settingDurations = {}
        for i, d in ipairs({ { 1, 1 }, { 2, 2 }, { 3, 3 }, { 0, 0 } }) do
            local b = button(p, UI.durationLabel(d[1]), i == 4 and 50 or 34, function()
                F.db.settings.duration = d[2]
                F.Engine.changed()
                UI.refreshGeneralSettings()
                UI.refresh()
            end)
            b.value = d[2]
            hint(
                b,
                "Auction duration, h",
                "How long new posts stay up. Auto picks it from the item's sales. The Selling page has the same buttons."
            )
            UI.settingDurations[i] = b
        end
        -- Laid out from the right edge of the column, like the boxes.
        UI.settingDurations[4]:SetPoint("TOPRIGHT", p, "TOPLEFT", COL[2] + WIDTH, y)
        for i = 3, 1, -1 do
            UI.settingDurations[i]:SetPoint("RIGHT", UI.settingDurations[i + 1], "LEFT", -2, 0)
        end
        -- Bottom: Save or discard numeric drafts, on whichever of Trading and Profile is open.
        -- Keep the action bar above every Settings page. It must remain available when a player
        -- changes page with a numeric draft still waiting to be saved.
        local shell = UI.pages and UI.pages.settings or (p.GetParent and p:GetParent()) or p
        local bar = CreateFrame("Frame", nil, shell)
        UI.settingsBar = bar
        bar:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
        bar:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
        bar:SetHeight(34)
        p:SetScript("OnShow", UI.refreshGeneralSettings)
        if presetPage then
            presetPage:SetScript("OnShow", UI.refreshGeneralSettings)
        end
        local line = bar:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 0.82, 0, 0.25)
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, 0)
        line:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, 0)
        UI.saveButton = button(bar, "Save", 90, UI.saveSettings)
        UI.saveButton:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 6)
        UI.discardButton = button(bar, "Discard", 90, UI.discardChanges)
        UI.discardButton:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 102, 6)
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
                        changed and "Saves the boxes you changed."
                            or "No box was changed. Check boxes and presets are saved at once."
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
        -- The Presets page holds eight of the boxes: a Save of its own, the same action. UI.saveButton
        -- is the one on the open page.
        local generalSave, presetSave = UI.saveButton, nil
        if presetPage then
            presetSave = button(presetPage, "Save", 90, generalSave:GetScript("OnClick"))
            presetSave:SetPoint("BOTTOMLEFT", presetPage, "BOTTOMLEFT", 8, 6)
            presetSave:SetMotionScriptsWhileDisabled(true)
            presetSave:SetScript("OnEnter", generalSave:GetScript("OnEnter"))
            presetSave:SetScript("OnLeave", generalSave:GetScript("OnLeave"))
            UI.presetSave = presetSave
            UI.presetDiscard = button(presetPage, "Discard", 90, UI.discardChanges)
            UI.presetDiscard:SetPoint("BOTTOMLEFT", presetPage, "BOTTOMLEFT", 102, 6)
            UI.presetDiscard:SetMotionScriptsWhileDisabled(true)
        end
        local generalDiscard = UI.discardButton
        function UI.placeSettingsBar(id)
            UI.saveButton = id == "presets" and presetSave or generalSave
            UI.discardButton = id == "presets" and UI.presetDiscard or generalDiscard
            local changed = UI.settingsChanged()
            generalSave:SetEnabled(changed)
            UI.discardButton:SetEnabled(changed)
            if presetSave then
                presetSave:SetEnabled(changed)
            end
            local edits = id == "general" or id == "presets"
            if not edits and changed then
                local active = UI.settingFrames[id] or p
                bar:ClearAllPoints()
                bar:SetPoint("BOTTOMLEFT", active, "BOTTOMLEFT", 0, 0)
                bar:SetPoint("BOTTOMRIGHT", active, "BOTTOMRIGHT", 0, 0)
            elseif edits then
                bar:ClearAllPoints()
                bar:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
                bar:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
            end
            -- Profile has its own copy of the bar inside the page, so the shared bar stays hidden
            -- there while it can still follow drafts on every other page.
            bar:SetShown(id ~= "presets" and (edits or changed))
        end
        UI.loadSettings()
    end

    function UI.loadSettings(only)
        for _, e in ipairs(UI.settingBoxes) do
            local key, kind = e.field[1], e.field[3]
            if not only or only[key] ~= nil then
                local v = F.db.settings[key] or 0
                if kind == "money" then
                    e:SetText(U.plainMoney(v))
                elseif kind == "gold" then
                    e:SetText(string.format("%g", tonumber(v) or 0))
                else
                    -- The percent as saved (2.5, not 3): Save reads every box again, so a rounded one
                    -- would change a setting the player did not touch.
                    e:SetText(string.format("%g", v * 100))
                end
                e.saved = e:GetText()
            end
        end
        if only then
            UI.updateSave()
        else
            UI.loadSafety()
        end
        UI.refreshPreset()
    end

    -- General shown again: the boxes nobody is typing in show the saved values (the Market reset limits
    -- may have been changed on their Deals page), and the duration buttons the current one.
    function UI.refreshGeneralSettings()
        for _, b in ipairs(UI.settingDurations or {}) do
            b:SetText(L(UI.durationLabel(b.value)))
            b:SetEnabled(F.db.settings.duration ~= b.value)
        end
        local typed = {}
        for _, list in ipairs({ UI.settingBoxes or {}, UI.safetyBoxes or {} }) do
            for _, e in ipairs(list) do
                if e.saved ~= nil and e:GetText() ~= e.saved then
                    typed[e] = e:GetText()
                end
            end
        end
        UI.loadSettings()
        for e, value in pairs(typed) do
            e:SetText(value)
        end
        UI.updateSave()
    end

    -- Automation: what ForeverFlip does by itself while the auction house is open, and the notices.
    -- { setting, label, explanation }, or { heading }; the sniper goes through Deals.setSniper.
    local AUTO_OPTIONS = {
        { "Background work" },
        {
            "backgroundSearch",
            "Search in the background",
            "Off: Forever Flip searches the auction house only when you click. The quick check of found deals, the sniper, automatic checks and repeated scans wait, so other addons can post without waiting for our searches.",
        },
        { "autoScan", "Full scan every 15 minutes", "Full scan every 15 minutes while the auction house is open" },
        {
            "autoVerify",
            "Check deals automatically",
            "Check found deals on the auction house automatically (one search per second)",
        },
        { "sniper", "Sniper between scans", "Sniper: between scans, re-read the items most often near a deal" },
        {
            "sniperNoGear",
            "Sniper ignores equipment",
            "The sniper and the quick scan skip weapons and armor, except those on the shopping list",
        },
        {
            "learnBrowsing",
            "Learn from my searches",
            "Learn prices and deals from my own searches in the Buy tab",
        },
    }

    -- Display: what ForeverFlip adds to the game's own windows and how its lists look.
    local DISPLAY_OPTIONS = {
        { "In the game" },
        { "tooltipPrices", "Prices in item tooltips", "Price history from the scans in item tooltips" },
        { "highlight", "Mark deals in the Buy tab", "Mark deals in the game's Buy tab" },
        {
            "merchantWindow",
            "Forever Flip merchant window",
            "Open merchants on Forever Flip's window. Off: the game's own window, with a Forever Flip button beside it.",
        },

        {
            "minimapButton",
            "Minimap button",
            "A button on the minimap; where the game has an add-on list by the minimap, ForeverFlip is in it either way",
        },
        {
            "windowEdgeDock",
            "Allow window behind screen edge",
            "Let the window tuck partly offscreen like TSM. Right-click its header to restore it.",
        },
        { "Lists" },
        {
            "hideUnlearned",
            "Learned recipes only",
            "Crafting lists only the recipes this character has learned. The Crafting page has the same switch.",
        },
    }

    function UI.optionSet(setting, on)
        if setting == "sniper" then
            F.Deals.setSniper(on)
        elseif setting == "belowMin" then
            F.db.settings.belowMin = on and "hold" or "min"
        else
            F.db.settings[setting] = on
            if setting == "minimapButton" and UI.updateMinimap then
                UI.updateMinimap()
            end
            if setting == "sniperNoGear" and on then
                F.Sniper.dropSkipped()
            end
        end
    end

    -- Builds a page of options from the top; returns the y under the last row.
    local function optionPage(p, list, step)
        step = step or OPTION_STEP
        local y = -6
        p.optionBoxes = {}
        for _, o in ipairs(list) do
            if not o[2] then
                heading(p, o[1], 12, y)
                y = y - 22
            else
                local box = optionRow(p, y, o[2], o[3], UI.optionChecked(o[1]), function(self)
                    UI.optionSet(o[1], self:GetChecked() and true or false)
                    UI.refresh()
                end)
                box.setting = o[1]
                p.optionBoxes[#p.optionBoxes + 1] = box
                if o[1] == "sniper" then
                    UI.sniperBox = box
                end
                y = y - step
            end
        end
        p:SetScript("OnShow", function(self)
            for _, b in ipairs(self.optionBoxes) do
                b:SetChecked(UI.optionChecked(b.setting))
            end
        end)
        return y - 8
    end

    function UI.createAutoSettings(p)
        -- Scanning is kept to its own page so alert rules stay together under Alerts.
        local y = optionPage(p, AUTO_OPTIONS, 30)
        local note = text(p, "GameFontHighlightSmall")
        note:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y)
        note:SetPoint("RIGHT", p, "RIGHT", -14, 0)
        note:SetJustifyH("LEFT")
        note:SetText(UI.C.dim .. L("The smallest profit for a deal notice is set on Profile.") .. "|r")
    end

    function UI.createDisplaySettings(p)
        -- Display has six explanatory rows plus the language and interface
        -- controls. Use the compact row pitch here so the complete page stays
        -- inside the fixed Classic window at 90% scale.
        local y = optionPage(p, DISPLAY_OPTIONS, 30)
        -- Window size, language and interface: a label and its buttons a row each, under one rule.
        -- Headings with their own rules ran through the buttons of the row above.
        y = y - 70
        local rule = p:CreateTexture(nil, "ARTWORK")
        rule:SetColorTexture(1, 0.82, 0, 0.25)
        rule:SetHeight(1)
        rule:SetPoint("TOPLEFT", p, "TOPLEFT", 12, y)
        rule:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, y)
        y = y - 8
        local function rowLabel(label, rowY)
            local t = text(p, "GameFontNormal")
            t:SetPoint("TOPLEFT", p, "TOPLEFT", 14, rowY - 5)
            t:SetText(L(label))
            return t
        end
        rowLabel("Window size", y)
        UI.scaleButtons = {}
        local function syncScale()
            local now = UI.windowScale()
            for _, b in ipairs(UI.scaleButtons) do
                b:SetEnabled(math.abs(b.scale - now) > 0.001)
            end
        end
        for i, scale in ipairs(UI.SCALES) do
            local b = button(p, string.format("%d%%", math.floor(scale * 100 + 0.5)), 60, function(self)
                F.db.settings.windowScale = self.scale
                UI.applyScale()
                syncScale()
                UI.refresh()
            end)
            b.scale = scale
            b:SetPoint("TOPLEFT", p, "TOPLEFT", 150 + (i - 1) * 64, y)
            UI.scaleButtons[i] = b
        end
        syncScale()
        local was = p:GetScript("OnShow")
        p:SetScript("OnShow", function(self)
            if was then
                was(self)
            end
            syncScale()
        end)
        y = y - 28
        rowLabel("Language", y)
        local en = button(p, "English", 90, function()
            F.db.settings.language = "en"
            F.Engine.notify("reload")
        end)
        en:SetPoint("TOPLEFT", p, "TOPLEFT", 150, y)
        local uk = button(p, "Українська", 90, function()
            F.db.settings.language = "uk"
            F.Engine.notify("reload")
        end)
        uk:SetPoint("LEFT", en, "RIGHT", 4, 0)
        local syncStyle = F.interfaceOptions(p, button)
        y = y - 28
        rowLabel("Interface", y)
        UI.modernButton:ClearAllPoints()
        UI.warcraftButton:ClearAllPoints()
        UI.classicButton:ClearAllPoints()
        UI.modernButton:SetPoint("TOPLEFT", p, "TOPLEFT", 150, y)
        UI.warcraftButton:SetPoint("LEFT", UI.modernButton, "RIGHT", 4, 0)
        UI.classicButton:SetPoint("LEFT", UI.warcraftButton, "RIGHT", 4, 0)
        local onShow = p:GetScript("OnShow")
        p:SetScript("OnShow", function(self)
            onShow(self)
            syncStyle()
        end)
        hint(en, "Language (applies after /reload)", "Language (applies after /reload)")
        hint(uk, "Language (applies after /reload)", "Language (applies after /reload)")
    end

    -- Data: what ForeverFlip learned, and the two clean starts (the settings, or everything else).
    function UI.createDataSettings(p)
        heading(p, "What ForeverFlip learned", 12, -6)
        UI.safetyText = text(p, "GameFontHighlightSmall")
        UI.safetyText:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -30)
        UI.safetyText:SetPoint("RIGHT", p, "RIGHT", -14, 0)
        UI.safetyText:SetHeight(130)
        UI.safetyText:SetJustifyH("LEFT")
        UI.safetyText:SetJustifyV("TOP")

        local function section(y, title, about, label, onClick)
            heading(p, title, 12, y)
            local t = text(p, "GameFontHighlightSmall")
            t:SetPoint("TOPLEFT", p, "TOPLEFT", 14, y - 22)
            t:SetPoint("TOPRIGHT", p, "TOPRIGHT", -14, y - 22)
            t:SetJustifyH("LEFT")
            t:SetText(L(about))
            local b = button(p, label, 190, onClick)
            b:SetPoint("TOPLEFT", p, "TOPLEFT", 12, y - 52)
            return b
        end
        UI.resetSettingsButton = section(
            -156,
            "Settings",
            "Restores Safe start and turns on the sniper. Prices, sales, journals, language and key bindings stay.",
            "Reset settings...",
            function()
                UI.confirmResetSettings()
            end
        )
        UI.resetDataButton = section(
            -234,
            "Saved data",
            "Forgets every price, sale, journal and position and starts learning the market anew. Your settings stay. The interface reloads.",
            "Reset all data...",
            function()
                UI.confirmReset()
            end
        )
        -- Rows removed from Advisor's tabs by right-click (Advisor.hideRow) come back here.
        UI.advisorRestore = section(
            -312,
            "Advisor rows",
            "Shows again every row you removed from Advisor's tabs by right-click.",
            "Bring back",
            function()
                F.Advisor.hiddenRows(true)
                F.Engine.notify("saved")
                UI.refresh()
                UI.advisorRestore:SetEnabled(false)
            end
        )
        heading(p, "Community", 12, -390)
        local about = text(p, "GameFontHighlightSmall")
        about:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -414)
        about:SetJustifyH("LEFT")
        about:SetText(UI.common.communityText())
        UI.githubButton = button(p, "GitHub", 90, function()
            UI.common.showLink("github")
        end)
        UI.githubButton:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -410)
        UI.discordButton = button(p, "Discord", 90, function()
            UI.common.showLink("discord")
        end)
        UI.discordButton:SetPoint("RIGHT", UI.githubButton, "LEFT", -4, 0)
        UI.guideButton = button(p, "Guide", 80, function()
            UI.showGuide()
        end)
        UI.guideButton:SetPoint("RIGHT", UI.discordButton, "LEFT", -4, 0)
        about:SetPoint("RIGHT", UI.guideButton, "LEFT", -10, 0)
        p:SetScript("OnShow", function()
            UI.advisorRestore:SetEnabled(F.Advisor.hiddenRows() > 0)
            UI.refreshSafety()
        end)
    end

    -- Settings back to a new profile's (Data.resetSettings), asked first.
    function UI.resetSettings()
        if F.db.settings.sniper then
            F.Deals.setSniper(false)
        end
        F.Data.resetSettings(F.db)
        F.Scan.onSettings()
        UI.applyScale()
        UI.loadSettings()
        UI.refreshGeneralSettings()
        F.Engine.notify("saved")
        UI.refresh()
    end

    function UI.confirmResetSettings()
        if not StaticPopupDialogs or not StaticPopup_Show then
            return
        end
        StaticPopupDialogs.FOREVERFLIP_RESET_SETTINGS = {
            text = L(
                "Put every Forever Flip setting back as on a new profile?\n\nThresholds, limits and options return to the Safe start profile. Your data, language and key bindings stay."
            ),
            button1 = L("Reset"),
            button2 = L("Cancel"),
            OnAccept = UI.resetSettings,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
        }
        StaticPopup_Show("FOREVERFLIP_RESET_SETTINGS")
    end
end)
