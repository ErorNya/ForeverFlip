-- What's new, as the welcome window shows it after an update (UI.showWelcome). The newest release
-- first; its version must be F.version (tests/test_welcome.py holds this), so a release without its
-- notes fails the tests. A few lines each, in the player's words: the full notes are CHANGELOG.md.
-- Every line needs its Ukrainian in Locale/Locale.lua.
-- `changed` names the lines, by number, about what the player already used and now finds different.
-- A beta shows them to a player who comes from a stable release and never saw the betas between. A stable
-- release after betas names none, because theirs would be listed twice.
local F = ForeverFlip

F.CHANGES = {
    {
        version = "4.0.0-beta.2",
        changed = { 4, 6, 7, 8, 9, 10, 11 },
        lines = {
            "Farm is a new tab: which ore, herbs or cloth to gather where, and which merchants sell goods that bring more at the auction house.",
            "Start run shows the way with an arrow, writes down what you loot and says how much gold an hour it brings.",
            "Farm has a map of every known place and merchant. Build route lays a route through the whole zone, or click your own.",
            "Gathering and the list of merchants moved from the Advisor to Farm.",
            "Buy says whether an open item is worth flipping and the most to pay. Check my list under the star checks all your favorites at once.",
            "The sniper also finds resale and market reset deals that only a full scan showed before.",
            "Full scans of Auctionator, TSM and other addons update your prices here too. Settings, Scanning turns that off.",
            "A full scan slows the game less and takes less memory. Its deals come about half a minute later.",
            "Forever Flip opens anywhere from the minimap button or /ff show. Buying, posting and scanning wait for the auction house.",
            "Analytics shows each day by profit or units sold, and a day now ends at your midnight.",
            "On WoW Forever the other faction’s characters no longer count as your stock. On Retail connected realms now do.",
            "Buy out on Undercuts shows its price and next step again. It stopped with an error in 0x40b.",
        },
    },
    {
        version = "4.0.0-beta.1",
        changed = { 1, 2, 3, 4, 5 },
        lines = {
            "Retail gear has a price, a Sale chance and stock of its own for each item level, and caged pets for each species.",
            "Prices of gear start again on Retail, because the old ones mixed the levels. Run a full scan after the update.",
            "Quick scan checks only the deals your filters show. The others stay listed as Quick until you check them.",
            "Buying out an undercut takes one button that names each step and its price. Cancel stops it before you pay.",
            "Post next also posts loot and crafted goods, after what you bought. Hide an item to keep it out.",
            "The chat says what price your auction sold for. Settings, Alerts turns the line off.",
            "The item tooltip says why Sell all leaves an item in your bags.",
            "Settings, Scanning keeps a history of the last 12 scans you shared, received or imported.",
            "Sync gets seven days of prices on Retail too. Choose your _retail_ folder there and press the prices button.",
        },
    },
    {
        version = "3.9.0",
        lines = {
            "Deals lists fewer offers than 0x38, because a price far above the usual one no longer makes a deal.",
            "Deals shows one Sale chance for everything you have to sell, and Selling updates it as you change the price or duration.",
            "A full scan starts only when you press the button, and the button counts down after another addon's scan too.",
            "Deals clear 3 minutes after you leave the auction house. Settings, Scanning, Saved deals changes that.",
            "Your scans go to other players only when you press Server, Guild, Group or Send in Settings, Scanning.",
            "Sale chance on Crafting and Levelling is for everything you make, in the listing time its profit counts.",
            "Crafting lists one profession at a time and leaves out recipes on cooldown. The button under the list changes both.",
            "Selling shows what one unit cost you under Paid/each, also when you crafted or disenchanted it.",
            "Buy materials, the shopping list and the item tooltip say whether a merchant or the auction house is cheaper.",
            "Buy searches for several items at once when you type ; between their names, and it remembers your last 8 searches.",
            "Settings has no Sniper page any more. Kinds of items is on Buying, and the unit prices are on Scanning.",
            "Sync has a Linux version: one file that finds the game by itself and can update itself.",
        },
    },
    {
        version = "3.9.0-beta.4",
        lines = {
            "Sync has a Linux version: one file that finds the game by itself and can update itself.",
            "The panel beside the profession window no longer covers the profession tabs. Drag it by its top to either side.",
            "The same panel counts cost and profit for the number of crafts you type, and can use the lowest price now.",
            "Settings has no Sniper page any more. Kinds of items is on Buying, and the unit prices are on Scanning.",
            "Item tooltips no longer print errors in chat during a fight in an instance.",
        },
    },
    {
        version = "3.9.0-beta.3",
        changed = { 2, 4 },
        lines = {
            "Selling shows what one unit cost you under Paid/each, also when you crafted or disenchanted it.",
            "Crafting lists one profession at a time and leaves out recipes on cooldown. The button under the list changes both.",
            "Buy materials, the shopping list and the item tooltip say whether a merchant or the auction house is cheaper.",
            "Lost deposits no longer raise your minimum price, and Best, Quick and Patient say when your minimum decides the price.",
            "A purchase without an answer counts toward your limits until you settle it in the Journal, so you do not pay twice.",
            "Confirm, Bid again and Approve once take only the price you saw. If it changed, they ask you to look again.",
            "What you bought for a trip stays in your bags until you reach the other auction house.",
            "An item you buy back from a merchant returns to your stock at the price you paid.",
            "Two sales of the same item for the same price stay two sales, also after a reload or with a full mailbox.",
            "Today counts every sale of the day, and a craft keeps the cost of its materials.",
        },
    },
    {
        version = "3.9.0-beta.2",
        changed = { 1, 2 },
        lines = {
            "A full scan starts only when you press the button, and the button counts down after another addon's scan too.",
            "Send my scan to the community in Settings, Scanning hands a full scan to Sync. Before that nothing is saved for it.",
            "Quick, Best and Patient ask different prices when there is a reason to. Hover one to see its price and chance.",
            "Selling to a merchant leaves what your quests and equipment sets need.",
            "Buy searches for several items at once when you type ; between their names, and it remembers your last 8 searches.",
            "Buy keeps the prices you searched for while you look at another tab.",
            "A sound tells you when a check or a scan finds you undercut, and another when an auction ends unsold. Settings, Alerts has both.",
            "Cancel undercut and Answer next pass over items you keep or ignore.",
            "Remove purchase no longer changes stock you bought or crafted later.",
            "The addon holds less memory while you stay at the auction house after a full scan.",
        },
    },
    {
        version = "3.9.0-beta.1",
        changed = { 1, 2, 3, 4, 5, 6 },
        lines = {
            "Deals shows one Sale chance for everything you have to sell, and Selling updates it as you change the price or duration.",
            "A price far above the usual one no longer makes a deal, and Est./day above the usual price is much lower.",
            "Deals clear 3 minutes after you leave the auction house. Settings, Scanning, Saved deals changes that.",
            "Your scans go to other players only when you press Server, Guild, Group or Send in Settings, Scanning.",
            "Market lists and Between houses are worked out after a full scan or when you press Update from history.",
            "Filters for Deals hold on every page of Deals except Crafting and Levelling, so a page can be shorter than before.",
            "Buy materials lets you choose a merchant or the auction house, and a ? puts a merchant who sells it on the map.",
            "The Journal follows materials into what you made of them, so cloth made into bolts no longer looks unsold.",
        },
    },
    {
        version = "3.8.0",
        changed = { 3 },
        lines = {
            "Merry Christmas. Until 4 January the coin wears snow, and Analytics shows your 2026 in gold.",
            "Deals appear sooner after a full scan. Sales estimates were checked against actual sales and corrected.",
            "Settings, Deal checks shows every check that decides which offers become deals. The five profiles were rebuilt and set them all.",
            "A panel beside the profession window shows what a recipe costs and earns, and keeps products in stock.",
            "Levelling plans Cooking and Mining too, and Advisor lists the recipes worth learning.",
            "The merchant window sells grey items with one button and shows what your shopping list wants there.",
            "Alt + Left-click allows or forbids selling an item, also at the auction house, and Buy has a Level column.",
            "Item tooltips and the Selling page no longer stop the game for a moment, and a full scan holds less memory.",
            "Scans reach other players about three times sooner, and one exported as text can be pasted again without hanging the game.",
            "Sync 0xAF can update itself: switch on Auto-update Sync in its settings.",
        },
    },
    {
        version = "3.8.0-beta.2",
        lines = {
            "Levelling and the cost of materials you make use today's recipes: 219 of them had old amounts.",
            "Disenchant deals show the chance of a loss, and Disenchant risk sets the highest one you accept.",
            "The sale sound and the outbid alarm now work while you stand at the auction house.",
            "Deals stop at the number of a unique item you can carry, and Shift-click on Buy takes one unit to try.",
            "A price typed as 1,250g means 1,250 gold, and the addon says before you post that a deposit is more than you have.",
            "The game no longer drops to a few frames a second after a full scan.",
            "What you craft leaves your stock when it sells, and on Retail it now enters your stock too.",
        },
    },
    {
        version = "3.8.0-beta.1",
        lines = {
            "Deals appear sooner after a full scan, because the auctions are read while they arrive.",
            "More resales pass your minimum because the sales estimates are more accurate.",
            "Filter Deals by a name or by a rule such as >5g or cost<20g.",
            "Sell junk in the merchant window sells grey items, and Alt-click in your bags keeps an item.",
            "Item tooltips say which of your characters hold the item and what a Waylaid Crate costs to fill.",
            "Right-click an item in Analytics, By item when you no longer have it, and it leaves your stock.",
            "Sync 0xAFb tries a new version before it replaces yours and can copy your saved game data daily.",
        },
    },
    {
        version = "3.7.0",
        lines = {
            "Every window has a new look, and the deal you choose shows its prices, a chart and its best hours.",
            "Auto on the Selling page picks a quick or a patient sale for each item, and it is the default.",
            "Settings take a percent or an exact amount, and a profile sets all your buying and selling numbers.",
            "A window beside the mailbox shows what sold, expired or was outbid, and one button takes it all.",
            "One deal limits every bid and purchase when you click, and a cancel names its fee first.",
            "New prices load with about half the work, and saved prices take less than half the memory.",
            "Sync 0xAE says when a new version is out and tries again after a failed connection.",
        },
    },
    {
        version = "3.7.0-beta.3",
        lines = {
            "Keep in the merchant window leaves an item in your bags at every merchant.",
            "Only while holding Shift now also works when you press Shift over an open tooltip.",
            "The Warcraft look uses the game's own frame, buttons and auction house categories.",
        },
    },
    {
        version = "3.7.0-beta.2",
        lines = {
            "Hover a bar of the Analytics profit chart to see that day's results.",
            "Search in the background can be turned off, and searches wait while another addon's auction page is open.",
            "One minimum profit and return for every kind of deal: Settings, Presets, Every deal.",
            "A short guide to the numbers and the risks: type /ff guide or press Guide.",
            "The Warcraft look: the Modern window in the game's own stone, bronze and gold.",
            "Logging in after the hourly site prices takes less time and memory.",
        },
    },
    {
        version = "3.7.0-beta.1",
        lines = {
            "Auto on the Selling page picks a quick or a patient sale for each item, and it is the default.",
            "The quick scan keeps going while you read the deals and pauses only on the Buy bar.",
            "Memory no longer climbs in play, and /reload, logout and opening Deals no longer stall.",
            "Saved prices take less than half the memory, and a full scan takes 10 to 30% less time.",
            "Remove any row from any Advisor tab, and approve a Disenchant item once.",
            "The auction house opens even when Forever Flip's window was left off screen.",
        },
    },
    {
        version = "3.6.0",
        lines = {
            "Choose Modern or Classic 3.5 and set your spending limits during setup.",
            "Compare prices over 24 hours, 7 days or 30 days.",
            "Buy materials lets you pick amounts, order and a price limit.",
            "The Journal records a sale as soon as you see the invoice.",
            "The auction window opens again with ElvUI or EllesmereUI.",
            "Sync 0xAD can get seven days of prices without a sign-in.",
        },
    },
    {
        version = "3.6.0-beta.4",
        lines = {
            "Forever Flip works with ElvUI and EllesmereUI again: pages and Settings no longer stay blank.",
        },
    },
    {
        version = "3.6.0-beta.3",
        lines = {
            "Journal and Analytics history saved by 3.4 comes back after the update.",
            "A preset changes the deals listed, even on an older scan.",
            "Sales estimates for gear and rarely sold items are marked with ~.",
            "Buy materials buys at the current price when the planned one is gone, and says so first.",
            "Game window on the merchant shows the merchant's own window again.",
            "Sync can install 7 days of prices without an account: Get 7 day prices [Beta].",
        },
    },
    {
        version = "3.6.0-beta.2",
        lines = {
            "Until your scans measure an item, estimates use the site's sales and carry a ~.",
            "The Shopping list suggests item names as you type, with their usual price.",
            "The chart's views are one bar with icons: History, Buy time, Sell time and Sales.",
            "The line under the deals table shows profit after the deposit, as the Profit column does.",
            "Recipe tooltips describe the recipe itself, not the item it makes.",
            "The auction house window appears once it is filled, without partial redraws.",
        },
    },
    {
        version = "3.6.0-beta.1",
        lines = {
            "Forever Flip has a new look and a window of its own, with Buy, Sell and Auctions inside.",
            "Plans you make on the Forever Flip site come into the game through Sync.",
            "Price history and the best times to buy and sell use hourly prices.",
        },
    },
}

-- What the releases between `seen` and the newest changed, as one entry, or nil.
local function changedSince(seen)
    local lines = {}
    for i, entry in ipairs(F.CHANGES) do
        if entry.version == seen then
            break
        elseif i > 1 then
            for _, n in ipairs(entry.changed or {}) do
                lines[#lines + 1] = entry.lines[n]
            end
        end
    end
    return lines[1] and { since = seen, lines = lines } or nil
end

-- The notes newer than `seen` (a version string, nil: only the newest), at most `most` releases.
-- From a stable release to a beta: the newest, and one entry (`since`) of what the others changed.
function F.changesSince(seen, most)
    local out = {}
    local prerelease = F.version:find("-", 1, true)
    if prerelease and seen and not seen:find("-", 1, true) and F.CHANGES[1].version ~= seen then
        local changed = changedSince(seen)
        if changed then
            return { F.CHANGES[1], changed }
        end
    end
    for _, entry in ipairs(F.CHANGES) do
        if entry.version == seen or #out >= (most or 2) then
            break
        end
        -- Stable notes already cover the betas since the last stable release.
        if prerelease or not entry.version:find("-", 1, true) then
            out[#out + 1] = entry
            if not seen then
                break
            end
        end
    end
    return out
end
