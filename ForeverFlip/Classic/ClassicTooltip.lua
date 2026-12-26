-- ForeverFlip v3.5.0-beta.1 (UI/UITooltip.lua), adapted for the current engine.
ForeverFlip.classicWindow(function()
    -- Item tooltips in the Classic look: its rules around the block and its order of the parts. What each
    -- part says is written once, in UITooltip.lua.
    local UI = ForeverFlip.UI
    local S = UI.shared
    local F = S.F
    local U = S.U
    local L = S.L
    local slotName = S.slotName

    UI.priceWhy = UI.common.priceWhy
    UI.signed = UI.common.signed

    local tipLine = UI.common.tipLine
    local ownSelling = UI.common.ownSelling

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

    local stackOf = UI.common.stackOf

    local recommendation = UI.common.recommendation
    local lastSale = UI.common.lastSale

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
        local row, listing = UI.rowTip, nil
        if
            row
            and row.id == id
            and tooltip == GameTooltip
            and (not tooltip.GetOwner or tooltip:GetOwner() == row.owner)
        then
            key = row.key
            listing = row.owner and rawget(row.owner, "bestWay")
        end
        if not key then
            return
        end
        -- The game draws an item's tooltip again several times a second while it is shown (three
        -- times in one frame, then every 0.25 s, in the trace): the lines worked out for the same item
        -- are written again until the data changes (F.Engine.version) or UI.TIP_KEEP passes. The parts
        -- are compared one by one: joining them into one string made a table on every redraw.
        -- Two stacks of one item share a link, not their count or whether the player wears a copy.
        local stack, bound = stackOf(data, id), UI.neverAuctioned(data, id)
        local scope, version = F.Engine.scope(), F.Engine.version
        local moment = GetTime and GetTime() or F.Engine.clock()
        local kept = UI.tipCache
        if
            kept
            and kept.classic
            and kept.listing == listing
            and kept.link == link
            and kept.key == key
            and kept.stack == stack
            and kept.bound == bound
            and kept.scope == scope
            and kept.version == version
            and moment - kept.at < UI.TIP_KEEP
            and moment >= kept.at
        then
            UI.tipBlock(tooltip, kept.calls, kept.house, kept.colour)
            return
        end
        UI.tipCache = nil
        local market = F.Data.market(F.db, scope)
        local h = market.history[key]
        F.Data.holdRead(h)
        if type(h) ~= "table" then
            h = nil
        end
        local position = F.Engine.char().positions[key]
        local onSale, onSalePrice = ownSelling(key)
        local usual = F.Market.usual(h)
        -- The same sum as the Sell page and its Best column (F.Trade.quote).
        local quote = F.Trade.quote(key, id)
        local advice = quote and quote.best and quote or nil
        local lastSold = lastSale(key)
        local order = prefs.tooltipSelling ~= false and F.Orders.of(id)
        if not usual and not position and onSale == 0 and not advice and not lastSold and not order then
            return
        end
        local now = F.Engine.clock()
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

        local selling = prefs.tooltipSelling ~= false
        if selling then
            section("Selling")
            UI.common.tipVendor(line, id, stack, advice)
            local low, lowAt, lowOwn = UI.lowestFor(market.history, key, id, now)
            if low then
                line("Lowest AH price", U.money(low), UI.age(lowAt) .. (lowOwn and (", " .. L("yours")) or ""))
            end
            UI.common.tipUsual(tooltip, line, grey, key, h, stack, advice, now)
        end
        if prefs.tooltipWarnings ~= false then
            UI.common.tipWarnings(tooltip, id, h, now)
        end
        if order then
            UI.common.tipOrder(tooltip, id, section, grey)
        end
        local crafts = UI.craftRoutes(id, 3, now)
        if selling then
            UI.common.costToMake(line, id)
            UI.common.tipMade(tooltip, line, grey, id, crafts, advice, now)
        end
        local timing = h and F.Market.timing(h, now)
        if prefs.tooltipTimes ~= false and F.Market.showTimes(timing) then
            tooltip:AddLine(" ")
            line("Best time for buy", slotName(timing.low))
            line("Worst time for buy", slotName(timing.high))
        end
        -- The deal list is the last open house's (as ForeverFlipAPI.GetDeal): once a neutral house
        -- closes, its deals are not on sale at the faction house the prices above come from.
        local sameHouse = not F.Deals.scope or F.Deals.scope == scope
        local deal = sameHouse and F.Deals.get(key, "all") or nil
        -- One recommendation, with its reason.
        local flip = UI.common.tipResale(deal, key)
        local plan = listing and listing.plan
        if plan then
            flip, advice = nil, listing.display or listing.quote
        end
        local chainAdvice, why = UI.common.tipAdvice(id, key, h, advice, flip)
        local sellQty = plan and plan.qty or F.Deals.sellQty(flip, key)
        local best, _, bestRoute, bestEntry, close =
            recommendation(UI.chainFor(key, id, chainAdvice, now, sellQty, crafts, plan))
        if selling and deal and U.finite(deal.cost) and (deal.qty or 0) > 0 then
            UI.common.tipDealLots(tooltip, deal, grey)
        end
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
            tooltip:AddLine("    " .. grey(UI.common.unlikelyNote(bestEntry)), 1, 1, 1, true)
        end
        if h and not bound and prefs.tooltipDemand ~= false then
            section("Demand")
            line("Your last scan", U.finite(market.scannedAt) and UI.age(market.scannedAt) or L("none yet"))
            local at = plan and plan.price or chainAdvice and chainAdvice.net and chainAdvice.post or usual
            if at then
                UI.common.tipDemand(tooltip, line, grey, key, h, at, sellQty, now, plan, flip)
            end
        end
        if h and not bound and prefs.tooltipReferences ~= false then
            section("References")
            local ref = UI.referenceFor(key, h, now)
            UI.common.tipReferences(line, ref)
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
            listing = listing,
            link = link,
            key = key,
            stack = stack,
            bound = bound,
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
