-- The tooltips of the buttons that buy: what the click costs, what it brings and what can go wrong,
-- one figure to a line (UI.common.showCard draws them). Each figure stands once.
local UI = ForeverFlip.UI
local S = UI.shared
local F = S.F
local U = S.U
local L = S.L
local M = F.Market

local function add(rows, label, value)
    if value then
        rows[#rows + 1] = { label, value }
    end
end
local function note(rows, text, tone)
    if text then
        rows[#rows + 1] = { text, tone = tone }
    end
end
local function gap(rows)
    rows[#rows + 1] = { gap = true }
end
local function whole(v)
    return U.money(math.floor(v + 0.5))
end
local function withShare(profit, cost)
    return UI.signed(profit) .. (cost > 0 and string.format(" (%d%%)", UI.pct(profit / cost)) or "")
end

-- What a unit brings elsewhere, when it is worth knowing beside a resale.
local function elsewhere(rows, d)
    local vendor = F.AH.vendorPrice(d.id, true)
    add(rows, L("Merchant pays"), U.finite(vendor) and vendor > 0 and U.money(vendor) or nil)
    if d.kind == "gear" then
        local value = F.Disenchant.value(d.id)
        add(
            rows,
            L("Disenchant"),
            U.finite(value)
                    and "~" .. whole(value) .. (F.Disenchant.canDisenchant() and "" or " " .. L("(requires Enchanting)"))
                or nil
        )
    end
end

-- Two names and how many more: a commodity deal can have a dozen sellers. The realm is said only when
-- it is another one than the player's.
local function sellerNames(names)
    local shown = {}
    for i = 1, math.min(2, #names) do
        shown[i] = F.Sellers.shortName(names[i])
    end
    local text = table.concat(shown, ", ")
    return #names > 2 and text .. " " .. string.format(L("and %d more"), #names - 2) or text
end

local function resale(rows, d, o)
    local qty, cost, now = o.qty, o.cost, o.now
    local net = M.net(d.exit, qty)
    local risk = U.finite(d.risk) and math.floor(d.risk * qty / d.qty + 0.5) or M.postDeposit(d.id, d.kind, qty)
    add(rows, L("Sells at"), U.money(d.exit) .. (qty > 1 and " " .. L("each") or ""))
    add(rows, L("Other endings"), d.siblingPrice and "~" .. U.money(d.siblingPrice) or nil)
    if o.brief and d.siblingPrice then
        add(rows, L("Deposit at risk"), U.money(risk))
    end
    if not o.brief then
        add(rows, string.format(L("Cut %d%%"), UI.pct(M.CUT)), UI.common.minus() .. U.money(qty * d.exit - net))
        add(rows, L("Deposit at risk"), U.money(risk))
        add(rows, L("Break-even"), U.money(M.breakEven(cost, qty)) .. (qty > 1 and " " .. L("each") or ""))
    end
    gap(rows)
    add(rows, L("Profit"), withShare(net - cost - risk, cost))
    local saleChance, approx, parts = UI.dealSaleChance(d, now)
    local estimate = o.estimate
    local perDay = estimate and estimate.known and estimate.perDay or nil
    local loses = false
    if U.finite(saleChance) then
        -- The whole deal has the figure of its row; a part of it is worked out here.
        local row = cost == d.cost and qty == d.qty and UI.dealExpected(d, now)
        local vendor = F.AH.vendorPrice(d.id, true)
        local worth = d.worth and d.worth * qty / d.qty
        local expected = row or M.expectedProfit(net, cost, risk, saleChance, (vendor or 0) * qty, worth)
        add(rows, L("Expected"), (approx and "~" or "") .. UI.signed(math.floor(expected + 0.5)))
        loses = expected < 0 and net - cost - risk > 0
        local daily = o.brief and M.dayReturn(expected, cost, qty, perDay)
        if daily then
            local tone, sign = UI.C.good, "+"
            if daily < 0 then
                tone, sign = UI.C.bad, UI.common.minus()
            end
            add(rows, L("Return a day"), string.format("%s%s%.1f%%|r", tone, sign, math.abs(daily) * 100))
        end
    end
    gap(rows)
    local age = not approx and type(parts) == "table" and U.finite(parts.age) and parts.age or 0
    local old = age >= M.SHOW_AGE and "  •  " .. string.format(L("sales data %d h old"), math.floor(age / 3600)) or ""
    add(
        rows,
        L("Sale chance"),
        U.finite(saleChance)
                and (approx and UI.saleChanceEstimateText(saleChance) or UI.saleChanceText(saleChance)) .. old
            or UI.common.none()
    )
    local quality = M.quality(o.history, d.exit, now)
    local from = o.brief and perDay and UI.rateSource(estimate, true)
    add(
        rows,
        L("Est./day"),
        perDay and UI.perDayText(perDay, quality, estimate) .. (from and "  •  " .. from or "") or UI.common.none()
    )
    if perDay and perDay > 0 then
        add(rows, L("Time to sell"), UI.duration(qty / perDay * 86400))
    end
    local seen = o.brief and M.saleEvidence(o.history, math.floor(0.85 * d.exit))
    add(rows, L("Purchases seen"), seen and string.format(L("%d, median %s"), seen.buys, U.money(seen.median)) or nil)
    local change, before, current = M.dayChange(o.history, now)
    if change then
        add(rows, L("Market in 24 h"), UI.C.white .. string.format("%+.1f%%|r", change * 100))
    end
    if o.brief then
        gap(rows)
    end
    elsewhere(rows, d)
    if o.brief then
        add(rows, #o.sellers > 1 and L("Sellers") or L("Seller"), o.sellers[1] and sellerNames(o.sellers) or nil)
    end
    gap(rows)
    if loses then
        note(
            rows,
            L("On average this loses money: it may not sell, and then the stock is worth less than you paid."),
            "warn"
        )
    end
    if change and change <= M.WARN_DROP - 1 then
        note(
            rows,
            string.format(L("The price fell in a day: from %s to %s."), U.money(before), U.money(current)),
            "dim"
        )
    end
    note(rows, UI.warNote(parts), "warn")
    if d.weak and (not perDay or perDay <= 0) then
        note(rows, L("No sales seen near this price, so this resale is a gamble."), "warn")
    end
    if o.brief then
        note(rows, UI.exitWhy(d, o.history), "dim")
        if d.strategy == "median" then
            note(
                rows,
                string.format(
                    L(
                        "Market reset buys every lot below the target price (%d lots, up to %s per unit). Other sellers can undercut you before you sell."
                    ),
                    d.lots and #d.lots or 0,
                    U.money(d.maxUnit or d.exit or 0)
                ),
                "dim"
            )
        end
    end
    if quality and not quality.reliable then
        note(rows, UI.noReliable(quality), "dim")
    elseif estimate and estimate.siteAt then
        note(rows, UI.siteDemandNote(), "dim")
    end
    if U.finite(saleChance) and not o.brief then
        note(
            rows,
            L(
                "Profit counts the cut and one lost deposit. Expected also counts the chance it does not sell: the stock is then worth the vendor price or half of the sale."
            ),
            "dim"
        )
    end
end

-- The suggestion to try one unit at a merchant before buying a stack, or nil (Deals.testBuy).
function UI.common.testBuyNote(d)
    if F.Trade.takingOne(d) then
        return L("This buys one unit to try at a merchant.")
    end
    local try = F.Deals.testBuy(d)
    if try == "buy" then
        return L("No merchant has paid you for this item yet. Shift-click Buy to buy one unit and try it first.")
    elseif try == "sell" then
        return L("No merchant has paid you for this item yet. You have some: sell it to a merchant before buying more.")
    end
end

local function vendorSale(rows, d, o)
    local offer = d.offer or d
    add(rows, L("Merchant pays"), U.money(d.exit) .. (o.qty > 1 and " " .. L("each") or ""))
    gap(rows)
    add(rows, L("Profit"), withShare(o.qty * d.exit - o.cost, o.cost))
    gap(rows)
    if d.short then
        note(rows, string.format(L("You need %s to buy this offer."), U.money(offer.cost or 0)), "warn")
    elseif (offer.qty or 0) > (d.qty or 0) and d.qty > 0 and not F.Trade.takingOne(d) then
        note(
            rows,
            string.format(
                L("You can buy part of the offer now. The rest needs %s more."),
                U.money(math.max(0, (offer.cost or 0) - (d.cost or 0)))
            )
        )
    end
    if d.refused then
        note(rows, L("A merchant has refused this item before: check that it can be sold before buying."), "warn")
    end
    note(rows, UI.common.testBuyNote(d))
    if d.vendorHow == "estimate" then
        note(rows, L("The vendor price includes the safety margin in Settings > Buying."), "dim")
    end
    note(rows, L("A merchant takes no cut and no deposit."), "dim")
end

local function disenchant(rows, d, o)
    add(rows, L("Materials bring"), "~" .. U.money(d.exit) .. (o.qty > 1 and " " .. L("each") or ""))
    add(rows, L("Sold whole"), d.keep and U.money(d.keep) or nil)
    gap(rows)
    add(rows, L("Profit"), withShare(o.qty * d.exit - o.cost, o.cost))
    local all, single, color = UI.common.lossChance(d)
    if single then
        all = string.format(L("%s  •  a single one %s"), all, single)
    end
    add(rows, L("Chance of a loss"), all and color .. all .. "|r")
    gap(rows)
    local low, high = F.Disenchant.observedRange(d.id)
    if low then
        note(rows, string.format(L("Your own disenchants brought %s to %s."), U.money(low), U.money(high)))
    end
    note(rows, L("Profit is an average: one item can bring less than you paid, several even out."), "dim")
end

local function ownUse(rows, d, o)
    add(rows, L("Your limit"), U.money(d.exit) .. (o.qty > 1 and " " .. L("each") or ""))
    add(rows, L("Below your limit"), UI.signed(math.floor(o.qty * d.exit - o.cost + 0.5)))
end

-- `o`: qty, cost and quoted of the purchase (UI.common.purchaseLot), op, estimate, history, now.
-- `brief` (UI.common.detailTip): the deal as its row has it, without the arithmetic of the purchase.
function UI.common.dealTip(title, d, o)
    if not d then
        return nil
    end
    local rows, card = {}, { title = title }
    card.rows = rows
    if d.checkFailed then
        note(rows, L("No complete reply. Use Check price to retry."), "warn")
    end
    if d.pendingDeposit then
        note(rows, L("Waiting for item data to calculate the deposit. Check the price again once it loads."), "warn")
        return card
    elseif d.provisional then
        note(
            rows,
            d.browseUnit
                    and string.format(
                        L("Lowest price %s. Quantity and profit await verification."),
                        U.money(d.browseUnit)
                    )
                or L("Price only. Check the exact listings before buying."),
            "warn"
        )
        return card
    elseif d.limitsChanged and not d.review then
        note(rows, L("Check the current listings to update this offer."), "warn")
        return card
    end
    local offer = d.offer or d
    o.qty, o.cost = o.qty or d.qty, o.cost or d.cost
    if (o.qty or 0) < 1 then
        o.qty, o.cost = offer.qty, offer.cost
    end
    if not U.finite(o.qty) or o.qty < 1 or not U.finite(o.cost) or o.cost <= 0 then
        return card
    end
    if d.review then
        note(rows, L("Review only") .. ": " .. L("this offer is outside your limits or not proven yet."), "warn")
        for _, limit in ipairs(UI.common.reviewLimits(d)) do
            add(rows, L(limit.label), string.format(L("set %s  •  here %s"), limit.now, limit.this))
        end
        gap(rows)
    end
    local offered = offer.qty or 0
    local sellers, uncertain = F.Sellers.details(d)
    o.sellers = sellers
    if o.brief and offered <= o.qty then
        if o.qty > 1 then
            add(rows, L("Buy"), o.qty .. " × " .. UI.averageCost(o, U.money))
        end
    elseif offered > o.qty then
        add(rows, L("Quantity"), string.format(L("%d of %d"), o.qty, offered))
    elseif o.qty > 1 then
        add(rows, L("Quantity"), tostring(o.qty))
    end
    if o.qty > 1 and not (o.brief and offered <= o.qty) then
        add(rows, L("Avg each"), UI.averageCost(o))
    end
    local total = (o.brief and U.money or U.tradeMoney)(o.cost)
    if o.quoted and o.op and o.op.estimate and o.op.estimate ~= o.cost then
        total = total .. "  (" .. string.format(L("was %s"), U.tradeMoney(o.op.estimate)) .. ")"
    end
    add(rows, o.quoted and L("Final total") or L("Estimated total"), total)
    if U.finite(d.exit) and d.exit > 0 then
        if d.mode == "flip" then
            resale(rows, d, o)
        elseif d.mode == "vendor" then
            vendorSale(rows, d, o)
        elseif d.mode == "disenchant" then
            disenchant(rows, d, o)
        else
            ownUse(rows, d, o)
        end
    end
    gap(rows)
    if d.carry and not d.order then
        note(rows, string.format(L("Unique item: you can carry %d more, so the deal stops there."), d.carry))
    end
    local lost, sold, bought = F.Advisor.record(d.key)
    if lost then
        note(
            rows,
            string.format(L("This item has lost you %s so far (%d sold of %d bought)."), whole(lost), sold, bought),
            "bad"
        )
    end
    if uncertain then
        note(rows, L("Seller uncertain. The auction house may choose the supplier."), "warn")
    end
    if not o.brief or d.mode ~= "flip" then
        add(rows, #sellers > 1 and L("Sellers") or L("Seller"), sellers[1] and sellerNames(sellers) or nil)
    end
    if o.brief then
        add(rows, L("Levellers use it"), UI.common.levellers(d.id))
    end
    return card
end

-- The selected deal under the pointer: its figures in the order a player asks for them (what it costs,
-- what it brings, how soon and how surely it sells), then what to know before buying. It was one text
-- of a dozen sentences, with every seller of a commodity by the full name.
function UI.common.detailTip(d, estimate, h, now)
    local name = UI.common.nameOf(d.key, d.link, d.name)
    return UI.common.dealTip(
        U.linkTitle(name) or name,
        d,
        { brief = true, estimate = estimate, history = h, now = now }
    )
end

-- The hover of Check price: what it reads. An offer that cannot be bought yet has no Buy button to
-- say why, so its figures are here.
function UI.common.checkTip(card, blocked)
    local lead = L("Reads this item's current listings. Nothing is bought.")
    return { title = L("Check price"), lead = lead, rows = blocked and card and card.rows or nil }
end

function UI.common.bidTip(c, row, now)
    local rows = {}
    if row.qty > 1 then
        add(rows, L("Quantity"), tostring(row.qty))
    end
    add(rows, L("Your bid"), U.money(row.cost))
    add(rows, row.route == "vendor" and L("Merchant pays") or L("Sells at"), row.exit and U.money(row.exit))
    gap(rows)
    add(rows, L("Profit"), withShare(row.profit, row.cost))
    local saleChance, approx = F.Bids.saleChance(c, now, row)
    add(
        rows,
        L("Sale chance"),
        U.finite(saleChance) and (approx and UI.saleChanceEstimateText(saleChance) or UI.saleChanceText(saleChance))
            or nil
    )
    gap(rows)
    if not row.offer then
        note(rows, L("Check the price first: these figures are from the scan."), "warn")
    end
    note(rows, L("If another player outbids you, the gold comes back by mail."), "dim")
    return { title = L("Bid"), rows = rows }
end
