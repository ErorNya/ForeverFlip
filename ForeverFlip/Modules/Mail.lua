-- Auction house mail in one click: bought items, sale gold, expired and cancelled items. The
-- click starts a paced run (one mail action every 0.4 s, as fast mail looting errors out). A letter
-- the game refuses stays and the others are taken; with full bags only the gold is.
local F = ForeverFlip
local U = F.Util
local Mail = {}
F.Mail = Mail

Mail.PACE = 0.4
Mail.TRIES = 5 -- times one letter is asked for before the run goes on without it
Mail.WAITS = 3 -- paces the inbox has to say that a letter left before the run takes another one

local SUBJECTS = {
    "AUCTION_EXPIRED_MAIL_SUBJECT",
    "AUCTION_REMOVED_MAIL_SUBJECT",
    "AUCTION_WON_MAIL_SUBJECT",
    "AUCTION_SOLD_MAIL_SUBJECT",
    "AUCTION_OUTBID_MAIL_SUBJECT",
}

-- An auction house mail without cash on delivery, with gold or items to take.
function Mail.isAuction(i)
    local _, _, sender, subject, money, cod, _, hasItem = GetInboxHeaderInfo(i)
    if (cod or 0) > 0 or ((money or 0) <= 0 and not hasItem) then
        return false
    end
    local invoice = GetInboxInvoiceInfo and GetInboxInvoiceInfo(i)
    if invoice then
        return true
    end
    -- A player can use an auction-looking subject. Subject templates alone are
    -- insufficient for a money-moving action. The sender is optional on a few
    -- old clients, so an absent sender remains compatible.
    local auctionSender = _G.AUCTION_HOUSE or _G.AUCTION_HOUSE_MAIL_SUBJECT
    if type(sender) == "string" and sender ~= "" and sender ~= "Auction House" and sender ~= auctionSender then
        return false
    end
    for _, name in ipairs(SUBJECTS) do
        local pattern = U.globalPattern(_G[name])
        if pattern and type(subject) == "string" and subject:match(pattern) then
            return true
        end
    end
    return false
end

-- Accounting from auction mail
-- A seller invoice tells the real sale price, the cut and the deposit; expired and cancelled mails
-- tell which posts failed. A mail is read when its money or items are taken: by the Take auction
-- mail button or by the game's own mailbox (hooked), each mail once.
Mail.snap = {}
Mail.pending = {}

local FAILED = { "AUCTION_EXPIRED_MAIL_SUBJECT", "AUCTION_REMOVED_MAIL_SUBJECT" }

local function read(i)
    local _, _, sender, subject, money, _, days = GetInboxHeaderInfo(i)
    local snap = { subject = subject, money = money, sender = sender }
    snap.ends = U.finite(days) and F.Engine.clock() + days * 86400 or nil
    if GetInboxItemLink then
        local ok, link = pcall(GetInboxItemLink, i, 1)
        snap.link = ok and link or nil
    end
    if GetInboxInvoiceInfo then
        -- type, item, player, bid, buyout, deposit, cut, money delay, eta hour, eta minute, count:
        -- the count is the 11th value. Reading the 10th (the minute of delivery, nearly always 0)
        -- booked no sale from any invoice. Without a count, the subject's "(5)" tells it.
        local kind, item, player, bid, buyout, deposit, consignment, _, _, _, count = GetInboxInvoiceInfo(i)
        if not U.finite(count) or count < 1 then
            count = tonumber(type(subject) == "string" and subject:match("%((%d+)%)%s*$")) or 1
        end
        if type(kind) == "string" then
            snap.invoice = {
                kind = kind,
                item = item,
                player = player,
                bid = bid or 0,
                buyout = buyout or 0,
                deposit = deposit or 0,
                cut = consignment or 0,
                count = count or 1,
            }
        end
    end
    return snap
end

-- Invoice identity survives inbox updates and taking gold from a mail that still holds items.
local function signature(snap)
    local inv = snap.invoice or {}
    return table.concat({
        tostring(snap.sender),
        tostring(snap.subject),
        tostring(snap.link),
        tostring(inv.kind),
        tostring(inv.item),
        tostring(inv.bid),
        tostring(inv.count),
        tostring(inv.deposit),
        tostring(inv.cut),
    }, "\031")
end

local settleJob
local book

-- Sales are booked while their letter still waits in the mailbox, and Mail.snap is empty after a /reload or a new
-- login. So the character keeps which letters are booked: mailBooked = { { sig, ends } }, `ends` = when the game
-- deletes the letter. Letters with the same figures are told apart by that time only, and it stays the same to a
-- few seconds. In this session a letter carries its entry along (snap.mark).
local LIFE, SAME_END, SAME_LETTER = 31 * 86400, 3600, 60
-- A letter asked for this many seconds ago and gone now was taken, not only left out of a full mailbox's list.
local TAKE_ANSWER = 10

local function plain(sig)
    return (sig:gsub("%c", "|"))
end

local function keepBooked(snap)
    local c = F.Engine.char()
    c.mailBooked = type(c.mailBooked) == "table" and c.mailBooked or {}
    snap.mark = {
        sig = plain(signature(snap)),
        ends = math.floor(snap.ends or F.Engine.clock() + LIFE),
    }
    c.mailBooked[#c.mailBooked + 1] = snap.mark
end

local function forgetBooked(snap)
    local c = snap.mark and F.db and F.Engine.char()
    for i, b in ipairs(c and type(c.mailBooked) == "table" and c.mailBooked or {}) do
        if b == snap.mark then
            table.remove(c.mailBooked, i)
            break
        end
    end
    snap.mark = nil
    if c and type(c.mailBooked) == "table" and #c.mailBooked == 0 then
        c.mailBooked = nil
    end
end

-- Pairs the letters known before with those listed now, each once, the closest end times first: `oldName` and
-- `newName` tell what must be equal, `within` how many seconds the ends may differ. Paired ones leave both lists.
local function pairUp(old, new, oldName, newName, within, onPair)
    local byName, close = {}, {}
    for i, o in ipairs(old) do
        local name = oldName(o)
        byName[name] = byName[name] or {}
        table.insert(byName[name], i)
    end
    for j, n in ipairs(new) do
        for _, i in ipairs(byName[newName(n)] or {}) do
            local apart = old[i].ends and n.ends and math.abs(old[i].ends - n.ends) or 0
            if apart <= within then
                close[#close + 1] = { i = i, j = j, apart = apart }
            end
        end
    end
    table.sort(close, function(a, b)
        if a.apart ~= b.apart then
            return a.apart < b.apart
        elseif a.i ~= b.i then
            return a.i < b.i
        end
        return a.j < b.j
    end)
    local usedOld, usedNew = {}, {}
    for _, c in ipairs(close) do
        if not usedOld[c.i] and not usedNew[c.j] then
            usedOld[c.i], usedNew[c.j] = true, true
            onPair(old[c.i], new[c.j])
        end
    end
    for list, used in pairs({ [old] = usedOld, [new] = usedNew }) do
        local left = 0
        for i = 1, #list do
            local item = list[i]
            list[i] = nil
            if not used[i] then
                left = left + 1
                list[left] = item
            end
        end
    end
end

local function headline(snap)
    return table.concat({ tostring(snap.sender), tostring(snap.subject), tostring(snap.money) }, "\031")
end

-- A booked letter's signature without the deposit and the cut.
local function figures(sig)
    return sig:match("^(.*)|[^|]*|[^|]*$") or sig
end

local function sellerLetter(snap)
    return snap.invoice and snap.invoice.kind == "seller" and type(snap.invoice.item) == "string"
end

-- Marks the letters of `current` the character booked in an earlier session or before the mailbox left them out
-- of its list. Entries of letters that left are dropped once the whole mailbox is on view (`seen`): the game
-- lists only the first letters of a full one.
local function recallBooked(current, seen)
    local c = F.db and F.Engine.char()
    if not c or type(c.mailBooked) ~= "table" then
        return
    end
    local owned, kept, free, open, unread = {}, {}, {}, {}, {}
    for _, snap in ipairs(current) do
        if snap.mark then
            owned[snap.mark] = true
        elseif sellerLetter(snap) and not snap.recorded then
            open[#open + 1] = snap
        elseif not snap.invoice or not snap.invoice.item then
            unread[#unread + 1] = snap
        end
    end
    local now = F.Engine.clock()
    for _, b in ipairs(c.mailBooked) do
        if owned[b] then
            kept[#kept + 1] = b
        elseif type(b) == "table" and type(b.sig) == "string" and U.finite(b.ends) and b.ends + SAME_END > now then
            free[#free + 1] = b
        end
    end
    local function known(b, snap)
        snap.recorded, snap.mark = true, b
        kept[#kept + 1] = b
    end
    pairUp(free, open, function(b)
        return b.sig
    end, function(snap)
        return plain(signature(snap))
    end, SAME_END, known)
    pairUp(free, open, function(b)
        return figures(b.sig)
    end, function(snap)
        return figures(plain(signature(snap)))
    end, SAME_LETTER, known)
    for _, b in ipairs(free) do
        local keep = not seen
        for _, snap in ipairs(unread) do
            -- The game can still owe this letter its invoice.
            keep = keep or snap.ends ~= nil and math.abs(snap.ends - b.ends) <= SAME_END
        end
        if keep then
            kept[#kept + 1] = b
        end
    end
    c.mailBooked = #kept > 0 and kept or nil
end

-- Follows each letter from the last inbox update to this one. `loaded`: the game has sent the letters (at
-- MAIL_SHOW the inbox can still be empty).
function Mail.snapshot(loaded)
    local job, now = Mail.job, F.Engine.clock()
    local taking = job and job.taking
    local previous, inFlight, current, left = {}, {}, {}, {}
    local before = next(Mail.snap) ~= nil
    local places = {}
    for i in pairs(Mail.snap) do
        places[#places + 1] = i
    end
    table.sort(places)
    local function asked(snap)
        return taking and taking.snap == snap or snap.taken and now - snap.taken <= TAKE_ANSWER
    end
    for _, i in ipairs(places) do
        local snap = Mail.snap[i]
        table.insert(asked(snap) and inFlight or previous, snap)
    end
    for i = 1, (GetInboxNumItems and GetInboxNumItems() or 0) do
        local ok, snap = pcall(read, i)
        if ok then
            current[i] = snap
            left[#left + 1] = snap
        else
            F.Engine.report("Mail.read: " .. tostring(snap))
        end
    end
    local function follow(old, snap)
        snap.recorded, snap.mark, snap.taken = old.recorded, old.mark, old.taken
        if old.recorded and old.invoice then
            snap.invoice = old.invoice -- booked with these figures, whatever a later answer leaves out
        end
        if taking and taking.snap == old then
            taking.snap, taking.sig = snap, signature(snap)
        end
    end
    -- Of equal letters one that was asked for is the one that left. A letter whose invoice changed or is missing
    -- for a moment is still the same letter while its gold and its end stay.
    pairUp(previous, left, signature, signature, SAME_END, follow)
    pairUp(inFlight, left, signature, signature, SAME_END, follow)
    pairUp(previous, left, headline, headline, SAME_LETTER, follow)
    pairUp(inFlight, left, headline, headline, SAME_LETTER, follow)
    local gone
    for _, snap in ipairs(inFlight) do
        if taking and taking.snap == snap then
            gone = snap
        end
        if snap == gone or loaded then
            forgetBooked(snap)
        end
    end
    local shown, total = 0, nil
    if GetInboxNumItems then
        shown, total = GetInboxNumItems()
    end
    recallBooked(current, loaded and (total or shown) <= shown and #current == shown and (shown > 0 or before))
    Mail.snap = current
    if gone and settleJob then
        local sig = taking.sig
        settleJob(job, nil)
        forgetBooked(gone)
        -- A letter like it starts with all its tries. Without this, eight equal letters look like one the
        -- game refuses after the fifth.
        if job.tries then
            job.tries[sig] = nil
        end
    end
    -- A seller invoice proves the sale before its gold is taken. Book it here so a player who reads
    -- the mailbox with the game's own buttons does not leave a sale and its stock open until a
    -- second visit. Buyer and failed-post mails still wait for the item or gold to be taken.
    for _, snap in ipairs(current) do
        if not snap.recorded and sellerLetter(snap) then
            local ok, err = pcall(book, snap)
            if not ok then
                F.Engine.report("Mail.book: " .. tostring(err))
            end
        end
    end
end

local function subjectItem(subject, names)
    if type(subject) ~= "string" then
        return nil
    end
    for _, name in ipairs(names) do
        local pattern = U.globalPattern(_G[name])
        if pattern then
            local item = subject:match(pattern)
            if item then
                local plain, count = item:match("^(.-)%s*%((%d+)%)$")
                return plain or item, tonumber(count) or 1
            end
        end
    end
end

-- Mail `i` as read at the last inbox update, or now.
local function snapAt(i)
    local snap = Mail.snap[i]
    if not snap then
        local ok, s = pcall(read, i)
        if not ok then
            F.Engine.report("Mail.read: " .. tostring(s))
            return nil
        end
        snap = s
        Mail.snap[i] = snap
    end
    return snap
end

-- Books a mail once.
book = function(snap)
    if snap.recorded or not F.db then
        return
    end
    local inv = snap.invoice
    -- A post that came back. WoW Forever mails a cancelled auction's items with a buyer invoice
    -- (from the player): that is no purchase. Up to 2.0.0-beta.1 it was booked as one. The player
    -- may be named with the realm, as in owner lists (F.AH.isPlayer).
    local name, count = subjectItem(snap.subject, FAILED)
    if not name and inv and inv.kind == "buyer" and type(inv.item) == "string" and F.AH.isPlayer(inv.player) then
        name, count = inv.item, inv.count
    end
    if name then
        F.Trade.onFailedPost(name, count, snap.link)
        snap.recorded = true
        return
    end
    if inv and inv.kind == "seller" and type(inv.item) == "string" then
        F.Trade.onInvoice(inv)
        snap.recorded = true
        keepBooked(snap)
        return
    end
    -- A buyer invoice comes with every item bought on the auction house, also through the game's
    -- Buy tab or another addon: purchases Forever Flip did not make are booked from it.
    if inv and inv.kind == "buyer" and type(inv.item) == "string" then
        F.Trade.onBuyerInvoice(inv, snap.link)
        snap.recorded = true
        return
    end
    name = subjectItem(snap.subject, { "AUCTION_WON_MAIL_SUBJECT" })
    if name then
        F.Bids.won(name)
        snap.recorded = true
        return
    end
    name = subjectItem(snap.subject, { "AUCTION_OUTBID_MAIL_SUBJECT" })
    if name then
        F.Bids.outbid(name, snap.money)
    end
    snap.recorded = true
end

settleJob = function(job, sig)
    local t = job and job.taking
    if not t or t.sig == sig then
        return false
    end
    job.taking = nil
    job.gold = job.gold + (t.gold or 0)
    job.items = job.items + (t.items or 0)
    if t.snap then
        book(t.snap)
        t.snap.taken = F.Engine.clock()
    end
    return true
end

-- Books mail `i` once.
function Mail.record(i)
    local snap = snapAt(i)
    if snap then
        book(snap)
        snap.taken = F.Engine.clock()
    end
end

-- The game's own mailbox buttons and other mail addons take mail through these functions. The
-- Take auction mail run books its own takes (Mail.step): ownTake while it calls them.
local ownTake = false
function Mail.hook()
    if Mail.hooked or not hooksecurefunc then
        return
    end
    Mail.hooked = true
    for _, name in ipairs({ "TakeInboxMoney", "AutoLootMailItem", "TakeInboxItem" }) do
        if _G[name] then
            hooksecurefunc(name, function(i)
                -- With full bags the item stays in the mail: it is booked when it is really taken.
                if ownTake or name ~= "TakeInboxMoney" and F.AH.freeBagSlots() == 0 then
                    return
                end
                local ok, err = pcall(Mail.record, i)
                if not ok then
                    F.Engine.report("Mail.record: " .. tostring(err))
                end
            end)
        end
    end
end

-- Items waiting in the mailbox by item ID, cash-on-delivery mails left out (not the player's yet).
function Mail.stock()
    local out = {}
    for i = 1, (GetInboxNumItems and GetInboxNumItems() or 0) do
        local _, _, _, _, _, cod, _, hasItem = GetInboxHeaderInfo(i)
        if (cod or 0) <= 0 and hasItem and GetInboxItem then
            for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                local ok, _, id, _, count = pcall(GetInboxItem, i, slot)
                if ok and id then
                    out[id] = (out[id] or 0) + math.max(1, count or 1)
                end
            end
        end
    end
    return out
end

-- The stacks in the bags that sell best on the auction house, for the character who sells: what For
-- sale leaves out stays, and so do the reserve (Settings, Selling) and one of each profession tool. A stack already in a letter is
-- locked by the game.
function Mail.toSell()
    local T, out, spare, tools = F.Trade, {}, {}, {}
    for _, b in ipairs(F.AH.bagRows()) do
        local left = spare[b.key]
        if left == nil then
            left = 0
            if not T.hidden(b.key) and not T.concealed(b.key, b.id) then
                local held = T.bagCount(b.key)
                local name, _, q = T.sellWay(b.key, b.id, held)
                local reserve = F.Market.reserveUnits(F.db.settings, held + T.onSale(b.key))
                left = math.min(T.unitsFor("auction", name, q, held), held - reserve)
            end
        end
        if not b.bound and b.count <= left and not T.keepsTool(b.key, b.id, tools) then
            left = left - b.count
            if not b.locked then
                out[#out + 1] = b
            end
        end
        spare[b.key] = left
    end
    return out
end

-- Fills the free places of the letter in the game's window; returns how many stacks went in.
function Mail.attach()
    local places, n = F.Compat.letterPlaces(), 0
    for _, b in ipairs(Mail.toSell()) do
        if not places[n + 1] or not F.Compat.attachBagItem(b.bag, b.slot, places[n + 1]) then
            break
        end
        n = n + 1
    end
    if n > 0 then
        F.AH.invalidateBags()
    end
    return n
end

function Mail.count()
    local n = 0
    for i = 1, (GetInboxNumItems and GetInboxNumItems() or 0) do
        if Mail.isAuction(i) then
            n = n + 1
        end
    end
    return n
end

-- The game deletes an auction letter with what it holds 30 days after it came. The earliest such time
-- of the letters shown is kept for the login; the mailbox shows 50 letters at once.
Mail.WARN_DAYS = 3
function Mail.keepDeadline()
    local first
    for i = 1, (GetInboxNumItems and GetInboxNumItems() or 0) do
        local days = select(7, GetInboxHeaderInfo(i))
        if U.finite(days) and Mail.isAuction(i) then
            first = math.min(first or days, days)
        end
    end
    F.Engine.char().mailEnds = first and F.Engine.clock() + math.floor(first * 86400) or nil
end

-- A line for each character whose auction letters are deleted within WARN_DAYS.
function Mail.deadlines()
    local lines, now = {}, F.Engine.clock()
    for owner, c in pairs(F.db.chars) do
        local left = type(c) == "table" and U.finite(c.mailEnds) and c.mailEnds - now
        if left and left <= 0 then
            c.mailEnds = nil
        elseif left and left <= Mail.WARN_DAYS * 86400 then
            local text = left < 86400
                    and "%s: auction mail with gold or items is deleted in %d h. Take it at a mailbox."
                or "%s: auction mail with gold or items is deleted in %.1f days. Take it at a mailbox."
            left = left < 86400 and math.max(1, math.floor(left / 3600)) or left / 86400
            lines[#lines + 1] = string.format(F.Locale.text(text), F.Engine.characterName(owner), left)
        end
    end
    table.sort(lines)
    return lines
end

-- What became of the auction a letter tells about: sold, bought, won (a bid), expired, cancelled or
-- outbid, with the item's name and count where the letter gives them.
local function outcome(snap)
    local name, count = subjectItem(snap.subject, { "AUCTION_EXPIRED_MAIL_SUBJECT" })
    if name then
        return "expired", name, count
    end
    name, count = subjectItem(snap.subject, { "AUCTION_REMOVED_MAIL_SUBJECT" })
    if name then
        return "cancelled", name, count
    end
    local inv = snap.invoice
    if inv and type(inv.item) == "string" then
        if inv.kind == "buyer" and F.AH.isPlayer(inv.player) then
            return "cancelled", inv.item, inv.count
        elseif inv.kind == "buyer" then
            -- An auction without a buyout names none, and neither may a purchase: the bid tells them apart.
            local won = inv.buyout > inv.bid or inv.buyout <= 0 and F.Bids.paid(inv.item, inv.bid)
            return won and "won" or "bought", inv.item, inv.count
        end
        return "sold", inv.item, inv.count
    end
    for status, subject in pairs({ outbid = "AUCTION_OUTBID_MAIL_SUBJECT", won = "AUCTION_WON_MAIL_SUBJECT" }) do
        name, count = subjectItem(snap.subject, { subject })
        if name then
            return status, name, count
        end
    end
    name, count = subjectItem(snap.subject, { "AUCTION_SOLD_MAIL_SUBJECT" })
    return "sold", name or tostring(snap.subject or "?"), count
end

-- The auction letters for the window beside the mailbox, in the mailbox's order.
function Mail.list()
    local out = {}
    for i = 1, (GetInboxNumItems and GetInboxNumItems() or 0) do
        if Mail.isAuction(i) then
            local snap = snapAt(i) or {}
            local status, name, count = outcome(snap)
            local _, _, _, _, money = GetInboxHeaderInfo(i)
            local icon
            if GetInboxItem then
                local ok, _, id, texture, held = pcall(GetInboxItem, i, 1)
                if ok and id then
                    icon, count = texture, math.max(count or 1, held or 1)
                end
            end
            if not icon then
                -- A sale's letter holds only gold: the client knows the picture by name once it has
                -- seen the item.
                local ok, texture = pcall(F.Compat.itemIcon, name)
                icon = ok and texture or 134400
            end
            out[#out + 1] = { status = status, name = name, qty = count, gold = money or 0, icon = icon }
        end
    end
    return out
end

function Mail.start()
    if Mail.job or not Mail.open then
        return false
    end
    -- skipped: signatures of the letters that stay in this run, because the game refused them.
    Mail.job = { next = 0, gold = 0, items = 0, tries = {}, skipped = {}, echoes = 0 }
    F.Engine.changed()
    return true
end

-- The take of the step before: once its mail changed or left the inbox (sig differs), its gold or
-- item is counted and an item mail is booked. A take the game refused leaves the mail as it was:
-- nothing is counted or booked, and the mail is booked when it is really taken. Booked before the
-- take, a refused item mail (the bags full but for a quiver) was booked again after a /reload.
local function settle(job, sig)
    if settleJob then
        settleJob(job, sig)
    end
end

function Mail.stop(reason)
    local job = Mail.job
    Mail.job = nil
    -- Closing the mailbox does not acknowledge the last protected call. Leave the
    -- pending snapshot untouched so a later inbox update can reconcile it.
    if job and reason then
        F.Engine.notify(reason)
        local L = F.Locale.text
        F.Log.add("trade", string.format(L("auction mail taken: %s gold, %d items"), F.Util.money(job.gold), job.items))
    end
    F.Engine.changed()
end

-- Leaves the letter in flight, and every one like it, in the mailbox for this run: the next letter
-- can often still be taken. Nothing is booked for it.
local function skip(job, why)
    local sig = job.taking.sig
    job.skipped[sig], job[why], job.taking = true, true, nil
end

-- The game's red error line. A second card of a kind the player may carry one of never fits, so its
-- letter is left at the first refusal. The same letter may have been asked for again before that
-- answer came: those answers are still on their way and say nothing of the next letter (echoes).
function Mail.onError(message)
    local job = Mail.job
    if not job or not message or message ~= ERR_ITEM_MAX_COUNT and message ~= ERR_INV_FULL then
        return
    end
    if job.echoes > 0 then
        job.echoes = job.echoes - 1
        return
    end
    if job.taking and job.taking.items then
        job.echoes = (job.tries[job.taking.sig] or 1) - 1
        skip(job, message == ERR_INV_FULL and "full" or "unique")
    end
end

-- The next letter to take, the first in the mailbox's order that was not refused; with full bags the
-- first with gold. Also whether the letter in flight is still in the mailbox, and how many stay.
local function nextLetter(job)
    local room = not job.full and F.AH.freeBagSlots() > 0
    local pick, waiting, left = nil, false, 0
    for i = 1, GetInboxNumItems() or 0 do
        if Mail.isAuction(i) then
            local _, _, _, subject, money = GetInboxHeaderInfo(i)
            local snap = snapAt(i)
            local sig = signature(snap or { subject = subject, money = money })
            local gold = (money or 0) > 0 and money or nil
            waiting = waiting or job.taking ~= nil and job.taking.sig == sig
            if job.skipped[sig] then
                left = left + 1
            elseif not gold and not room then
                left, job.full = left + 1, true
            elseif not pick then
                pick = { index = i, sig = sig, gold = gold, snap = snap }
            end
        end
    end
    return pick, waiting, left
end

function Mail.step(now)
    local job = Mail.job
    if not job or now < job.next then
        return
    end
    if not Mail.open then
        Mail.stop("mail_closed")
        return
    end
    local letter, waiting, left = nextLetter(job)
    if job.taking and not waiting then
        settle(job, nil)
    elseif job.taking and (not letter or letter.sig ~= job.taking.sig) and (job.waits or 0) < Mail.WAITS then
        -- The letter in flight is no longer the one to take: its item filled the last slot of the bags, or
        -- new mail came in above it. The inbox has not said yet that it left, and a letter forgotten here
        -- is never booked: it gets a few paces for that answer.
        job.waits, job.next = (job.waits or 0) + 1, now + Mail.PACE
        return
    end
    -- The same mail asked for again and again without a change: the game refuses it. The inbox count
    -- tells a look-alike mail that moved up into the place of a taken one apart (eight identical sale
    -- mails stopped the run after five as refused).
    local _
    while letter and (job.tries[letter.sig] or 0) >= Mail.TRIES do
        job.taking = { sig = letter.sig }
        skip(job, "stuck")
        letter, _, left = nextLetter(job)
    end
    if not letter then
        if left > 0 then
            F.Log.add("trade", string.format(F.Locale.text("%d auction letters stay in the mailbox."), left))
        end
        Mail.stop(job.full and "bags_full" or job.unique and "mail_unique" or job.stuck and "mail_stuck" or "mail_done")
        return
    end
    job.next = now + Mail.PACE
    job.tries[letter.sig], job.waits = (job.tries[letter.sig] or 0) + 1, nil
    F.Log.devTrace("mail.take", "mail %d, %s", letter.index, tostring(letter.gold or "item"))
    -- Reconcile the invoice after the inbox confirms the money or the item left.
    job.taking = { sig = letter.sig, gold = letter.gold, items = not letter.gold and 1 or nil, snap = letter.snap }
    ownTake = true
    local ok, err = pcall(letter.gold and TakeInboxMoney or AutoLootMailItem, letter.index)
    ownTake = false
    if not ok then
        error(err, 0)
    end
    F.Engine.changed()
end
