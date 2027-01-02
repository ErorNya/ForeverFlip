-- ForeverFlip v3.5.0-beta.1 (UI/UI.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- Auction-house styled window: a top bar, a category list on the left and a
    -- results table on the right, action buttons at the bottom. Only templates and atlases of the
    -- auction house that are known to exist on WoW Forever are used.
    local F = ForeverFlip
    local U = F.Util
    local L = function(s)
        return F.Locale.text(s)
    end
    local UI = F.UI
    F.UI = UI

    -- The colours of the window, by meaning: every page paints with these, not with raw |cff codes,
    -- so one meaning has one shade. good: profit, ready, the auction route; bad: loss, a problem;
    -- gold: titles and things in progress; dim: secondary text; soft: indented detail lines; warn:
    -- thin data, lost deposits; vendor and purple: the vendor and disenchant routes; info: a price or
    -- a check the player asked for; head: a section heading in a tooltip.
    UI.C = {
        good = "|cff40ff40",
        bad = "|cffff6060",
        gold = "|cffffd100",
        dim = "|cff999999",
        soft = "|cffaaaaaa",
        warn = "|cffffa040",
        vendor = "|cffffb84d",
        purple = "|cffb070ff",
        info = "|cff66ccff",
        head = "|cff8fb8ff",
        white = "|cffffffff",
    }
    function UI.paint(kind, text)
        return UI.C[kind] .. tostring(text) .. "|r"
    end

    -- The sell routes, one colour and name each: the Best columns, the item tooltip and Crafting.
    UI.ROUTE = {
        auction = { UI.C.good, "AH" },
        vendor = { UI.C.vendor, "Vendor" },
        disenchant = { UI.C.purple, "Disenchant" },
    }

    -- Tooltip blocks that weigh options (the routes of an item, the moves on an own auction): each
    -- option a head line, the chosen one marked with ">" and a green word after it, then its detail
    -- indented in grey.
    function UI.optionHead(best, color, label)
        return (best and "> " or "   ") .. color .. L(label) .. "|r"
    end
    function UI.optionMark(best, word)
        return best and ("  " .. UI.C.good .. L(word) .. "|r") or ""
    end
    function UI.optionDetail(s)
        -- Money ends its colour with |r: the grey is taken up again after each amount.
        return "      " .. UI.C.soft .. s:gsub("|r", "|r" .. UI.C.soft) .. "|r"
    end

    -- A share as a whole percent, rounded half up: one rule for every ROI, Sale chance and return shown.
    function UI.pct(x)
        return F.Util.percent(x)
    end
    UI.pctText = UI.common.pctText

    -- The services never reach into UI: they read what the window shows through Engine.screen and
    -- select a row through Engine.emit("select", key).
    local screen = {}
    F.Engine.screenReader = function()
        local f = UI.frame
        screen.frame = f and true or false
        screen.shown = f and f.IsShown and f:IsShown() and true or false
        -- `covers`: our tab stands over the game's pages; the simple window beside them does not.
        screen.covers, screen.simple = screen.shown, false
        screen.allRoute, screen.dealPointer, screen.onlyDeals = nil, nil, nil
        -- LibAHTab is here only with an addon that makes auction tabs (Auctionator, TSM): with our
        -- tab hidden, the game's frame may show that addon's page (AH.playerUse checks its pages).
        screen.otherPage = not screen.covers and UI.tabLib and true or nil
        if not screen.covers and UI.simpleScreen and UI.simpleScreen(screen) then
            return screen
        end
        screen.allRoute = UI.allRoute
        screen.section, screen.filter, screen.selected = UI.section, UI.filter, UI.selected
        screen.selectedAt, screen.buyHoverKey, screen.runOrder = UI.selectedAt, UI.buyHoverKey, UI.runOrder
        screen.onlyDeals = screen.shown and UI.section == "deals" and UI.common.shownDeals() or nil
        if UI.section == "shop" then
            screen.selected = not UI.shopHidden and UI.shopSelected or nil
            screen.selectedAt, screen.buyHoverKey = UI.shopSelectedAt, nil
        end
        screen.order = UI.order
        -- The pointer over the window, its top bar (40 above) and edge included.
        screen.pointer = screen.shown and f.IsMouseOver and f:IsMouseOver(40, -10, -10, 10) and true or false
        -- The Deals footer: a checked deal holds the scans only with the pointer there (D.dealHolding).
        local bar = UI.dealBar
        screen.dealPointer = screen.pointer and bar and bar:IsVisible() and bar:IsMouseOver() and true or false
        return screen
    end

    UI.scanClick = UI.common.scanClick

    F.Engine.listen("select", function(key)
        UI.selected = key
    end)

    local ROW = 20
    -- The Buy tab's category list (AuctionHouseFrame.CategoriesList) is 168 wide: its art (138) and a
    -- scroll bar beside it. ForeverFlip's menu has no scroll bar, so the list ends with the art.
    local LEFT_WIDTH = 144

    local MESSAGES = {
        nothing_to_post = "Nothing bought for resale is waiting in the bags.",
        keep_point = "Point at an item in your bags or in a list first, then press the key.",
        key_refused = "The game did not take that key. Try another one.",
        click_needs_alt = "Hold Alt and click with the left or right button, or press a key.",
        click_is_the_games = "The left and right mouse buttons cannot be a shortcut here. Press a key or another button.",
        over_limits = "Your selling limits keep the rest in the bags. Approve once on the Selling page posts one anyway.",
        nothing_undercut = "No undercut auction worth reposting. Press Check prices first.",
        bid_placed = "Bid placed. If nobody bids more, the item arrives by mail when the auction ends.",
        bid_won = "Auction won: the item is booked as stock.",
        bid_bought = "Bought out: the item arrives by mail.",
        nothing_to_bid = "That bid is no longer open.",
        hidden = "The item is hidden: it is no longer offered for sale.",
        unhidden = "The item is back in the list for sale.",
        share_queued = "Sending the scan...",
        share_sent = "Scan sent.",
        share_declined = "Not sent: the scan is already there, or shared scans are not accepted.",
        share_no_answer = "Not sent: nobody answered. A scan this large needs Forever Flip 0x38 or newer on the other side.",
        share_no_player = "No player with that name is online. In WoW Forever write the surname too.",
        share_writing = "Writing the scan as text. It opens when it is ready.",
        share_reading = "Reading the shared scan. A message says when its prices are in.",
        share_received = "A shared scan was added to the price history.",
        share_invalid = "This text is not a Forever Flip scan.",
        share_too_large = "The scan is too large to share: receivers take at most 5000 parts.",
        other_realm = "The shared scan is from another realm.",
        old = "The shared scan is more than 7 days old.",
        duplicate = "This scan is already in the history.",
        no_guild = "You are not in a guild.",
        no_channel = "Join the realm channel in Scanning and try again.",
        share_name = "Enter a player name. In WoW Forever include the surname.",
        share_changed = "The scan changed. Try again to share the latest prices.",
        no_group = "You are not in a group.",
        no_scan = "Make a full scan first.",
        combat = "Key bindings cannot change in combat.",
        unknown_item = "Unknown item. Shift-click its link, or type its name or item ID at the auction house.",
        looking = "Looking the item up on the auction house...",
        not_listed = "Nobody sells an item of that name now. Shift-click its link, or type its item ID.",
        checking = "Reading the current prices of the items to post (one per second); press again to post the next one.",
        mail_done = "Auction mail taken.",
        mail_closed = "The mailbox was closed.",
        reload_busy = "A scan, a purchase or the mail is still running. Try again when it is done.",
        mail_full = "Nothing was attached: the letter is full, or you hold an item.",
        bags_full = "The bags are full.",
        scan_done = "Full scan processed.",
        scan_empty = "The server answered the full scan with an empty list: it sends one list per 15 minutes, counted from the last call (by this or another addon, or another character of the account), and refuses calls in between. The Full scan button counts down to the next one; Quick scan reads the lowest prices meanwhile.",
        quick_done = "Quick scan done: the lowest prices of the whole house are read and the deals your filters show are checked. The full scan is still needed for quantities and sales.",
        quick_timeout = "The quick scan took over 3 minutes and was stopped: the server answers slowly. What it read is kept.",
        quick_stopped = "Quick scan stopped. What it read is kept.",
        scan_timeout = "The server sent no full scan in 10 minutes (it is busy, or another addon or character of the account used the 15-minute window). The next try waits 5 minutes longer for each call left unanswered: an earlier call would start the server's wait again.",
        scan_unsettled = "The full scan list kept changing for 5 minutes and was not read. Next try 15 minutes after this one.",
        scan_partial = "The server sent only a part of the full scan list and stopped. A part is not used (its missing lots would read as bought): the deals and sales of the last complete scan stay. Next try 15 minutes after this one.",
        scan_refused = "The server refused the full scan (internal auction error). Try again when the 15 minutes are over.",
        scan_dropped = "The server threw the full scan request away (too many requests). Next try in 10 seconds.",
        sync_retry = "Sync paused after a stalled phase. It will retry on the next login.",
        stopped = "Stopped: no check, scan or sale is running now.",
        scan_paused = "The auction house closed while waiting for the full scan: the wait goes on when you open it again.",
        scan_paused_reading = "The auction house closed during the full scan: it is read again when you open it.",
        scan_resumed = "Waiting again for the full scan sent before.",
        scan_other = "Another addon started a full scan, so the next one is possible in 15 minutes. Quick scan works meanwhile.",
        scan_other_read = "Reading the full scan another addon asked for.",
        scan_stopped = "Full scan stopped. The server allows the next one 15 minutes after this one started.",
        quote_ready = "Price confirmed. Press Confirm purchase.",
        price_changed = "The price changed. The deal is checked again.",
        quote_expired = "The price offer expired. Press Buy again.",
        mail_stuck = "The game kept refusing an auction mail, so it stays in the mailbox. The rest is taken.",
        mail_unique = "Auction mail taken, except for items you can't carry any more of.",
        requote = "The price offer was about to expire; a new one was asked. Press Confirm when it arrives.",
        nothing_to_fight = "No undercut auction is worth answering now.",
        fight_gone = "The buy out ended: nobody sells below your price any more.",
        bought = "Purchase recorded.",
        bought_more = "Bought one lot. The resale price counts on the other cheap lots too: press Buy again.",
        buy_failed = "The auction house reported a purchase failure. The deal is checked again.",
        buy_failed_paid = "The auction house reported a failure, but the money is gone. Check your mail before buying again; the purchase waits in the Journal.",
        buy_unknown = "No answer from the auction house. Settle the purchase in the Journal.",
        buy_busy = "The auction house takes about two requests a second and is busy with one. You will see here when to press Buy again.",
        buy_recheck = "Another item was searched since this lot was read, and the auction house would not sell it: reading it again. Press Buy once more.",
        buy_no_answer = "No answer to the purchase in 30 seconds (no money spent yet). If the money leaves later it is booked then; check before buying the same lot again.",
        bought_late = "The purchase went through after all: booked now.",
        posted = "Auction created.",
        post_sent = "Posting... waiting for the auction house to confirm.",
        buy_dropped = "The auction house threw the purchase away (too many messages): press Buy again.",
        post_busy = "The auction house takes about two requests a second and is busy with one. You will see here when to press again.",
        way_free = "The auction house is free: press again now.",
        post_dropped = "The auction house threw the post away (too many messages): press again.",
        post_unconfirmed = "The auction house did not confirm the post: check My auctions, then press again.",
        restricted = "The game does not let addons post, buy or cancel right now (combat, a boss, a keystone or a PvP match). Try again once it ends.",
        post_restricted = 'The auction house answered "That action is currently restricted" and did not post. The game reports no combat or other addon restriction: try the same item from the game\'s Sell tab.',
        craft_nothing = "Nothing to buy: the plan holds no craft, or the bags already hold its materials.",
        open_merchant = "Open a merchant: Forever Flip's button there sells the junk.",
        not_in_bags = "That item is not in your bags (on auction, in the bank or hidden).",
        materials_bought = "You bought all the missing materials.",
        post_refused = "The auction house refused the post (the game said why). The item is skipped until the auction house is opened again.",
        sold = "Sale recorded.",
        verify_first = "Checking the current price first...",
        no_money = "Not enough money.",
        busy = "Wait for the current action.",
        scan_queued = "The full scan starts as soon as the current check ends.",
        rebuilding = "Forever Flip is rebuilding its sales statistics from the kept scans: a full scan waits until it ends.",
        closed = "Open the auction house.",
        cooldown = "A full scan is allowed once per 15 minutes.",
        unavailable = "This game client offers no full scan of the auction house.",
        throttled = "The auction house is busy. Try again in a moment.",
        error = "The game refused the action.",
        values = "Check the quantity and the price.",
        select_item = "Select an item first.",
        planned_later = "This purchase is outside its plan and will wait.",
        post_changed = "The price or the quantity of this post changed. Look at it again, then click.",
        bag_locked = "The game is still moving this item. Click again in a moment.",
        bid_changed = "The next bid went up. Look at the new amount, then press again.",
        carry_limit = "You can't carry that many of this item now. The deal is checked again.",
        not_number = "Nothing was saved: the box marked red holds a value it does not take.",
        settings_imported = "Settings imported.",
        saved_old_scan = "Saved. Prices of the last scan are no longer in memory: run a Full scan to find deals the old limits left out.",
        confirm = "The game asks for a confirmation: press Post again.",
        cancelled = "Auction cancelled. The item comes back by mail; the deposit is lost.",
        spend_limit = "This is over your spending limits. See Settings > Profile > Spending limits.",
        no_deal = "No deal to buy right now.",
        run_done = "Buy first: nothing left to buy. Sell the items at any merchant (Sell all there).",
        run_done_disenchant = "Buy first: nothing left to buy. Take the items from the mailbox, then press Disenchant bought under the profession book.",
        run_checking = "Checking the current price first: press again when it is ready.",
        bought_elsewhere = "A purchase made outside Forever Flip was booked from its mail.",
        older_lot = "An older purchase of this item is still open: mark that one first (sales are booked oldest first).",
    }

    -- Widgets ---------------------------------------------------------------------------------------------
    local function text(parent, font)
        local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
        t:SetJustifyH("LEFT")
        return t
    end

    local button = UI.common.button
    local editbox = UI.common.editbox

    local function inset(parent, atlas)
        local f = CreateFrame("Frame", nil, parent, "InsetFrameTemplate")
        local art = f:CreateTexture(nil, "BACKGROUND", nil, 1)
        art:SetAtlas(atlas)
        art:SetPoint("TOPLEFT", f, "TOPLEFT", 3, -3)
        art:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
        f.art = art
        -- Under ElvUI the inset takes its flat look, and the parchment art under it goes.
        UI.skin("inset", f)
        if rawget(f, "ffSkinned") then
            art:Hide()
        end
        return f
    end

    -- Entry of the left list, styled like the auction house category list.
    -- The side menu entries look like the auction house's own category buttons (the Buy tab's Weapons,
    -- Armor ...): the same art at the same size, 136 by 20.
    local NAV_WIDTH, NAV_HEIGHT, NAV_STEP = 137, 21, 21
    local NAV_X, NAV_Y = 6, -6 -- the list's ScrollBox (3, -6) and its ScrollTarget (3, 0)

    local function atlasExists(name)
        if C_Texture and C_Texture.GetAtlasInfo then
            local ok, info = pcall(C_Texture.GetAtlasInfo, name)
            return ok and info ~= nil
        end
        return true
    end

    local function place(texture, atlas, fallback, width, height, point, x, y)
        texture:SetAtlas(atlasExists(atlas) and atlas or fallback)
        texture:ClearAllPoints()
        texture:SetSize(width, height)
        texture:SetPoint(point, x, y)
    end

    -- A top entry: the art of the Buy tab's Weapons, Armor ...; a sub-entry: that of One-Handed,
    -- Two-Handed ... (white text, the art moved right).
    local function styleEntry(row, sub)
        if sub then
            place(row.normal, "auctionhouse-nav-button-secondary", "auctionhouse-nav-button", 133, 32, "TOPLEFT", 1, 0)
            place(
                row.selected,
                "auctionhouse-nav-button-secondary-select",
                "auctionhouse-nav-button-select",
                122,
                21,
                "TOPLEFT",
                10,
                0
            )
            place(
                row.highlight,
                "auctionhouse-nav-button-select",
                "auctionhouse-nav-button-highlight",
                122,
                21,
                "TOPLEFT",
                10,
                0
            )
            row.highlight:SetBlendMode("ADD")
            row.label:SetFontObject(GameFontHighlightSmall)
            row.label:SetPoint("LEFT", row, "LEFT", 18, 0)
        else
            place(row.normal, "auctionhouse-nav-button", "auctionhouse-nav-button", 136, 32, "TOPLEFT", -2, 0)
            place(
                row.selected,
                "auctionhouse-nav-button-select",
                "auctionhouse-nav-button-select",
                132,
                21,
                "LEFT",
                0,
                0
            )
            place(
                row.highlight,
                "auctionhouse-nav-button-highlight",
                "auctionhouse-nav-button-highlight",
                132,
                21,
                "LEFT",
                0,
                0
            )
            row.highlight:SetBlendMode("BLEND")
            row.label:SetFontObject(GameFontNormalSmall)
            row.label:SetPoint("LEFT", row, "LEFT", 8, 0)
        end
    end

    -- A third-level entry: that of One-Handed Axes under One-Handed (a thin line at the left, no art
    -- of its own, the row highlight of the results list), as in the Buy tab.
    local function styleTertiary(row)
        row.normal:SetAlpha(0)
        row.lines = row:CreateTexture(nil, "BACKGROUND")
        place(
            row.lines,
            "auctionhouse-nav-button-tertiary-filterline",
            "auctionhouse-nav-button-secondary",
            5,
            11,
            "LEFT",
            18,
            3
        )
        for _, t in ipairs({ row.selected, row.highlight }) do
            t:ClearAllPoints()
            t:SetSize(116, 18)
            t:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -2)
            t:SetBlendMode("ADD")
        end
        row.selected:SetAtlas(
            atlasExists("auctionhouse-ui-row-select") and "auctionhouse-ui-row-select"
                or "auctionhouse-nav-button-secondary-select"
        )
        row.highlight:SetAtlas(
            atlasExists("auctionhouse-ui-row-highlight") and "auctionhouse-ui-row-highlight"
                or "auctionhouse-nav-button-select"
        )
        row.label:SetFontObject(GameFontHighlightSmall)
        row.label:ClearAllPoints()
        row.label:SetPoint("LEFT", row, "LEFT", 26, 0)
        row.label:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    end

    -- A tooltip line of a label and a value. A double line never wraps, so a long one (a long
    -- recommendation, Ukrainian text) widened the tooltip past the screen and every wrapped line with
    -- it: past UI.TIP_PAIR_MAX letters it becomes one wrapped line, the value after the label.
    UI.TIP_PAIR_MAX = 60

    -- The tooltip of a frame: a gold title and a white body (no title: the body alone), to the right
    -- unless `anchor` says otherwise. Every fixed explanation on a button, a box or a column header
    -- goes through here, so they all look alike.
    function UI.tip(frame, title, body, anchor)
        frame:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, anchor or "ANCHOR_RIGHT")
                if title then
                    GameTooltip:SetText(UI.common.tipText(title), 1, 0.82, 0, 1, true)
                    GameTooltip:AddLine(UI.common.tipText(body), 1, 1, 1, true)
                else
                    GameTooltip:SetText(UI.common.tipText(body), 1, 1, 1, 1, true)
                end
                GameTooltip:Show()
            end
        end)
        frame:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
    end

    local function category(parent, label, onClick, sub)
        -- Built from the art itself: the game's filter-button template carries clear buttons and
        -- arrows of its own on WoW Forever.
        local row = CreateFrame("Button", nil, parent)
        row:SetSize(NAV_WIDTH, NAV_HEIGHT)
        row.normal = row:CreateTexture(nil, "BACKGROUND")
        row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
        row.selected = row:CreateTexture(nil, "ARTWORK")
        row.selected:Hide()
        local t = text(row, "GameFontNormalSmall")
        t:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        t:SetJustifyH("LEFT")
        t:SetText(L(label))
        row.label = t
        styleEntry(row, sub)
        row:SetScript("OnClick", function(...)
            F.Log.action("menu " .. tostring(label), onClick, ...)
        end)
        return row
    end

    -- The auction house's own look, copied at run time from its Buy tab (AuctionHouseFrame): the
    -- category buttons' textures, size and font, and the frames (NineSlice) and backgrounds of the
    -- category list and of the results list. WoW Forever's client may differ from the usual one, so
    -- nothing is guessed: what the game shows is what is copied. Tried on each refresh until the Buy
    -- tab's buttons exist.
    local NINE = {
        "TopLeftCorner",
        "TopRightCorner",
        "BottomLeftCorner",
        "BottomRightCorner",
        "TopEdge",
        "BottomEdge",
        "LeftEdge",
        "RightEdge",
        "Center",
    }

    local function copyTexture(dst, src)
        if not dst or not src or not src.GetTexture then
            return false
        end
        local atlas = src.GetAtlas and src:GetAtlas()
        if atlas then
            dst:SetAtlas(atlas)
        else
            local file = src:GetTexture()
            if not file then
                return false
            end
            dst:SetTexture(file)
            if src.GetTexCoord and dst.SetTexCoord then
                dst:SetTexCoord(src:GetTexCoord())
            end
        end
        if src.GetVertexColor and dst.SetVertexColor then
            dst:SetVertexColor(src:GetVertexColor())
        end
        if src.GetBlendMode and dst.SetBlendMode then
            dst:SetBlendMode(src:GetBlendMode())
        end
        return true
    end

    local function copyPanel(dst, src)
        if not dst or not src then
            return
        end
        local dstNine, srcNine = rawget(dst, "NineSlice"), rawget(src, "NineSlice")
        if type(dstNine) == "table" and type(srcNine) == "table" then
            for _, piece in ipairs(NINE) do
                copyTexture(rawget(dstNine, piece), rawget(srcNine, piece))
            end
        end
        if type(dst.art) == "table" and type(src.Background) == "table" then
            copyTexture(dst.art, src.Background)
        end
    end

    local nativeTexture = UI.common.nativeTexture
    local nativeCategoryButton = UI.common.nativeCategoryButton

    -- The first FontString with text inside a frame (a row of the results list keeps its texts in cells).
    local function firstText(frame, depth)
        if not frame or depth > 3 then
            return nil
        end
        -- `{ a and f() }` would keep only f's first result: the table is built from the call itself.
        local regions = frame.GetRegions and { frame:GetRegions() } or {}
        for _, region in ipairs(regions) do
            if
                region.GetObjectType
                and region:GetObjectType() == "FontString"
                and region.GetFont
                and region:GetFont()
            then
                local shown = region.GetText and region:GetText()
                if shown and shown ~= "" then
                    return region
                end
            end
        end
        local children = frame.GetChildren and { frame:GetChildren() } or {}
        for _, child in ipairs(children) do
            local found = firstText(child, depth + 1)
            if found then
                return found
            end
        end
    end

    -- Rows of the Buy tab's results list exist once a search was made there: their look is copied
    -- onto every row of every ForeverFlip table (background, highlight, the font of the text).
    function UI.copyNativeRows()
        if UI.nativeRows then
            return true
        end
        local browse = AuctionHouseFrame and rawget(AuctionHouseFrame, "BrowseResultsFrame")
        local list = type(browse) == "table" and rawget(browse, "ItemList") or nil
        local box = type(list) == "table" and rawget(list, "ScrollBox") or nil
        local target = type(box) == "table" and rawget(box, "ScrollTarget") or nil
        if not target or not target.GetChildren then
            return false
        end
        local native
        for _, child in ipairs({ target:GetChildren() }) do
            if nativeTexture(child, "Normal") and firstText(child, 0) then
                native = child
                break
            end
        end
        if not native then
            return false
        end
        local font = firstText(native, 0)
        local path, size, flags
        -- The file behind the native rows has the letters of the client's language only: copied onto ours it
        -- turned Ukrainian into empty squares, so Ukrainian keeps the game's own set of fonts.
        if font and F.Locale.current ~= "uk" then
            path, size, flags = font:GetFont()
        end
        for _, t in ipairs(UI.tables) do
            for _, r in ipairs(t.rows) do
                if copyTexture(r.back, nativeTexture(native, "Normal")) then
                    r.back:Show()
                    if r.stripe then
                        r.stripe:Hide()
                    end
                end
                copyTexture(r.hl, nativeTexture(native, "Highlight"))
                if path then
                    r.name:SetFont(path, size, flags)
                    for _, c in ipairs(r.cols) do
                        c:SetFont(path, size, flags)
                    end
                end
            end
        end
        UI.nativeRows = true
        return true
    end

    local describeTexture = UI.common.describeTexture

    function UI.lookReport()
        local out = {}
        local native, list = nativeCategoryButton()
        out[#out + 1] = "category list: " .. tostring(list ~= nil) .. ", button: " .. tostring(native ~= nil)
        if list and not native then
            local box = rawget(list, "ScrollBox")
            local target = type(box) == "table" and rawget(box, "ScrollTarget") or nil
            local kinds = {}
            local children = target and target.GetChildren and { target:GetChildren() } or {}
            for _, child in ipairs(children) do
                local keys = {}
                for k, v in pairs(child) do
                    if type(k) == "string" and type(v) == "table" then
                        keys[#keys + 1] = k
                    end
                end
                kinds[#kinds + 1] = tostring(child.GetObjectType and child:GetObjectType())
                    .. "{"
                    .. table.concat(keys, ",")
                    .. "}"
                if #kinds >= 2 then
                    break
                end
            end
            out[#out + 1] = "list elements: " .. table.concat(kinds, " ")
        end
        if native then
            local w, h = native:GetSize()
            out[#out + 1] = string.format(
                "button size %.0fx%.0f, type %s",
                w or 0,
                h or 0,
                tostring(native.GetObjectType and native:GetObjectType())
            )
            out[#out + 1] = "normal: " .. describeTexture(nativeTexture(native, "Normal"))
            out[#out + 1] = "highlight: " .. describeTexture(nativeTexture(native, "Highlight"))
            out[#out + 1] = "selected: " .. describeTexture(nativeTexture(native, "Selected"))
            for i, region in ipairs({ native:GetRegions() }) do
                local kind = region.GetObjectType and region:GetObjectType()
                if kind == "Texture" then
                    out[#out + 1] = "region "
                        .. i
                        .. " "
                        .. tostring(region.GetDebugName and region:GetDebugName() or "")
                        .. ": "
                        .. describeTexture(region)
                elseif kind == "FontString" then
                    local path, size, flags = region:GetFont()
                    local r, g, b = region:GetTextColor()
                    out[#out + 1] = string.format(
                        "region %d text '%s': font %s %s %s, color %.2f,%.2f,%.2f",
                        i,
                        tostring(region:GetText()),
                        tostring(path),
                        tostring(size),
                        tostring(flags),
                        tonumber(r) or 1,
                        tonumber(g) or 1,
                        tonumber(b) or 1
                    )
                end
            end
        end
        local ours = UI.categories and UI.categories[1]
        if ours then
            local w, h = ours:GetSize()
            out[#out + 1] = string.format(
                "ours: size %.0fx%.0f, copied: %s",
                tonumber(w) or 0,
                tonumber(h) or 0,
                tostring(UI.nativeLook)
            )
            out[#out + 1] = "ours normal: " .. describeTexture(ours.normal)
        end
        return out
    end

    function UI.copyNativeLook()
        if UI.nativeLook then
            return true
        end
        local native, list = nativeCategoryButton()
        if not native then
            return false
        end
        for _, c in ipairs(UI.categories or {}) do
            copyTexture(c.normal, nativeTexture(native, "Normal"))
            copyTexture(c.highlight, nativeTexture(native, "Highlight"))
            local nativeSelected = rawget(native, "SelectedTexture")
            if nativeSelected then
                copyTexture(c.selected, nativeSelected)
            end
        end
        copyPanel(UI.leftPanel, list)
        local browse = rawget(AuctionHouseFrame, "BrowseResultsFrame")
        local results = type(browse) == "table" and rawget(browse, "ItemList") or nil
        if type(results) == "table" then
            copyPanel(UI.right, results)
        end
        UI.nativeLook = true
        return true
    end

    local function icon(id)
        return F.Compat.itemIcon(id)
    end

    UI.shownNames = {}
    local nameOf = UI.common.nameOf

    -- count: the units a row holds (My items), so its tooltip counts the stack as the bag's does.
    local function showTooltip(owner, key, link, count)
        if not GameTooltip then
            return
        end
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        UI.tooltipCount = count
        -- A row without a link is shown by the item's ID, which names no ending: its tooltip priced
        -- "other versions" beside a row priced for one of them. The tooltip keeps the row's key.
        local row = U.parseKey(key)
        local deal = row and F.Deals.get(key)
        UI.rowTip = row and not (deal and deal.anyEnding) and { owner = owner, id = row.id, key = key } or nil
        local ok, err = pcall(function()
            if link then
                GameTooltip:SetHyperlink(link)
            elseif row then
                UI.common.itemTip(row)
            end
        end)
        UI.tooltipCount = nil
        if not ok then
            error(err, 0)
        end
        UI.common.infoTip(GameTooltip, owner)
        GameTooltip:Show()
    end

    UI.showTooltip = showTooltip

    -- Room on the right of a table for its scrollbar, as in the game's own lists (26 px).
    local SCROLL_WIDTH = 22

    -- A scrollbar like the auction house's own (MinimalScrollBar): an 8 px track with rounded ends,
    -- a three-part thumb sized to the share of the list shown, and an arrow above and below, built
    -- from the same atlases, 9 px to the right of the rows. The track and arrows always show; the
    -- thumb only when the list is longer than the rows. Dragging the thumb, clicking the track (a
    -- page) or an arrow (one row) and the mouse wheel scroll. `onScroll(offset)` gets the new first
    -- row; `bar.update(offset, total, visible)` places the thumb.
    local ARROW_W, ARROW_H, TRACK_GAP, CAP = 17, 11, 19, 8
    local function atlas(texture, name)
        if texture.SetAtlas then
            texture:SetAtlas(name)
        end
    end
    local function threePart(frame, prefix, layer)
        local top = frame:CreateTexture(nil, layer)
        top:SetSize(CAP, CAP)
        top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
        atlas(top, prefix .. "top")
        local bottom = frame:CreateTexture(nil, layer)
        bottom:SetSize(CAP, CAP)
        bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
        atlas(bottom, prefix .. "bottom")
        local middle = frame:CreateTexture(nil, layer)
        middle:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 0)
        middle:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT", 0, 0)
        atlas(middle, prefix .. "middle")
        return { top, middle, bottom }
    end
    function UI.scrollBar(parent, anchor, height, onScroll, wheel)
        local bar = CreateFrame("Frame", nil, parent)
        bar:SetSize(CAP, height)
        bar:SetPoint("TOPLEFT", anchor, "BOTTOMRIGHT", 9, 0)
        local trackHeight = height - 2 * TRACK_GAP
        local track = CreateFrame("Button", nil, bar)
        track:SetPoint("TOP", bar, "TOP", 0, -TRACK_GAP)
        track:SetSize(CAP, trackHeight)
        local trackParts = threePart(track, "minimal-scrollbar-track-", "ARTWORK")
        atlas(trackParts[2], "!minimal-scrollbar-track-middle")
        local thumb = CreateFrame("Button", nil, track)
        thumb:SetWidth(CAP)
        thumb:SetPoint("TOP", track, "TOP", 0, 0)
        local thumbParts = threePart(thumb, "minimal-scrollbar-small-thumb-", "ARTWORK")
        local state = { offset = 0, total = 0, visible = 1, max = 0, thumb = 0 }
        local function light(on)
            for _, part in ipairs(thumbParts) do
                if part.SetVertexColor then
                    part:SetVertexColor(on and 1.25 or 1, on and 1.25 or 1, on and 1.25 or 1)
                end
            end
        end
        local function scrollTo(offset)
            offset = math.max(0, math.min(state.max, math.floor(offset + 0.5)))
            if offset ~= state.offset then
                onScroll(offset)
            end
        end
        local function arrow(direction)
            local b = CreateFrame("Button", nil, bar)
            b:SetSize(ARROW_W, ARROW_H)
            b:SetPoint(direction, bar, direction, 0, 0)
            local tex = b:CreateTexture(nil, "BACKGROUND")
            tex:SetAllPoints()
            local name = direction == "TOP" and "minimal-scrollbar-arrow-top" or "minimal-scrollbar-arrow-bottom"
            atlas(tex, name)
            b:SetScript("OnEnter", function()
                atlas(tex, name .. "-over")
            end)
            b:SetScript("OnLeave", function()
                atlas(tex, name)
            end)
            b:SetScript("OnMouseDown", function()
                atlas(tex, name .. "-down")
            end)
            b:SetScript("OnMouseUp", function()
                atlas(tex, name .. "-over")
            end)
            b:SetScript("OnClick", function()
                scrollTo(state.offset + (direction == "TOP" and -1 or 1))
            end)
            return b
        end
        bar.back, bar.forward = arrow("TOP"), arrow("BOTTOM")
        -- Dragging: the cursor's travel over the free track maps onto the offsets.
        local function cursorY()
            local _, y = GetCursorPosition()
            local scale = bar.GetEffectiveScale and bar:GetEffectiveScale() or 1
            return (y or 0) / ((scale and scale > 0) and scale or 1)
        end
        thumb:SetScript("OnMouseDown", function()
            state.drag = { y = cursorY(), offset = state.offset }
            light(true)
            thumb:SetScript("OnUpdate", function()
                local free = trackHeight - state.thumb
                if not state.drag or free <= 0 then
                    return
                end
                local moved = state.drag.y - cursorY()
                scrollTo(state.drag.offset + moved / free * state.max)
            end)
        end)
        thumb:SetScript("OnMouseUp", function()
            state.drag = nil
            thumb:SetScript("OnUpdate", nil)
            light(false)
        end)
        thumb:SetScript("OnEnter", function()
            light(true)
        end)
        thumb:SetScript("OnLeave", function()
            if not state.drag then
                light(false)
            end
        end)
        -- A click on the track pages toward the click.
        track:SetScript("OnMouseDown", function()
            local top = track.GetTop and track:GetTop()
            if not top then
                return
            end
            local y = cursorY()
            local thumbTop = top - (trackHeight - state.thumb) * (state.max > 0 and state.offset / state.max or 0)
            if y > thumbTop then
                scrollTo(state.offset - state.visible)
            elseif y < thumbTop - state.thumb then
                scrollTo(state.offset + state.visible)
            end
        end)
        for _, f in ipairs({ bar, track, thumb, bar.back, bar.forward }) do
            if f.EnableMouseWheel then
                f:EnableMouseWheel(true)
                f:SetScript("OnMouseWheel", wheel)
            end
        end
        function bar.update(offset, total, visible)
            state.offset, state.total, state.visible = offset, total, visible
            state.max = math.max(0, total - visible)
            bar.back:SetEnabled(offset > 0)
            bar.forward:SetEnabled(offset < state.max)
            -- A list that asks for it (the Buy materials window) shows no bar while everything fits.
            if bar.autoHide then
                bar:SetShown(state.max > 0)
            end
            if state.max <= 0 then
                thumb:Hide()
                return
            end
            -- The thumb is at least 23 px, but shorter than the track, so it can move: the text boxes'
            -- 22 px track gets a 16 px thumb (its two 8 px caps) with room left to drag and page.
            state.thumb = math.max(math.min(23, trackHeight - 6), math.floor(trackHeight * visible / total))
            thumb:SetHeight(state.thumb)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOP", track, "TOP", 0, -math.floor((trackHeight - state.thumb) * offset / state.max + 0.5))
            thumb:Show()
        end
        -- The shared Buy materials window sizes its list to the materials, as the Modern bar allows.
        -- Without it the window stopped before its rows and footer: the game has no such method.
        function bar.resize(h)
            bar:SetHeight(h)
            trackHeight = math.max(1, h - 2 * TRACK_GAP)
            track:SetSize(CAP, trackHeight)
            bar.update(state.offset, state.total, state.visible)
        end
        bar.thumb, bar.track = thumb, track
        return bar
    end

    -- A block of text lines that scrolls like the tables: the same scrollbar on the right, the mouse
    -- wheel, one line per step. A line wider than the block goes on in the next rows, indented, its
    -- colour carried over; hovering shows the whole block. box.set(lines) replaces them and keeps the
    -- place when the text stays alike.
    function UI.scrollText(parent, rows, top, bottom, height)
        local LINE = 14
        local box = { offset = 0, lines = {}, rows = rows, shown = "" }
        -- One text line per row: a single string that does not wrap shows only its first line in game.
        box.rowTexts = {}
        for i = 1, rows do
            local t = text(parent, "GameFontHighlightSmall")
            t:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -(top or 6) - (i - 1) * LINE)
            t:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -(8 + SCROLL_WIDTH), -(top or 6) - (i - 1) * LINE)
            t:SetJustifyH("LEFT")
            t:SetWordWrap(false)
            box.rowTexts[i] = t
        end
        -- What the rows show now, as one text (the tests and the hover read it).
        box.text = {
            GetText = function()
                return box.shown
            end,
        }
        local anchor = CreateFrame("Frame", nil, parent)
        anchor:SetSize(1, 1)
        anchor:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", -(SCROLL_WIDTH + 4), -(top or 6))
        -- Moves the block's first row to `y` below the parent's top (the rows and the scrollbar with it),
        -- when the line above the block is hidden and its place can be used.
        function box.moveTop(y)
            if box.top == y then
                return
            end
            box.top = y
            for i, t in ipairs(box.rowTexts) do
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -y - (i - 1) * LINE)
                t:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -(8 + SCROLL_WIDTH), -y - (i - 1) * LINE)
            end
            anchor:ClearAllPoints()
            anchor:SetPoint("BOTTOMRIGHT", parent, "TOPRIGHT", -(SCROLL_WIDTH + 4), -y)
        end
        box.top = top or 6
        local probe = box.rowTexts[1]
        local wrap = UI.common.wrapText(probe)
        local function rowsOf(lines)
            local width = probe.GetWidth and probe:GetWidth() or 0
            width = width > 0 and width or nil
            local out = {}
            for _, line in ipairs(lines) do
                for _, piece in ipairs(wrap(line, width)) do
                    out[#out + 1] = piece
                end
            end
            return out
        end
        local function render()
            local shown = {}
            for i = 1, rows do
                local line = box.wrapped[box.offset + i]
                box.rowTexts[i]:SetText(line or "")
                shown[#shown + 1] = line
            end
            box.shown = table.concat(shown, "\n")
            box.bar.update(box.offset, #box.wrapped, rows)
        end
        local function scrollTo(offset)
            box.offset = math.max(0, math.min(math.max(0, #box.wrapped - rows), offset))
            render()
        end
        box.wrapped = {}
        local function wheel(_, delta)
            scrollTo(box.offset - (delta or 0))
        end
        local scrollHeight = height or math.max(ARROW_H * 2 + TRACK_GAP * 2, rows * LINE - (bottom or 0))
        box.bar = UI.scrollBar(parent, anchor, scrollHeight, scrollTo, wheel)
        if parent.EnableMouseWheel then
            parent:EnableMouseWheel(true)
            parent:SetScript("OnMouseWheel", wheel)
        end
        if parent.EnableMouse then
            parent:EnableMouse(true)
        end
        parent:SetScript("OnEnter", function(self)
            -- `box.card`: the same subject as a tooltip of figures, one to a line.
            local card = GameTooltip and box.card and box.card()
            if card then
                UI.common.showCard(self, card)
            elseif GameTooltip and #box.wrapped > rows then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(table.concat(box.lines, "\n"), 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        parent:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        -- `key` names the subject (the selected auction): another subject starts at the top, the
        -- same one keeps its place while its numbers change.
        function box.set(lines, key)
            key = key or lines[1] or ""
            if key ~= box.key then
                box.key, box.offset = key, 0
            end
            box.lines = lines
            box.wrapped = rowsOf(lines)
            scrollTo(box.offset)
        end
        function box.full()
            return table.concat(box.lines, "\n")
        end
        return box
    end

    -- The native selection atlas fades out before the last column.
    function UI.common.classicSelection(texture, row, gutter)
        texture:SetColorTexture(0.15, 0.43, 0.78, 0.42)
        UI.common.rowWash(texture, row, gutter)
        texture:SetBlendMode("ADD")
    end

    -- The first column holds the icon and name and takes the space left by the others.
    UI.tables = {}
    local function table_(parent, columns, rows, onClick, onSort)
        local t = { rows = {}, headers = {}, scrollWidth = SCROLL_WIDTH }
        UI.tables[#UI.tables + 1] = t
        local header = CreateFrame("Frame", nil, parent)
        header:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, -4)
        -- Room on the right for the scrollbar.
        header:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4 - SCROLL_WIDTH, -4)
        header:SetHeight(20)
        local cells, x = UI.common.tableColumns(t, header, columns, onSort)
        UI.common.tableScroll(t, parent, header, rows, ROW)
        function t.window(list)
            return UI.common.visibleRows(t, list, columns[1][1])
        end
        function t.setSort(index, descending)
            for i, h in ipairs(t.headers) do
                if i == index then
                    h.Arrow:Show()
                else
                    h.Arrow:Hide()
                end
                h.Arrow:SetTexCoord(0, 1, descending and 0 or 1, descending and 1 or 0)
            end
        end
        for i = 1, rows do
            local r = CreateFrame("Button", nil, parent)
            r:SetHeight(ROW)
            r:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -(i - 1) * ROW)
            r:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", 0, -(i - 1) * ROW)
            r.back = r:CreateTexture(nil, "BACKGROUND", nil, -1)
            UI.common.rowWash(r.back, r, SCROLL_WIDTH)
            r.back:Hide()
            if i % 2 == 0 then
                r.stripe = r:CreateTexture(nil, "BACKGROUND")
                r.stripe:SetAtlas("auctionhouse-rowstripe-1")
                UI.common.rowWash(r.stripe, r, SCROLL_WIDTH)
            end
            local hl = r:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAtlas("auctionhouse-ui-row-highlight")
            UI.common.rowWash(hl, r, SCROLL_WIDTH)
            hl:SetBlendMode("ADD")
            r.hl = hl
            r.selected = r:CreateTexture(nil, "ARTWORK")
            UI.common.classicSelection(r.selected, r, SCROLL_WIDTH)
            r.selected:Hide()
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(ROW - 4, ROW - 4)
            r.icon:SetPoint("LEFT", r, "LEFT", 4, 0)
            r.name = text(r, "GameFontHighlight")
            local setName = r.name.SetText
            r.name.SetText = function(self, value)
                local source = value
                if type(value) == "string" then
                    value = value:gsub("|h%[(.-)%]|h", "|h%1|h")
                end
                self.ffSource, self.ffLabel = source, value
                return setName(self, value)
            end
            r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
            r.name:SetPoint("RIGHT", r, "RIGHT", -x - 4, 0)
            r.name:SetWordWrap(false)
            r.cols = {}
            for n = 2, #columns do
                local c = text(r, "GameFontHighlight")
                c:SetPoint("RIGHT", r, "RIGHT", -cells[n].x - 6, 0)
                c:SetWidth(cells[n].width - 10)
                c:SetJustifyH(cells[n].align or "RIGHT")
                c:SetWordWrap(false)
                r.cols[n - 1] = c
            end
            if r.RegisterForClicks then
                r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            end
            if r.EnableMouseWheel then
                r:EnableMouseWheel(true)
                r:SetScript("OnMouseWheel", t.wheel)
            end
            r.keepRow = r -- takes the click that keeps an item (Engine.keepRow)
            local function clicked(self, mouse)
                F.Engine.input()
                if F.Engine.keepRow(self, mouse) then
                    return
                end
                if IsModifiedClick and IsModifiedClick("CHATLINK") then
                    local item = self.key and U.parseKey(self.key)
                    local itemLink = self.link or (item and select(2, U.itemInfo(item.id)))
                    if itemLink and F.Compat.insertLink(itemLink) then
                        return -- Shift-click: the item's link into the chat line
                    end
                end
                if mouse == "RightButton" and t.rightClick and t.rightClick(self) then
                    return
                end
                if F.historyClick(self, mouse) then
                    return
                end
                onClick(self)
            end
            r:SetScript("OnClick", function(self, mouse)
                local what = F.Log.dev()
                        and ("row " .. tostring(self.key or self.name:GetText()) .. " " .. tostring(mouse))
                    or "row"
                F.Log.action(what, clicked, self, mouse)
            end)
            -- Hovering a row shows the item with ForeverFlip's own block, which already says the price,
            -- profit, Est./day and Sale chance: the row's columns are not repeated under it (they were seven
            -- extra lines: Qty, Buy at, Sells at, Profit, Est./day, Sale chance, Status). A row without an item
            -- lists its columns in full, so text cut short in a narrow column can still be read.
            r:SetScript("OnEnter", function(self)
                if not GameTooltip then
                    return
                end
                -- A table with a tooltip of its own for its rows (Crafting: UI.craftTooltip).
                if t.rowTooltip and t.rowTooltip(self) then
                    UI.advisorHint(self)
                    return
                end
                if self.key then
                    showTooltip(self, self.key, self.link, t == UI.sellTable and self.item and self.item.count or nil)
                    UI.common.clippedCells(self, columns)
                    GameTooltip:Show()
                    UI.advisorHint(self)
                    return
                end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self.name:GetText() or "", 1, 1, 1)
                GameTooltip:AddLine(" ")
                for n = 2, #columns do
                    local value = self.cols[n - 1]:GetText()
                    if value and value ~= "" then
                        UI.tipPair(GameTooltip, L(columns[n][1]), value, 1, 0.82, 0)
                    end
                end
                UI.advisorHint(self)
                GameTooltip:Show()
            end)
            r:SetScript("OnLeave", function()
                if GameTooltip then
                    GameTooltip:Hide()
                end
            end)
            r:Hide()
            t.rows[i] = r
        end
        t.empty = text(parent, "GameFontHighlight")
        t.empty:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 10, -20)
        t.empty:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -10, -20)
        t.empty:SetSpacing(4)
        UI.common.tableVisibility(t, header)
        return t
    end

    -- Main frame --------------------------------------------------------------------------------------
    -- The window's size (Settings, Display): its contents drawn smaller or larger inside the auction
    -- house window. The frame's anchors are in its own scale, so the offsets are divided by it to keep
    -- the frame where it was. Only our own frame is scaled.
    UI.SCALES = { 0.9, 1, 1.1 }
    function UI.windowScale()
        local s = F.db and F.db.settings and tonumber(F.db.settings.windowScale) or 1
        return math.max(0.8, math.min(1.25, s))
    end
    function UI.applyScale()
        local f = UI.frame
        if not f then
            return
        end
        local scale = UI.windowScale()
        if f.SetScale then
            f:SetScale(scale)
        end
        if UI.fitSettings then
            UI.fitSettings()
        end
        f:ClearAllPoints()
        if AuctionHouseFrame then
            f:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPLEFT", 4 / scale, -73 / scale)
            f:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "BOTTOMRIGHT", -4 / scale, 27 / scale)
        else
            f:SetSize(800, 500)
            f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
    end

    F.Engine.listen("input", UI.common.stopTransition)
    F.Engine.listen("houseItemReady", UI.common.dealItemReady)
    F.Engine.listen("dealsExpired", UI.common.expireDeals)
    function UI.create()
        local f = CreateFrame("Frame", "ForeverFlipFrame", AuctionHouseFrame or UIParent)
        UI.frame = f
        UI.applyScale()
        f:Hide()
        f:SetScript("OnShow", function()
            -- Expert mode is on screen, however it was opened: the simple window leaves.
            if UI.simple then
                UI.simple:Hide()
            end
            F.Engine.changed()
            UI.refresh()
            UI.common.transition(f, "open", UI.pages and UI.pages[UI.section])
        end)

        -- Top bar: scan, sniper and bulk check buttons, status text.
        UI.scanButton = button(f, "Full scan", 150, UI.scanClick)
        UI.scanButton:SetPoint("TOPLEFT", f, "TOPLEFT", 82, 35)
        UI.tip(UI.scanButton, "Full scan", UI.common.scanHint, "ANCHOR_BOTTOM")
        UI.sniperButton = button(f, "Sniper: ON", 116, function()
            F.Deals.setSniper(not F.db.settings.sniper)
            UI.refresh()
        end)
        UI.sniperButton:SetPoint("LEFT", UI.scanButton, "RIGHT", 6, 0)
        -- Check all: every entry of the open page is searched on the auction house again (one search
        -- after another), and the page shows what was found.
        -- It reads Stop only while checks, a sale or a purchase run, which is what it ends. A full scan
        -- is not one of them: it runs on its own and the checks wait for it (Deals.startBatch holds
        -- them, Deals.startRequest lets none go meanwhile), so a button that read Stop during the six
        -- minutes of a scan only ended the scan the player was waiting for.
        UI.bulkButton = button(f, "Check all", 110, function()
            if F.Deals.stoppingWork() then
                F.Deals.stopAll()
                UI.refresh()
            else
                UI.checkStatuses()
            end
        end)
        UI.bulkButton:SetPoint("LEFT", UI.sniperButton, "RIGHT", 6, 0)
        -- Which auction house this is (its own prices; a neutral one takes 15%): in the middle of the
        -- bar beside the money display (UI.placeHouse), else in the top right corner.
        UI.houseBadge = text(f, "GameFontNormal")
        -- The top right corner the status line and the house badge end at (the Messages button was
        -- here; the messages are a chat tab now, Log.lua).
        UI.corner = CreateFrame("Frame", nil, f)
        UI.corner:SetSize(1, 1)
        UI.corner:SetPoint("RIGHT", f, "TOPRIGHT", -12, 24)
        UI.status = text(f, "GameFontNormal")
        UI.placeHouse()
        UI.status:SetWordWrap(false)
        -- The status line is cut to one line: hovering it shows all of it.
        UI.statusHover = CreateFrame("Frame", nil, f)
        UI.statusHover:SetAllPoints(UI.status)
        if UI.statusHover.EnableMouse then
            UI.statusHover:EnableMouse(true)
        end
        UI.statusHover:SetScript("OnEnter", function(self)
            local shown = UI.status:GetText()
            if GameTooltip and shown and shown ~= "" then
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:SetText(shown, 1, 0.82, 0, 1, true)
                if F.Deals.busy() then
                    GameTooltip:AddLine(
                        L("Stop ends all running checks, the scan and the merchant sale."),
                        1,
                        1,
                        1,
                        true
                    )
                end
                GameTooltip:Show()
            end
        end)
        UI.statusHover:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)
        UI.progress = CreateFrame("StatusBar", nil, f)
        UI.progress:SetHeight(3)
        UI.progress:SetPoint("TOPLEFT", f, "TOPLEFT", 4, 4)
        UI.progress:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, 4)
        UI.progress:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        UI.progress:SetStatusBarColor(1, 0.82, 0)
        UI.progress:SetMinMaxValues(0, 1)
        UI.progress:SetValue(0)

        -- Left: categories and the last scan in short.
        local left = inset(f, "auctionhouse-background-categories")
        left:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        left:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
        left:SetWidth(LEFT_WIDTH)
        local marble = rawget(left, "Bg")
        if type(marble) == "table" and marble.Hide then
            marble:Hide()
        end
        UI.leftPanel = left
        UI.categories = {}
        for i, group in ipairs(UI.GROUPS) do
            local c = category(left, group.label, function()
                UI.show(group.current or group.pages[1][1])
            end)
            c:SetPoint("TOPLEFT", left, "TOPLEFT", NAV_X, NAV_Y - (i - 1) * NAV_STEP)
            c.group = group
            if group.new then
                UI.common.newPlate(c)
                UI.common.newTip(c)
            end
            UI.categories[i] = c
            c.subs = {}
            UI.menuKids = UI.menuKids or {}
            if #group.pages > 1 then
                for _, entry in ipairs(group.pages) do
                    local sub = category(left, entry[2], function()
                        UI.show(entry[1])
                    end, true)
                    sub.id, sub.isSub = entry[1], true
                    sub:Hide()
                    c.subs[#c.subs + 1] = sub
                    -- A page with views of its own (entry.kids) opens them under its entry.
                    sub.kids = {}
                    for _, kid in ipairs(entry.kids or {}) do
                        local k = category(left, kid[2], function()
                            UI.show(kid[1])
                        end, true)
                        styleTertiary(k)
                        k.id = kid[1]
                        UI.menuKids[kid[1]] = k
                        k:Hide()
                        sub.kids[#sub.kids + 1] = k
                    end
                end
            end
        end
        -- The switch to the small window, at the foot of the menu.
        UI.modeButton = button(left, "Simple mode", 132, function()
            UI.setMode("simple")
        end)
        UI.modeButton:SetPoint("BOTTOM", left, "BOTTOM", 0, 5)
        UI.devWarning = text(left, "GameFontNormal")
        UI.devWarning:SetPoint("BOTTOM", UI.modeButton, "TOP", 0, 2)
        UI.devWarning:SetText("|cffffb347" .. L("DEV MODE") .. "|r")
        UI.devWarning:SetShown(F.Log.dev())
        UI.summary = text(left, "GameFontHighlightSmall")
        UI.summary:SetSpacing(1)
        UI.summary:SetWordWrap(false)

        -- Right: one page per category.
        local right = inset(f, "auctionhouse-background-index")
        right:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
        right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
        UI.right = right
        UI.pages = {}
        for _, id in ipairs({
            "transfer",
            "deals",
            "shop",
            "mybids",
            "bids",
            "sell",
            "auctions",
            "undercuts",
            "stats",
            "analytics",
            "crafting",
            "levelling",
            "journal",
            "advisor",
            "farm",
            "settings",
        }) do
            local page = CreateFrame("Frame", nil, right)
            page:SetPoint("TOPLEFT", right, "TOPLEFT", 3, -3)
            page:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -3, 3)
            page:Hide()
            UI.pages[id] = page
        end
        UI.createTransfer(UI.pages.transfer)
        UI.createDeals(UI.pages.deals)
        UI.createShop(UI.pages.shop)
        UI.createBids(UI.pages.bids)
        UI.createMyBids(UI.pages.mybids)
        UI.createSell(UI.pages.sell)
        UI.createAuctions(UI.pages.auctions)
        UI.createUndercuts(UI.pages.undercuts)
        UI.createStats(UI.pages.stats)
        UI.createAnalytics(UI.pages.analytics)
        UI.createCrafting(UI.pages.crafting)
        UI.createLevelling(UI.pages.levelling)
        UI.createJournal(UI.pages.journal)
        UI.createAdvisor(UI.pages.advisor)
        UI.createFarm(UI.pages.farm)
        UI.createSettings(UI.pages.settings)
        UI.show(F.db.ui and F.db.ui.section or "deals:all")
    end

    -- The entries on the left, in the order of the work: buy, farm, plan what to buy, craft, sell, look at the
    -- results, set up. Deals go from all of them to each way of buying (resale, vendor, bids); the deals
    -- of the shopping list sit with the list. A group of several pages opens them under it. The page ids
    -- (UI.show) stay the same. Groups remember the page shown last.
    UI.GROUPS = {
        {
            label = "Deals",
            pages = {}, -- All, then the bought strategies of F.STRATEGIES (below)
        },
        -- What to gather and which merchants to visit on the way (ClassicFarm.lua).
        {
            label = "Farm",
            new = true, -- UI.common.newTip
            pages = {
                { "farm:all", "Everything" },
                { "farm:gather", "Gather" },
                { "farm:vendors", "Vendors" },
                { "farm:map", "Map" },
                { "farm:run", "Run" },
                { "farm:runs", "My runs" },
            },
        },
        {
            label = "Shopping list",
            -- Saved intent and the live deals it produces share one view. Keep the old
            -- deals:shop id as a compatibility alias in UI.show, but hide duplicate navigation.
            pages = { { "shop", "My list" }, { "mybids", "My bids" }, { "shop:hidden", "Hidden" } },
        },
        -- Crafting and disenchanting: both turn bought items into something else with a profession, so
        -- the group is named for both. The Disenchant page is the deals page shown with the disenchant
        -- deals (its own reasons, see refreshDeals).
        {
            label = "Professions",
            pages = { { "crafting", "Crafting" }, { "levelling", "Levelling" }, { "deals:disenchant", "Disenchant" } },
        },
        {
            label = "Selling",
            pages = {
                -- My items holds two views, the items for sale and the hidden ones (sell:sale, sell:hidden).
                { "sell", "My items", kids = { { "sell:sale", "For sale" }, { "sell:hidden", "Hidden" } } },
                { "auctions", "My auctions" },
                { "undercuts", "Undercuts" },
            },
        },
        {
            label = "Analytics",
            pages = {
                { "analytics", "Overview" },
                { "stats", "By item" },
                {
                    "journal",
                    "Journal and profit",
                    kids = {}, -- All, then every strategy of F.STRATEGIES (below)
                },
                { "farm:loot", "Loot" },
            },
        },
        -- The Advisor: what to do next with the money, the stock and the time (UIAdvisor.lua).
        {
            label = "Advisor",
            pages = {
                { "advisor:plan", "Plan" },
                { "advisor:positions", "Stock review" },
                { "advisor:learn", "To learn" },
                { "advisor:houses", "Houses" },
                { "advisor:rivals", "Rivals" },
                { "advisor:stock", "Warehouse" },
            },
        },
        {
            label = "Settings",
            pages = {
                { "settings:presets", "Profile" },
                { "settings", "Buying" },
                { "settings:checks", "Deal checks" },
                { "settings:safety", "Selling" },
                { "settings:scan", "Scanning" },
                { "settings:messages", "Alerts" },
                { "settings:display", "Interface" },
                { "settings:tooltips", "Tooltips" },
                { "settings:farm", "Farm" },
                { "settings:keys", "Shortcuts" },
                { "settings:data", "Data" },
            },
        },
    }
    -- Deals and Journal list the strategies in the order of F.STRATEGIES: one table, so the two
    -- cannot drift apart.
    do
        local deals, journal = { { "deals:all", "All" } }, { { "journal:all", "All" } }
        for _, st in ipairs(F.STRATEGIES) do
            -- The modern tab lists these in Deals. Classic already has a Professions group.
            if st.page and st.id ~= "craft" and st.id ~= "level" and st.id ~= "disenchant" then
                deals[#deals + 1] = { st.page, st.label }
            end
            journal[#journal + 1] = { "journal:" .. st.id, st.label }
        end
        UI.GROUPS[1].pages = deals
        for _, g in ipairs(UI.GROUPS) do
            for _, page in ipairs(g.pages) do
                if page[1] == "journal" then
                    page.kids = journal
                end
            end
        end
    end

    function UI.groupOf(id)
        id = UI.common.farm.menuID(id)
        for _, group in ipairs(UI.GROUPS) do
            for _, entry in ipairs(group.pages) do
                if entry[1] == id then
                    return group
                end
                for _, kid in ipairs(entry.kids or {}) do
                    if kid[1] == id then
                        return group
                    end
                end
            end
        end
        return UI.GROUPS[1]
    end

    -- The summary under the menu: the height of a line, and the room kept for the money at the bottom.
    UI.SUMMARY_LINE, UI.SUMMARY_BOTTOM = 14, 34

    -- Leave room for DEV even when it is turned on with the longest menu open.
    local function menuStep(group, id)
        local height = UI.leftPanel:GetHeight()
        if not height or height <= 0 then
            height = 438 / UI.windowScale()
        end
        local rows = #UI.categories + #group.pages
        for _, page in ipairs(group.pages) do
            if page.kids and (page[1] == id or id:sub(1, #page[1] + 1) == page[1] .. ":") then
                rows = rows + #page.kids
            end
        end
        local search = group.label == "Settings" and 19 or 0
        local room = height + NAV_Y - UI.SUMMARY_BOTTOM - UI.SUMMARY_LINE - search
        return math.min(NAV_STEP, math.max(14, math.floor(room / rows)))
    end

    function UI.layoutMenu(group, id)
        F.Log.phase("layoutPasses")
        id = UI.common.farm.menuID(id)
        UI.menuGroup, UI.menuId = group, id
        local left = UI.leftPanel
        local y, step = NAV_Y, menuStep(group, id)
        local categoryRow, pageRow, last
        for _, c in ipairs(UI.categories) do
            c:ClearAllPoints()
            c:SetHeight(step)
            c:SetPoint("TOPLEFT", left, "TOPLEFT", NAV_X, y)
            y = y - step
            if c.group == group then
                c.selected:Show()
                categoryRow = c
            else
                c.selected:Hide()
            end
            for _, sub in ipairs(c.subs) do
                if c.group == group then
                    sub:ClearAllPoints()
                    sub:SetHeight(step)
                    sub:SetPoint("TOPLEFT", left, "TOPLEFT", NAV_X, y)
                    y = y - step
                    last = sub
                    -- A view ("journal:flip") opens its page's entry; a page id that only starts the same
                    -- way ("settings:keys" under "settings") is an entry of its own.
                    local open = sub.id == id or #(sub.kids or {}) > 0 and id:sub(1, #sub.id + 1) == sub.id .. ":"
                    if open then
                        sub.selected:Show()
                        pageRow = sub
                    else
                        sub.selected:Hide()
                    end
                    sub:Show()
                    for i, k in ipairs(sub.kids or {}) do
                        if open then
                            k:ClearAllPoints()
                            k:SetHeight(step)
                            k:SetPoint("TOPLEFT", left, "TOPLEFT", NAV_X, y)
                            y = y - step
                            -- The page itself (no view chosen) is its first view.
                            if k.id == id or (i == 1 and id == sub.id) then
                                k.selected:Show()
                                pageRow = k
                            else
                                k.selected:Hide()
                            end
                            k:Show()
                        else
                            k:Hide()
                        end
                    end
                else
                    sub:Hide()
                    for _, k in ipairs(sub.kids or {}) do
                        k:Hide()
                    end
                end
            end
        end
        y = y - UI.common.placeSettingSearch(group, last)
        UI.summary:ClearAllPoints()
        UI.summary:SetPoint("TOPLEFT", left, "TOPLEFT", 9, y - 8)
        UI.summary:SetPoint("TOPRIGHT", left, "TOPRIGHT", -4, y - 8)
        UI.summaryTop = y - 8
        UI.fitSummary()
        return categoryRow, pageRow
    end

    -- A long menu (Analytics with its views open) leaves less room: the summary keeps only the lines
    -- that fit above the money at the bottom, or none, rather than run out of the window. Asked again
    -- at each refresh of the summary: the panel measured while the window was still being laid out
    -- was short, and the summary stayed cut to four lines until another page was opened.
    function UI.fitSummary()
        local left, top = UI.leftPanel, UI.summaryTop
        local height = left and top and left:GetHeight()
        UI.devWarning:SetShown(F.Log.dev())
        if type(height) == "number" and height > 0 then
            local extra = F.Log.dev() and UI.SUMMARY_LINE or 0
            local lines = math.floor((height + top - UI.SUMMARY_BOTTOM - extra) / UI.SUMMARY_LINE)
            UI.summaryLines = math.max(0, lines)
            if lines >= 1 then
                UI.summary:SetMaxLines(lines)
                UI.summary:Show()
            else
                UI.summary:Hide()
            end
        end
    end

    -- The selected deal leaves the page (ignored, or hidden by the page's filter): a price quote asked
    -- for it goes with it, else the Buy button's Confirm would buy an item that is no longer selected.
    local function dropSelection()
        local op = F.Trade.op
        if op and op.key == UI.selected and (op.state == "quote" or op.state == "quoted") then
            F.Trade.cancel()
        end
        UI.selected = nil
    end

    function UI.show(id)
        UI.common.stopTransition()
        if id == "deals:shop" then
            id = "shop"
        end
        -- Names the pages had before; Sharing is part of Scanning, and the diagnostics stand under
        -- Alerts in this window.
        id = ({
            ["settings:general"] = "settings",
            ["settings:auto"] = "settings:scan",
            ["settings:share"] = "settings:scan",
            ["settings:sniper"] = "settings:scan",
            ["settings:developer"] = "settings:messages",
            ["advisor:gather"] = "farm:gather",
        })[id] or id
        if F.Log.dev() then
            F.Log.trace("show", "%s", tostring(id))
        end
        local page, filter = id:match("^(%a+):?(%a*)$")
        if not page or not UI.pages[page] then
            page, filter, id = "deals", "all", "deals:all"
        end
        if page ~= UI.section and UI.materialRun then
            UI.common.clearMaterialRun()
        end
        if F.Trade.op and ((page == "shop") ~= (UI.section == "shop") or page == "shop" and filter == "hidden") then
            F.Trade.cancel()
        end
        if page == "shop" then
            local hidden = filter == "hidden"
            if UI.shopHidden ~= hidden then
                UI.shopSelected = nil
            end
            UI.shopHidden = hidden
        end
        if UI.selected and (page ~= "deals" or filter ~= UI.filter) and F.Deals.review(UI.selected, UI.filter) then
            dropSelection()
        end
        UI.section = page
        if page ~= "deals" then
            UI.buyHoverKey = nil
        end
        -- Another page: a key capture still waiting ends (in the game the catcher's OnHide does it too).
        if UI.capturing and id ~= "settings:keys" then
            UI.cancelCapture()
        end
        if page == "settings" then
            UI.setSettingsFrame(filter ~= "" and filter or "general")
        end
        if page == "advisor" then
            UI.advisorView = filter ~= "" and filter or "plan"
        end
        if page == "farm" then
            UI.farmView = filter ~= "" and filter or "all"
            F.FarmView.opened(UI.farmView)
        end
        if page == "journal" then
            UI.journalFilter = filter ~= "" and filter or "all"
            if UI.lotTable then
                UI.lotTable.offset = 0
            end
        end
        if page == "sell" then
            -- The view of My items comes with the id; the page itself opens its first view, For sale.
            local view = filter == "hidden" and "hidden" or "sale"
            if view ~= UI.sellView then
                UI.sellView, UI.sellSelected = view, nil
                if UI.sellPrice then
                    UI.sellPrice:SetText("")
                end
            end
        end
        if page == "deals" then
            UI.filter = filter ~= "" and filter or "all"
            UI.dealPage = 1
            -- A lot that pays both ways answers with the route of the page shown (Deals.get).
            F.Deals.view = UI.filter
            local d = UI.selected and F.Deals.get(UI.selected, "all")
            local hidden = d and UI.filter == "all" and not F.Trade.op and not UI.matchesAll(d, F.Engine.clock())
            if hidden or d and not F.Deals.route(d, UI.filter) then
                dropSelection()
            end
            local op = F.Trade.op
            if
                op
                and op.key == UI.selected
                and (op.state == "quote" or op.state == "quoted")
                and not F.Trade.matchesQuote(UI.selected)
            then
                F.Trade.cancel()
            end
        else
            F.Deals.view = nil
        end
        F.db.ui = F.db.ui or {}
        F.db.ui.section = id
        local group = UI.groupOf(id)
        group.current = id
        for key, p in pairs(UI.pages) do
            if key == page then
                p:ClearAllPoints()
                p:SetPoint("TOPLEFT", UI.right, "TOPLEFT", 3, -3)
                p:SetPoint("BOTTOMRIGHT", UI.right, "BOTTOMRIGHT", -3, 3)
                p:Show()
            else
                p:Hide()
            end
        end
        local changedGroup, previous = UI.menuGroup ~= group, UI.menuId
        local categoryRow, pageRow = UI.layoutMenu(group, id)
        UI.refresh()
        if previous ~= id then
            if changedGroup then
                UI.common.transition(UI.frame, "section", UI.pages[page], categoryRow)
            else
                UI.common.transition(UI.frame, "tab", UI.pages[page], pageRow)
            end
        end
    end

    -- Bottom bar of a page: explanation text on the left, buttons on the right.
    local function footer(page, height, font)
        local bar = CreateFrame("Frame", nil, page)
        bar:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
        bar:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 0, 0)
        bar:SetHeight(height)
        local line = bar:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 0.82, 0, 0.25)
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, 0)
        line:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, 0)
        bar.text = text(bar, font or "GameFontHighlight")
        bar.text:SetPoint("TOPLEFT", bar, "TOPLEFT", 8, -6)
        bar.text:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -6)
        bar.text:SetSpacing(2)
        return bar
    end

    -- Why the Resale page is empty: what the last scan rejected its items for, the most common first,
    -- each with what would change it.
    local NO_RESALE = {
        thin = "%d sell, but too few purchases were seen yet to buy enough of them",
        collecting = "%d are still being learned: under an hour of full scans has seen no sale yet (each scan adds to it)",
        not_selling = "%d are not bought at the price they would resell at",
        small = "%d would earn less than your minimum (%s and %d%% return, Settings)",
        budget = "%d cost more than your budget allows (%s; one item at most %s)",
        enough_stock = "%d: you already hold as much as may be bought of them",
        blocked = "%d are on your ignore list",
    }
    function UI.noResaleText(stats)
        stats = stats or {}
        local lines = { L("No resale right now. Why, for the items of the last scan:") }
        if not UI.common.rejectionReasons(lines, stats.resaleReasons or stats.reasons, NO_RESALE, false) then
            lines[#lines + 1] = "- " .. L("no item has a price gap to resell into")
        end
        lines[#lines + 1] = string.format(
            L("Budget: %s; one item at most %s; minimum profit %s."),
            U.money(F.Deals.budget()),
            UI.common.limitMoney(F.Deals.itemBudget()),
            UI.common.leastProfit()
        )
        local onePair = stats.onePair or 0
        if onePair > 0 and onePair * 2 >= (stats.salesReady or 0) then
            local cooldown = F.Scan.cooldown and F.Scan.cooldown() or 0
            lines[#lines + 1] = ""
            lines[#lines + 1] = string.format(
                L(
                    "Sales data is being collected: %d items were measured over one pair of scans, and resale buys at most 2 of each until a second pair. The next full scan (%s) adds it."
                ),
                onePair,
                cooldown > 0 and string.format(L("in %d:%02d"), math.floor(cooldown / 60), cooldown % 60) or L("now")
            )
        end
        return table.concat(lines, "\n")
    end

    -- Create the compact table and its footer used by pages whose rows end above a button bar.
    -- Keeping these two frames together prevents page-specific copies from drifting in height.
    local function pageTable(p, bottom, columns, rows, onClick)
        local list = CreateFrame("Frame", nil, p)
        list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
        list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, bottom)
        return table_(list, columns, rows, onClick), footer(p, bottom - 4, "GameFontHighlightSmall")
    end

    -- A message Classic has no words of its own for reads as in the Modern look, not as its code.
    setmetatable(MESSAGES, { __index = UI.common.messages })
    -- Locals the page files (UI*.lua, loaded after this file) share.
    UI.shared = {}
    UI.shared.F = F
    UI.shared.U = U
    UI.shared.L = L
    UI.shared.MESSAGES = MESSAGES
    UI.shared.text = text
    UI.shared.button = button

    -- A Duration button's label: its hours on this client (Trade.DURATION_HOURS), or Auto.
    function UI.durationLabel(d)
        return d == 0 and "Best" or tostring(F.Trade.DURATION_HOURS[d])
    end
    UI.shared.editbox = editbox
    UI.shared.place = place
    UI.shared.hint = UI.tip
    UI.shared.icon = icon
    UI.shared.nameOf = nameOf
    UI.shared.atlas = atlas
    UI.shared.table_ = table_
    UI.shared.dropSelection = dropSelection
    UI.shared.footer = footer
    UI.shared.pageTable = pageTable
    UI.shared.inset = inset
end)
