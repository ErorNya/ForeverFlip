# Saved data

Forever Flip stores settings and accounting in `ForeverFlipData`, and raw scans in `ForeverFlipRaw`, in
`WTF/Account/<ACCOUNT>/SavedVariables/ForeverFlip.lua`. The game writes this file at logout and on
`/reload`.

## Upgrading from 0x34

Exit WoW before copying or restoring data. Keep the old addon folder and a copy of each account's
`SavedVariables` folder together. The addon's own update backup covers its files only.

Start WoW with the new version and check your journal, stock and price history on each character. Selling uses
global limits. Per-item posting rules, posting groups and the craft queue are removed on migration.
You can buy materials directly from Crafting and Levelling.

Going back to 0x34 with a newer save can make the history look empty. Return to the newer version to read it.
If you must restore an older backup, first copy your current files somewhere safe, then restore the
matching addon and save together with WoW closed. Trades since the backup will be absent from it.

## File format

All money values are in **copper**. All times are Unix timestamps in seconds (`time()`).

## Top level

| Field | Type | Meaning |
|---|---|---|
| `schemaVersion` | number | Number of completed migrations (`21`). Migration 9 removes per-item posting rules and groups, 10 records character identity, 11 removes the craft queue, 12 marks saves that can hold compact history, 13 marks saves that can hold purchases after they leave the journal, 14 adds the unit of every numeric setting and a switch per strategy of All, 15 marks saves that can hold history in `hz3`, 16 turns a reserve that was switched off (`protectStock`) into a `reserveShare` of 0 and drops `diag`, `tooltipCompact`, `allCraft` and `allLevel`. Migration 17 deletes `merchantPrices` of every item in `limited`. Migration 18 gives the settings and My profiles the checks of `Market.CHECKS` with the values they had in the code; settings equal to All Deals get that profile's values. Migration 19 moves settings equal to what Opportunity, Capital guard or Vendor hunter set in 3.7.0 to what the card sets now (`Rules.renewProfile`). A setting the old card did not have moves only from its start value. Migration 20 takes the lost deposits of units already sold out of `positions[key].lost`, from the movements in `lots`. Migration 21 moves the journal's entries in `daily` from UTC days to the player's own (`Data.localDays`). Entries no longer in the journal stay in the day they were counted in. |
| `salesModel` | number | Sales-estimation model (`4`). Older derived sales/flow/pending values and daily sold counts are reset once; prices, positions and journals are retained. |
| `vendorMarginReset` | boolean | The one-time default vendor-margin migration has run. |
| `settings` | table | User settings, see below. |
| `vendor` | table | `vendor[itemID]` = the client's vendor sell price; `0` means vendors do not buy the item. Shared by all characters. |
| `vendorSeen` | table | `vendorSeen[itemID]` = what a merchant really paid, from the buyback list: `{ p = copper each, t = when, c = the client's price then }`. Preferred over `vendor`. |
| `sellable` | optional table | Older versions stored item IDs accepted for posting. Bag scans leave that table untouched and use the current game response. |
| `itemKinds` | table, made by the first full scan | `{ build = client build, kinds = { [itemID] = "c" \| "i" } }`: which items are commodities (`c`) and which plain items (`i`), so a scan reads their rows without waiting for item data. Gear is never kept. Another client build empties it. |
| `itemKeys` | table | Cached non-commodity key versions, learned from owned auctions and browse results: `itemKeys[itemID] = { at, list = { { l, s, n }, ... } }` (level, suffix, optional lower-case name). Entries not seen for 14 days are removed. |
| `deSeen` | table | `deSeen[band]` = your own disenchant results per item band (`"2:w:25"` = green weapons up to item level 25): `{ n = disenchants, [itemID] = units, got = { ["itemID:units"] = times } }`. `got` counts each result by its amount, two materials as `"id:units+id:units"`, for the chance of a loss. Results saved before it came are only in the units. `odd` counts the results with a material the item is not known to give (an Arcane Salvager nearby adds one), written the same way. They change no value. |
| `lastScan` | number | Time of the last full-scan request (the 15-minute cooldown is per account). |
| `scanOther` | string or `true`, optional | The addon whose full scan started the wait, `true` when its name is not known. Cleared by the next scan of Forever Flip. |
| `scanPending` | table | The full-scan request still waiting for (or in the middle of) its answer: `{ at, scope, base, baseMark, other, answered }`. Kept over closing the auction house and `/reload`; cleared when the scan is read or given up. |
| `scanLog` | list | The last 20 full-scan requests: `{ at, ended, outcome, count, other }`; outcome is read, no answer, list kept changing, dropped by the server, empty list, closed while waiting or closed while reading. |
| `markets` | table | `markets[scope]`, one per auction house, where scope = `<realm>-Alliance`, `<realm>-Horde`, `<realm>-Neutral` (WoW Forever), or `<realm>-Server` (Retail). Hardcore realms add ` (HC)` to the realm. Connected realms resolve to the player's house scope. On Retail 12.1.7, 3.7.0 and the 3.8.0 betas saved a house per faction. At login those are joined under `-Server` (`Data.joinSides`), with the raw scans. |
| `chars` | table | `chars[owner]`, one per character, where owner = `<realm>-<character>`. |
| `bidCandidates` | optional table | `bidCandidates[scope] = { at, list }` holds offers from the last full scan for Bids and All. Clearing deals removes the entry for that house. The character keeps placed bids, their limits and plans in `chars[owner].bids`. |
| `profileMoved` | string | The profile migration 19 moved. Cleared once the chat has said so. |
| `switchesGone` | table, absent otherwise | [Switches of 0x38](#profiles-and-prices-from-0x38) that were on before the update. Cleared once the chat has named them. |
| `ui` | table | `ui.section`: the last opened page. |
| `cuts` | table | `cuts[scope]` = the auction cut learned from invoices (for example `0.05` or `0.15`). |
| `deposits` | table | `deposits[itemID][duration]` = deposit per unit the game charged for the last post of an item; `deposits[itemID].neutral[duration]` the same at a neutral house. |
| `sharedSeen` | table | `sharedSeen["<scope>@<time>"]` = when a shared scan was merged, so each one is merged once (kept 7 days). |
| `advisorHidden` | table | `advisorHidden[tab][row]` = when the player removed that row from an Advisor tab by right-click (`gather`, `houses`, `rivals`, `chars`, `merchants`; rows named by `Advisor.rowId`). Only the row is hidden; Settings → Data → Bring back clears the table. |
| `shareLog` | table, made when first needed | The last 12 scans exchanged with other players, newest first: `{ what, how, who, items, takers, t }`. `what` is `in`, `sent`, `none` (nobody asked, so nothing went) or `stopped`; `how` is the chat channel or `import`; `who` is the sender, or the player it was whispered to; `takers` counts the players who asked for it. |
| `communitySignature` | string | The shared scans (`"<scope>@<time>;..."`) of the last community import that ran to its end. While the helper's scans are the same and every one is in `sharedSeen`, the login import reads none of them again (`Raw.importCommunity`). |
| `hiddenSell` | table | `hiddenSell[key]` = name of an item hidden from the Sell page and the posting queues. |
| `routeChoice` | table, made when first needed | `routeChoice[key]` = `"auction"` or `"vendor"`: the route the player chose for an item both routes pay for (Best "AH / V"). Without one the item stays off the merchant's list. |
| `lastPosted` | table | `lastPosted[key]` = the last unit price the player posted the item at. |
| `fights` | table | Per-item undercut/repost observations used by selling advice. |
| `toVendor` | table | `toVendor[key]` = time an item was marked by the anti-undercut plan for a merchant sale. A mark counts for 3 days and is cleared when the item is sold or posted. |
| `shopping` | table | `shopping[key]` contains `name`, a unit price cap (`max` in copper or `percent` of the usual price), optional lower limit `min` in copper, remaining quantity `qty` and optional resale target `resell`. Both ends of the price range are inclusive. Absent `qty` allows any quantity. `id` names the rule for a purchase without an answer. It is written when there is one, and an edit makes a new rule without it. Per-item selling rules are no longer stored. |
| `hiddenShopping` | table | Saved rules for ignored items. Restoring a rule keeps its price range, quantity and resale target if no newer rule exists. |
| `ignored` | table | Ignored items: `ignored[key]` = name. |
| `recentSearches` | list, made when first needed | The last 8 texts searched for on the Buy tab, newest first. **Clear** in their list empties it. |
| `ignoredSellers` | table | `ignoredSellers[scope][normalizedNameRealm]` holds the display name `Character-Realm`. Only buying suggestions are filtered. A group with multiple owners is excluded only when every owner is known and ignored. |
| `refused` | table | `refused[itemID]` = true: a merchant did not take it in three tries. `/ff refused clear` empties it. |
| `blockedActions` | list | The last game reports of "Forever Flip has been blocked from an action" (time, version, event, function, what the addon was doing), newest first, bounded. `/ff diag` shows them. Until schema 5 both lived in one `blocked` table; migration 5 split it. |
| `merchantPrices` | table | `merchantPrices[itemID]` = price per unit of a merchant who sells any number of the item. |
| `gold` | table | `gold[owner][day]` = the character's money on that day of the player's own clock (`Util.localDay`: days since 1970), kept 60 days. |
| `errors` | array | The latest 20 addon errors, newest first: `{ at, version, message }`. |
| `gearEndings`, `gearPending`, `gearLocale`, `gearSeeded` | table, table, string, boolean | The ending numbers of gear names learned from lots (`gearLocale` = the client language of the names), pairs waiting for the next login to rekey saved tables, and whether `itemKeys` was already read for them. |
| `trip` | table, while a trip is under way | `{ direction = "out" \| "back", from, to, at, items = { [key] = { name, qty, bought, max, sell, net } } }` (Between houses). |
| `carried` | table | `carried[key]` = the auction house scope stock of a trip was bought for; cleared when the trip ends. |
| `characterIdentity`, `identityCollisions` | tables | Character GUID and full name for older owner keys, plus records of names shared by different characters. |
| `startSet` | number, absent until answered | The set of starting settings (`Data.START_SET`) the player applied or declined in the setup. While it differs, the Modern setup puts `Data.START` in its draft and lists what that changes. |
| `introSeen` | boolean | The welcome page of the first opening was shown. |
| `winterSale` | number | The year whose Christmas greeting was shown, so it comes once. |
| `winterYear` | number | The year whose profit the New Year line named, so it comes once. |
| `seenVersion` | string | The version whose notes the Modern welcome window last showed. |
| `hideWelcomeAfterUpdate` | optional boolean | When true, Modern skips automatic update notices. First setup and manual opening still work. |
| `trace` | array of strings | Diagnostic timeline from `Log.trace` (last 2,000 entries, 5,000 in DEV mode, with short repeated events coalesced). Turn off with `/ff trace off`. |
| `traceStats` | table | Measurements by kind: `{ [kind] = { n, total, max, maxAt } }`; values are milliseconds unless the kind specifies seconds. |
| `traceSlow` | array | Up to 25 slowest searches, sorted by duration: `{ ms, key, name, why, at }`. |
| `tipSkew` | table | Per-font tooltip width correction (`tipSkew[font]`), learned from rendered tooltips; observations are bounded to ±20 pixels. |
| `realmName` | string | The last realm name the client gave; it stands in when the client answers an empty name, so the house and the character keep their data. A realmless client gives none: the house is then named after the region and ruleset (such as `EU Normal`), and records saved under `?` or an empty name move there. So do prices, characters and gold saved under this last name, unless it is another region's or ruleset's; its raw scans keep their name. |
| `sniperStats` | table | Advisor: `{ since, seconds, found, foundProfit, bought, boughtProfit }`, what became buyable while the sniper ran and what of it was bought. |
| `rivals` | table | Advisor: `rivals[scope][seller] = { cheapest, items = { key = the lot last counted }, hits = { times undercut, last 7 days }, last = item key, at }`, from price checks of the player's items. |
| `trainers` | table, made at the first trainer | WoW Forever: `trainers["A" or "H"][spellID]` = `{ cost, skill, name, at }`, what a visited trainer asks for a recipe, with the discount of that character's standing. |
| `limited` | table, in older files | Merchants that sell an item a few at a time, as the Advisor kept them until 0x40b. Nothing reads or writes it now except migration 17. It stays in the file, so an older version can use it again. |
| `stock` | table | Farm: what merchants had at your last visit. `stock[scope][npc]` = `"item,price,avail,most,at,gone,wait;"` for each item: units left (`-1` = any number), the most seen, the time, when it was first seen sold out, and the shortest time after which it was back. |
| `farm` | table, made when first needed | Everything else of the Farm tab, see [`farm`](#farm). |

## `settings`

These are the fallback values for missing fields in an existing profile. With no saved file,
`Data.open` first applies the [Balanced profile](user-guide.md#trading-presets) and then `Data.START`, the
starting values of the Scanning, Alerts, Interface, Tooltips and Data pages. Upgrading preserves existing limits and
settings; `Data.START` reaches an older profile only through Apply settings in the setup. Each of the five profiles writes 35 numbers with
their units and the switches of `Rules.SWITCHES`. The earlier Safe start (`careful`) stays readable
with its eight numbers. All Deals turns `profileLimits` off, every other profile turns it on. The two
**Every deal** limits stay independent.

A numeric setting of `Rules.FIELDS` is one number in one unit. `settingsUnits[key]` is `"percent"` or
`"exact"`; the values below are in the fallback unit. A percent is stored as a fraction (`0.2` = 20%).
An exact amount is copper, except the gold limits that were always saved in gold (`medianItemGold`,
`medianDayGold`, `allMaxGold`, `spendLimit`), units (`leaveLots`, `reserveShare`, `stackShare`,
`listingCap`), seconds (`alertDuration`), minutes (`alertRepeatMinutes`) and the percent off the vendor
price (`vendorMargin`, saved as `10` for 10%). An exact return (`minROI`, `vendorMinROI`, `dealMinROI`) and
an exact sale chance are the same fraction, shown as profit per 1g and as points. `-1` in `spendShare`,
`itemShare`, `medianItemGold`, `medianDayGold` and `medianShare` means no limit, because `0` there means
spend nothing.

| Field | Fallback | Meaning |
|---|---|---|
| `language` | `nil` | `"en"`, `"uk"` or `nil` (follow the game client). |
| `settingsUnits` | every field in its fallback unit | The unit of each number of Settings: `{ minProfit = "exact", spendShare = "percent", ... }`. |
| `auctionDurations` | `nil` | Confirmed listing hours per client family, normally `{forever = {2, 8, 24}, retail = {12, 24, 48}}`. Each family is added when all three labels can be read in order. `build` is the client build they were read in, and another build reads them again. Reset settings keeps this table. Defaults used while waiting for the labels stay in memory. |
| `vendorMinProfit` | `10` | Minimum profit of a vendor deal, per unit. |
| `minProfit` | `100` | Minimum profit of a resale. |
| `minROI` | `0.2` | Minimum resale return (profit / cost). |
| `spendShare` | `0.8` | Share of the gold on hand one deal may use. |
| `tellAuctions` | `true` | Chat lines when an auction sells, with its price, when one is undercut or a cancelled one is back in the bags. |
| `sellMinReturn` | `0.05` | Minimum return on selling owned stock over the price paid. Lost deposits do not count. |
| `itemShare` | `0.3` | Share of the gold one item may hold (stock plus the new resale). |
| `duration` | `0` | `0` = Auto. Values 1 to 3 select a listing time from `auctionDurations` in ascending order. Changing this choice leaves the maximum used by Deals alone. |
| `sniper` | `false` | Watch for deals between scans. |
| `autoVerify` | `false` | Legacy value retained for older profiles. Deal checks now run from a click, Check all, Quick Scan or Sniper. |
| `backgroundSearch` | `true` | `false`: Sniper waits for a player action. Deal checks never run as a periodic timer. |
| `clearDeals` | `true` | Start the timer for Deals, including Bids, when the auction window closes. |
| `clearDealsMinutes` | `3` | Minutes Deals remain available after closing. |
| `clearDealsOnQuit` | `true` | Clear Deals on a confirmed full exit. Reload and character switching keep the deadline. |
| `clearDealsOnSwitch` | `true` | Clear the previous auction house's Deals when switching houses. |
| `reviewLeads` | `true` | Show review rows on Resale and To vendor. |
| `alerts` | `true` | Show the deal banner. When disabled, notices stay in Forever Flip chat. |
| `myProfile` | `nil` | The numbers, `units` and switches saved by Remember. Use mine reapplies them. An older profile of eight numbers still works. |
| `profileLimits` | `false` | Hide offers below the active thresholds. Each profile sets it. |
| `allReadyOnly` | `false` | Show only offers ready to buy in All. |
| `allHideWeak` | `false` | In All, hide resales with fewer than two measured sales intervals. |
| `allMinSaleChance` | `0` | In All, the lowest Sale chance for resales, market resets and Between houses; `0` = off. |
| `allMaxGold` | `0` | In All, the most a deal may cost; `0` = no limit. |
| `allFlip` | `true` | Resale in All. |
| `allMedian` | `true` | Market reset in All. |
| `allBids` | `true` | Bids in All. |
| `allVendor` | `true` | To vendor in All. |
| `allTransfer` | `true` | Between houses in All. |
| `allShop` | `true` | Shopping list in All. |
| `allDisenchant` | `true` | Disenchant in All. |
| `alertSound` | `true` | Play the deal sound when the banner is enabled. |
| `alertFlash` | `alertSound` | Flash the taskbar icon with the banner. On upgrade, copy the old sound choice once. |
| `alertRepeatMinutes` | `10` | Repeat notices for the same item after this many minutes (0 to 1440), or sooner if profit rises by more than 20%. |
| `alertPosition` | `"BOTTOM"` | Banner position. Also accepts `"LEFT"`, `"TOP"` or `"RIGHT"`. |
| `alertDuration` | `4` | Banner duration in seconds, 1 to 60. |
| `alertMinProfit` | `50` | Minimum profit in copper for a deal notice in chat or on screen. |
| `tooltipPrices` | `true` | Price lines in item tooltips. |
| `tooltipShift` | `false` | Require Shift for the addon's item tooltip lines. |
| `undercutPercent` | `0` | Undercut below the cheapest other seller; `0` = one legal price step. |
| `matchLowest` | `false` | Post at the cheapest seller's own price when an undercut would go below the floor. |
| `matchPrice` | `false` | Post at the cheapest seller's own price instead of under it; `undercutPercent` is then unused. |
| `skipOwn` | `true` | Compare with other sellers only. `false`: a new post joins the player's own cheapest auction. |
| `minPricePercent` | `0` | Floor as a share of the usual price; `0` = off. |
| `maxPricePercent` | `2` | A cheapest seller above this share of the usual price is ignored, unless buyers paid as much. |
| `belowMin` | `"min"` | Below the floor: `"min"` posts at the floor, `"hold"` keeps the item. |
| `reserveShare` | `0` | Units of each item kept in the bags, a share of those held and on sale, rounded down. |
| `stackShare` | `1` | The most units one click posts, a share of those held; `1` = all. |
| `listingCap` | `0` | The most lots of one item on sale; `0` = no limit. |
| `relistGain` | `0` | What a new post must bring over waiting before an undercut auction is offered for cancelling. |
| `flagStale` | `false` | Mark own auctions that ask less than the item's floor. |
| `sellHideNoHistory` | `false` | Leave items without a usual price out of For sale and the posting queues. |
| `sellHideBelowFloor` | `false` | Leave items whose market is below their floor out of For sale and the posting queues. |
| `learnBrowsing` | `true` | The player's own searches update prices and deals. |
| `readOtherScans` | `true` | The list of a full scan another addon asked for is read too. |
| `highlight` | `true` | Marks in the game's Buy tab. |
| `merchantWindow` | `true` | A merchant opens on Forever Flip's window; `false` keeps the game's own, with a Forever Flip button beside it. |
| `mailWindow` | `true` | The auction letters open in a window beside the mailbox; `false` leaves only the **Take auction mail** button on it. |
| `merchantBuyable` | `false` | Forever Flip's merchant window lists only goods in stock that the player can pay for. |
| `disenchant` | `true` | Disenchant deals (only for a character who knows Disenchant). |
| `shareReceive` | `false` | Merge full scans shared by guild and group members. |
| `shareAuto` | `false` | Legacy value retained for older profiles. Outgoing scans are sent only after a manual button click. |
| `sniperNoGear` | `false` | Deals (all but the Disenchant page), the sniper and the quick scan leave equipment out, except the shopping list's. |
| `sniperNoMaterials` | `false` | The same for trade goods, gems and reagents. |
| `sniperNoConsumables` | `false` | The same for consumables, item enhancements and ammunition. |
| `sniperNoRecipes` | `false` | The same for recipes. |
| `sniperNoOther` | `false` | The same for every kind without a switch of its own. |
| `sniperMinPrice` | `0` | The least a unit may cost for the sniper and the quick scan, in copper; `0` = off. |
| `sniperMaxPrice` | `0` | The most a unit may cost for them; `0` = no limit. |
| `sniperMinUnits` | `0` | The least units on sale of goods that stack, or a share of a full stack; `0` = off. |
| `shareChannel` | `true` | Join the realm channel for receiving and manually offering scans. Joining never sends a scan by itself. |
| `vendorMargin` | `0` | Percent off the client's vendor price while a merchant has not confirmed it (the old default of 20 is reset once, `vendorMarginReset`). |
| `spendLimit` | `0` | Gold one auction house visit may spend on deals; `0` = no limit. |
| `leaveLots` | `0` | Cheap units of a vendor deal left for other buyers. |
| `resaleMinSales` | `0.5` | Least units a day an item must sell at the resale price; `0` = off. |
| `resaleDays` | `1` | Most units of a resale, in days of sales; `-1` = no limit. |
| `resaleNewUnits` | `2` | Most units while one pair of scans has measured the item; `-1` = no limit. |
| `resaleSeenOnly` | `true` | A resale buys no more units than were seen bought at its price. |
| `resaleNeedsData` | `true` | Leave out resales of items no pair of scans has measured. |
| `skipNeverSold` | `true` | Leave out resales and resets of items watched for an hour without a sale. |
| `resetDays` | `3` | All units of a reset must sell in this many days; `-1` = no limit. |
| `resetMinSaleChance` | `0.1` | Least chance that a whole reset sells; `0` = off. |
| `resetNeedsGain` | `true` | Leave out resets that lose on average. Exclusive. |
| `resetMaxLots` | `40` | Most auctions of one reset; `-1` = no limit. |
| `resetMaxCuts` | `1` | Most undercuts expected before a reset sells; `-1` = no limit. |
| `capUsual` | `true` | A resale without a seen sale is priced at the usual price at most. Exclusive. |
| `capPaid` | `true` | The price to sell at stays within what buyers paid. Exclusive. |
| `capGap` | `true` | A reset sells below a jump in the listed prices. Exclusive. |
| `capSources` | `true` | No reset while own and shared scans disagree on the usual price. Exclusive. |
| `hideOverGold` | `true` | Leave out resales and resets over the gold or the limits. |
| `countHeld` | `true` | Units held count towards the days of sales to buy. |
| `lowerUnsold` | `true` | Unsold own units lower Est./day. Exclusive. |
| `carryLimit` | `true` | Buy no more of a unique item than the character can carry. Exclusive. |
| `bidTime` | `1` | Longest time left of a listed bid: `0` = 30 minutes, `1` = 2 hours, `2` = 12 hours, `3` = any. |
| `bidMinSales` | `0.5` | Least sales a day for a bid to count the auction price; `0` = off. |
| `bidsKept` | `100` | Bids kept from a full scan. |
| `tripMinReturn` | `0.25` | Least return of a trip between houses; `0` = off. |
| `disenchantKnown` | `true` | Disenchant deals only for a character who knows it. Exclusive. |
| `scanRows` | `40` | Cheapest auctions of each item a full scan keeps, 5 to 200. A profile sets it. |
| `keepClick` | `"ALT-BUTTON1"` | The click that allows or forbids selling an item, written as the game writes a binding; `false` = none. A key for it is in the game's own bindings. |
| `median` | `true` | Market reset strategy enabled internally; `medianShare = 0` effectively disables it. |
| `medianItemGold` | `50` | Gold limit per item for Market reset. |
| `medianDayGold` | `200` | Daily spending cap for Market reset. |
| `medianShare` | `0.5` | Share of available gold for Market reset (0 disables it). |
| `professionPanel` | `true` | The panel beside the game's profession window. |
| `professionLowest` | `false` | That panel counts Sells at and Profit with the lowest price now instead of the usual one. |
| `professionPanelAt` | `nil` | `{ side = "LEFT" or "RIGHT", x, y }`: where the panel was dragged to, from that upper corner of the profession window. `nil` = right of the window and its tabs. |
| `hideUnlearned` | `false` | Hide recipes that the current character has not learned. |
| `craftProfitOnly` | `false` | Crafting lists only recipes with a profit above 0. |
| `craftHideCooldown` | `true` | Crafting leaves out recipes until their cooldown is over. |
| `merchantCompare` | `true` | Buy materials, the shopping list and item tooltips say whether a merchant or the auction house is cheaper. |
| `logEcho` | `{ error = true }` | Message categories echoed to the main chat. |
| `logSound` | `true` | Play an alert on an error. |
| `soundSold` | `true` | Play a sound on a confirmed sold auction. |
| `soundOutbid` | `true` | Play a sound when outbid. |
| `soundUndercut` | `true` | Play a sound when a check or a scan finds an own auction undercut, once a minute at most. Kept and ignored items make none. |
| `soundExpired` | `true` | Play a sound when an own auction ended unsold. |
| `uiScalePercent` | `100` | Manual zoom relative to the fitted window, set under Settings → Interface. |
| `pixelPerfect` | `false` | Match physical pixels when the window fits. Retains the saved manual scale. |
| `reduceMotion` | `false` | Skip the auction window and page animations and keep toolbar icons still. |
| `safeColors` | `false` | Paint good in blue and bad in orange instead of green and red. |
| `winterLook` | `true` | From 25 December to 4 January, the coin wears snow, the Modern header has snowflakes, and the minimap button, the first sale of 25 December and the first login of January have a greeting. The switch shows in Settings only then. |
| `windowEdgeDock` | `true` | Allow the main window to extend beyond the screen edge. Right-click its header to restore it. |
| `windowLock` | `false` | A drag moves no Forever Flip window. The Farm run card has `farmLock`. |
| `classicUI` | `false` | Keeps the old Classic window for a player who had it. Choosing Modern or Warcraft clears it; nothing in the addon sets it any more. |
| `look` | `nil` | `"warcraft"`: the Modern window in the game's stone, bronze and gold with its fonts, after the next UI reload. Kept by a settings reset. |
| `materialPricePad` | `0` | Buy materials price allowance as a fraction of the plan price. Choices are `0`, `0.1` and `0.25`. |
| `materialOrder` | `"list"` | Buy materials in plan order, cheapest first (`"cheap"`) or dearest first (`"dear"`). |
| `minimapButton` | `nil` | Minimap button on or off; `nil` shows it only where the client has no add-on compartment. |
| `mode` | `"expert"` | The current mode, expert or simple. |
| `openSimple` | `nil` | Open the small window alongside Forever Flip Buy. A fresh install sets this to `true`. |
| `startTab` | `"codex"` | In expert mode, open Forever Flip or its Buy page. |
| `simpleAt` | `nil` | `{ x, y }` where the simple window was dragged to. |
| `minimapAngle` | `200` | Where on the minimap's edge the button sits, in degrees. |
| `logTabMade` | `false` | Whether the private chat tab has already been created. |
| `vendorMinDeal` | `1000` | The least a whole vendor deal must bring (copper). |
| `vendorMinROI` | `0.05` | The least return a whole vendor deal must bring. |
| `dealMinProfit` | `0` | Settings → Profile → Every deal sets the least any deal must bring (copper); raises each kind's lower limit. `0` = off. |
| `disenchantMaxLoss` | `1` | The highest chance that a disenchant deal brings less than it costs; `1` = no limit. |
| `dealMinROI` | `0` | The least return any deal must bring; raises each kind's lower limit. `0` = off. |
| `adaptivePrice` | `false` | Posts of an item that nearly always sells go up to 10% above the cheapest seller (Advisor -> Plan). |
| `trace` | enabled unless `false` | Collect bounded trace records. A fresh install sets this to `false`. `/ff trace on` enables; `/ff trace off` disables. |
| `dev` | off unless `true` | `/ff dev` toggles detailed actions, events, pages and frame timings. It stays on through a reload and is cleared on game exit. |

The [tooltip controls](user-guide.md#item-tooltips) also save optional switches for individual
lines. `tooltipHeading`, `tooltipSelling`, `tooltipTimes`, `tooltipRecommendation`, `tooltipDemand`,
`tooltipReferences`, `tooltipChart`, `tooltipStock`, `tooltipWarnings` and `tooltipLevelling` default to visible when absent.

Farm, set on its pages and on Settings → Farm:

| Field | Default | Meaning |
|---|---:|---|
| `farmTime` | `20` | Minutes to spend: 20, 60, or 0 for no limit. |
| `farmGold` | `true` | Only merchant goods the character can pay for now are in the sum. |
| `farmPanel` | `true` | The card of a run on the screen. |
| `farmSmall` | `false` | Its form of one line. |
| `farmPlace` | `false` | `{ x, y }` from the middle of the screen, once the card was moved. `false` = the lower right corner. |
| `farmLock` | `false` | The card cannot be dragged. |
| `farmCombat` | `false` | The card hides in a fight and comes back after it. |
| `farmWorld` | `"both"` | What the game's world map shows: `"both"` (ore, herbs, merchants and the run), `"ore"`, `"herb"`, `"shop"` (merchants), `"run"` or `"off"`. The run shows with every choice but `"off"`. |
| `farmDots` | `"run"` | What the minimap shows: `"run"`, `"ore"`, `"herb"`, `"both"` or `"off"`. |
| `farmCan` | `true` | Only what the character's skill can gather, on the Map page and on the game's maps. |
| `farmTip` | `true` | Price and own rate in the tooltip of a vein or plant. |
| `farmSkip` | `true` | A run goes on by itself from a stop where the player stands and gathers nothing. |
| `farmCrowded` | `true` | The card asks when far more stops are empty than usual. |
| `farmAddons` | `true` | Places and merchants of GatherMate2, GatherLite and Questie are added to the addon's own while those are installed. Nothing of theirs is saved. |
| `farmShare` | `false` | Tell other players which zone is farmed and what merchants have, and see theirs. A settings package never carries it. |

## `farm`

No migration was needed: the table is made on the first use, and an older version leaves it alone.

| Field | Content |
|---|---|
| `run`, `visit` | The run under way and the visit to a dungeon: time, stops, loot. They end as an entry of `sessions`. A run has `way` when it follows a route of the player's own, `buy` for the merchants still ahead (`npc`, place, items, units, prices), `asked[npc]` for those of its route it has been to, `what = "shop"` when it has merchants alone, and `house` on the way to the auction house after them. |
| `held` | Up to five runs set aside for another one, the last one first, in the form of `run`. |
| `route` | The player's own route as text, up to 500 stops: `"map,stops:"` for each stretch in one zone, then five characters a stop: the spot and `o` for ore or `h` for herbs, or the number of a merchant and `m`. |
| `sessions` | The last 100 runs and visits, newest first: start, seconds, owner, house, zone, material, what was expected, repairs, stops, the route of its own if it had one (`way`), and the loot as text with the units sold and what they brought. |
| `loot` | `loot[day]` = one line for each item, source and place, for 30 days of the player's own clock. The first letter is the source: `m` mined, `h` picked, `s` skinned, `e` enemies, `c` chest, `q` quest, `f` fished, `i` out of another item, `o` anything else. |
| `rates` | `rates[map][material] = { secs, stops, found, got }`: what the player brings from a material in a zone. More than six hours fade. |
| `places` | `places[map]` = `"spot id,found,empty;"` for each vein and plant the player found; a spot is two times two characters. |
| `left` | `left[map]` = the spots left out of the loop. |
| `names`, `objects` | Which material a vein or plant is, by its name in the client's language and by its number. |
| `kinds`, `called` | Ore and herbs outside the bundled lists, learned from the game's item class, and the first number of each name, because a quality is a number of its own. |
| `npcs`, `boxes` | Where merchants, mailboxes and auction houses the player used stand. |
| `opened` | When the whole window of a merchant was last read. For 30 days the map then calls him idle without a doubt. |
| `lots` | How many pieces of an item merchants sell at once, where a window showed another number than the bundled list. |
| `flights`, `speed` | Seconds of each flight taken, and each character's own speed on the ground. |
| `told` | `told[scope][npc]` = what other players reported of a shelf in the last two days: item, units, time and how many players said it. No names. |

## `markets[scope]`

| Field | Meaning |
|---|---|
| `history[key]` | Per-item history, see below. Items not seen in a full scan for 14 days are removed. |
| `hz3` | The history between sessions, as a list of strings. On logout `Data.chunkHistories` puts up to 2,000 records in each, to stay within the client's limit on distinct constants, and starts another before 256 KiB unless a single record is larger. The format is [below](#hz3). |
| `hz2` | Written by 0x37 and its betas and still read, all at once, at login. Up to 2,000 records and 1 MiB a string. Each string starts with `"2:"` and a `Data.encodeValue` table mapping single characters to repeated field names, small integers and timestamps. Each item key uses the ordinary encoding. Its record can use the short names too. |
| `hz` | Earlier builds wrote `"1:"` and pairs of item keys and records using `Data.encodeValue`. `Data.openChunks` reads all three formats before the migrations. It keeps an unreadable string for recovery. |
| `statsBackup` | The sales figures a recount replaced, kept 7 days for `/ff stats rollback`. Saved as strings: `packed` holds the items, each string at most 256 KiB unless one item is larger, and `packedLegacy` the keys marked `legacy`. Both start with `"1:"`. Backups saved as the tables `items` and `legacy` are still read. |
| `peak` | Largest complete scan in the last day, `{ total, at }`, used to reject partial server answers. |
| `offersClosedAt` | Time the house closed. The timer includes time on the character screen. Reopening this house before expiry clears the timestamp. `lastOfferScope` on the account identifies the previous house even after a reload. |
| `last.offersExpired` | Prevents rebuilding expired offers from saved prices. At login, `Data.open` drops any leftover `bidCandidates[scope]` for this house. The scan time, statistics, posting prices and history survive expiry. |
| `last` | The last scan, written on logout and when another house opens, kept until the next scan: `{ at, total, read, skipped, partial, unread, own, stats, deals, saleBooks, reviews, pool, hot, ownersKnown, ownUnits, unreadable }`. `unreadable` = the rows the game named no item for: with any, an item the scan did not see is not taken as absent. `reviews` holds separate read-only vendor and resale candidates. `deals` are saved deals without their live rows. `saleBooks` keeps the last full scan's price counts and sales inputs for those deals and disenchanting materials. In its `quote.history` the daily prices are one string, `dz` (`Data.encodeDays`); up to 3.9.0-beta.1 they were a `days` table, which still loads. This optional cache is dropped first if the file exceeds its limit. The saved forecast remains valid for the same price, batch and duration. `pool` holds items still waiting for a vendor price (up to 6000), `hot` is the sniper list, `ownersKnown` whether the scan named sellers, `ownUnits[key]` the units of your own lots at the time of the scan. |

### `hz3`

One string is `3:n<records>;<names>n<bytes>;s<length>:<index><T or Z><text>`.

| Part | Meaning |
|---|---|
| `names` | A `Data.encodeValue` table mapping single characters to the field names, small integers and timestamps the records repeat. |
| `index` | `<item key>\n<bytes>\n` for each record, in the order of the text. |
| `text` | The records one after another, `<bytes>` long in total. `T`: as they are. `Z`: Deflate, then Base64 (`C_EncodingUtil`), when that is at most 80% of the size and reads back the same. |

The strings are also written during play. When a house has been left for 20 seconds, or a minute after a full scan while it is open, `Engine.restPass` puts its loose records into new
strings of up to 125 records at the front of the list, and the records of a string that lost some of its own move into new ones too. Logout then writes
only what changed since. Fewer than 32 records are left for logout, unless they fill an eighth of a string. The items of the last scan's deals,
sniper list and reviews get a string of their own, so opening the auction house unpacks that one only.

At login only the index is read. Each item in `history` is then a table with one number, its place in the text, until
something asks for a field. A string leaves the list when its last record has been read. A string that cannot be read,
or that this client cannot unpack, stays as it is. The numbers mean nothing outside the session: when the game saves
them because the logout steps failed, the next login drops them and takes the records from the strings.

### `history[key]`

`key` is an [item key](how-it-works.md#item-keys) such as `c:2589` or `g:15210:#1182`.

The local Auctionator 359 fallback builds a separate series for the chart and tooltip on demand.
The daily lows and quantities stay out of these records, sales estimates, Sale chance, raw scans and
Sync. TSM is an optional input to the offline calibration tool only.

| Field | Meaning |
|---|---|
| `scan` | The last scan of the item: `{ at, market, above = {4}, low, was, wasAt }` (`was`/`wasAt`: the scan before). `market` is the usual price, `above[i]` the units listed at or above `LEVELS[i] × market`, `low` the cheapest unit of that scan (the market reference's "now"). |
| `flow` | Sales between scans: `{ hours, sold = {4}, pairs, at, market, watched }`. These are decayed sums with a 2-day half-life. `pairs` is capped at 99; `watched` counts the hours watched since the last sale, without decay. |
| `units` | Units listed in the last scan. |
| `hits` | Decaying count of scans in which the item was near a deal (sniper score). |
| `days` | Up to 14 daily records `{ d = day number, min = cheapest unit price, m = usual price, n = units listed, o = sellers named, s = units sold, lm, lmin, cm, cmin }`. `m`/`min` combine every source; `lm`/`lmin` come from own full scans only and `cm`/`cmin` from shared (community) scans only, for the market reference. A record whose prices came from one source alone is saved without that source's pair and with a number first in the list (`1`: `cm`/`cmin` equal `m`/`min`, `2`: `lm`/`lmin` do, `3`: both), so it takes half the memory; read the pairs with `Util.dayField` and open a record with `Util.dayOpen` before changing `m` or `min`. Present only for items traded often enough. |
| `hr`, `mo` | Chart prices from local scans for the last 24 hours and 30 days. Each string holds one price per slot and leaves missing slots empty. |
| `siteHours`, `sharedDays` | Additional hourly and daily chart prices from imports. These compact series can fill gaps without extending the 14-day market reference. |
| `lots` | The item's lots of the last scan as text, `"price:count:band,..."` in scan order (up to 300), for lot-by-lot sales tracking. |
| `lotsAt` | Time of the scan `lots` comes from. |
| `lotOwners` | Parallel comma-separated seller tags for `lots`; tags avoid storing seller names. |
| `pending`, `pendingAt` | Whole lots awaiting another scan to distinguish a sale from a repost; derived sales-model data. |
| `shared` | The newest shared scan of the item: `{ at, m = usual price, min = cheapest, n = units, from = sharer }`. |
| `community` | Units the community's scans saw leave the item's listings and the hours they covered, `{ s, h }` (scans at most 2 hours apart); half of it leans a thin Est./day. Kept only for items seen selling. |
| `lp` | The long price: the usual price averaged with a 30-day half-life (items with daily records only). |
| `lpAt` | Since when `lp` is kept; a peak or dip is told once it is a week old (`Market.longTrend`). |
| `sales` | Lot-tracked sales: `{ hours, pairs, at, b = price histogram of sold units, watched, soldAt }`, decayed with a 3-day half-life; `watched` counts the hours watched without decay and `soldAt` when units last sold at each price (up to 8). The histogram is flat: `b[2k]` = units, `b[2k+1]` = cheapest price of 2% bucket k. |
| `t` | Time-of-week pattern: `{ b = baseline, w = {7}, wn = {7}, p = {4}, pn = {4} }`, with factors and observation counts per weekday (`w`, Sunday first) and per part of the day (`p`); `ub`, `u`, `un` hold the same for the units listed. |
| `dz`, `z` | The same record packed into strings, which is how it is saved and kept while unused (`Data.packHistory`): `dz` holds `days` as `"1:<day>;<day>"`, each day its fields in the order of `Data.DAY_KEYS` separated by commas, and `z` holds `sales`, `flow`, `hp`, `t`, `shared` and `community` as `"1:<value>"` (`Data.encodeValue`). In `hp`, the price profile by UTC hour `{ at, n = days, f }`, `f` is the site's own text of 24 factors x1000 in base 36 (`Market.hourFactors`); earlier releases saved a table there and show no hours to buy and sell for a text until their next import. Reading any of those fields brings the tables back; the frame loop packs a record again 5 minutes after that, never during a scan or import. Sweeps over a whole house (`Data.reading`) decode a copy and leave the record packed, and the merge of the site's prices packs again the records it opened. A record with a field this format does not know keeps it as a table. `scan` is never packed. A record an older Forever Flip wrote beside the strings is joined with them at the next load, its own tables winning. |

## `chars[owner]`

| Field | Meaning |
|---|---|
| `homeScope` | On WoW Forever, the region, ruleset (including ` (HC)` where applicable) and home faction saved on entering the world or opening an auction house. Sync uses it even if the last visit was to a neutral house. |
| `positions[key]` | Stock bought and not sold: `{ qty, cost, name, since, mode = "vendor" \| "flip" \| "shop" \| "disenchant", exit, hidden }`. `cost` is the total cost of the remaining units, `lost` the part of it that is lost deposits (`Data.paidEach` leaves it out). `hidden` = units the player removed by right-click in Stock review or By item; `Data.stockLeft` leaves them out, Settings → Data → Bring back clears it. |
| `lots` | The purchases, the rows of the Journal page: `{ id, key, name, at, qty, cost, mode, bid, left, sold, received, lost, soldAt, events }`. A lot some units of which were made into other items has `converted` (units) and `convertedCost` (what they took along). `chain` = the craft or disenchant that made the lot. Its "buy" event has `lost`: the lost deposits its materials brought along. |
| `chains` | The latest 200 crafts and disenchants of held materials: `{ id, op = "craft" \| "disenchant", at, cost, inputs, outputs }`, inputs and outputs `{ key, name, qty, cost }`. Inputs also name the lots they came from. No outputs: an enchant put on an item. A run of the same craft is one chain. `each` = the exact price of one product, absent when it is an average. `partial` = a material of it was never bought. |
| `chainsJoined` | `1` once the crafts saved one by one were joined into runs. |
| `enchants` | `enchants[recipeID]` = `{ name, r, slots }`: enchants that make no item, read from the Enchanting window. |
| `journal` | Up to 500 entries, oldest first. Entries include `{ at, kind, key, name, qty, amount, profit }`. A buy or a post also keeps `mkt` (the usual price then) and `low` (the cheapest lot of the last scan), when that house has a record of the item. Buys, posts, cancels and sales with a known house carry `scope`. A sale by mail can lack a house if the original listing is ambiguous. Other kinds are `vendor`, `expired` and `return`. A return corrects a purchase that was actually a post coming back by mail. Expiries, cancels and returns record lost deposits and fees. A loss booked without stock has negative `profit`. A `vendor` entry has `held` while the merchant offers the item back: what the stock said before the sale, `{ since, mode, exit, strategy, bought, lost, lastSale, sold }`. `sold` = `{ qty, price }` is the stack the merchant shows, with `guess` until his list named its price. |
| `journal[].saleChance`, `journal[].saleHours` | A post with a forecast records Sale chance for the entire posted quantity as a fraction rounded to 0.001 and the posting duration in hours. Calibration requires both fields and waits for that duration to pass. Posts without them remain in the journal and are excluded from the score. |
| `earlierToday` | The entries of the current day that left the journal, up to 3,000: `{ at, kind, key, name, qty, amount, profit, strategy }`. Today in Analytics and the day's limit for market resets need them. Emptied when the next day begins. |
| `pastSales[day]` | The sales of that day of the player's own clock that left the journal, kept 30 days for Analytics: a text of `<hour> <units> <money> <profit> <key>;` for each. The hour is `00` to `23` for an auction, `m` for a sale to a merchant and `x` for a lost deposit or fee with a profit of its own, which has no units or money. Item names come from `stats[key]`. |
| `removed` | The latest 100 purchases the player took out of the journal, as they stood there, with `removedAt`. Nothing reads them back: they are kept to see what was removed. |
| `purchaseLedger` | When an auction purchase leaves the journal, the character keeps `{ at, key, qty, scope }` for up to seven days from purchase. A ring with `first` and `count` holds up to 2,000 entries. Scans subtract these purchases from inferred sales. Merchant purchases and corrected returns stay out. |
| `stats[key]` | Item totals: `{ name, bought, spent, sold, earned, profit, days, lastSale }`. `days` is the sum of days held per unit sold. `january` is the profit of 1 to 4 January 2027 whose entries have left the journal, which 2026 in gold leaves out. |
| `listings` | Auctions posted through Forever Flip keep the price, quantity, auction IDs and scope used to book sales. A forecast adds `saleChance` and `saleHours`, copied into the journal when the post is confirmed. After 3 days a listing no longer counts as on sale, but it is kept up to 31 days while a sale or cancel booked from it waits for its mail. |
| `ownedSnapshots[scope]` | Private buyouts for undercut alerts, one snapshot per character and house. Each update records `at` and increments `revision`. The table also holds `complete`, `rows`, optional `removed` and the last incremental cleanup time `pruned`. |
| `cancels` | `cancels[auctionID]` = a cancel made with Forever Flip `{ at, scope, key, name, qty, lost, estimated, listed, back, booked }`; its loss is booked once the next list of your auctions or its mail confirms it. |
| `booked[auctionID]` | Sold auctions already booked, so a sale is never counted twice. |
| `unknown` | Purchases without an answer from the server, waiting to be settled on the Journal page. Each keeps what the purchase was for: `rule` (the `id` of its shopping rule), `planned`, `plan`, `strategy`, `scope`, `visit`, `maxUnit` (its dearest unit) and `spent` once it counted toward the visit budget. The limits count these purchases until they are settled. |
| `awaitMail` | Per-item quantities already booked as purchases, awaiting matching buyer invoices so stock is not counted twice (kept 31 days, the life of auction mail). |
| `invoices` | The latest 200 sale invoices `{ at, item, qty, net, cut }`. |
| `craftNames` | `1` once `Trade.repairCrafts` put the item's name on crafted stock saved under its recipe's name and booked the invoices that missed it. |
| `rates` | `rates[lower-case item name]` = `{ sold, failed }` posts, from auction mail. |
| `profile` | `{ at, class, level, faction, profs = { { line, rank, max }, ... } }`, saved on entering the world and when a profession window is read. A client that answers no professions keeps the last list. Only a linked maintainer build sends it to the site. |
| `recipes` | `recipes[recipeID]` = `{ name, out = itemID, n = units made, r = { { itemID, count }, ... }, line }`, read from profession windows. `line` = the skill line of its profession. `ranks` (Retail, `CraftRanks`) = `{ max, from, to, skill, starts = { [rank] = skill }, add = { [itemID] = skill a unit }, slots, index, items or links, currency, tries, margin }`: the ranks reached without concentration, what each material adds and the game's answers, `tries` = `"picks:rank:skill:points ..."`. |
| `craftRank` | `craftRank[recipeID]` = `"2"` or `"3c"`: the rank the player chose to make, `c` with concentration. Absent: the one that brings the most. |
| `craftLine` | The skill line of the profession Crafting lists. Absent: all of them. |
| `merchantPrices` | `merchantPrices[itemID]` = the price per unit this character saw at a merchant, after its discounts. Read before the table of the same name shared by all characters. |
| `discounts` | `discounts[merchant]` = `{ off = percent below the full price, at }` for the last five merchants with profession supplies (WoW Forever). |
| `stock` | Advisor: the character's `{ bags = { [itemID] = units }, bank = {...}, mail = {...}, at }` (the bank and the mailbox as seen last time they were open). |
| `reposts` | Cancelled auctions whose items are still to come back: `reposts[key] = { at, name, base = units in the bags, ids }` (kept 30 days). |
| `activity` | Advisor: seconds at the auction house by day, kept 30 days. |
| `lastSeen` | Advisor: the time of the last logout, for the report after the next visit to the mailbox. |
| `mailEnds` | When the game deletes the first of the auction letters last seen in the mailbox. Absent: none seen, or that time passed. |
| `mailBooked` | `{ { sig, ends }, ... }`: the sale letters already booked that may still wait in the mailbox, so a sale is not booked again after `/reload`. `sig` = the letter's text, money and item, `ends` = when the game deletes it. An entry goes with its letter, at the latest after 31 days. |
| `cooldowns` | `cooldowns[recipeID]` = when the craft is ready again, `0` with no cooldown running. Read with the recipes and set when the craft is cast, for the recipes known to have a cooldown and for any the game showed one of. |
| `keep` | `keep[recipeID]` = the units of its product the player wants in stock. |
| `stockDays` | `stockDays[day]` = what the stock bought for sale cost at the end of that day of the player's own clock, units on sale included, kept 60 days. The chart Gold over time adds it to `gold`. |
| `bids` | `bids[auctionID]` = open bid `{ key, name, qty, amount, value, at }`; `counted` is the gold it took from the budget of the visit `countedVisit`. A bid first seen in the game's own window may also keep `id` and `link` until its key is known, and `missed` marks a bid the game's bids list never showed. |

### Private listing updates

`rows[tostring(auctionID)]` contains `{ key, price, qty, expires }` with the unit price in copper,
remaining units and absolute expiry. A complete owned-auctions reply replaces that house, including
an empty reply. A partial reply keeps unseen rows. A confirmed post adds its ID. A confirmed
cancellation or sale can remove an ID explicitly via `removed[tostring(auctionID)] = at`.
Incremental cleanup runs at most once an hour and discards expired rows and removals older than
48 hours. A new complete reply replaces these removal records.

Public Sync has no site account and uploads neither private listings nor journals.
After logout or `/reload`, the linked maintainer build uploads active buyouts only when the site's listing alerts
are enabled. It sends a pseudonymous character number, numeric item and auction identifiers,
the house, prices, quantities and snapshot metadata. Character and seller names stay local.
The site ignores older revisions and drops expired rows. Sync retries unacknowledged snapshots
separately from the private journal. The community feed contains neither of these private tables.

## `ForeverFlipRaw`

A second SavedVariables table in the same file. It holds the full scans the player sent with **Send my scan to
the community**. The last scan is only in memory until then. Entries leave at login once Sync has shared them
or after 7 days:

```lua
ForeverFlipRaw = {
    format = "FFR1",
    scans = { -- newest first, at most 3; uploaded older entries are removed
        { scope = "Realm-Alliance", realm = "Realm", faction = "Alliance", at = <time>, count = <auctions>,
          addon = "3.4.0", seal = <checksum>, rows = "<one line per auction>" },
    },
}
```

Each line of `rows` is `itemID,count,buyout,minBid,bid,timeLeftBand,own,kind,name`; see
[Community scans](community.md) and the data repository for the meaning of the fields.
When the client loads a missing item type or gear name during the scan, Forever Flip fills it
only if the original auction fields still match. Unresolved names stay blank. The `seal`
checksum covers the final lines, the realm, the time and the number of auctions. The Sync helper
and the data repository refuse a scan whose lines no longer match it.

## `ForeverFlipShared`

Not saved by the game: a global set by the **ForeverFlip_Shared** addon, which the Sync helper writes.
It contains `{ generated = <time>, scans = { "FF3|...", ... }, uploaded = {...}, status = {...}, latest = { version, beta, page } }` when those fields are provided by Sync. `FF1` and `FF2` remain readable as older summary formats; `latest` lets the addon announce a newer release without accessing the internet. Imported scans are merged at login.

The linked Sync feed with `estimates=2` uses `fr.<rate>.<hours>` at the start of the FF3
hourly section after `//`. Both values are base 36. Divide the first by 10,000 for units per day
and the second by 10 for hours watched. A rate of zero is a measurement. Missing observations
leave the rate unknown. The addon estimates Sale chance for the requested batch and listing time.

`farm` is a text of lines that begin with `FFM1`: places found by at least two players, usual busy hours of a zone and what merchants had in the last hours.
`FarmShare.load` reads it at login.

## Compatibility

### Profiles and prices from 0x38

[`Core/Release38.lua`](../ForeverFlip/Core/Release38.lua) translates the two saved thresholds
before defaults are filled in. The same translation covers `settingsUnits`, the three saved profiles,
their units and imported settings packages. On logout only upgraded profiles get copies of the
old setting keys so 0x38 can read them. New profiles use the current names.

Up to 0x39b1 every file has `autoScan` and `rawScans`, and versions since 0x39b2 remove both. A file that still has either
comes from before. `takeSwitches` then keeps in `switchesGone` which of `autoScan`, `autoVerify`,
`rawScans` and `shareAuto` were on, and the login names each once in chat and clears the list. After going back to 0x38 the
first and the third are off, because the file no longer has them.

The confirmed quantity from partial sales is `h.sales.confirmedUnits`. The reader converts the
0x38 counter when the item opens, so an upgrade leaves unopened `hz3` records packed.
Older journal entries keep their original fields. They contribute no forecasts to the new score.

Sync requests `estimates=1` for a 3.8.0 installation whose TOC lacks `Modules/DealChance.lua`.
Its FF3 tag is `fc.<rate>.<probability>.<hours>`. The new reader validates the middle field,
then keeps only the rate and hours watched. Both tags carry the same units. The probability is
compatibility data for 0x38 and is never used by the current Sale chance calculation.

### Older history formats

Going back to 0x37 can leave the price history looking empty because it cannot read `hz3`, and
0x36 reads neither `hz3` nor `hz2`. Both keep those strings in the file. On returning to this build, the
addon keeps any fields the older build wrote in `history`, `hz` or `hz2` and fills the gaps from `hz3`.
The full scans in `ForeverFlipRaw` keep their original rows so Sync can still read them.

Data from the pre-release builds that already used `ForeverFlipData` is kept and used as is. The
older `ForeverFlipDB` and `ForeverFlipLegacyDB` tables are not read. If they are still in the file,
they disappear the next time the game writes it.
