local F = ForeverFlip
F.QA = F.QA or {}

local function rawScans()
    local raw = ForeverFlipRaw
    if raw == nil then
        return true
    end
    if type(raw) ~= "table" or raw.format ~= F.Raw.FORMAT or type(raw.scans) ~= "table" then
        return false
    end
    local missing = false
    for i = 1, F.Raw.KEEP do
        local row = raw.scans[i]
        if row == nil then
            missing = true
        elseif
            missing
            or type(row) ~= "table"
            or type(row.scope) ~= "string"
            or type(row.rows) ~= "string"
            or not F.Util.finite(row.at)
            or not F.Util.finite(row.count)
            or row.count < 0
            or row.count % 1 ~= 0
        then
            return false
        end
    end
    return true
end

local function settingsRoundtrip()
    local rules = F.Rules
    local source = { minProfit = 0.15, settingsUnits = { minProfit = "percent" }, sniper = false }
    local text = rules.export(source)
    local pack = rules.import(text)
    if not pack then
        return false
    end
    local copy = {}
    rules.applyPackage(copy, pack)
    return copy.minProfit == 0.15
        and copy.settingsUnits.minProfit == "percent"
        and copy.sniper == false
        and rules.export(copy) == text
end

local function historyRoundtrip()
    local data = F.Data
    local text = data.encodeDays({ { d = 10, m = 9999, s = 0 }, { d = 11, min = 1, n = 26 } }, true)
    local days = data.decodeDays(text)
    return type(days) == "table"
        and #days == 2
        and days[1].m == 9999
        and days[1].s == 0
        and days[2].m == nil
        and days[2].n == 26
        and data.encodeDays(days, true) == text
end

local function scanRoundtrip()
    local share = F.Share
    local day = { o = 0, min = 35, m = 36, n = 26, s = 2 }
    local item = { key = "g:2078:#1", m = 36, min = 35, n = 26, days = { day } }
    local scan = { scope = "QA%|;,", at = 1296, history = true, items = { item } }
    local text = share.encode(scan)
    local read = share.decode(text)
    return text == "FF3|QA%25%7C%3B%2C|100|g:2078:#1,10,z,q,0.z.10.q.2"
        and type(read) == "table"
        and read.scope == scan.scope
        and #read.items == 1
        and read.items[1].days[1].s == 2
        and share.encode(read) == text
end

function F.QA.cases(add)
    add("smoke", "smoke.startup-errors", 0, function()
        return F.QA.startupErrors()
    end)
    add("smoke", "smoke.modules", true, function()
        for _, name in ipairs({
            "Engine",
            "Util",
            "Compat",
            "Log",
            "Scan",
            "Deals",
            "Trade",
            "Bids",
            "Share",
            "Market",
            "AH",
            "Data",
            "Raw",
            "Rules",
            "Locale",
        }) do
            if type(F[name]) ~= "table" then
                return name
            end
        end
        return type(F.Engine.handle) == "function" and type(F.Engine.update) == "function"
    end)
    add("smoke", "smoke.window", true, function()
        local ui = F.UI
        return type(ui) == "table"
            and type(ui.show) == "function"
            and type(ui.refresh) == "function"
            and type(ui.attach) == "function"
            and type(F.Engine.screenReader) == "function"
    end)
    for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "PLAYER_LOGOUT", "CHAT_MSG_ADDON" }) do
        add("smoke", "smoke.event." .. event:lower():gsub("_", "-"), true, function()
            local registered = F.QA.registered(event)
            if registered == nil then
                return false, "event-query-unavailable"
            end
            return registered
        end)
    end
    add("contracts", "contracts.interface", true, function()
        local _, interface = F.Compat.isRetail()
        if interface == nil then
            return false, "build-unavailable"
        end
        return F.Util.finite(interface) and interface > 0 and interface % 1 == 0
    end)
    add("contracts", "contracts.auction-api", true, function()
        local caps = F.Compat.caps
        return caps.fullScan and caps.commodities and caps.replicateCooldown == F.Scan.COOLDOWN
    end)
    add("contracts", "contracts.auction-frame", true, function()
        local open = F.AH.isOpen()
        return not F.Compat.secret(open) and type(open) == "boolean"
    end)
    add("contracts", "contracts.inventory", true, function()
        return F.Compat.caps.item and F.Compat.caps.container
    end)
    add("contracts", "contracts.addon-messages", true, function()
        if not F.Compat.caps.addonMessages then
            return false, "addon-messages-unavailable"
        end
        return F.Share.canSend() and F.Share.PREFIX == "ForeverFlip"
    end)
    add("data", "data.roots", true, function()
        local db = F.db
        return type(db) == "table"
            and db == ForeverFlipData
            and type(db.settings) == "table"
            and type(db.markets) == "table"
            and type(db.chars) == "table"
    end)
    add("data", "data.schema", true, function()
        return type(F.db) == "table" and F.db.schemaVersion == F.Data.SCHEMA_VERSION
    end)
    add("data", "data.offer-expiry", true, function()
        local settings = type(F.db) == "table" and F.db.settings
        local minutes = type(settings) == "table" and settings.clearDealsMinutes
        local range = F.Rules.OPTIONS.clearDealsMinutes
        return F.Util.finite(minutes) and minutes % 1 == 0 and minutes >= range.min and minutes <= range.max
    end)
    add("data", "data.raw-scan-headers", true, rawScans)
    add("regression", "regression.scan-state", true, function()
        local scan, job = F.Scan, F.Scan.job
        if job == nil then
            return not scan.busy() and not scan.blocking() and not scan.reading()
        end
        if type(job) ~= "table" or not scan.busy() then
            return false
        end
        local state = job.state
        if state == "waiting" then
            return scan.blocking() and scan.reading() == (job.index ~= nil)
        end
        return (state == "reading" or state == "recovering" or state == "unread" or state == "finishing")
            and not scan.blocking()
            and scan.reading()
    end)
    add("regression", "regression.money", 10203, function()
        return F.Util.parseMoney("1g 2s 3c", true)
    end)
    add("regression", "regression.negative-price", true, function()
        return F.Util.parseMoney("-1g", true) == nil
    end)
    add("regression", "regression.stack-cut", 2495, function()
        return F.Market.net(101, 26, 0.05)
    end)
    add("regression", "regression.deposit-rounding", true, function()
        return F.Market.deposit(5, 1, 3) == (F.Compat.isRetail() and 100 or 3)
    end)
    add("regression", "regression.unsold-loss", -30, function()
        return F.Market.expectedProfit(1000, 700, 60, 0.5, 250, 800)
    end)
    add("transfer", "transfer.settings-roundtrip", true, settingsRoundtrip)
    add("transfer", "transfer.truncated-settings", true, function()
        local source = F.Rules.export({ minProfit = 1 })
        local pack, why = F.Rules.import((source:gsub("\nend %d+$", "")))
        return pack == nil and why == "cut"
    end)
    add("transfer", "transfer.history-roundtrip", true, historyRoundtrip)
    add("transfer", "transfer.scan-roundtrip", true, scanRoundtrip)
    add("transfer", "transfer.truncated-scan", true, function()
        local ctx = F.Share.decodeBegin("FF3|QA|100|g:2078:#1,10,z,q,0.z.10.q.2;g:2078:#2,10,")
        ctx.strict = true
        F.Share.decodeSome(ctx, nil, 2)
        return ctx.damaged == true
    end)
    add("transfer", "transfer.old-sales", true, function()
        local scan = F.Share.decode("FF2|QA|100|g:2078:#1,10,z,q,0.z.10.q.2")
        return scan.items[1].days[1].s == 0
    end)
    add("transfer", "transfer.unknown-version", true, function()
        return F.Share.decode("FF99|QA|100|g:2078:#1,10,z,q") == nil
    end)
    add("transfer", "transfer.raw-stack", 101, function()
        local row = F.Raw.parse("10,26,2626,,,1,0,c,")
        return row.buyout / row.count
    end)
    add("transfer", "transfer.compression", true, function()
        if not F.Compat.canPack() then
            return false, "codec-unavailable"
        end
        local plain = string.rep("10,26,2626,,,1,0,c,\n", 16)
        local packed = F.Compat.packText(plain)
        return type(packed) == "string" and F.Compat.unpackText(packed) == plain
    end)
end
