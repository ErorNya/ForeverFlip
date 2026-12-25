-- ForeverFlip v3.5.0-beta.1 (UI/UITab.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- ForeverFlip window: auction house tab, attach, mailbox button and age text.
    -- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
    -- earlier UI files come through UI.shared.
    local UI = ForeverFlip.UI
    local S = UI.shared
    local F = S.F
    local U = S.U
    local L = S.L

    UI.tabShown = UI.common.tabShown

    function UI.attach()
        F.Log.phase("attachPasses")
        UI.awaitingHouse = not AuctionHouseFrame or nil
        if UI.tab then
            UI.tabShown()
            return
        end
        if not AuctionHouseFrame then
            return
        end
        UI.create()
        local lib = LibStub and LibStub("LibAHTab-1-0", true)
        if lib and lib.CreateTab then
            local ok = pcall(function()
                lib:CreateTab("ForeverFlip", UI.frame, "ForeverFlip", "ForeverFlip")
            end)
            if ok then
                UI.tab, UI.tabLib = lib, lib
                -- Rechecked each time the auction house opens, on a frame of our own (other addons
                -- add their tabs on the same event, some a moment later).
                UI.tabLibRoot = CreateFrame("Frame", nil, AuctionHouseFrame)
                UI.tabLibRoot:SetSize(1, 1)
                UI.tabLibRoot:SetScript("OnShow", UI.tabShown)
                UI.tabShown()
                return
            end
        end
        -- Without LibAHTab (it comes with Auctionator or TSM) the tab is built the way LibAHTab builds
        -- it: the button sits on a plain frame after the game's last tab, not on AuctionHouseFrame.
        -- Any step that fails falls back to a plain button, so the page stays reachable.
        local tabs = AuctionHouseFrame.Tabs
        local root = CreateFrame("Frame", nil, AuctionHouseFrame)
        root:SetSize(10, 10)
        UI.tabRoot = root
        if tabs and #tabs > 0 then
            root:SetPoint("TOPLEFT", tabs[#tabs], "TOPRIGHT")
        else
            root:SetPoint("TOPLEFT", AuctionHouseFrame, "BOTTOMLEFT", 20, 0)
        end
        local function call(f, ...)
            if f then
                pcall(f, ...)
            end
        end
        local ok, b = pcall(function()
            local tab = CreateFrame("Button", "ForeverFlipTab", root, "AuctionHouseFrameDisplayModeTabTemplate")
            tab:SetText("Forever Flip")
            if PanelTemplates_TabResize then
                PanelTemplates_TabResize(tab, 20, nil, 70)
            end
            UI.skin("tab", tab)
            return tab
        end)
        if not ok or not b then
            F.Engine.report("AH tab: " .. tostring(b))
            b = CreateFrame("Button", "ForeverFlipTabButton", root, "UIPanelButtonTemplate")
            b:SetSize(100, 22)
            b:SetText("Forever Flip")
            UI.skin("button", b)
        end
        b:SetPoint("TOPLEFT", root, "TOPLEFT", 3, 0)
        call(PanelTemplates_DeselectTab, b)
        UI.frame:Hide()
        b:SetScript("OnClick", function()
            call(AuctionHouseFrame.SetDisplayMode, AuctionHouseFrame, {})
            AuctionHouseFrame.displayMode = nil
            for _, t in ipairs(tabs or {}) do
                call(PanelTemplates_DeselectTab, t)
            end
            call(PanelTemplates_SelectTab, b)
            -- The house is named in the bottom bar (UI.houseName), not twice: the title stays the addon.
            call(AuctionHouseFrame.SetTitle, AuctionHouseFrame, "Forever Flip")
            UI.frame:Show()
        end)
        if hooksecurefunc and AuctionHouseFrame.SetDisplayMode then
            pcall(hooksecurefunc, AuctionHouseFrame, "SetDisplayMode", function(_, mode)
                if type(mode) == "table" and #mode > 0 then
                    UI.frame:Hide()
                    call(PanelTemplates_DeselectTab, b)
                end
            end)
        end
        UI.tab = b
        root:SetScript("OnShow", UI.tabShown)
        UI.tabShown()
    end

    function UI.refreshPostNext()
        local queue, kept = F.Trade.toPost()
        local approve = UI.common.approvePost(queue, kept)
        UI.postNext.approve = approve
        UI.postNext:SetText(approve and L("Approve once") or L("Post next bought") .. " (" .. #queue .. ")")
        UI.postNext.gate((approve or #queue > 0) and not F.Trade.posting, UI.common.nextPosts(approve, queue))
    end

    -- How long ago a time was: "5 min ago", "3 h ago", "2 d ago".
    function UI.age(at)
        if not U.finite(at) then
            return "?"
        end
        local s = math.max(0, F.Engine.clock() - at)
        if s < 3600 then
            return string.format(L("%d min ago"), math.floor(s / 60))
        elseif s < 2 * 86400 then
            return string.format(L("%d h ago"), math.floor(s / 3600))
        end
        return string.format(L("%d d ago"), math.floor(s / 86400))
    end

    -- One way to say where a post price (F.Trade.quote) comes from, on the tooltip and the Sell page.
end)
