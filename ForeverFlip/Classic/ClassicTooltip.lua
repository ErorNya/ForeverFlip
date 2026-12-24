-- ForeverFlip v3.5.0-beta.1 (UI/UITooltip.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- ForeverFlip window: item tooltips and the post price reasons.
    -- Moved from UI.lua as it was and loaded after it (ForeverFlip.toc); locals of the
    -- earlier UI files come through UI.shared.
    local UI = ForeverFlip.UI
    local S = UI.shared
    local F = S.F
    local U = S.U
    local L = S.L
    local slotName = S.slotName

    -- "Why <price>: <reason>", grey: the one argument for a sell price, on the tooltip and the Resale
    -- panel alike. how: Market.postPrice's reason ("undercut", "sales", "usual"; "normal" and
    -- "estimate" read as "usual"); cheapest: the lot undercut; h: the item's history.
    -- Price explanations and signed money are identical on both interfaces. Keep one implementation
    -- so changes to the wording or colour cannot drift between Modern and Classic.
    UI.priceWhy = UI.common.priceWhy
    UI.signed = UI.common.signed

    -- Item tooltips: what ForeverFlip knows about the item, for the auction house shown in the header.
    -- Each line says where its number comes from, so nothing reads as more certain than it is:
    --   prices        usual price (and its age), cheapest seen today, units listed at the last scan
    --   sales         units sold per day and the median price of sales seen, once measured
    --   yours         stock you bought (and what it cost), your auctions on sale now
    --   selling one   the vendor price (the client's Sell Price), the auction house after the cut
    --                 and the deposits of the tries it takes to sell, and which pays more
    local tipLine = UI.common.tipLine

    local ownSelling = UI.common.ownSelling

    -- ForeverFlip's tooltip block is replaced by a short warning once the house's scan data
    -- are a day old. Fresh data come either way, and either is enough: a complete full scan in the
    -- game (scannedAt; older saved data: peak.at) or a scan of the house brought by the Sync helper
    -- (syncScanAt, Raw.importCommunity). Sync is optional. Prices, Sure, Est/day, analytics and advice
    -- all come from those data. The game's own lines and other addons' lines are left alone.
    UI.STALE_AFTER = 24 * 3600

    -- The time of the newest scan data of this house, by whichever way they came; nil when none.
    function UI.scanDataAt()
        local market = F.Data.market(F.db, F.Engine.scope())
        local best
        for _, at in ipairs({
            market.scannedAt or (type(market.peak) == "table" and market.peak.at) or false,
            market.syncScanAt or false,
        }) do
            if U.finite(at) and (not best or at > best) then
                best = at
            end
        end
        return best
    end

    -- nil while the data are fresh; otherwise their time (false when there are none).
    function UI.staleData(now)
        local at = UI.scanDataAt()
        if not at then
            return false
        end
        if now - at >= UI.STALE_AFTER then
            return at
        end
        return nil
    end

    -- A rule: n signs split around the middle, and `spaces` more spaces around it (a space is about
    -- half a sign wide, so the width moves in half steps). Measured in the tooltip font; never
    -- divided by the reported width of one "=" (it can be nearly zero on a hidden FontString).
    local MAX_SIGNS = 66
    local function rule(middle, n, spaces)
        local left, pad = math.floor(n / 2), math.floor(spaces / 2)
        local text = UI.C.gold
            .. string.rep("=", left)
            .. "|r"
            .. string.rep(" ", pad)
            .. middle
            .. string.rep(" ", spaces - pad)
            .. UI.C.gold
            .. string.rep("=", n - left)
            .. "|r"
        return text, UI.tipTextWidth(text)
    end

    -- The rule nearest `target` within `limit`: with `over`, the narrowest one at least as wide (the
    -- header must reach the tooltip's edge: a short one stopped a sign or two before it); else the
    -- nearest either way, not past target + 1. A sign wider is the fallback when the meter is wrong.
    local function fitRule(middle, plain, target, limit, over)
        local function measure(n, spaces)
            local text, size = rule(middle, n, spaces)
            -- A width under two pixels a sign is a meter that cannot see the signs.
            if size and size >= plain + n * 2 then
                return text, size
            end
        end
        -- The widest rule of this spacing no wider than `cap`.
        local function widest(spaces, cap)
            local lo, hi, text, size = 1, MAX_SIGNS, nil, nil
            while lo <= hi do
                local n = math.floor((lo + hi) / 2)
                local t, s = measure(n, spaces)
                if t and s <= cap then
                    text, size, lo = t, s, n + 1
                else
                    hi = n - 1
                end
            end
            return text, size, hi + 1
        end
        local best, measured, miss
        local function consider(text, size)
            if not text then
                return
            end
            local off = size - target
            -- Rank: with `over`, reaching the target comes first; then the distance to it.
            local score = (over and off < 0) and (1000 - off) or math.abs(off)
            if not miss or score < miss then
                best, measured, miss = text, size, score
            end
        end
        for spaces = 0, 2 do
            local text, size, next = widest(spaces, over and target or math.min(limit, target + 1))
            consider(text, size)
            -- One sign more: the narrowest rule of this spacing past the target.
            if next <= MAX_SIGNS and (not size or size < target) then
                local t, s = measure(next, spaces)
                if t and s <= limit then
                    consider(t, s)
                end
            end
        end
        return best, measured
    end

    -- The rule as art (UI.tipBlock): the two strokes of the "=" signs, drawn through.
    function UI.tipRuleArt(tooltip)
        local red, green, blue = UI.C.gold:match("(%x%x)(%x%x)(%x%x)$")
        local art = {}
        for i, y in ipairs({ 2, -1 }) do
            local rule = tooltip:CreateTexture(nil, "ARTWORK")
            rule:SetColorTexture(tonumber(red, 16) / 255, tonumber(green, 16) / 255, tonumber(blue, 16) / 255, 0.9)
            rule:SetHeight(1)
            art[i] = { rule, y }
        end
        return art
    end

    function UI.fitTipRules(layout, width)
        local name = UI.C.gold .. "FOREVER FLIP:|r |cff" .. (layout.colour or "ffffff") .. layout.house:upper() .. "|r"
        local head = " " .. name .. " "
        local foot = UI.C.gold .. " X |r"
        local title, ending = UI.tipTextWidth(head), UI.tipTextWidth(foot)
        layout.name, layout.ending, layout.least = name, UI.C.gold .. "X|r", title and ending and title + 54
        if not title or not ending or title > UI.TIP_WIDTH_MAX or ending > UI.TIP_WIDTH_MAX then
            local side = UI.C.gold .. "===|r"
            layout.head, layout.bottom = side .. head .. side, side .. foot .. side
            layout.wrapRules = true
            return
        end
        local skew = UI.tipSkew()
        local target = math.min(UI.TIP_WIDTH_MAX, math.max(width, title + 54))
        local topWidth, bottomWidth
        -- The header reaches the widest line; the X line then matches the header as drawn.
        layout.head, topWidth = fitRule(head, title, target, UI.TIP_WIDTH_MAX, true)
        if not layout.head then
            layout.head, topWidth = head, title
        end
        layout.bottom, bottomWidth = fitRule(foot, ending, topWidth - skew, UI.TIP_WIDTH_MAX)
        if not layout.bottom then
            layout.bottom, bottomWidth = foot, ending
        end
        -- With a narrow font the X line can hit the sign limit first: the header follows it.
        if bottomWidth + skew < topWidth - 3 then
            layout.head, topWidth = fitRule(head, title, bottomWidth + skew, UI.TIP_WIDTH_MAX)
            layout.head, topWidth = layout.head or head, topWidth or title
        end
        layout.fit = { head = topWidth, foot = bottomWidth, skew = skew }
    end

    local function staleWarning(tooltip, at)
        local orange = function(text)
            tooltip:AddLine("  " .. text, 1, 0.6, 0.3, true)
        end
        tooltip:AddLine(UI.C.gold .. "ForeverFlip|r  " .. UI.C.warn .. L("data out of date, not shown") .. "|r")
        orange(
            at and string.format(L("Last auction scan data: %s."), UI.age(at))
                or L("No auction scan data of this house yet.")
        )
        orange(L("Run a Full scan, or Forever Flip Sync and then /reload."))
    end

    -- The market reference of an item (F.Market.marketReference): its prices of the last 14 days
    -- from the player's own scans and from shared (community) scans, apart, with the cheapest of the
    -- last own scan. Only the open house's history is read. Kept per item until the house's scan data,
    -- the item's last scans or the day change, or UI.REFERENCE_KEEP seconds pass (the age of the last
    -- scan decides whether its cheapest says anything of now).
    UI.REFERENCE_KEEP = 300
    UI.referenceCache = {}

    function UI.referenceFor(key, h, now)
        local scope = F.Engine.scope()
        local stamp = table.concat({
            tostring(scope),
            tostring(UI.scanDataAt()),
            tostring(math.floor(now / 86400)),
            tostring(type(h) == "table" and type(h.scan) == "table" and h.scan.at),
            tostring(type(h) == "table" and type(h.shared) == "table" and h.shared.at),
        }, "|")
        local c = UI.referenceCache[key]
        if c and c.stamp == stamp and now - c.at < UI.REFERENCE_KEEP then
            return c.ref
        end
        local ref = F.Market.marketReference(h, now)
        UI.referenceCache[key] = { stamp = stamp, at = now, ref = ref }
        return ref
    end

    local refPercent = UI.common.refPercent
    local stackOf = UI.common.stackOf
    local joinMoney = UI.common.joinMoney

    local recommendation = UI.common.recommendation
    local lastSale = UI.common.lastSale

    -- Item tooltip, in this order (each part only when it has something to say):
    --   header       FOREVER FLIP: the house the prices are for
    --   Selling      vendor, lowest and median auction prices, craft and disenchant values (and what
    --                they bring at the lowest prices now), the best and worst time to buy, and the
    --                recommendation (the production chain's best route), then a deal on the list now
    --   Demand       the last scan, sales a day, purchases seen, Sure at the post price
    --   References   community data, the 14-day median / mean, trends
    --   situational  your stock and auctions
    UI.TIP_KEEP = 2
    function UI.tooltipLines(tooltip, data)
        if not F.db or not F.db.settings.tooltipPrices or not tooltip.GetItem then
            return
        end
        local prefs = F.db.settings
        if prefs.tooltipShift and not (IsShiftKeyDown and IsShiftKeyDown()) then
            -- Pressing Shift later adds the block (UI.shiftPressed).
            UI.tipHeldBack = tooltip
            return
        end
        UI.tipHeldBack = nil
        -- Retail 12 hides some tooltips' items (in combat, among others): a secret link cannot be read.
        local link = F.Compat.tooltipLink(tooltip, data)
        if type(link) ~= "string" then
            return
        end
        local id = tonumber(link:match("item:(%d+)"))
        local key = id and F.AH.keyFor(id, link)
        local row = UI.rowTip
        if
            row
            and row.id == id
            and tooltip == GameTooltip
            and (not tooltip.GetOwner or tooltip:GetOwner() == row.owner)
        then
            key = row.key
        end
        if not key then
            return
        end
        -- The game draws an item's tooltip again several times a second while it is shown (three
        -- times in one frame, then every 0.25 s, in the trace): the lines worked out for the same item
        -- are written again until the data changes (F.Engine.version) or UI.TIP_KEEP passes. The parts
        -- are compared one by one: joining them into one string made a table on every redraw.
        local count, scope, version = UI.tooltipCount, F.Engine.scope(), F.Engine.version
        local moment = GetTime and GetTime() or F.Engine.clock()
        local kept = UI.tipCache
        if
            kept
            and kept.classic
            and kept.link == link
            and kept.key == key
            and kept.count == count
            and kept.scope == scope
            and kept.version == version
            and moment - kept.at < UI.TIP_KEEP
            and moment >= kept.at
        then
            UI.tipBlock(tooltip, kept.calls, kept.house, kept.colour)
            return
        end
        UI.tipCache = nil
        local market = F.Data.market(F.db, F.Engine.scope())
        local h = market.history[key]
        F.Data.holdRead(h)
        if type(h) ~= "table" then
            h = nil
        end
        local position = F.Engine.char().positions[key]
        local onSale, onSalePrice = ownSelling(key)
        local usual, usualAt, sharer = F.Market.usual(h)
        -- The same sum as the Sell page and its Best column (F.Trade.quote).
        local quote = F.Trade.quote(key, id)
        local advice = quote and quote.best and quote or nil
        local lastSold = lastSale(key)
        local order = prefs.tooltipSelling ~= false and F.Orders.of(id)
        if not usual and not position and onSale == 0 and not advice and not lastSold and not order then
            return
        end
        local now = F.Engine.clock()
        -- No sales a day or Sure for an item nobody can buy at the auction house.
        local bound = UI.neverAuctioned(data, id)
        local stale = UI.staleData(now)
        if stale ~= nil then
            staleWarning(tooltip, stale or nil)
            return
        end
        -- The lines are collected first and written by UI.tipBlock, between rules sized to them.
        local target = tooltip
        tooltip = UI.tipRecorder()
        local section, grey, line = UI.common.tooltipWriters(tooltip, UI.C.head)
        local house, colour = UI.houseName()

        -- Each line has a switch of its own (Settings, Tooltips). The writer of a line switched off
        -- does nothing, so the values worked out on the way stay the same for the lines below.
        local function quiet() end
        local write, writeTip = line, tipLine
        local line = prefs.tooltipSelling ~= false and write or quiet
        local tipLine = prefs.tooltipSelling ~= false and writeTip or quiet
        if prefs.tooltipSelling ~= false then
            section("Selling")
        end
        -- The units under the mouse: a bag stack, or 1.
        local stack = stackOf(data, id)
        local vendor, vendorHow = advice and advice.vendor, advice and advice.vendorHow
        -- The item data prices some items no merchant buys (Retail's unread Fated Fortune Card, or one
        -- a merchant was seen refusing): AH.vendorPrice says so, and the tooltip with it.
        local noMerchant = false
        if not vendor then
            local how
            vendor, how = F.AH.vendorPrice(id, true)
            noMerchant = not vendor and how == "seen"
            vendorHow = vendorHow or how
        end
        if noMerchant then
            line("Vendor price", L("not bought by merchants"))
        elseif vendor then
            -- The client's item data is what merchants pay (AH.vendorPrice); a note only when a merchant
            -- was seen paying another price for it.
            local client = vendorHow == "seen" and F.AH.clientVendorPrice(id)
            -- For the whole stack, as the game's Sell Price line.
            local notes = {}
            if stack > 1 then
                notes[#notes + 1] = string.format("%d x %s", stack, U.money(vendor))
            end
            if client and client ~= vendor then
                notes[#notes + 1] = string.format(L("a merchant paid this; item data says %s"), U.money(client))
            end
            line("Vendor price", U.money(vendor * stack), #notes > 0 and table.concat(notes, ", ") or nil)
        end
        local low, lowAt, lowOwn = UI.lowestFor(market.history, key, id, now)
        if low then
            line("Lowest AH price", U.money(low), UI.age(lowAt) .. (lowOwn and (", " .. L("yours")) or ""))
        end
        if usual then
            -- A translated source name must not push the price out of its column.
            line("Median AH price", U.money(usual), UI.age(usualAt))
            if sharer and prefs.tooltipSelling ~= false then
                local source = F.Raw.siteQuote(F.Engine.scope(), key, h, now) and L("Site")
                    or sharer == "community" and L("Community")
                    or sharer
                tooltip:AddLine("    " .. grey(L("shared by") .. " " .. source), 1, 1, 1, true)
            end
            if stack > 1 then
                line("Whole stack", U.money(usual * stack), string.format("%d x %s", stack, U.money(usual)))
            end
            -- What buyers really paid, when it is well under the asking prices: a resale on Deals
            -- counts on this one (resaleCap in Deals), not on the median.
            local cap = F.Market.saleCap(h)
            if cap and cap < usual * 0.9 then
                line("Sales reach", U.money(cap), L("what buyers paid; asking prices are higher"))
            end
        elseif advice and advice.why == "similar" and U.finite(advice.post) then
            -- No price of its own: the one its other versions sell at, as the Sell page suggests.
            line("Median AH price", U.money(advice.post), L("other versions"))
        end
        if prefs.tooltipWarnings ~= false then
            local warnings, news = UI.warningLines(h, now)
            for _, warning in ipairs(warnings) do
                writeTip(tooltip, "  " .. warning, "", 1, 0.6, 0.25)
            end
            if news then
                writeTip(tooltip, "  " .. news, "", 0.8, 0.8, 0.8)
            end
            if F.Season.lastDays(id, now) then
                writeTip(tooltip, "  " .. L("Sell it by 2 January, when Winter Veil ends"), "", 1, 0.6, 0.25)
            end
        end
        if order then
            UI.common.tipOrder(tooltip, id, section, grey)
        end
        UI.common.costToMake(line, id)
        local crafts = UI.craftRoutes(id, 3, now)
        if #crafts > 0 then
            local values, lows, lower = {}, {}, false
            for _, c in ipairs(crafts) do
                values[#values + 1] = c.value
                if c.low then
                    lows[#lows + 1] = c.low
                    lower = lower or c.low < c.value
                end
            end
            line("Craft", joinMoney(values), #crafts == 1 and crafts[1].name or nil)
            if lower then
                tipLine(tooltip, "    " .. grey(L("AH lower price")), joinMoney(lows))
            end
        end
        local de = advice and advice.disenchant
        if de then
            line("Disenchant", U.money(de))
            local deLow = UI.disenchantLow(id, now)
            if deLow and deLow < de then
                tipLine(tooltip, "    " .. grey(L("AH lower price")), U.money(deLow))
            end
        end
        local timing = h and F.Market.timing(h, now)
        if prefs.tooltipTimes ~= false and F.Market.showTimes(timing) then
            tooltip:AddLine(" ")
            write("Best time for buy", slotName(timing.low))
            write("Worst time for buy", slotName(timing.high))
        end
        -- The deal list is the last open house's (as ForeverFlipAPI.GetDeal): once a neutral house
        -- closes, its deals are not on sale at the faction house the prices above come from.
        local sameHouse = not F.Deals.scope or F.Deals.scope == F.Engine.scope()
        local deal = sameHouse and F.Deals.get(key) or nil
        -- One recommendation, with its reason. A resale on Deals sets the auction price: once its lots
        -- are bought, its exit is what the Sell page will suggest (both Market.postPrice).
        local flip = deal and (deal.mode == "flip" and deal or deal.alt and deal.alt.mode == "flip" and deal.alt) or nil
        -- Stock already in the bags is priced as the Sell page posts it: the deal's price holds only
        -- once its lots are bought, which its own line says.
        local ok, bags = pcall(F.Trade.bagCount, key)
        if ok and (tonumber(bags) or 0) > 0 then
            flip = nil
        end
        local chainAdvice, why = advice, nil
        if flip and U.finite(flip.exit) then
            local at = F.Market.advice(id, key, h, flip.exit)
            if at and advice then
                chainAdvice = setmetatable(
                    { net = at.auction, post = flip.exit, belowFloor = false },
                    { __index = advice }
                )
            end
            why = UI.exitWhy(flip, h)
        elseif advice and advice.post then
            if advice.belowFloor then
                why = UI.C.dim .. UI.quoteWhy(advice) .. "|r"
            else
                why = UI.priceWhy(advice.post, advice.why, advice.cheapest, h)
                    or (advice.why and UI.C.dim .. UI.quoteWhy(advice) .. "|r")
            end
        end
        local sellQty = F.Deals.sellQty(flip, key)
        local best, _, bestRoute, bestEntry, close =
            recommendation(UI.chainFor(key, id, chainAdvice, now, sellQty, crafts))
        if deal and U.finite(deal.cost) and (deal.qty or 0) > 0 then
            -- The price of one unit of the lots the deal buys: its count and profit are on the row, and
            -- the one Sure is under Demand.
            local each = math.floor(deal.cost / deal.qty + 0.5)
            local dearest = U.finite(deal.maxUnit) and deal.maxUnit > each and deal.maxUnit or nil
            tipLine(
                tooltip,
                "  " .. L("Deal lots, price each"),
                U.money(each) .. (dearest and " " .. grey(string.format(L("(dearest %s)"), U.money(dearest))) or ""),
                0.25,
                1,
                0.25
            )
        end
        tipLine, line = writeTip, write
        if prefs.tooltipRecommendation == false then
            best, bestEntry = nil, nil
        end
        if best then
            -- "Auction at 5g"; the reason only when another route pays nearly as much.
            tipLine(tooltip, "  " .. L("Recommendation"), UI.C.gold .. best .. "|r", 1, 0.82, 0)
            if close and bestRoute == "auction" and why then
                tooltip:AddLine("    " .. why, 1, 1, 1, true)
            end
        elseif bestEntry and bestEntry.unlikely then
            tipLine(tooltip, "  " .. L("Recommendation"), UI.C.gold .. L("hold, nothing sells now") .. "|r", 1, 0.82, 0)
            tooltip:AddLine(
                "    "
                    .. grey(
                        string.format(
                            L(
                                "At %s the auction house is unlikely to sell (Sure %d%%): wait for buyers or a lower price."
                            ),
                            U.money(bestEntry.post or 0),
                            UI.pct(bestEntry.sure or 0)
                        )
                    ),
                1,
                1,
                1,
                true
            )
        end
        if h and not bound and prefs.tooltipDemand ~= false then
            section("Demand")
            line("Your last scan", U.finite(market.scannedAt) and UI.age(market.scannedAt) or L("none yet"))
            local at = chainAdvice and chainAdvice.net and chainAdvice.post or usual
            if at then
                local s = F.Deals.rateOf(key, h, at, now, sellQty)
                -- The sample behind Est./day and Sure; below the thresholds the reason, not a number.
                local q = F.Market.quality(h, at, now)
                -- The same number as the Deals column (UI.perDayText); "~" and the reason while it rests
                -- on too few scans.
                if s.sibling then
                    local from = s.churn and L("%d days of its listings")
                        or s.peers and L("%d gear items of about this price")
                        or L("%d other versions")
                    line("Estimated sales / day", "~" .. UI.perDayText(s.perDay), string.format(from, s.sibling))
                elseif s.known then
                    line("Estimated sales / day", UI.perDayText(s.perDay, q, s), UI.rateSource(s))
                    if s.siteAt then
                        tooltip:AddLine("    " .. grey(UI.siteDemandNote()), 1, 1, 1, true)
                    elseif not q.reliable then
                        tipLine(tooltip, " ", grey(UI.qualityReason(q)))
                    end
                else
                    line("Estimated sales / day", L("not measured yet (needs two scans)"))
                end
                local e = F.Market.saleEvidence(h, math.floor(at * 0.85))
                line(
                    "Recent sales",
                    e and string.format(L("%d (%d units)"), e.buys, math.floor(e.units + 0.5)) or L("none seen")
                )
                -- The one Sure of the item at the recommended price (Deals.sureAt).
                local sure, approx = F.Deals.sureOf(key, at, sellQty, now)
                local text = L("Sure unknown")
                if sure then
                    text = L("Sure") .. " " .. (approx and UI.sureEstimateText(sure) or UI.sureText(sure))
                end
                line("Sure", string.format(L("Sells at %s - %s"), U.money(at), text))
            end
        end
        if h and not bound and prefs.tooltipReferences ~= false then
            section("References")
            local ref = UI.referenceFor(key, h, now)
            local c = ref.community
            line(
                "Community data",
                (c.n or 0) > 0 and string.format(L("median %s • %d d"), U.money(c.median), c.n) or L("no data")
            )
            local all = ref.combined
            if (all.n or 0) > 0 then
                line("14-day median / mean", U.money(all.median) .. " / " .. U.money(all.mean))
            end
            local parts = {}
            for _, t in ipairs(ref.trends) do
                parts[#parts + 1] = t.change and refPercent(t.change) or "-"
            end
            line("Trend 3d / 7d / 14d", table.concat(parts, " / "))
            UI.common.tipTrend(tooltip, h, now, ref, grey, line)
        end
        if not h and not bound and prefs.tooltipDemand ~= false then
            UI.common.tipGearDemand(
                key,
                now,
                market,
                chainAdvice and chainAdvice.post or advice and advice.post,
                section,
                line
            )
        end
        if prefs.tooltipStock ~= false then
            UI.common.tipStock(tooltip, section, lastSold, position, onSale, onSalePrice, (U.parseKey(key) or {}).id)
        end
        UI.tipCache = {
            classic = true,
            link = link,
            key = key,
            count = count,
            scope = scope,
            version = version,
            at = moment,
            calls = tooltip.calls,
            house = house,
            colour = colour,
        }
        UI.tipBlock(target, tooltip.calls, house, colour)
    end
end)
