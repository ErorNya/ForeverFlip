# Current development status

Updated 2 January 2027.

## Releases

The latest stable release is [Forever Flip 0x39](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.9.0).
In it the TOC and `Core/Util.lua` both declare `3.9.0`, as does Sync's `VERSION`.

The current beta is **Forever Flip 0x40b2 + Sync 0xAHb2** (`v4.0.0-beta.2`), with an unsigned Sync and the work listed below.
The [announcement](../.github/announcements/4.0.0-beta.2.md) names what players should try.

**No Sync can install the addon of 0x40b2.** Found on 2 January after the release: five lines of its TOC end in a game condition, and Sync takes the line for a file name.
Players get it by hand from GitHub or from the addon sites. The fix is on `main` of both repositories, not released: the TOC has no conditions, so every Sync since 0xAF installs the next
version (tried with 0xAF, 0xAG, 0xAHb, 0xAHb2), and Sync reads such conditions itself. T390 checks the lists in both games.

**Forever Flip 0x39 + Sync 0xAG** is the stable pair for `v3.9.0` of 29 December 2026. The downloads are `ForeverFlip-3.9.0.zip` and the public Sync,
`ForeverFlipSync.exe` for Windows and `ForeverFlipSync-linux-x86_64` for Linux. Both Sync files are unsigned. The [changelog](../CHANGELOG.md)
covers the changes since 0x38 and its four betas. The [English and Ukrainian announcement](../.github/announcements/3.9.0.md)
uses the same names as the welcome page and Sync.

- The maintainer released it with most in-game checks open. The sections below list them with their T numbers.
- An update from 0x38 keeps the settings, journal, stock and price history, and 0x38 can open the file again (checked in the simulated client, T238).
  0x37 and older cannot read the compressed price history.
- 0x39 lists fewer deals than 0x38 on purpose: a price far above the usual one no longer makes a deal, and Est./day above the usual price is lower.
- An update from 0x36 keeps the settings, journal, stock and price history. After
  [an update from 0x34](saved-data.md#upgrading-from-0x34) confirm them at the first login: the old craft
  queue and per-item posting rules are removed by migrations 9 and 11.
- Public Sync downloads **seven daily slots** per item from `/api/sync/free`. Its weekly limit
  applies to site downloads. Local scans still populate the 24 H, 7 D and 30 D charts.
  The private account, journal, listings, plans and hourly packs require the maintainer build.
- The [release procedure](../CONTRIBUTING.md#releasing) keeps the public release links on
  the published version while the local package is being tested. Verify both repositories'
  CI and the Windows signing policy before tagging. The maintainer approved
  [unsigned Sync 0xAG](../CONTRIBUTING.md#unsigned-sync-0xag) for `v3.9.0` only. Other
  stable releases require SignPath or Azure.
- [In-game checks](testing.md#in-game-checklist): the maintainer confirmed T58 to T60 in the client on
  23 December 2026 and T152 on 25 December. The others are open. Record the build, language, layout, test IDs and any skipped
  steps when they are run.
- The [0x39 record](release-3.9.0.md) says what was checked before and after publication, as the [0x38 record](release-3.8.0.md) does for 0x38.

## Farm, built 31 December, in the 0x40b2 beta

The maintainer gave the word to build the whole plan on 31 December, without GatherMate2_Data. It was built on the branch `ff-farm` of the addon and of Sync and merged into `main` of both on 2 January. The plan is
`docs/plans/ff-farm-tab-2026-12-28.md` in the workspace. The in-game checks T273 to T358, T360 to T363, T367, T370 to T377 and T386 to T390 are open.

- What it does and where it stands is in the [guide](user-guide.md#farm). The code is `Modules/Farm*.lua`, `UI/UIFarm*.lua` and `Classic/ClassicFarm.lua`; see the [architecture](architecture.md).
- Places of ore and herbs come from CMaNGOS classic-db and, since 1 January, from players' recordings. WoW Forever's old zones kept their maps, so they fit. Its
  new zones have only what players met there. Retail starts with reports on 12 maps. The player's own finds fill them at once, and places two players found come through Sync once a week.
- On 1 January 2027 the maintainer asked for a page with every place, a route of one's own, several runs in the table of Run, and merchants led to by the run itself. All of it is on the
  branch. Decided on the way: a route holds 100 stops, five runs can wait, a run with merchants alone ends at the auction house and leaves no entry in My runs, and a route over several
  zones teaches no rate, because its gold an hour belongs to none of them. **Set waypoint** still puts the game's pin, but does not open the game's map.
- Later that day the maintainer stood at a stop in Ban'ethil Barrow Den with no vein. The place is right, but Teldrassil keeps up about 3 veins in 14 places. A run now leaves an empty stop by itself and offers
  another layer after an empty loop, and the map on M shows the places and the run with a button to hide them. The game tells no addon what the minimap shows. `Minimap:UpdateMouseoverAtPoint` could be
  made to, but only in 1.60.1 of WoW Forever: it is not in Retail and is listed as removed in 1.60.2, so nothing is built on it. These changes are in the build installed on WoW Forever on 1 January at 17:27.
- On 1 January the maintainer found Morrowgrain at Mathrengyl Bearwalker, a druid trainer. The list had read what a quest's pouch holds as goods of the trainer. Since then a merchant's
  good needs proof (`tools/make_merchants.py`; the numbers stand below). Black-market agents are left out, because their prices are
  not those of the client. The same check showed that about 1,700 places of the source stand in spawn groups nobody had read, so Un'Goro, Burning Steppes, both Plaguelands and Silithus
  had no ore. They have now (4,318 places of ore instead of 3,377, and 10,443 of herbs).
- Later that day all bundled lists were compared with each other, with their sources and with the client's tables of build 71619. What was wrong and how it is kept right: a spot where the maps of two zones
  overlap gets its zone from the five nearest named spots of AllTheThings (28% were wrong, now 0.6%); merchants stand where the old databases have them when AllTheThings shows the cities
  of a later expansion; of two counts of a limited good the smaller is used; rich thorium needs 275, the small vein 245; the second list of merchants (`Data/Merchants.lua`) is gone, and Buy
  materials, Crafting and Farm read one; `Data/NoDisenchant.lua` comes from the client's own flag. `tests/test_farm_data.py` holds these. The client's locks 1124 and 4170 confirm 300 for
  Demonsage, Marefoil and Heavy Thorium. `Data/Suffixes.lua` was made from build 71091 and compared with 71619 on 2 January: all 345 endings are the same.
- Later on 1 January the card told the maintainer at Melea in Darnassus that her goods are not sold there. They are. The addon read her window before the client had loaded the goods, and it also
  said "not sold" where the gain had only fallen below the least worth a line. Now it reads again until every row is known, a filter in the window or a limited good that has sold out is no proof, and a
  price that fell has a sentence of its own. Old "not sold" notes in saved data are ignored, because nobody can tell which of them were wrong.
- At Vinasia in Darnassus the merchant window and the card contradicted each other: eight goods with Padded Bracers first in the window, Thin Cloth Bracers and "maybe 76s 46c" on the card. They were two
  calculations. The window sorted by profit and bought within the spending limits, the card kept the goods and the order planned on the way, by return for the money. Now `Merchant.offers` is the only list at an open
  merchant and the card reads it (`Merchant.shown`, `FarmTrip.shop`). What the run came for stays on it by the rule of Farm, and "maybe" is said only on the way.
- On 1 January the maintainer saw Selling say AH and the tooltip say Vendor for the same Holiday Spirits. `Trade.sellWay` is the one source: `Market.chainRoutes` lists its way even when lost deposits
  take all of the sale, and `Advisor.review` asks it too. So without a fresh price check the Advisor also keeps a resale a merchant would pay more for, as Selling does. `Season.resaleOver` ends the
  waiting for holiday goods on 31 December. `tests/test_one_way.py` holds the three together.
- The same day Farm, Vendors kept its old figures after a full scan. The plan was worked out again, but from quotes up to a minute old, and then passed for current until the next change. Every pass reads
  its prices anew now (23 ms in slices instead of 15), and rows are made again when the client loads a name, so "item:2521" turns into the name within a second or two. See `tests/test_farm_scan.py`.
- On the map of Teldrassil the maintainer could hardly see the copper: pale orange on brown. Ore is now blue (12D8FF) and herbs pink (FF4FC3), chosen on a picture of that map and on green, snowy, sandy and
  dark copies of it, and measured for colour-blind players. Green for herbs was tried and left, because it fades on forest maps. The dark rim is part of the picture (`Codex-mapmarks.tga`), so a dot is still
  one texture. The way between stops is a light line with a dark edge instead of violet. Merchants stand on the Farm map as squares with a bag (`FarmStock.onMap`, `FarmView.shops`).
- Later on 1 January, after looking at the Map page in the game, the maintainer asked for merchants on the game's own map too. Until then the card alone led to them. The map on M draws those of `FarmView.shops`,
  and its menu has **Merchants** as a choice of its own; the minimap still shows none. The same message asked for the wheel: the page's map is a clipping window over a sheet that grows
  (`UIFarmMap.lua`, `M.panel`), and a press that moves 5 pixels is a drag, not a click. **Your bags** left Farm, Everything: Selling posts what is in the bags (`Trade.toPostAll`) and
  Analytics, Overview counts it (`bagValue`), loot included.
- Farm was measured and made cheaper on 1 January, after the maintainer asked for it: `docs/audits/optimization-audit-2027-01-01.md` in the workspace has the figures, all offline, and what was left out.
  The dots remember what their textures have, so whoever changes a dot goes through `draw.dot`. Maps, ways and loops came out the same as before (T363).
- This build, with the zoom, the merchants on the map on M and the measured Farm, has been in WoW Forever since 1 January, 23:59, and in Retail since 2 January, for the maintainer to check (T360 to T363 and T367).
  Since 2 January both games also have the speed changes of `main` and its fix of Undercuts (T364 to T366).
- On 1 January the maintainer asked that the arrow does not lead into a wall, that it names the foot of a climb and the mouth of a cave, and that the map draws the way. `tools/walk` works out from the client's own
  files where one can walk. Rebuild after a map change, in this order: `python tools/walk/seeds.py <sources> <cache>` (the sources folder of `make_places.py`; start it in a folder above both), `node tools/walk/ground.mjs <game> wowf <cache>`,
  `node tools/walk/walk.mjs <cache>`, `node tools/walk/pack.mjs <cache> <game> wowf`, `stylua ForeverFlip/Data`, about a minute in all. Of the creatures of 2006, 94% in the Eastern Kingdoms and 93% in Kalimdor stand within 2 yards of a
  floor it found. Of 400 to 500 random pairs of places on each continent 97 to 99.6% have a way. Known gaps: some caves are cut off (Irontree Cavern, parts of Ironforge), then the arrow is straight; lifts, the tram and
  the portal of Teldrassil are written by hand in `links.mjs`; the loop's own lines stay straight; no way leads to another continent except by a ship or zeppelin of the same map.
- The same day a dot stood some 11 yards from a vein in a cave of Teldrassil. The recordings hold where the player stood, to a tenth of a percent, so the list cannot be more exact. A find of one's own now stands for the
  nearest listed place of the material within 30 yards (`FarmTrip.MOVED`).
- Farm stands second in the menu, under Deals, with a **NEW** plate and a tooltip that warns of mistakes, as the maintainer asked on 1 January. `new = true` in `UI.GROUPS` and in the tabs of Simple turns both on;
  take it out once Farm has been checked in the game. Simple keeps the order of its tabs.
- Runs can be deleted (`Farm.drop`, `Farm.undrop`), asked for the same day. There is no question before it, because **Undo** stands beside the button.
- WoW Forever has 907 merchants and 11,870 offers. Of these 9,776 have a window recording in forever-db or ForeverDB.
  Polestar and EG Link confirm 1,420 more. Three offers with conflicting reports of limited stock no longer count as endless.
  The list marks 11,193 offers, including goods with a limit. 891 of the 907 were met by players, all within 100 yards of the spot on the list. Retail: 428 merchants and 1,438 goods out of AllTheThings,
  1,079 of them also in TrinityCore's database at the same merchant; where both know the spot they agree within 20 yards for 349 of 358. Gear prices of Retail are worked out as the client does it
  (`tools/make_prices.py`) and fit 99% of 11,684 selling prices the addon had noted.
- VoidGather moved to [VoidLayer](https://github.com/bughatti/voidlayer). `tools/make_gather.py` verifies the pinned seed and reads the two sections separately.
  A Forever report needs an existing material and rank in the zone. Retail matches the wild object name and map in AllTheThings.
  Slayer's Rise also accepts a Voidstorm variant on the same world inside the parent bounds. It keeps its own coordinates and loops.
  The seed adds no spawn counts. Retail builds 20 loops from 436 places on 12 maps. Two ore places in Harandar are still short of a loop.
  The other 102 maps have area lists only. The planner reads those when local, visited, shared or supplied by another addon.
  The first Retail figure uses materials at three or more distinct stops combined. A measured rate can stand on its own.
  The three quality IDs share a material on maps. Planted herbs only count towards the loot total.
  The source folder needs `voidlayer.lua` plus Retail Spell and SpellName. Use `records` for these additions and `fetch` to refresh all sources,
  then run `forever` and `retail` and format the output with StyLua. Older expansion coordinates from TrinityCore remain outside the package.
- The current zone can offer Fishing or Skinning to a character with the profession before a first catch. The EG Link examples on Forever need 20 solo windows
  in that zone and five drops per item. A named target needs the same minimum for that creature and five locations within 120 yards.
  A fishing spot needs three people, 20 catches and at least five of the fish in Polestar. An older frame needs a matching EG group within 40 yards. Retail uses 11 fishing areas and four local lures. Only personal runs teach a yield for these goals.
  For 21 limited offers, at least two Forever builds agree on the maximum and one has two or more sources. The availability and timing remain unknown.
  T351 and T354 need WoW Forever, T352 and T355–T356 need Retail. T353 and T357–T358 need both clients separately.
- A question mark in the bundled list marks a nearby sighting from EG Link or WowAddons v43. It requires the same map, material and skill within 30 yards.
  There are 558 additional material matches, covering 519 places with no previous Forever report. The remaining 9,753 have Classic evidence alone.
  The Marefoil hint gives two broad areas based on the distribution of [Forever object traces](https://github.com/Questie/QuestieDB/blob/9a8195e45df58c30cd9b77a2e5f43131bc62e9a3/src/corrections/Forever/traces/foreverObjectTraces.lua#L3539).
  No source pins or routes from that list ship with Farm.
- Stock intervals use the latest seven explicit sold-out to in-stock observations in the same session, market, merchant and item.
  Three are needed for a median. A missing row, partial window or a gap outside one minute to six hours cannot supply a sample.
  The previous saved minimum is ignored. A listed interval starts at the first empty shelf. Another empty check past it suppresses the estimate.
- GatherMate2, GatherLite and Questie are read live (`Modules/FarmAddons.lua`), never copied into the package, the saved data, sharing or Sync. TSM and AllTheThings are not read: TSM adds
  nothing to the client's prices, and AllTheThings' goods are in the list already.
- The first figures of a zone are marked ~ and are careful on purpose. The player's own rate replaces them within an hour of farming.
- In the first 1 January lists, five sightings of rich thorium in Mount Hyjal were lost because a small vein nearby gave the same item. Three places were added and two now list both skills.
  The generator marks the nearest matching material and skill within 40 yards with a +. The 11,571 accepted positions match 7,756 of 18,028 places for at least one material. Where several objects have set chances, only the others
  split what remains. The estimates changed in 19 zones, including tin in the Wetlands from 11 to 19. These are estimates from the lists, not counts in the running game.
  `FarmTrip` uses the south-to-north order of each packed list to check finds and reports without opening every place on the continent. See `test_farm_data.py` and `test_farm_retail.py`.
- The 1 January Forever build uses EG Link observations across 14 live builds and Polestar's vendor confirmations. Run
  `python tools/make_places.py records <folder>` (started in a folder above `<folder>`, which it refuses otherwise) once for an older source folder, then `python tools/make_places.py forever <folder>` and format
  `PlacesForever.lua` and `TradersForever.lua` with StyLua. The WowAddons download changes nightly. Keep the checked v43 extract (wowaddons.json) in the source folder. The generator rejects a different digest. The pinned revisions are in `tools/make_forever.py` and `tools/make_gather.py`.
  Of the 79 checked gathering locks, two belong to starter herbs. Farm excludes 29 Cultivation objects and 16 other containers.
  EG Link adds 2,519 positions from openings, with the player and map positions checked against each other. Approaches alone do not count.
  The loops for linen, silk, mageweave and runecloth use 670 solo kills in the new zones. The sample sizes appear on the map.
  Of the flight records, 156 directions have at least three ordinary timings with matching stops and endpoints. The reverse trip stays separate.
  WoW Forever 1.60.1.71619 still needs T338 and T340–T343. Retail 12.1.7.71586 needs T339 and T344.
- Both clients use the same timing and value rules. `Farm.onSite` keeps travel, pauses and errands out of measured yield. `Farm.observed` indexes fishing and leather from the loot log.
  The two local goals never enter the channel or the weekly upload. The median time between personal finds lives only in the open session.
  Weekly totals need two runs and ten minutes. Sync publishes the median of at least three uploaders per market, map and goal.
  `R` is optional in FFM1. Roll out the aggregator before enabling uploads. The previous `farm` setting alone cannot enable `farmRates`.
  See `test_farm_forecast.py` and Sync's `test_farm_data.py`. T345–T349 remain open on both clients. T350 also needs Retail.
- What one player reports is shown and never counted. A second player or an own visit has to confirm it.
- Sharing is off until the player reads what is sent and agrees. Sync has a switch of its own, because its issues on GitHub are public and carry the GitHub name.
- The aggregator reads farm uploads only after Sync's code with `farm_data.py` is on its main branch. Until then uploads wait as open issues.
- The Advisor's Gathering page and its list of merchants moved into Farm. `db.limited` is not written any more and stays in the file for an older version.
- A review on the evening of 1 January found three mistakes, fixed with tests: the first page of Farm failed for a character who can gather nothing, a run after one material was never counted by
  other players, and a chest with ore or herbs in it was learned as a vein. Object numbers learned from a chest before that stay in `F.db.farm.objects`, because nothing in the file tells them from a vein.
- **Build route** on the Map page, asked for on 2 January: one button lays the player's own route through the zone by what Places shows (`FarmView.build`, `FarmTrip.through`). Only merchants with goods that
  pay are taken, each is visited once in a run (`run.asked`), and a route of merchants alone runs as `what = "shop"`. Installed in both games on 2 January at 13:04, not checked in the game (T374 to T377).
- The map and a merchant's window judged his goods by two rules, seen on 2 January at Landria in Darnassus: idle on the map, three goods in her window. One rule serves both since then (`FarmStock.judge`), each
  merchant has all of his goods on the map (`FarmPlan.stands`), and `tests/test_farm_same_goods.py` compares the two for every merchant of WoW Forever and Retail, for both sides, before and after a visit. Her Serrated Knife (287063) came with a hotfix after the list was made, so only
  an opened window tells of such goods. How many pieces he sells at once is remembered from his window too, for goods the list does not have.
  Installed in both games on 2 January at 14:09, not checked in the game (T386 to T389).
- A second review on 2 January went through Farm in the addon and in Sync. It found 23 mistakes, fixed with a test for each.
  Installed in both games on 2 January at 12:29, with a Sync built from the same sources. Not checked in the game (T370 to T373).
  - Runs, mailboxes, auction houses and merchants met are kept for the account. They now know whose they are: a run belongs to one character, the rest to one side, and a neutral auction house is not saved.
    Mailboxes and auction houses saved before have no side and are not used; the next visit saves them again.
  - The time by zone is counted in UTC hours (`farm.out.hours`). `farm.out.weeks` had the hours of each computer and is dropped. Nobody had shared any yet.
  - In Sync the lines of a refused or oversized upload wait for a later one, a failed `farm.txt` no longer holds up the prices, and the question names realm and faction. The aggregator reads uploads
    the new way once Sync's main branch is pushed.
- No migration was needed: `F.db.farm` and `F.db.stock` are new tables.
- The farm assistant on the site comes after the first version, as agreed.

## From TSM's changes since WoW Forever, 2 January, in the 0x40b2 beta

On 2 January the maintainer asked to compare every change of TradeSkillMaster since 4 November with Forever Flip, and then to fix and add what is worth it. The comparison is
`docs/research/tsm-changes-2027-01-02.md` in the workspace. TSM is all rights reserved: its changelog was read, nothing of its code or data was taken.

- Blue items up to item level 20 have no disenchant table (T378). The client keeps them in groups 335 to 338 of `ItemDisenchantLoot`, apart from 21 to 25, and Classic's shard is not confirmed for them. `site/destroy.py`
  has the same change in the working folder and is not deployed. The table can come back once the results of T378 are in.
- Stock, cooldowns and Farm's goods count the characters who sell at the same house (T382). Analytics still shows both factions, because those are results.
- Part-sold auctions (T379), quality ranks in letters (T380), the warband bank (T381), durations per client build (T193), the run card in combat (T383), the lock of the windows (T384). None of it is checked in the game.
- Left out on purpose: cancelling an undercut auction whose repost would fall under the floor. It loses the deposit, and Post does not put the item back below the floor. **Cancel auction** does it by hand.

## Quality ranks in Crafting on Retail, built 2 January, not released

The comparison with TSM left one real gap: on Retail every craft was counted with the cheapest materials and the price of rank 1. The maintainer asked to build it fully: each rank a recipe can
make, with concentration. How it works is in [how-it-works.md](how-it-works.md#crafting), the code is `Modules/CraftRanks.lua`.

- Concentration is never the default choice. It comes back slowly, so the list shows the gold a point adds and the player decides.
- **Gold a point** has the place of **Up to** on Retail, because the row has no room for a tenth column and Up to is a fixed share of Product.
- Left out: multicraft, resourcefulness and ingenuity, finishing and optional reagents, crafting orders, milling and prospecting, and enchants the game names no item for.
- The simulated client answers by the rules in Blizzard's own files. Installed in both games on 2 January at 19:13. Nothing was checked in Retail: T391 to T395.

## Buy first on Disenchant, built 2 January, not released

A player asked on CurseForge to buy several items in a row on Disenchant. The maintainer said yes. **Buy first**, **Stop** and the Buy next key now work there as on To vendor,
in Modern and Classic 3.5.

- Each click buys one auction. The game takes one gear auction per click, so there is no box for a quantity: the player stops when there is enough.
- Two faults of To vendor were fixed on the way: unchecked gear was left out of the run after a full scan, and the run could buy rows the profile's limits hide.
- Checked in the simulated client only. In the game: T396 and T397.

## After 0x40b, in the 0x40b2 beta

Four reports two players made on Discord on 31 December. The maintainer asked to check and fix all of them. Each was traced in the simulated client first.

- The sniper showed no resale or market reset deals until a full scan (T260). It judged items by the player's own scans alone, while a full scan also counts the
  site's sales and lists resets. With sales from the site only, the old sniper never listed the item, and a check by hand did. On a house without a saved
  scan its finds were never checked. What a full scan offers with no sale seen stays out of the sniper on purpose. Not checked in the game.
- Profit days changed at midnight UTC (T261). They follow the player's clock now, and migration 21 moves what the journal still holds. Price history stays on UTC
  days, because it is shared with other players and the site. Tested under six time zones. Not checked in the game.
- The Sniper button is grey away from the auction house and the card says Sniper on, not running (T292). The maintainer chose grey over a button that says it waits.
  Not checked in the game.
- The window opens away from the auction house (T262). The table headers came from a template the game loads with its auction house, so they use another one now.
  The Classic 3.5 look cannot do it, because its page is a part of the game's window. Not checked in the game.
- Full scans of other addons are read again (T263). The maintainer decided on 31 December that **Read other addons' full scans** is on for everyone, also after an
  update, which replaces the second half of the rule of 28 December: only a click starts a scan of ours, and one of another addon is now read too. With the
  switch off it only starts the countdown. Nothing is held back while the list is on its way. What's new of the next release has to name it. Not checked in the game.

- Analytics in the Modern and Warcraft looks had no profit by day (T264), a player's message on Discord of 31 December who came from Classic 3.5. The card When things
  sell adds the hours of all days together, so 7 and 30 days looked like Today. It now opens on days for those periods, with the hours behind a button. Days come from
  the daily totals and count merchant sales, as the Classic chart does. Hours count units sold at auction, as before. The pictures drawn for the check
  also showed sums left over in empty rows of Earned by item, which is fixed. Checked in pictures in English and Ukrainian. Not checked in the game.
  The bars are the day's profit or the units sold, chosen by the buttons Profit and Sold. For a day with sales dropped before the update,
  each of those counts as one unit and the bar is pale.
- Items and hours of Analytics for 7 and 30 days came from the journal alone and ran short once it was full (T264). `char.pastSales` now keeps each sale that leaves
  it for 30 days, one line of text a day (`Data.eachPastSale`). In the simulated client 4,031 sales in 30 days took 114 KB, and the period was worked out in 0.6 ms
  instead of 0.3 to 0.4, after 4 ms the first time. Days from before the update stay without items.

- A player could not share their scan (T359, Discord, 2 January 2027): "The scan is too large to share: receivers take at most 5000 parts". `Share.build` stopped
  at 4.8 million characters, the limit of a packed text, before it wrote the sections, which have no such limit. Sections are now written for a house of any size. The
  same message also came on a smaller house when nobody took the scan: the maintainer's own of 52,414 items needs 7,054 parts packed, so it has no text to fall back on. It now
  says that the scan was declined or that nobody answered. 0x37 and older cannot be sent such a house. Checked with simulated clients and the maintainer's saved
  house. The longest frame while a made-up house of 60,000 items is written was 12.6 ms there, and 10 ms for 44,000. Not checked in the game. T273 to T358 are taken by
  the branch `ff-farm`.

- Undercuts stopped with "attempt to concatenate a nil value" while a buy-out ran (T364), found on 2 January 2027 as two errors of 30 and 31 December in the maintainer's Retail
  save. `orderDetails` joined the texts of each tile, and the game gives nil for a tile without a note. The simulated client gave "", so the tests passed. The
  page is the same on Forever. 0x40b has the fault. Not checked in the game.
- The performance audit of 2 January 2027 (`docs/audits/performance-audit-2027-01-02.md` in the workspace) made the redraws of the Advisor's plan and My items a third faster
  and the work after a scan 8% shorter (T365). Results over a real save are the same. Left open there: the 90 to 390 ms frames of the December trace were not reproduced, so
  a new trace from the game is needed.
- Plan and My items price the bags over several frames (T366, `Modules/TradePrepare.lua`), because both stopped the game for one long frame with full bags. The longest frame of a
  redraw went from 47 to 8 ms and from 22 to 5 ms in the simulated client, and both pages showed the same texts as one pass over a real save. The first opening of Plan in a
  session still has a frame of 28 ms, because it also counts the other Advisor pages. Redraws after the player's own click work as before, in one frame. Not checked in
  the game. T360 to T363 and T367 are taken by `ff-farm`.

- A full scan took 56% of the processor time and 684 MB (T368), the maintainer's screenshot of 2 January 2027. Replayed outside the game with their save and a
  recorded list of 373,870 auctions. The help for the collector came after the other jobs of the frame, which left it no time, so it began about a minute late.
  It comes first now, also during the scan. The scan gets 0.6 of the game's own frame instead of 1.5 (`Engine.SCAN_SHARE`). The deals and records
  of the two versions were identical. Not checked in the game.

  | Replay at about the speed of the game | Before | Now |
  |---|---|---|
  | Most memory | 785 MB | 600 MB |
  | Time over 600 MB | 48 s | 0 s |
  | Frames a second while the deals are worked out | 48 | 74 |
  | Deals on screen, counted from the click | 89 s | 118 s |
  | All work of the scan and the two minutes after it | 21.3 s | 23.5 s |

  Analytics and Between houses were worked out again after every scan, opened or not. At the maintainer's word they now start when their page is opened after a
  scan (T369), which changes the rule of T204. In the same replay, run side by side, the work fell from 21.6 s to 16.2. The first rows of either page come after 14 to 16
  seconds at about 47 frames a second. The market lists would have taken 42 to 52 at the old pace, so an empty page gets the share the houses had (`Analytics.awaited`).
  The 250 rows of the market lists were the same as before. Of 299 trips 293 were: Est./day of a trip moves a few percent between two comparisons of the same data, also in the
  old version, and six stood at the limit of one sale a day. Why it moves was not looked into. All, Overview and the menu show no trips from before the scan.
  Merged by hand into the Farm build and installed in both games on 2 January 2027. Not checked in the game (T368, T369).

### From the study of nine auction videos

The maintainer approved the plan of 31 December (`docs/plans/ff-videos-plan-2026-12-31.md` in the workspace, outside this repository), and it was built the same day on the
branch `ff-videos-plan` of the addon, Sync and the site. Nothing of it was checked in the game, and the server was not updated.

- Buy says whether an open item is worth flipping, with the figures of Deals (T265, T266). `Deals.advise` runs the same evaluation and lists nothing.
- Check my list reads the lowest prices of the favorites and the shopping list, 100 items a request (T267). It is a lookup of `Shopping.lua`, so scans, Check all and the sniper wait for it.
- Turn essences in the Advisor, and the journal entry once they are turned (T268, T269). The cast is recognised by the item's own spell. Which events the client sends then
  was not recorded before building, so T268 decides whether the entry works. If the client reports another spell, nothing is booked and the cost stays where it was.
- Hour prices in the free pack (T270). They need a deploy of the site and a new Sync. Every released Sync refuses a public pack with hours, so a Sync has to ask for them.
- Who levels on a material, and a button that stars such materials (T271).
- Rare endings as review rows on Resale (T272). 125 of 224 lone auctions at half the others' price sold, which is just over the half the plan asked for.
- Not built: crates between houses. In the site's data none of the 30 crates was missing from the comparison.
- Speed was compared with the version before the branch on a made-up house with 2,600 deals. Scans, tooltips and memory are level. The Advisor's plan, Deals and the favorites on Buy were made cheaper
  (`tests/test_page_cost.py`). The times are from the simulated client, so how the pages feel in the game is not checked.
- Open: equal prices (T80) still have to be tried before `matchPrice` can become the default.

## In the 0x40 beta, not in a stable release

The maintainer asked for this beta on 30 December with the checks below still open.

- A review of the changes since 0x39 on 30 December found four faults of Retail gear saved without an item level, all from this beta's own change of keys (T254).
  A way chosen in 0x39, AH or Vendor, no longer counted, so Sell all could sell what was meant for the auction house. A removed rule left its offers in Deals, a hidden
  item stayed on the page until the next scan, and a rule typed by ID held for one level when the game loaded the item late. Each is fixed with a test. Not checked in the game.

- Quick scan spent over 3 minutes on checks (T247), after the maintainer's report of 30 December. One exact check takes 1.1 to 1.3 seconds from start to
  start in the saved trace of 22 December, of which the answer is 0.15 seconds and the rest the server's throttle, so only fewer checks make it
  shorter. It now checks the finds a page of Deals shows with the filters of now and leaves the rest as Quick. The sniper still checks everything it
  finds. How long a scan takes now is not measured in the game.
- Buying out an undercut took several presses of Buy out with the price in the status line (T248), the maintainer's report of 30 December. The panel now shows the
  order's figures and one button carries it on, with the step and the price on it. Checked in the simulated client and in pictures of both looks in English and
  Ukrainian. Not checked in the game: that the first click may ask a commodity's price right after Raise has cancelled, and how fast the server answers the steps.

- Post next stayed grey on Selling with a full list (T249), the maintainer's report of 30 December on Retail. The button took only stock bought through the
  addon, on both clients. It now goes on with the rest of For sale. Not checked in the game.
- The merchant page did not offer what the tooltip advised to sell to a vendor (T250), the same day. The item was soulbound, and Sell all leaves those out on
  purpose. The tooltip and the empty page now say why. Both clients. Not checked in the game.
- Buy on Retail listed gear without names and showed no quality tier (T251), the same day. Retail only. Not checked in the game.
- Buy out and Raise on Undercuts were grey on Retail (T252), the same day. One unfinished buy out held both buttons on every row, on both clients. A new
  choice now replaces a buy out that is not paid yet. Before, also unreleased, the open one kept its place. Not checked in the game.
- Retail prices from Sync and gear by item level (T253 to T256). The maintainer approved the design (`docs/design/retail-prices-2026-12-30.md` in the workspace) on 30 December
  and set 7 days for everyone and 30 for the site's owner account only. Written in all three repositories. A pack built by the site's code was read by Sync's
  check and by the addon in the simulated client. Open before it can be called supported:
  - The server runs it since 30 December. A pass takes 34 seconds and 147 MB for the goods of EU and US and 4 seconds more for a realm.
    Sync's check and the addon in the simulated client read the real Silvermoon pack. The past days are filled by about 4 January.
  - Blizzard's data names the bonus lists of gear and not its level. The site works the level out from six tables of the game, those of
    12.1.7.71586, and they are on the server since 30 December. Silvermoon's pack has 6,772 pieces of gear at 9,062 item levels. The lots of 6,223 of
    the realm's 15,412 items stay out, most of them from the zones of older expansions, whose level the tables do not give.
  - The levels were compared with a scan the Retail client had saved of the same houses. The first rules were wrong for older crafted and dungeon gear.
    With the fix 7,048 of 7,049 items by level agree.
  - Nothing was checked in the Retail client, above all that `itemKey.itemLevel` of a lot equals `C_Item.GetDetailedItemLevelInfo` of its link.
  - Left out by agreement: Retail pages on the site, and Levelling.
- **Keep settings** after an update was plain text and easy to miss (T257), a player's message on Discord of 29 December. It is a button called Keep previous
  settings, as the player suggested. Checked in pictures of both looks in English and Ukrainian. Not checked in the game.
- A history of shared scans (T258), from the same player. **Shared scans** in the Sync status keeps the last 12 in `F.db.shareLog`. It counts who asked for
  a scan, from the answers older versions already give. Whether it arrived whole would need a new message between players and was left out. Not checked in the game.
- The chat names the price of a sale (T259), a player's comment seen on 30 December. The game's notice brings the item's name and the auction's ID, so the price is
  the one the auction was listed at. The game's own line stays as it is, because the client writes it itself and changing its text could taint it.
  The line is on for everyone under the existing switch **Chat lines about my auctions**. Not checked in the game: whether the notice always has the
  ID, and whether it says how many units of a stack went.

## New in 0x39 since 0x39b4, in-game checks open

- Updating from 0x38 (T238), checked for the maintainer on 29 December with the code of `v3.8.0` in the simulated client: settings, journal, stock and
  prices stay, both versions exchange scans, and 0x38 opens the file again. Two things were missing. The player was not told that four
  switches are gone, and What's new left out the older betas. Both are fixed and not checked in the game.
- The tooltip's recommendation for soulbound items (T239), after a player's message on Discord of 29 December. A worn bind-on-equip piece has an auction
  price, so it could be sent to the auction house. The bag slot is asked too, because the game hides the lines in a fight in an instance. There a
  worn piece on the character can still be taken for a free one. Selling, Mail and the merchant's list never took bound items. Not checked in the game.
- A price check for several single auctions on Buy (T240), after a player's message on Discord of 29 December: a quantity of bags could not be totalled.
  The maintainer chose the total alone, with a note that it is not a purchase. Buying several with one click is impossible, because `PlaceBid` takes one
  auction and needs a click each time, on both clients. A run of purchases without Refresh between them was offered and not asked for. Not checked in the
  game.
- Three faults of Selling the maintainer showed on 29 December (T241, T242). 590 ore was refused and a smaller number went through: the page offered the count of
  the bags, and the post checks `GetAvailablePostCount` and moving stacks. Which of the two it was is not known, because the message did not say; it does
  now. The ore was suggested at 34c with the next seller at 1s 31c, because the usual price was still that of the lots just bought. The usual price itself is
  not worked out again after a purchase, only after the next scan. A selected vendor row showed the auction's Sale chance. Not checked in the game.
- A switch for the Auction mail window (T243), after a player's comment of 29 December who wanted fewer windows. The window in the player's screenshot was Simple
  mode's, which **Start in** already turns off. A block with a switch for every window was offered; the maintainer chose this one switch.
  **Forever Flip merchant window** does nothing in Classic 3.5, where nothing reads it. Not fixed. T243 is not checked in the game.
- An optimization check asked for by the maintainer on 29 December (T244). One redraw priced the same bag item up to three times, and one newly named gear
  ending threw away the estimates of the whole house. Prices, chances and page texts are the same as before on the maintainer's save. The figures, and what
  was looked at and left, are in `docs/audits/optimization-audit-2026-12-29.md` of the workspace. T244 is not checked in WoW Forever or in Retail.
- 18,960 gear entries the addon ignored in the maintainer's Retail save (T245). They were scanned in English on 21 December, and the client was in Russian by the
  login of 24 December. A login in English uses all of them. The addon made it worse: it dropped the ending numbers of the last scan at a change of language before
  it used them. `Data.adoptEndings` uses them first now, which on a copy of that save keeps 7,845 entries when their numbers are still waiting. That save has lost
  its numbers already, so its gear needs one full scan in Russian. Retail gear with an ending stays by name, because `Data/Suffixes.lua` holds WoW Forever's bonus
  IDs only. T245 is not checked in WoW Forever or in Retail.
- The 100% Sale chance of Smelt Bronze on Deals > Crafting, which the maintainer doubted on 29 December (T246). Its price, cost and profit were right: 2 bars at
  2s 7c less the cut, the deposit and 3s 57c of materials leave 32c. The chance was for 24 hours beside the deposit of 2, and it could reach 100%. Both are fixed, on
  Levelling too, which also set one unit's price before the cut against the materials of a craft and counted the same held cloth in two steps.
  In the hourly data of the house, 200 bars posted at the lowest price of the moment sold within 24 hours in about 97% of the last 20 days' hours and above cost in 95%.
  The profit counts the deposit as spent, though a sale returns it. The site has the same limit since 29 December (`f8fb53c`). T246 is not checked in WoW Forever or in Retail.

## New in 0x39b4

The maintainer asked for this beta on 29 December with the checks below still open.

- Sync for Linux as one file, `ForeverFlipSync-linux-x86_64`, asked for by the maintainer on 29 December. The release workflow builds it on
  Ubuntu 22.04 and starts the same file on the newest Ubuntu before anything is published. `ubuntu-22.04` is due to go from GitHub in April 2027.
  - Tried on Fedora 45 with a build made there, a separate home folder and a made-up GitHub: install, menu entry, icon, automatic update
    and restart, going back after two broken starts, uninstall, and the tray icon reaching the panel. A download from the real GitHub needs a second release with the Linux file.
  - The file CI built from Sync `deb27f3` was tried on Fedora 45 before the tag: its self-test, the install, the window with the desktop's font, and
    finding the game. Its older fontconfig prints warnings about Fedora's font settings in a terminal, and the text looks right.
  - Not tried: another distribution, GNOME, a screen with scaling, the start at login.
  - The site still says "Optional Sync for Windows" (`site/app.js`). 0x39 is the first stable release with the Linux file, so it can be changed now.
  - The updater of a copy that runs from the sources stays off. Its owner installs the packaged file once.
- Settings has no Sniper page (T235), asked for by the maintainer on 29 December. Kinds of items stands on Buying, because the switches hold for Deals
  too. The unit prices and the units on sale stand on Scanning. The saved keys are the same, and `settings:sniper` opens Scanning. Not checked in the game.
- The panel beside the profession window (T236), after a player's message on Discord of 29 December: it stands clear of the profession tabs of WoW
  Forever, can be dragged to either side, counts for the typed amount and can use the lowest price now. The game opens the profession window at
  the left edge of the screen, so there is room on its left only after the window was moved. Not checked in the game.
- Item tooltips in a fight in an instance (T237), from the same message. Values the game keeps secret still raised an error in five places: `GetItem`,
  the tooltip's data, its list of lines, one line and the tooltip's owner. Each is guarded now. They were found with made-up secret values,
  so which of them that player met is not known. Not checked in the game.

## New in 0x39b3

The maintainer asked for this beta on 29 December with the checks below still open.

- [#19](https://github.com/ErorNya/ForeverFlip/pull/19). A change to the sales formulas triggers one recount per house with saved raw scans.
  The final write took 415 ms on one save outside the game. A player recorded a 2,404 ms frame in the game. The write now shares the
  replay's 4 ms frame budget. A failed write restores the previous figures so the next login can try again.
- [#20](https://github.com/ErorNya/ForeverFlip/pull/20). The first tooltip for gear without measured sales could spend 62 ms
  estimating what share of disappearing auctions sold. The background pass now prepares it as it reads prices. An early tooltip
  and the hourly refresh use the same first 400 qualifying commodities. An older pass keeps a newer tooltip result.
- Fixes from a review of the whole project on 28 and 29 December. In the addon: a sale whose letter stays in the mailbox is booked
  once (`mailBooked`), Stop ends a sale to the merchant, Remove purchase works out the lost deposits again, and migration 20 no longer takes the
  asking price of a post for a loss. Sync, the site and Studio have their own fixes, listed in their changelogs and Studio's README.
  - The names of community price files change for realms with letters outside ASCII. The aggregator follows Sync's `main`. A Sync up to 0xAGb2 asks for
    the old name and would find no file for such a realm. On 29 December the data repository had no scan from one.
  - The VPS runs these fixes since 29 December: the site `8866bce` with this beta's `ffscan.py`, Studio `26d6b78` with the addon of `v3.9.0-beta.3`.
    What ran before is kept on the server.
- Fixes from the two outside audits of `76c1f7e` on 29 December: `output/full-audit-76c1f7e.bcc15y` and
  `output/deeper-audit-76c1f7e.LfE7zD` in the workspace. Every claim was run again with the audits' own scripts. The confirmed ones are fixed with
  tests: purchases without an answer, the limits at the click, trips, posting queues, letters of equal sales, buying back, crafts, Remove purchase,
  Today, the size of the saved file, late answers, imports and rounding. Four were left as they are:
  - AH-02, a purchase reported twice. The event carries no purchase ID and nothing shows that the client sends it twice.
  - SCAN-03, sales counted for rows without an item ID. The client's API documentation says the ID is always there, and a scan with more than 0.5%
    of such rows is not used.
  - PRICE-03, Sale chance steps by 0.09 points between a queue of 20,000 and 20,001. The switch to the faster formula is on purpose and shared with the site.
  - SHARE-01, a paused shared scan can live up to 60 seconds longer than 300. Nothing outdated is merged.

| Client | Checks still open on this build |
|---|---|
| WoW Forever | Recount, reload and rollback (#19). First tooltip and hourly refresh (#20, T138). Review fixes (T225 to T227). Audit fixes (T228 to T234). |
| Retail | Recount, reload and rollback (#19). First tooltip and hourly refresh (#20, T138). Review fixes (T225 to T227). Audit fixes (T228, T230 to T234). |

On a test profile, time the first recount, reload midway through the write and check saved sales and `/ff stats rollback`.
Time the first gear tooltip both during and after the background pass. Compare the estimate again after an hour without a scan.

## In 0x39 since its first betas, in-game checks open

The maintainer published the first beta on 26 December, the second on 28 December and the third on 29 December with the checks named below still open. The site runs the matching change
(`2f28b71`) since the same evening, so the maintainer's linked Sync gets the site's Est./day in the new format. The public Sync does not ask for it.

- Buy materials: an Auction / Merchant switch and a "?" with a map pin (the nearest seller of `Data/TradersForever.lua`;
  visited merchants in `F.db.sellers` stand before it). Not checked in the game: the pin and the map opening, the switch in both looks.
- Selling: a picked item fills in all units though the listing cap has room for fewer. Not checked in the game.
- Journal and profit follow materials into what was made of them (T173): used-up rows, one chain and one lot for a run of the same craft, enchants
  without a product, supplies bought in the game's own merchant window (T174). Not checked in the game. Two things are still not followed:
  materials mailed to a crafter on another character stay in the buyer's stock and cost the crafter nothing, and the site's private stock review
  gets no crafts, because Sync does not send them.
- The switches under Kinds of items (Settings, Buying) also hold for Deals (T175), after a player's comment that weapons and armor stayed in All.
  Not checked in the game.
- Full scans start only by a click, one of another addon only starts the countdown (it is read too since 31 December, T263), and
  **Send my scan to the community** replaces the kept scans (T210, T211). Asked for by the maintainer on 28 December. Not checked in the game. A scan now takes 8 to 11 MB
  more memory until the next scan or `/reload`, because any scan may be sent. `Raw.capture` seals it while reading.
- Merchant sales leave quest items and pieces of equipment sets (T213), and Cancel undercut and Answer next pass over kept and ignored items
  (T214). They came out of the workspace's
  `docs/research/forever-profiteer-lines-2026-12-28.md`. Not checked in the game.
- After the second beta: Sell to vendor left out stock bought for a merchant once deposits lost on the auction house were in its cost, while Selling said
  Vendor (T217, from the maintainer's screenshots of 28 December). Not checked in the game.
- The tooltip follows Best on Selling for items in the bags, and an open choice between the auction house and a merchant is named in the tooltip
  and at the merchant (T218). Sales rates name their price, and the sale modes say when the minimum decides (T219). Not checked in the game.
- Paid/each on Selling follows crafts and disenchants (T220), Crafting filters by profession and leaves out recipes on cooldown (T221), and Buy
  materials, the shopping list and the tooltip compare a merchant with the auction house (T222). The first came from the maintainer and the others
  from a player's comment, both on 28 December. The discount is read from prices at merchants, because sources disagree on what a
  rank of Bartering gives. Not checked in the game.
- Post stays grey for the whole price check of gear (T224). A player's recording of 28 December showed it red for one frame ten times in 19 seconds.
  Not checked in the game.
- An item bought back from a merchant returns to the stock at its old price, and its sale leaves the journal (T223). Not checked in the game. Units
  bought back before this change stay out of the stock, because the save cannot tell them from found ones.
- The minimum price no longer counts deposits already lost, after the maintainer's Silithid Chitin stood at 18s 8c in a market of 11s on 28 December.
  Schema 20 also corrects the lost deposits of stock sold in part before, or Paid/each showed 8s 10c for units bought at 9s 90c. Not checked in the game.
- Three optional rows of the same list, asked for by the maintainer on 28 December: sounds for an undercut and an unsold auction (T215), several names
  with ; in the search line of Buy and the last 8 searches (T216). The searches are in the Modern Buy tab only, because Classic uses the game's own.
  The 24 December plan had left the sound of an unsold auction out. Not checked in the game.
- Quick, Best and Patient each have an aim of their own (T212). On a copy of the maintainer's prices (2,632 items) Patient had a
  higher price for 22% of them and now has one for 37%. For 42% all three still agree, because nothing backs a higher price or the
  extra money would go into deposits. Not checked in the game.
- Post waits until a click will post (T165). Buy, Bid and Cancel keep their earlier rule, because a grey Buy cost players deals.
- Between houses shows its direction in the bottom bar with **Other direction** beside it (T166).
- The Modern My auctions bar keeps only **Cancel auction** and **Relist cheaper**, so its sums fit (T167). Classic keeps its buttons.
- Deals now shows one **Sale chance** for the quantity left to sell. Sorting, `chance>50` and Expected share
  the forecast. Resales use Best for price and duration after the purchase. Selling follows the selected
  mode or typed price, quantity and duration. Posts remember the time chosen for that listing. Wait
  uses the time left. Est./day above the usual price follows the item's own past.
- Sale chance after a change of profile (T197): on a copy of the maintainer's save, All Deals chosen after a scan on the saved profile left 4,139
  of 4,324 resales without one. Now 144 have none, and 105 after a new scan: the other 39 have over 300 lots,
  and the replay kept no books for them as the scan now does. Not checked in the game.
- Less proven is gone (T198), after the maintainer asked why a list sorted by profit started over halfway: Est./day, Qty and the money checks say it
  already. `Market.passes` keeps only the yes or no that listed resets and Buy next need.
- Every resale and reset of the maintainer's scan has a Sale chance now (T198): the 116 resales without one, 105 without the site's prices, take it
  from the source of Est./day. Not checked in the game.
- Fake prices (T199): over 3 times the usual, 30-day or paid price a lot sets no price. On All Deals the listed resale
  profit of the same scan went from about 65,000g to 20,059g and the resales from 4,198 to 4,006. An item whose only
  lots ever seen were dear still has that as its usual price. Not checked in the game.
- Filters for All became Filters for Deals (T201), as the maintainer asked: ready, limited data, Sale chance and cost hold on Resale, Market reset,
  Bids, To vendor, Between houses and Disenchant too, not on Crafting and Levelling. The Shopping list stays unfiltered. Between houses ignores
  "ready", or it could never start a trip. On Balanced (60%) Market reset lists far fewer resets, because its own Least sale chance is 10%. Not checked in the game.
- Offers expire (T202): Deals, Bids and All are cleared 3 minutes after the auction house closes (`clearDealsMinutes`), on exit and on a change of house, each
  with its own switch and all on by default. `Engine.offerTimers` keeps the closing time in `market.offersClosedAt`, so the character screen counts too. Placed
  bids, posting prices and the history stay. Not checked in the game, above all the exit: the game has to tell it from a change of character.
- Scans are sent only on a click (T203). `shareAuto` does nothing any more, and the realm channel offers a scan only after **Server**. A player who joins gets no
  scan by themselves from this version, only from 0x38 and older. Not checked in the game.
- The market report and Between houses are built when their page is opened after a full scan (T369), or by **Update from history**, and a quick scan updates the prices it confirmed (T204). They do not
  outlive a `/reload`. Not checked in the game.
- No timer checks deals (T205). `autoVerify` does nothing any more. The check of an old list (`Deals.quickCheck`) and the `auto` source of a search are gone
  since 28 December, because only tests still called them. Not checked in the game.
- In Selling Best takes the Sale chance over the duration it would post each price for (T206), where it compared all prices over 24 hours. Deals still
  compares over the longest listing. The tooltip of Best beside Duration lists the chance, deposit and expected loss of each duration. Not checked in the game.
- Memory and idle work at the auction house (T207): `docs/audits/memory-audit-2026-12-27.md` in the workspace has the figures. The item records are sealed a minute
  after a full scan with the house still open, the sale books keep daily prices as one string, and Simple mode's Buy list is not filtered every second.
  On the maintainer's save the addon held 158 MB 17 minutes after a scan, down from 281 MB, with the same offers. Not checked in the game.
- Texts use only signs of the game's Cyrillic font, so "•" and not "·" or "→"; `tests/test_ukrainian_letters.py` holds its character list. `nameOf` in
  `UI/UI.lua` gives saved gear its capitals, ending and quality colour, and the Classic tooltip has one line (T208). Not checked in the game.
- The live QA run of 28 December (272 checks in Forever, `tmp/wow-ah-qa` in the workspace) is worked off (T209): Buy keeps its live answer behind another tab, partial
  category counts have a +, the tooltip icon leaves the table clear, the Levelling and Crafting tabs count with the page, a hint does not cover its open list,
  the reserve of a levelling plan has a line and Settings shows the age of this house's scan. `tests/test_locale.py` now also reads texts chosen with `and`/`or`
  and those kept in tables of messages. The run's own reproduction passes. A marked developer copy (`bc055f7e`) is in the maintainer's Forever client since 28 December, with the
  files and saves from before in `ForeverFlip Back/before-optimized-build-20261228-111320`. Retail still has the older build. In Forever `/ff qa run all` passed
  its 31 checks (from `/ff qa results`, so without the build, client and counters of the export). The steps of T209 by hand are open.
- Optimization of 28 December: `docs/audits/optimization-audit-2026-12-28.md` in the workspace has the figures and what waits for a decision. A redraw takes 6 to 8% less
  and a full scan 6% less in the simulated client, with the same deals and the same saved file to the byte. Outside Deals the count of All (beside Deals in the
  menu, on the scan card and in the status line) is kept for up to about two seconds, as the maintainer chose: `UI.dealCount`. The developer copy
  `bc055f7e` has these changes. Not checked in the game.
- The Linux locks in the workspace's `setup/linux` name the versions the requirements ask for (Lupa 2.9, Pillow 13.0.0, certifi and truststore for Sync).
  Both environments were installed from them on 28 December, and Sync's 560 tests pass on Fedora with 9 skips.
- Listed now, by price scrolls in both looks (T200). The rows went from 18 to 16 to make room for the note about red prices. Not checked in the game.
- The [24-hour calibration](analytics-model.md#2-formulas) applies only to the tested EU Normal-Alliance
  purchase. A replay of 45 scans through the addon's Lua reproduced 4,869 forecasts. Among 4,402 cases with a
  known market outcome, the Brier score was 0.16482 for Sale chance and 0.19222 for the 0x38 forecast for one unit over 48 hours.
  These measure market demand. Personal sell-through still needs invoice checks.
- `Modules/DealChance.lua` provides `Deals.dealSaleChance` for deal rows and `Deals.saleChanceOf` for a
  proposed listing. The tests cover [reusing a forecast](../tests/test_sale_chance.py) and
  [selling the whole lot](../tests/test_stack_chances.py).
- Sync requests the FF3 `fr` record with `estimates=2`. [The 0x38 adapter](saved-data.md#profiles-and-prices-from-0x38)
  reads `fc`, translates settings and leaves older journal entries intact. The journal check uses only
  `saleChance` and `saleHours` for the whole posted quantity. Check both versions with T195 and T196.
- Reading 545 values through the deal forecast lookup in Lua 5.1 took 17.86 ms on the first pass and 0.49 ms
  on a repeat, medians of 31 runs before the 0x38 compatibility code was separated. These times exclude building the scan inputs, choosing prices
  and drawing the page. Test the first login, both layouts, filtering, listing times and frame times
  in both games (T168, T193, T194).
- The whole code was read on 25 December to see whether it needs rewriting. It does not. `Deals.lua`, `Trade.lua` and `UIDeals.lua` were split by
  subject, All got a module of its own, and Classic uses the rules of the Modern window for deals, Selling and tooltips (T169 to T172). The functions
  over 300 lines stay as they are and are split when a change touches them anyway.
- The findings of the optimisation audit of 25 December are implemented (T176 to T181): records packed for the save while the player is away from
  the auction house, remembered item kinds, background work under a frame limit, sorting by Sale chance in slices and Between houses by changed items.
  Measured on a copy of the maintainer's save outside the game. In the game nothing is measured yet: a DEV trace of a full scan, a walk away and a
  `/reload` should show `scan.waits`, `scan.waited`, `frame.limit`, `frame.gap`, `rest.done` and `houses.compare`. The gain of the remembered kinds is
  the least certain one, because the game's own time to name items differs from the simulated one.
- A chart opens on a longer period when the chosen one has fewer than two prices (T182). The maintainer saw an empty 24 H chart for Ornate Gauntlets
  of the Elder. Neither saved state on the PC has that record. With the site pack loaded the item has eight or nine hourly prices, so the screenshot was most likely
  taken with prices by day only. Not checked in the game.
- The panel beside the profession window has an **Always open** switch at its foot (T184), after a player's comment of 26 December that they
  found no way to turn it off. It is the saved `professionPanel`, which 0x38 has only under Settings, Tooltips. Not checked in the game.
- The points of the Big O and memory reviews are measured in the workspace's `docs/audits/optimization-audit-2026-12-25.md`. Three were worth a change:
  the levelling plan (T183), the gold chart and the records a shared scan kept after its text was written.
- Findings 1 to 4 of the workspace's `docs/audits/twelve-point-audit-2026-12-26.md` are fixed (T185 to T188): tooltips work out only the
  recipes of their item, Gathering prices a material once, the login waits for the item keys, and unrelated events no longer drop the caches. Tooltips,
  costs to make, material routes and Gathering rows were compared on a copy of the maintainer's save and are the same. Not checked in the game.
  Findings 5 and 6 were tried and left, the audit says why.
- From the engineering review of 26 December three things are in: the Deals filter asks for Sale chance and Est./day last (T189), the first Est./day after a
  login reads on from what the frames have begun (T190), and DEV traces count the wait of items before they are asked for and icons the game is late
  with (T191). On a copy of the maintainer's save filtering 300 deals for over 70% and more than five units went from 14 to 5 ms with the same rows in the same order, and the
  first Est./day two seconds after login from 127 to 21 ms. Before the frames have begun, about a second after login, it takes as long as before.
  Left as they are: a delay while typing (a letter costs 5 ms), `bulkResults` (356 deals in four groups), sort and forecast jobs (they already
  stop when the page, filter or house changes) and percentiles in the trace (each part over 50 ms is written down anyway). Request limits wait
  for `item.queue.visible.ms` from the game.
- The pauses in the maintainer's trace were read on 26 December. The longest ones at opening the auction house (594 ms) and at search
  results (300 ms) came from builds of 25 December. On the 26th it opened in 26 to 117 ms and no search result reached 50 ms, so nothing was
  changed there. Three long frames are DEV mode's own: the memory sample (132 ms), the count of items after an import (95 ms) and the one at logout.
  A `DealAll.step` of 96 ms did not come back in a replay of the half-hour refresh. For sale takes 16 to 29 ms a redraw in the game: the Patient
  price now reads only the median (T192), a tenth off the time and over a quarter off the memory. Keeping an item's daily sales for a redraw gave 7%
  with 40 stacks and nothing with 11, so it was left out.
- Of the review's other points: a click was drawn in 18 ms on average over 30 clicks, the longest 67 ms; one search of 12 was sent twice; events other than the
  logout took 12 s in the saved figures, against 1,630 s in frames. Some 680 random orders of trading, page, filter, sort and closing steps with late answers
  found no fault in the addon: the scans that came out short had lots the simulated house had already emptied. `test_action_order.py` and the recorded work counts already guard the rest.
- On 26 December the maintainer saw empty squares in place of item icons for about two minutes after a `/reload`. The addon had given each row its icon, and
  heavy timing runs were reading the same disk in those minutes. That is the likely cause and is not proven: `icon.late.ms` tells next time.
- The released 0x38 reads a save written by this build with the same prices, so going back is possible.
- After the release that holds the new files, `filesMissing` in `Core.lua` can be cut to the files added since that release.

## Released in 0x38, in-game checks open

The work chosen from the 23 December research is on `main` of all three repositories. The site's `main` is only on the
maintainer's PC, because that repository has no remote. The addon's and Sync's
part is in `v3.8.0-beta.1`. The site's part (`c3de506`) and its nginx limits have been live since 23 December. The community data job
runs Sync's `main`, so its new checks of trusted scans and of new accounts are in use without a release. The addon
was installed into the maintainer's WoW Forever on 23 December for the checks below. The changelogs list what players get.
The maintainer published the first beta on 23 December with T75 to T92 and T97 to T102 still open. The second, on 24 December, holds
everything below up to stage 1 of the improvement plan, with T103 to T115 and T119 to T121 open as well. Still to do:

1. Run those of the [in-game checks](testing.md) with a copy of the saved files, because the save format, sharing and
   the letter button cannot be proved outside the game. T75 comes first: it is about the saved file.
2. Run `/dump C_AuctionHouse.CalculateCommodityDeposit(ID, 1, 1)`, then with 2 and 3, on an item with a known vendor price.
3. Run `/dump select(4, GetBuildInfo())` in Retail and compare it with the TOC.
4. Done on 24 December: the collector's hourly pass ends by itself again. Its 72 snapshots take 18 minutes and the export 4 more, because
   the server's host holds back about half of the processor in that time (`sar -u`, steal), so the maintainer had the limit raised from 20
   to 40 minutes (`time-limit.conf` beside the collector's unit). The first pass after that took 23 minutes. The database's log had grown
   to 25 GB. Since `fe6397c` in `site/` it is emptied at the start and the end of each pass and reaches 2.3 GB between them.

Done on 23 December after the install, from the maintainer's report and a player's CurseForge comment:
auction mail past a refused letter, Check all for 100 offers with one search per gear item, quality colours on Buy and Auctions, the
merchant window's new layout, Sell junk, Alt-click to keep, and the game's close buttons in the Warcraft look (T93 to T96).

Written the same evening from the maintainer's eight points and not checked in the game yet (the changelog's Unreleased section, T103 to T106):
the setup before the window after an update too, the full scan's wait counted from every request the addon can see, **Only with a profit**
and the whole plan in Buy materials, merchant purchases by stacks without the stutter, the tooltip's frame beside other addons and at the
auction house, and Sale chance on Craft and Disenchant rows and for a lot under all others.

Written on 24 December and not checked in the game yet (T107): less work for each redraw and for the marks on the game's Buy tab, and
Settings, Data in the Classic look, which stopped with an error while an item was ignored. The same check of the whole code
is described in the workspace's `docs/audits/ai-slop-audit-2026-12-24.md`.
Written later that day after the workspace's `docs/audits/feature-audit-2026-12-24.md` and not checked in the game yet (T108): the quick
check of found deals no longer asks about gear, the Buy tab's marks rest while Forever Flip covers them, the lookup for an item's sale probability is kept for up to 10
minutes, and **Protect reserved stock** became Keep in bags at 0 (migration 16). Still waiting for the maintainer's word: `vendorMargin`,
a setting with a small loss, the two merges and the developer's slash commands.
Written the same day for [issue 18](https://github.com/ErorNya/ForeverFlip/issues/18) and not checked in the game yet (T109): crafted stock
goes by its item's name, so a sale by mail finds it, and `Trade.repairCrafts` corrects what each character saved before.
Written the same day and not checked in the Retail client yet (T110): on Retail a craft enters the stock from the table
`TRADE_SKILL_ITEM_CRAFTED_RESULT` carries, matched to the cast by the item made (`Crafting.settle`). Materials of a higher quality are booked
since the work after beta 2 (`Crafting.watchCrafts`, T123).
Written the same day from the workspace's `docs/research/competitors-2026-12-24.md` and not checked in the game yet (T120): deals stop at
the units of a unique item the player can still carry (`Trade.carryRoom`), and To vendor suggests one unit of a stack no merchant has
paid for (`Deals.testBuy`, Shift-click on Buy).
Written the same day from the same document and not checked in the game yet (T121): the chance of a loss on disenchant deals
(`Disenchant.lossChance`) and its limit, **Disenchant risk**. The amounts are those of Warcraft Wiki and WoW Professions. Your own
results count by amount from now on (`deSeen[band].got`), so T116 of the improvement plan also tells whether the table is right.
Stages 2 to 4 of the same plan are written after `v3.8.0-beta.2` and not checked in the game yet (T116, T117, T122 to T138):
- Data: Cooking and Mining, trainers' prices, one crystal for epics above 60, results near a Salvager apart, Retail crafts by quality.
- Help on the pages: cost to make, the money of My auctions, the mail's end, the shopping list and Disenchant at a merchant, craft
  only what sells, a search in Settings.
- Features: sniper limits, cooldowns, To learn, the profession panel, keep in stock, gold over time, the other house's auctions, Remove purchase.
- From the maintainer's report of 24 December: a key that allows or forbids selling an item, also at the auction house (T134), and less
  CPU and memory (T135). On a copy of the maintainer's save the quick scan's work went from 5.7 to 1.9 seconds, because a gear row
  was judged against every known ending, and the memory held after a full scan from 195 to 159 MB. The deals of the full scan
  stayed the same. What is still held there: 28 MB of the scan's cheapest lots for five minutes, and a second, rounded copy of the packed history for the save, about 12 MB.
- Sales, Est./day, the 0x38 probability estimates and the deals of a scan were checked against ten days of Blizzard's data for EU Normal, Alliance, and corrected in the addon and the site (T136).
  The numbers are in `docs/audits/2026-12-24-sales-and-deals-audit.md` in the workspace. The site has the new rules
  since 24 December, 18:52 server time, and `site/recount.py` counts its history since 18 December again. In the game it is not checked yet.
- The checks built into the search for deals are settings (`Market.CHECKS`, Settings → Deal checks, migration 18), because the maintainer asked
  for every hidden one to be visible. Eight are exclusive (`Rules.EXCLUSIVE`): every profile turns them on. On the 24 December scan with 10 gold, before the profiles were rebuilt on 25 December, Balanced
  lists the same 776 items as before, Opportunity 1,342 instead of 1,123, All Deals 3,961 instead of 2,057, Capital guard 253 instead of 331 and
  Vendor hunter 400 instead of 444. All Deals would also list about 3,000 resets that lose gold on average, so that check stays on there. T137 is open.
- From a player's report of 24 December about frame drops on 0x37, also away from the auction house (T138): a tooltip no longer reads the whole
  price history (`Data.keysOf`, `Deals.readCellsAhead`), and the count of All renews its answers between redraws (`DealAll.step`). Measured only
  on copies of two saves outside the game. The player has not confirmed yet that the tooltips are the cause away from the auction house. The first count
  after a full scan still works out every deal at once, about 60 ms for 3,150 of them.

From a player's reports of 25 December on 0x38b2, not checked in the game yet (T149 to T151):
- The 180 to 250 ms frames on My items and Deals, and over soulbound gear in the bags, are the two causes of T138, fixed on `main` after that beta.
  On copies of three saves outside the game 0x38b2 takes 72 to 246 ms for such a redraw of My items and about 100 ms for the tooltip.
  The current code takes 7 to 30 ms and under 2 ms.
- The player's 2 MB scan hung the game at Ctrl+V: `UI.common.collectPaste` now collects the letters of a box that has no room for text, as TradeSkillMaster and
  Platynator do. `Share.import` then checks the header at once and `Share.work` merges by slices, with the same result as in one go.
- The text they shared lacked the `|t` before the scan time, because the game's edit box takes it for a code. `Share.exportText` doubles each `|`, and
  `Share.import` puts a lost `|t` back.
- A scan of that house took an hour to send. FF5 (`ShareSections.lua`) makes it 1,275 messages instead of 3,517, 21 minutes at one a second and
  8.5 by whisper. Tested with simulated clients, among them the released 3.7.0 and 3.8.0-beta.2. T151 needs two game clients.
  `/ff client` proved the rest on 25 December in the maintainer's client (T152, 1.60.1 build 71619): 30 whispers of all bytes from 1 to 255 came
  back unchanged in 9.4 s, the game did not slow them down, and an answer reaches the sender of the message. Inside a dungeon it was not tried.

From the comparison with large addons on 25 December (`docs/research/engineering-techniques-2026-12-25.md` in the workspace), written and
not checked in the game (T160):
- Login and each auction house visit run every step on its own (`step` in `Core.lua`), so one error stops no other step.
- The packing of the price history is `Core/History.lua`, because `Data.lua` had 183 of Lua's 200 locals. A running game has to be
  restarted once for the new file.
- `devflow check` and CI run luacheck (`.luacheckrc`).

From a test report of 25 December on the local 3.8.0 (FF-01 to FF-07, AH-01 to AH-03), all fixed with a test each, not checked in the game (T153 to T156):
- The counts of the Deals menu are renewed after a scan on every page of the group (`UI.recountChips`).
- Lots of gear keep their link, and a row without one shows its version by `GameTooltip:SetItemKey` (`AH.versionOf`).
- The Journal removes a purchase only as the question named it, the year card keeps January apart when the journal is full (`Season.dropped`), and
  Advisor counts for posting only what the limits let go.
- The jump from 24 to 10 available on Buy was not reproduced as reported. Two ways to it were found and closed: rows of the last scan under a live search,
  and the old count after Back.
- Requests for a scan as text share one wait and get the newest form one of them reads (`S.textFor`).
- The number a recipe had on Buy instead of its name is explained below (T158).

From the check of an update from 0x37 and of every setting on 25 December, fixed and not checked in the game yet (T161 to T164):
- Migration 19 moves an untouched Opportunity, Capital guard or Vendor hunter of 0x37 to the numbers of now (`Rules.renewProfile`).
- Every key and the compartment button repeat the restart notice while the game runs without the new files (`Engine.restartFirst`).
- Retail 12.1.7 has `Enum.ForeverExperiencePreset`, so the addon kept a house per faction there. `Compat.isRetail` goes by the interface number,
  and `Data.joinSides` joins what was saved. A real Retail save kept all of its 32,612 items, and Sync's check accepts its two scans under the new name.
  Joining two full houses took 0.7 s at the first login on a PC.
- Market reset uses **Least sale chance**, and since T201 **Minimum sale chance** as well. The reset threshold and `resetNeedsGain` used to ignore estimated probabilities.
  Both use the displayed `saleChance`, and `Deals.guessResets` checks again once the estimates are ready. On the maintainer's scan the list
  went from 113 to 69 on Capital guard, 153 to 106 on Balanced, 176 to 117 on Opportunity, 136 to 90 on Vendor hunter and 950 to 866 on All Deals.
  All Deals keeps old rows until its next full scan and then lists about 444.
- All 136 settings were frozen or switched one by one. Besides those checks, Minimum sale chance missed Between houses in All, and References missed the
  trend lines of the Modern tooltip. `tests/test_settings_effect.py` covers the settings no test had.

From the maintainer's second check of the local 3.8.0 on 25 December, fixed and not checked in the game yet (T157 to T159):
- Vendor hunter listed no vendor deal where All Deals listed three. Each earned 1c a unit and the profile asked for 5c. It now has no vendor limits and keeps 100 lots.
- The scan leaves no vendor offer out. Every one of its 24,102 items (195,620 auctions, 08:07) had a known vendor price or none at all: four stood below it, one of them
  Blinding Powder, which no merchant buys, 709 exactly at it and 1,234 up to 2% above. The site's hourly data of 08:14 has two such items, 1c to 2c below.
  14 of the 122 bids of that scan were below what a merchant pays.
- **Listed now, by price** takes the lots saved with the item's history (`Trade.lotsSeen`). A scan saves the oldest 300 lots of an item, so for 31 of the 24,102 items the
  cheapest is missing there. While the scan is in memory its cheapest lots are shown instead. After `/reload` such a list can start a little above the card's cheapest price.
- Rows of Buy were named once, when the answer came. `UIHouseBuy.setTitle` names them again when the item has loaded.

From the maintainer's check of the local 3.8.0 on 25 December, written and not checked in the game yet (T145 to T148):
- Alt + Left-click also works at the auction house and a mailbox, unless a loaded addon uses it there, and on our own rows.
- Shortcuts takes the mouse, the wheel and a gamepad, shows the held modifiers and says when the game refuses a binding.
- The five profiles are one table (`PROFILES` in `Core/Data.lua`) in which each names every setting of Profile, Buying, Deal checks and Selling,
  and Lots kept. `tests/test_profiles.py` holds that. Capital guard and Vendor hunter listed nothing in All because of `allReadyOnly`, `allHideWeak` and
  a Minimum sale chance above 60%. On the maintainer's scan of 24 December, 18:02, with 1,000 gold, All now lists 1,191 deals on Balanced, 1,767 on Opportunity,
  3,185 on All Deals, 713 on Capital guard and 1,000 on Vendor hunter, all before its vendor limits went.
- Buy has the game's detail column (`AH.browseDetail`, `EXTRA_BROWSE_INFO_RECEIVED`).

Not done of that plan: 2.5 (perks) waits for T118. 2.7 was undone:
leaving out every lot followed by one of the same size threw away most real sales (`docs/audits/2026-12-24-sales-and-deals-audit.md` in the workspace).
Remove purchase was tried on every purchase of copies of both saved files on the maintainer's PC: stock, lots, days and money add up in all ten.

The published `ForeverFlipSync.exe` of beta 2 was checked on VirusTotal on 24 December: 5 of 70 scanners name it, Microsoft among them
(`Trojan:Win32/Wacatac.B!ml`), and the download link has none of 93. It is the file CI built, and between the betas Sync's code changed only
in the version and one part of its window. That points to a false alarm about an unsigned program, but does not prove one. The maintainer can send the file to
Microsoft as [CONTRIBUTING](../CONTRIBUTING.md) describes.
The ten fixes of stage 1 of `docs/plans/ff-improvement-plan-2026-12-24.md` are written and not checked in the game yet (T111 to T115,
T119): the goblin auctioneers' house, thousands commas in prices, the game's auction notices, a deposit over the purse, full
bags on Disenchant, limited goods at a merchant (migration 17), cooldown recipes and the materials of build 71619 in Levelling,
closed lockboxes, and an answer that comes after the next purchase was sent. The site has had the same recipes
and cooldowns since 24 December (`b5a0ef6`), in its guides, Crafting and the shopping list. A new `RecipeBook.lua` goes to the server
together with the site's `recipe_labels.json`.
A trace of the maintainer's game from that morning shows two logouts of 4.2 and 5.4 seconds, most of it packing the history. That
code was left as it is, because it writes the player's history. If the wait bothers players, set `Data.PACK_SAVE` to false.

Installed the same day and not checked in the game yet: only Buy buys at a merchant, the filter of what
the player can buy, Ctrl-click to preview, Sell junk in the foot, and the tooltip lines about Alt-click (T98). Also there: the
scan read while it arrives (T99), charts laid over each other (T100), the deal's figures as a table (T101)
and clearing stock you no longer have from By item (T102).

## Winter, 25 December to 4 January, not released

On `main` of the addon and Sync since 25 December. Players get it only from a release made before 4 January.

- `Modules/Season.lua` holds the dates and the goods. The four goods are those nobody traded on 8 and 9 December, before the event. Small Egg and
  Snowball sell all year, so they are left out.
- The resale hold starts on 31 December, two days before the event ends. This date is independent of the listing time.
- The 2026 card works for 2026 only. The first release came out in November 2026, so the 60 days of daily records hold that whole year. A card for
  2027 needs totals kept by year from January 2027 on.
- The data-broker icon named `Media/LogoMini`, a picture taken out of the addon earlier. It now uses the coin.
- The New Year line and the card count the same records, so the line is silent when the realm's characters made no profit.
- In-game checks: T139 to T143.

## The 0x36 release record

The [release workflow](https://github.com/ErorNya/ForeverFlip/actions/runs/50532536185) completed
successfully. It built the public Sync helper, verified its frozen runtime and published the
release with two assets. The [addon CI run](https://github.com/ErorNya/ForeverFlip/actions/runs/50532528700)
passed on Windows and Linux. The [matching Sync CI run](https://github.com/ErorNya/ForeverFlipSync/actions/runs/50532350049)
also passed on both systems.

The published ZIP has SHA-256 `168d3c005cb89c143cc9a751336db3211e3b26a43bc8f9e91e33c57a7132b634`.
The public Sync EXE has SHA-256 `18069ee39cf1c94455bd510cca21ac53b452fa9ef64c909f2e1d23580378ab07`.
The EXE is unsigned by the approved one-time exception. Its packaged self-test reports
`edition=public`, `site_history_days=7` and `site_account=false`.

The [release verification record](release-3.6.0.md) contains the catalog results, Discord result,
backup location and the remaining live-client checks.

## Post-release integration checks

The working copies implement A1–A7 and C1–C4. The live client checks remain the only release
verification area that was not run on the real auction house.
Use the [in-game checklist](testing.md) with a fresh start of the updated Forever client.

| Area | Evidence and remaining checks |
|---|---|
| A1 | [Sales calibration](how-it-works.md#sales-calibration-on-14-december-2026) compares historical hourly data, the official pack and confirmed invoices. One resolved post is insufficient to adjust Est./day or Sale chance. |
| A2–A4 | `test_auctionator.py` and `test_bid_seller_identity.py` cover local prices, seller exclusions and reviewed imports. Check faction keys, mixed sellers and neutral houses in game. |
| A5–A7 | `test_realm_tools.py` checks both character scopes, row totals and the broker. Confirm the display in Titan Panel or ElvUI. |
| C1–C2 | In the site checkout, `test_reports.py` exercises the private Sync path and deliveries to a local outbox. Upgrade the account service and worker before Sync, following `site/DEPLOYMENT.md`. |
| C3–C4 | The site tests Discord sign-in with a simulated provider. Public guides cover six professions on three houses. Missing fees or prices leave a labelled subtotal. |

Community price summaries still flow through the data repository. Only the maintainer build
can send private journal entries and opted-in listings to the account service. Auctionator and TSM stay local.

The [scan audit](scan-optimization-audit.md) records the changes to full scans, recovery,
lookup costs and Check all. Your own scans, shared scans and the site have separate histories.
FF3 keeps the daily records and supports optional forecasts (`fc`), hourly sales (`sh`) and
hour-of-day price profiles (`hp`) in the linked pack. Public packs have no hourly section.

## UI rebuild, released in 0x37

[The specification](ui-full-rebuild-spec.md) and its [preview](assets/Forever-Flip-Preview.html) are implemented
on `main`: the main window with every page, Simple mode, the merchant window, the setup window,
the launcher and all pop-up windows, in Modern and Warcraft. Where the two differ, the preview decides.
Studio's QA compares the drawn pages with the preview. No check ran in the client.

What differs from the preview on purpose:

- The window is 1180 by 748 px, as the preview draws it. The specification says 787 px high.
- Names of items keep the game's quality colours, and the Warcraft look uses the game's own art and fonts.
- Actions the preview does not show (Ignore item, Ignore seller, Relist cheaper, Refresh) stay
  behind **…**. Posting in Simple mode keeps its price, quantity and duration.
- Expected is in the hover of Profit under the table. Levelling has a **From** field, because the plan starts at
  the character's skill.
- Settings words say what the addon does where the preview's text promised something else.
- Deals does not choose a row to buy by itself; the panel shows the first row until the player picks one.

The maintainer tried the build in the client on 22 December 2026 and chose against the preview in four places:

- The deal notice keeps its earlier strip, with **Open Buy** and a **Hide** that counts down.
- The Buy page is the earlier one, in `UI/UIHouseBuy.lua`.
- Classic 3.5 is offered again, with the new settings pages.
- The menu and the tabs show their counts.

After a second round in the client on 23 December 2026 the maintainer removed the old forecast check and asked for a shopping list in
Classic like the Modern one, a freely placed notice (**Manual**), the vanilla category clicks on Buy and a new order of
the bar on Selling. Sellers, Review list, From Auctionator and Drafts stay Modern only.

A post beyond the selling limits is no longer refused: the button reads **Approve once** and names the limit.

Still to do in the client, after a full restart: buy, post, cancel, relist and bid once each on Forever and
Retail; both looks at 70%, 100% and 130% with and without Pixel Perfect; the fonts of the languages listed below.

## Settings redesign, released in 0x37

[The specification](settings-ui-implementation-spec.md) is implemented in the working copy for Modern and
Classic. The offline tests pass. The maintainer has the build installed and looked at Buying and All in
the client; the manual checklist is still open.

Decided with the maintainer on 22 December 2026:

- One number is saved with its unit. 50g stays 50g when the wallet grows. A limit per item starts empty in
  the other unit.
- The profiles use the values of the design preview. **Why these values** marks what is assumed.
- Units per post caps one post; the rest goes with the next click.
- New installs and **Reset settings** start on Balanced. Existing players keep their numbers.
- All has seven strategies. Crafting and Levelling remain dedicated pages and are not All filters.

Every setting was run alone over the maintainer's own scan of 27,622 items, from All Deals, in both
units. The preview's **Vendor hunter** listed no vendor offer there: its 10% price margin alone left none
of the 468 that All Deals finds, and so did its 10s minimum per deal. The maintainer chose Opportunity's
vendor limits for it instead (no margin, 5c per unit, 5c per deal, 0% return), which list 59.

Still to do:

- Run the manual checklist at the end of the specification in the client, on Forever and Retail, in
  English and Ukrainian, at 70%, 100% and 130%.
- Check the bundled fonts in German, French, Spanish, Portuguese, Italian, Korean and Chinese clients.
- Compare the profile values with confirmed sales before calling any of them measured.

## Performance work, released in 0x37

The audit of 23 December 2026 (`docs/audits/performance-audit-2026-12-23.md` in the workspace) is implemented in the working
copy, and its first section lists what was done and what was not. The offline tests pass.

- The maintainer confirmed T58 to T60 of the [checklist](testing.md) in the client before the release. They cover the login
  import, the frame rate and the logout, which writes the player's whole history. No figures were recorded.
- After the audit the import of a new hour went from 7.8 to 4.4 seconds of work, takes a tenth of the frame away from the
  auction house, and compresses every record when it ends (`Engine.restPass`). Old and new code gave the same 66,188 records
  from two real packs in a row and the same saved file. The estimate for the import was 2 to 3 seconds.
- Compressed records cost about 0.8 seconds of extra work over the first 15 seconds at the auction house, and up to a second at
  logout, both in the simulator. If either shows in the game, let `restPass` wait a few minutes first.
- The hourly file itself is the next step for the import: the site could send only what changed. That needs a deploy.
- The background share is a quarter of the frame, and 1.5 of the game's own frame while a full scan is read (0.6 before
  23 December). Since 2 January 2027 a scan gets 0.6 again (`Engine.SCAN_SHARE`, T368). To see the deals sooner at a lower frame rate, raise it.
- A player reported a drop from 160 to 65 frames a second. The old 12 ms limit fits that, but there is no trace from
  that player. Ask for `/ff trace cpu` after the update.

## Lua techniques, not released

The note `docs/research/lua-techniques-2026-12-23.md` in the workspace is implemented in the working copy, and its first
section lists what was done and what was not. The offline tests pass. Nothing of it has run in the game.

- Item history is read on first use and saved in `hz3`, compressed where the client can. Old and new code gave the same
  42,180 and 66,657 records and the same deals from two real saves. Going back to 0x37 and forward again lost nothing.

  | Outside the game | 53.7 MB save, 0x37 | now | 108.3 MB save, 0x37 | now |
  |---|---|---|---|---|
  | Login | 511 ms | 36 ms | 742 ms | 66 ms |
  | First logout, which rewrites everything | 642 ms | 1,345 ms | 984 ms | 1,980 ms |
  | Later logouts | the same | 644 ms | the same | 1,158 ms |
  | File after it | about as before | 24.8 MB | about as before | 55.3 MB |

- The compression times are Python's zlib. `/ff client` measures the game's own. If a logout is too slow there, set
  `Data.PACK_SAVE` to false: the history is then saved as text and compressed strings are still read.
- Walks over a whole house cost more while its records are unread: the scans and sales of 49,596 items took 1.2 to 1.5
  seconds instead of 0.5. The pages do this in slices. The first Est./day of a session is worked out in one frame and
  took 150 to 180 ms instead of 100 with the same save.
- T75 to T79 of the [checklist](testing.md) cover this in the game. Run T75 before a release, because it is about the
  player's history.
- `C_Intl` is not used. The addon's own letter table does the same for search on every client.

## Scan speed, not released

Searched on 23 December 2026 for newer ways to scan and check: the game's API documentation (Forever 1.60.1 and 1.60.2,
Retail 12.1.7) and the code of about ten other auction addons. The offline tests pass. Nothing of it has run in the game.

- The item records are packed after the deals are shown (`packLoose` in `Scan.lua`), and the evaluation gets the same time
  a frame as the reading. Replaying two real scans of 338,000 auctions at 60 frames a second, the evaluation took 5.6 seconds
  instead of 10.8. The deals, the reviews and all 33,147 item records were identical, also after a logout halfway.
- A reload right after the scan, before the packing ends, takes longer: 1.8 seconds instead of 0.5 in the same test. The arrow
  that saves the scan waits for it, a typed `/reload` does not.
- The rows are read while they arrive, a list that holds its last part is watched for 2 seconds instead of 5, and the scan
  gets 60% of the frame instead of 38%. Replaying the same two scans at about the speed of the game (8 ms a frame), the deals
  came after 62 seconds instead of 123, counted from the call. With one clock the old and the new code gave the same 704 deals,
  counts, raw rows and history.
- Nobody has proved that the client keeps the order of a growing list. The addon marks one row in 512 and reads everything
  again if one moved. `/ff trace` then says `scan.moved`. If that line comes with every scan, the early reading is of no use.
- T97 and T99 of the [checklist](testing.md) cover it in the game.

What was looked at and does not help, so nobody has to look again:

- No client has a new call for scanning. `ReplicateItems` stays at one answer per 15 minutes for an account.
- Exact searches: the game is ready again about 0.63 seconds after each one (trace of 22 December, 36 items in 25.5 seconds),
  and the addon sends the next in the first frame after that. Only fewer searches make Check all shorter.
- Browsing while the full scan waits for its answer keeps the answer away. TradePost 0.2.24 moved its own browse pass back for
  the same reason.
- The checksum for Sync takes about 6% of the reading time, so moving it out was not worth the code.

## Formulas, not released

The thirteen changes of `docs/research/formulas-clean-2026-12-23.md` and the merged calculations are on `main` of the addon
and the site. `formulas-evidence-2026-12-23.md` beside it says how each was measured and what came out. All
offline tests pass. Nothing of it has run in the game.

- The 23 December comparison used one unit and 48 hours. In that test the average forecast rose
  from 25% to 70% for commodities in one house where 72% sold. The [current model](analytics-model.md#2-formulas)
  takes the full quantity and the listing time, so that comparison cannot predict how many deals pass the filters.
- Gear is the least certain part. Blizzard's data shows no partial sales for it, only lots that left early. T90 compares it with own posts.
- Without a purchase seen at the price, the local base forecast is capped at 50%.
- `site/forecasts.py`, `site/destroy.py` and `site/engine.py` hold copies of the same formulas. Change both sides together:
  `test_forecasts.py` compares them with the addon's Lua.

## From the research findings, not released

The Decision section of `docs/research/all-findings-2026-12-23.md` in the workspace lists what was taken and why. On
`main`, tested offline only:

- A failing `Engine.listen` listener is reported and the others still hear the event.
- Setting `matchPrice`, off by default. T80 checks which of two equal prices sells first.
- `release.json`, project IDs in the TOC, the packager at a fixed commit, `/ff bug` in the bug form.
- Sync: `sync_log.py`, flushed settings with a copy, recovery of an interrupted addon update, a start check of a new Sync
  before it replaces the running one. CI also tries Sync on Python 3.14, without failing the run. There it stops at
  `Missing terms for the installed Tcl version.`, so that licence text has to come before the build moves to 3.14.

These wait for a number or an answer from the game:

- `/dump select(4, GetBuildInfo())` in Retail, which is not installed here. The TOC names 120105 and 120107.

Answered on 23 December 2026 from data on this PC, so nobody has to look again:

- The deposit of WoW Forever, from the maintainer's own posts: 5%, 20% and 60% of the vendor price, at least 1 copper.
- A full scan is not short. Five scans of 8 and 9 December held 95 to 101% of the commodity units that Blizzard's hourly
  data gives for the same house and hour, so no browse pass is needed. About 1,200 items with 20 units or more were
  compared; 30 to 54 of them were missing from a scan.
- A purchase reported as failed is watched like one without an answer (`Trade.onCommodityFailed`). If the money is
  already gone it is kept as unknown, and its mail settles it, so it cannot be booked twice.
- A Mining Pick gets into Sell to vendor when it trades for about its vendor price (simulated client). One of each tool in
  `AH.TOOLS` now stays (`Trade.keepsTool`).
- What an item cost stays with the character who bought it when it is mailed to another one. Moving it needs a new kind
  of journal entry that the recount and the site read too, and a letter that comes back would have to undo it.

## Fixes from the full QA, released in 0x37

The QA of 23 December 2026 left two findings that only the game can confirm: T62 (a check without an answer next to a
cheaper auction) and T63 (the Auto button on the game's Sell form) in the [checklist](testing.md).

- The Buy page's Filter keeps each change by itself, without Apply and Reset, and the rows a quantity buys from are lit as
  on the game's own tab. T64 and T65 cover both in the game.
- Rows of Between houses under All name an item as soon as the game loads it, and the journal shows a character with the
  surname. T66 and T67 cover them.
- The Deals tabs keep room for their numbers, a deal notice opens with its item chosen, and a chosen item that is gone is
  named in the status line. T68 to T70 cover them. Quick scan leaves the chosen row to its own check.
- A language or an interface that waits for a reload opens the window that offers it, and Advisor's items show their whole
  picture. T71 and T72 cover them.
- Updating from 3.4.0, 3.6.0 and 3.7.0-beta.3 was checked offline with saves those versions wrote: settings, journal and
  price history stay, and the same scan lists the same deals. Sync no longer makes its price packs need Forever Flip while
  the installed addon lists them itself. T73 and T74 cover the update in the game. A save of this version opened in 3.6.0
  shows no price history until the addon is updated again.
- The account reported with 29,738 gear entries in another language is sound. It was last played in Russian while the game
  is set to English, and `check_savedata.py` judged it in English.
- Login in 0x37 reads the whole price history: about 0.6 seconds of the 0.7 allowed for a 108 MB save, and over it on a
  busy PC. The working copy reads it on first use (above).

## New default settings, released in 0x37

`Data.START` holds the settings a new install starts with. An older profile gets them from Apply settings in the
setup after the update, which lists every change first. Classic 3.5 has no setup after an update and keeps its settings.

- T61 is still to be checked in the client.
- Keep scans for Forever Flip Sync was off in this set. Since 28 December a player sends each scan with a button instead (below),
  so watch the number of uploads after the release.
- Raise `Data.START_SET` when `Data.START` changes and everyone should be asked again.

## Checks carried over from 0x36

- **Tooltips.** Check [individual lines and Shift](user-guide.md#item-tooltips). Legacy compact
  and character mode preferences stay in older saves and have no effect on the tooltip.
- Open the merchant's **Game window** after moving the panels. The frame should return at its
  normal size, with prices and both tabs visible.
- In Crafting and Levelling, change quantities, price allowance and order. Stop and resume.
  Compare the confirmed quantity and cost with the Journal.
- Check **Est./day**, **Sale chance** and Sales separately. The chart can be empty even when the
  price panel shows estimated demand. A two-hour price window requires an hourly profile.
- Compare a visible sale invoice with the Journal before and after collecting the money.
  Check that a material worth more in a learned recipe stays out of the merchant sale.
- For a linked build only, compare Advisor stock with the site's journal. Removing an imported
  plan or row should survive a refresh and leave the site and local prices intact.

## UI verification

Studio renders the pages in the simulated client and compares them with the preview. The
[in-game checklist and simulation results](testing.md) identify the checks still open on the current client.

- Our own window (`UI/UIWindow.lua`, `UI.win`), dragged by its header, the spot kept in
  `settings.windowPos`. The header holds Buy, Sell, Auctions, Forever Flip and More (other addons'
  tabs, hidden when none run), the house, the gold, simple mode and close.
- Buy, Sell and Auctions are pages of our own (`UI/UIHouseBuy.lua` and `UI/UIHouse.lua`; Buy's categories in
  `UI/UIBrowseCategories.lua`, after the game's `Blizzard_AuctionData.lua`), sharing the addon's search
  queue, purchase confirmation and posting rules.
- The game's auction house frame stays open off screen at a scale of at least 0.5 so Auctionator can
  create its tabs. More updates when addons register tabs and brings the selected page into our window.
- The look comes from `UITheme.lua`, pictures drawn by `tools/make_kit.py`, the icon sheet from
  `tools/icons/render.mjs` (cells in `UI/UIIcons.lua`), Inter for text and Cascadia Mono for figures on
  Latin and Cyrillic clients. [The manifest](assets/ui-asset-manifest.json) lists every picture and font.
- The merchant has a window of our own (`UI/UIMerchant.lua`); the game's merchant frame waits off screen
  at its normal size.
- The game's category list and column headers are restyled through post-hooks, at the maintainer's
  choice and risk: watch for "blocked action" or "interface action failed" after a buy or a post.

Decided with the maintainer: no game window shows beside the merchant window; 24 H / 7 D / 30 D stand to the
left of the chart, the history window starts on 30 D and has its own period; the bag view in the Studio is a
Studio helper and does not go into the addon.

Check in game after a full restart (new files, pictures and fonts):

- the window: dragging, its spot after `/reload`, Escape, the game's frame never visible or clickable on
  our pages, More with TSM or Auctionator;
- our Buy, Sell and Auctions pages: browsing the categories, a Shift-click search from the bags, a
  purchase with its confirmation, posting on the first right-click, Approve once and cancelling;
- the pictures: corners at every size (`SetTextureSliceMargins`), the shadow not covering other windows, the
  icons' sharpness, that both fonts load;
- the pages at 1080p in English and Ukrainian: the scan button's fill during a full scan, the chart's hover
  and periods, Simple mode's three tabs, To vendor's Buy first and Stop, Levelling's input row;
- a full scan and Quick scan in Classic, and the frame rate while a full scan is read;
- several purchases in a row: an early click on Buy, **One moment...** and **Buy now**;
- the notice after dragging it with **Manual**, also after `/reload`;
- the pop-up windows: setup from the first step to Apply settings and the reload it asks for, the mail window
  while letters are taken, the materials window through a whole purchase, a deal banner during a fight;
- once seen, not reproduced: a gold bar across the screen on the Auctions page.

## Older checks still open

- What 3.4.0 shipped without a game check: the shopping list by name and Shift-click, Sniper skipping
  equipment, the data under "EU Normal", and Ignore item ([in-game checks](testing.md#in-game-checklist)).
- The Advisor: every page fits in both languages, Plan's rows lead to their pages, the sniper's count after
  10 minutes, Rivals after Check prices, the Warehouse counting a bank tab once, Crafting → Buy materials,
  the login report and the global limits on For sale.
- Full scan, Quick scan, Check all and a paused quick scan on Selling; login and `/reload` without freezes.
- The ForeverTrading audit (checks T33–T36), the Goldwright audit (T37–T44), simple mode, the setup window
  and Between houses (T45, T46).
- Official prices (`ForeverFlip_Official`, written on the maintainer's PC by `..\site`): the prices, the
  "Blizzard" labels and Between houses, which needs 12 hours of sales.
- Retail 12.x features, before calling Retail supported.
- `That action is currently restricted` while posting outside combat was reported once. If it recurs,
  run `/ff diag` or copy `/ff bug` before reloading. The session records combat lockdown and
  client restriction flags at send and reply separately from blocked addon actions. A question mark
  means the client did not supply a readable value.

Live checks include Full scan, Quick scan and Check all with `/ff trace`, a purchase confirmation,
a bid, a post and the protected actions in the game's merchant and auction frames.

## Facts to keep in mind

- Gear keys hold the ending's number. Sync and the aggregator send names; the addon maps them on import.
- The game client is 1.60.1.71542 (verified on 19 December 2026); the Blizzard UI mirror in
  `references/wow-ui-source` in the workspace is 1.60.1.70938.
- The CAMWOW beta records stay apart from the "EU Normal" history.
- `python tools/check_savedata.py` holds the real saved data to rules and time budgets: run it after
  changes to scans, keys or saved data.

## Source of truth

- [CHANGELOG.md](../CHANGELOG.md): shipped behaviour and release history.
- [Architecture](architecture.md): modules, game API boundaries and the runtime flow.
- [How it works](how-it-works.md) and the [sales model](analytics-model.md): formulas and rules.
- [Testing](testing.md): the in-game checks and the automated tests.
- The Sync helper and the aggregator are in `..\sync`; the collector and the site in `..\site`.



