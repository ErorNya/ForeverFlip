# Changelog

All notable changes are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

Report a problem on [Discord](https://discord.gg/4GCQkCXE2S) or [GitHub](https://github.com/ErorNya/ForeverFlip/issues/new/choose).
Include the addon version and the step that went wrong. Use `/ff bug` to copy a report.

## [Unreleased]

### Added

- **Crafting on Retail prices every quality rank you can make.** Until now each craft took the cheapest materials and the price of the lowest rank, so a flask you make at rank 3 was counted as rank 1.
  The list now works out the cheapest materials for each rank your skill reaches, mixing two ranks of a material where that costs less, and shows the rank that brings the most gold. The rank stands
  behind the name of the product and of each material. Hover over a recipe to compare its ranks.
- **Crafting on Retail says where concentration earns most.** **Gold a point** has the place of **Up to**: it is what one point of concentration adds to the best craft without it. Click the column
  and spend your points on the recipes at the top. The hover says how many points a craft takes, and how many crafts yours are enough for. A plan with concentration ends when they run out.
- **Choose the rank to make.** Select a recipe and click **Best rank** under the list to go through the others, with and without concentration. Buy materials, the plan, Restock and the panel
  beside the profession window follow your choice. Point at the figures of that panel to see how many materials of each rank to put in, because the game does not fill in a mix by itself.

  **Open each of your Retail professions once** after the update, so that Forever Flip can ask the game about your skill. Do it again when you learn a specialisation or change your tools. Restart the
  game once to load the new file. The counts leave out multicraft, resourcefulness, finishing reagents, crafting orders and enchants the game names no item for.
- **Disenchant has Buy first.** Until now you selected every piece and pressed Buy, or used a key binding. The button buys the top row of the table as you have it sorted, one auction per click, and checks the
  next one while you click. **Stop** ends it, so you take as many as you want. The key for the next best deal follows it on this page too. The game sells gear one auction per click, so a whole
  list at once is not possible.

### Fixed

- **Retail recipes whose materials are needed in different amounts are counted right.** Where a slot takes 10 of one material or 2 of another, both were counted as 10.
- **Buy first on To vendor takes gear right after a full scan.** It left weapons and armor out until Check all had read them, so its number counted only goods that
  stack. Now it counts gear too and checks each piece before the click that buys it.
- **Buy first no longer buys what your profile hides.** With **Only deals within profile limits** on, it went on to rows the page did not show once the shown ones were bought.

- **Sync installs the addon again.** Every Sync refused the addon of 0x40b2 with *the release's TOC lists a missing file: Data/PlacesForever.lua* and kept the version you had, because the
  addon's file list marked five Farm files as being for one of the two games and Sync took the mark for a part of the name. The list has no such marks any more, so the Sync you already have
  installs this version, and Sync itself now reads them too. If you put 0x40b2 in by hand, nothing was missing from it.

### Development

- The Farm lists of one game ask `F.Compat.isRetail()` and leave the other client without them, so `Compat.lua` loads right after `Util.lua`. `tools/build.py` stops at a condition in the TOC,
  and Sync's tests run the package the addon builds through Sync's own check. Before, they only tried made-up packages.

## [4.0.0-beta.2] - 2027-01-02

### Added

- **Farm says where to spend the time you have.** The new tab lists which ore, herbs or cloth to gather in which zone and which merchant sells goods that bring more at the
  auction house, for 20 minutes, an hour or without a limit. It uses the prices and the columns of Deals and takes off the way there and the time for posting. A full scan changes its rows a few
  seconds after it ends. The list is worked out as soon as the prices are there, so it stands when you open the page, also during a scan or a fight. **Everything** is Gather and Vendors
  together, and the line under the table says how many of each. It opens anywhere,
  so you can look before you ride out. It stands right under Deals in the menu and is marked **NEW**, because much of it has not been tested in the game yet and mistakes are possible; its
  tooltip says so. Classic 3.5 has it in the auction window and in a small window of its own, and Simple has a Farm tab.
- **Farm learns from time spent in the zone.** Riding there, pauses and visits to merchants no longer lower the hourly estimate. An empty loop counts.
  The hint shows how many stops paid off and how much other players looking for the same goods changed the estimate. On Retail, Where to go uses the time you chose
  and a vein's tooltip prices each quality separately.
- **Gather gives examples for Fishing and Skinning in your current zone.** On WoW Forever you can see catches and hides other players found. On Retail the tips draw on the fishing journal and name the local beast lure.
  On Forever, some hints also tell you where to fish or which creature to look for. A run measures what you bring back. These runs stay on your computer.
- **The map distinguishes a nearby sighting from a recorded find in WoW Forever.** On Mount Hyjal, you can see where to start looking for Marefoil until Farm learns a spot.
- **Retail waits for three separate stops before estimating a new loop.** Farm recognises ore and herbs in older zones, including materials with three qualities.
  Herbs you plant count towards your loot and stay off the wild gathering map.
- **Farm shows how long you waited for a merchant to have an item again.** The figure appears after three recorded returns in one session. Your visits cannot tell when the next delivery will arrive.
- **Your first estimate can use recent runs from three or more players.** WoW Forever and each Retail region have separate figures. Your own hour replaces the estimate.
  Sending your weekly totals through Sync takes a separate choice because the upload is public.
- **A run shows the way.** Start one, and a card on the screen points to the next stop and says what your loot is worth and how much gold an hour that is. The loop fits your time and
  passes as many places as it can, because a vein comes back somewhere else in the zone. A run survives `/reload` and waits, paused, when you leave the game. The card opens in the lower
  right corner, and once you drag it somewhere it stays there. Each character has runs of its own, because what was gathered sells at that character's auction house: **Resume** on another
  character starts the same run anew, and the first one waits.
- **A run leaves an empty stop by itself.** A zone keeps up only some of its veins at a time: Teldrassil has about 3 in 14 places, so most stops have nothing. Stand at one and gather nothing, and the
  card counts down and points at the next: 4 seconds with Find Minerals or Find Herbs on, 10 without, never in a fight or while you mine. An addon cannot read the dots of the minimap. When you
  see from afar that nothing is there, **Skip stop** goes on at once, also by its key binding. A vein you find after all takes the empty stop back.
- **When a whole loop is empty, the card offers another layer.** Busy zones of WoW Forever run in several copies, each with its own veins, and the game moves you when you join the group of someone in
  another one. **Other layer** explains that, and **Ask in General** sends the one line you see on the card, once per click. After the move the loop starts again at the nearest stop.
- **On WoW Forever the arrow leads you over ground you can walk.** It goes round cliffs, walls and lakes, up the slope that can be climbed and through the mouth of the cave, and the distance on the
  card is that of the way. The last line of the card says what comes next: **Climb starts in 120 yd**, **Cave entrance in 40 yd**, water, the way out of a building, a ship, a zeppelin, the
  tram, a lift or a portal. Where no way is known, and on Retail, where you fly, the arrow points straight at the goal.
- **The maps draw your way to the goal.** A bright green line goes from you to the next stop or merchant on the Farm map, on the game's world map and on the minimap, and moves with you. The
  next climb, cave entrance or ship on it is marked and named.
- **Your own find corrects a spot on the list.** The spots other players recorded are where they stood, to a tenth of a percent of the map, so a dot can be a dozen yards from the vein. Once you
  gather there, the dot and the arrow use the place where you stood.
- **Point at a dot to see which materials players found nearby in WoW Forever.** The tooltip marks those known only from Classic and gives the date of the list.
  A rich thorium vein keeps its skill of 275 after you mine it. A find already on the list counts once, even when Sync brings it back.
- **WoW Forever has four more cloth routes.** Look for linen on Zephras Isle, silk and mageweave in the Riverglades and runecloth on Mount Hyjal.
  The map shows the enemies' levels and how many solo kills went into the estimate.
- **The loop takes in places your other addons know.** On Mount Hyjal, Heavy Thorium needs Mining 300 and Demonsage and Marefoil need Herbalism 300.
  With only one or two stops the map tells you how many more you need. A loop takes three.
- **Farm uses players' flight times for 156 directions in WoW Forever.** Your own flight replaces the estimate for that direction. The way back can take longer.
- **Farm has a map with every known place, and you can draw your own route on it.** Left click goes into a zone and right click goes back out, as on the game's own map. Click the places
  you want in the order you want to ride them, in one zone or across several, and **Start run** follows that route. **Only what I can gather** shows or hides what your skill is not
  enough for. Every **Map** button of Farm and of the card leads to this page. Ore is blue and herbs are pink, with a dark rim, because on the brown and green maps of the game softer colours
  could not be told from the ground.
- **Build route lays a route through the whole zone with one click.** Open the map of the zone you want to farm, choose **All**, **Ore**, **Herbs** or **Merchants** under **Places**, and press it. The
  route starts at the stop nearest to you, leaves out what your skill is not enough for and is yours to change: a click on a stop takes it off, and **Undo** brings back the route from before. It goes
  only to merchants whose goods pay for the way, and of several with the same good to one, because the others would be a detour for nothing. In a run the
  arrow leads to each of them in turn, once, and the card names what to buy there. A route of merchants alone ends at the auction house. A route can have 500 stops, because the largest zone has 414. On a
  route of more than 30 stops the map numbers every tenth one.
- **The mouse wheel zooms the Farm map.** It goes in at the pointer, up to almost five times, so places that stand close together come apart. Drag the enlarged map to look around; the dots keep
  their size.
- **The map shows merchants too.** They are square with a bag on them: golden when something there pays now, smaller when it brings less than 5 silver, grey when nothing does. Point at one to see his goods, their cost and
  profit, and click a golden one to start a run to him. **Merchants** under the map shows them alone.
- **The map and a merchant's window name the same goods.** One rule decides for the map, the Vendors page and the window, and it counts your gold, what you already hold, your shopping list and goods sold in
  lots. A good no list knows, as Blizzard adds them, stays on the map from the first time you open the window, even before it pays. Until then the card says **Nothing known here pays now**. The window also
  lists goods that sell once in ten days when one brings 5 silver or more (10 gold on Retail), and gear worth disenchanting.
- **Start run leads to a merchant too.** The arrow on the card points at him, so no pin is needed on the map, and after him at the auction house. Start farming on the way, or press **Add to
  run** while you farm, and the visit and the farming are one run. At his window the card goes through the same list as the merchant window, in the same order and for the same sums, and
  says what all of it brings.
- **Several runs can wait.** **Start run** opens the Run page, where the runs that are not finished stand in the table. Another run sets the first aside with what it brought, and **Resume** goes
  back to it.
- **Delete run takes a run off Run or My runs.** That is for one started by mistake or one that brought nothing. **Undo** beside it brings the run back, one under way with its loot.
- **Places of ore and herbs on the world map and the minimap.** The map on M shows every place, the merchants, the loop of your run and the way to the next stop.
  A merchant's bag is golden when something there pays now, and pointing at it names the goods. A button in the upper right corner of the map hides and shows all
  of it, and a right click there chooses between ore, herbs, merchants and the run alone. The minimap shows your run until you choose more. On WoW Forever, players have recorded at least one material near 7,756 of 18,028 places.
  Retail starts with 436 places on 12 maps, including Atal’Aman and Slayer’s Rise. **Reported in Retail** marks them on the map. Your finds refine the list, and Sync can add places two players have found.
- **Places from GatherMate2, GatherLite and Questie are used when you have them.** Farm adds the ones it does not have itself, so Questie brings more ore and herbs of Mount Hyjal and Zephras
  Isle, and merchants new in WoW Forever. Nothing of theirs is saved or sent, and Farm works the same without them. The switch is in Settings, Farm.
- **WoW Forever and Retail each have a list of merchants of their own.** On WoW Forever it is 907 merchants, and players' records back 11,193 of the 11,870 offers. On Retail it is
  428 merchants from AllTheThings, each compared with a second database, and one whom the two put in different places is left out. **In stock** now also means that other players saw it and he never
  runs out of it, **maybe there** that he has only a few at a time, and **not seen** that the records are missing or disagree. Only what is in stock counts. What you see at a merchant yourself stands before the
  list, also when it has sold out. Farm also says when the best merchant is one who walks a long way.
- **The loop leaves out veins you cannot mine yet.** A rich vein of thorium needs Mining 275 and a small one 245. With 250 the map, the loop and the gold an hour count only the small
  ones, and a zone with rich veins alone waits until you have the skill.
- **Merchants with few of an item are remembered by realm, merchant and item.** Farm tells what was left at your last visit and when it is likely back, and counts only what
  somebody has seen in stock. What does not sell well at the auction house can still pay as dust for an enchanter.
- **Everything you loot is written down, without a button.** Analytics has the page Loot, and My runs says what each run and visit to a dungeon was expected to bring, what it was worth and
  what it really sold for. After an hour in a zone the table shows your own rate instead of the careful first figure marked with ~.
- **See how many others farm in a zone, if you want to.** Turn it on with Share and see. Only the zone, the material and what merchants have left are sent, never where you stand,
  your gold or your bags. What one player reports counts once a second one confirms it. It is off until you agree, and Sync asks on its own.
- **Ore and herbs you need yourself count at their full price.** That is what the shopping list, Keep in stock and your levelling plan still have to buy.
- **The Buy page says whether an item is worth flipping.** Open an item, and the line over its auctions says what it sells at, the most to pay for one, how
  many stand at or under that and for how much, the profit, and how many sell a day. It uses the figures of Deals, so the two never disagree. When it does
  not pay, one sentence says why. **Fill quantity** writes the number into the box, and Buy still needs its own click. Type another selling price to see what
  it would bring. Under it stand what a merchant gives back if nobody buys, and when the item is usually cheapest. The Classic 3.5 look buys in the game's
  own tab, so it has no such line.
- **Check my list reads the live prices of all your favorites and your shopping list in one go.** Press the star on Buy, then the button. Each item shows its lowest
  price, the most to pay and what it sells at. **Pays** marks the ones worth buying now, for 5 minutes after the check. Up to 100 items go into one request, so
  thirty favorites no longer need thirty searches.
- **The Advisor finds essences that pay to turn into their other form.** **Turn essences** in Plan says how many to buy, what to make of them and the price to post
  at, and a click opens Buy with the number filled in. The tooltip of an essence says what it brings as the other form. After you turn them, the journal
  moves what you paid to the essences you made, so their sale shows the right profit.
- **A line in the tooltip names the professions that level on an item, on WoW Forever.** Linen Cloth reads *Engineering 1-125, First Aid 1-100, Blacksmithing 15-105 +1*.
  Deals say it too. Turn it off with **Levelling** on **Settings > Tooltips**. **Add levelling materials** on the favorites page stars the 30 that bring the most gold a
  day in your auction house, and a second press takes them off again.
- **Resale lists rare endings to review, on WoW Forever.** That is gear with one or two auctions of its ending at half or less of what the item's other endings are
  listed at. In the site's data 56% of such auctions sold, and 41 to 50% of those at about the price of the others, so it is never counted as a deal. The
  row shows the deposit you can lose, and **Approve once** allows a single purchase. A minimum Sale chance above 45% hides these rows, as the Balanced
  preset does with its 60%.
- **Forever Flip opens anywhere, not only at the auction house.** Click it in the add-on menu by the minimap, on the minimap button, or type `/ff show`.
  The window opens on Analytics, and the next click brings back the page you left. Everything you can read is there: profit, sales by item, the journal,
  stock, crafting and settings. Buying, posting and scanning stay off until you are at the auction house. Escape or a second click closes the window. A
  right-click still opens the launcher. The Classic 3.5 look lives inside the game's auction window, so it still opens the options there.
- **Forever Flip uses the full scans of other addons again.** When Auctionator, TSM or another addon starts a full scan, its list also updates prices, sales
  and deals here. 0x39 stopped reading them, so a player who scans with another addon saw their last scan here grow older by the day. The list is read once
  all of it has arrived, and you can search and buy until then. Forever Flip still starts no scan by itself and shares nothing without your click. Turn
  off **Read other addons' full scans** on **Settings > Scanning** if you want only your own scans here.
- **Analytics shows each day, by profit or by units sold.** With **7 days** or **30 days** chosen, the chart beside Earned by item has a bar for each day.
  **Profit** shows what the day brought, with a loss hanging under the line, and **Sold** how many units went, at auction and to merchants. Point at a day for
  its figures, or click it to see what was sold. It only had the hours of the day before, added up over the whole period, so 7 days looked the same as Today.
  The hours are still there under **By hour**. The Classic 3.5 look had the profit of each day already.
- **The run card can stay out of your fights.** Turn on **Hide the card in combat** in **Settings > Farm**, and the card goes away when a fight starts and comes back after it. The run goes on meanwhile.
- **Lock the windows, so a drag does not move them.** The switch is in **Settings > Interface** and holds every Forever Flip window where you put it.

### Fixed

- **Selling, the item tooltip and the Advisor give one answer about an item you hold.** Of Holiday Spirits bought to resell, Selling said AH while the tooltip said Vendor at 12c, because at the
  current low price lost deposits would take the whole sale and the tooltip then left the auction house out. It now names the way Selling uses, and both say when nobody is likely to pay
  the price. The Advisor had a rule of its own for merchants and now follows Selling too.
- **Holiday goods nobody buys any more go to a merchant.** From 31 December Forever Flip stops waiting for a better price on Winter Veil goods you bought to resell. It sends them to a merchant when the
  Sale chance at your price is under 10%, and Selling gives the reason. Your own choice of AH or vendor on Selling still comes first.
- **The tooltip no longer says "sell without hurry" about an item to sell now.** The line about a price below its 30-day level stays away when the item goes to a merchant or its holiday is ending.
- **Sniper is grey while the auction house is closed, like Full scan and Check all.** In the window you open elsewhere the button could be pressed and the card under
  the menu said the sniper was running, though it can search only at an auctioneer. A sniper you left on starts again by itself on your next visit, and you can
  still switch it anywhere on **Settings > Scanning**.
- **The sniper finds resale and market reset deals that only a full scan showed.** It looked at what your own scans had seen sell and skipped the rest. A full scan
  also counts the sales Sync brings from the site, and it lists market resets, so such lots appeared only after one, often when they were gone. The sniper now
  uses the same prices for both. An item that nobody has been seen buying still needs a full scan.
- **The sniper checks its finds before your first full scan.** On an auction house without a saved scan they waited in line and never reached the list.
- **A find the sniper had no time to check is looked at again on your next visit.** It was passed over for up to two minutes after you came back.
- **A full scan of a large auction house can be shared again.** Every Send button answered "The scan is too large to share: receivers take at most 5000 parts",
  and nothing you could do made the scan smaller. Your scan carries the prices of the last 7 days, so a house of 50,000 to 60,000 items passed the limit after a week of scans. It
  now goes in the short form that Forever Flip 0x38 and newer read, and only the sender needs this update. A house of 52,000 items is about 2,430 messages: 40 minutes to a
  guild, a group or the realm channel, and 16 to one player. Players with 0x37 or older cannot receive a house this large. When nobody takes the scan, the message now
  says whether they declined it or nobody answered.
- **Buy out on Undercuts shows its price and its next step.** While a buy-out ran, the page stopped with an error halfway, so the main button kept its old words and
  never showed the price to confirm. This came with 0x40b and touched every buy-out in the Modern and Warcraft looks.
- **Analytics names everything you sold in the last 30 days.** Earned by item, My results and the hours of When things sell were read from the journal, which keeps
  500 entries, and posts alone can fill it in a busy week. A sale that leaves the journal now keeps its item, units, money and hour for 30 days. Sales that left
  it before this version cannot be brought back, so a day from before can still have a bar and no items.
- **No old sums stay under Earned by item.** After a click on an hour with fewer items, the money of the rows before it was still on the card.
- **Your profit is counted by the days of your own clock.** Days used to change at midnight UTC, so a sale at 17:30 in California landed on the next day. Analytics, the
  journal, gold over time, the 2026 card and the daily limits of the shopping list and bids now change at your midnight. The last 500 journal entries of each
  character move to their right day by themselves. Older days keep the totals they had. The days of a price chart still follow UTC, because
  those prices are shared between players.
- **Crafting knows the merchant's price of more materials.** Deathweed and Elemental Flux were counted at about four times what a merchant asks, because their price was guessed from what he pays. Everything
  a merchant always has now counts at his listed price, less your discount.
- **The "?" on Buy materials points to the nearest merchant.** It knew six merchants in the capitals. Now it takes the closest one on Farm's list, and one you visited yourself stands before it.
- **Spring Circlet and 116 soulbound items are no longer offered for disenchanting.** The game refuses them, and the list the addon came with was of an older build.
- **Blue items up to item level 20 no longer look worth disenchanting.** Forever Flip counted a Small Glimmering Shard for each, as in Classic. WoW Forever keeps these items in groups of their own, and nobody
  has confirmed what they give, so a deal could ask too much. They have no value now until you have disenchanted 15 alike yourself. Then your own results count.
- **On WoW Forever, characters of the other faction no longer count as your stock.** What a Horde character holds stood in the tooltip and in Warehouse of an Alliance one, though the two sell at different auction
  houses. Their crafting cooldowns and the goods Farm counts are apart now too. On Retail it is the other way round: characters of connected realms share one auction house, so they now count together.
- **On Retail a sale goes to the quality you sold.** The mail names only the item, so of two qualities with one name the journal could book the cheaper one. It now takes the one posted at the price that was paid. An
  auction that comes back unsold is matched by the item in the letter.
- **An auction that sold in part can still be cancelled.** My auctions can list it twice, the sold part and the rest. **Cancel auction** could land on the sold part and stay grey. It takes the rest now, and a
  cancel is no longer undone because a part was sold before it.
- **Crafting on Retail counts the materials in your warband bank.** The game takes them from there, and Forever Flip told you to buy them.
- **The posting durations are read again after each game update.** They were read once and kept, so a change by Blizzard would have gone unnoticed.
- **Names are sorted without regard to capital letters** in Buy, Sell, the merchant window and the Advisor.

### Changed

- **Gathering and the list of merchants moved from the Advisor to Farm.** The Advisor had a page for each, without a place to go. A hint on Farm says when crafting from a material pays
  more than selling it, as the old page did.
- **The Advisor and Deals draw faster after a big scan.** With 2,600 deals on the list, the Advisor's plan is ready in less than half the time, and **Best buys for your gold** is no
  longer worked out again on every redraw. Deals takes about a seventh less. The game's frame waits for a page while it is drawn, so scrolling and clicking are smoother while a scan or
  the sniper brings new prices.
- **The Advisor's plan and My items no longer hold the game up with full bags.** Both price every item you carry, and that took one long frame at each redraw and each
  opening. Now a few items are priced each frame while the page you see stays as it is, and the whole work takes about half the time. A click still answers at once. There is also less
  work in the two minutes after a full scan. The prices, the deals and Sale chance stay the same.
- **A full scan leaves more of the game's speed to you and takes less memory.** While the deals were worked out, Forever Flip used about 60% of each frame, and the Escape menu showed it
  near 700 MB. It now uses about 40%. In a test outside the game with a real scan of 373,870 auctions the game kept 74 frames a second instead of 48, and memory reached 600 MB instead of 785
  and came down sooner. The deals appear about half a minute later than before. They are the same deals.
- **The market lists and Between houses are worked out when you open their page after a full scan,** because working them out after every scan took a quarter of its
  work whether or not you looked. On a house of 373,870 auctions the first rows come after about 15 seconds. Until you open Between houses, All and Overview leave its
  trips out and its tab has no number, since the old trips have the prices of the scan before. **Update from history** and quick scans work as before.

### Development

- `Engine.sharesGoods` says which characters sell at the same auction house, and `Engine.isNeighbour` which share the realm. Stock uses the first and Analytics the second.
  `Trade.ownedAuction` finds an auction by its number and prefers the part still on sale. `UI.dragBy` moves every window and holds the lock.
- `tools/calibrate.py` says so when the file for `--tsm` is missing, because TSM 4.15.16 removes `TradeSkillMaster_AppHelper`.
- `Data/Suffixes.lua` was compared with the client of build 71619: all 345 endings are the same.
- `tools/make_places.py` writes the lists of places and merchants from CMaNGOS classic-db, VMaNGOS, AllTheThings and players' recordings, with WoW Forever loops worked out beforehand by the addon's own
  `FarmRoute.lua`. `tools/make_gather.py` reads VoidLayer reports and the profession data for each game. `tools/make_seen.py` reads the recordings, `tools/make_forever.py` checks EG Link and Polestar, `tools/make_merchants.py` decides which merchant of WoW Forever counts as proved and `tools/make_retail.py` which one of Retail.
  `tools/make_prices.py` works out what clothes and weapons cost, because the price in Retail's item table is the one from before the levels were pressed together. `Modules/FarmAddons.lua` reads the other addons in slices, 88 ms in all for Questie's list.
  Working out what to farm takes some 45 ms on a made-up house with 1,197 histories, so it is done in slices between frames and the page shows the last answer meanwhile. Each frame gives it at least
  1 ms while somebody waits for the first list, because a full scan used to take the whole share: the list came after 37 seconds at 60 frames a second and now comes after 0.07.
- The frame on the world map stands on level 2010. The game draws explored ground on 2002 of its map, which covered every dot before, and its first pins on 2014.
- `Modules/FarmWalk.lua` looks for the way in slices of 3 ms at most. `Data/WalkForever.lua` (1.2 MB) says where one can walk, in squares of 8 yards with every floor of a building or cave, and is made by
  `tools/walk` from the map files of an installed client. A way of 500 yards takes 4 ms in all, one across Kalimdor 70 ms.
- The dots of the Farm map, the world map and the minimap keep what they were given (`M.canvas` in `UI/UIFarmMap.lua`), because a redraw of 826 dots with nothing changed made 4,207 calls into
  the game; it makes 77 now. The minimap looks at the places around the player instead of the whole zone twenty times a second, and the search for the way on foot takes about a fifth less time.
- `tests/test_farm_data.py` compares the bundled lists with each other: zones, sides, limits, prices, skills and doubled places. `Data/Merchants.lua` is gone, because it was a second list of
  merchants. `tools/make_static.py` takes the items nobody can disenchant from the client's `ItemSparse`.
- `tests/test_page_cost.py` counts the Lua steps and calls of a redraw of Deals, the Advisor and Buy, so a change that makes one of them dear fails a test. On a made-up house with 2,600 deals
  the plan went from 1.73 to 1.20 million steps (12.8 to 5.5 ms), Deals from 2.36 to 2.02 million (9.8 to 8.4 ms) and an open Best buys without news from 1.77 to 0.04 million.
- `Data.soldDays` adds up the sales of the packed daily rows without a table for each day, `Data.coldPlace` finds a packed field once per record, and
  `Market.listedBelow` keeps the lots of 256 items. On a real save with 338,862 auctions the plan's redraw went from 50 to 34 ms, My items from 25 to 16 ms and the work after a scan
  from 11.4 to 10.5 s in the simulated client. `tests/test_packed_sums.py` holds that the sums equal those of the decoded rows.
- `Trade.prepareStep` works out the ways to sell the bags 4 ms a frame before a redraw no click asked for, and 10 ms a frame between a click in the menu and the page. Any change starts it
  over, so a page never mixes the prices of two moments. On the same save with 80 kinds of items the longest frame of a redraw went from 47 to 8 ms on Plan and from 22 to 5 ms on My
  items, and the first opening from 97 to 28 ms and from 36 to 12 ms. `tests/test_prepared_prices.py` holds the limits and that the pages show what one pass shows.
- The collector's help (`Engine.collectStep`) runs before the jobs of a frame, also during a scan, and starts at 128 MB of growth instead of 64. After the jobs it had no time left until they
  ended. A scan gets `Engine.SCAN_SHARE`, 0.6 of the game's part of the frame, and a page that waits for the houses keeps `Engine.WAITED_SHARE`. All work of a scan and the two minutes
  after it grew from 21.3 to 23.5 s in the simulated client, because the collector walks the memory more often.
- `Analytics.onFullScan` only notes that a scan came. The pages call `Analytics.opened("market")` or `opened("houses")` on each redraw, which starts the job once. Prices that
  a quick scan confirms before that join it. Without this work a scan and the two minutes after it took 16.2 s instead of 21.6 in the same replay.
- The simulated client gives nil for an empty font string, as the game does, when a test sets `emptyIsNil`. The buy-out tests set it.
- `Deals.advise` judges the auctions open on Buy with `Deals.evaluate` and lists nothing. `Market.flipAt`, `Market.convert`, `Market.listVerdict` and `Market.endingLead` are
  pure and have tests with figures worked out by hand.
- `Data/Levellers.lua` is written by `tools/make_levelling.py`, which `tools/make_static.py` runs, from the recipes a trainer teaches everyone or a merchant sells.
- Migration 21 (`Data.localDays`) rebuilds the daily totals of the entries still in the journal by `Util.localDay`. An older Forever Flip can open the file again.
- `Market.resetExit` gives the sniper the relist price of a reset from the same rules as `Market.evaluateMedian`. Judging 14,001 items the first time takes
  653 ms instead of 286 ms, spread over frames, and 95 to 99 ms in later rounds instead of about 80 ms.
- Table headers use `ColumnDisplayButtonShortTemplate`, because the auction house's own template is loaded with the first visit only. `tests/mock.lua` refuses
  templates of `Blizzard_AuctionHouseUI` before that when a test sets `houseLoads`.

## [4.0.0-beta.1] - 2026-12-30

### Added

- **Prices from Sync on Retail, seven days of them.** Choose your `_retail_` folder in Sync, press the prices button and type `/reload`. You get the
  stackable goods of your region and the gear, pets and other items of your own realms, with the days before. The site starts to collect a realm
  when somebody asks for it, so its own items come within about two hours of the first request. Days from before the site's first own day come from
  AzerothAuctions. The chart names them, and they never count as days without a sale. Update Sync together with the addon.
- **A history of the scans you share with other players.** Point at **Shared scans** in the Sync status on **Settings > Scanning**: it lists the
  last 12 scans you sent, offered, received or imported, with the number of items, the time and how many players asked for yours. It stays after
  a reload. The game does not tell whether a scan arrived whole, and on the realm channel one request can serve several players, so more of them
  may have it. The list starts with this version. Before, the page named only the scans received since the last login.
- **The chat says what your auction sold for.** The game only tells that a buyer has been found. Now Forever Flip adds a line with the price,
  such as **Linen Bag sold for 12s 50c**, also when you are away from the auction house. It is the price you listed at, before the auction
  house takes its cut. The game does not say how many units of a stack were bought, so a stack shows the price of one and of all of them. The addon has to have seen
  the auction in your list first, and it names no price for a sale in the auction's last minute, because that can be a bid. **Chat lines about my auctions**
  on **Settings > Alerts** turns the line off together with the ones about undercuts and returned auctions.

### Changed

- **Keep previous settings is a button now.** After an update the way to leave your settings alone was the words **Keep settings** in small grey
  letters beside **Continue**, and they were easy to miss. **Skip setup** and **Cancel** in the same window are buttons too.
- **Retail gear has a price for each item level.** A vest at 610 and one at 623 shared one price, one sale chance and one place in your stock, so a
  cheap low one looked like a deal on the other. Scans, deals, Buy, Selling and tooltips now keep them apart and write the level after the name.
  Caged pets are kept apart by species in the same way. What you saved before stays: your stock and listings move to the level the game shows
  in your bags and auctions, and an item on your shopping list, among the hidden ones or with **AH** or **Vendor** chosen on Selling still means every level. Prices of gear
  start again on Retail, because the old ones mixed the levels. WoW Forever is unchanged.
- **Quick scan checks only the deals your filters show.** The auction house lets one check through in a little over a second, so a scan
  that found 163 items spent more than 3 minutes on them, most of them below your Minimum sale chance or over your Maximum deal cost. Those
  now stay unchecked as **Quick** and give no deal notice. Relax the filter to see them, and choose one or press **Check all** to check it.
  Your shopping list, orders and trips are always checked.
- **Buying out an undercut takes one button that names each step and its price.** You had to press **Buy out** several times, and the total stood
  in the status line at the top. Now the panel under the list shows the units, the average price, the total and what you sell them for. The main
  button at the right says what a click does: **Buy 2 for 13s 96c**, then **Confirm 13s 96c**. When the item was checked in the last 5 minutes, a commodity
  takes two clicks: **Buy out** and **Confirm**. Gear is always checked first and bought one auction per click. **Cancel** stops the buy out at any step
  before you pay. With another auction open that button only leads back to the buy out and buys nothing. The Classic look has the same steps on its **buy out** button.

### Fixed

- **Post next also posts what you did not buy.** It took only items bought through the addon, so with loot or crafted goods in your bags
  the button on Selling stayed grey next to a full list, on WoW Forever and on Retail. Now your purchases go first and the rest of **For sale**
  follows. The bar shows the item, the quantity and the price before you click. Hide an item, or choose **Vendor** for it, to keep it out.
- **The tooltip says why the merchant page does not offer an item.** It recommended **Vendor** for a soulbound bag, and the Forever Flip page at
  the merchant said that nothing in your bags is worth more there. Soulbound items stay out of **Sell all**, so one click never sells a piece
  you wear. Now a line under the recommendation says so, and that a right-click at a merchant sells the item. It also names the other reasons:
  a quest or an equipment set, a profession tool, a closed box, and items you bought for your own use, to disenchant or for another
  auction house. The empty page mentions your soulbound items too. This was the same on WoW Forever and on Retail.
- **Buy names every item on Retail and shows its quality tier.** Gear the game had not loaded yet stood there with an icon and a price but no name,
  because its link comes with empty brackets. Reagents and crafted gear now have the game's own quality icon behind the name, so you can tell three
  rows of the same oil apart. Gear shows its item level in brackets, as in the game's own list, and a caged pet the name of its species.
- **Crafted gear on Retail is one item for the addon again.** The game writes the quality icon into the name, and the addon took it for a part
  of the name. Prices, stock and kept items of such a piece were saved apart and matched nothing on the auction house. They move to
  the right name at the first login.
- **A buy out on Undercuts ends when the cheaper units are gone.** It stayed open for the whole visit, and you could not buy out any other item.
- **After Raise the page stays open until the cheaper lots are bought.** Raise cancels your auction, and when it was the only undercut one, the panel and its
  buttons disappeared with the buying unfinished.
- **Buy out and Raise on Undercuts work while another buy out is open.** One unfinished buy out turned both buttons grey on every other auction,
  often with **Buy out** as the advice, and the page did not say why. The buy out could be pages away in a long list. Now your new choice stops the
  open one, a message says so, and nothing is paid without your click. A line in the card names the item whose buy out is open. Only a purchase
  already sent to the auction house keeps its place. This was the same on WoW Forever and on Retail.
- **The answers on Undercuts stay lit during Check all and the sniper.** Each background search turned them grey for a moment.
- **Undercuts no longer advises Buy out or Raise without sales to go by.** Two scans a few minutes apart that saw no sale were taken for a measured
  market, so the page advised to pay 31g and ask 380g for both. It now says that nothing is measured yet and advises to wait. You can still buy out.
- **Units you are buying out on Undercuts are not announced as a new deal.** The notice covered the panel.

## [3.9.0] - 2026-12-29

**Forever Flip 0x39 + Sync 0xAG** brings the changes since 0x38 to the stable channel.
[Compare the two releases](https://github.com/ErorNya/ForeverFlip/compare/v3.8.0...v3.9.0). The betas have their own notes:
[0x39b](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.9.0-beta.1),
[0x39b2](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.9.0-beta.2),
[0x39b3](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.9.0-beta.3) and
[0x39b4](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.9.0-beta.4).

### Upgrading from 0x38 or a beta

1. Exit WoW and quit Sync from the tray. Back up the addon folder and each account's
   `WTF/Account/<ACCOUNT>/SavedVariables/` folder.
2. If you use Sync, update it first: **ForeverFlipSync.exe** on Windows, **ForeverFlipSync-linux-x86_64** on Linux. Then replace
   `Interface/AddOns/ForeverFlip` with the folder from **ForeverFlip-3.9.0.zip** or let Sync install it.
3. Start WoW again. `/reload` does not load the new files. Check `/ff diag` for `3.9.0`.

Your settings, journal, stock and price history stay. Four switches are gone, because that work now starts with your click: Repeat full scans,
Check deals automatically, Keep scans for Forever Flip Sync and Send my scans to the guild. If you had one on, the chat names it at login with the
button that does it now.

### New since 0x38, first out in the betas

- **Deals lists fewer offers.** A price far above the usual one no longer makes a deal, and Est./day above the usual price is much lower.
- **One Sale chance for everything you have to sell** stands on Deals and Selling. It follows the price and the listing time you choose.
- **A full scan starts only when you press the button,** and your scans go to other players only when you send them under Settings, Scanning.
- **Deals clear 3 minutes after you leave the auction house,** because an old list held lots that had already sold. Settings, Scanning, Saved deals changes the time.
- **Selling shows Paid/each,** what one unit cost you, also for what you crafted or disenchanted. Lost deposits no longer raise your minimum price.
- **Crafting lists one profession at a time** and leaves out recipes on cooldown.
- **You see whether a merchant or the auction house is cheaper** in Buy materials, on the shopping list and in the item tooltip.
- **Buy searches for several items at once.** Type their names with ; between them. It also remembers your last 8 searches.
- **A sound tells you that you were undercut,** and another that an auction ended unsold.
- **The Journal follows materials into what you made of them,** and an item you buy back from a merchant returns to your stock.
- **The Sniper page of Settings is gone.** Kinds of items is on Buying, and the unit prices are on Scanning.

### Sync 0xAG

- **Sync has a Linux version,** one file that finds the game in Wine, Lutris, Faugus, Bottles, Heroic and Steam prefixes and can update itself.
- **It shares only the scans you send** with **Send my scan to the community** in the settings of Forever Flip.
- **It tells you when GitHub ends your sign-in** and keeps your settings when another program holds their file.

The rest is in [Sync's changelog](https://github.com/ErorNya/ForeverFlipSync/blob/v3.9.0/CHANGELOG.md). Everything below is new since 0x39b4.

### Added

- **See what 25 bags cost before you buy the first one.** Open a bag, a piece of gear or any other single auction on Buy and type a number under the
  list. It adds up the cheapest auctions and shows the total and the average price, and says so when fewer can be bought out. It is only a price check:
  the game sells these one auction at a time, so Buyout still buys the one you chose.
- **The Auction mail window can be switched off.** Turn off **Auction mail window** under Settings > Interface, and at a mailbox only the
  **Take auction mail** button appears. It takes the letters as before. Until now you could only close the window, and it came back at the next visit.

### Fixed

- **An update from 0x38 says which switches are gone.** If you had Repeat full scans, Check deals automatically, Keep scans for Forever Flip Sync or
  Send my scans to the guild on, that work stopped after the update without a word. Now each of them is named once in chat at login, with the button
  that does it now. Your other settings, journal, stock and prices were never affected.
- **What's new tells you about every beta you skipped.** It showed only the two newest, so a player from 0x38 never read that full scans wait for a click
  or that Deals clear 3 minutes after you leave. After the newest notes there is now a list of what changed since your version.
- **What's new no longer runs over its page.** Long notes, above all in Ukrainian, went past the lower edge. The page scrolls now.
- **Tooltips no longer advise the auction house for soulbound items.** A piece you have worn still has an auction price, so Recommendation could say
  Auction at 5g for it. It now names a merchant, disenchanting if your character can do it, or a recipe you know, whichever brings more.
- **Selling no longer asks 34c for ore that others sell at 1s 31c.** After you bought up a wall of cheap lots, their price was still the usual one, and
  **Ignore prices above** left out the next seller as too dear. A seller who asks no more than buyers paid lately always counts now. A limit you typed in
  money works as before. Deals plans its resale prices the same way.
- **The red "market is below your minimum" no longer appears when the market is above it.** If only the usual price is below your minimum, the page says so
  and names the dearer seller and the setting that leaves that seller out.
- **Selling fills in a quantity the game accepts.** It offered everything in your bags even when the game took fewer in one post, and Post answered only
  "Check the quantity and the price." Now the box holds the number the game takes, and a larger one says how many you can post. If the game is still
  moving a stack, it says that.
- **A Vendor row on Selling shows the merchant's price and 100%.** Selecting it swapped in the auction price and its Sale chance, so Best said Vendor beside
  0%. Type a price and the row shows that auction.
- **Changing the game's language right after a full scan keeps more of your gear prices.** The addon had just learned which gear has no ending, such as
  "of the Boar", and forgot it at the first login in the new language, so that gear lost its prices and what you paid for it. Now it keeps both, and the
  next full scan adds to them. In Retail, gear with an ending still starts again after a change of language.
- **Sale chance no longer promises 100% on the auction house.** Commodities shown at 99% or more sold in 96 cases of 100, so the most you see now is 97%.
  Only a merchant is 100%. Chances up to 90% are the same as before.
- **Crafting shows the chance for the listing time its profit counts.** It took off the deposit of a 2 hour auction and showed the chance for 24 hours, so
  Smelt Bronze read 100% where the chance for 2 hours was 71% for two bars and 47% for two hundred. Select a recipe to see the chance for the whole batch
  above its materials. Hover over that line for the chance in the longest listing time and the price below which you lose gold.
- **Crafting lists what your own materials are made of.** If it is cheaper to smelt Tin Bar yourself, the list named the bar and left out the Tin Ore you have
  to buy. The ore has its own row now, and the bar says how many to make. A tooltip on Product, Profit, Est./day and Sale chance says what they count.
- **Levelling compares like with like.** Sells at was the price of one unit before the auction house's cut, beside the materials of a whole craft. It is
  **Product** now: what one craft brings after the cut and the deposit. Sale chance is for everything the step makes, where it was for a single unit, and
  two steps that need the same cloth no longer both count the cloth in your bags.

### Changed

- **Selling, the Advisor's plan and the merchant window redraw faster with full bags.** The same item was priced up to three times in one redraw. Measured
  outside the game with 120 stacks in the bags, the plan takes 23 ms instead of 54, My items 18 instead of 26 and the merchant window 14 instead of 21.
- **Pointing at gear you have not seen before no longer starts a long calculation.** Each new ending, such as "of the Boar", made the addon work out the
  estimates of all gear on your auction house again, for about 460 frames. Now only that item is worked out, and the tooltip has its estimate at once.

### Development

- `M.likely` caps the shown chance without making two prices equal, and `calibrated` reads the forecast from before it. `M.auctionNet` returns the hours of the
  listing time, and `Crafting.planSale` serves both windows.
- `U.learnedSince` tells an index which items had an ending named, so the gear estimates and the sniper's index no longer start over for one name.
- The name of the merchant or trainer goes through `Compat.npcName`, because both clients may hide it (`UnitName` is a secret when names are
  restricted), and a secret cannot be a table key or be saved.
- A file saved by 3.8.0 is among the saves every build must open, and its settings are compared one by one. The check for files added over a running
  game also starts from the last stable release.
- `tools/check_savedata.py` notes a newest scan made before the client changed its language instead of calling it broken. It still fails when the present
  language's scan holds names of another one.

## [3.9.0-beta.4] - 2026-12-29

### Added

- **Sync has a Linux version.** Take `ForeverFlipSync-linux-x86_64` from the release, allow it to run and start it. **Install Sync…** under its Settings
  puts it into the application menu. It finds the game in Wine, Lutris, Faugus, Bottles, Heroic and Steam prefixes, and with **Auto-update Sync** on it
  updates itself. It needs a 64-bit system as new as Ubuntu 22.04. If you ran Sync from its sources, quit that copy first. Your settings stay.
- **The panel beside the profession window can stand on either side.** Drag it by its top, and it opens there again. A right-click on the top puts it back.
- **The same panel can count with the lowest price on the auction house now.** Switch on **Use the lowest price now** on it. It says how long ago that
  price was seen, and shows a dash if none was seen today.

### Changed

- **The Sniper page of Settings is gone, and its settings stand where they work.** **Kinds of items** is on **Buying**, because the switches also take
  those items off Deals. **Lowest unit price**, **Highest unit price** and **Least units on sale** are on **Scanning**, under **Sniper and quick scan**.
  Your values stay, and **Find a setting** leads to them.
- **The panel beside the profession window counts for the number of crafts you type.** Cost to make and Profit are for all of them, and Sells at shows
  the units made and the price of one. Before, the number changed only the missing materials.

### Fixed

- **The panel no longer covers the profession tabs on WoW Forever.** It stands to the right of them.
- **Item tooltips no longer print errors in chat during a fight in an instance.** The game hides parts of the tooltip from addons there. If it hides the
  item itself, the tooltip has no Forever Flip lines until it can be read again.

### Development

- **The release waits for a Linux build of Sync.** It is built and tested on Ubuntu 22.04, then the same file is started on the newest Ubuntu.

## [3.9.0-beta.3] - 2026-12-29

### Added

- **Paid/each on Selling: what one unit cost you.** ~ marks an average, for units bought at different prices or bags that hold more than you
  bought. A crafted item shows what its materials cost, and the materials from a disenchant share the price of the item. A dash means that no purchase is
  known. Hover the price to see how it was counted and how much lost deposits add to each unit.
- **Crafting lists one profession at a time.** The button All professions under the list opens a menu with yours. Each character keeps its own choice.
- **Recipes on cooldown stay out of Crafting until they are ready.** The same menu shows them again, with the time left beside the name. This is on
  after the update, so a transmute can be missing from the list: hover the button to see what is left out.
- **You see whether a merchant or the auction house is cheaper.** Buy materials names the other price on each row and warns when it is lower, the shopping
  list shows a cheaper merchant in green, and the item tooltip has A merchant asks with the difference. Forever Flip reads your discount from the prices
  at the last five merchants you opened, so reputation and the Bartering perk are in it. In Retail it knows only prices you have seen. The switch is
  Compare with merchants in Settings.

### Fixed

- **A disenchanted item no longer loses its price.** If the game had not loaded the item yet, its price did not pass to the materials, so their
  profit came out too high.
- **The item tooltip, Selling and the merchant give one answer.** The tooltip could recommend a vendor for an item Selling sends to the auction house, so
  the merchant was not offered it. For an item in your bags the tooltip now recommends what Best on Selling says.
- **You are told when an item waits for your choice.** When the auction house and a vendor both pay, the item stays in your bags until you press Choose AH
  or Choose vendor on Selling. Only Selling said so. Now the tooltip and the merchant window do too, and the merchant window names the items.
- **Selling shows how many units go to the merchant.** If you bought only some of the units for a merchant, Best reads Vendor (6) and the note asks what to
  do with the rest. It said Vendor for all of them, and the merchant took only those you bought for him.
- **Lost deposits no longer raise your minimum price.** Each failed post added its deposit to the price Best, Quick and Patient may not go below, so the next
  one was dearer and sold even worse. An item bought for 9s 90c asked at least 18s 8c after one lost deposit of 6s each. Now it asks 11s 26c. The
  journal and the profit still count what you lost.
- **Best, Quick and Patient say when your minimum decides the price.** If sellers ask less than your minimum, all three ask that minimum, and the buttons seemed
  not to work. Now the post bar names the setting, such as Minimum profit 8%, and hovering a button shows what it has to return.
- **Every sales rate names its price.** Price history showed Sales a day ~0.9 while the chart showed hundreds sold and Selling showed 0, because each counted
  at another price. Sales a day there is now Est./day at 12s 80c, as on the other pages, with all the units sold a day beside it. Sells in and the
  item tooltip name their price too.
- **Sell to vendor offers what Selling calls Vendor, also after lost deposits.** If you bought an item for a merchant, tried it on the auction house and
  lost deposits there, they counted as part of its price. It then seemed to sell at a loss, so the button left it out without a word. Those deposits
  are gone either way and no longer count here. Choosing Vendor on Selling now works for such stock too.
- **Selling says Auction for stock bought for a merchant that cost more than he pays, if the auction house brings more.** It said Vendor for two weeks,
  and the merchant window did not offer the item.
- **You hold in the item tooltip shows the lost deposits of the units you still have.** After you sold some, it kept the sum for all of them. Stock you
  already hold is corrected once at login.
- **Remove purchase keeps lost deposits apart from the price.** If you had lost deposits on an item and then removed one of its purchases, the rest
  of your stock showed the wrong share of them, and with it a wrong minimum price.
- **A sale is counted once, also if you leave its letter in the mailbox.** After `/reload` or a new login the addon no longer knew that it had booked the
  letter, so taking the gold then put the sale into the journal a second time.
- **Stop ends a sale to the merchant at once.** An item the merchant did not take the first time was offered again after Stop, up to two more times.
- **An item you buy back from a merchant is in your stock again.** It comes back with the price you paid, and its sale leaves the journal and the
  results. Before, the units stayed sold: You hold and Paid/each counted too few, and a loss you had undone stayed in the profit. This works for sales
  made after the update. What you bought back earlier stays out of the stock.
- **Post no longer flashes while the price of gear is being checked.** Gear is read in several steps, and Post lit up for a moment between two of them. A
  long check made it blink again and again. Now it stays grey until the check is over. Cancel, Bid and Buy follow the same rule.
- **A sales recount no longer writes every item in one frame.** After a change to the sales formulas, the addon uses saved full scans
  to count sales again. One player saw the game freeze for 2.4 seconds about a minute after login. The addon now saves the results
  a few items at a time and puts the old figures back if the write fails.
- **The first tooltip for gear without sales data opens faster.** After login and after a scan, the addon estimates how many
  missing auctions sold while it reads prices in the background. Once that finishes, the tooltip can use the estimate straight away.
  When more than 400 commodities qualify, the hourly refresh now uses the same sample.
- **A purchase without an answer counts toward your limits until you settle it.** The visit budget, the limits per item and per day and the plans on
  Shopping list left it out, so you could buy the same thing again and pay for both. The list now says settle in the Journal when nothing more may be
  bought. Not bought in the Journal gives the gold and the units back.
- **A purchase confirmed late is booked where you made it.** When its letter or the Journal settles it, it takes its units off your shopping list and
  its gold off the plan, and it stays with its auction house and its trip. Editing the item on the list in the meantime no longer loses the gold spent.
- **A letter from another purchase no longer settles the one without an answer.** One cloth bought elsewhere could book fifteen you never got.
- **Buy checks your limits once more when you click.** Your gold, your stock or the units of a unique item can change after the price check. The
  addon now looks at them again at Buy and at Confirm.
- **Confirm and Bid again take only the price you saw.** If the price goes up just before your click, Confirm waits until the new one has been on the
  button for a moment, and Bid again asks you to look at the new amount.
- **An old bid no longer adds to the visit budget.** If you were outbid on a bid from an earlier visit, its gold counted as given back in this one, and
  you could spend more than the limit.
- **What you bought for a trip stays in your bags until you arrive.** If you also bought the same item to resell, Post next and Post all put all of
  it up at home. The profit of a small lot for a trip now counts the whole deposit that lot pays.
- **Approve once posts what it showed you.** If the price or the quantity changes before your click, the button asks again. Units kept for a recipe stay in
  your bags, and Simple mode counts the total without them.
- **Post waits for a stack the game is still moving.** The item was skipped until you opened the auction house again. Now other free stacks go first,
  and the next click takes the rest.
- **The listing cap counts an auction as soon as it is posted.** Until the list of your auctions was read again, one more could go out.
- **Cancel undercut leaves ignored items you bought to use or to disenchant.** Post next would not put them up again, so you only lost the deposit.
- **An ignored item leaves the sniper at once.** It could still offer the find it had made before.
- **Sales of the same item for the same price are told apart in the mailbox.** After `/reload` or with a full mailbox one of two such letters could be
  counted twice or not at all. Gold the game refused to hand over is no longer reported as collected.
- **A sword of Healing is no longer sold when the sword of Nature Protection was.** If the game confirmed a post late, the sale could go to the same item
  with another ending.
- **A craft keeps the cost of its materials when the game has not loaded them yet.** Like the disenchant above, it could make an item that seemed free.
- **Remove purchase puts the rest of your stock back on its own way.** If you removed an item bought for yourself from stock you resell, the rest
  stayed out of Post next. Lost deposits also stay right when you sold or crafted some of it in between.
- **Today counts every sale of the day.** The journal keeps 500 entries, so after more than that the profit of Today left out the first ones.
- **Gold over time and the total above it agree.** They differed by the gold of a character you started to play during the period.
- **The saved file stays readable after a sales recount.** The copy kept for `/ff stats rollback` could make the file of a large auction house too big for
  the game to load. It now takes a small part of that space, and if the file still grows too large it goes before any price history.
- **An item is not called gone from the auction house when the scan could not read every row.** Selling could then suggest a price as if nobody else sold it.
- **A late answer no longer counts for another auction house.** This holds for a full scan and for a price check, also after Stop. The prices of one house
  could show up as checked ones at the other.
- **Prices from the site are complete after an interrupted import.** If you logged out halfway and the site had corrected its prices, some old ones stayed.
  An item that causes an error is tried again and no longer lost, and a damaged scan from another player keeps the sales you already had.
- **The minimum price covers the auction cut of the whole lot.** The game rounds the cut for the lot, not for one unit, so 26 units at 19c brought less
  than they cost. A percent limit no longer misses by a copper either.

## [3.9.0-beta.2] - 2026-12-28

### Added

- **Send my scan to the community, in Settings → Scanning.** The button lights up after a full scan. It asks first, then reloads the interface,
  because the game writes files only then. Forever Flip Sync takes the scan from there and puts it on GitHub under your account. This replaces Keep scans
  for Forever Flip Sync: nothing is saved for Sync until you press the button. Scans the old setting kept are still shared.
- **A merchant no longer gets what a quest or an equipment set needs.** Sell to vendor, Sell junk and Gear I can't use sold such things with the
  rest. Now they leave the pieces of your equipment sets and as many units as the quests in your log ask for. The merchant window says how many items
  stay and names them on hover. To sell one of them all the same, choose Vendor for it on Selling → For sale.
- **Search for several items at once on Buy.** Type their names with ; between them, such as copper ore; tin ore. All of them come into one list. The
  auction house takes one name at a time, so each name adds about a second, and the line under the list counts them.
- **Buy remembers your last 8 searches.** They open under the search line when you click into it, and a click repeats one. Clear forgets them.
- **A sound when somebody undercuts you and one when your auction ends unsold.** The game does not tell about an undercut, so that sound comes when Check
  prices, Check all or a scan finds it, once a minute at most. Items you keep or ignore make none. Both sounds are on, also after an update, and each has
  a switch in Settings → Alerts.
- **The buttons Quick, Best and Patient tell their price.** Hover one in Selling, Sell or Simple mode to see what it would ask for the
  selected item now, how likely that sells and in how many hours, or on how many of the last days the item was at that price.

### Fixed

- **A full scan starts only when you press the button.** The setting Repeat full scans while the auction house is open is gone with
  all it did. A scan it started could end up without an answer, because the server allows one in 15 minutes for the whole account.
- **The Full scan button counts down after another addon's scan too.** It shows the time that is left and offers Quick scan meanwhile,
  and its hint names the addon. Forever Flip used to join such a scan and read it as its own, so a scan seemed to start by itself and stop
  halfway. Now it leaves it alone.
- **Stop scan ends the scan for good.** It could go on when you opened the auction house again.
- **Quick, Best and Patient ask different prices when there is a reason to.** Patient was judged by what sells within one listing of a day at most, so for
  most items it had no higher price to offer, and Best looked at three or four prices only. Now Quick wants the money soon and goes in front of
  a small cheap lot when that sells sooner. Best brings the most from one listing and often stands just under a higher seller.
  Patient asks a price that likely sells if you post again for three days, or one the item was at on half of the last 14 days. When
  nothing backs a higher price the modes still agree, and the hint says so.
- **The word for Best fits its button in Ukrainian.** The price row on Selling cut it off.
- **You can paste a scan again after a broken import.** An empty scan could count as received and keep out the complete one.
  A repeated message can no longer join missing parts. A section with a different auction house or the wrong item count
  cannot complete a shared scan.
- **Cancel undercut and Answer next pass over items you keep or ignore.** They cancelled such an auction and you lost the deposit, though Post next and
  Post all would not put the item up again. The auction stays on Undercuts with the word kept or ignored, and you can still answer it there
  yourself. An ignored item you bought to resell is answered as before.
- **Sell junk leaves grey boxes you have not opened.** Only Sell to vendor did.
- **Remove purchase no longer marks stock you bought later as sold.** If you had sold the item before you bought more of it, the later purchase took
  over that sale: the journal showed it as sold out while its units were in your bags, and their real sale was missing from the row. A sale now
  goes only to units you had by then.
- **A deposit lost on a purchase you remove counts on the day you lost it.** The item's profit had it and no day did, so the days in Analytics
  added up to more than the items.
- **Remove purchase keeps what you crafted or disenchanted later.** If you made more of the same item after that purchase, those units could vanish
  from your stock. The units a craft used up count too, so the price of the removed purchase no longer stays on the ones you have left. Things
  you made from the item in between keep the cost they had.
- **Buy here, sell on the auction house offers whole lots.** A merchant sells some goods five at a time, and the button could say Buy 7.
  Less than one lot for a day of sales is not offered.
- **The Buy list of Simple mode follows your settings in Settings → Buying.** It also listed offers from the strategies you had switched
  off under Strategies in All and offers that Filters for Deals hides. The Buy next key now passes over the hidden offers there too. Check all also
  checks the offers that Only deals ready to buy hides, and an empty list names the filter that hides the rest.
- **On Retail the tooltip shows what disenchanting brings at the lowest price of the materials now.** The line AH lower price under Disenchant never
  appeared there.
- **Auction mail says Won bid for an auction without a buyout.** It said Bought. The addon remembers a bid for two days, so a letter you open
  later than that still says Bought.
- **Two messages about a character's saved records are in Ukrainian.** They came in English.
- **The tooltip title shows the auction house's name in Ukrainian.** On an English client every letter of it was an empty square, because the title
  was drawn with only the English part of the game's font. Results on the Analytics page of Classic had the same squares.
- **Classic writes the auction house's name in capitals in Ukrainian too.** Only its first letters were large.
- **The dots between values are dots in Ukrainian.** The game's Cyrillic font has no such sign, so the line of a running scan and other texts in
  Classic showed empty squares, and so did the arrows in four messages. The dots are a little larger now, in Modern too.
- **Between houses names its items in Classic.** After a login or `/reload` the rows had only an icon, because the page did not ask for a name again
  once the game had loaded the item.
- **Gear shows its proper name and the colour of its quality.** My bids could list "sacred cloth leggings" in small white letters, because the bid was
  sent before the game had loaded the item. Gear in My list, the journal and the hidden items was white too.
- **Buy keeps the prices you searched for while you look at another tab.** After a visit to Auctions the list went back to your last full scan: a
  scroll found at 2s 10c stood there for 2s 46c, and some items were gone. An answer that arrives behind another tab is kept now too. Before a search
  the line under the list says that these are saved prices.
- **An item found by a full scan is listed on Buy at its lowest price.** Offers from Deals stood there at the average of all their lots.
- **The number beside a category on Buy says when it is not the whole number.** The auction house sends its list page by page, so Ammo could say 1
  where the category held 22. Such a count has a + until you scroll down to the last page.
- **The large icon of an item tooltip no longer covers the Available column on Buy.** Beside a row it stands above the tooltip now.
- **The numbers on the Levelling and Crafting tabs follow the page.** Levelling still said 30 steps after you planned a route of 37.
- **The hint of a setting no longer covers its open list.** On Levelling the hint of Route hid the choice Fastest.
- **Materials on Levelling name the reserve.** The recipes under a material added up to less than Need, because the plan buys some more for crafts
  that give no skill point. That part has a line of its own.
- **Last full scan in Settings → Data is the scan of this auction house.** It showed when your account last asked for a scan anywhere, so it could say 22
  hours where the menu said 25.
- **More messages are in Ukrainian.** The note about offers hidden by Minimum sale chance and five other texts came in English.
- **A few messages say what happened.** After the auction house threw a request away, or in Classic after you cancelled a queued scan, you saw a word
  such as scan_cancelled.

### Changed

- **A full scan takes more memory until the next one or a `/reload`,** about 8 to 11 MB for a large house, because any scan can be sent to the
  community now.
- **The addon holds less memory while you stay at the auction house after a full scan.** A minute after the scan it packs the item records away, which
  it used to do only once you left. On a house of 243,000 auctions it held 158 MB 17 minutes after the scan where it held 281 MB, measured outside
  the game. The scan itself works about half a second longer.
- **The Buy list of Simple mode costs less while nothing changes.** Its countdowns move every second, and every second all offers went through
  the filters again. Now that happens after a change and every ten seconds. With 5,300 offers a quiet minute took 0.26 seconds of work instead of 0.67.
- **The item tooltip in Classic has one line beside its title and its X.** It had two.

### Development

- **Developer builds can run checks in the game with `/ff qa on` and `/ff qa run all`.**
  Copy the session with `/ff qa export` before a reload. The release build leaves QA off.
- **The release job runs the addon tests on the tag before building Sync.** The simulated auction house now waits for
  the request hook before returning another addon's scan, so the hook can read the previous list.
- A scan keeps the daily prices behind a Sale chance (`saleBooks`, `quote.history`) as one string for each item. They were 94,000 small tables,
  36 MB of the saving above. Books saved earlier still load.
- A redraw checks the figures of a market reset once and asks the cheap limits first, and a scan writes the daily prices without a call for each number.
  In the simulated client a redraw takes 6 to 8% less and a full scan 6% less, with the same deals and saved file.
- Outside Deals the number beside Deals can be about two seconds old, because counting every deal took most of a redraw of Settings. A new scan, a deal
  that left and a change of auction house still show at once.
- The check of an old list (`Deals.quickCheck`) and the `auto` source of a search are gone, because nothing started them any more. So are 28 translations
  of texts the addon no longer shows.

## [3.9.0-beta.1] - 2026-12-26

### Added

- **Deals clears itself after you leave the auction house,** because an old list held lots that had already sold. Offers stay for 3 minutes after you
  close it, and reopening the same house in time keeps them. Quitting the game or opening another house clears them at once. `/reload` and
  changing characters leave the timer running. Bids and All lose their offers too. My bids, your stock and the price history stay, and you can
  still sell and send your scan. The minutes and a switch for each case are in Settings, Scanning, **Saved deals**.
- **Update from history works out the market lists and Between houses from saved prices** without searching the auction house. The button is in Analytics,
  By item, Market, in Advisor, Houses and in Between houses.
- **Buy materials lets you choose the auction house or a merchant** for what both sell. It starts on the cheaper.
- **A "?" names a merchant who sells the material.** A click puts a pin on the map. The addon knows one general supplier in each
  capital and remembers the merchants you visit.
- **Always open on the panel beside the profession window** turns the panel off where you see it. The switch was only under Settings, Tooltips,
  where a player could not find it, and Settings opens only at the auction house. Turn it off and the panel stays closed from your next
  visit on. Settings, Tooltips, Professions turns it back on.

### Changed

- **Your scans go to other players only when you click.** The switch that sent every full scan to the guild is gone, and a place in the realm channel
  no longer offers your scans there. In Settings, Scanning press **Server**, **Guild** or **Group**, or type a player's name and press Send. Server
  offers the scan once and sends it if somebody asks within seven seconds. You may get fewer scans from others too, because they also have to press it.
- **Deals no longer searches the auction house on a timer.** The setting Check deals automatically is gone, and so is the check that asked about an old
  list every two minutes. Select a deal or press **Check all**. Quick scan and the sniper still check what they find.
- **The market lists and Between houses are worked out after a full scan and not when you open them.** Each page says when that was, and
  "Update pending" when newer prices came from another player or from Sync. A quick scan updates the items whose prices it confirms. After login or
  `/reload` the pages stay empty until a full scan or **Update from history**.
- **A full scan takes less memory.** The addon keeps the lots of a scan in a shorter form and packs them once you close the auction house.
- **DEV MODE stands on the left while detailed traces are on.** It stays through `/reload` and turns off when you quit the game.
- **The filters for All now work on every page of Deals except Crafting and Levelling.** Only deals ready to buy, Hide resales with limited data,
  Minimum sale chance and Maximum deal cost also hold on Resale, Market reset, Bids, To vendor, Between houses and Disenchant, because a deal you
  did not want in All came back on its own page. The numbers in the menu, Buy first and Buy next follow them, and the line under the
  table says what is hidden. Your shopping list is not filtered. A profile sets some of them, so a page can be shorter than
  before: Balanced asks for a 60% Sale chance. Change them in Settings, Buying, **Filters for Deals**.
- **Less proven is gone from Deals.** A deal your loosened checks let in stands in the list by its profit, so a list sorted by profit no longer
  starts over halfway down. Est./day, Qty and Sale chance show what the label said. **Buy next** goes by the same order.
  A deal over your gold or spending limits still says so, and Buy next skips it.
- **A fake price no longer makes a deal.** Jouster's Chestplate sold for 1g, one lot stood at 90g, and Deals offered to buy six and sell
  them just under 90g. A lot over 3 times the usual price is now ignored on Deals, the Sell page and in the tooltip, also with
  **Ignore prices above** at 0. An item that long cost more, or that buyers paid more for, has a higher line. The Price history window shows such prices in red.
- **Listed now, by price scrolls to the dearest lot.** The Price history window stopped at the 18th price. Use the mouse wheel or the scrollbar.
- **Deals shows one Sale chance for everything you have to sell.** It counts the units you buy and any stock you already
  hold at the proposed price. The cheaper lots you buy leave the queue. Sort by **Sale chance** or type `chance>50`
  to keep deals above 50%. The Expected figure uses the same chance.
- **Selling shows your price and Sale chance as you edit the listing.** Best can pick a price between Quick
  and Patient. Type your own price to clear the price selection. Changing the duration keeps that price.
- **In Selling, Best judges each price by the time it would be listed for.** It compared prices by their chance over 24 hours and could then post one for 2 hours,
  where that price hardly sells. Hover **Best** beside Duration to see the Sale chance, the deposit and the expected loss for each listing time.
- **The selected Selling row now matches its posting preview.** A Vendor route no longer leaves its vendor price
  and 100% chance in the row while the bottom bar shows an auction price for the selected duration.
- **Deals uses Best for both price and duration on resales.** Changing the Selling form leaves Deals alone.
  In Undercuts, Wait uses the time left.
- **Undercuts counts buyers who clear the cheaper lots.** The page shows the chance that the whole lot sells
  and how many units you can expect to sell if only part of it goes.
- **Est./day above the usual price is much lower.** It fell only in proportion to the price and said 5 to 20 times what sold. It now follows
  what the item sold while it stood that high. Resales above the usual price are offered in smaller quantities or not at all.
- **Each post remembers the chance of selling the whole lot and the time you listed it for.** Analytics uses that
  time when it checks what sold. Your old journal entries keep their original forecasts.
- **Post is on only when a click will post.** Right after the price check the auction house is not ready for the next message yet, and Post
  could already be pressed: the click was refused and you had to press again. Post now stays grey for that moment and turns on by itself. With the
  pointer on it Check all and the sniper wait for up to 10 seconds, so it does not go grey again before you click. This holds for Post,
  Post next and Post all in Modern, Classic and Simple mode.
- **Between houses shows its direction in the bottom bar,** for example Alliance AH > Neutral AH and the bag slots, before a trip too.
  **Other direction** stands beside it and not behind the **…** button.
- **The bottom bar of My auctions has room for its sums.** Refresh, Check prices and Search are gone from the Modern window, because they cut
  the line off. **Check all** over the table checks your auctions, and the list loads by itself once a minute and after each post or cancel.
- **Logging out and `/reload` after a visit to the auction house take less time** once you have been away from it for about a minute, because the prices
  the scan touched are now packed for the save file while you walk around. On a save with 69,000 prices the addon's part went from 1.8 to 0.2 seconds
  outside the game. If you log out right at the auctioneer it takes as long as before. The first logout after this update can take
  a little longer, once.
- **The auction house opens with less of a hitch,** because the prices of the listed deals are kept together and nothing else has to be unpacked.
- **A full scan asks the game about fewer items from the second one on.** The addon remembers which items are commodities or plain items until the
  game is updated, so it reads those without waiting for the game to load them. Gear is still asked for.
- **A levelling plan is worked out in about half the time.** A press on Plan stopped the game for up to a tenth of a second for
  Leatherworking, Tailoring and Blacksmithing. The plans are the same.
- **Moving the pointer from item to item no longer makes the game stutter when your recipes are many.** For its cost to make, the tooltip
  worked out every recipe saved from your profession windows. With 692 recipes that took about 70 ms for each new item, measured outside the
  game. It now works out only the recipes that make or use the item, in about 1 ms. Crafting and Selling keep their recipe figures
  while no price changes. The costs and profits are the same.
- **Advisor, Gathering is drawn about ten times faster,** because it prices each material once and only for recipes that use what you gather.
- **A friend coming online or a looted item no longer makes the open page work everything out again.** The addon now ignores chat lines that are not
  about an auction. Your bags, gold and casts still refresh the page, but they leave the recipe prices alone.
- **One long frame right after login is gone.** The addon read the names of all saved prices at once there and now spreads them over frames.
- **The filter over Deals answers faster when it asks for Sale chance or Est./day together with something else,** such as `day>2 qty>1`. It checks the
  figures a deal already has first and works out Sale chance and Est./day only for the deals that are left. The order you type them in does not matter. The
  list is the same.
- **The first item you point at a second or two after login or `/reload` holds the game up less.** The addon was already reading the
  prices for Est./day at that moment and started again from the beginning. It now reads on from where it was.

### Fixed

- **A chart left on 24 H no longer looks empty for an item with prices by day only.** The 7 day prices of Sync have no hours, so such an item showed one
  dot or nothing. Its chart now opens on 7 D, or on 30 D when the week has nothing either. Your choice stays for the next item, and a click on
  24 H still shows the last day.
- **A deal nobody was seen buying has a Sale chance too.** It showed a dash there while Est./day had a figure. It now goes by the same source: the site's
  sales of the month, similar items or how often its listings go. The figure has a `~`, and 0% means that similar items did not sell either.
- **Deals that appear when you switch to a looser profile show their Sale chance at once.** After a switch to All Deals most new rows had a dash
  there until the next full scan, because the scan kept what the figure needs only for the deals your old profile let through.
- **Sorting Deals by Sale chance or Est./day no longer freezes the game for a moment.** The figures of a long list are worked out over several
  frames, and the rows keep their order until all of them are known.
- **Work in the background is no longer three times slower with the game's frame limit on.** With the window in the background at 8 frames a
  second the addon took each long frame for a slow computer and did almost nothing in it.
- **Materials you made into something else no longer look unsold.** Cloth made into bolts stood in the Journal as 0 of 60 sold for good. Its row
  now says **Used**, and choosing it tells what it became. The bolts carry what the cloth cost, with the deposits lost on it, so the profit
  shows when they sell. This holds along a chain too, such as cloth, bolt, bag.
- **A run of the same craft is one row.** Sixty bolts made in a row were sixty rows and sixty journal entries, and they pushed your trades out of
  the journal. What you made before is joined into one row as well. The entries it left in the journal stay.
- **An enchant put on an item uses its dust and shards up.** They stayed in your stock as if you could still sell them. Open your
  Enchanting window once so that the addon learns those recipes.
- **Thread, vials, flux and dyes count in the cost of a craft** wherever you buy them. Before, only a purchase with the addon's own Buy did.
- **Profit by strategy leaves out materials you used.** They counted as sold at cost, which pulled the return of Resale toward zero.
- **Skip weapons and armor keeps them out of Deals.** The switches under **Kinds of items** in **Settings → Sniper** told only the sniper and the
  quick scan, so after a full scan the items were still in All and on the strategy pages. Now the lists, their counts, Check all, Buy next, Buy
  first, the Simple window and the plan of the Advisor leave them out. Turn the switch off and they are back without a scan. Disenchant still
  lists its gear, and what is on your shopping list stays.
- **Picking an item to sell fills in all of it** when your listing cap has room for only some. The button asks you to approve.
- **Sells in no longer shows an endless number of days** for an item with next to no sales. Past a year it says so.
- **The Classic tooltip fits its lines to the font it is shown in.** With another font from ElvUI or a similar addon the line under
  the Forever Flip header was measured in the game's own font and came out too short or too long.
- **Deals, All lists a lot of a Between houses trip once.** When the last full scan also had a lead for the item, All showed that
  lead as a second row beside the trip.
- **A deal in Classic says when its numbers cannot be trusted yet.** Status and the lines of the selected deal now tell that the deposit is
  still unknown, that changed limits need a new check or that a check failed. Before, the old profit stayed on screen without a word. The selected
  market reset also shows the same Sale chance as its row.
- **Selling in Classic explains as much as in Modern.** It says what you bought the item for, why part of a stack stays in your bags and that your
  own lot is the cheapest. You can choose between the auction house and a vendor for an item bought for a strategy too, and it no
  longer calls an item a vendor deal once the auction house pays more.
- **The Classic tooltip no longer mixes up two stacks of one item.** Moving from a stack of 5 to one of 20 within two seconds kept the vendor
  price of the 5. The tooltip also names a price war and finds a resale that stands behind another deal of the item.
- **The empty Resale and Market reset pages in Classic give today's reasons.** They named rules that had changed since.

### Development

- `/ff trace stats` counts the wait for item data apart from reading the rows (`scan.items.s`) and has the whole wait from the click to the deals (`scan.total.s`).
- `autoVerify` and `shareAuto` stay in the saved settings so older profiles load, but nothing acts on them.
- DEV traces have new lines: `scan.waits` and `scan.waited` (which items a scan waited for), `frame.limit` and `frame.gap` (whether a long frame
  was the game, other addons or Forever Flip), `rest.done` (records packed while idle) and `houses.compare` (why a comparison started).
  `tooltip.ms` is the time of each tooltip worked out anew. `item.queue.visible.ms` and `item.queue.ms` are how long items on the screen and
  the others waited before the addon asked the game for them, and `icon.late.ms` how long the game had not drawn an icon it was given.
- The Patient price on For sale reads only the 14-day median. It worked out the whole market reference of an item several times a redraw, so
  a redraw with 11 goods in the bags now allocates 402 KB where it took 566 KB, measured outside the game.
- Three large files are split by subject: `Deals.lua` (`DealChance.lua`, `DealBatch.lua`), `Trade.lua` (`TradePrice.lua`, `TradeOwned.lua`,
  `TradeBooks.lua`, `TradeFight.lua`, `TradeVendor.lua`) and `UIDeals.lua` (`UIInsight.lua`, `UIShopList.lua`, `UIBids.lua`). The game
  has to be restarted once to load the new files. With `/reload` the addon says so and leaves the saved data alone.
- What Deals, All shows is worked out in `DealAll.lua` (`F.DealAll`), without the window.
- The words and rules of a deal, a sale and a tooltip are written once for both windows, which took 1,270 lines out of Classic.
  `test_classic_rules.py` fails when Classic writes a function again that it keeps from Modern, and `test_classic_keep.py` when it can
  reach a call of a function it removed.
- `filesMissing` in `Core.lua` names something of each file added since the release. A test reads the list of files off the release's tag.

## [3.8.0] - 2026-12-25

**Merry Christmas.** This is the Forever Flip Christmas update: until 4 January the coin wears snow, and Analytics shows your 2026 in gold.

**Forever Flip 0x38 + Sync 0xAF** brings the changes since 0x37 to the stable channel.
[Compare the two releases](https://github.com/ErorNya/ForeverFlip/compare/v3.7.0...v3.8.0). The betas have their own notes:
[0x38b](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.8.0-beta.1) and
[0x38b2](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.8.0-beta.2).

### Upgrading from 0x37 or a beta

1. Exit WoW and quit Sync from the tray. Back up the addon folder and each account's
   `WTF/Account/<ACCOUNT>/SavedVariables/` folder.
2. If you use Sync, update **ForeverFlipSync.exe** first. Then replace `Interface/AddOns/ForeverFlip` with the folder from
   **ForeverFlip-3.8.0.zip** or let Sync install it.
3. Start WoW again. `/reload` does not load the new files. Check `/ff diag` for `3.8.0`.

Your settings, journal, stock and price history stay. Keep your backup: 0x37 and older cannot read the compressed price history and show
none until you update again.

### New since 0x37, first out in the betas

- **Deals appear about twice as soon after a full scan,** because the auctions are read while they arrive.
- **Sure is no longer far too low,** so more resales pass your Minimum Sure.
- **The merchant window has Sell junk,** and Alt + Left-click on an item in your bags keeps it.
- **Filter Deals** by a name or by a rule such as `>5g`, `cost<20g` or `sure>80`.
- **Disenchant deals show the chance of a loss,** and **Disenchant risk** sets the highest one you accept.
- **Levelling uses today's recipes.** The game had changed the materials of 219 of them.
- **The saved file is about half the size** if your game client can compress it, and logging in no longer reads the whole price history.

### Sync 0xAF

- **Sync can update itself.** Switch on **Auto-update Sync** in its settings, and it downloads, checks and starts a new version without a click.
  It is off by default.
- **A new Sync is tried before it replaces yours,** and one that keeps breaking off is taken back.
- **Copy saved game data daily** keeps the last five copies of `ForeverFlip.lua`. It is off by default.
- **Report a problem** can write one zip with the log and the settings, without names and tokens.

The rest is in [Sync's changelog](https://github.com/ErorNya/ForeverFlipSync/blob/v3.8.0/CHANGELOG.md).

### Added

- **Winter from 25 December to 4 January.** The Forever Flip coin wears snow, a few snowflakes stand still in the header of the Modern window,
  and the minimap button's tooltip greets you. Your first sale of 25 December gets one line in chat, and your first login from 1 January gets
  one with the profit of 2026. Switch all of it off under Settings, Interface, Winter look. The switch is there only on these days.
- **Advisor, Plan tells you to sell your Winter Veil goods**: Gingerbread Cookie, Egg Nog, Holiday Spices and Holiday Spirits. Winter Veil lasts
  until 2 January, and few buy them after it. From 31 December to 4 January the addon no longer offers them for Resale, Market reset or
  Between houses, because you could be left holding them. Until 2 January their tooltip says when to sell too.
- **2026 in gold** on Analytics shows your profit since you installed Forever Flip, the number of sales, the best day and the best item, for all
  your characters on the realm. **Copy text** gives it as plain text to paste on Discord. It is there until 4 January.
- **A panel beside the profession window** shows what the chosen recipe costs to make, what the product sells at, the profit and how many
  sell a day. **Add missing** puts the materials you lack on the shopping list, and vials or thread then wait for you in the merchant window.
  Switch it off under Settings, Tooltips, Professions.
- **Keep a number of products in stock.** Set it in the same panel. The addon counts the bags, bank, mail and auctions of all your characters
  on the realm. When you have fewer, Advisor, Plan says so and **Restock** on the Crafting page opens the materials for all the missing crafts.
- **Advisor, To learn** lists the recipes your skill already allows, by the profit of a craft, with what learning one costs and after
  how many crafts it has paid for itself. It covers WoW Forever only.
- **Cooldowns of all your characters** are in Advisor, Plan: which transmute or Mooncloth is ready, on whom, and what it brings. Open each
  character's profession window once.
- **Settings, Deal checks shows every check that decides which offers become deals.** They were built in, so you could not see why an offer
  was missing. The page has the sales a day, the days of sales to buy, the least Sure of a reset, the time left of a bid and the rest, by strategy.
  How many lots of an item a full scan keeps is on Scanning. An update keeps the values the checks had, so your list stays the same.
- **Trading profiles were rebuilt and set every number and switch** of Profile, Buying, Deal checks and Selling, and Lots kept on Scanning.
  Before, some settings kept what you had, so the same profile gave two players different deals. Balanced has the same numbers as before. If you use
  Opportunity, Capital guard or Vendor hunter and never changed a number, yours moves to the new ones at the first login and the chat says so.
  If you did change one, all your numbers stay and Settings says Custom. Vendor hunter lists every lot a merchant pays more for, from 1c.
- **Capital guard and Vendor hunter show deals in All again.** They turned on Only deals ready to buy and Hide resales with limited data and asked for
  80% and 90% Sure, which together hid every row. Now no profile turns those two filters on, and none asks for more than 60% Sure.
- **Eight settings are marked Exclusive.** Every profile turns them on, All Deals too, because without them the profit is not real or you could not use
  what you buy. An example is a resale price nobody was seen paying. You can turn one off yourself.
- **A deal that misses a check says so.** It reads Less proven, stands under the others and names the checks it misses. With **Hide what you cannot
  afford** off, resales and resets over your gold are listed as well. Buy, alerts and the Buy next key leave them alone.
- **The sniper has a page of its own in Settings.** Set the lowest and highest unit price, the least units on sale and the kinds of
  items to skip, so the checks go to what you trade. Your shopping list is still looked for.
- **Remove purchase in the Journal** takes out a purchase you never made. Your stock, the later sales and the profits are worked out again
  without it. The addon asks first and keeps the removed entry in the saved file.
- **Gold over time** on Analytics shows the gold of all your characters by day with the stock at cost on top, so buying stock does not look like a
  loss.
- **My auctions shows your auctions in the other house** on WoW Forever, greyed, with how long ago you saw them. It also says when a
  sold auction's gold comes and how much your deposits hold.
- **The hover of Cancel auction names the deposit and the fee** you lose, before the click. Undercuts says when the cheaper lots end.
- **The merchant window shows what your shopping list wants there**, when the merchant asks no more than your price. Units bought count the
  list down.
- **Disenchant at a merchant.** Gear you cannot use gets a Disenchant button when its materials are worth more than the merchant pays and you can
  disenchant.
- **Item tooltips show the cost to make** the product of a recipe you know, and the profit or loss.
- **A word in Settings finds the setting.** Type it under the menu and click the one you meant.
- **Levelling plans Cooking and Mining.** Open a trainer's window once and the plan uses that trainer's price and name.
- **The chat warns at login before auction mail is deleted**, when one of your characters has three days or less to take it.
- **Alt + Left-click allows or forbids selling and posting an item at the auction house and a mailbox too,** in your bags and on the rows of Forever Flip's
  own lists. It is ready under Settings, Shortcuts, where you can set another click with Alt or a key: point at the item and press it. Where Auctionator,
  Goldwright, Auctioneer, aux or Postal uses the same click, it is left to that addon. The item's tooltip names your shortcut.
- **Shortcuts shows what you hold while it waits for a key,** and takes mouse buttons, the wheel and a gamepad. When the game refuses a shortcut, the page
  says so.
- **Buy has a Level column** between the name and the number available, where the game's own list has it: Level for weapons, armor and consumables, Slots
  for containers and Skill for recipes. Click its heading to sort.

### Changed

- **Est./day and Sure were measured against ten days of real sales and corrected.** A lot that disappears whole now counts as 0.85 of a sale in
  Est./day, because at half the figures added up to 57 to 79% of what sold. Sure still counts it as half, which was more accurate there. Figures from
  other players' scans depend on the kind of item: 75% of the units gone from a commodity were sold, but only 30% of gear.
- **Market reset uses the site's sales** like an ordinary resale does. It went by your own scans alone, so without two of them close together every
  reset was one speculative unit, and resets of goods that sell well were refused.
- **Scans reach other players about three times sooner.** A house of 34,000 items now takes about 1,300 messages. In 0x38b2 it took
  3,500, and 0x37 could not send it. That is about 20 minutes for the guild, a group or the realm channel, where it was an hour, and under 10 to one
  player outside instances, because whispers may go faster. Prices of materials, consumables and other goods sold by the unit go first and are there after 2 to 4 minutes. The addon
  reads each section as it arrives, so a transfer that breaks off keeps what came. Both players need 0x38, and prices arrive within 1% of the
  sender's. Older versions get the scan as before, after the others.
- **A scan is no longer sent to a player who has it already** or does not accept shared scans. The addon asks first, and tells you when it sent nothing.
- **Quick scan compares gear with its own version only.** The auction house says which version of an item a price belongs to, and the
  addon still compared the price with every version it knew. A cheap version no longer counts as a find because a dear one
  sells well, and a resale of the right version is listed at once. This was also most of the scan's work: on a copy of a real house it now
  takes a third of the time.
- **Craft on Selling takes only what sells in a day.** The advice was the same for one bar and for 200, so a slow product took them all. Craft (12)
  now means 12 of them, and the rest gets the next best way.
- **Epics above item level 60 count as one Nexus Crystal.** The addon counted one and a half, but the disenchants players logged gave one, so
  such deals looked better than they are.

### Fixed

- **Market reset leaves out resets that will hardly sell.** Least Sure and Skip resets that lose gold did not look at a chance that is only an
  estimate, marked ~, so Capital guard listed resets with 2% Sure although it asks for 30%. On a real scan its list went from 113 resets to 69.
- **Minimum Sure also hides Between houses rows in All.** Of 11 such rows on that scan, 8 were below the 60% that Capital guard sets.
- **Retail has one auction house again.** Since the game's update 12.1.7 the addon took Retail for WoW Forever and kept Alliance and Horde
  prices apart, and Sync refused the scans. The prices, records and kept scans of both sides are joined at the first login.
- **The addon's keys and its button in the addon menu say to restart the game** when a new version was installed while it ran.
  Scan, Post and that button gave an error.
- **References off also takes the 30-day trend lines out of the Modern tooltip,** as it does in Classic 3.5.
- **Item tooltips no longer stop the game for a moment.** Over gear without an auction price, such as soulbound gear, the addon read its whole price
  history, about once a minute and also away from the auction house. The first item you pointed at after a login could do the same. It now
  reads the history once after the login, a little in each frame. On copies of real saves such a tooltip took about 100 ms and now takes about 5.
- **Pasting a friend's scan no longer hangs the game.** A scan of a large house is one line of 2 MB. The game put it into the text box letter by
  letter, and after that the addon read all of its 34,000 items in one go. The window now takes the text without showing it, says how
  many characters came, and reads the items a little in each frame. A message says when the prices are in.
- **A scan exported as text can be imported again.** The game's text box dropped two characters before the scan's time from everything you
  copied, so the other player was told the text is not a Forever Flip scan. The addon now writes them so that they are copied, and it also reads
  texts from older versions that lack them. A house over 1.2 MB is exported packed, about half as long, and the other player needs 0x38 or newer
  to read it.
- **Pages draw faster with a Minimum Sure and thousands of deals.** Every redraw of any page worked out again which resales All may show, for the
  count beside it. The count now keeps its last answers and renews them between redraws, so it can be a few seconds behind. With 3,150
  deals the My items page took about 75 ms to draw after each new item, and now takes about 8.
- **A second scan soon after the first no longer empties the resale list.** Your own two scans took over from the site's days of sales, saw nobody buy in
  those minutes, and nearly every resale went: a house with 865 of them was left with one. The site's figures now stay until your scans have
  watched the item for longer.
- **Sales between your scans are counted right.** Several lots of a commodity could each look bought in part, which made 2.7 times the real sales, and
  any new lot of the same size made a sold one look posted again, so gear showed half of its sales and other items a quarter. Raw scans you kept
  are counted again once, and without them the old counts fade within days.
- **An ending of gear seen for the first time is judged by its own history at once.** Until the next login about 2,700 of 27,600 kinds of gear had
  neither prices nor sales, so their deals were missing.
- **The addon holds less memory after a full scan.** It kept the scan's item records unpacked for five minutes. They are now packed as
  soon as the deals are shown, 36 MB less on a copy of a real house.
- **Between houses shows its rows soon after a full scan.** The page stood on "Comparing auction houses" for minutes, because the
  addon first packed the scan's 30,000 items and that took all the time it has in a frame. The open page now goes first.
- **The counts in the Deals menu follow a new scan on every page.** Bids, Between houses, Crafting and Leveling kept the numbers of the scan before,
  until you clicked a page of the menu.
- **A purchase in the Journal shows the tooltip of the item you bought.** Ranger Boots of the Bandit had the tooltip of plain Ranger Boots,
  without the bonuses. The other pages show the right version too, once the addon has seen it at the auction house.
- **Buy keeps the count you saw.** An item could show 24 available, then 10 after Back, because the list mixed the live answer with the last full
  scan. Back now leaves the number its auctions had, and a search by the sniper no longer returns the list to the old scan.
- **My auctions tells the units in the tooltip,** where it said "Available nil", and the message that data is unavailable goes once the
  data arrives.
- **Advisor no longer counts gold for units you keep.** The plan's line about posting took everything in the bags, also what your reserve
  and listing limits hold back.
- **A scan sent to a name nobody has stops at once and says so.** The addon went on through the whole scan, and the game wrote "No player
  named..." in the chat for each message. In WoW Forever write the surname too.
- **A disenchant near an Arcane Salvager no longer changes the averages.** The extra material went into what the item is expected to give.
  Such a result is now told in the chat and kept apart.
- **Retail books a craft from better materials.** Only the first quality of each material was looked for, so crafts from the others stayed
  out of the stock.
- **A Free Trial account is told why nothing opens.** The game closes the auction house to these accounts and to those without game time, and the
  addon said nothing.
- **Listed now, by price is filled after a full scan.** The list in Price history read only a price check of the last five minutes or raw scans saved for Sync, so
  without either it said that nothing is listed. It now shows the auctions of your last full scan, after `/reload` too, or a newer price check.
- **Buy shows a name as soon as the game has it.** The game answers a search before it has loaded every item, and such rows kept the item's number until
  the next search. They now say that the item is loading and get the name when it arrives.
- **An empty To vendor page no longer says that its deals pass your current limits.** It gave the scan's count of vendor deals beside limits you had changed since. It
  now says that your limits have changed or the lots are gone.
- **One broken part no longer stops the rest of the addon.** An error in one step of login, or of opening or closing the auction
  house, stopped every later step, so a broken mail hook also lost the tooltips. Each step now runs on its own, and its error still
  goes into `/ff bug`.

### Development

- `/ff client` also sends 30 whispers to your own character and tells how many came back, how fast and whether every byte did.
- `tools/make_static.py` writes the Cooking and Mining recipes and the station a recipe needs into `RecipeBook.lua`.
- `tests/saves/3.8.0-beta.2.lua.gz` joins the saves an update is tested with.
- `Core/Data.lua` had used 183 of the 200 local variables Lua allows in a file, so the packing of the price history moved to
  `Core/History.lua`. A test fails once a file has fewer than 10 left.
- `devflow check` and CI read the Lua with luacheck (`.luacheckrc`), which catches a misspelt game name, a missing `local` and a value
  nothing reads.

## [3.8.0-beta.2] - 2026-12-24

### Added

- **Only with a profit** under the Crafting list shows only the recipes that bring more than their materials cost now. The
  choice is kept.
- **Selling shows Sure for Craft and Disenchant.** Those rows had a dash. A Craft row now shows the chance of the product and a
  Disenchant row the chance of the materials. Sells at shows what the materials are worth, where it said "No price" before.
- **To vendor suggests trying one unit first** while no merchant has paid you for an item. Item data also prices things merchants
  refuse, and a whole stack of those stays with you. **Shift-click Buy** takes a single unit. If you already have one, the deal says to
  sell it first. The suggestion goes once a merchant has paid, and a plain click on Buy still takes the whole offer.
- **Disenchant deals show the chance of a loss**, because the profit is an average and a single item can bring one dust. It is worked
  out from every result the item can give at today's material prices, with your own disenchants mixed in. The deal's text and tooltip name
  it, for all the items of the deal and for one, and Sure on these rows is the chance to get your money back. **Disenchant risk**
  under Settings, Profile, Resale limits sets the highest chance you accept. A deal then stops before the lot that breaks it, and a
  riskier item is only listed for review. There is no limit until you set one. On Retail, uncommon Midnight gear shows no chance until
  you have disenchanted 15 of its kind, because only its average is known.

### Changed

- **Protect reserved stock is gone from Settings, Selling.** Keep in bags at 0 does the same. If you had the switch off, your Keep in
  bags is now 0, also in My profiles, so the same quantities are posted as before. Opportunity shows 0% for the same reason: its
  switch was off, so its 5% never applied.
- **The setup comes before the addon's window, also after an update.** Only the setup shows when you open the auction house, and
  the window opens once you finish or close it. If you walk away in the middle, the setup comes again on the next visit.
- **Buy materials lists everything the plan takes.** Need is a column of its own, and each row says how much lies in the bank or
  the mail, what you make yourself and what a merchant sells for less. Only what is worth buying at the auction house
  is bought there. The merchant's part has its own sum.

### Fixed

- **Levelling and the "make it" prices use what recipes take today.** The game changed the materials of 219 recipes and the addon still had
  the old amounts, 101 of them in Tailoring. A Flask of the Titans now counts 20 Gromsblood and 6 Stonescale Oil, not 30 and 10. Two bandages no
  item in the game teaches are gone, and Centaur Hoofwarmers are new. The Crafting page was right, because it reads your own recipes.
- **Levelling no longer plans recipes with a cooldown.** With cheap Felcloth it told a tailor to make 61 Mooncloth in a row, which takes
  eight months. Mooncloth, the transmutes and the Refined Scale of Onyxia are now neither steps nor a way to get a material.
- **The goblin auctioneers outside the three goblin towns count as the neutral house.** In the Barrens, for example, neutral prices went
  into your faction's history and deals counted a 5% cut where the house takes 15%.
- **A price typed as 1,250g means 1,250 gold.** The comma was read as a decimal point, so the field became 1 gold 25 silver.
- **The sale sound and the outbid alarm work at the auction house.** The game now writes those chat lines itself and does not tell
  addons, so there was no sound and My auctions waited for its next refresh. An expired auction refreshes the list too, and an
  outbid is matched to the very auction you bid on.
- **A deposit you cannot pay is said before you post.** The post was sent and ten seconds later the addon wrote that the server did not
  confirm it. The line now names the deposit and your gold, and how many units you can pay for. Post all says how many
  items are left.
- **Disenchant bought waits while your bags are full.** The materials would have had no room, so the cast failed.
- **What a merchant sells a few at a time no longer counts as a cheap material.** After one look at a merchant with two herbs, Crafting,
  Levelling and the shopping list counted any number at his price. Those prices are forgotten with this update.
- **Sell to vendor keeps closed lockboxes** and other containers you have not opened, because what is inside is worth more. One bought
  as a vendor deal is still sold.
- **A late answer no longer closes the wrong purchase.** When the server answered a purchase after more than 30 seconds and you had already
  bought the next lot, the next one was booked in its place. Both are now booked, each at its own price.
- **Deals no longer offer more of a unique item than you can carry.** With three copies of a unique book on sale, the deal took all
  three, but the second could not be taken out of the mail beside the first. Resale, Market reset, To vendor, Disenchant and the
  shopping list now stop at the number in the item's tooltip. What lies in your bags, bank and mail counts. An order you gave a
  quantity yourself stays as it is.
- **Bars you smelted leave your stock when they sell** (issue 18). A craft was kept under its recipe's name, "Smelt Bronze" for Bronze
  Bar. The sale's mail names the item, so bars posted on the game's own Sell tab stayed in stock and their sale was missing from your
  profit. It concerned every recipe that is not named like its product. The first login of each character puts the name right
  and books the sales missed before, as far as your last 200 sale letters go. The chat says how many units it found.
- **On Retail what you craft enters your stock.** No craft was counted there, so its materials stayed in stock and its sale was
  missing from your profit. The product now takes over what the materials cost you, with the units and the quality you really
  got. Work for a crafting order is left out, because the customer gets the item. Crafts made before this update are not added, and
  materials of a higher quality are not recognised yet.
- **The quick check of found deals no longer asks the auction house about gear.** It runs every two minutes, and for gear the server
  sends no price even while the item is on sale. With 4,500 deals listed that was 14 of its 16 searches, and yours had to wait for them.
- **The marks on the game's Buy tab rest while Forever Flip covers them.** The addon went through the game's rows twice a second
  although nobody could see them. They come back within half a second when you open the Buy tab.
- **The game no longer drops to a few frames a second after a full scan** while Deals lists thousands of offers. The page was
  drawn again in nearly every frame while prices came in. It now leaves the game about 95% of the time, and each redraw does
  less work. Your own clicks and checks still show at once.
- **Every page and the marks on the game's Buy tab are drawn with less work.** Each redraw asked your settings again for every
  deal, and each mark on the Buy tab went through all deals once more. In a test with a real save of 4,500 deals the Deals page
  takes 5.9 ms instead of 8.4, Crafting or Settings 1.2 instead of 2.8, and the marks 0.3 instead of 1.6. The lists are the same.
- **Settings, Data in the Classic look stopped with an error while an item was ignored**, and **Bring back** did not bring the
  items back. The page now opens, names them under the pointer and gives them back.
- **The memory a scan used is given back sooner.** Half a minute after a scan of 271,000 auctions a test held 276 MB instead of 581.
- **Post in the Simple window no longer does nothing without a word.** The line above the button now says why an item was not
  posted. While the chosen item has no current price the button reads **Check price** and a click asks the auction house for it.
- **Usable Only and Uncollected Only on Buy** found nothing while every rarity was ticked. The search now names the
  rarities, as the game's own does.
- **Resale no longer expects a price only one seller asks.** A sword bought at 4g 75s was to sell at 60g because the next lot asked
  that much. Until a purchase of the item is seen, Sells at is at most its usual price of the last days, and the deal says so.
- **Sure falls when the price is far above what the item usually costs.** An item at 12 times its usual price and one at its price of
  the whole week both showed about 42%, because only the units sold a day counted.
- **Est./day and Sure for an item nobody seems to buy.** They had a dash when its listed count never went down. After two days of
  records they now show about 0 a day and a low Sure, and the tooltip says it comes from the item's own listings.
- **A full scan no longer starts while the server's 15 minutes run**, also with Repeat full scans on. Forever Flip now counts the
  wait from scans other addons send while the auction house opens and from a scan it finds in the game that nobody told it of.
  `/ff rescan` does not lift the wait after a scan the server answered.
- **Buying more than one of an item from a merchant** ended in "Internal Bag Error". Larger amounts now go out one stack at a time.
  If the bags have less room, only what fits is bought and the chat says how much.
- **The game no longer stutters on a merchant purchase.** The window counted all your bags again with every change. It now shows the
  new amounts at once and counts the bags when they rest.
- **The item tooltip keeps its frame beside other addons.** The gold header and the line at the end now span the whole tooltip.
  They were drawn before other addons made it wider, so they ended halfway.
- **The Alt-click lines stay in the tooltip at the auction house and a mailbox.** The click still does nothing there, so the line
  says to close them first.
- **Sure no longer reads 0% for a lot below everyone else.** The site's figure is for the usual price, behind all cheaper
  lots, and was used for any price. After a price check Sure also counts the cheaper lots that check saw, not those of the last scan.

### Development

- `tools/make_static.py` takes a recipe's materials and cooldown from the game's `SpellReagents` and `SpellCooldowns` tables of a named
  build and stops when a recipe is missing. `devflow.py release` warns when the installed game is of another build than the recipes.
- Migration 17 deletes `merchantPrices` of every item in `limited`.
- `Trade.onChat`, `Trade.onNotice` and `Trade.onCommodityNotice` end in one place, which takes a notice told both ways within two seconds
  once.
- `Trade.repairCrafts` runs once per character (`craftNames`). A saved invoice counts as booked as far as the journal or a lot's history
  holds sales for it, and it takes only units made or bought before it, so in doubt the stock stays as it is.
- `Deals.sureAt` keeps a Sure for 5 to 10 minutes instead of 15 to 30 seconds (`D.SURE_KEEP`, `D.SURE_SPREAD`), because on 6,501 items
  of a real save its age moved it by 0.1 percentage points in an hour. A new scan, sale or lot still renews it at once.
- 18 functions nothing called are gone, with the sniper's search of hot items for clients without browse queries, which neither
  WoW Forever nor Retail needs. Migration 16 folds `protectStock` into `reserveShare` and drops four saved fields nothing read.
- Deals reads the settings that decide which rows show once per walk (`allRules`) and passes them to `UI.allRoute`, and
  `UI.markRows` walks the deals once for all rows of the game's list.
- 98 translations no code shows are gone, with unused values and names that hid another one. Classic messages spell the name
  Forever Flip and share their translations with the Modern ones. Six Ukrainian lines are corrected.
- Tests hold two rules none did: All shows the resale of a lot for a trip while Between houses is off, and the Buy tab marks a
  price exactly at the limit.
- The auction house's Buy and Sell tables share one row sort, and the plans of Shopping list and My bids one panel.

## [3.8.0-beta.1] - 2026-12-23

### Added

- **`/ff trace cpu` and `/ff trace load` show the game's current frame rate.** Run either command while the game feels
  slow so the report includes the frame rate alongside Forever Flip's memory and processor time.
- **`/ff client` shows what your game client supports.** It tries the newer game calls the addon uses once and opens the
  answers in a window ready to copy, so a report can say why the history is or is not compressed for you.
- **Match instead of undercutting** in the Selling settings, off by default. Your posts then ask the cheapest seller's own
  price instead of going under it. Players report that at an equal price the newest auction sells first, so you keep your
  place without pushing the price down.
- **Restart the game once after this update**, a `/reload` is not enough, because the addon has new files.
- **What a Waylaid Crate or a Craftsman's Writ costs to fill** is in its tooltip in WoW Forever. A crate lists every bundle
  it takes with the cheapest first, and each line says how much of it is already in your bags and what the rest costs.
  A writ also says how much reputation it gives and what one point of it costs you.
- **A filter on Deals.** Type part of a name, or a rule such as `>5g` for profit, `cost<20g`, `roi>30` or `sure>80`. The
  totals count only the deals that pass.
- **My auctions says who stands in front of you.** After a price check a row reads "Same price" when somebody asks what you
  ask, and the line below says how many cheaper units have to sell first.
- **A warning when an item keeps coming back.** After three posts in a row that expired or were cancelled, Sell shows it
  before you pay another deposit.
- **Your other characters are in the item tooltip**, with how many of the item each of them holds in bags, bank and mail.
  A selected item on the shopping list says it too, so you can mail it instead of buying it.
- **Attach items to sell** is a button beside the letter you write at a mailbox. It fills the letter with stacks that sell best
  on the auction house, for players who sell on another character. Your reserve and hidden items stay, and you write the
  name and press Send yourself. What you paid stays in the journal of the character who bought the item.
- **Blue and orange instead of green and red** in the Interface settings, for players who do not tell green from red.
- **A button that saves a full scan for Sync.** The game writes the scan to disk only at a reload or logout. With scans kept
  for Sync, an arrow on the Last scan card reloads the interface, so Sync can send the scan while it is fresh. The Classic
  window has the button on the Scanning page.
- **`/ff bug` says how often an error came and since when**, and includes errors about Forever Flip that BugGrabber caught.
- **Sell junk in the merchant window.** Our window covered the game's own button for it. This one sells every grey item in
  your bags. Hover it to see what goes and for how much. Items you keep, send to the auction house or bought to resell stay.
- **Alt-click an item in your bags to keep it.** Forever Flip then leaves it out of Sell to vendor, Sell junk and posting.
  Alt-click it again to undo. At the auction house and a mailbox the click does nothing, because other addons use it there.
  The last two lines of a bag item's tooltip say in green or red whether selling and posting it is allowed, and what the
  click changes.
- **Only what I can buy** in the merchant window hides goods that are sold out or that you cannot pay for. Goods with a red
  icon stay, because you can still buy them to resell.
- **Ctrl-click an item in the merchant window to preview it**, as in the game's own. The dressing room opens beside the
  window.
- **Clear items you no longer have from Analytics, By item.** Right-click a row with stock and confirm. The units stop
  counting as stock, and a row that never sold anything leaves the list. Sales, profit and the Journal stay. When you buy
  the item again, only the new units count. **Bring back** in Settings, Data undoes it.

### Changed

- **The merchant window is laid out like the game's.** The merchant's name stands in the header instead of the Forever Flip
  logo, "A click buys" moved above the goods, and your gold has the bottom right corner to itself. Sell junk stands between
  the repair button and Sell to vendor. The **Always open** switch moved to the window's Forever Flip tab.
- **Only the Buy button buys at a merchant.** A click on the item itself, left or right, no longer does. Shift-click on Buy
  takes a full stack. Before, the game read that click as a chat link and nothing was bought.
- **Close buttons in the Warcraft look are the game's own**, red with the gold cross, in every window of that look.

- **Deals appear about twice as soon after a full scan.** The addon now reads the auctions while the server is still sending
  them instead of waiting for the last one, and it works out the deals in less time. In a test outside the game with a real
  scan of 338,862 auctions the deals came after 62 seconds instead of 123. The first 35 seconds are the server's own time and
  no addon can shorten them. If the list changes its order while it arrives, the addon notices and reads it again from the
  start. The deals and the price history come out the same. The frame rate drops further than before while the scan is read
  and worked out, for a shorter time. The arrow that saves the scan for Sync can appear up to a minute after the
  deals, because the records are packed first and a reload before that would freeze for longer.
- **Lay charts over each other.** Under a table and in the price history window, a left click on History, Buy time, Sell time or
  Sales adds that chart to the ones shown, and a right click removes it. Prices share one scale, the units sold stand low
  behind them, and the note under the pointer reads all of them at once. Another item starts with one chart again.
- **The text of the selected deal is a table now.** Rest the pointer on the bar under Deals: what the deal costs, what it
  brings and how soon it sells stand one to a line, with the warnings below. Before, it was a block of a dozen sentences
  with every seller's full name. If a deal loses money on average, it says so in words.
- **Price history of a large auction house can be sent to other players.** With about 27,000 items it was too long to send at
  all. It now goes compressed, in about 1,600 messages, which takes 27 minutes. The other player needs this version too.
  A history that fitted before is sent as before, and older versions read it.
- **Scans use less memory and shorter work in the background.** Counting your bags, searching names and writing money made
  a lot of text that was thrown away at once.
- **Logging in no longer reads the whole price history.** An item's history is read the first time something asks for
  it, because a session looks at a small part of what is saved. In a test outside the game the addon's part of the login
  went from 742 to 66 ms with a 108 MB save. The first login after the update still reads everything once.
- **The saved file is about half the size** if your game client can compress it: in the same test 108.3 MB became 55.3, and
  53.7 became 24.8. Each compressed piece is read back and compared before it is saved. The first logout after the update
  rewrites the whole history and can take a second longer. If you go back to 0x37 or older, the price history looks empty
  there, but it stays in the file and returns with this version.
- **Sure is no longer far too low.** On 37 days of auction house data it averaged 25% where 72% of the lots sold within two
  days, and now it says 70%. Most figures go up, so more resales pass the Minimum Sure of your profile. The limits stay as
  they are: before, nearly every lot above 60% sold, and now 9 of 10 do. Rivals who undercut and data a few days
  old no longer pull it down, because the sales were counted while the rivals were there. The age of the data and a
  price war are named beside it. Until your scans see someone pay the price, Sure stays at 50% or less.
- **Est./day counts busy hours in full.** One buyer taking a lot at once was cut off too early, so the figures added up to about two
  thirds of what sold.
- **Expected counts what unsold stock is still worth**, on every page the same way: what a merchant pays, or half of its usual
  price after the cut if that is more. Before, one page counted it at full cost and another at the merchant's price.
  The tooltip counted it as nothing, so it could recommend a merchant where My items chose the auction house.
  A market reset takes half of today's usual price too, not of the price it relists at, so a reset that would lose money on
  average is no longer offered.
- **Sales data is called reliable after 8 hours of scans instead of 2**, because after 2 hours Est./day was typically off by six times.
- **The best time to buy or sell is named without a percentage**, because the promised gaps were several times those that came.
  Single hours from the site no longer say Sell now. Only your item's own pattern does.
- **A price that fell since the last scan is news in grey, not a warning.** After such a fall most prices rose a little again.
- **Your own disenchants count from the first one.** They are mixed with the known table and outweigh it as they add up.
  Before, they replaced it after 15, when a shard or two still decided the value.
- **Lost deposits include rivals.** The number of posts an item needs before it sells now counts how often it is undercut, as the
  choice of the duration already did.
- **Search ignores accents.** "epee" finds "Épée", "oeuvre" finds "Œuvre" and "еж" finds "Ёж" when you add an item to the
  shopping list, import a list, filter the Buy page or search My bids and sellers. An exact name still wins over one that
  differs by an accent.
- **The Ukrainian interface now names things the way ClassicUA does in WoW Forever.** Disenchant is «Руйнування
  чарів», Enchanting «Накладання чарів», Skinning «Шкуродерство», Cooking «Куховарство», and bag, weapon and slot
  names follow the same translation, so a word in Forever Flip means what it means on your tooltip.
- **One Ukrainian word for one thing.** Sure is «Шанс» everywhere, Return is «Дохідність», an auction you posted is a
  «лот», an outbid is «ставку перебито» and an undercut is «ціну збито». Before, the same thing had up to three names,
  and a hint could quote a button by a name the button did not have.

### Fixed

- **Stock removed from Advisor, Stock review is gone from Analytics too.** By item still showed it in red, and the totals
  under By item, the Journal and the Overview still counted its cost, because only the Stock review row was hidden.
- **The chart no longer keeps bars of the item you looked at before.** If an item had hours without a price, the bars after the
  first gap stayed on the chart when you chose another item or another view.
- **The GitHub button opens the release that contains Sync.** Look for the EXE beside the addon ZIP.
  The old button opened the helper's empty releases page.
- **Deposits in WoW Forever are counted at what the game takes**: 5%, 20% and 60% of the vendor price for 2, 8 and 24 hours,
  and at least 1 copper. The estimate for items you never posted still used at least 1 silver, which the game stopped
  taking between 21 November and 8 December, so cheap items looked like a loss. Auto can now pick another duration for them.
- **The auction house cut is rounded down, as the game does it.** 43 of 43 sales in saved mail match. The old rounding was a copper
  off in more than half of them, which matters for cheap items.
- **Green weapons of item level 51 to 60 give a shard 3% of the time, not 5%**, so their disenchant value was too high.
- **Sell all no longer takes your only Mining Pick.** Profession tools trade for about what a merchant pays, so they could
  land in Sell to vendor. One of each tool now stays in your bags, there and when a letter is filled. Spare ones still
  go, and so does a tool you bought to resell or sent to a merchant yourself.
- **A material the server reported as not bought is booked if its money leaves your bags after all.** If the money was
  already gone, a message tells you to check your mail before you buy it again, and the purchase waits in the Journal.
- **Labels left in English inside Ukrainian hints are translated**, such as Check all, Answer next, Sell all, Sure and
  Est./day. Counts no longer break the grammar ("жодної продажі", "1 предметів").
- **One damaged number in the price history no longer stops the addon at login.** The piece it sits in stays in the file
  unread, and the rest loads.
- **A damaged settings package or shopping list is refused with a message.** A broken letter where a number belongs could
  raise a Lua error instead.

- **One letter the game refuses no longer stops Take auction mail.** A second copy of an item you can carry only one of, for
  example, stays in the mailbox and the rest is taken. With full bags the gold still comes out. The chat says how many
  letters were left.
- **Check all checks up to 100 deals again, not 10.** On a list of 40 or more it read the listings of the first ten and left the
  others at "Price only". Bids and trips from other pages no longer count as deals still to check.
- **Check all is faster on gear.** It searched every known ending of a weapon or armour piece one by one. Now it searches the
  ending on the list. In a test outside the game 52 gear deals took 37 seconds instead of 284.
- **Your own gear with a random ending is checked too.** The game sends such an auction without its full name, so Check all
  passed over it.
- **Item names on the Buy and Auctions tabs have the colour of their quality**, so a green is green there as well.
- **The merchant window says whose items no merchant buys**: yours, which stay in your bags. It names them when you hover the
  line.
- **Total on sale under My auctions is level with the buttons** when no second line stands below it.
- **Cancelling one of two equal auctions no longer leaves the other on sale forever.** When the older one had already
  expired, My auctions kept showing the younger one after it was gone.
- **A setting damaged in the saved file goes back to its default.** Text in place of a number could stop a page from opening.
- **One failing part of the window no longer keeps an event from the rest.** After an error in one place, a click or a
  finished check could be lost everywhere else. The error is still recorded for `/ff bug`.

### Development

- The TOC also names interface 120107, the Retail build of Blizzard's UI source that `tests/client_api.json` is made from. Nobody
  has tried the addon in that client yet.
- Releases carry `release.json`, which WowUp reads to offer a GitHub release to WoW Forever players, and the TOC names the
  CurseForge, Wago and WoWInterface projects. The packager that uploads there runs from a fixed commit.
- `Market.confidence` no longer repeats itself for every lower price somebody paid. Sure and its limits share one core (`sureOf`),
  and `Market.sureLimits(sure, parts)` takes the parts instead of counting them again. The formulas are in `docs/how-it-works.md`.
- One function each for the expected money (`Market.expectedProfit`), the chance a post sells (`Market.postChance`), the cut
  (`Market.net`), the median (`Market.median`), the parts of an amount (`Util.splitMoney`, `Util.joinMoney`) and a whole
  percent (`Util.percent`), which were written out in several places.
- `test_locale.py` checks that a translation takes the same `%s` and `%d` in the same order as the English text.
- Migration 15 marks files that can hold `hz3`, the history as strings with an index. `Data.openChunks` turns each record
  into a number that points at its text, and `Data.thaw`, a read by name or a write loads it. Inside `Data.reading` it
  stays unread. `Data.chunkHistories` writes untouched strings back as they came. `rawget` and `pairs` on a record need
  `Data.thaw` or `Data.plainRecord` first.
- `Data.sampleKeys` lists a house one saved string after another, so a sample that stops early unpacks few of them.
- DEV mode measures what each long job allocates through `C_AddOnProfiler.MeasureCall`, shown by `/ff memory`, and freezes
  the constant tables with `table.freeze`, so a write into them fails on its own line. Clients without these calls work as
  before.
- `tests/test_broken_text.py` gives randomly damaged texts to every reader of outside text, with a fixed seed.
- `tests/client_api.json` lists the calls, events and widget methods of both clients. `test_client_api.py` fails for a call
  neither has. `tools/client_api.py` writes the list from Blizzard's UI source.
- `tests/saves` holds a saved file from each earlier release, made by `tools/release_saves.py`, and today's code opens them all.
- `tools/soak.py` plays random sessions with a new seed, once a week on GitHub. A broken one prints the seed that repeats it.
- `tests/benchmark_counts.json` limits how much work common jobs may do, counted instead of timed.
- `tools/backtest.py` gives a low and a high figure for what sold, takes a deposit loss, and holds out the last third of the
  scans. `tools/calibrate.py` scores the Sure forecast with the Brier score and the deviance.
- `tools/make_orders.py` writes `Data/Orders.lua` from Blizzard's item and quest pages.
- FF4 is an FF3 text packed with the client's Deflate. It is sent only when the FF3 text passes `S.MAX_PARTS`.
- The release installs its Python packages by hash, and GitHub attests which workflow built the zip and the exe.
- `tools/check_savedata.py` and `tools/calibrate.py` read a compressed history. `calibrate.py` also opens the saved
  strings now: it had found no items in any save whose history a logout had packed.

## [3.7.0] - 2026-12-23

**Forever Flip 0x37 + Sync 0xAE** brings the changes since 0x36 to the stable channel.
[Compare the two releases](https://github.com/ErorNya/ForeverFlip/compare/v3.6.0...v3.7.0). The betas have their own notes:
[0x37b](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.7.0-beta.1),
[0x37b2](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.7.0-beta.2) and
[0x37b3](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.7.0-beta.3).

### Upgrading from 0x36 or a beta

1. Exit WoW and quit Sync from the tray. Back up the addon folder and each account's
   `WTF/Account/<ACCOUNT>/SavedVariables/` folder.
2. If you use Sync, update **ForeverFlipSync.exe**. Replace `Interface/AddOns/ForeverFlip` with the folder from
   **ForeverFlip-3.7.0.zip** or let Sync install it. Either can go first.
3. Start WoW again. `/reload` does not load the new files. Check `/ff diag` for `3.7.0`.

Your settings, journal, stock and price history stay. The setup window opens once and lists every setting it would
change; **Keep settings** leaves them all. Keep your backup: 0x36 cannot read the compact price history and shows none
until you update again.

### New since 0x36, first out in the betas

- **Auto on the Selling page** picks a quick or a patient sale for each item, and is the default.
- **The Warcraft look** draws the Modern window with the game's own frames, buttons and gold.
- **Keep in the merchant window** leaves an item in your bags at every merchant.
- **One minimum profit and return for every kind of deal,** and a switch for searches in the background.
- **Saved prices take less than half the memory,** and a full scan takes 10 to 30% less time.
- **`/ff guide`** explains the numbers and the risks in the game.

### Sync 0xAE

- **Sync connects where it said "certificate has expired"** and names the cause when a certificate is refused.
- **Windows tells you once about each new Forever Flip or Sync,** and Restart starts a downloaded Sync at once.
- **Get 7 day prices waits while the site prepares them,** and a failed update check is repeated after 5 minutes.
- **A second Sync no longer runs beside one started as administrator,** and Start in tray with Windows shows when Task
  Manager turned it off.

The rest is in [Sync's changelog](https://github.com/ErorNya/ForeverFlipSync/blob/v3.7.0/CHANGELOG.md).

### Added

- **Put the deal notice where you want it.** **Settings → Alerts → Position** has **Manual**: a sample notice appears,
  you drag it to its place and press **Done**. In Classic 3.5 the button is under **Own position**.
- **Sell to vendor says how many bag slots it sells.** The button reads **Sell to vendor (7)**, and its hover lists
  each stack with what the merchant pays, the slots it empties and the total you receive.
- **Turn the merchant window on or off at the merchant.** **Always open** in the header of the Forever Flip merchant
  window is the same switch as **Forever Flip merchant window** in Settings.
- **The bar on Selling shows what you receive.** The figure stands beside **Post**: price times quantity, less the
  auction house's cut.
- **Every window has a new look.** The auction house, the merchant and Simple mode share one dark design with
  larger text, the same header, the same table rows and one bar at the bottom with the buttons for the row
  you chose. Buttons you need less often are behind **…** in that bar. The foot of the side menu shows the
  last scan: its age, what it read, how many deals are ready and what the sniper is doing. Restart the game
  once after the update, because `/reload` does not load new files.
- **Choosing a deal shows everything about it beside the table.** The panel has the prices, a chart for
  24 hours, 7 days or 30 days and the best hours to buy and sell. The price history window keeps its own
  period and opens on 30 days, so changing one does not change the other.
- **A new setup window in five steps: Profile, Interface, Limits, Scanning and Review.** Everything you
  choose is a draft until **Apply settings**, and **Skip setup** changes nothing. After an update it opens
  once with a line about what is new; tick **Don't show setup after updates** if you do not want that.
- **The mailbox shows what became of your auctions.** A window beside it lists the auction letters as Sold,
  Bought, Won bid, Expired, Cancelled or Outbid with the item and the gold, and one button takes them all.
  Close it and the old button stands on the mailbox for that visit. It closes together with the mailbox.
- **Questions before a cancel, a reset or a sale show the item, the amount and what is lost** in a window of
  Forever Flip's own instead of the game's grey popup.
- **The minimap button opens a small launcher when you are away from the auction house,** and a right-click
  opens it anywhere. It has switches for tooltip prices, alerts and the minimap button, links to Discord and
  GitHub, and the way to Settings and the setup window.
- **Three places for your own trading profiles.** **Remember** used to keep one set of numbers. Settings now
  has three slots, each with a name you choose. What you saved before is in slot 1.
- **Add item and Review list on the shopping list.** Add item starts with what is in your bags and finds other
  items as you type. Click one and the panel under the list shows its prices with the most you pay filled in
  from the usual price, or from your list when the item is on it already. Set the quantity, and the line at the
  bottom says what the purchase can cost at most. Review list opens the whole list in one window where you check prices, change
  quantities and buy.
- **A plan for one bid.** **Plan** on My bids sets the most you bid on that item, the hours and how many bids a
  day.
- **The setup window switches between English and Ukrainian at once.** It loads both languages, so the
  buttons at its top change its own words without a reload. If you leave it in the other language, it offers
  the reload that changes the rest of Forever Flip.
- **Approve once on a posting button.** When a post would go beyond your selling limits, the button
  says **Approve once** and its hover names each limit: the price floor, the reserve, units per post or the
  listing cap. Your click posts that item once and leaves the limits as they are. It
  works on For sale, on the Sell page, in Simple mode and in Classic. The mouse wheel, Post all and the
  keys still stay within the limits.
- **The deal notice has two buttons, Open Buy and Hide.** Hide counts the seconds until the notice goes away by
  itself and puts away only the notice: the deal stays in the list. Pointing at the notice stops the count.
- **Shift-click an item anywhere while the Buy page is open to search for it.** Before, the search line had
  to have the cursor first. A chat line or another field you are typing in still gets the link.
- **Simple mode's switch reads Expert mode while Simple mode is open,** so the same button takes you back.
- **By item opens on your own results** when you have any, and **Market** switches to the market lists.
- **The Advisor's plan says why.** Each action has a small line with its reason, such as the best deal and
  its profit. Before the first full scan the plan starts with **Run a full scan**, because the other advice
  needs prices. Two cards beside it show your trading budget and what is for sale, listed and undercut.
- **Undercuts opens the first undercut auction for you.** After you answer one, the next opens, and the
  button waits a moment so a double click cannot answer that one too.
- **Relist cheaper on My auctions.** It is behind **…** when the auction you select is undercut and a new
  post would still pay. It cancels that auction; post the item again when the mail brings it back.
- **To vendor has a Profit/all column** beside Profit/unit: what the whole offer earns once a merchant has bought
  every unit of it.
- **Between houses has a Status column.** It says whether the buying price is from the last scan or an old one,
  and on a trip what is still to buy.
- **Buy materials has a Max button** that fills in the most you can make at a profit from the materials on
  sale. Shift-click on − or + changes the number by 10.
- **An empty page says what to do next.** Instead of an empty table there is a short reason and a button,
  such as **Full scan**, **Open Deals** or **Clear search**.
- **The shopping list shows a plan's budget.** An item with a saved plan has a line with the gold spent of
  its budget and today's buys of its daily limit.
- **Every number in Settings takes a percent or an exact amount.** Two buttons beside each box choose
  between them, and the line under the name says what the percent is taken of and what zero means. What
  you typed is what is saved: 50g stays 50g when your gold grows, 80% stays 80%. A limit on your gold is
  converted at the gold you carry when you switch; a limit per item starts empty and the old one stays in
  use until you save a new value. A box takes its number with or without its unit, so the window scale
  reads both 1.1 and 1.1x.
- **All Deals, a fifth trading profile without limits.** Its card is red and says Very High Risk: no limits
  and all seven strategies. It shows more than you should buy and promises neither a profit nor a sale.
  **Why these values** on the Profile page lists every number of a profile and says which facts were
  measured and which values are assumed.
- **All can show seven strategies, each with its own switch** under **Settings → Buying → Strategies in All**. Bids and
  Between houses joined the list. Their rows stand below the deals, and a click opens their own page
  with the row chosen; nothing of theirs is bought or checked from All. A lot that belongs to a trip is
  listed once, as Between houses.
- **All says how many rows its filters hide, and which setting did it.** The Market reset tab could count 113
  while All showed 33, because Minimum Sure is about resets too and nothing said so. The line under the
  table now reads "Hidden in All: 80 below Minimum Sure 60%".
- **Selling can keep a reserve and post in parts.** Under **Settings → Selling** you can keep some units of every
  item in your bags, limit how many units one click posts and how many lots of one item are on sale. You
  can also match the cheapest seller where an undercut would go below your floor, ask for a least gain
  before an undercut auction is cancelled, mark your auctions that ask less than the floor, and hide items
  without a usual price or below their floor from For sale. For an existing profile all of these start
  switched off, so nothing changes until you choose a profile or set them.
- **Settings can be exported and imported as text** under **Settings → Data**. The whole text is checked first; one that
  is cut short, comes from a newer version or holds a wrong value changes nothing. Language, key bindings
  and the sharing switches are left out.
- **`/ff trace` opens a window you can copy from, and says where the processor time went.** `/ff trace`, `/ff trace slow`, `/ff trace load` and the other reports now open a window
  (Ctrl+A, Ctrl+C) instead of printing into the chat. A new `/ff trace cpu` shows what the game
  measures for Forever Flip, the busiest parts of its frame update and events, the frames that took
  33 ms or more with what ran in them (a scan, Check all, the sniper, an import, the open page),
  and the addons with the longest frames. It counts without DEV mode, so a high CPU figure in the
  Game Menu can be traced after the fact. The slowest searches list now says its times are waiting
  for the server, not processor time.
- **Sell can post an item with a starting bid, as the game's Sell tab does.** For an item that is not a commodity, a Starting Bid field sits under the price. Leave it empty for a buyout only. A bid above the buyout is refused before anything is sent, and the post still needs your click on Create Auction.
- **The Auctions tab has a Quantity column, as the game's list does.** The count used to sit after the item name; a commodity shows no bid, only its price.
- **An idle session uses less processor time.** Packing item records back ran four times a second for ever, about a millisecond a frame and 70 KB of garbage a frame, even with nothing to pack (a trace showed six packs a minute). A pass that packs nothing now waits a second before the next one; right after a scan, passes still run four times a second. In combat the packing and the memory cleanup wait until the fight is over.
- **Logging out takes less time with a large price history.** A trace showed 3.1 s of a logout going to writing 59,000 item records anew. Most of each record's text is now taken over as it is. In a test with a real save of 62,000 records that part took a third less time right after login and two thirds less after a quiet session. The saved file has the same format, so 3.7.0-beta.3 reads it too.

### Fixed

- **Open Buy on a deal notice opens the deal with its item chosen and Buy ready.** The click threw away the check the deal
  was found by and asked the auction house again. If the lot was sold by then, the row and your choice vanished and only
  the page was left. A fresh check now counts, so Buy is the next click. A deal the filters of All hide opens on the page
  of its strategy.
- **Forever Flip says so when the item you chose is gone.** The status line names it for 15 seconds as gone at
  that price, or as hidden by the filters of All at its new price. The notice goes away with its deal.
- **Quick scan and the sniper no longer take away the row you chose.** While its check was on the way, a price from the
  list could replace or remove it. Quick scan also listed a price that could be your own lot, and the row went as soon as
  it was checked. Such an item is now listed after its check. Gear stays chosen with **Only deals ready to buy** on.
- **Taking the gold of an old bid no longer marks your newer bid as outbid.** When you had bid again on the same item and
  were winning, the first refund in the mailbox still showed that bid as Outbid on My bids and took it off the visit's
  spending. The mail now counts only for a bid of the amount it returns.
- **Bidding again from the Bids page keeps your limit.** A bid sent from there, or from an item's listings, dropped the
  **Bid up to** and the plan you had set on My bids and could go past them. A bid above **Bid up to** is now refused with
  the reason, and the bids you send count toward the plan.
- **My bids shows the item's name once the game knows it.** A bid read right after logging in could keep a code like
  "i:40" for good, so the auction you won was booked as bought elsewhere and the bid stayed open.
- **The sniper and the quick scan look up to the price of an order, a trip or a plan from the site.** They only knew the
  prices of the shopping list, so a lot within the price of a buy-out order or a trip between houses could be passed over.
- **A click on an item whose known versions are sold out gets its answer at once.** It used to end without one, and the
  row disappeared a while later.
- **Changing the language in Settings offers the reload it needs.** The status line only asked you to type /reload. The
  window with **Reload now** and **Later** opens now, in the language you chose, as it does for the Modern, Warcraft and
  Classic 3.5 interface. After **Later** a click on the same choice opens it again, and going back to what is loaded closes
  it. `/ff lang` opens it too.
- **Items in Advisor's Plan have their whole picture.** When the list moved, an item could take a row that had shown an
  action's icon and kept that icon's cut, so a mace was a black square.
- **The numbers on the Deals tabs stand still while they change.** Each has room for three digits, so 9 turning into 10
  moves nothing. In a narrow window the room is as wide as the longest number so far.
- **Items under All get their names after a reload.** Between houses rows there could read item:264111 until the houses
  were compared again, because the row kept the number it was given before the game had loaded the item. The name now
  comes in about a second after the game sends it. A trip, a purchase or a merchant's goods saved with the number are
  named too.
- **The journal shows your character's full name.** The Character column had only the first name, because the game gives
  the surname separately. The choice of character names them the same way.
- **Stock review opens in Classic 3.5 when an item has no price.** Such an item stopped the whole page with an error.
- **My auctions no longer says Only yours when the auction house did not answer.** A lost reply looks the same as the
  silence WoW Forever keeps for an item nobody else sells, so a cheaper auction could stay hidden behind it. When the
  last full scan saw no other seller, the status is now **Only yours?** and the line under the table says how old that
  scan is. Without such a scan it is **No answer**, and an undercut found before stays on the list. Undercuts says how
  many checks went without an answer.
- **The Auto button on the game's Sell form names the duration for the item on it.** Its hover read the item chosen on
  the Selling page, so it asked for an item and a quantity you had already set.
- **What one unit cost you reads the same everywhere.** Three recipes bought for 1s 1c showed 33c each in the tooltip
  and 34c in Stock review, because the tooltip cut the fraction off. Your last sale in the tooltip rounds the same way.
- **Post takes the whole stock when more of the item arrives.** With 180 of 200 arrows in your bags when you picked
  them, the last 20 still in the mail, Post put up 180. The suggested quantity now follows your bags until you type
  one of your own.
- **Full scan and Quick scan start at once in Classic 3.5, and its Analytics shows its lists.** Both waited for
  something only the Modern window has.
- **Items have their names in Classic's Analytics and in the undercut line in chat.** They read c:4278 when the game
  had not loaded the item yet. The table fills the name in when it comes, and the chat line waits for it.
- **Cheap items show their Sure on Selling.** An item that brings almost nothing on the auction house had an empty
  row. It now shows the chance it sells, **AH?** as the likely route and the note **Low value**.
- **Between houses and bids show Sure and Est./day on their rows under All.** The cells were empty although their own
  pages had the figures.
- **The chosen step and profile in the setup window are filled whole in the Warcraft look.** A flat gold bar lay across
  their words.
- **Text in Simple mode no longer runs under the buttons or into other text.** The number of deals and their age moved
  to the header, and a long item name ends before the quantity and the price.
- **The update notice comes at login again, and old raw scans and old bids are cleared.** Since 3.7.0-beta.2 these
  three waited for a time that never came, because their start was set on one clock and checked on another.
- **The game no longer stops for a moment on the first visit to Advisor.** The page worked out Between houses for every
  item in one go. It now does so in the background and shows the rows when they are ready.
- **One deal limits bids too, and every purchase when you click.** Place bid, Bid again and Buy out could spend more
  than **Spending limits → One deal** allows. The limit is now checked at the click with the gold you carry at that
  moment, so gold spent since the check counts, for bids and purchases alike. My bids says Limit on a bid that would
  go over.
- **A cancel that costs gold names the fee first.** Cancel auction, the answers on Undercuts, Simple mode and the
  cancel key sent the cancel on the first click. Now the first click says what the auction house takes and the second
  one pays it. Without a fee one click is still enough, and when the game cannot tell the fee nothing is cancelled.
- **Bids and Hidden act only on a row you can see.** After you turned the page, Place bid and Show again still worked on
  the row chosen on the page before.
- **An ignored item leaves Bids and All too,** and no bid can be placed on it. A bid you already placed stays in My
  bids.
- **Items with a purchase plan can be bought again,** from My list and from All. Buying one from All now counts toward
  the plan's budget and its purchases a day, and no longer breaks the Advisor's plan page.
- **Show again brings the purchase plan back** with its budget, hours and what it has spent. Hiding an item used to
  lose it.
- **All lists the vendor offer of an item whose resale is hidden.** When the resale was below Minimum Sure, the item was
  missing from All although To vendor listed it.
- **Stop on Check all stops the check in progress too.** Its answer could still come a moment later and mark the deal
  Ready. The button's hover now says what Stop does.
- **Ready in the side menu counts the deals you can buy now.** It could show a smaller number, or 0, beside deals marked
  Ready.
- **"vs. usual" in Price history compares with the usual price beside it.** It used the 14-day median, so it could say
  -56% next to two nearly equal prices.
- **Best time and Sells/day in Analytics sort by what they show.** Best time was sorted by the current discount, and
  Sells/day by another figure than the one in the column. Both windows are fixed.
- **Cancel auction only cancels an auction you can see.** On the Auctions page a chosen auction stayed chosen after
  you turned the page or scrolled, so a click could cancel one that was off the screen. Now the choice ends when
  its row leaves the page.
- **A page of a list has the same rows from either side.** Going back from a short last page showed page 2
  shifted by a few rows. The same went for the other tables with pages.
- **Sell stops asking for a price once you choose one.** After a click on a listing the line "Enter a buyout price
  per item." stayed although the price was filled in.
- **Buy, Sell, Auctions and Forever Flip at the top of the window are as wide as their names.** The game draws the
  letters wider than the tab allowed for, so the right side of each tab was cut short.
- **The bar beside Sure no longer covers its own number** on rows with a ~ or a warning sign, most often in Between
  houses.
- **Shopping list on a deal or a material opens Add item with the item filled in.** It used to fill in a window
  you could not see.
- **Sell fills in the price on the first right-click in your bags.** The game reports a filled box one frame
  later, and Forever Flip took its own quantity for your typing, so it kept the price empty until the second
  click.
- **A mixed rarity choice in the Buy page's Filter stays as you ticked it.** It changed back to a minimum
  quality a frame later.
- **Opening Simple mode no longer pushes the auction window off the screen.** A window kept at the left edge
  lost its search line and first column. It now moves only as far as there is room.
- **The Warcraft look shows Ukrainian letters instead of squares.** The game's fonts on an English client have
  no Ukrainian letters, so the look now uses Forever Flip's own fonts for Ukrainian.
- **Forever Flip notices when you close the mailbox on WoW Forever.** The game sends no event for it there, so
  the visit never ended and the chat line with what the mail brought did not come. Forever Flip now goes by the
  mailbox's own window.
- **A number you save is applied to the last scan, however old it is.** Choosing a profile worked the scan's
  deals out again, but a number typed by hand, or Reset settings, only hid deals once the scan was more
  than 5 minutes old, so a looser limit brought nothing back. After `/reload` the scan's prices are gone from
  memory, and the message now says that more deals need a Full scan.
- **Only deals within profile limits counts the two Every deal limits.** It ignored them for review rows, bids
  and deals of an older scan.
- **A review row names the limit it misses as Settings calls it,** the Every deal limits included.
- **A new build of the same version installed while WoW runs asks for a restart too.** `/reload` does not load
  files the game did not list at its start, so Forever Flip now says so and leaves your saved data as it is.
  Before, it only noticed a different version number.
- **The Journal, Analytics and prices saved by 0x34 under an old realm name come back** (reported on Discord).
  WoW Forever has no realm names any more. 0x34 kept saving under the last one it knew, while newer versions
  use the region and ruleset, such as EU Normal, so Journal and profit looked empty after the update. At
  login the old records now join the ones made since, once, and a chat line says so.
- **Journal and profit lists your trades again when ElvUI or EllesmereUI styles the addon's buttons** (reported on
  Discord). The page stopped with an "ffSlice" error before it filled the table, so it looked empty. The trades
  were saved all along.
- **Joining two records of a character keeps every purchase.** The oldest purchases in the Journal could
  disappear when both records had some.
- **`/ff bug` hides your surname too.** It replaced only the first name, so on WoW Forever a report pasted
  in public could still show the surname.
- **Sell shows the real deposit before you post** (reported on CurseForge). For gear and other items that
  do not stack, the Deposit line read 0 until you had posted that item for the same duration once, so a
  50s deposit came as a surprise. It now asks the game for the item in your bags, and shows a dash when
  the game gives no answer.
- **Expected no longer goes below zero.** A deal that loses money on average (its deposit risk outweighs its profit at a low Sure) is one nobody buys, so the Expected tile, the Classic totals line and the Analytics tile now add up only the deals worth buying. The tooltip still lists the losing deals and their sum so you can skip them.
- **The Buy tab's Filter panel warns when no rarity is ticked** instead of closing and showing an empty list.
- **Sell shows the form the game uses.** A commodity keeps Quantity, Max and a Unit Price; any other item is posted as one auction, so the quantity row is hidden and the price reads Buyout Price.
- **Deal marks on the price tiers of a commodity in the Buy tab.** The green mark showed on item
  lists but never on the price tiers of a commodity, because Forever Flip looked for the item on
  the buy frame while the game keeps it on the list inside it. Tiers at or below what the sniper
  would check are marked again.

- **"Forever Flip has been blocked from an action only available to the Blizzard UI" when the
  world map or another game window opened** (reported on CurseForge). Forever Flip ran a small
  piece of code inside the game's window layout every time any game window opened, so the game
  named it when another addon's change made that window fail. It now checks the auction house
  and merchant windows from its own frame on the next frame and stays out of the game's code.

### Changed

- **A full scan costs the game less.** The first redraw after a scan of 31,000 items took 85 ms and now takes 15, and
  working out the deals takes a third less time and 43% less memory. Measured on a real save in the simulator, not in
  the game.
- **An early click on Buy is remembered.** The auction house answers about two messages a second and sells only on a
  real click, so a second purchase cannot leave right after the first. Buy now reads **One moment...** and then
  **Buy now**, background searches rest meanwhile, and the line at the bottom says when to press again.
- **The Buy page's Filter no longer has Apply and Reset.** Each tick and each number is kept as you set it, and the
  list is searched again a moment after the last change. The panel stays open for the next one and closes on a click
  outside it. If the minimum level is above the maximum, or no rarity is ticked, it says so and the last working
  choice stays. An item you have open stays open, and the list is searched when you go back to it.
- **The Buy page lights up every price your quantity buys from, as the game's own tab does.** Only the last one was
  lit before. The last one is dimmer when you buy only a part of it, and the list scrolls to it when it is out of view.
- **A second click on a category of the Buy page leaves it, as in the game's own tab.** From a subcategory you go back
  to its category, and from a category to **All**.
- **The shopping list in Classic 3.5 works like the Modern one.** One list with the price range, the quantity, today's
  cheapest price and the status, and one bar under it for the item you choose.
- **The bar on Selling reads from left to right:** quantity, price, duration, what you receive, **Post**. **Hide**
  moved under the list.
- **Selling's rows are as tall as those on Deals, and tables no longer leave an empty strip at the bottom.** Deals
  shows one more row.
- **Check Sure is gone.** The Sure column and the details beside the table already show the chance at the price you
  sell at.
- **New default settings, and the setup window shows which of yours they change.** A new install now opens in
  Simple mode, with the sniper, **Keep scans for Forever Flip Sync**, **Accept scans from guild and group** and the
  trace off. The update alone changes nothing you have set. The setup window that opens after it says how many of your
  settings on the Scanning, Alerts, Interface, Tooltips and Data pages differ, and lists each with what you have and
  what it becomes before **Apply settings** changes it. **Keep settings** leaves them all, and you are
  not asked again. If you send scans with Forever Flip Sync, turn **Keep scans for Forever Flip Sync** back on in the
  Scanning step, because Sync has nothing to upload without it. Classic 3.5 has no setup after an update, so its
  players keep their settings.
- **`/ff trace` says when the trace is off** and how to turn it on, because it no longer runs from the start.
- **The line under All names its groups,** such as "11 deals · 9 on other pages", so it adds up to the number on the
  tab. Cost and profit are still of the deals only.
- **Buy materials asks for less.** The price limit and the order of buying are gone from the Modern window,
  because every price is shown for your confirmation anyway. What is left is the list, the total and your gold.
  Confirm names the amount you are about to pay, a material whose price rose says so with the price now and the
  planned one, and when gold is short the line at the bottom says by how much. Classic 3.5 keeps both choices.
- **The hover of Buy, Check price, Post, Bid and the trip buttons is a short table instead of a wall of text.** Each
  figure has its own line and stands once: what you pay, what it sells at, the cut, the deposit, the profit and
  the chance it sells. Warnings come under the figures. Shorter words explain Quick, Patient, Auto, Fast check
  and the other buttons.
- **Classic 3.5 has the new settings too.** Its Interface page has **Opening**: Simple or Expert, the
  starting tab and the start page. Modern, Warcraft and Classic 3.5 are all offered under **Settings →
  Interface** and in the setup window.
- **Table states start with a capital and read shorter,** such as Ready, Recheck and Funds. Hover a row to see
  the reason. Classic keeps the old words.
- **Undercuts, Crafting, Levelling and the merchant window hold the same controls in new places.** The advice
  for an undercut auction stands in a card beside the list, the materials of a recipe open in one window for
  both professions pages, and the merchant window lists what to sell with its total under it.
- **Settings have nine pages: Profile, Buying, Selling, Scanning, Alerts, Interface, Tooltips, Shortcuts and Data.**
  Sharing moved to Scanning. Classic has the same pages in the same order, and **Only deals ready to buy** now
  works there too. If a box holds something that cannot be read, Save changes nothing and names the box.
- **A profile now sets the numbers of Profile, Buying and Selling together**, and asks first when you have
  unsaved numbers. Hardcore is called Capital guard. Safe start has no card any more. Updating keeps your
  own numbers. New installs and **Reset settings** start on Balanced, and the reset also clears the profiles
  you saved.
- **Forever Flip Official Prices and Shared Data stay off when Forever Flip is disabled.** The
  two price packs now need Forever Flip, so turning it off in the AddOns list also keeps them from
  loading, and their 20 MB or so of data stays out of memory. Forever Flip no longer lists them
  as optional dependencies; the price import starts once every addon has loaded. Sync rewrites
  the Shared pack's TOC at its next run and the collector writes the Official one. You can update
  Sync and the addon in either order; the packs stay off with Forever Flip once both are updated.

- **Background work takes at most a quarter of a frame, whatever your frame rate.** Reading prices, comparing the houses
  and similar work could take 12 ms of every frame. That is little at 40 frames a second, but at 160 it left about 55.
  A quarter leaves about 128. The work takes longer to finish, so a full scan you wait for at the auction house
  gets a larger share.
- **Reading the prices from Sync and the site at login takes about half the work,** also when the new prices start
  another day. An item whose prices did not change is left alone.
- **A new hour of prices takes less work again, and is read more gently away from the auction house.** On a real save with
  66,000 items it takes 4.4 seconds of work instead of 7.8, measured in the simulator, not in the game. While the
  auction house and the Forever Flip window are closed, the import takes a tenth of a frame instead of a quarter. It
  lasts longer then, and speeds up when you open either.
- **Memory falls as soon as the prices are read.** Item records used to be compressed after 15 minutes unread. Away from
  the auction house they are now compressed right after the import, so the same save holds about 90 MB two minutes after
  login instead of 190 MB. A logout or `/reload` takes up to a second longer after that, because the saved file is
  written uncompressed.
- **A full scan kept for Sync goes when Keep scans is off.** It stayed in memory and in the saved file, 11 MB for one large
  house, because only a newer kept scan replaced it. It is dropped at the next login. Sync can still upload it until the
  game writes the file again at your next logout or `/reload`.
- **Settings, Sell and the other pages redraw several times faster with a long list of deals.** Every redraw filtered all
  deals again, on Settings too, for the one number beside Deals in the side menu. The answers are now kept until the deal,
  a setting or the scan changes.
- **The Deals page no longer holds the game when the averages of similar gear are ready.** They were worked out for the
  whole list in one redraw. They are now ready before the page asks for them.
- **Pages redraw with less work and less memory.** A redraw that has nothing new to show,
  after a click or an item's name arriving, keeps the strategy chips, the chart panel and the To
  vendor table's order as they were instead of building them again. With 400 deals the Deals page
  makes about a third of the memory garbage it made per redraw, and the To vendor page a fifteenth.
  During Buy first the next deal is found in one pass instead of sorting every deal each frame.

### Development

- `tools/check_savedata.py` reads each account in the language it was last played in (`gearLocale`). The game keeps one
  language for all accounts, so a save from a Russian client was held to English names and 29,738 good entries were
  reported as broken.
- `Trade.ownedStatus` returns a fourth value, true when the search got no reply and "alone" rests on the scan.
- `Deals.step` reads the cells of similar items a slice a frame (`cellPass`), and the earlier cells answer until it is
  done. `Deals.churnShare` keeps its answer for an hour. The frame does not listen to `REPLICATE_ITEM_LIST_UPDATE`
  while a full scan is read, because the game sends it for every item it loads.
- `UI.common.putSuggested` and `followSuggested` keep the quantity box in step with the bags. `table_` stretches its
  rows by up to 7.5% to fill the list.
- `UITheme.lua` has the style `card-on` for a chosen card of any height; `chip-on` is for one line of text.
- `Deals.checkAt` and `Deals.checkDeal` are gone with Check Sure.
- `Codex-glow.tga`, `Codex-keycap.tga` and `Codex-keycap-ring.tga` are gone, because nothing drew them. The other white
  pictures in `Media/` are not empty: their shape is in the alpha channel, and the addon gives them their colour.
- `Data.START` lists the settings a new install starts with, and `Data.START_SET` is the number of that set. The setup puts
  them in its draft until `startSet` in the saved file matches, so a later set can ask everyone again.
- `Engine.uptime()` is the clock `Engine.update` passes to its parts, and `Engine.deferLogin` sets its due times on it.
  The mock's `GetTime()` no longer equals `time()`, so a test fails when the two are mixed.
- `Engine.paceFrame` gives background jobs `Engine.BACKGROUND_SHARE` of the frame and a full scan being read
  `Engine.WAITED_SHARE`. Of the jobs the deadline turned away, one a frame gets its turn: the one that waited longest.
- `Data.mergeView(h, day, back)` takes packs that cross midnight and records with 14 days, and `Data.mergeCommit` writes back
  only the tables that changed. `Market.ringMerge` leaves an unchanged ring's text alone. Hourly sales
  are written in the same pass. `tests/test_text_updates.py` and `test_hourly_site_merge.py` compare the result with a full
  merge.
- `Share.mergeSome` gives the usual row of a site pack to `mergeHour`, which rewrites the packed text through
  `Data.hourOpen` and `Data.hourWrite`; any other row goes to `mergeItem`. The site's tables stand first in `h.z` in one
  fixed form, so one match reads them. `h.hp.f` keeps the site's text of 24 factors (`Market.hourFactors` reads it and
  the table of earlier releases), and the forecast is rounded to four digits when it is read, so few records need a second
  copy for the save. A pack with SHA-256 revisions gets no checksum of its own.
  `tests/test_hourly_quick_merge.py` compares both paths over packs in a row and in the saved file.
- `Engine.AWAY_SHARE` is the import's share away from the auction house, and `Engine.restPass` compresses every record once it
  ends. Opening the auction house ends the pass. `tests/test_away_from_house.py` covers both.
- `Data.chunkHistories` splices the `wz` and `sz` text of a packed record into the save. The idle preparation of records for
  the logout is gone, because its result was thrown away every 15 minutes and it cost more than it saved.
- `Deals.limitsNow()` asks the limits once for a whole list, `Transfer.candidatesOf` keeps the sorted trips, and the Deals page
  keeps each deal's verdict for at most 10 seconds (`saleVerdict` in `UIDeals.lua`).
- `Trade.step` runs ten times a second unless a purchase, a post, a sale or a price check is under way
  (`Trade.stepDue`). `Engine.collectStep` helps the collector only after a job of this addon, because the game counts
  the memory of all addons together. A tooltip keeps its lines for half a second while Check all or an import runs.
- `Trade.cancelClick` is the one way a click cancels an auction: it asks when there is a fee. `Trade.cancelAuction` sends
  the cancel. `UI.common.marketFigures` gives the market lists of both windows the value each column shows and sorts by.
- `tests/test_spending_limits.py`, `test_own_plans.py`, `test_offscreen_selection.py`, `test_deal_counts.py`,
  `test_cancel_fee.py` and `test_shown_figures.py` cover the findings of the 3.7.0-beta.3 check.
- The window is drawn from parts: `UIPageFoot.lua` (what stands under a table), `UIDialog.lua` (the shell of
  every pop-up window), `UIScanCard.lua` (foot of the side menu), `UIConfirm.lua`, `UIMaterials.lua`,
  `UIMail.lua`, `UINotice.lua` and `UIWelcome.lua`. `UISimple.lua` holds only Simple mode. Classic draws its
  materials window in `ClassicMaterials.lua` from the same rules. The Buy page is in `UIHouseBuy.lua`.
- The game runs an edit box's `OnTextChanged` on a later frame than `SetText`, so a flag raised around
  `SetText` is down again when the event comes. `UI.common.put(box, value)` fills a box and
  `UI.common.typed(box)` tells the player's typing from it. In the mock, `deferText = true` queues the event
  and `nextFrame()` delivers it.
- `Trade.overLimits` lists the selling limits a post goes beyond, and `Trade.postNext(approved)` posts past
  them only for the item the button named. `tests/test_post_limits.py` and `tests/test_button_clicks.py` cover
  the posting buttons and a click on every button of the bars.
- 26 pictures and fonts nothing draws any more are gone from `Media/`; `tools/make_kit.py` writes the rest and
  `docs/assets/ui-asset-manifest.json` lists them.
- `UI.chartChoice.detail` and `UI.chartChoice.history` replace `UI.dealChartRange` and `UI.dealChartView`.
- `tests/test_dialogs.py` covers the pop-up windows and `tests/test_ui_words.py` the capitals, counts, captions
  and the texts kept in tables. The column width test measures the widened columns.
- A page explains an empty list with `table.explain(message, label, onClick)`, and `table.rowNote(row, note)`
  puts a second small line under a row's name. `F.Advisor.counts()` and `F.Advisor.purse()` feed the two
  cards of the plan. Pages set fonts through `UITheme.useFont` and `UITheme.wordmarkFont`.
- `Core/Rules.lua` holds the fields of Settings with their units, ranges and hints, the profile lists and the
  settings package. `UI/UISettingsForm.lua` holds what the Modern and Classic pages share. Migration 14 adds
  `settingsUnits` and the seven strategy switches without changing a value. `tests/test_preferences.py` covers
  units, limits, posting rules, packages and the seven strategies in both windows.
- The `UpdateUIPanelPositions` hooks (UIWindow, UIMerchant) and the auction house `OnShow` hook
  are replaced by watcher frames (`W.houseWatch`, `MW.parkWatch`) that run only while the game's
  frame is ours to place. The Expected tile reuses a deal's estimate for 10 seconds while that
  deal is unchanged, instead of dropping every estimate on each `F.Engine.changed()`.
- `UI.layoutChips(chips, force)` skips a layout whose chips, captions, counts, width, scale and
  text size are unchanged; font and scale changes pass `force`. `UI.updateDealInsight` and
  `UI.previewMarket` skip a panel whose item, figures, revision, second, language, icon and name
  are unchanged. `Trade.runTargets(true)` picks the next deal in one pass and `Trade.runCount()`
  counts without sorting. A deal's evaluation shares its site demand and Sure readers between
  items and `Trade.expectedHours` reads the own-outcome figures without a table. The post duration estimate no longer builds a cost table or a deposit key
  string per item, and a commodity's deposit reader is made once (together 8% less garbage
  in a 3,000-item scan). `Market.evaluate` keeps the exit prices of a row in one shared list
  instead of a table per row, 65 bytes less for each of a scan's rows. The review key sets (`Deals.appendReviews`), the route set
  (`countRoutes`) and `UI.vendorOrder` are cleared and reused instead of rebuilt.

## [3.7.0-beta.3] - 2026-12-21

### Added

- **Keep items at the merchant** (asked on CurseForge). In the merchant window's Forever Flip tab,
  each row of Sell to this merchant has Keep: the item leaves the list and Sell all, Sell and the
  posting queues leave it in your bags, at every merchant, until you return it. Kept (N) above the
  list shows the kept items in your bags, each with Return to sale. It is the same list as Hide on
  Selling → My items.

### Changed

- **The Warcraft look uses the game's own art.** The window sits on the rock of the game's frames
  in their metal border, buttons are the game's red and stone panel buttons with gold captions,
  the menu and its pages are the auction house's category buttons, and lists sit on its dark
  panels. Category buttons keep the game's size and sit in the middle of their rows. The chosen
  button of a set (7 days, Current deals, the loaded interface) reads as pressed in rather than
  greyed out. The Analytics charts use gold, and the On the auction house part is blue, so it
  stays apart from your gold. Accent colour is off, because the look always uses the game's gold.
  Fields and scroll bars keep their shapes.

### Fixed

- **Only while holding Shift works on every tooltip** (reported on CurseForge). Pressing Shift
  over a tooltip that is already open now adds the Forever Flip lines. Before, only bag items
  showed them, because the game redraws those by itself; auction rows and chat links stayed
  without them. Letting go of Shift removes the lines the next time the game draws the tooltip.

## [3.7.0-beta.2] - 2026-12-21

### Added

- **Hover a bar of the Analytics profit chart to see that day's results** (asked on Discord). The
  tooltip gives the date, profit, earned, spent and how many sales and buys; on Today each bar is
  an hour. The whole column under a bar answers, so a day of a few coppers is easy to point at.
  Works in the Modern and Classic 3.5 windows.
- **Search in the background can be turned off** (asked by Gimics). Settings → Deals → Checks and
  buying → Search in the background. Off, Forever Flip searches the auction house only when you
  click: the quick check of found deals, the sniper, automatic checks and repeated scans wait, so
  Auctionator and other addons can post without waiting for our searches. Even with it on, all of
  them now wait while another addon's auction page is open.
- **One minimum profit and return for every kind of deal** (asked by Gimics). Settings → Presets →
  Every deal sits above the resale and vendor limits and raises any of them that is lower, for
  resale, market reset, vendor, disenchant, bids and Between houses alike, so the 5-copper deals of
  every list stay out from one place. Both are 0 (off) until you set them; a preset leaves them
  alone. In Classic 3.5 they are on the Presets page under the vendor limits.
- **A short guide in the game** (asked by sazbadashie). Type /ff guide, or press Guide beside
  Discord and GitHub: what Profit, Est./day, Sure and the other numbers mean, the kinds of deals,
  Review only, what to check before you buy and the settings worth a look.
- **The Warcraft look** (asked by sazbadashie). Settings → Interface has Warcraft beside Modern and
  Classic 3.5: the Modern window and its pages in the warm stone, bronze and gold of the game's own
  frames, with the game's fonts. It applies after /reload, and a settings reset keeps it.
- **Discord and GitHub on the welcome window.** The Welcome step, which opens after an update,
  has the same Community card as the first Settings page: Discord to talk with players and get
  help, GitHub for support and Forever Flip Sync.
- **Sync says when a new version is out.** From the next Sync on, a Windows notice comes once for
  each new Forever Flip or Sync release, and GitHub updates shows Restart once a new Sync is
  downloaded.
- **Reduce motion setting.** Settings → Interface → UI scale has a Reduce motion box that opens the
  auction house and switches pages without the short fade and keeps the toolbar icons still. The
  game's own reduce motion option does the same where the client has it.

### Changed

- **The hourly site prices take less time after login.** Merging the last few hours no longer
  reads every item's month back and packs it again: only the newest day of each item changes, so
  the import does about a third less work and makes 40% fewer short-lived tables. An import that a
  `/reload` or logout cuts short continues at the item it stopped at instead of starting the house
  over.
- **Less memory for item records you are not using.** An item record left unread for 15 minutes
  is kept compressed in memory, about half its size, and comes back unchanged the moment a page,
  tooltip or scan reads it. The saved file is written exactly as before. `/ff memory` shows how many
  items are compressed. Clients without the game's compression call keep the records as they were.
- **Sync imports release what they used.** After a login import, the scans and sales it merged
  are dropped from memory; an import cut short keeps them for the next try. A full scan's waiting
  rows are let go as they are read.
- **Lots at one price keep the game's order** on an exact check, instead of swapping when the
  list was sorted again.
- **The window opens and switches pages with less work.** A page is built the first time it is
  opened instead of all fifteen at login, and a second click on the menu within one frame goes
  straight to the last page clicked. Scrolling a list moves its rows and repaints only the ones that
  come into view, and a cell whose text did not change is not written again.
- **Item names load in the order of the screen without losing any.** Rows you scroll away from go
  back into the background queue instead of being dropped when it was full, and an item already
  asked for is not asked for twice.
- **Check all and the quick scan keep less in memory.** On a test house of 5,000 items Check all
  took 14% less time and kept 39% less, and the quick scan kept 19% less, with the same deals and
  the same exact answers.
- **Logging out has less left to save.** While the game is idle, up to 1,024 unchanged items are
  prepared for the save in advance; any item that changed after that is saved fresh.
- **Moving items in the bags reads only the bag that changed** instead of every bag, so the stock
  of each character stays up to date without a pass over all bags.
- **Saved prices take a fifth less memory while you play.** An item's last scan and the figures a
  scan or a site pack writes one by one (lots, units, site charts) wait in one short text while
  the item is not in use, and are read back when something needs them. On two houses with 62,000
  items this took Forever Flip from 189 MB to 152 MB after login. The saved file is written exactly
  as before, so an older Forever Flip still reads it; logging out takes about half a second longer.

### Fixed

- **A disenchant deal warns that one item can bring less than its price** (reported in the
  CurseForge comments). Its value is the average of many disenchants, so a deal of fewer than five
  items now says so before you buy, and names your own lowest result when it was under the price.
- **The game's guild Discord calls no longer fill the chat with errors.** GetGuildLinkStatus,
  IsUserOAuthed, UpdateGuildLobby and UpdateDiscordServers belong to the game's own guild window;
  Forever Flip never calls them. They keep one record each in /ff diag, marked as the game's
  guild Discord window, instead of a chat line and a new record every minute that pushed the
  useful ones out. Leaving a merchant now hides only the game's purchase prompts that are shown,
  so our code rewrites the game's list of popups less often. A cause on our side is not yet
  confirmed.
- **Sells at shows gold, silver and coins like the other columns.** A sell price too long for its
  column, as in the narrow Classic window, turned into decimal gold (3.1266g). It now leaves out
  only the copper (3g 12s), as Profit does; the exact price stays in the detail under the table.
- **Memory comes back within seconds after a full scan.** A scan of a large house leaves over a
  gigabyte of short-lived data behind, and the game's collector took minutes to reach it, so the
  Escape menu showed Forever Flip at 600 to 770 MB long after the scan. Once the memory has grown
  that much, Forever Flip now gives the collector a few small steps each frame until it has caught
  up: the same work, done sooner and spread over frames.
- **The quick scan reads the auction house about a third faster.** A browse row priced above what
  any resale of the item could pay is passed over before its sales are worked out. Before, every
  ending of every piece of gear had its sales worked out from its daily records, and a quick scan
  of 14,000 items ran past its three minutes and stopped.
- **Building the Analytics lists takes half the memory.** The daily records of each item are read
  into tables reused from items read earlier, so one build on a house of 46,000 items allocates
  174 MB instead of 319 MB, with the same lists.


## [3.7.0-beta.1] - 2026-12-20

### Added

- **Auto sale on the Selling page, the new default.** Beside Quick and Patient, Auto picks one of
  them for each item: Patient when the usual price is at least 10% over Sells at and the item sells
  at the usual price fast enough to sell your whole stack within 2 days, otherwise Quick. The post
  box says which it picked and why. A Quick or Patient you chose before stays chosen.
- **Discord and GitHub buttons in Settings.** The first Settings page and the game's
  Options → AddOns → Forever Flip say what each is for: Discord to talk with players and get help,
  GitHub for support and Forever Flip Sync, the app that updates prices every hour. A click shows
  the link ready to copy with Ctrl+C.
- **Remove any row from any Advisor tab.** Right-click a row on Gathering, Houses, Rivals,
  Warehouse or Merchants and confirm, as on Plan and Stock review. Only the row goes; the prices
  and records behind it stay. Settings → Data → Bring back shows every removed row again.
- **Remove stock you no longer have from Advisor → Stock review.** Right-click a row of your own
  stock (sold or used where Forever Flip did not see it) and confirm. The record stays for the
  Journal; the row returns if you buy the item again.
- **Disenchant items under your limits can be approved once.** On the Disenchant page, a
  Review only item that has been price-checked gets Approve once, as To vendor has: it checks the
  price again and allows one purchase of that auction, which Buy then makes. A dearer price needs
  another approval.
- **Approve once names the limit that holds the item back.** Its tooltip, on To vendor and
  Disenchant, lists each limit the item misses with your setting and the item's figure (for
  example Resale return, set 20%, here 9%) and where to change it.
- **Settings → Interface → Forever Flip merchant window.** Turn it off to open merchants on the
  game's own window; the Forever Flip button beside it still opens ours for that visit.
- **Shift-click an item into the Buy page's search line.** While the search line on Forever Flip's
  Buy page has the cursor, Shift-clicking an item in your bags (or a link in chat) puts its name
  there and searches, as the game's own auction house does. Gear keeps its ending, so its versions
  show under View variants; the line keeps the cursor, so the next Shift-click searches the next
  item. A chat line being typed and the other item fields still take the link as before.
- **DEV mode measures what the addon costs the game.** Each click, key, menu choice and page change
  is saved with the time in its handler and the time until the window drew the answer, and the
  memory it allocated. Every event and every part of a frame is counted with its time and memory,
  and every 30 seconds the trace gets the addon's memory and its time per frame from the game's
  addon profiler. Settings > Developer has two new buttons: Addon load (memory, time per frame,
  frames over 5 to 100 ms, then the processes by time and by memory) and Player actions (the last
  actions and the slowest ones). `/ff trace load` and `/ff trace actions` print the same.
- **DEV mode says what each 30 seconds went on.** Every load sample adds the frame parts, events,
  pages and clicks that took the most time and memory since the last sample, and how many saved
  item records each one read back or packed again and how many Sure figures it worked out anew, so
  a rise in memory or time per frame names its cause. The shared import writes one line per pack
  (skipped, or merged whole and why) and its total, the logout writes the time of each step, and
  `/ff trace memory` counts the item records open in memory per house. In DEV mode the trace keeps
  5,000 lines instead of 2,000, so a test of every page and button stays in it.

### Fixed

- **The quick scan and the sniper keep going while you read the deals.** They pause only while
  the pointer is on the bar with Buy, Check price and Ignore item under a checked deal, because a
  pause over the whole list missed new deals.
- **The Community card fits its line without Pixel Perfect.** The game's fonts drew larger there
  and cut the text short before the Discord button; the line now steps its size down to fit.
- **The auction house opens even when Forever Flip's window was left off screen.** Its window could
  be dragged past a screen edge, or stay there after a change of screen or scale, and with the game's
  own auction window waiting out of sight behind it, a click on the auctioneer showed nothing. Each
  opening now puts the window back at its first place when its header cannot be reached; tucking it
  behind an edge with part of the header showing still works. `/ff bug` now says where the window is.
- **Buy stays on while the sniper or Check all searches** (reported by ciollasma). Each of their
  searches turned Buy grey for a moment, so a deal could be gone before it came back. Buy now stays
  on for a checked deal: if the auction house is still answering a search, the click says so and
  pauses the background, and the next click buys. This covers Deals, Simple mode, the Shopping list,
  the Buy page and the Between houses trip, whose button also read Check price and checked the deal
  again instead of buying it. A search you asked for, a post and the deal's own check still turn Buy
  off.
- **Cancel answers a click while the auction house is busy.** On the Auctions page the button looked
  ready and did nothing; on the Selling page the click was refused without a word, and Simple mode
  then forgot the selected auction and cancelled the next undercut instead. Each now says the
  auction house is busy and keeps the auction, so the next click cancels it.
- **Classic 3.5: Post and Cancel no longer blink while the sniper runs.** They stay on as in the
  modern window, and a click on a busy auction house says so; the next one goes through.
- **The addon's memory no longer climbs while you play, and /reload no longer stalls.** Analytics,
  Between houses, the estimates from similar items, the text of a shared scan and the merge of the
  site's prices read every item of the house and left each one unpacked until the repack minutes
  later: 250 MB on a house of 31,000 items, and the logout then had all of it to pack again (13
  seconds of /reload in a trace). They now read the saved text where it lies and leave it packed,
  the merge packs again what it opened, and packing makes far less garbage. On the same file the
  logout went from 5.7 to 1.0 seconds in a test.
- **The Deals page no longer redraws itself every second.** Each second only the timers and the
  toolbar are redrawn; the page itself when something changes, and every 15 seconds for the ages it
  shows. The page took 30 ms and 860 KB of memory a second. Item data that other addons load, often
  thousands of items a minute, no longer redraws the window at all.
- **A page of deals no longer works out all its Sure figures in the same frame.** Each is kept 15
  to 30 seconds, by its price, so they run out a few at a time instead of in one half-second redraw
  every 30 seconds.
- **The estimates from other endings and gear of the same price cost a quarter of what they did.**
  They are built once after the site's prices are merged (the login built them twice) and after your
  own scans, not for every scan another player shares, and only the price bands still short of
  items read their sales: on 28,590 gear items, 2 seconds of frames and 275 MB became 0.5 seconds
  and 51 MB.
- **Opening Deals no longer freezes the game after a scan.** The count on its Transfer chip
  compares every item of both houses: 2 seconds and 290 MB the first time. It now checks the price
  gap before the sales, keeps the similar items of each house, and after a scan works out the new
  comparison a few milliseconds a frame while the last one shows. The first one after login takes
  0.66 seconds.
- **The Analytics market lists are worked out once every 15 minutes while open, not every
  minute, and read the daily prices 40% faster.**
- **Crafting no longer keeps every old copy of its recipe list in memory.** The crafting choice
  that item tooltips and Selling show for a material kept the recipe rows it was worked out from,
  one copy per item, after every scan or price change: 10 MB after 40 changes with 500 recipes in a
  test. Only the current list is kept now, with the same choices.
- **Refreshing the list of your auctions no longer stalls when you have many.** Matching auctions
  to listings still waiting for their IDs compared every auction with every listing, 135 ms at
  2,000 auctions on each refresh of your auctions; the whole refresh now takes 5 ms.
- **A full scan's lots take a tenth of the memory while they wait for the next price change.** The
  cheapest lots of every item stay for five minutes so a new preset or price prices them again
  without a scan; after the first pass they are packed into text a few milliseconds a frame: 31 MB
  became 2.5 MB on 3,000 items in a test, with the same prices.
- **Price checks older than ten minutes are packed the same way.** Each item you checked kept
  every lot of its answer, thousands for a busy commodity, until you changed house. They come back
  as they were the next time a page or tooltip needs them.
- **Check all no longer redraws the whole Deals page for every deal it confirms.** Confirmed deals
  are drawn at the page's own pace; the row you have selected is still drawn at once. Checking 503
  deals redrew the page 507 times in a test (1.1 seconds and 167 MB of garbage), now 115 times
  (0.2 seconds and 35 MB).
- **The one-second timer redraw no longer counts the deals again.** The counts on the chips and
  the toolbar are kept from the last redraw of the page until something changes: with 2,500 deals
  it took 2 ms and 337 KB a second, now 0.17 ms and 17 KB.
- **Item tooltips no longer keep the items you hover in memory.** Each item's saved record was
  unpacked (6 KB) and stayed open until the repack minutes later; tooltips now read it where it
  lies. The Sure each tooltip works out no longer holds on to the record, and items whose Sure is
  out of date are dropped once more than 300 are kept, instead of when the auction house closes.
- **Bids found by a full scan take half the memory.** Each lot kept for the Bids page is a short
  list instead of a table of named fields, and only the lots that make the page are made whole.

- **Every logout threw away up to 28,000 items, and every login read them back from the shared
  scans.** The saved file can hold only so many separate values, so each logout dropped the items
  seen longest ago; the next login then merged the twelve shared scans again to restore them, which
  took minutes of frames, 700 MB of memory churn and a 14-second /reload. Each house's items are
  now saved together in a few long strings: all 48,888 items of the house this was measured on stay,
  and once the shared scans are merged a login does not read them again until Sync brings new ones.
  If you go back to an older version, it starts with an empty item history (it keeps the saved data
  untouched), and the history comes back when you update again.

- **Classic 3.5 under ElvUI takes ElvUI's look on more of its parts.** Column headers, insets, the
  Forever Flip tabs, the Simple window and the Journal's CSV box no longer keep the game's art
  beside ElvUI's flat windows. Its windows and tabs are named Forever Flip.
- **The Buy materials window now looks like the addon's other tables.** Buy order no longer runs
  into Pay up to: it moves to a line of its own when both do not fit. The chosen allowance and
  order are marked. Rows have stripes, a hover highlight and the item icon ring, and a switched-off
  material dims across the whole row. A Status column appears only while the purchases run, and it
  marks the material being bought. Once everything is bought the window says how many materials
  it bought and offers only Close, the bought rows are marked green, and its switches no longer
  show the game's grey tick stretched over them while the purchase runs.

- **The red number at Selling counts only the undercut auctions whose advice waits for your
  answer.** It is what Answer next goes through; advice to wait, and auctions you already answered,
  are no longer counted.
- **Classic 3.5: Buy materials lists the materials again.**
 The window stopped before its rows and
  its Cancel and Buy materials buttons, so nothing could be bought from it in Classic.
- **Classic 3.5: the Shopping list's controls no longer run into each other.** My list puts the
  item, its price and amount, the plan and the list's buttons on rows of their own, and Ignore item
  stays inside the window. On My bids the plan no longer covers Refresh and Bid again.
- **Classic 3.5: the Automation settings fit in the window.** The last options no longer run
  below it.
- **Classic 3.5: the item tooltip's ==== lines reach the edge.** The header and the X line were a
  sign or two short of the lines between them and ended apart; now both span the tooltip.

### Changed

- **The saved prices take less than half the memory, and the game loads them faster.** Each item's
  daily prices and sales estimates, and the list of each item's versions, are kept as one line of
  text while unused, instead of dozens of small tables: on a file of 16,169 items the addon's data
  went from 176 MB to 66 MB and 567,000 tables to 74,000, so the game's memory clean-up has much
  less to walk through and stutters less, and the saved file reads in a fifth of the time. Nothing is lost: an item is read back the
  first time a page, tooltip or scan needs it, and packed again five minutes later.
- **A full scan takes 10 to 30% less time.** The deal checks no longer look up your character
  again for every item, and the sales estimate reads the 30-day chart without making a table per
  day. A scan of the same items gives the same deals and the same item records as before; only the
  time and memory it takes changed.

- **The addon folder is about a third of its size: 33 MB down to 12 MB.** The windows, tabs
  and text look the same. Restart the game fully once after the update, because the client finds
  new picture files only at start-up.

### Development

- A full scan keeps a waiting row only by item (`j.waitBy`); `j.deferred` holds just the rows read
  without an item and is read again when the wait begins. `Crafting.materialCache` is one
  generation (`rows`, `history`, `Engine.version`) with `items[id]`.
- `Util.packRows`/`Util.unpackRows` write lot rows (unit, qty, auctionID, band, owner, owners,
  priceOwners) as one string and refuse a row with any other field. `Scan.last.profileGroups` is
  packed after the first reprice (`group.packedRows`, read through `Scan.unpackGroup`), and
  `Trade.packPrices` packs `Trade.prices` entries older than `Trade.PACK_AFTER` behind a metatable
  that unpacks `check.rows` on first read. `Bids.consider` stores array records with an `__index`
  by field name; `Bids.rank` builds plain tables only for the kept candidates.
- `UI.dealCount` reuses its counts during `UI.refreshTimers` (`UI.timersPass`) until
  `Engine.version`, `UI.countRound` or the filter changes. `Deals.add` skips `Engine.urgent` for a
  key of the running batch unless it is selected. `Deals.sureCache` holds its record tables weakly
  and `Deals.sureSweep` drops entries out of date past `Deals.SURE_ITEMS`. Item tooltips run inside
  `Data.reading`. `Sniper` updates `lows[id]` in place.

- `Data.reading(fn, ...)` reads packed item records in place for sweeps: decoded copies of the last
  `Data.SCRATCH_KEEP` records, the record keeps its strings, and of `h.z` only the field asked for
  is decoded (`Data.decodeField`). `Data.isOpen`, `Data.decodeTagged`. The day and value codecs
  write into one reused buffer and parse with plain finds; `tests/test_packed_history.py` holds
  them to the old output.
- Core's one-second tick sets `E.timersDue` (`UI.refreshTimers`) and a whole redraw only on
  `E.lateDirty` (item data the addon asked for: `AH.keyArrived`, `Compat.nameArrived`) or every
  `E.SLOW_REDRAW` seconds; the Classic window keeps the whole redraw.
- `Deals.SURE_SPREAD`, `Deals.PEER_REFRESH`; gear peers keep `ids` and build an item's endings on
  demand. `Advisor.housesStep` runs the Between houses comparison in slices (`Advisor.HOUSES_MS`).
- DEV mode's load line counts records read in place.

- Pictures in `Media/` are run-length encoded TGA (`tools/tga.py`, `tools/icons/tga.mjs`); the
  game reads it and the pixels are unchanged. `Logo.tga` stays uncompressed for the AddOns list.
  A palettized BLP with one bit of alpha showed WoW's green missing texture, so the window hatch
  stays TGA.
- The page tab ends (`Codex-chip`) are 216 overlay cells, one per sub-pixel phase, laid over the
  window hatch instead of 3,345 baked tiles: 2.6 MB down to 167 KB.
- Fonts keep only the letters WoW text can show (Latin up to Extended-B, Cyrillic, punctuation and
  symbols); kept glyphs, widths and hinting are unchanged. `Codex-Chart`, `Codex-Merchant`, the
  unused `Inter-*.ttf` copies and the `Codex-emblem` duplicate of `Logo` are gone, and the
  renderer's Carlito moved to `tools/render/fonts/`.
- Removed functions, translations and field writes that nothing reads.
- `tools/render/render.py classic[:page]` draws the Classic window, and `tools/render/overlaps.py`
  lists controls that overlap or leave it; `tests/test_classic_layout.py` keeps the Classic
  Shopping list, My bids and Settings pages apart and inside the window.

## [3.6.0] - 2026-12-19

**Forever Flip 0x36 + Sync 0xAD** brings the changes since 0x34 to the stable channel.
[Compare the two releases](https://github.com/ErorNya/ForeverFlip/compare/v3.4.0...v3.6.0).

### Upgrading from 0x34 or a beta

1. Exit WoW and quit Sync from the tray. Back up the addon folder and each account's
   `WTF/Account/<ACCOUNT>/SavedVariables/` folder. If you use Sync, back up its profile too.
2. Update **ForeverFlipSync.exe** first if you use it. Replace `Interface/AddOns/ForeverFlip`
   with the folder from **ForeverFlip-3.6.0.zip** or let Sync install it. Leave **Beta versions**
   off for stable releases.
3. Start WoW again. A full restart loads the new files. Check `/ff diag` for `3.6.0`.

Your journal, stock and price history move over on the first login. Posting limits now apply to
all items. Per-item posting rules and the craft queue have been removed. Keep your backup because
0x34 cannot read the new history layout. [Upgrade and recovery](docs/saved-data.md#upgrading-from-0x34).

### Added

- **Choose Modern or Classic 3.5 and set your spending limits on the first visit.** Simple mode
  puts buying, selling and your auctions in a smaller window. Expert mode shows all strategies.
  Open other auction addons under More. You can return to the game's window for one visit.
- **Compare prices over 24 hours, 7 days or 30 days.** Right-click an item to see its history
  and order book. Gaps stay blank. Buy on and Sell on use two-hour windows when an hourly
  profile is available. The Sales chart explains when Est./day comes from an estimate.
- **Buy materials for a recipe or a whole levelling plan.** Check your bags, pick quantities,
  skip materials and set the buying order. Pay up to allows the planned price, 10% more or
  25% more. Check the total against your gold before buying. Each purchase needs your click.
- **Compare auction houses before you travel.** Between houses counts the selling house's cut
  and demand. Accept a route to keep those items for the destination.
- **Review purchases across characters.** Switch the Journal and Analytics between this character
  and the realm. Ctrl-click or Shift-click rows to total them. Review Auctionator lists before
  import. Ignore a seller to skip their offers when buying.
- **Sync can fetch a week of site prices without an account.** Under Auction prices, choose
  Get 7 day prices [Beta]. The public helper downloads up to seven daily prices per item.
  GitHub community scans and your own history stay separate. [How to update prices](docs/community.md#site-prices).

### Changed

- **Check all checks the leading offers first.** Large lists get a price check and a closer
  look at the top ten offers. Shift-click to check every listing. Buying still checks the exact
  lots. Click a deal banner to open that deal.
- **A tilde marks estimated demand.** Est./day and Sure can use similar items and changes in
  stock when sales are scarce. A missing sale on the chart stays missing.
- **Choose a portable or a full installation of Sync.** Both install the same public helper.
  Portable keeps settings beside the app. A full installation uses your Windows profile.
  Sync shows download progress, remembers the result and explains failed GitHub sign-ins.

### Fixed

- **Installing while WoW is running asks for a restart.** If the game loaded an older file list,
  Forever Flip stops before changing saved data. Type `/ff` to see the message again.
- **Sale invoices count once, even if you take the gold with the game's buttons.** The Journal
  books the sale amount and auction cut as soon as the invoice is visible.
- **The merchant window comes back with readable tabs and prices.** Game window restores
  Merchant and Buyback on screen. Selling and the item tooltip agree when a learned recipe
  makes a material worth keeping.
- **The auction window opens with ElvUI or EllesmereUI.** Pages and Settings load even when
  another addon styles the text fields.
- **Stop keeps your material choices.** Long lists scroll inside the window. Hover over a
  disabled Buy materials button to see what the recipe or plan still needs.
- **Advisor remembers removed site plans and stock entries.** If you already have imported
  plans, right-click a plan or item and confirm Remove. Your prices and journal stay intact.
- **Large price histories take less time to save.** At logout the addon now rounds estimates
  and counts the values in one pass. The limits on saved data stay the same.

## [3.6.0-beta.4] - 2026-12-19

### Fixed

- **The window builds whole under ElvUI or EllesmereUI.** With either styling the text fields, opening
  the auction house stopped with an error, and the pages, the Sniper switch and Settings stayed blank.


## [3.6.0-beta.3] - 2026-12-19

### Added

- **Sync: Get 7 day prices [Beta].** The released Sync has a button under Auction prices that installs
  seven days of the site's prices for your auction houses, with no account and no visit to the site.
  Use /reload in game afterwards. Site sign-in is not part of the released Sync for now.
- **A setup window on the first visit to the auction house, and what is new after each update.**
  Five steps: the release notes, the look (Modern or Classic 3.5, simple or expert mode, window
  size), a trading preset, spending limits and helpers (sniper, deal banner, sound, tooltip prices,
  automatic scan). The auction window stays hidden until the setup ends, so the first choices
  come before the first page. **Skip setup** keeps the defaults; after an update the window opens once
  on the notes, and **Next** walks through the setup again. Window size offers **Pixel Perfect**
  beside 80% to 110%, and each helper has an on/off switch. Pointing at a trading preset lists its
  thresholds in plain words, and the step explains ROI: the profit as a share of what you pay.
- **A click on the deal banner opens that deal.** Deals opens on All with the deal selected,
  scrolled into view and checked, so Buy is the next click. Pointing at the banner keeps it on
  screen; a right-click closes it. A shopping-list find opens the Shopping list.
- **Est./day and Sure show an estimate for plain items with no sales of their own,** from similar
  items at about the same price, greyed with ~. Many deals showed only "-" there.

### Changed

- **Check all on a large Deals list checks every price in one query and the listings of the 10
  leading offers,** as the guide says. It checked each of 110 listings one by one, which took minutes.
  Shift-click still checks every listing, and buying always checks its own lots first.
- **Simple mode moves the main window left by half the small window's width,** so the two sit
  centred together where the main window was; Expert mode moves it back. A small window you dragged
  elsewhere leaves the main window in place.
- **All counts what the strategy pages list, each item once.** It left out the offers from the
  scan that wait for a check, so All read 6 beside To vendor 69. The side menu's Deals badge and the
  line "Deals: … • checked: …" show the same number as All now.
- **Neutral, Alliance and Horde auction houses have their colours** on Between houses' route line.
- **Post, Cancel and Bid stay pressable while Check all or the sniper search in the background,**
  because they blinked on and off with every search. A click while the server is busy makes the
  background searches rest, and the next click goes through.
- **Clicking the selected Shopping list row again keeps its fresh check** instead of searching again,
  so the list no longer stays on "checking". **Check price** still checks again.
- Pages redraw twice a second while Check all or the sniper work in the background (four times
  before), and at once after your own click.
- Coins in tables use the next sharper picture size, because a coin stretched a fraction of a pixel
  past its picture looked blurred at 80% and 117% window size.

### Fixed

- **Journal and Analytics history saved by 3.4 comes back.** 3.4 kept a character under realm and first
  name; the beta uses the full name and could leave the old journal, stock and gold behind, so the
  pages stayed blank. At login the old record now joins the current one, once; records 3.4 wrote after
  a downgrade join it too.
- **A preset changes the deals listed, even on an older scan.** Deals that no longer meet the new limits
  are held back and come back under looser ones; a new scan is needed for deals the scan's own limits
  left out.
- **Advisor's Plan says how many leads still need a review**, so its count of deals to buy adds up with
  the Deals page.
- **Game window on the merchant shows the merchant's own window again.** It used to hide ours and show
  nothing, because the game had moved its window far off screen while ours covered it.
- **Buy materials no longer stops when the planned price is gone.** It says the current price and buys at
  it on your next click; when fewer units are listed than planned, it buys what is there.
- **Est./day and Sure show for gear and rarely sold items.** Without any sales seen, they come from how
  fast the item's listings disappear day to day, marked with ~.
- **The 24 H sales chart fills in between site updates.** The growth of today's units sold from one site
  update to the next counts as that hour's sales, until the site sends its own hourly records.
- **Undercuts give chances instead of "chance unknown".** Without your own scans of the item, they use its
  Est./day and how often its hourly price drops; the line says where the figure comes from.
- **Advisor → Stock review lists the stock the site counts for your account**, all characters together,
  once Sync and the site are updated.
- **Classic Settings → Display puts Window size, Language and Interface on their own rows**, so the rules
  no longer cross the buttons.
- **The Classic window keeps the same answers as Modern.** Shared page helpers now use one implementation,
  so Sure, demand, key capture and item tooltips do not drift between the two layouts. The Classic key
  catcher also releases the keyboard when its page closes.
- **A lost auction row is not counted as a sale when the scan became short.** The scan keeps the previous
  lot history until a complete comparison proves that the item sold.
- **Own errors are recorded in the Errors log.** Calls that belong to Forever Flip now report their
  failure while optional game calls remain guarded.

- **Sync finds your characters' auction houses again.** It compared the game's folder
  `Lasqa-Twinpeaks` with the name the addon saves, `Lasqa Twinpeaks`, found no match and so had no
  house for site prices ("No character market found") or the community scan column.
- **Sync no longer lists old duplicates as refused uploads.** A scan the data repository already
  had counts as published, and a real refusal shows for a week.
- **The vendor minimum profit counts for each unit of a stack you hold, as Settings says.** A stack
  passed it on its total: five units a merchant paid 5c over cost each cleared a 10c minimum, so the
  item showed as paying both ways (AH / V) and could go to the merchant's list.

### Development

- A release attaches only the addon zip and `ForeverFlipSync.exe`. The two source archives and
  `SHA256SUMS.txt` repeated what GitHub already gives: the tag's source archives, the Sync source at
  the exact commit (linked in the notes) and each file's SHA-256 on the release page.
- `devflow.py` passes commit messages to git and reads git, gh and test output as UTF-8, because
  Windows' ANSI code page stopped a commit on `→` after staging everything.

## [3.6.0-beta.2] - 2026-12-18

**Forever Flip 0x36b2 and Sync 0xADb2** (3.6.0-beta.2). Close the game and Sync first.
Back up the addon folders and SavedVariables. Update Sync before installing the addon,
then start the game again. Use `/ff diag` to check the loaded version.

### Added

- **Sure uses the site's sales when your own scans have not measured an item yet.** Before, Sure read
  "unknown" until two of your full scans had compared its lots. The site rate gives a Sure marked with
  ~, never above 60%, and once your scans see sales it only steers their first day.
- **The Shopping list suggests items as you type.** Names start to match after two letters, with
  the usual price beside each. Use Up, Down and Enter to pick one. A pick fills "Up to" with the usual
  price when that box is empty. **Add** now sits beside the field, and Enter adds too.

### Changed

- **The chart's views are one bar with icons:** History, Buy time, Sell time and Sales. Each segment
  keeps its icon when its name does not fit, so the bar no longer runs into the facts beside it.
- **The price history window lists its facts as rows:** a name on the left and a figure on the right.
  The chart is unchanged.
- **The merchant window uses the main window's frame, with cut top-left and bottom-right corners.**
  The sell and buy sections are now cards with headings.
- **The deal line under the table shows profit after the deposit and profit if the item sells on the
  first post**, so it matches the Profit column.
- **On a page with only reviews, the main button opens the first review** instead of a disabled
  **Review only**.
- **The auction house window appears once it is filled.** Before, three partial redraws were visible.
- Classic 3.5 lists the eight preset thresholds on **Presets** too, and a preset no longer clears
  what you typed in other boxes.

### Fixed

- The selected and hovered table row reaches the right edge of the table.
- More opens over another addon's page, and the header stays visible after leaving More.
- On To vendor with nothing selected, **Buy first** and **Buy** no longer show together.
- **Recipe and manual tooltips describe the recipe itself.** They showed the prices, sales and
  advice of the item the recipe makes, because the game hands that item's link to the tooltip
  (#15).
- **Sync says when your own upload was refused.** "0 scans ready" now adds the data
  repository's answer, such as a GitHub account younger than 7 days, so a refused upload no
  longer looks like a broken download (#14).

### Development

- The tests load the addon's compiled Lua once per process instead of compiling it for every test,
  which took 0.11 s of each test's 0.14 s: the suite needs half the processor time, and
  `tools/build.py` runs it in parallel like the hooks (38 s here instead of several minutes).
- Twelve small test modules joined their neighbours (raw scans, tooltips, shopping, the window, the
  review pairs); all 2325 tests stay.
- `devflow.py` lost `stop`, `prepare-message` and the `prepare-commit-msg` hook, whose
  "Change N file(s)" messages said nothing; `commit` and a release with pending changes need a
  message. A release no longer runs the suite a third time in its build check, and the release
  workflow packages without running it again.
- CI checks StyLua and pyflakes once, on Linux, and still runs the tests on Linux and Windows.

## [3.6.0-beta.1] - 2026-12-17

**Forever Flip 0x36b and Sync 0xADb** (3.6.0-beta.1). Close the game and Sync first.
Back up the addon folders and SavedVariables. Update Sync before installing the addon,
then start the game again. Use `/ff diag` to check the loaded version.

### Added

- Choose **Modern** or **Classic 3.5** under **Settings → Interface** for all addon windows.
  In Classic, the switch is in **Settings → Display**. Reload to apply the choice.
  Sync has its own **Classic appearance** switch.
- **Price history**, **Best time to buy** and **Best time to sell** offer hourly prices
  for **24 H** or daily prices for **7 D** and **30 D**. Missing observations stay blank.
  The history window shows the observed low and high for the selected period separately
  from the **Best time to post** forecast.
- Sync checks character folders and saved data for each region, mode and faction, including
  the matching neutral market. Website prices and forecasts are separate from GitHub community
  scans. A fresh personal scan takes priority. Buying and posting still require a live check.

- Open the standard auction window for this visit from Settings → Interface → Opening.
  Select the Forever Flip tab to return.
- Review promising first-scan listings under Resale and smaller positive margins under
  To vendor. These rows stay out of Buy, Check all and profit totals. Settings → Deals
  controls their visibility.
- Open **?** on Crafting for recipe import steps and the number saved on this character.
- See the same offer in every qualifying Deals category. Selling remembers the strategy chosen
  at purchase and lets you override it. Empty Resale and To vendor lists explain exclusions.
- Open Settings → Developer for scan timings, slow searches and optional DEV tracing.
- View up to 14 days of local Auctionator 359 prices while Forever Flip builds its history.
  Review an Auctionator shopping list from the addon, pasted text or item IDs.
- Ignore sellers from Deals and Rivals. The selling price still accounts for their listings.
- Switch Journal and Analytics between this character and all characters on the realm. Export
  the owner in CSV and total selected rows in Journal, Selling and Analytics with Ctrl and Shift.
- Show gold, deals and scan age on a LibDataBroker display.
- Store private active buyouts by auction house for opt-in undercut alerts through Sync.
- See the last posting restriction of the session in `/ff diag` and `/ff bug`, including
  combat lockdown and client restrictions when sending the request and receiving the reply.
- Compare Est./day and posted Sure offline with the official pack, hourly snapshots and
  invoice-backed sales. See [the measured differences](docs/how-it-works.md#sales-calibration-on-14-december-2026).

- **Plans you make on the [Forever Flip site](https://forflip.duckdns.org) come into the game.** Sign in to the site from Sync's
  sharing panel once; after that every Sync pass brings your active plans for this realm and sends
  your journal back, so the site can show what each plan has bought and earned. A plan's buy rows
  show up on the Shopping list with its price limit and the quantity still to buy, your own rule for
  the same item still comes first, and the row disappears once the quantity is bought. Selling never
  suggests a price below what the plan paid for an item it means to resell, and shows the plan's
  target price. Advisor → Plan lists each plan with what is left to buy. Nothing is bought or posted
  on its own: the live check before Buy and the price checks are the same as before. `/reload`
  after Sync brings a new plan.

### Changed

- **The GitHub repositories carry the Forever Flip name**: `ErorNya/ForeverFlip`,
  `ErorNya/ForeverFlipSync` and `ErorNya/ForeverFlip-Data`. Links to the old repository names and released
  Sync helpers keep working, because GitHub forwards them.
- Forever Flip holds less memory. A daily price record with one source saves that source's prices once, which takes about 45 MB off a 55 MB saved file once loaded, from the second login after the update. Joining a full scan's lines for the Sync helper leaves about half the throwaway text it did, some 40 MB less for the game to collect after each full scan. With ignored sellers, a scan reads each seller's name once instead of once per auction and copies an item's lots only when one of them is left out.

- Website forecasts now share the addon's `Sure` and `Est./day` definitions. Approximate and thin histories stay labelled, and every deal strategy remains independently visible when an offer qualifies for more than one route.

- Forever Flip opens first with a redesigned mode chooser. The game auction window
  retains its own appearance. The scan summary includes empty counters after a reset.
- Settings panels follow the size of their contents across all eight tabs. Manual sizing
  and Pixel Perfect share one scale control.
- Pixel Perfect aligns icons, tab borders and switches to the screen grid. Larger labels
  use hinted type without shadows. Deals tabs adapt to long names and wide counters.
- The window background stays inside the top-left corner at fractional UI scales.
- The dedicated chat tab now uses the name Forever Flip. General and channel 1 stay in place.
- Aligned coins, clarified lowercase l, unified price charts and moved the Between houses
  direction controls to the footer. Hover Auto to see the duration of a proposed post.
- Late item data updates deposit costs. Offers that fail the player's limits are removed.
  Changing trading limits cancels open purchase quotes and requires a fresh check.
- Check all screens large lists and checks every remaining offer against live listings.
  Fast check or Ctrl-click screens all prices and checks the ten leading offers and
  unresolved prices. Shift-click requests an exact pass from the start. Selecting a
  screened offer checks it before you can buy it.
- Read site prices downloaded by Sync, including Hardcore houses. Only current, matching
  price packs contribute sales estimates. The addon still verifies purchases in game.
- Vendor deals count all commodity units at the last retained price and can stop before
  expensive lots push the return below your minimum. Resale and Market Reset estimates
  account for the listings removed by the proposed purchase.
- Full scan distinguishes queued requests from time waiting on the server. Full scan and Quick
  scan do less repeated work. Coin icons and the ignored sellers window have been updated.
- When both price packs are enabled, the community pack loads first, then the official prices
  for your auction houses. Both are available when Forever Flip starts its login import.
- **A price shared by one player no longer counts for an item you have never scanned.** With nothing
  of yours to compare it with, one player could set any price for it on the whole realm. Such a price
  now waits until a second player shares one within 10 times of it, and is dropped after a week.
  Prices you paste, the community data from Sync and your own scans count as before.
- **Sync installs an addon update only when GitHub publishes its SHA-256,** as it already did for
  its own update, because the file size alone cannot tell a changed file.
- **Forever Flip has a new look and a window of its own.** It opens in its own window, which you
  drag by its header and which stays where you leave it. Buy, Sell and Auctions in its header are now
  Forever Flip pages too, with the same purchase confirmation and posting rules as the rest of the
  addon, and More opens other addons' tabs. The look is the Forever Flip
  site's: dark grey panels with cut corners and a violet accent. Pages open from the groups on the
  left and the chips above each page; deals have tiles on top, a bar beside every Sure percentage and
  a price chart over 24 hours, 7 days or 30 days. Sell offers a Quick or a Patient price, typed in
  gold, silver and copper, and Settings groups related controls by task. The merchant gets a window of ours too: the
  game's own stays open behind it, and Game window brings it back. A full game restart is needed
  once, because the pictures and fonts are new files. ElvUI and EllesmereUI still style our widgets
  when they run.
- **Forever Flip is back.** Install the `ForeverFlip` folder from the zip with the game closed.
  Look for the gold F coin with a violet trail. Your settings, journal, prices and scans stay in
  `ForeverFlip.lua`. Use `/ff` or `/foreverflip`. Existing key bindings and slash commands still work.
- **The Sync helper is Forever Flip Sync**, in the dark Absolute Error look or the light Porcelain
  one, following Windows' app mode (`FF_SYNC_THEME=dark` or `light` forces one).
- **The auction house tab always uses LibAHTab.** The library (MIT) and LibStub now ship inside the
  addon, so the tab is made the same way Auctionator and TradeSkillMaster make theirs, with or
  without them installed. The hand-built tab stays only as a fallback if the library fails to load.
- **My items opens with fewer bag reads.** The page read every bag slot up to three times per redraw;
  it now reads them once for the view shown (the Hidden view took 178 ms the first time in a trace).
- **Item tooltips no longer recompute every recipe.** With 400 saved recipes one pass took about 8 ms
  and a tooltip made two; the rows are now kept until prices, stock or settings change (about 0.4 ms).
- **The tooltip's rules no longer jitter.** The game redraws an item tooltip while it is shown (a cooldown
  counts down each second) and the header and X lines were fitted again each time, moving by a pixel or
  two; the same block of the same item now keeps its rules.
- **The tooltip's header and X lines pad both sides alike.** A space was added only to the right of the
  middle when the rule needed one, which showed next to the X; spaces now come in pairs, one on each
  side, and a spare "=" goes to the left (the header looked a sign short there).
- **No hitch from a full trace.** Once the trace held 2000 lines, every new line copied them all; it
  now trims a tenth at a time. The sniper's list of gear after a new scan is built about twice as fast.

### Fixed

- More reopens the menu from an external auction tab, including Auctionator, and picks up tabs
  added after the auction house opens.
- Commission and break-even prices use the same copper rounding as the website, including
  neutral sales. Disenchant estimates use the same expected material values.
- Full scans keep gear names and item types that arrive during item loading. Saved rows
  retain their original order, quantities and prices. Rebuilding history can now distinguish
  those equipment variants.
- Toolbar and navigation icons now use artwork sized for the display scale. Small coins
  keep their edges and align with the prices in lists and text.
- Crafting shows the selected product as soon as the list opens and clears the preview
  and queue action when the recipe disappears.
- Sell keeps your quantity and price when the auction house asks for confirmation. Changing the
  order or leaving the page clears that confirmation. A changed or locked bag slot blocks the post.
- The Bids tab stays empty when no bids are available. Auctions without a buyout show a dash.
  On Retail, Sell offers the correct durations and accepts prices in whole silver.
- Community scans keep Cyrillic gear names on Windows. The addon matches the same ending by
  name or number even when Sync writes the name in lower case.
- Sync's `--download-only` leaves your journal, listings and scans on this computer. Signing out
  clears site plans from your configured game folders. A community outage no longer prevents
  Sync from checking the site for prices and plans.
- Sync ignores duplicate scans and prices for another auction house. A late scan outside the
  published window no longer makes old prices look recent.

- **Errors in the addon's own code are no longer swallowed.** A failure while booking taken mail,
  after a scan, in the Buy tab marks, in a price check or in the saved-data size check at logout was
  ignored, so sales could go missing with nothing to report. Each is now logged once.
- **A purchase settled in the Journal keeps its strategy.** A Market reset or Between houses buy that
  got no answer from the server was booked without it, so it was missing from Analytics by strategy
  and did not count against the reset's daily limit.
- **Texts point at the right place.** The vendor margin and the Market reset limits are on Settings →
  General (not "Safety", not "below the list"), the empty Crafting page names the button it really
  shows, and the Market reset no longer says the cut is 5% at a neutral house.
- **Sync helper:** signing out during a sync no longer ends it with an error, and the window no longer
  fails when its icon image is missing.
- **Community data:** an upload that unpacks far beyond any real scan is refused instead of using up
  the memory of the run that processes it.

### Development

- **The addon's windows can be drawn without the game.** `tools/render/render.py` runs the real Lua
  against the simulated client, lays the frames out and paints them with the real pictures, with a
  sample scan. `tools/make_kit.py` draws the pictures and `tools/icons/render.mjs` the icon sheet.
- The Discord release post is a card like the community's own: what is new in English and Ukrainian,
  the date, and buttons for the download, notes, all releases, guide and previous version. Highlights
  can be written in `.github/announcements/<version>.md`.
- Five browse queries share one helper, Mail uses the shared message pattern, and unused code, three
  translations of removed texts and comments left above the wrong functions are cleaned up.
- The Market reset's unused boxes on the Deals page and other code with no effect are removed.
- `tools/savedata.py` honours `git config ff.backups` like `devflow.py`, and the release messages name
  every file a stopped release leaves changed.
- Developer tools prefer `FF_*` and `ff.*` and still accept previous settings.
  Sync's scan format module is now `ffscan.py`.
- `devflow.py commit --help` shows the help; it used to commit and push with "--help" as the message.
- The guides name the real menu and settings pages, scan waits and files a release writes.
- The Sync spinner test no longer fails at random on a fast machine.

## [3.5.0-beta.1] - 2026-12-09

Players see this beta as **0x35b** (ForeverFlip Sync: **0xACb**). Underneath it is 3.5.0-beta.1, so
the updaters still compare it as a version.

### Added

- **Blizzard's auction data** read from a `ForeverFlip_Official` data addon when one is installed
  (written by a collector outside this repository): prices, daily history and a day of sales without
  scanning. **Between houses** then works for houses you never scanned, and the price sources are
  labelled Blizzard.
- **Simple mode**: a small window in the game's own style beside the auction house, with Buy, Sell and My auctions, one
  big button each, for the everyday work without the full tab. It is as tall as the auction house, has a
  progress bar for scans and price checks, and gives way to the tab; switching back opens the game's Buy tab. Shift-click on an item there searches for it in that tab. Its Sell tab reads prices as it opens and, because the
  game allows only one post per press, posts one item per mouse wheel notch over the button.
  **Expert mode** is the tab as before.
- **A welcome page** at the first opening says in three steps what the addon does and asks which mode
  you want.
- **Between houses**, a new strategy: buy at your faction's auction house and sell at the neutral one,
  or back. It plans a trip within your money and bag slots, after the neutral house's 15% cut and
  larger deposit, buys through the shopping list and keeps the goods out of **Post next** until you
  stand at the house they are meant for.
- **Levelling a profession** (Professions → Levelling): what to craft from your skill to a target,
  what to learn on the way and what to buy, at today's prices, so you do not overpay for skill points.
- **A better price chart and an order book**: read any scan with the mouse, see the normal range, buy
  levels onto the shopping list with a click, and see the **best time to post**.
- **Shopping lists** take a limit as a share of the usual price (`80%`), can be exported and imported
  as text (Goldwright's too), and a chat line at login says what is cheap enough now.
- **A warning for decoy prices**: a few cheap units far below the rest make **Post next** say so and
  wait for a second click. The price is not changed for you.
- **How many to carry** to another auction house, with the bag slots and the cost (Advisor → Houses).
- **Tooltips** show the value of the whole stack and your last sale.
- **Outside the auction house**: an add-on compartment entry or minimap button, a page in the game's
  Options, one chat line after the mailbox and `/ff bug`, one
  block of text for a bug report without your character's name.
- **Controller support** in WoW Forever's gamepad interface: our windows can be driven and closed,
  lists scroll with the D-pad and number boxes change with left and right.
- **ElvUI and EllesmereUI** style ForeverFlip's own windows and buttons.
- **Sales from searches.** Two searches of the same item 5 minutes to 3 hours apart now add to
  Est./day and Sure, where no full scan covers them, so these figures grow without scanning all the
  time. It counts cautiously: only the cheapest units gone, less anything newly listed.
- **Market warnings** in item and recipe tooltips: twice the usual amount listed, more sellers than
  usual, or a price that fell 15% since the scan before. A cheap lot on such a market is a trap. The
  first two need three earlier days of your own scans.
- **Crafting counts making a material** when your own recipe is cheaper than buying it (two steps
  deep; transmutes and Mooncloth are left out). The plan and **Shop materials** list what to buy for
  it.
- **Threads, vials, flux, dyes and other merchant reagents have a price before you visit a
  merchant**: an estimate, marked as one.
- **Items in your mail count as stock**, in the Warehouse, in what a recipe still needs and in the
  levelling plan, as seen when the mailbox was last open.
- **Chat lines about your auctions**: one when you are undercut, one when a cancelled auction is back
  in your bags to post again (Settings, Notices).
- **Ignore an item without a deal of it**: type or Shift-click it on the Shopping list and click
  **Ignore item** (asked for by whirlfire).

### Changed

- **Sure now depends on the price alone.** The tooltip showed 26% at 8s98c for 37 units beside 41% at 9s57c
  for the 11 held. It is one number for an item and a price, and a higher price is never surer. The tooltip's
  deal line says the price of one unit of its lots instead of repeating the count and profit. Posts recorded
  before this are still judged in Analytics on their whole quantity, as they were predicted.
- **Prices to the copper** on WoW Forever, which accepts them; they were rounded to silver.
- **Gear prices no longer depend on the client's language**: they are kept by the ending's number, so
  a scan on an English client counts on a Ukrainian one. Saved history moves over at login.
- **No craft profit from the auction house for a product never seen selling**, and a short pause
  before **Confirm** takes a click, so a double click cannot buy unread.
- **Less saved data**: gear prices shared by players whose client is in another language are no
  longer stored (about 8% of the shared equipment rows here). They matched nothing, and the ones
  already stored leave by themselves after 14 days.
- **One sale price and one Est./day everywhere.** The sniper looks for deals at the price the Deals
  page sells at (it could pass over lots a full scan listed), and the price history window,
  Analytics, Crafting and merchant goods show the same figures as the tooltip.
- **Login and `/reload` no longer freeze for the shared scans.** Reading and merging them took about
  3 seconds in one go; it now takes a few milliseconds of each frame and about a third less in all.

### Fixed

- **A resale in the tooltip reads "If you buy N first"**: as "Deal now" its higher price looked like a
  contradiction of the **Recommendation** above it.
- **"Lowest AH price (yours)"** in tooltips was said whenever you had any lot of the item, even a
  dearer one; now only when your lot is that cheap.
- **Disenchant values** of epic items and of item levels the table missed, and no disenchant deals
  for items that can never be disenchanted.
- **Merchant prices** of threads, vials and other unlimited supplies come from a built-in list of the
  game's prices instead of an estimate.
- **A full scan the server refuses** is said so after seconds instead of being waited for.
- **One cheap unit no longer prices your whole stock.** With one elixir listed at 1s 88c and the next
  at 2s 72c, selling hundreds a day, the Sell page undercut the single unit (down to your
  break-even) while the tooltip and Deals said to ask 2s 71c. Units that sell within the hour now set
  no price, on the Sell page, the tooltip and the undercut list alike, and the tooltip of an item in
  your bags recommends the price the Sell page posts at.
- **Deals that all vanished at their check.** Equipment prices saved under another client language
  (a scan on an English client) match nothing on this one, yet the quick scan made finds of them:
  65 of the 72 checks of one Check all. They are now left out.
- **Check all is faster on equipment.** The versions' prices of the items waiting are asked in one
  query, not one an item.
- **A quick scan stuck at 0 items** after Check all, until it was stopped and started again.
- **A paused quick scan says why** (your mouse on a Selling page, a deal ready to buy, the game's
  own tabs), and the pause no longer counts towards its 3-minute limit.
- **One item, one set of figures.** A quick scan listed resales of equipment from a price that
  could belong to any version of it, under one version's asking price (Sells at 99g, while hovering
  the same row said 2g 89s for other versions). It now lists only what a merchant pays at once; a
  resale appears when the check has seen which version is on sale. A row's tooltip describes that
  row's version, Est./day and Sure fall back to other versions the same way on every page, and
  bids, merchant goods, crafting and disenchanting count no sale above what buyers really paid.
- **"Sell to a vendor" for items no merchant buys.** The item data prices some of them (Blinding
  Powder at 1s 25c), and the tooltip and deals went on advising to buy them for a merchant. The
  refusal is now learned from your own right-click on the merchant's "doesn't want that item" as
  well as from **Sell to vendor**, it counts everywhere (tooltip, deals, Selling, Advisor), and
  Blinding Powder is known from the start. Most are now spotted before any try: the game's own
  tooltip gives such an item no sell price, though its item data does.

### Development

- The steps at the end of a full scan are timed one by one: a step that freezes the game is named in
  the trace, so the right one gets split over frames.
- `tools/make_static.py` generates the game tables in `ForeverFlip/Data/`.
- `/ff probe` saves the item links of the last full scan, for gear prices that do not depend on the
  client's language.
- **A check on real saved data**: `python tools/check_savedata.py` loads your own data into the
  simulated client and tells of names in another language, deals without prices and a slow login or
  logout. The tests' made-up data could not show the first.
- **Only what is used is kept.** The testing guide describes the current release instead of the
  cards of 2.3.0-beta.1; the old formula reference, audit, proposal and 3.1.0 matrix documents, the
  tester workbook with its tool, 40 Sync pictures nothing showed with their unread colour file, and 57 translations
  no text asked for are gone (all of it stays in Git history).

## [3.4.0] - 2026-12-08

Players see this version as **0x34** (ForeverFlip Sync: **0xAB**). Underneath it is 3.4.0, so an
installed 3.3.0 still recognises it as an update.

### Added

- **A Discord banner** in Sync's window, and a tray menu entry, leading to the addon's community.
- **Shopping list by name or item ID**: an item the game has not seen yet is looked up on the auction
  house, in any client language. Before, only items once in your bags could be added.
- **The sniper can skip equipment** (Settings, Automation): weapons and armor are left out of the
  sniper and the quick scan, except what is on the shopping list.
- **The Advisor: what to do next with your money, stock and time.** A new menu entry with six pages.
  Measured on a real save, the cheap lots of a full scan were gone within the hour, a small
  character earned nearly all its profit from its own loot, and half its money sat in stock that did
  not sell; the Advisor is built around that.
  - **Plan** ranks what to do by gold gained a minute (buy, post, sell junk, repost, sell losing
    stock, craft the queue), names the items of each line on hover, picks the best buys your gold
    covers, names a good day to sell, says what your money size is best spent on, and measures what
    the sniper finds an hour and how much of it you buy.
  - **Stock review** sets every unit you hold against today's market: sell now, wait, hold, or take
    it to a merchant. A click opens the item on My items.
  - **Gathering** shows what the market pays for each material of mining, herbalism, skinning and
    cloth, and whether your recipes beat selling the materials (smelting mostly did not).
  - **Houses** finds items cheap in one auction house of the realm that sell in another, and says
    how old the buy price is.
  - **Rivals** names who undercut you in the last 7 days, from your own price checks, and who is
    not worth fighting; My items and Undercuts warn you while such a seller is the cheapest.
  - **Warehouse** adds up every character's bags and bank, and keeps merchants that sell an item a
    few at a time.
- **A warning on a deal whose item has lost you money before.**
- **DEV mode traces more and reaches further back:** row, menu, header, hotkey and slash command
  actions, errors in them, and every purchase, bid, post, cancel, sale and mail taken; a burst of
  item data is one line, where it filled nine tenths of the trace.
- **Learning prices** (Advisor → Plan, off by default): an item whose posts nearly always sold is
  posted up to 10% above the cheapest seller, never above its usual price.
- **Posting groups**: items with the same group name on My items share one rule.
- **A craft queue**: Crafting → Queue; its materials are bought from the Plan, each craft takes one
  off.
- **A report of what sold and came back while you were away**, once you close the mailbox, and
  **holidays** of the next two weeks on the Plan.
- **A hardcore preset**, offered on the Plan on a hardcore realm.

### Changed

- **Sync's window has smooth edges**: corners, circles and icons no longer look stepped.
- **Faster login, /reload and logout**: only the last 3 full scans are kept for Sync, not 8. Each is
  several megabytes of the saved file. Reload within 45 minutes of scanning to share them all.
- **The Sync window's Prices block is a few short lines**: one per auction house, one about your
  own scans, and an error only when the last pass failed.
- Updated Pillow to 13.0.0 in the Windows Sync helper that loads the tray icon.
- **A vendor deal must be worth the clicks:** the whole deal now brings at least 10 silver and 5%.
  In one scan 4,077 of 4,093 lots under the vendor price earned under 10 copper each, and the list
  showed 64 purchases for 3.85 silver.
- **A new profile starts with the sniper on.** The sniper reads the whole house every ten seconds
  or so; deals from a full scan alone came too late. Existing profiles keep their choice.
- **A market reset no longer relists at asking prices nobody pays:** when the cheap lots end in a
  jump of more than half, and no sale was seen above it, the reset relists under the jump.
- **Est./day of an item with few own sales leans on the community's scans in a row** (units gone
  between scans at most two hours apart, half counted), and every item keeps a long 30-day price.
- **A market at a peak is named.** Once an item's 30-day price is a week old, the tooltip shows it
  and warns when today's usual price is 30% or more above it (a peak) or 25% or more below it (a
  dip). A resale on a peak counts a sale above that band as less sure and tries a price near the
  30-day one too, so fewer items are bought at the top of a spike to be resold there.
- **Bids ending within 30 minutes come before those ending within 2 hours** at the same profit:
  fewer players come to outbid them.

### Fixed

- **Shift-click puts an item into the shopping list's Item box.** The addon listened to an old name of
  the game's function, which the game no longer calls.
- **Links and the Sync helper's downloads follow the project to its new GitHub name, ErorNya.**
  The helper still asked the old name for addon updates and community data, which works only while
  GitHub redirects it and nobody else takes that name.
- **Item tooltips in a dungeon no longer raise a "secret number value" error** (thanks to
  boktai1000). The game keeps some tooltip values from addons there; they now count as unreadable.
- **Fewer ways for the game to block its own windows in the addon's name.** Hiding the price channel
  wrote into the game's chat windows; it now uses the client's own function. A report of the guild
  window's Discord tab being blocked is not yet confirmed fixed.
- **A Quick turnover row of the Plan goes to its deal.** It opened the deals at the top of the list,
  and the item had to be found and clicked again; it is now scrolled to, selected and checked.
- **The sniper reads the whole house again where gear is often cheap.** Checking an item with many
  versions took the place of the list the sniper was paging through, so it began again at the first
  page, over and over, and never finished a round. Such checks now wait for the end of the round, and
  checks hold the next page 10 seconds and the next round 30 seconds at most.
- **Full scan can be started while the sniper runs.** The click was nearly always answered with
  "Wait for the current action": it now waits for the check in flight, holds the sniper and scans.
- **Post and Cancel answer the first click after a sniper gear check.** A check begun before a
  Selling page was opened went on through the item's versions, and a click landing on one of them was
  lost. It now waits while a Selling page is shown.
- **The sniper goes on at a Selling page while the mouse is elsewhere.** It rested there for as long
  as the page was open, saying nothing, so that Post and Cancel find the way free. It now rests only
  while the pointer is over the window, and the status says so.
- **Buy no longer flickers between Buy and "queued" while the sniper runs.** With a checked deal
  selected and the mouse over the window, the sniper now waits.
- **`/ff diag` no longer says "ago ago".**
- **Merchant refusals survive a reload.** An item a merchant did not take came back on Sell to
  vendor and in the deals after every reload. `/ff refused clear` still forgets them.
- **The dot between figures shows on Russian clients** (reported by lansman): their font lacks the
  middle dot, so a bullet is used.
- **The hidden price channel no longer takes chat slot 1** (reported by lansman). The client keeps
  the numbers of the game's channels, so the join took the free first one and General stayed at 3.
  The channel now moves behind all the others, which keep their order and move up.
- **Take auction mail no longer shows on the Send Mail tab** (reported by lansman).
- **Item data after a full scan no longer freezes frames**: asking for it now stops after 4 ms
  and goes on in the next frame.
- **Houses counts a neutral house's deposit**, five times a faction's, so its profits no longer
  look better than they are.
- **Only one ForeverFlip Sync runs at a time.** Two copies uploaded every scan twice; a second
  start now shows the running one's window.
- **Sync's window no longer stutters while it reads your scans**, and uses far less memory.
- **Sync waits longer after each failure** (up to 15 minutes) and its window cannot stop updating
  after an error.
- **A client with no realms keeps its price history in one place.** WoW Forever now answers no
  realm name at all, so scans went to an auction house "?" with none of the history. The house is
  named after the region and ruleset (such as "EU Normal"), and what was saved under "?" or an
  empty name moves there.
- **Your own auctions are known again when characters have surnames**, so they are not read as
  another seller's.
- **Sync shares scans again after the GitHub rename**, even from a helper that still has the old
  repository name: an upload follows GitHub's redirect.
- **The Sync helper's icon** is stored in the form every part of Windows reads.
- **An empty realm name from a client never seen before** falls back to its short realm name, and
  Sync says why it does not share a scan with no realm.
- **An empty realm name no longer starts a new house and a new character.** On 21 November the
  client answered no realm name once; the scan went to a house "-Alliance" and the journal to a
  character "-Name", away from their history. The last known name now stands in.
- **Warehouse counts the bank of WoW Forever.** It read the keyring and bags 5-12, as on an old
  client: the reagent bag counted twice, the bank's own slots and its last two tabs not at all. The
  bank is now read by the client's own bank numbers (its slots and tabs 1-9).
- **Houses and Warehouse no longer slow the window down.** They compared every item of every house
  up to four times a second while the page was open; their lists are now kept for 30 seconds.
- **Saved data stays bounded:** a rival not seen for 30 days is forgotten, days of time at the auction
  house older than 30 days go even when the Plan is never opened, and a new community import
  replaces the old sales figures instead of keeping those of items it no longer watched.

### Development

- **The bag and bank numbers live in `Compat` (`bagIndexes`, `bankIndexes`),** shared by `AH` and
  the Advisor; an item's rule and a group's rule are cleaned by one function; unused locals of five
  UI files are gone (LuaLS reported them).
- **`tools/backtest.py` replays resale and Market reset on saved full scans** at several minimum
  returns and tells what later scans saw sold and what stayed unsold.

- **A released version can be sent to the addon sites later.** Actions → Upload to the addon
  sites takes a version and a list of sites and uploads the zip from its GitHub release, so a site
  set up after a release gets that version without a new tag, and a site that already has it or
  whose token is broken does not stop the others.
- **The Discord release draft says "1 fix", not "1 fixes".**

## [3.3.0] - 2026-11-18

### Added

- **Settings → Sharing says how many players share scans of your auction house.** The community
  price is only as good as the scans behind it; the count shows that it is real people, and while
  your full scans are off a line under it says how to add yours.

### Fixed

- **The totals under Deals no longer run under Sell at.** A long line ("Deals: 5 · all: cost ...,
  profit ..., expected ...") went on under the price box and its label. It now ends before them
  with "...", and the whole line shows on hover.

### Development

- **Releases upload to CurseForge, Wago and WoWInterface.** The release workflow stages the
  packaged addon for the BigWigs packager and uploads to each site whose token and project ID are
  set; CI packages it the same way without uploading, so a broken package shows before a tag.
- **A promotion kit.** `tools/promo.py post` drafts the Reddit, Discord and Telegram posts of a
  release from the changelog; `tools/promo.py metrics` reads the public numbers (downloads per
  release, players sharing per auction house). `docs/promotion.md` holds the site setup, the
  channels, a letter to creators and the shot list for screenshots and GIFs.

## [3.2.0] - 2026-11-18

### Added

- **Analytics -> By strategy: what each strategy really earned.** Resale, Market reset, Bids and
  To vendor each get a row built from the purchases of the period: the profit of the units already
  gone (what they brought after the cut, less what they cost and the deposits lost), units sold of
  those bought, the return on their cost and per day held, and under the table the money still in
  unsold units. Profit and Sure on Deals are forecasts; this says which strategy pays on your
  server.
- **Disenchant bought, under the profession book.** Items bought on the Disenchant page had to be
  found in the bags and disenchanted one by one. A button under the profession book now
  disenchants them, one a click (the game wants a click for each cast), and shows how many are
  left. It takes only items bought to disenchant, as many as were bought, and does nothing in
  combat or while a cast or a loot window is still open.
- **ForeverFlip Sync can start with Windows, hidden in the tray.** Prices only came in while the
  helper was started by hand. **Start with Windows in the tray** (under Prices) adds it to your
  own startup list, no admin rights needed: at sign-in only the tray icon shows, and it syncs
  and shares as usual. The switch reads what Windows will really run, so removing the entry in
  Task Manager's Startup tab turns it off too. It turns on **Keep running in the tray** with it,
  and turning the tray off turns it off, so no window is left open at sign-in.

### Fixed

- **Check all no longer waits 13 s on a sold-out version.** The addon remembers each item's
  versions (item level and ending) for six hours, and searched an item with two or three of them
  one by one. When one had sold out since, the WoW Forever server sent no answer at all, and the
  check waited 12 s, asked again and only then went on: the last ten vendor deals of one Check all
  took 137 s. Every item with two remembered versions or more, not only gear with four, now asks
  for all their lowest prices in one query first and reads only the versions still listed.
- **The crafting plan stops at 100 crafts on the auction route too.** A product that sells fast
  could plan more crafts than the 100 the rule allows; the plan also spends the same money a deal
  may use (`Deals.budget`) instead of its own copy of that sum.
- **Stale deals leave the list before Check all.** Opening the auction house with deals from a scan
  of an hour ago listed them all until Check all, which then emptied the page at once: most items
  were sold or cheaper by then. When the list is two minutes old or more and nothing else is
  searching, one query now asks for the lowest price of every item, and the deals nobody sells any
  more, or whose lowest price leaves no profit, are removed. A deal checked since stays, an answer
  that is not whole removes nothing, and your own searches never wait for it.
- **No sales a day or Sure for an item the auction house never takes.** A soulbound dungeon drop
  showed Est./day and Sure from gear of about its price, though nobody can buy it there. Items that
  bind when picked up, quest items, heirlooms and warband items, and any copy the tooltip calls
  Soulbound or Warbound, now show no Demand section.
- **Cosmetic gear is no longer priced for disenchanting.** A cosmetic appearance such as Lost Soul
  Collector looks like an epic weapon but cannot be disenchanted: the Disenchant page priced it as
  if it could, and the Disenchant bought button stopped on it with "That item is not a valid
  target". Items the game marks as cosmetic, and any of item level 1, are left out.
- **Profit sorts by profit on Deals.** The column was sorted by the profit times Sure, so 271g
  stood above 580g and the arrow looked broken. It now sorts by the profit it shows; Sure has its
  own column for the chance of a sale. The other Profit columns already sorted by what they show.
- **Posting commodities on Retail goes through.** Retail takes commodity prices in whole silver
  only, and its server drops a copper price without an answer, so an undercut like 2g 3s 99c
  ended in "The auction house did not confirm the post". `C_AuctionHouse.SupportsCopperValues()`
  cannot be trusted for this (Retail did not answer false and a 2s 99c post was still dropped), so
  a Retail client is told by its version. The addon undercuts by a whole silver on Retail and
  rounds every commodity post down to it; WoW Forever keeps the copper.
- **Auction durations on Retail are 12, 24 and 48 hours.** The Duration buttons said 2, 8 and 24
  (WoW Forever's), and Auto weighed the deposits a post would lose over those hours. On Retail the
  buttons now show its hours and Auto chooses between them.
- **Est./day is one number everywhere.** The Deals column showed a figure (10.2) while the
  line under the table and the item tooltip said only "No reliable data" for the same item and
  price. Every page now shows the same estimate in the same format; while it rests on too few
  scans it is marked "~" before the number and the reason is given, instead of being hidden on some pages.
- **Market reset no longer offers items nobody buys.** An item whose price was known for less
  than three days was let through one unit on trust even when its sales were measured well and
  were zero: 5g lots showed 934g profit to relist at an asking price of 990g that never sold
  (Est./day 0, Sure 4%). A unit on trust is now taken only while sales are not measured yet, and a
  reset with reliable data and a Sure under 10% is not offered.
- **Deals are ranked by what they are worth on average.** A deal's Profit counted every unit as
  sold. The Profit column now sorts by the profit times Sure, less the deposits lost when it does
  not sell, the deal detail shows that expected profit with the return a day on the money until
  the units sell, and the line under the table adds the expected sum. A market reset worth less
  than nothing on average is no longer offered.
- **Market reset relists no higher than buyers paid.** Its price is the 7-day median of asking
  prices, which can sit above every sale: it now stays under the price 90% of the units seen sold
  reached. An item undercut more often than once in the hours its units take to sell (two
  undercuts seen at least) is not reset either: a rival under the price holds the units back, and
  the empty page counts such items.
- **Est./day of rarely seen gear leans on similar gear.** With one scan pair an item's own sales
  read near 0 a day even for gear of a kind that sells daily. While the sample is thin the
  estimate now counts the item's other endings, or gear of about its price, for the hours the
  estimate adds to its own; the more hours the item is watched, the less they count. The Deals
  column, the deal detail, Check Sure, the Sell page and the tooltip show that one figure.
- **Fated Fortune Cards (Retail).** The unread card showed a 23g merchant price, but no merchant buys
  it: it is no longer offered to one and goes to the auction house, and its tooltip says merchants
  do not buy it, as for any item a merchant was seen refusing. Read cards are soulbound, and
  Sell all left every bound item alone, so they had to be sold one by one. They are worth something
  only to a merchant, so Sell all now takes them.
- **Gear I can't use follows Retail's rules.** On Retail it used the Classic proficiencies (no
  polearms for druids, and Monks, Death Knights, Demon Hunters and Evokers were never checked). Now a
  piece counts only when no specialization of your class could wear it: a respec makes the other main
  stat wearable, so intellect leather stays for a druid while strength leather goes. Gear bound to
  the account (warband pieces, heirlooms) is never listed — an alt can wear it.
- **Disenchant works on Retail (Midnight).** Its table was Classic's, by item level up to 65:
  Midnight gear (item level 197 and up) matched no band, so the Disenchant page stayed empty after
  every scan and your own disenchants were never learned. On Retail an item gives the reagents of
  its own expansion, so the band is now the expansion and quality: Midnight greens, blues and
  epics are priced from Eversinging Dust, Radiant Shard and Dawn Crystal (both ranks, the rates
  from logged disenchants), and gear of older expansions is priced from your own disenchants once
  15 of a kind were seen, rather than guessed from the Classic table. WoW Forever is unchanged.
- **The merchant's Sell button fits the window.** "Sell to vendor (14): 2700g 97s" in the normal
  font ran past the merchant window on the left. It now reads "Sell (14): 2700g 97s" in the small
  font on a lower button, and its tooltip says it is ForeverFlip's and what it sells.
- **Item names no longer show as "|..." on the Sell page during a scan.** A scan makes the client
  drop items from its cache, and Retail then hands out bag links with an empty name; the row put
  the link as it was. It now shows the item's name, or the last one it showed.
- **The merchant window no longer errors on Retail** when some items there are not bought by
  merchants: Retail gives no text for an empty note, and adding to it failed.
- **The Sell to vendor button no longer covers the merchant's class filter.** A merchant with
  class goods shows the game's filter at the top right of the window, where the button stood, and
  on Retail the two lay over each other. While the filter shows, the button stands at the bottom,
  left of your money.
- **A full scan no longer stands still at its last few rows.** On Retail every scan ended with
  about 30 auctions whose item data never came, and the progress stood at "271810 / 271839" for
  30 seconds before the scan finished. When no more than 100 rows wait, 5 seconds without news is
  enough; they count as unread, never as sales. The trace names the items left unread.
- **The ignore list no longer shows the game's blocked-action records.** Both were kept in one
  table (`db.blocked`): items you ignore by key, and the "blocked from an action" events by number,
  so those events turned up as nameless rows among the ignored items. They are now apart
  (`db.ignored`, `db.blockedActions`); the first login moves what was saved into the right one.
- **The Sync helper reports the version it was released with.** It had called itself
  `2.1.0-beta.2` through 3.0.0 and 3.1.0, in its requests to GitHub and in the uploads, and a build
  it could not find among the releases measured updates against that. A release now writes the
  addon's version into the helper too, and the build stops when they differ.
- **Retail scans are shared at all.** The helper stopped on a Retail save with "invalid literal
  for int()": Lua writes numbers of more than 14 digits in exponent form, and a stack of 3000
  at 4 million gold each was saved as `1.200000225e+14`. Such numbers are now read, and one
  unreadable line no longer stops the whole file. Then the check refused every Retail scan as
  "implausible values": Retail lists a commodity once per price with all its units (19000 herbs
  in a row), and the limits were WoW Forever's (stacks of at most 10000, 10^12 copper an
  auction). A Retail house now allows such rows, and the price limit is per unit. Your Retail
  houses (`<realm>-Server`) were also never asked for when community prices were downloaded.

### Changed

- **Est./day no longer reads 0 for an item that sells, after a few hours of scans.** A plain item
  or commodity now leans on similar ones: the same kind at about its price with about as many units
  listed. Their typical rate fills in where its own sales are still few, never past what the item's
  own sales allow, and it fades as its own hours add up. Before, two of three slow sellers read 0
  and a single sale read as several a day. Against TSM's region figures the typical error fell
  from about x5.7 to x4.2. One sale early on still reads high. This changes the figure the pages and
  the tooltip show, not how deals are found.
- **An item tooltip is worked out once while it stays on screen.** The game draws an item's
  tooltip again several times a second (three times in one frame, then every quarter second), and
  each time every line was computed again: price, Best, sales a day, Sure, routes. The lines are
  now reused for the same item until the data changes or two seconds pass.
- **ForeverFlip Sync accepts WoW Retail installations.** A `_retail_` folder can be added to the
  game list next to WoW Forever and is shown as "WoW Retail" with its version, so the helper
  keeps the addon there up to date too. Classic, PTR and beta folders are still refused.
- **Retail scans are shared and community prices downloaded for Retail too**, each region
  apart. Realm names repeat across regions and Retail's prices are another game's, so the
  helper names the client's region with every upload, and the data repository keeps each
  region's houses in `shared/retail-eu/`, `shared/retail-us/` and so on, away from WoW
  Forever's. A Retail helper downloads only its own region's prices.
- **Post all and Post AH-worthy say "Check prices" while no item has a price yet.** The game takes
  a post only from a click, so the first click reads the prices and the next one posts; with the
  same label on both, the button looked like it needed two presses to work.
- **ForeverFlip Sync's window is smaller and better ordered.** Each section now has its title and
  button on one line with the content underneath, so the window is narrower and shorter. The game
  is one list showing the client and its version ("WoW Forever 1.60.1.70938 · C:\…"); it adds,
  opens and removes installations, in place of the Change button, the second list and the +/−
  marks. GitHub and Sharing are one section, since sharing needs the sign-in. Addon became
  **Updater**: the addon and the helper versions side by side, **Install automatically** and **Beta
  versions**, and one button that reads **Install update** when there is one and **Check now**
  otherwise. Hints show only when they have something to say, and the Prices section no longer
  repeats the /reload note the footer gives.

- **The Sync window no longer freezes while it reads and sends scans, and moves smoothly.**
  Finding the scans in a 42 MB save held the window for half a second; only the part from
  `ForeverFlipRaw` on is decoded and read now (35 ms instead of 85 + 470). A scan's seal is worked
  out in C (0.96 s to 0.54 s), and its compression takes 0.3 s instead of 1.6 s for 4% more
  bytes. The houses you use are read again only when the save changes, and their community
  prices are downloaded four at a time. The busy bar and the status ring are placed by the clock
  at about 60 frames a second instead of a step every 30–40 ms, a worker's result is shown within
  30 ms instead of up to 250, and a burst of log lines is added in one go.

### Development

- **ForeverFlip needs no other addon, and a test keeps it so.** Players install it alone; TSM,
  Auctionator and the like only help development. `tests/test_standalone.py` fails if the TOC
  requires another addon or the code calls one, and loads the addon with no library at all.
- **`tools/calibrate.py` compares the addon's own estimates with TSM's region data.** On the
  developer's machine it reads the saved data and TSM's `AppData.lua` (both only read), works out
  usual prices and daily sales with the addon's own code and reports how far they are from what
  the region really sold. First run: daily sales right on the median (x0.98) but off by more than 3x
  for a quarter of items, and 549 items the region sells that ForeverFlip has no sales for yet.
  The proposals that follow from it are in `docs/improvement-proposals.uk.md`.
- **Calibration now shows what the sales figures rest on, and no parameter was tuned.** It reports
  the hours of watching behind each item (median 6.7), how many items read 0, sales by the region's
  volume band, and how often the region's figure falls inside Est./day's 80% limits (34%). With
  every item watched about as long, the prior, the 0.85 level and the lot weight only scale all
  items alike, so tuning them now would fit noise; slow items read 0 or about 10x too high, which is
  a job for a prior from similar items. Re-run after a week of scans.
- **Consistency audit, `docs/consistency-audit.uk.md`.** Which formulas have one source and
  which differ on purpose, the repeated work found in the traces, the replay of the last full scan
  and what the check timings mean. The tooltip's DEV line about its rules is traced only when it
  changes: it filled 785 of the 2000 trace lines. The share of money one item may hold is one
  function, `Deals.itemBudget`.
- **`devflow install` puts the addon into Retail too**, when a Retail folder is found (`FF_RETAIL`
  or the usual places), with its own backups beside the WoW Forever ones. A fix made for Retail
  was installed only into WoW Forever, and the Retail copy had to be updated by hand.
- **A release waits for GitHub CI to pass, Linux included, before it writes the version.** The tests
  here run on Windows only, and a sync profile test that compared game folders through `os.path`
  failed on the Linux runner: 3.0.0 and 3.1.0 were tagged on red commits and GitHub published
  nothing. `devflow.py release` now pushes the pending work, waits for CI on that commit and, when
  it fails, stops with the failing tests before anything of the version is changed (`--no-ci`
  skips the wait when `gh` is missing). Game folders are now compared as Windows paths on every
  system.
- **A release no longer trips over its own files.** It writes the TOC, `Core/Util.lua` and the
  changelog with LF line endings (Python on Windows wrote CRLF, which StyLua refused), and it
  remakes the testers' workbook, which carries the version a test checks.
- **The guides' version is checked where it is written, and a release writes it.** The check asked
  only whether README and `docs/current-work.md` mentioned the version anywhere, so a sentence about
  a fix passed while a release link named an older version. The fields that name the current release
  (README's line and link, the testing guide's current-version heading and link, the status page's
  link and version line) are now read one by one, `devflow.py release` writes a stable version into
  them, and the testers' cards must all name one version; a beta is not released until they name it.
- **The testers' workbook check reads every cell and link**, not the card IDs and one cell: a changed
  step, expected result or release link now counts as out of date.
- **An install keeps a copy first.** Before the commit hook copies the addon into the game, the
  installed addon and its `ForeverFlip*.lua` saved data go to `C:\FF\backups\auto-install-<time>`
  (the last five are kept; other backups are never touched). Install and push stay automatic.
- **The testers' workbook names the version its cards were written for**, read from
  `docs/testing.md`, not the TOC: rebuilt for 3.1.0, it labelled the archived 2.3.0-beta.1 cards
  as checks for 3.1.0.
- The user guide no longer dates the click priority to 1.2.0-beta.4.

## [3.1.0] - 2026-11-17

### Added

- **The addon says when a newer ForeverFlip is out.** The game gives addons no internet, so the
  ForeverFlip Sync helper writes the newest release of your channel (stable, or beta if you are a
  beta tester) into the community data. At login the chat names the new version, and the status
  line and the sharing page of Settings show it until you update. Needs Sync running; nothing is
  said when your version is the newest.
- **Every auction house has its own prices and header.** Alliance, Horde, the neutral goblin houses
  (15% cut) and the hardcore realms' houses are kept apart; connected realms share one house, so a
  scan shared from a connected realm joins yours. The tooltip opens with
  `=========== FOREVER FLIP: ALLIANCE AH ===========` (Horde, Neutral, Server) and closes with a
  `=== X ===` rule, so it is clear where ForeverFlip's part ends.
- **Retail support**: on Retail one house serves both factions, shown as SERVER AH; the TOC lists
  the Retail interface (120105) next to WoW Forever's 16001. Item tooltips the game keeps secret
  (Retail 12, in combat) are left alone instead of raising an error.
- **A trace of what the addon does**, to find what makes it hang: every search, check and slow
  moment with its time and reason, kept in the saved data (`ForeverFlipData.trace`, `traceStats`,
  `traceSlow`). `/ff trace` shows it, Settings → Messages → Developer turns it on or off, shows and
  clears it.
- **DEV mode** (Settings → Messages → Developer, or `/ff dev`): every click, check box, page and
  game event goes into the trace with how long it took. Off by default; a slow action is traced
  either way.

### Fixed

- **Check prices on My auctions no longer hangs on gear with many versions.** A ring known in 35
  item-key versions was searched one version after another, 25 seconds on "checking...", though
  only one of them had lots. Every gear check with four or more remembered versions now asks their
  prices in one query first and reads only the versions that are listed; with none of them listed
  the item is answered as nobody else selling it.
- **The merchant tab's offers stay on their own lines.** "Vendor … · AH …" with large prices ran
  onto a second line, over the profit line and the next offer. A line that does not fit beside the
  Buy button now leaves out its labels ("36 40 -> 46 00", "+2 95 · ~1.1/day").
- **Check all no longer stands still** ("Checking Bags: 14/15" for good): after 45 seconds without
  progress, and with nothing you do holding it (a scan, a purchase, a post), the item it waits for
  is given up as "no answer" and the rest go on. The trace says what held it.
- **Bulk buttons go down the list as you sorted it**: Check all, Post all, Post AH-worthy, Post
  next, Check prices, Cancel next undercut and the undercut answers take the top row first, on
  every page, in the order shown now.
- **Auto duration picks shorter posts where they save deposits.** It now counts how often the item
  is undercut (an undercut lot stops selling, so a long post mostly waits behind a cheaper one) and
  the item's own posts that sold against those that expired. Posts remember the duration they went
  for, and the duration tooltip on the Sell page says where the estimate came from.
- **The tooltip's header and footer sit centred across the tooltip again.** An item's long "Use:"
  text no longer stretches them across the screen, and both rules now reach the right edge: a
  two-column line was counted 20 px narrower than the game draws it (the game puts 40 px between
  the columns), and the "=" count was rounded down. The whole rule is now measured and "=" added on
  both sides until it reaches the widest line.
- **No more "no answer" on My auctions** when nobody else sells the item: the auction house's
  silence about it means your auction is alone, and it says so.
- **The tooltip rules reach the end of the price lines.** A coin icon sits 2 px to the right of
  where a measure puts it, and a price line has up to three: the rules came out a sign short. The
  icons' shift is counted, and a rule now stops within half a sign of the widest line.
- **Item names no longer blink to "item:12047"** while a quick scan checks its finds: when the
  game drops an item from its cache for a moment, the row keeps the name it showed.
- **Check all goes strictly top to bottom.** An item whose search got no answer is sent again at
  once, before the next row; it used to wait for the end of the batch, so a row above the one being
  checked kept its scan status and looked skipped.
- **Gear with many versions no longer hangs Check all.** One version of an item the server did not
  answer ended the whole search, and the check started over from the first of its 23 versions:
  Nomad Trousers stood on "checking..." for half a minute. Now that one version is asked once more
  and the versions already read are kept.
- **The tooltip's header and footer are the same width.** Each had the same number of "=" on both
  sides, so its width moved two signs at a time, and the "X" line could stand a sign out past the
  header. Now one side may hold a sign more, and a few spaces around the middle take up the rest.
  The widths are measured in the font the tooltip's own lines are drawn in, not in a font object of
  the same name that kept "=", spaces and letters in other proportions. In DEV mode the trace keeps
  the expected and the drawn width of both lines (`tooltip.rules`). That trace showed the game
  drawing the "X" line 5 to 6 px wider than measured while the header came out as measured, so the
  addon now learns that difference from the tooltips it has drawn (per font, kept in the saved
  data as `tipSkew`) and aims the "X" line short by it.
- **The summary under the menu is no longer cut short.** Its lines were counted once, when a page
  was opened; if the window was still being laid out, only four lines fit and the sniper's figures
  were gone until another page was opened. They are counted again at every refresh now.
- **Quick scan works with the sniper on.** While the full scan waited its 15 minutes, the button
  only counted down whenever the sniper ran, so Quick scan could not be pressed. Now it reads one
  whole round of its own and lists what it finds, and the sniper goes on afterwards. Switching the
  sniper off no longer cuts a quick scan short.
- **Check all reads gear much faster.** Each version of an item waited for the auction house's
  throttle, so a piece of gear with 30 versions took about 20 seconds. Check all now asks the
  lowest price of all versions in one query and reads only those that could change the deal; if
  that answer does not come, every version is read as before.
- **Analytics: the list buttons stay inside the window.** The seven buttons above the list (Bargains
  … My results) share the row's width instead of a fixed 96 px each, which pushed My results past
  the edge.
- **Analytics: Today's chart goes hour by hour** instead of one block filling the chart; 7 and 30
  days stay a bar a day.
- **After a buy out on Undercuts the row says "bought"** instead of a grey "wait", and the price is
  checked again, so the next answer comes from the new market.

### Changed

- **The addon's files are sorted into folders**: `Core`, `Locale`, `Modules`, `UI`, as other addons
  do. Nothing about the speed changes; the game loads the same files in the same order. Because
  files moved, the game needs a full restart after the update, not a `/reload`. The zip now
  carries `README.md` and `CHANGELOG.md` next to the licence.

### Development

- DEV mode also traces every status message, and the posting buttons trace each item they post,
  hold or wait for (post.go, post.held, post.wait), next to every click and its time: "the button
  did nothing" can be read from the trace.

- **`python tools/devflow.py release X.Y.Z`** makes a release in one step: commits what is pending
  (documentation too), writes the version into the TOC, `Core/Util.lua` and this changelog, checks
  the package builds, commits, tags and pushes; GitHub Actions publishes it. It asks to type the
  version again first.
- The trace records why the Undercuts buttons are disabled (`fight.buttons`, DEV mode) and what
  an own auction's silent search was (`owned.silent`).

## [3.0.0] - 2026-11-17

The first full release after the 2.x betas. Resale and Market reset are separate strategies again,
each priced from the market's own sales: Resale buys only what sells in a day at the price where
Sure expects the most money. One Sure and one sell price across Deals, Bids, My items and the item
tooltip, with Est./day and Sure for gear seen too rarely to measure. The full scan is about twice
as fast and records every item it sees; Check all asks the server once for a whole page. The
tooltip has a new layout with a market reference, a production chain and a price chart, and Sync
now restores the scans the history lacks. Settings, Analytics → My results, sounds, window size
and Reset all data are new.

### Added

- **Bids has a Sure column**: 100% for a lot a merchant pays its worth for, otherwise how sure the
  resale at the usual price is, as on the Deals pages.
- **Check Sure on Bids and on Market reset**, as on Resale: type a sell price, see Sure, sales a
  day and profit at it, Reset brings the own figures back. Market reset lost its Per item / Per day
  / % of gold boxes; those limits stay on Settings → General.
- **My items shows Sure for gear with no sales of its own**, from the item's other endings, greyed
  with "~", as on the Deals pages.
- **Gear seen too rarely for any estimate** (no sales of its own, no other ending sold) now takes
  Est./day and Sure from gear of about the same usual price, greyed with "~"; the Risk line says so.
- **Sounds for a sale and an outbid** (Settings → Automation → Notices, both on by default): a coin
  sound when one of your auctions sells, an alarm when a bid of yours is outbid. Several sales in a
  few seconds make one sound, not a chorus; the deal sound works as before.
- **Window size** (Settings → Display): 90%, 100% or 110%. Smaller fits more rows in the lists on a
  small screen; the window stays in its place in the auction house. Reset settings brings 100% back.
- **The Data page says what is saved**: prices of how many items on this auction house and on all of
  them, journal entries, items in stock, when the last full scan was, and whether the last logout
  had to leave old prices out to keep the saved file loadable.
- **Analytics → My results**: every item that earned or lost in the chosen period (day, week, month)
  with its profit, money in, units sold and return on what it cost, best first. The daily chart and
  top three already said how the period went; this says which items made it.
- **`tools/savedata.py`** keeps copies of the saved data outside the game (`backup [label]`, `list`,
  `restore <name>`). A copy inside the game is not possible: the saved file is already close to
  what the client reads back. Restore refuses while the game runs and copies what is there first.

- **Settings has seven pages.** General keeps the numbers (profit, money, Limits) and gains the
  **Market reset** limits and the **auction duration**, the same settings as on the Deals and
  Selling pages. **Automation** holds what runs by itself and the notices, **Display** the tooltip
  and Buy tab marks, *Learned recipes only* and the language, and **Data** what ForeverFlip learned
  (shown in full, no longer behind a hover) and the two resets. Each option says what it does
  under its name.
- **Reset settings** (Settings > Data): every setting back as on a new profile, the Careful preset
  and nothing running by itself; prices, sales, journals, the language and key bindings stay.
- **Market reset** (was Under market) is now its own strategy, not a second Resale: it buys every
  lot listed under the price it relists at, or nothing, so the relist is the cheapest left with no
  competition below. Resale still buys only part of the lots, up to a higher price that stays.
  The page's table is no longer dim, its text no longer overlaps, and the useless checkbox is gone.
- **The purchase strategy is kept.** A lot bought on Deals → Resale, Market reset, Bids or To vendor
  remembers its strategy; Selling → My items sells it that way and Best no longer overrides it. Only
  after 14 days, when the original route no longer pays, does Best decide again. The same lot may
  be offered on several Deals tabs, each with its own strategy.
- **Journal and Profit follow the strategies**: All / Resale / Market reset / Bids / To vendor /
  Crafting / Disenchant, in the order of the Deals tabs, and a purchase says what it was meant for
  (a market reset, disenchanting, the shopping list).
- **Crafting shows Sure** after Est./day when the product goes to the auction house, and **Best**
  replaces "Sell to": the route is chosen by the same rule as on My items (AH, Vendor, or AH / V
  when it is a close call).

- **Reset all data.** Settings → Messages → Saved data (or `/ff reset`) forgets every price, sale,
  journal, position and the shopping list after a confirmation, keeps your settings and reloads:
  a clean start to learn the market anew.
- **Check Sure on My items works as on Deals → Resale**: the price to check has its own box beside
  the button (Enter checks too), so the posting price stays as it was, and the item's row shows Sure
  at that price with the price in blue.

- **Stop quick scan.** While a quick scan runs, the scan button reads Stop quick scan; what it
  read is kept.
- **All shows a lot that pays both ways**: Deals → All adds a green "+ vendor" or "+ resale" after
  the name when the same lot is also on the other page.
- **Why that resale price.** Hovering a Resale lot says why the sell price is what it is: just under
  the next lot still on sale, what buyers really paid lately (the median asking price rarely sells),
  or just under the usual price. The tooltip shows a **Sales reach** line when real sales stay well
  under the usual price, which is why Resale can sell lower than the tooltip's median.
- **Quick scan while the Full scan waits.** The server allows a full scan once in 15 minutes;
  in between, the scan button offers **Quick scan**: one browse of the whole house (the way TSM
  reads it), the cheapest price of each item recorded and the likely deals checked, at most three
  minutes. The status line counts the items read and the ones left to check. The lowest price in
  the tooltip is the newer of the Full scan's and the Quick scan's.
- **The item tooltip in a new layout**: FOREVER FLIP and the house, then **Selling** (vendor,
  lowest and median AH price, craft and disenchant values with what they bring at today's lowest
  prices, best and worst time to buy, Recommendation, with "A or B" when two routes are within 3%),
  **Demand** (your last scan, sales a day, recent sales, Sure at the post price) and
  **References** (community data, 14-day median / mean, trend 3d / 7d / 14d).
- **Messages in their own chat tab** instead of a separate window.

- **Sure and Est./day now say how much they can be trusted.** They are measured from the raw
  scans again (scan pairs, lot sizes, disappearances), each with 80% limits and the sample behind
  it. Below the threshold the number is replaced by **No reliable data** and the reason (too few
  scan pairs or hours, old data, measured by an older version). The first login after the update
  rebuilds the statistics in the background (the Full scan button says so) and keeps the old ones
  for 7 days; `/ff stats rollback` restores them. Items with no raw scan keep their values, marked
  as measured by an older version. Analytics shows how often your posts really sold against what
  Sure predicted, once there are enough of them.
- **Below usual price**, a second resale strategy, on by default: lots under the item's usual price
  (its median of the last 7 days), relisted at it, with their own limits (per item, per day, half of
  your gold), the same buy confirmation and price checks, and the risk on every deal. Items without
  reliable sales data are shown grey with "few sales data" and buy at most a day of sales (one unit
  while none is measured), so the page is usable before the sales are measured. An empty page says
  why: off, no sales measured yet, or what stopped the last scan's items, the most common first,
  with the gold left for today. A dev build that saved it off at 20% moves to the new defaults once.
- **Production chain** in the item tooltip: auction (after the cut, with Sure), vendor, disenchant
  and craft into a learned recipe, best first.
- **Journal chains**: a held item you craft or disenchant carries its cost into the products, and
  the lot's history shows what the products brought and the chain's profit.
- **Price chart** in the item history: 14 days of the usual and cheapest price plus scan points,
  gaps shown as gaps.
- **Log window**: ForeverFlip's messages go to its own window instead of the general chat; errors
  still echo to chat and a sound can mark them (both settings).
- **Crafting section** with Crafting and Disenchant pages. Disenchant left the settings, and the
  page says why it is off when it is. The crafting tooltip looks like the item tooltip.
- **Today** period in Analytics; **Check Sure** with your own price on For sale, and **Reset**.
- **The sniper keeps out of your way in the Buy tab.** A search of your own, or an open purchase
  page, stops and pauses it (it used to take over your search and page through it, changing the
  list as you read); it resumes after a minute of quiet or on ForeverFlip's page.
- **Market reference** in the item tooltip and history: your scans and community scans side by
  side (median, mean, days, last seen), the 3/7/14-day trend and an undervalued note that needs
  enough data. Undermine Exchange has no documented API for WoW Forever, so it is not used.
- **Community status you can trust**: Sync tells uploaded, published and downloaded apart with
  their times, and the addon says **No community price yet** and why.
- Auction and vendor are judged apart: **Best** shows AH / V, and a deal can be either.

### Changed

- **The item tooltip is easier to read.** Every name is on the left and its figures on the right
  (ages and notes in grey beside the value). The vendor price is for the whole stack, as the game's
  Sell Price line, with the price of one in grey. The recommendation is one short line, *Auction at
  5s 48c* or *Vendor at 75c*; the reason under it appears only when another route pays nearly as
  much. Sure on the Demand line has the colours of the auction house window.
- **Choose AH and Choose vendor** on Selling → My items show their whole names again: after the
  short labels (AH / Vendor) were used once, the full ones stayed cut to the old width.
- The status summary under the menu keeps only the lines that fit: with Analytics and its views
  open it no longer runs under the money and out of the window.
- *Usual price* and *Posts sold* are a little wider, so their Ukrainian names are no longer cut.
- **Column headers agree across the windows.** One name for one thing (*Buy at* in the Journal,
  *Cheapest other* on Undercuts, *Cheapest* on the shopping list), the same widths for Qty (50),
  Sure (60) and Best (70, left-aligned, as it holds a word), and the shopping list loses its
  *Source/status* column, which repeated Status. Ukrainian headers that were cut short got shorter
  names (*Шанс*, *Нова ставка*, *Днів продажу*, *Продаж/д*) or wider columns; a header that still
  does not fit names its column in full when hovered.
- **One rule for the most to pay.** Bids, Sniper, Disenchant and vendor deals share
  `Market.maxBuy`: a disenchant purchase now needs the minimum return as well as the minimum
  profit, so thin disenchant deals are no longer offered.
- **Disenchant against selling.** Gear whose vendor price or auction price (after the cut and the
  deposit) brings as much as disenchanting is no longer a disenchant deal.
- Colours: one shade per meaning; the slightly different oranges and greys are now one each.
- **Deals tabs in the order** All / Resale / Market reset / Bids / To vendor.
- **My items**: Qty and Sure are written in full (the room comes from Name), the buttons sit in
  even rows, the "*" after AH / Vendor is gone, and Choose AH / Choose vendor appear only for a
  really disputed item. Reset now also forgets your AH / Vendor choice.
- **Undercuts** shows every column title (the room comes from Name); **My auctions**' last column is
  simply **Time**.

- **Fresh data is "still being learned", not "not sold".** An item watched for less than an hour of
  full scans that has not been seen sold yet is counted as still being learned on the empty Resale
  page. Before, a new profile or a reset read as if nothing in the house sold.
- **My items → For sale reads at a glance**: Best names only the route (AH, Vendor or AH / V), a new
  Profit column says what it brings for the units held (both sums while you still have to choose),
  and Sure is shown only for the auction house, since a vendor buys at once. Listed is gone. An item
  waiting for your route says so in red in Note, and its hover explains that a vendor will not be
  offered it until you choose. The buttons now run Hide, Rule, Choose AH, Choose vendor, then the
  Check Sure box, Check Sure and Reset; Reset also undoes the route chosen for an AH / V item.
- **For sale fits its columns**: Cost each is gone, Profit of an AH / V item reads just "N / N"
  (auction house first), and Note says a short red **Choose** (its hover explains the choice). The
  buttons spread over the whole width, scroll bar included, in four groups: Hide and Rule, Choose AH
  and Choose vendor, the Check Sure box with its button, and Reset at the right edge.
- **Below usual price is now Under market, and it offers something from the first scan.** It needed
  3 days of prices per item, so on a fresh profile it said "19464 have fewer than 3 days of prices"
  and stayed empty. With fewer days, the lowest of what is known (the days there are, the last usual
  price, the measured market price) is the target, and such finds are shown grey (few data) and buy
  at most a day of sales. The 7-day median takes over once there are 3 days.

- **Best stops asking when the answer is plain.** When both the auction house and a vendor pay,
  Best no longer always reads AH / V: a vendor that pays no less than the auction house's profit
  wins, and so does a vendor when the auction house, counting the chance it does not sell, would add
  under 10%. The auction house wins when it should bring clearly more and nothing makes it doubtful,
  or when it is doubtful but the vendor pays under half of it. Only a doubtful auction house (Sure
  under 50%, too few sales seen, or rivals answering undercuts) with a fair vendor price is left to
  the player, and the Why line names the doubts.

- **Settings → Sharing → Status in two even columns**: the labels in one column, one fact a line
  beside them, so nothing wraps under a label any more.
- **The full scan reads the house about twice as fast.** Reading the 200 000-odd auctions the
  server sends takes 12 ms a frame instead of 6, and a click or a price check slows it to 6 ms
  instead of 2 (a purchase still to 2). The frame rate drops a little while the list is read; every
  auction is still read.
- **Full scans finish sooner.** While the server prepares the answer (2 to 10 minutes), the data of
  every item this house listed before is loaded, so far fewer rows wait for item data once the list
  arrives. Auctions of items the server no longer has are given up at once instead of holding the
  end of the scan back by 30 seconds; their lots are not counted as sold.

- **Save in Settings is off when there is nothing to save.** It turns on once a box is changed
  and says "Nothing to save" on hover otherwise; check boxes and presets are saved at once.
- **Vendor price is the game's Sell Price, without a "confirm" note.** It is the same figure the
  tooltip's Sell Price line shows, and merchants paid exactly it for 113 of 115 items sold by hand
  (the other two were worn gear). The note asking to sell one to a merchant first is gone, and so is
  the `*` on vendor deals, unless the safety margin is set. A merchant paying a different price for a
  non-gear item still replaces it, with a note on the tooltip.
- **One Sure, and it means something.** Rivals who undercut later used to count as whole lots in
  front of yours for two days: a busy ore selling about 290 a day showed Sure 0% at every price.
  Now they take a share of the buyers, at most half. The tooltip, Deals and Selling → My items ask
  Sure for the same units (what you would sell) at the same price, so the item shows one number.
- **No auction recommendation that will not sell.** The tooltip ranks the auction house by what it
  likely brings (net × Sure); under Sure 10% it is never the recommendation, and with no other
  route the tooltip says to hold. The line names the price to post ("Auction house at 1g 99s, after
  the cut"), so the sum on the right is clearly what you get after the cut.
- **Fewer numbers.** Est./day and Sure lost their 80% ranges; Est./day shows whole units from 10 up.
- **Price without an AH check undercuts today's cheapest lot** of the full scan instead of posting
  above it at the usual price.
- **One sell price, with its reason.** The tooltip's recommendation, the Sell page's suggested
  price and the Resale exit used three different rules (the median asking price, the cheapest
  seller, what buyers paid), so one item showed 1g34, 1g22 and 69s. Now all three use one rule:
  one step under the cheapest other lot, never above what buyers really paid. The tooltip says why
  under the recommendation, and when the item is a Resale deal it recommends the deal's price.
- **Deal now sits inside Selling** in the tooltip, right after the recommendation.
- **The vendor price note** says what it is: the client's price, confirmed only after you sell one
  to a merchant. Wowhead shows the same client figure; the Forever server sometimes pays less.
- **An empty full scan says why**: the server answers a full scan only once in 15 minutes and
  returns nothing in between; the message says so and points at Quick scan instead of "try again
  later". The button does not offer a Full scan within 15 minutes of the last one.
- **Full scan and Check all are lighter**: the raw-scan hash is about a quarter faster and the
  finish step checks the clock after every item, so it stops for a frame on time.
- **Selling → My items**: Check Sure sits with the price it checks, the Sure column is shown, and
  **AH / V** (both routes pass) stays off the vendor list until you choose. A lower price gives a
  higher Sure, never a lower one.
- **Crafting is called Professions**; ForeverFlip's AH tab comes before TSM's; the Disenchant deals
  checkbox is gone (the Disenchant page says when it is off); the Sharing page is shorter;
  Analytics Overview has no stray "..", and Lost most is the size of the lines around it; button
  labels fit their buttons.

- **Check all on your own auctions is fast when nobody else sells**: an item seen alone at the
  scan (under 2 hours) is answered from it at once, marked *as of the scan*; a silent search is not
  tried twice in one run (30 items: 3 minutes → under 2 seconds with a recent scan). **Search**
  checks one auction for real.
- **Settings**: General and Safety are one page, the limits in a **Limits** section. The
  ForeverFlip tab no longer sits on TSM's. The price settings explain themselves on hover.
- The Shopping list footer is smaller and the list shows 15 rows; tables show more rows; KPI money
  is shortened to fit.

- **Item tooltips go quiet when the auction scan data are a day old.** Fresh data come either way,
  and either is enough: a complete Full scan in the game, or a scan of the house brought by the
  Sync helper (Sync stays optional). Once the newest of them is 24 hours old, or there are none,
  ForeverFlip's block in an item tooltip is replaced by a warning with its age and both ways out:
  a Full scan, or Sync and then `/reload`. Prices, Sure, sales, advice and Best were all read from
  those data and were shown as if current. Running Sync without it bringing a newer scan does not
  reset the time. The game's own lines and other addons' lines stay.
- **New profiles start on the Careful preset**, and Careful's vendor deal minimum is now 15c (it
  was 50c, which hid most vendor deals, the ones with no resale risk). Existing profiles keep every
  value they have.
- **Full scan is greyed out while a press would only fail**: during the cooldown (with its
  countdown, as before), while a purchase, post or search is on the wire, and while the server
  says it is busy. The click still checks again before sending.
- **To vendor's button is Buy first** and buys the top row of the table as it is sorted now, after
  checking that lot again; it was "Buy all to vendor" and took its own order.
- **Money keeps two digits after the largest coin** in every table and line (1g 05s, 26s 00c), so
  columns line up and 26s 0c is not read as 26s and 0 gold.
- **The item tooltip's deal line says what its Sure is for**: "Sure 26% to sell all 15 at 75c".
  The Demand section's Sure is for one unit at the post price; both read just "Sure" before and
  looked like the same number shown twice.
- **Hovering an item row in a table shows the item tooltip only.** The seven lines under it (Qty,
  Buy at, Sells at, Profit, Est/day, Sure, Status) repeated the row's own columns.
- Wording and fit: a sold auction reads **sold**; the Analytics tabs are **Cheaper** and
  **Dearer**; the third Market column is **Cheapest** (or **Best time** on the timing tabs) and
  wide enough for its money; **Sells/day**; the learned professions text sits a line higher and
  its button fits its label.

### Changed

- **My items shows Sells at instead of Profit**: the price one unit sells for on the route in
  Best (the auction price the Price each box gets, or what a vendor pays; both while you choose).
  The profit is still on hover and in the text below.
- **Resale and Market reset are two different strategies again.** Both sold at the price buyers
  paid lately, so the pages showed the same deals. Market reset buys every lot under the median
  and sells at the median. Resale buys up to a lot and picks its Sells at from the sales: one step
  under the next lot left, or what buyers really paid, whichever Sure expects to bring more money,
  so it sells at a price people buy at rather than just under a rival. It buys only as many as
  Est./day says sell there in a day. Stock either one bought is posted at that price on Selling.

### Fixed

- **Sync did not bring your own scans back**: the helper's data skipped every scan you had uploaded
  yourself, since it was in your history already. After Reset all data (or on another computer) it
  is not, and References showed one day of prices and no trend. What decides now is the scan's
  house and time, not who made it: a scan your history does not hold is merged (your own as your
  prices, so the 14-day median and the trends come back at the next login), and one it holds is
  skipped. Every full scan you make is remembered for this, so the helper never brings it twice.
  Your own scans still do not count as community data.
- **Empty tooltip on gear seen once**: an item with a single lot on the auction never got a
  history, so its tooltip showed only the vendor price. The full scan now records every item it
  sees, and gear with no data of its own shows the price of its other versions, an estimate of
  sales per day and Sure taken from them or from gear of about the same price.
- **The list tooltip and the bag tooltip disagreed**: hovering a stack in My items now prices the
  whole stack, the same as the bag does.
- **Check all took minutes** (35 deals: 8 checked after two minutes). It now asks for the lowest
  price of every item in one query first: a deal whose item nobody sells any more, or whose lowest
  price is at or above what the deal sells for, is settled from that answer at once. Those were the
  searches the server never answers, each waited 5 seconds and was sent once more at the end. The
  log says how long each Check all took (`Check all: N items in S s`).
- **Market reset and Resale showed "-" for Est./day and Sure** on a gear ending with no sales data
  of its own (a new "of the Owl" of an item seen often). They are now estimated from the item's
  other endings, each at its own usual price, and shown greyed with "~"; the Risk line says so.
- **Tooltips no longer block clicks** on table rows: the cells only show the tooltip and let the
  click through to the row.
- **Tooltips are no longer cut off at the right**: a long line wraps instead of running past the
  edge (item tooltip, Selling, Crafting, Deals).

- **Checking the bags no longer hangs on items nobody sells.** WoW Forever does not answer an exact
  search for an item without lots, so each such item waited up to 30 seconds and was then searched a
  second time (36 items took 2–3 minutes). A full scan up to 2 hours old now says which items nobody
  sells (also after a /reload), an unanswered bag search is not sent again, and one bag item waits
  at most 12 seconds.
- **No empty rows on For sale after the check.** An item without a price of the last scan takes its
  older market data (days, sales between scans, prices buyers paid), then the usual price of other
  versions of the item, before the cost or vendor guess. A row with only a guess shows its likely
  route greyed with "?" (AH? or Vendor?) and a "~" profit; the merchant's list and Post AH-worthy
  still never act on a guess.
- **A resale below the usual price riding with another deal is no longer confused with the price of
  a deal of its own** (both were `median`): the scan's save and the merge of a vendor deal with a
  resale no longer fail on it.

- **The saved data can no longer grow past what the game can read.** The client reads the saved
  file with Lua 5.1, which accepts at most 262 143 distinct values. At about 260 000 the file
  failed to load ("constant table overflow" in `Logs\FrameXML.log`), the addon started empty and
  the next logout wrote the empty data over it. That wiped the sales history of 26 000 items and
  the journal, and Resale fell from about 30 deals to 3 because nothing looked like it was selling.
  At logout the estimates in the item histories (hours, rates, weekday factors) now keep four
  significant digits, which cuts the real file of that day from 259 000 to 173 000 values. If the
  file would still hold more than 200 000, the items seen longest ago are dropped (never the ones
  the player holds or has listed), and the log says so at the next login.
- **No false "empty list" before a full scan.** The server first clears the list and sends the
  auctions 10-15 seconds later; the scan gave up on the cleared list, said the server refused it,
  and then read the real answer as another addon's scan. It now keeps waiting and reports a refusal
  only when the list stays empty for a minute.
- **One quick-scan row per piece of gear.** The browse gives one lowest price an item, whatever
  its ending; it was listed under every ending the history knows, so one cheap Giant Club showed as
  13 identical rows. Now one row, the ending whose deal pays least, and every ending is still
  checked.
- **The quick scan froze the game and crawled.** Every page copied the whole result list twice, and
  each page's candidates were checked before the next page was asked for. A page now reads only
  the rows it brought, and the candidates are checked after the last page.
- **The vendor minimum profit was applied to the whole deal**, so a stack of 7c-a-unit lots passed
  a 15c minimum. It is per unit now.
- **Deals lost their checked status within a minute**: the sniper re-queued them after 60 seconds.
  A checked deal now stays ready for 5 minutes, unless a cheaper lot shows up; background
  re-checks no longer flip it to queued.
- **The tooltip's Sure range could raise a Lua error**: its cache key left out the lot sizes the
  value depends on, so it read an entry that was never written. One key now serves both.
- **A quick scan on a house with no saved Full scan** would not check what it found and gave up
  after three minutes; it now checks its candidates there too.
- **The tooltip's recommendation disagreed with Best** below your minimum price: it used the net at
  your price, Best the net at the market's.

### Development

- The mock measures text when a test asks (`measureText`, 6 px a letter), and a test checks that
  every fixed column's name fits its width in English and Ukrainian on every page.
- The unification review is carried out: `Market.thresholds` / `maxBuy` / `unitNet` /
  `auctionNet`, `Deals.priceOf` / `usualOf`, `F.STRATEGIES` (Deals pages, Journal views, Selling
  note), `UI.C` / `UI.paint`, `UI.pct` / `UI.pctText`, `UI.tip`, `UI.ROUTE` and the option-line
  helpers shared by the item and My auctions tooltips, `Disenchant.sellValue`, and `Util.TUNING`
  for the fixed judgements.
- `UI.tipPair` (a two-column tooltip line that wraps when long) replaces direct `AddDoubleLine`;
  `UI.routeLabel` is the Best label for My items and Crafting; `Trade.boughtWay` / `T.KEEP_DAYS`
  keep a purchase's strategy (`lot.strategy`, `position.strategy`); `Crafting.profits` decides the
  route with `Market.sellRoutes` + `Market.routeVerdict`. The completed unification review is
  archived in Git history. Tests: BoughtWayTests in `test_review_trade_b`, journal and purchase views.

- `Market.postPrice` (the one sell price and its reason), `Trade.postLimit`, `UI.priceWhy`;
  deals keep `exitWhy`. Tests: `test_one_price`.
- `AH.browseAnswer(updated, added)` reads one browse event once (the ADDED payload, or the whole
  list for UPDATED); `Sniper.onResults(first, rows, whole)` takes its rows; `Sniper.stopQuick()`.
  The mock fires ADDED with its payload. New tests: pages before checks, stopping a quick scan,
  the 5-minute hold, the per-unit vendor minimum, the All marker, the resale why line.

- `Sniper.quick`/`startQuick`/`canQuick`, `Sniper.lows` and `Sniper.low(id)` (per house);
  `UI.lowestFor`, `UI.craftRoutes`, `UI.disenchantLow`. New `test_tooltip_layout`; quick-scan tests
  in `test_fast_sniper`.
- `Scan.canStart()` runs the same checks as `Scan.start()` without sending or spending the
  stuck-throttle allowance; the Full scan button follows it.
- Each market keeps `scannedAt`, the end of its last complete full scan (older data fall back to
  `peak.at`), and `syncScanAt`, the time of the newest scan of the house that Sync brought and the
  history took (merged now, or at an earlier login). `UI.scanDataAt()` is the newer of the two.
- The presets moved to `Data.PRESETS`; `Data.open` applies Careful only when no saved file exists.
  The test runtime sets Balanced, the values the existing tests were written for.
- New test modules: `test_scan_button_state`, `test_new_profile_preset`, `test_stale_tooltip`.
- Statistics are versioned (`STATS_VERSION`), merged per item with a 7-day backup
  (`Data.commitStats`/`rollbackStats`); the model is described in `docs/analytics-model.md`.
- `Engine.scope()` and `Engine.hardcore()` are cached until the realm, house or rules change; they
  were rebuilt on every frame and hover.
- ForeverFlip Sync: beta channel detected from the installed TOC, several installs (profiles),
  self-update from GitHub releases checked by SHA-256, real community exchange status.
- The addon is reorganised into layers: `Compat.lua` (capabilities and C_* wrappers), Market
  reading the game only through `Market.env`, services reaching the screen through
  `Engine.emit/listen`, `UI.lua` split into page files, and `schemaVersion` with ordered
  migrations in `Data.open`.
- Community aggregator: archive recovery, duplicate and wrong-market refusals,
  `shared/status.json`; the data workflow checks out `main` and retries its push.


## [2.3.0-beta.1] - 2026-11-15

Crafting plans profitable batches and their material purchases; Selling explains its Best route.

Known issue: the server can still refuse addon posting with "That action is currently restricted"
while the client reports no active restriction. This beta explains the refusal and frees the
buttons; it does not claim to resolve the server refusal. In-game checks remain pending.

### Added

- **The Crafting page plans how many crafts to make and what to buy for them.** Select a recipe:
  the lines under the table say how many crafts pay now and what stopped the plan there (a day of
  the product's sales, the product you already hold, the next lots costing too much, no more
  material listed, the money on hand), then for each material how many are needed, how many you
  hold, how many to buy and up to what price, and the profit of the plan. Crafts are added one at a
  time, each taking its materials cheapest first — your own stock, then the lots of a fresh check
  or the last full scan, then a merchant — while what the craft brings stays at least 5% above what
  its materials cost. **Shop materials** puts exactly that on the shopping list: the units to buy
  of each material at the dearest price that keeps the crafts paying. Until now it put one day of
  materials at their usual price, which the auction house often did not have, and said nothing
  about how many crafts were worth it.

### Changed

- **Selling → My items says why Best chose its route.** The footer opens with a **Best** line
  naming the winner and by how much (the auction house brings 9s 80c more than a vendor, or the
  vendor pays more than the auction at market prices). Under it, every route is listed in the
  Undercuts page's shape, with the chosen one marked `>` and `(best)`: what one unit brings, and in
  grey how — the price posted, the cut, the deposits expected to be lost and the profit for the
  auction house; at once, no cut and no deposit for a vendor (with a note when the price comes from
  the item data); the materials for disenchanting. The Price and Market lines are led by their
  subject the same way. A **Why** line under Best names what decided it: an item that hardly sells
  loses more in expired deposits than the auction house would gain (with how many posts are
  expected to expire), the cut leaving less than the vendor's price, no merchant buying it, or the
  materials being worth more. The text block has six rows, so the last no longer runs into
  **Price each**, and a line too long for a row goes on in the next one instead of being cut off.
  Until now the reason was only in the Best cell's hover.
- **Profit on Deals → To vendor is per unit.** It is Sells at less Buy at, the two columns beside it,
  so a lot of 40 no longer reads as 40 times the gain of one; sorting by Profit follows. The line
  under the table still adds up the whole offers.
- **No more Gear I can't use button over the merchant's own tabs.** It sat over the items on the
  Merchant and Buyback tabs. Unusable gear is sold from the merchant's ForeverFlip tab.

### Fixed

- **Learned recipes only now hides the recipes you have not learned.** On WoW Forever the game's
  recipe data carries no "learned" flag, so no recipe was ever known to be unlearned: the button
  showed no count and hid nothing (Smelt Thorium stayed listed for Mining 140). The page now asks
  the spell book (`C_SpellBook.IsSpellKnown`, a recipe's ID being its spell's) each time it is
  drawn, so recipes saved earlier are answered too without reopening the profession window. If the
  spell book knows none of the recipes, its answer is not trusted and nothing is hidden.
- **The Crafting footer no longer runs into its buttons.** Its four text rows and the scrollbar
  reached below the top of Learned professions / Learned recipes only; the footer is taller now
  and the table keeps its 15 rows.
- **The last row of My items no longer runs under the For sale / Hidden / Rule / Hide buttons.** The
  list shows 11 rows instead of 12; the wheel and the scrollbar reach the rest.
- **Posting while the game restricts addons no longer locks the buttons.** The game refuses a post,
  a purchase or a cancel from an addon during combat, a boss encounter, a keystone or a PvP match,
  and the server only answers "That action is currently restricted": ForeverFlip then waited ten
  seconds for an auction that never came, with every posting button off, and the next click tried
  the same thing again. The posting and cancel buttons now stay off while such a restriction is
  on, a post asked for then says why without reaching the server, and a post the server refuses
  ends the wait at once. When the server itself answers "That action is currently restricted"
  while the game reports no such restriction, the page says so as the server's answer instead of
  blaming combat; the cause of that answer is not known yet. An item the
  server refuses for another reason (bound, quest item...) is skipped by Post all until the auction
  house is opened again, so the next click posts the next item.

### Development

- `test_sell_route_and_restrictions`: the Best verdict and routes in the footer, and posting under
  a game restriction (`C_RestrictedActions`) or after the server refuses a post.


## [2.2.0-beta.2] - 2026-11-14

The ForeverFlip tab is back in the auction house, and the merchant page opens again.

### Fixed

- **2.2.0-beta.1 showed no ForeverFlip tab and broke the merchant page.** The change that widens a
  button to fit a longer translation measured the label the wrong way, which the game treats as an
  error. The first button of each window failed, so the auction house tab and the merchant page
  were never built, and a red error was printed in chat each time.

### Development

- **The simulated client no longer hides a method called without its frame.** A method the mock
  did not know did nothing, so the faulty call passed every test. Buttons now have a
  `GetFontString` that fails the same way the game does.


## [2.2.0-beta.1] - 2026-11-14

A vendor deal is no longer offered on an item no merchant buys, Check all during a full scan no
longer throws the scan away, and Selling → My items says why a route pays more.

### Added

- **The Crafting page can hide recipes you have not learned.** The game lists every recipe of a
  profession, learned or not, so recipes you cannot craft yet stood in the profit table with a
  profit you could not take. A button above the footer switches between **Learned recipes only**
  and **All recipes**, the count says how many are hidden, and an unlearned recipe shown in the
  full list is greyed with `(not learned)`. Off by default.
- **Check all works on the Journal pages.** It reads the current price of every item the page
  shows (Resale, To vendor and Bids read their own purchases), so the figures behind the rows can
  be brought up to date without leaving the page.
- **The Best column of My items explains itself.** Hovering it shows both routes for one unit side
  by side — what a vendor pays (marked `*` until a merchant has been seen to pay it), what the
  auction house brings after its cut, and the deposits a lot is expected to lose — with the
  difference and which way it goes. Until now the column said `Vendor` or `AH` and left the
  arithmetic to the player.
- **The My items footer has been rebuilt.** Three fixed lines and the price controls underneath sat
  in a 108-pixel block, so a long explanation (the sale route, the market, the minimum) ran into the
  fields. It now has the Undercuts page's shape: seven scrolling lines on top, then the price,
  quantity and duration, then the posting buttons, in a 146-pixel block.
- **`/ff refused` shows, and can forget, the session's merchant refusals.** A sale the server was
  too busy to take can look exactly like a merchant refusing the item, and the verdict lasted the
  session. The command names what has been learned and `clear` forgets it.

### Fixed

- **Check all no longer ends the full scan.** The button read **Stop** whenever any work ran, and a
  full scan counts as work: pressing **Check all** during the five to ten minutes of a scan
  cancelled the scan the player was waiting for, and the checks that were wanted never ran. The
  button keeps its own name during a scan (the checks wait for it and start when it settles) and
  reads **Stop** only while checks, a sale or a purchase run, which is what it actually ends. A
  running scan is stopped from its own button, which reads **Stop scan** while it runs. A Check all
  whose searches the scan holds back is no longer counted as unanswered either, so the chat no
  longer says "no answer for: ..." about searches that were never sent.
- **The gear button no longer runs off the merchant window.** `Sell gear I can't use` is 30 letters
  in Ukrainian against a 180-pixel button anchored to the frame's right edge, and the game lets a
  button's text spill past it, so the label left the window. Buttons now widen to fit their label,
  whichever language it is in.
- **A vendor deal on an item merchants do not buy.** Item data gives a sell price for some items a
  merchant refuses — a rogue's poisons are the ones seen — so they were listed under **To vendor**
  as certain profit and could not be sold. There is no client call that says a merchant will refuse
  an item before the sale, so the refusal is learned: a stack the merchant does not take (three
  tries over ten seconds, with the merchant still open and the stack still in the bags) is
  remembered for the session, and from then on the item is left off **Sell to vendor** and no scan
  or price check brings its vendor deal back to the list. The Merchant tab adds a line when items in
  the bags are left out for this reason, so their absence is explained rather than silent. An item
  the game itself flags as having no value (`hasNoValue` in the container info) is left out at once.
  A wrong verdict — a sale the server was too busy to take — would keep a good item off both lists
  until the next reload, so `/ff refused` lists what has been learned this session and
  `/ff refused clear` forgets it.
- **The auction house is no longer named twice.** The game's title bar read "ForeverFlip: Alliance
  AH" while the addon's own bottom bar already names the open house; the title is just ForeverFlip.
- **The learned professions list no longer runs off the window.** It was one text under the
  Crafting table: with more than a few professions the last lines were past the bottom edge and
  could not be reached. It scrolls now, like the other text blocks, and the whole list is readable.
- **A vendor offer is listed whatever it costs.** A **To vendor** row was only listed if the money
  in the bags paid for all of it, so an offer worth more than the purse simply vanished. Vendor
  deals are paid at once and carry no risk, so the offer is now shown in full — Qty and Cost are
  the whole lot on the shelf — and Buy takes the part the money covers, the Status column saying
  `cannot afford it yet` while it covers none. The offered units were also thrown away when the
  purse could not pay, so the deal could not come back when the money did; it does now.
- **The To vendor table shows what it is about.** Its columns are Name, Qty, Buy at, Sells at,
  Cost, Profit and Status: Cost is the money the whole lot asks for (Qty × Buy at), which was not
  shown anywhere, and Est./day and Sure are gone (a merchant pays at once, so there is nothing to
  wait for and nothing to estimate).
- **A purchase sold before its own mail arrived was counted twice.** Buying, selling, reading the
  sale's mail and only then looting the purchase's own mail (the sale's invoice is the one that
  arrives first) booked the purchase a second time: an extra row in the journal, a stock figure
  with units that were never paid for, and a purchase lot left open for good. The sale now settles
  the waiting purchase, so the later mail is matched rather than booked.
- **A "wait" advice is no longer a dead end.** When keeping an auction paid best, **Answer next**
  showed `(0)` and stayed grey — it counted only auctions whose advice is an action. The other way
  out buttons did work, but a list of undercuts beside a disabled button reads as broken. The panel
  now says in words why Answer next leaves that one alone.
- **A running buy out is marked instead of holding the page.** While a buy out from **Answer next**
  runs, its row says `buy out running` in the Advice column and is no longer counted as an undercut
  to answer, so a finished decision stops standing in the list as if it were still open.

### Development

- **The tests run in parallel.** `python tools/devflow.py test` runs one process per module, about
  a minute in twenty seconds, and `test <word>` narrows the run to a module or a test name.
- **`pyflakes` is part of the check.** The pre-commit hook and CI report unused imports and
  undefined names in the tests, the Sync helper and the tools.
- **CI checks Windows too,** where the local flow, the hooks and the Sync helper actually run.
- **The Lua diagnostics see the game.** `undefined-global` is on again: the names the game's
  interface gives the addon live in `references/wow-forever-globals.lua`, so a misspelt call is
  reported and a wrong one is not.


## [2.1.0-beta.2] - 2026-11-13

Full scans keep the whole house again, and the Sync helper is fast and can stay in the tray.

### Added

- **The Sync helper can keep syncing in the tray.** With **Keep syncing in the tray when closed**
  (off by default) closing the window hides it into the notification area; the helper goes on
  syncing prices and sharing scans. Click the icon to open it, right-click for Sync now and Quit.

### Fixed

- **Full scan lost most of a busy house.** When the game had not loaded the data of the items with
  the most lots, their rows (210 000 of 242 000 in game) were read again row by row on every pass;
  one pass took longer than the 30-second wait, so rows whose data arrived meanwhile were given up.
  The scan then knew 1 588 items instead of 1 732, and resale found 2 deals. Waiting rows are now
  kept per item and read again only once its data has arrived; the count moves at once, and the
  wait runs on 30 seconds after the last item came in (5 minutes at most).
- **The Sync helper froze for a minute after each `/reload`.** It read the whole saved file (68 MB with
  eight full scans) a character at a time: 65 seconds in a thread that held the window. It now
  reads only the scans table, quoted strings in one step and the rows of scans not shared yet:
  about 3 seconds. Window layouts no longer repeat for each resize event and the progress bar moves
  one shape instead of drawing a new one 60 times a second.
- **The helper's status ring turns while it works**, instead of standing still.
- **Settings → Sharing tells what the helper shared**: how many of your scans and the age of the
  newest, and how many still wait. Shared scans leave the saved file at login, not only after the
  next full scan.
- **Item data loads faster after a full scan.** It was asked for at a fixed 40 items a second, seven
  minutes for the 16 000 items of a busy house. Now up to 100 go every 0.1 seconds while fewer than
  400 are unanswered, so the pace follows how fast the game answers.

### Documentation

- Tester checklist checked against the interface of 2.1: page and button names as the game shows
  them (Скупити все для торговця, На складі, Мій список), the full-scan wait of 10 minutes,
  merchant buttons shown only with something to sell. Seven new cards cover what 2.0 and 2.1 added
  without one: the Sure column, Buy all to vendor, My bids, Undercuts and Answer next, Post next
  bought, sending a scan in game and decimal settings; 69 checks in all.

## [2.1.0-beta.1] - 2026-11-13

A full code review (160 findings) and its fixes. Deposits are estimated one way everywhere, and
merchant sales and purchases are booked only once the bags show them.

### Fixed

- Best sale advice compares vendor proceeds with observed auction prices, before raising a post
  to the player's minimum. The tooltip shows those market proceeds separately from the protected
  posting suggestion. Merchant candidates no longer depend on auction-house sellability and
  consistently respect hidden, kept and locked items.
- Selling explanations use the existing three-line scroll area above the price controls, keeping
  long warnings readable without overlapping inputs.
- Journal filters preserve purchase kind through merging and reconstruction; won bids mark the
  correct lot, and vendor, resale and bid purchases of the same item remain separate.
- **Code review fixes (2.0.0-beta.1 and Unreleased code).**
  - Accounting: the one-time journal recount no longer rebuilds stock, lifetime statistics, lots
    and daily totals from the 500-entry journal (it wiped stock bought before the journal window),
    and only invoice purchases of the player's own posts become returns. Open purchase lots are
    never dropped by the 300-lot cap. A late purchase is booked only on one money change equal to its
    price, and no longer wipes a purchase under way. A buyout's own *You won* line no longer closes a
    running bid; an unknown purchase is settled by its line or mail and cannot be booked twice.
    Listings and purchase mail are matched for the 31-day life of auction mail, so late mail no
    longer books a sale, purchase or deposit twice. A cancel's loss is booked once the next list of
    own auctions confirms it, once per auction. Sell all and Vendor sold book only the units of the
    position, sell only vendor-deal units, and the anti-undercut "to a vendor" mark expires and is
    cleared when the item leaves. Post next bought posts only unlisted bought units and keeps the
    keep rule. Losses without stock reach the daily totals and the 7-day summary uses them too.
  - Buying: Confirm never buys an item that is no longer selected or ignored, and Buy all to vendor
    confirms only its own quote. The visit spending limit applies to every purchase path, bids and
    buyouts included, and a limit below 1 gold is kept. Bids wait for a fresh search, never go
    against the player's own lead or an alt's auction, and a bid the server never took is not shown
    as leading.
  - Searches: checks started by hovering or by the buy run wait for a full scan's answer; the "only
    yours" shortcut needs the player's own lot; a stuck throttle's allowance is no longer spent by
    checks that send nothing; dropped sniper and gear messages are released; pages of filtered rows
    are read on; Stop ends the buy run and own-auction checks. Price checks are kept per auction
    house, and prices of lots the player just bought are no longer undercut.
  - Full scans: a house that shrank is scanned again, unanswered requests back off, a resumed answer
    is read, another addon's scan no longer blocks checks for ten minutes, rows read late keep scan
    order, closing while a scan finishes books it once, other characters' purchases no longer hide
    sales, and the player's own uploaded scans are not merged back as community data.
  - Sharing: transfers expire on inactivity, pace within the client's allowance and retry throttled
    parts, one copy is sent at a time, 'Scan sent.' means a scan was sent, and peers' cheapest
    prices, sales, keys, scopes and announcements are checked.
  - Interface: tables sort item links by name and scroll past the first rows (Undercuts), footers
    count every row, a waiting key capture ends with its page, settings keep fractions and decimal
    commas, merchant items come back after closing on the ForeverFlip tab, the hidden window is no
    longer redrawn after the auction house closes, and several texts (cut, ages, run status) are
    right and translated.
  - Speed: break-even is computed in a few steps, the sniper judges rows within a time budget, browse
    keys are learned once per row, raw scan lines are read once and joined in slices, and bid
    candidates, Sure values and Undercuts plans are no longer recomputed needlessly.
  - Merchant: Gear I can't use no longer prints a sale before anything sold (the chat tells what
    really sold at the end), both gear buttons wait while a merchant sale goes, and Stop ends a
    merchant sale through the sale itself, settling stacks queued to be sent again.
  - Deposits: one model for every estimate (`Market.postDeposit`). Advice, deals, the sniper,
    merchant offers, crafting, bids, posts, cancels and the anti-undercut plan all count the game's
    deposit when known, else 15% of the vendor price for the duration posts go for, at least
    1 silver per auction, with one deposit per commodity stack. Cheap commodity resales are sniped
    and offered at merchants again, and the anti-undercut plan's cancel and repost cost what the
    cancel and the post really book. Under Auto every estimate uses the item's own duration, the
    one its post would go for, not always 24 hours.
  - Merchant purchases are booked as their units reach the bags: units a merchant refused (no
    room, sold out) no longer enter stock or the journal. Sales and purchases at a merchant share
    one watch (`Merchant.track`): booked when the bags show them, given up after their wait, and
    sales end when the merchant closes while purchases keep waiting for their units.

### Changed

- **Journal and profit has views of its own: All, Resale, To vendor, Bids.** A third menu level
  under the entry, in the auction house's own look for it (One-Handed Axes under One-Handed), shows
  the purchases of one way of dealing. Purchases won with a bid are marked so.
- **Vendor deals use all the money in the bags.** A merchant pays at once, so a vendor deal is no
  longer held to the share kept for resales (spendShare). When the money no longer covers a deal
  (other purchases since the scan), it shrinks to the units the money buys, cheapest first,
  instead of standing at "not enough money".
- **Journal: Sold and Profit columns are wider** ("4878/5148", "4878 in stock" fit), the name
  column gives up the room.
- **Cancels made with ForeverFlip are logged in the journal** (kind "cancel", the deposit and fee
  lost), so a recount keeps them.
- **Analytics, By item.** The name column is narrower, the others wider with full names (Bought,
  Sold, In stock, Profit, Days to sell, Posts sold), and each header explains its column when
  hovered. Table headers can carry such a tooltip.
- **Purchases of one item close together are one lot.** Buys of the same item within 15 minutes
  of its last lot (one position bought in several clicks, or bought back from your own posts) join
  that lot in the journal table; lots saved before are joined once.
- **Analytics overview layout.** The results on the left with Earned most, Lost most and What to
  do as labels beside their text; the chart's title and the 7/30 days buttons on one row, the
  chart under them over the full height (its zero line splits gains and losses), a rule above the
  tabs.

### Fixed

- **Cancelled auctions were booked as purchases.** WoW Forever mails a cancelled auction's items
  with a buyer invoice; it was booked as a purchase at the post's price (in one game: 35 gold of
  Fish Bowls and Enchanted Lutes never bought). A buyer invoice from yourself, or with a cancelled
  or expired subject, is now a post that came back. Once per character the journal is recounted:
  such returns (buys of one item booked within 10 seconds of each other while mail was taken, of
  an item the player had posted at that price) become returns, and the stock, costs, profits,
  purchase lots and daily totals are corrected by them; nothing the journal no longer holds is lost.
- **Lost is calculated.** Posts that came back without a known deposit (expired before deposits
  were booked, the returns above) get the deposit worked out from the merchant price, the quantity
  and the duration in the settings.
- **An item without a sale seen was sent to a merchant.** No sale over the hours it was watched
  counted as a chance of zero: 20 lost deposits were charged against its post (a 28-silver glove:
  -17 silver at the auction house, so the merchant's 3 silver won). It now counts as half a sale
  over the time watched: a short watch leaves a fair chance, months without a sale nearly none.
- **Analytics overview text ran into the tabs.** The left column is wider, Earned most, Lost most
  and What to do share one label column and wrap under their own text, at most two lines each.
- **The journal table's scroll bar jumped back to the top.** The rows were windowed twice; the
  table also shows 16 rows now, filling its block.
- **Checks of auctions only you sell stalled.** WoW Forever never answers a search of an item no
  other player sells: each such check waited out its time, forgot the item's versions (the next
  check browsed again) and was sent once more at the end. A search with no answer of an item the
  last full scan (up to 2 hours old) saw no other seller of is now answered as "only yours" at
  once, without a retry, and keeps its versions.

### Added

- **Journal and profit is a table of purchases.** Each purchase is a row: when, what, units sold of
  units bought, the price paid each and in all, what its posts lost (deposits of expired and
  cancelled posts and cancel fees), what its sold units brought after the cut, and the profit
  once all of it is sold (else how many are still in stock). Sales take the oldest purchase first.
  Earlier trades are filled in from the journal.
- **Selling keeps a minimum profit over the real cost.** Deposits lost on reposts and cancel fees
  join the stock's cost, and no post goes below that cost plus **Selling, % over cost** (Settings,
  5% by default). The floor holds for Post, Post all, Post next bought and Undercuts. The tooltip's
  "You hold" shows what reposts lost.

### Fixed

- **A part of the scan was read as a smaller house** (185 980 of 283 783 auctions stopped for a
  minute and was taken). A list under 75% of the last complete scan of the last 3 hours is a part
  and is never read; after a longer break, a list under half of the day's largest is. A house that
  really shrinks does so a little between two scans.

- **Formula audit.** An outside review of every formula found real defects; all that change a
  decision are fixed:
  - **Sale chances of a large number** read 100% instead of almost 0: the first term of the
    negative binomial rounded to zero and every term after it too. Terms are now kept as logs.
  - **Undercuts counted the deposit already paid twice** against every option that cancels: waiting
    gets it back with a sale, so cancelling now costs only the game's extra cancel fee. A merchant
    can now beat waiting when it should.
  - **A first bid ignored the minimum return** (a bid of 99 for a worth of 100 passed); every bid now
    keeps both the minimum profit and the minimum return.
  - **Shop materials bought a day of the product's units in crafts**: a recipe making 5 bought
    5 times too many.
  - **Another seller's smaller lot read as a partial purchase**: lots now match only within one
    known seller.
  - **Sure rose with purchases at other prices**: the real-buyer share now uses the sales at the
    price only.
  - **Sweeps compared counts of pairs of different lengths**, and never faded: a 3-hour pair at the
    usual rate was cut as a sweep, and old sweeps kept Sure at half for good. Rates per hour are
    compared, and the counts decay.
  - **Deposits lost before a sale were capped at four posts**: an item that sells on 5% of posts
    loses 19 deposits, not 4. Expected expired posts are now (1 − s) / s, up to 20.
  - **Analytics lost sales past the 500-entry journal**: daily totals (60 days) feed it now.
  - **A price cap was passed** when nobody had a normal price; the cap now holds. Break-even is the
    lowest price that returns the cost (it could be one step higher). A price above every measured
    level no longer borrows sales from below it. Undercuts counts your own lots ahead for each price
    an option posts at.

- **Full scans stopped for hours.** The server answered ever more slowly (2, then 4, then over
  5 minutes); the scan gave up at 5 minutes and called again while the server still worked on the
  last call, and in game no scan came for seven hours. It now waits up to 10 minutes, and each call
  left unanswered in a row adds 5 minutes before the next (up to 30); an answer resets it.
- **Undercuts text showed one line.** A text that does not wrap shows only its first line in game;
  each row of the block now has its own line, so the block is filled.

## [2.0.0-beta.1] - 2026-11-12

### Added

- **Analytics, made plain.** One big line says what you earned or lost; plain lines say what you
  spent, sold, still hold and what each 1g brought back; a "What to do" line names the one thing
  that matters now. The market tabs got clear names (Bargains, Popular, Getting cheaper, Getting
  dearer, Buy now, Sell now) with a line under the table on what to do with each.

- **Undercuts: the text above the buttons scrolls** like the tables (the same scrollbar, the
  mouse wheel; hovering shows it whole) and reads line by line: your auction and what is ahead of
  it, its sales, rivals, what an unsold unit is worth, then each way out as a headline (expected
  money and chance, the advised one marked) with what it does in grey below. A price war no longer
  says "you answered 0 times".

- **Buy all to vendor** (Deals, To vendor): every vendor deal bought click after click. The game
  takes a purchase only from a click, and an item auction only right after a search of that item,
  so each click buys one lot (a stackable: one click asks the price, the next confirms) while the
  next deal is checked just before its click. The further lots of the same item need no new search.
  Check all and the sniper rest during the run; a deal that cannot be confirmed is skipped. The
  button says what the next click does and how many deals are left; Stop ends the run.
- **A new item tooltip**, in sections: Market (usual price and its age, cheapest today, what
  buyers paid), Demand (bought a day near the price, the purchases it rests on, Sure to sell one
  in 2 days), Yours (stock and auctions), the deal now with its Sure, and Selling one (post price,
  what you get, vendor, disenchant) with the best way out.
- **The deal under the table, line by line**: Buy x price = cost, where it sells and the profit
  with its return; Demand a day, how long the units take (minutes, hours or days) and the data's
  age; the purchases seen; and what Sure is made of.

- **Sure**, a new column on the Deals page: how sure a resale is to pay back at its Sells at
  price, from 0 to 100%. It is the chance that real buyers take the units at that price within
  2 days while your lot is the cheapest. Few sales give a low number however fast they came, and
  one buyer of four units counts as one purchase. A lot that vanished whole counts half (often
  another reseller). Shelves cleared in one go, a rival who undercuts often, unsold stock of the
  item and old sales data lower it. Selecting a deal explains the number; the formula is in
  docs/how-it-works.md. Before two full scans have tracked an item's lots, Sure is reckoned from
  the lots that disappeared near the price and is at most 50%.
- **Check all is much faster for gear.** Each item-key version learns its ending from its lots, so
  a check of "Magician Staff of the Owl" searches only its own versions, not the fifteen of every
  ending. One sweep of an item's versions answers the checks of its other endings at once. The
  client loads every item's data when Check all starts (each item waited up to 2 seconds for it).
  A search of Check all with no answer gives up after 5 seconds (was 10; it is sent once more at
  the end). Selecting a checked deal holds Check all for 3 seconds (was 15), plus as long as the
  pointer is on Buy.

- **Shopping list → My bids**: every bid of yours, including those placed in the game's own window.
  It shows whether you lead, were outbid, won or lost, the next bid the house takes and what the
  item is worth to you. For an outbid bid it advises bidding again while that still leaves your
  minimum profit and return (an outbid costs nothing: the money comes back). When hours are left
  and the buyout still pays, it advises buying out. **Bid again** and **Buy out** act on the
  selected bid. Being outbid no longer closes the bid: the auction still runs.

### Fixed

- **Undercuts: "Unsold" showed a unit's worth divided by the stack size** (an 80-unit stack read
  80 times too low); it shows what one unit brings posted again.

- Times read the same on every page ("40 min", "3.5 h", "2.1 days") and are translated; the
  Undercuts page showed whole hours in English. Sure is cached by its data, so the tooltip shares
  it with the deals.

- **Buy all to vendor skipped good deals** when the auction house was busy for a moment right
  after a check; only a check that went stale is sent again now. The run also ends by itself when
  you leave To vendor or click nothing for a minute: it held Check all and the sniper until the
  auction house closed.
- **A house that really shrank was never scanned.** A list smaller than the day's largest scan
  but not a whole number of the server's parts is read after a quiet minute, as the house it is;
  before, every scan of a smaller house (at night, after many auctions ended) was dropped for a day.
- **My bids could advise bidding against yourself** when the server does not name the highest
  bidder: you lead then while the highest bid is the one you placed.
- **Undercuts text jumped back to the top** every minute (its first line holds the time left); it
  keeps its place while the same auction is selected.
- Sure is kept 30 seconds per deal instead of being reckoned for every deal four times a second;
  gear version rows are only collected when a sweep can answer other deals; an unused detail
  function and 70 translations of texts no longer in the addon are gone.

- **A buy out showed different figures on Undercuts and on the Shopping list.** The deal read
  "allows up to 99s (saving 75s 5c)" while Undercuts read "expected 70s 51c". Both now give what
  the bought units bring once resold after the cut (75s 5c); Undercuts adds, named as such, the
  expected sum of yours and theirs together with the chances counted.

- **Post, cancel and answer buttons are disabled while the auction house is busy** (a search or
  the sniper waits for its answer, or a post is on its way). Pressing them then did nothing but say
  "busy"; they come back by themselves within a second or two.

- **Answer next took three clicks.** The sniper and the checks of other pages kept the way to the
  server busy while the Undercuts page was shown, and a cancel sent then failed without a word
  (the status still said "cancelled"). They rest on the Undercuts page now, and a failed answer
  says the auction house is busy.
- **Sure counts rivals as lots ahead**, not as the end of your chance: each undercut puts the
  item's usual lot ahead of yours. A popular item sells through them (Arcane Powder at 280 a day
  read 30%); a slow one does not.

- **Undercuts: honest chances and a better reckoning of every way out.**
  - Few sales no longer read as sure: four units seen in one hour made a 97% chance to sell. The
    rate is now an uncertain belief, and the chances stay wide until more sales are seen.
  - The demand is measured at the price of each option: buyers who reach your lot must accept
    your price, not the cheaper one.
  - The deposit of a kept auction comes back with the sale; cancelling loses it. Waiting was
    undervalued by that much.
  - A stack sells in part: 80 units behind slow demand counted as nothing, now as the units
    expected to sell.
  - Unsold units are worth posting them again (at least a merchant's price), not only the
    merchant's price.
  - Your own cheaper lots of the same item count as units ahead.
  - **Rival undercutters:** how often the item is undercut between full scans is now measured, and
    an undercut is valued as lasting only until the next answer. The page shows the answer rate;
    a rival answering every 4 hours or sooner marks a price war.
- **New option: raise.** Buy every other seller's lot below a higher target (the next seller above
  you less a step, at most the price sales reach), cancel yours and post everything at the target.

- Buy prepares an item/gear deal's server search context when selected or hovered, so the first
  enabled click buys instead of only requesting another check. The button waits for in-flight
  searches, and hovering reserves the connection from background searches and owned refreshes.
  Failed preparation invalidates the old ready mark; existing throttle recovery remains usable.
  Commodity confirmation and one hardware click per auction are preserved.

- Recipe and other non-equipment price checks reuse exact item keys from owned auctions and
  browse results, avoiding silent zero-level queries. Item and commodity added-page events are
  processed, stalled cached keys are invalidated, and one multi-version request cannot consume
  more than 30 seconds of reply-wait time. Intentional pauses between versions do not consume it.
  Late replies to timed-out browses cannot certify the next item as having no sellers.

- Audit: prevent duplicate accounting after bid wins, manual purchase settlement, repeated inbox
  updates and merchant buyback events; distribute sale invoices across matching listings and use
  exact sold-lot totals. Preserve gear variant names in bids and localize undercut scan notices.
- Reject inconsistent shared-scan chunks, out-of-window history, truncated saved-data input,
  corrupt compressed uploads and incomplete or duplicate-entry update archives. Deduplicate scan
  uploads within one pass and defer accepted-issue completion until local registry persistence.
- Keep historical-only shared observations for their retention period, release five-minute scan
  working data, refresh time-dependent analytics and align crafting shopping limits with costs.
- Return today's minimum from the public price API only when the daily record is from today.

- **Only complete full scans are used.** A part of the server's list is never read, however long
  it stays quiet: the rest is waited for, up to 10 minutes while the list still grows. A part left
  at the end is dropped with a message, and the deals and sales of the last complete scan stay.
  A part of another addon's scan (Auctionator, TSM) is waited for the same way.
- **Full scans read a part of the house as the whole.** The server sends its list in parts of
  1024 auctions; a part that paused for five seconds was taken as the answer, and each such scan
  lowered the size the next one was measured against (185 344 auctions, then 122 880, 88 064 …
  36 864). The lots missing from a part were read as bought: an oil "sold" 518 units in 1.6 hours,
  and Resale offered only a few deals. A list that is a whole number of parts, or under 75% of the
  largest complete scan of the day, is now waited for (and read as partial when it never grows),
  and a smaller scan no longer lowers that size. Sales measured since are dropped once and measured
  again from the next two complete scans.
- **My auctions: pending was ten times too high.** The game reports a sold auction with the price of
  the whole sale, not of one unit; it was multiplied by the quantity again (22g pending where
  Auctionator showed 1g 98s). The sale was booked with the same error. A sold auction now keeps
  its unit price and its total apart, and matches Auctionator.
- **My auctions footer.** The Cancel undercut button is gone (undercuts are answered on Selling →
  Undercuts; the key binding still works); Refresh and Check prices moved to the left, and the
  progress of Check prices shows in the status line at the top instead of over the buttons.

- The tooltip line "On sale by you" divided the price of one unit by the quantity again (164 Fish
  Bowls at 53c each read as 0c).

- **Check all stood still on the selling pages.** A check started on Undercuts paused as soon as you
  looked at My auctions (and the other way round), and went on only after you left the page. The
  selling pages now share their checks; only checks of other pages rest there.

- **Est./day counted sales that never happened.** Three leaks are closed:
  - A seller who took a lot down and posted the item again at another price or count was counted
    as a sale. Each lot now carries a seller mark; a lot that vanished while its seller posted the
    item again is a repost, whatever the new price.
  - Your own purchases counted as market demand. Units your characters bought between two scans
    are taken out (merchant purchases are not).
  - One buyer clearing a shelf counted as a day of demand. A scan pair that saw more than three
    times the usual pair is counted at that ceiling.
  Sales measured before this release are dropped once and measured again from the next two full
  scans.
- **A deal never buys more units than were ever seen bought** at its Sells at price (a day rate made
  of two purchases bought ten).

- **Sell all at a merchant sold only part of the list** (17 of 24 stacks in game), and the stacks
  left in the bags were booked as sold. Stacks now go in small batches; a stack counts as sold
  only once it has left the bags; a stack the merchant did not take is sent again, up to 3 times.
  The chat line reports what really sold, and lists any stacks that still did not sell. The button
  reads "Selling..." while the sale runs.

### Changed

- Remove the obsolete immediate vendor seller and unused scan/search helpers; play-session tests
  now use the paced production vendor seller. Reconcile data-schema and freshness documentation
  with current defaults and retention limits.

- **An empty Resale page says why.** It lists what the last scan rejected its items for, the most
  common first, with numbers: sales not measured yet, not bought at the resale price, too few
  purchases seen yet to buy enough ("thin", a new reason apart from "not selling"), profit below
  your minimum, over budget, a day of stock already held, ignored. While the sales data is being
  collected (one pair of scans per item), it says so and when the next full scan comes. Budget,
  item limit and minimum profit are always shown.

- **My auctions** shows "Total on sale: ... (... pending)" centered above the buttons, as
  Auctionator's Cancelling tab does, in place of the "Check prices" hint. Pending is what sold and is
  on its way by mail.

- **Stop.** While anything runs (a Check all, queued searches, the checks of your auctions, a full
  scan, a sale to a merchant), the Check all button reads **Stop** and ends all of it at once.
- **Hover to read.** Hovering a table row shows every column of that row in full under the item,
  and hovering the status line shows all of it.
- **Auto duration, redesigned.** A deposit comes back when the lot sells and is lost only when it
  expires, so Auto now compares, for each duration, the deposits expected to be lost per sale
  (deposit x the chance to expire, over the reposts it takes) and picks the cheapest; when two are
  close or the deposits are the same (the 1 silver minimum), the longer one. In practice that is
  24 hours, unless the house asks far more for long posts of an item that sells slowly. Hovering
  Auto shows the deposit and the expected loss of each duration for the selected item.

- **The evidence behind Est./day is shown.** The deal detail says how many units were seen bought
  at the price, in how many buys, how many from lots bought in part (sure) and how many as whole
  lots, the price range and median. The tooltip has the same in short. Est./day is orange when only
  whole lots were seen. The Est./day header explains what is counted and left out.

- **AddOns list.** ForeverFlip and ForeverFlip Shared Data are listed under **Auctions** (beside
  Auctionator and TradeSkillMaster) with their own icon: a gold coin with flip arrows. The ForeverFlip
  Sync helper writes the new Shared Data TOC on its next update.

- **Faster checks.**
  - Gear is checked straight from its remembered item-key versions. The addon learns them from
    every browse, including the game's Buy tab and other addons, and keeps them between sessions.
    A check of an item listed in 16 endings took a browse plus 16 searches; now it usually takes
    one search.
  - Searches go as soon as the server's throttle is ready, as in Auctionator, instead of a fixed
    0.4 to 1 second gap. Only background work keeps one search per second.
  - An item the client has no auction house data for is loaded before it is searched. The server
    often ignored such a search, which cost a 10-second wait and a second search by name.
- **Check all gives way.** It pauses while you are on **Selling**, **My auctions** or
  **Undercuts**, so **Post** no longer finds the auction house busy. It also pauses while the
  game's own Buy or Sell page is shown, so ForeverFlip no longer replaces what that page shows. The
  status line says when it is paused, and it goes on when you come back.
- **Clicks during a full scan.** Check price, Buy and Post work while a full scan waits for its
  answer. Background work still waits.
- **Scrollbars.** Every table has the auction house's own scrollbar: the same thin track, thumb
  and arrows (Blizzard's MinimalScrollBar textures) in the same place. Drag the thumb, click the
  track or an arrow, or use the mouse wheel. The Deals list scrolls instead of using pages.
- **New players start with no automation.** Automatic full scans, the sniper and automatic deal
  checks are off until you switch them on in Settings. Keeping full scans for the ForeverFlip Sync
  helper is on. Existing settings are not changed.
- **Bids.** Candidates now include auctions that end within 2 hours, not only within 30 minutes.
  They are kept across `/reload` and dropped once their auction has ended. An empty Bids page says
  why it is empty.

- **One price for selling, everywhere.** The item tooltip, the Sell page price box and its
  **Best** column now use one calculation and show the same numbers:
  - **Post at:** one step below the cheapest other seller from a check or a full scan up to
    5 minutes old. Without one, the usual price is used as an estimate. The price is never below
    your break-even or rule minimum.
  - **You get each:** the post price minus the house cut and the deposits expected to be lost.
  - **Profit each:** what you get minus what the stock cost.
- The **Best** column shows the price to post at, the same as the price box, and turns red when
  that price loses money. Before, it showed the net sum, so the column said 23c while the box said
  49c.
- The tooltip no longer prices the auction house from old sales (it said 94c while the market was
  at 50c). The median of sales seen is now its own line, **Buyers paid lately**.
- Deposits come back with a sale, so only expired posts are counted as lost. Before, every post
  was charged, which made cheap, fast-selling items look worse than selling to a vendor.
- **Post AH-worthy** and the Best column compare the vendor with the price that would really be
  posted. Before, they used the cheapest seller even when the posting queue would ignore that seller
  as too expensive.

## [1.2.0-beta.7] - 2026-11-12

Changes since beta.6. Includes the updated addon and ForeverFlip Sync helper.

### Fixed

- The **ForeverFlip** tab appears at the auction house without LibAHTab (no Auctionator or
  TradeSkillMaster installed). The tab is built the way LibAHTab builds it; if the client still
  cannot create it, a plain **ForeverFlip** button opens the page and the cause is reported once.

### Changed

- The Ukrainian tester workbook and the in-game checklist were rewritten: a start sheet with setup,
  status legend, progress count and bug reporting; each check split into preparation, numbered
  steps, expected result and importance; installation, tooltips, Buy tab marks, merchant tab and
  saved data checks added; checks that only ran automated tests removed.

## [1.2.0-beta.6] - 2026-11-12

Changes since beta.5. Includes the updated addon and ForeverFlip Sync helper.

### Fixed

- Posting queues use the client's available posting count across bag stacks instead of only the
  first stack. Post AH-worthy and Post all submit all available matching units, respecting keep
  rules and client limits; Post next bought also uses the full available quantity of its stock.

- Sync re-evaluates its sharing mode after delayed GitHub account discovery or a settings change
  during a transfer. Existing saved scans are reconsidered even when their file has not changed.
- The window title icon uses Tk's PNG photo path, without overriding it with the asset kit's
  PNG-compressed ICO frames that Tk 8.6's bitmap reader cannot decode reliably.

## [1.2.0-beta.5] - 2026-11-12

Changes since beta.4. Includes all earlier beta improvements.

### Changed

- **The Sync helper wears the ForeverFlip Sync asset kit.** The window's app icon, row badges,
  header waves, buttons (default, hover, pressed, disabled) and switches are now the kit's images,
  with its colours and spacing, at the density of the screen's scale (100% to 400%). The executable
  and the taskbar show the new app icon. Anything missing from a build is drawn as before.

- The Sync helper's window follows the new design: a light window with the app's icon and the
  overall status in the header, one rounded card of settings rows (game, GitHub, sharing, addon,
  prices) each with its icon, pill switches, the sign-in code shown large, and the activity log
  behind **Show activity**. The window fits the screen and its content.
- ForeverFlip Sync opens a desktop window on Windows, with remembered game selection, manual
  and automatic sync, opt-in sharing and a background worker. Command-line mode remains available.
- Game discovery accepts installation parents, executables and addon folders, checks Forever
  product evidence, consults running clients and installation records, and asks when ambiguous.

### Fixed

- **Buy at and Sells at are prices of one unit.** The deals table showed what all the units cost
  and bring (after the cut and deposits) next to a tooltip giving the price of one unit sold, so a
  deal of 3 units listed at 93 silver each read as "Sells at 2 gold 59" against "sold at 1 gold 55"
  and looked far above the market. **Cost** is now **Buy at** (the average price of one unit) and
  **Sells at** is the price to list one unit at; **Profit** stays the whole deal's.
- **Check all no longer stops behind a selected deal.** Selecting a checked deal held the
  background checks back for two minutes, so Buy would go at once; when the selected deal was the
  one Check all was reading, its own search waited for itself and the check stood still. The
  selected item's search is never held now, and a selection holds the others for 15 seconds.
- The Sync helper now bundles its Python distribution's required TLS policy resource. Frozen
  builds verify TLS and Tk at build time, preventing a missing-file error before HTTPS starts.
- Sync errors name what failed: the missing file, the GitHub answer or the lost connection,
  instead of a bare "[Errno 2] No such file or directory".
- Sync uploads are acknowledged only after successful submission; partial progress is persisted,
  failed uploads can retry, and missing credentials can be refreshed without restarting.
- SavedVariables parsing no longer copies the remaining file for every table key.
- Resale now distinguishes missing sales observations from spending limits. The Sales data
  counter shows items with measured observations, and the empty list shows the current purchase
  budget and per-item limit instead of always asking for two scans.
- A money gain re-evaluates still-cached scan leads locally in small slices. Results remain
  unverified; live checks (including negative results) and items already bought supersede old
  scan rows. An unaffordable first lot is reported as budget-limited.

### Added

- **Addon updates and beta testing in the Sync helper.** The helper looks for new ForeverFlip
  releases at start and every 6 hours and installs them (or only announces them, if automatic
  updates are off). **Beta tester** adds the pre-releases; leaving the beta never downgrades. Each
  download is checked against GitHub's SHA-256 and the TOC version, the previous version is kept as
  a zip backup, and a failed swap puts it back. `--update-addon`, `--beta` and `--no-beta` do the
  same from a console.
- **Sign in with GitHub inside the Sync helper.** The window's button (or `--login`) shows a code
  to enter at github.com/login/device; the GitHub CLI is no longer needed. The sign-in is kept
  encrypted for the Windows user, and **Sign out** (`--logout`) removes it. Sharing scans is
  available only when signed in.
- **Community-history check of shared scans.** A confirmed scan's prices are compared with the
  summaries of the last 3 days: items more than twice or less than half the community's price are
  left out, and a scan mostly out of line is not published ("disputed").

## [1.2.0-beta.4] - 2026-11-12

Changes since beta.3. This is a pre-release; use the current beta checklist before reporting results.

### Fixed

- Single-item checks promote matching batch requests and run before the remaining batch. Gear
  batches pause between versions and resume without discarding their partial results. Requests
  already sent to the server keep their response ownership instead of being cancelled locally
  and sent again.
- Browse pages, full scans, bids, purchases and posts no longer compete with an unresolved
  outgoing trade or search. Automatic scans wait while the player is preparing a purchase.
- Button feedback is painted on the next frame, before background calculations. Purchase and
  post status take precedence over paused batch progress. Local scan/sharing/analytics slices
  shrink while an interactive action is pending.
- Opening Selling no longer searches all bag items. Posting queues prepare missing prices on
  request, after trying ready items first; fresh scan prices are used in the same click.
- Scan recovery keeps its cursor between frames, so unloaded rows at the front cannot starve
  loaded rows at the end. Large browse replies and the unread-row pass are processed in slices.
- Analytics keeps bounded top-50 rankings during its incremental build; medium histories also
  build between frames. Incompatible lot buckets are rejected without repeated pairwise scans,
  and own-unit counts are indexed once per own-auction snapshot.
- A general auction house error no longer discards an awaiting item purchase or claims another
  player bought it. Money, purchase events and matching auction-won messages can still confirm it;
  without confirmation the normal timeout applies. Purchase failure messages no longer guess who
  bought the lot.

### Changed

- Buying and confirming a commodity use the same button. A checked deal remains ready for five
  minutes, and selecting it holds background searches while the player prepares to buy.
- The native auction-house styling, side menu, settings, coin display, merchant tab and scrolling
  lists have been updated. Selling includes actions for gear the character cannot use.
- Full scans keep partial server replies separate from complete scans and preserve pending scans
  across closing/reopening the house. Retry timing respects the account's full-scan window.
- Reposted or merely missing lots no longer count immediately as sales. Sale estimates use
  confirmed observations, older contaminated estimates are cleared once, and FF3 shared histories
  avoid importing the old FF2 sale counts. Buyer invoices use the actual item count.
- Undercuts compares waiting, reposting, buying out and vendoring from measured demand; buyout
  entries use the player's resale price and count down as the requested units are bought.

### Testing and release tooling

- The beta.4 checklist replaces obsolete beta-specific instructions. Previous regression tests
  remain; standalone test entrypoints now include classes added later in their files.
- Release notes select the exact beta changelog section. Packaging and release-note selection
  have automated tests, and generated checklist links point to the release tag.

## [1.2.0] - 2026-11-11

Fixes and features from a study of the WoW Forever auction addons (ForeverForge Auction, auxForever,
AuctionHouse Forever, Auctioneer (Forever), TheWoWDB, Price Scanner Forever, ForeverSell, Forever
Auction Master, Arbitrage, WOW4E AH Trader) and of the Forever branches of TSM and Auctionator.

### Fixed

- **Checked deals stay ready for 5 minutes** instead of 2: checking a page of gear deals takes longer
  than 2 minutes, and the first ones went back to "check again". A lot's buyout never changes, so a
  lot gone meanwhile only makes the purchase fail. Background searches wait 2 minutes for a selected
  deal, as before.
- **Posting needs no price search after a full scan:** for 5 minutes the scan's lots of each item
  stand for a search (items the player has listed are still searched).
- **The merchant's lists update by themselves** once the bags settle after Sell all.
- **A scan the server did not answer no longer keeps the next ones away.** After 5 minutes without an
  answer the next try came a minute later, but the server counts its 15 minutes from every call:
  each early retry started them again (in game: unanswered at 04:08, 04:14 and 04:23, read at
  04:38). The next try now waits 15 minutes and 20 seconds from the unanswered call, and regular
  scans keep the same 20 seconds of margin (a call 15:00 after the last one went unanswered).
- **Full scans no longer read a part of the answer.** The server sends the list in parts; a part
  was taken as the whole once one partial scan had been read, because the next one was measured
  against it (seen: 28 672, 30 720, 73 728 of about 250 000 auctions in a row). Lists are now
  measured against the largest complete scan of the last day, the answer event is ignored for a
  part, and a part waits 60 quiet seconds. A list that stays partial until the end of the wait is
  read for its prices but marked partial: it counts no sales and does not lower the measure.
- **Vendor prices.** WoW Forever's server pays less than the client's item data says for some items
  (a recipe listed at 2s sells for 1s 50c; a wand went from 15s to 1c). What a merchant really paid
  is now read from the buyback list and used first. Until then, deals count the client's price 20%
  lower (Settings → Safety) and mark such vendor deals with a yellow `*`.
- **Gear searches.** The sell search ForeverFlip used for gear is never answered on WoW Forever. Gear
  is now searched with a browse by name and an exact search of each item-key version. An item nobody
  sells is known at once instead of after a timeout.
- **Stuck throttle.** The game can stay "not ready" for good after a message the server never
  answered; the sniper and the checks then stopped until the auction house was closed. After 5
  seconds of "not ready", one message goes through.
- **Full scan wait.** The answer to a full scan can take minutes since launch; ForeverFlip waited 45
  seconds and gave up. It now waits up to 5 minutes and shows the seconds; searches and the sniper
  wait for the answer. A request the server dropped is tried again in 10 seconds.
- **Full scans of other addons** are caught when the call is made, not only by the event Forever does
  not always send.
- **Freezes while another addon browses.** Browse results of other addons are read once, a few hundred
  rows per frame, instead of all rows again on every page.
- **Disenchanting.** Green weapons of item level 21-30 give Greater Magic Essence, not astral. An
  essence is valued at most what its other form allows (three lesser make one greater).
- **Own auctions** are recognised also when the game names the owner `player` or adds the realm; a
  player with the same name on another realm is somebody else (names are not unique on Forever).
- **Bids on gear** are read for every item-key version, also versions with bid-only auctions.
- **Deposits** in crafting and resale estimates come from the game's vendor price, which is what the
  auction house charges on.
- **The neutral auction house** is recognised by the auctioneer first: an Alliance or Horde
  auctioneer always means the faction house, whatever the zone. The bar beside the money display and the window
  title name the open house (Alliance blue, Horde red, neutral gold with its 15% cut), and opening
  another house shows that house's own scan and deals (deals just checked on the other house no
  longer come along).
- **The end of a full scan** no longer stalls the game on a large history: forgetting old items
  and sweeping vanished ones run a slice per frame, and the scan is copied into the saved data on
  logout instead of at once.
- **Deals columns: Name, Qty, Cost, Sells at, Profit, Est./day, Status.** Cost is what buying all
  the units costs; **Sells at** is what selling them brings after the cut and the deposits, from the
  price the market really pays (just below the next seller, at most the usual price and what a
  quarter of the sales seen reached, only as many units as sell in a day); Profit is the difference;
  Est./day is how many sell a day at that price. The headers explain them on hover. The Selling page
  says what buyers paid lately and how many units a day sell at the suggested price.
- **A check stays valid for 2 minutes** (was 45 seconds) before a deal says check again; background
  searches still wait only 45 seconds for a selected deal.
- **Searches of items answered under their exact key** (with an item level) are read under that key:
  they ended as "without an answer" (WoW Forever scrolls). An item whose search gets no answer at all
  is searched by name the next time, like gear.
- **Posting says what really happened:** "Posting..." until the game confirms the auction, a post
  the server throws away or never confirms is reported, and a search in flight steps aside for the
  post. The Selling page reads the prices of the posting queues ahead, so the first press posts.
- **Selling is more compact:** the rule fields moved into a panel opened with **Rule...**, Check
  price is a small refresh button beside the price, and the list shows 12 rows. Check all is
  narrower.
- **Full scans are read whole again:** the server sends the list in parts with pauses between
  them, and a scan was read after one quiet second: in game only 1024, 2048 or 24576 of 300 000
  auctions, so most deals were missing. The list must now stay unchanged for 5 seconds, and a list
  far smaller than the last full scan waits longer.
- **Bag items stay on Selling while a full scan is awaited** (the game then says no item can be
  posted).
- **The menu is the auction house's:** the Buy tab's own category buttons are copied at run time
  (their textures, from the fields WoW Forever's list keeps them in), the side panel is as narrow as
  its list, and the pages of an entry open under it, indented, like the subcategories of Weapons;
  the row of tabs above the page is gone. `/ff look` prints what the native buttons are made of.
- **New look:** money is shown with gold, silver and copper coins everywhere (price fields keep
  `1g 20s 5c`), table rows use the normal font, the tabs above a page share its width (they ran past
  its edge), and the top buttons sit a little further left. Money shows its two largest coins (gold
  and silver, or silver and copper), so it fits the columns. The side menu is larger. At a
  merchant, the merchant's own item pages are hidden while the ForeverFlip tab is open (they showed
  through it). The side panel is narrower, and its entries are dark plates with a thin border
  (gold when selected). Item names in the tables have no brackets, and Shift-click puts an item's
  link into the chat line.
- **Merchant buy list redrawn:** each item shows its icon, its name in its quality colour, the price
  here and on the auction house, the profit each and the sales a day, with Buy N and the cost of the
  purchase on the right. More offers than its four rows scroll with the mouse wheel; the title
  counts them.
- **Gear I can't use:** a button at the merchant sells the equipment your class can never use, bound
  or not (unbound pieces only when the auction house would not pay more).
- **Auto duration is careful:** it counts the other sellers' units ahead of yours, keeps three
  times the expected time to sell (2 hours only for a sale expected within 40 minutes, 8 hours
  within 2.7 hours), takes 24 hours when the sales data is old or thin, and uses your own sales of
  the item once 3 were sold. Before, every sale of the market counted as yours and lots expired.
- **A slow purchase is not reported as failed too early:** an item purchase waits 30 seconds for
  its money to leave the wallet (it was 10, and in game the money left later, after "did not go
  through"); after that the wallet is still watched 3 minutes and a late purchase is booked then.
- **Buy is enabled for every ready deal:** the background rests as long as the selected deal is
  ready (it rested only 45 seconds, so a ready deal's Buy turned grey). When a search is still
  answered at the click, the status says so and the background rests 5 seconds for the next click.
- **A purchase or a post goes out only on a free way to the server:** Buy is enabled while no search
  waits for its answer and the server is ready (the background rests while a checked deal is
  selected). A purchase sent behind an unanswered search never left the game (no money spent, "no
  answer" after 30 seconds). An item purchase whose price has not left the wallet after 10 seconds
  is reported as not gone through, and the deal is checked again.
- **Items whose plain search gets no answer** (recipes, WoW Forever scrolls) are searched again by
  name at once, in the same check.
- **Buying and posting go through at once:** the sniper and the automatic checks wait while the
  Selling page is open or a freshly checked deal is selected, so the server is free for the click
  (with the sniper on, posts were refused as busy and purchases thrown away). An item purchase is
  confirmed by its price leaving the wallet: the purchase event does not always come on WoW Forever,
  and the chat line "You won an auction" is hidden from addons on newer clients, so purchases waited
  30 seconds. A purchase the server throws away is said at once.
- **Selling text** is smaller and the market line is one line, so it no longer runs into the price
  row.
- **Merchant: a ForeverFlip tab and Sell to vendor.** One button on the Merchant tab sells everything
  a merchant pays the most for (Best = Vendor on Selling, and vendor-deal stock), except hidden
  items, items with a keep rule and resale stock. The ForeverFlip tab beside Merchant and Buyback
  lists it, with Sell all, and the items to buy here for the auction house (the side panel is gone).
- **Buying at a merchant** goes one stack per purchase and only as much as the bags hold: buying
  several items that do not stack (throwing weapons) ended in "Internal Bag Error".
- **Vendor deals are back:** the vendor-price safety margin is 0% by default (it was 20%, and the
  saved 20% is reset once). Every merchant price checked in game matched the client's, and the
  margin left 1 of 74 items listed below their vendor price.
- **Latency audit fixes:**
  - a single check (a click) goes before a running Check all and takes the place of a background
    search in flight; searches wait for a full scan only while it waits for its answer;
  - a price offer nobody confirms ends after a minute; a request the game refuses ends after three
    tries and does not count against the 100 searches a minute; a sniper candidate whose search could
    not start stays in the list; the full scan can release a stuck throttle itself;
  - selecting another deal drops the price offer of the previous one, and Buy next confirms the deal
    it shows; the status line follows a purchase (asking for the price, confirm, buying);
  - Selling: the selected item follows its bag slot (also when scrolled out of view), a filled-in
    price follows a new check while a typed one is kept, nothing is filled in while you type, Post
    is enabled as soon as a price is typed, a second post waits for the first, an auction is not
    cancelled twice;
  - answers that come after the auction house closed check nothing; a repeated answer does not use
    up a page; a bid check without an answer does not read old results; an auction house error ends
    only a purchase sent a moment ago; item data is not asked for twice in a row;
  - mail the game keeps refusing stops the mail job instead of looping; an error in one part of the
    frame update no longer stops the others; the window redraws every second (timers, messages);
  - the bags are read once per frame (a Selling refresh read them six times or more).
  - a scan shared by another player is decoded and merged a slice per frame (20 000 items took
    over 100 ms in one go when it arrived); Analytics works out a large history a slice per frame
    and shows the previous lists meanwhile.
- **Faster buying:** after a purchase the deal is worked out from the lots already read, so the next
  lot is bought on the next click without a new search; a click on Buy no longer waits for (or is
  disabled by) a search in flight. Before, every purchase searched the item again, and the Buy
  button of every other deal stayed off until that search ended.
- **Sell vendor deals never sells at a loss:** units of a vendor deal bought while resale stock of
  the item is held join that stock; before, the whole stock turned into a vendor deal and its dearer
  units were sold to a merchant too.
- **Price checks of items with very many lots** take the cheapest lots of the first pages; they no
  longer end as "without an answer" (seen with WoW Forever scrolls listed hundreds of times).
- **Tables scroll with the mouse wheel:** a list longer than its rows (Selling, Bids, Crafting,
  Shopping list, Analytics) showed only its first rows; the first header shows which are on screen.
- **Check all tries unanswered searches again** by itself, says `(N without an answer)` instead of
  "failed" and names those items in the chat; items a fresh full scan did not see are not searched.
- **The summary no longer repeats the auction house**; it is named in the bottom bar.
- **A full scan survives closing the auction house and `/reload`:** the request is remembered
  and the wait goes on when the house opens again (before, the answer was ignored while the
  15-minute pause still ran). While waiting, the status shows how many auctions the server has sent
  (0 = no answer yet); the timeout says whether nothing came or the list kept changing, and
  `/ff diag` lists how the last requests ended.
- **Post all, Post AH-worthy and Post next bought** read the prices of the whole queue on the first
  click, so each next click posts a lot (before, most clicks only read one price).
- **Chat text the client hides from addons** (secret values) no longer causes an error
  (`Trade.lua:200`) or touches the chat.
- **An expired auction can be posted again at once:** its listing stops counting the units as on
  sale when the "Auction expired" (or "Auction cancelled") mail comes, so Post next bought offers the
  item again; a cancel made by ForeverFlip is not taken off twice when its mail arrives.
- **Full bags at the mailbox:** an auction mail with an item is booked when the item is really
  taken, not again on the next visit.
- **A browse sent just before a gear check** (the game's Buy tab, another addon) can no longer be
  taken for the check's answer and report that nobody sells the item.
- **Sales from a full scan:** items whose rows could not be read in time, and scans far smaller than
  the house's last one (a partial answer), no longer count their missing lots as sold.
- **A late scan event** for the scan just read no longer starts a second reading and a new cooldown;
  a request that failed with an error does not use up the cooldown.
- **A sale is booked once** when both the auction list and the invoice mail report it.
- **Purchases outside ForeverFlip** (the game's Buy tab, another addon) are booked from their buyer
  invoice mail as stock bought elsewhere; **sales to a merchant by hand** are booked from the buyback
  list. Before, only what ForeverFlip itself bought and sold was tracked.
- **Item tooltips** were rewritten: they name the auction house of their prices, say when sales are
  not measured yet, show your stock and your auctions on sale, and the vendor price, the auction
  house after the cut and deposits, and disenchanting side by side. The deposit of commodities is
  the per-unit share of a stack, and the tries come from your own sale rate: cheap stackable goods
  no longer look like a loss on the auction house.
- **The Sell page lists every sellable bag item:** items the auction house has not seen yet get
  their kind from the item itself (as the game's Sell window does), and the reagent bag is read.
  `/ff bags` tells why an item is left out.
- **Gear checks** read up to three more pages of a version with many listings; a search of one gear
  version in the game's Buy tab is no longer taken as a full check of the deal.

### Added

- **Buying is one button.** Gear and items are bought in one click; a commodity in two, as the
  game wants: the first asks the price of the whole quantity, and the same button then shows
  "Confirm" and the total. A selected checked deal, or a Buy click that found the way busy, holds
  Check all and the next steps of gear searches back, so the purchase goes within a second.
- **Sales no longer count reposts.** A lot that vanished while a new lot of the same price and
  count appeared was posted again, not sold (in game: one seller's 65-80 silver bracers read as
  sales while the item sold at 3-4 silver, and Sells at came out ten times too high). The resale
  cap also stays within three times the median sale.
- **Buy did nothing after Check all.** The server sells gear and items only from the last item
  search, so a lot read before other items were searched was dropped without an answer. Buy now
  reads such a lot again first and asks for one more click.
- **Buy out (Undercuts) resells.** Units bought out against an undercut are resold at your price,
  not kept for own use; the shopping list counts them down ("N left to buy, one auction per click").
- **No resale at prices nobody paid.** An item watched for an hour or more without one confirmed sale
  is no resale deal: the prices others ask are not a price to resell at (in game, gear bought at 27
  silver to resell at 94 silver, all of it expired). One or two confirmed sales already cap the
  resale price.
- **Sales measured with reposts are dropped once.** Sold units, the flow and the daily sold counts
  saved before are cleared at login and measured again; prices stay. Shared scans are FF3 now: the
  sales of FF2 texts (older versions) are not read, their prices are.
- **Sale invoices booked no sale.** The count of an invoice was read from the wrong value (the minute
  of delivery, nearly always 0): sold stock stayed open, statistics missed the profit and the sale
  rates counted only failures, which lowered the trust of items that did sell. The count is read
  right (or from the subject's "(5)"), and invoices saved before are booked once at login.
- **A vanished lot is a sale only once the next scan confirms it.** Until then it is a suspect: if
  the same price and count comes back as a new lot, it was cancelled and posted again. An item gone
  from the house altogether confirms its suspects; a lot that got smaller is a sale at once (an
  auction is cancelled only whole). Every sales figure uses confirmed sales only: sold per day,
  sale prices, the daily history, shared scans, and the flow model when the lots cover the item.
- **Anti-undercut (Selling → Undercuts).** For every auction of yours another seller undercut, each
  way out is priced in expected money from the item's measured sales (Poisson chances of selling in
  the time left or the new duration): wait, undercut (cancel and post one step below), buy out the
  cheaper units (through the shopping list) and sell everything at your price, or a merchant. The
  best is advised, every option has its button, Answer next acts on the next one where acting
  pays, and price wars (three answers in a day) are marked. A full scan that names the owners
  checks your auctions without searches and the chat tells how many are worth answering.
- **Every scan is shared, not only the last one.** In game, Sharing sends the price history: per item
  the daily records of the last 7 days (cheapest and usual price, units listed, units seen sold),
  which hold every full scan of those days, with the last scan's prices (format FF2; FF1 texts and
  the community data are still read). Received days fill the history and the sales data. For the
  Sync helper, up to 8 full scans are kept until it has uploaded them (it tells the game which, in
  the ForeverFlip_Shared addon), instead of the last 2.
- **Settings pages in the side menu** (General, Key bindings, Sharing, Safety), each laid out in
  sections with headings.

- **Selling → My items: vendor or auction house.** A **Best** column tells, for each item, whether a
  merchant pays at least what the auction house leaves after the cut and deposits, or the auction
  house pays more; **Post AH-worthy** posts only the latter, next to **Post all**.
- **Check all** (was Check all statuses) works on every page with a list: also the Shopping list
  (shopping deals are found), Bids and Crafting (every material and product). Prices of a fresh
  check are used by the page for 5 minutes: the Best column, the recipe profits.
- **Realm channel sharing:** full scans are shared with every ForeverFlip user of the realm over a
  hidden chat channel. A player who logs in asks who has a newer scan, one player answers, everyone
  behind keeps it. Shared prices more than 10 times off the known usual price are left out (also for
  guild and group scans).
- **Learning from your own disenchants:** after 15 disenchants of an item band, their results replace
  the Classic table for it.
- **Safety tab** in Settings: the vendor price margin, a spending limit per auction house visit, cheap
  units of a vendor deal left for other buyers, and what was learned.
- **Buy the next best deal** key binding: each press selects and checks the best deal you can afford,
  buys it, and confirms a commodity price.
- **Tooltip advice:** sell to a vendor, disenchant, or post on the auction house (after the cut and
  three deposits).
- **Hardcore realms** keep their own prices.
- **Shop materials** counts what the bags and the bank already hold.
- A window asks before going on when the game handed ForeverFlip no saved data at login.

### Changed

- **Six menu entries** instead of thirteen: Deals (All, To vendor, Resale, From the list, Bids),
  Selling (My items, My auctions), Shopping list, Crafting, Analytics (Overview, By item, Journal
  and profit) and Settings. Pages of an entry are tabs above the page; each entry opens the tab used
  last. The summary of the scan and the sniper below the menu has room for one figure per line.
- Settings has a fourth tab, **Safety**.

## [1.1.0] - 2026-11-11

Features found in other auction addons (TSM, Auctionator, Point Blank Sniper, AnS, Journalator,
auxForever, AuctionMin) and adapted to WoW Forever, community scans, and fixes from in-game testing.

### Added

**Finding deals**

- **Fast sniper.** Browse rounds read the lowest price of every item on the auction house in seconds.
  - Between rounds, the hot items and the shopping list are read in batches of 100 keys.
  - Items whose lowest price may hold a deal are checked with an exact search before they can be
    bought.
  - If the game does not offer browse queries, the old per-item sniper is used.
  - Its figures are in the summary on the left.
- **Sales tracked lot by lot.** Full scans are compared auction by auction:
  - partial purchases count as sales;
  - vanished lots count only if they could not have expired and no cheaper lot survived.

  This gives the median price of real sales ("sells at") and a 75% cap for resale exits.
- **14 days of history** per item: usual price, cheapest price, units listed and sold. Right-click an
  item in any table to open its history chart.
- **Shopping list:** items with the most you pay for one. The scan, the sniper and your own searches
  turn cheaper lots into Shopping deals.
- **Ignored items:** an Ignore item button on deals. Ignored items never become deals.
- **Disenchant deals** for characters who know Disenchant, from the Classic disenchanting table and
  the usual material prices.
- **Bids:** auctions ending within 30 minutes whose next bid is well below the item's worth.
  - Check reads the auction.
  - Place bid bids with a click.
  - Won auctions become stock and outbid mail closes the bid.
- **Crafting page:** recipes are read when a profession window opens. Each is priced with the
  cheaper of auction and merchant prices for materials, and the product's auction value or vendor
  price. Shop materials puts one day of crafts on the shopping list.
- **Learning from your own searches:** item searches in the game's Buy tab check the item's deal at
  once, and browse results feed the sniper and today's lowest prices.
- **Marks in the game's Buy tab:** a green stripe on rows priced low enough to hold a deal.
  - Rows are marked in the list of items, in the auctions of one item and in the price tiers of a
    commodity.
  - The marks are refreshed while you scroll.
  - Item tooltips show the current deal.

**Selling**

- **Posting rules.**
  - Settings: undercut by a percent, a minimum and a maximum as a percent of the usual price, and
    hold-or-post below the minimum.
  - Per item: minimum, maximum and units to keep in the bags.
- **Post all** posts every sellable bag item, not only purchases.
- **Hide** on the Sell page keeps items you want out of the list for sale and out of the posting
  queues. A **Hidden** view lists them, and **Return to sale** brings them back.
- **Items nobody sells.** Recipes and rare drops get a suggested price, in this order:
  1. your last post of the item;
  2. auxForever's price;
  3. your cost + 25%;
  4. 1.5 × the vendor price.

  The last two are marked as guesses, and the posting queues skip them.
- **Cancel undercut** cancels your undercut auctions one click at a time, but only those whose
  repost still reaches the item's floor.
- **Only yours:** My auctions marks items nobody else sells from the last full scan, without a
  search; a check the server did not answer shows **no answer**.
- **Automatic duration:** 2, 8 or 24 hours, chosen by how fast the item sells.
- **Fresh quotes:** a commodity quote about to expire is asked again instead of confirmed.
- **Deposits from the game:** commodities use `CalculateCommodityDeposit`; items use the deposit
  learned from their last post.

**Accounting, analytics and sharing**

- **Accounting from auction mail.**
  - Seller invoices book sales with the exact amount, including sales of items posted outside
    ForeverFlip.
  - Expired and cancelled mails count as failed posts. The resulting sale rate per item (Statistics:
    Sell %) lowers the trust in items that keep coming back unsold.
  - The game's own mailbox buttons are hooked too.
- **Neutral auction houses** (Booty Bay, Gadgetzan, Everlook) have their own price history and a
  15% cut, recognised by the zone in any client language. The cut of each house is learned from
  invoices.
- **Shared scans in game:** send your last full scan to the guild, the group or one player, every
  scan to the guild automatically, or as text to export and import.
  - Received scans of your realm add days to the price history and fill the weekly pattern.
  - They also give a fresh usual price when your own scan is older.
- **Community scans through GitHub.**
  - With **Settings → Sharing → Keep my full scans for the ForeverFlip Sync helper**, full scans are
    kept auction by auction (`ForeverFlipRaw`).
  - The **ForeverFlip Sync** helper (`sync/`) shares them unchanged with
    [ForeverFlip-Data](https://github.com/ErorNya/ForeverFlip-Data), where they are archived by
    day, and downloads the community summaries of your realms into the **ForeverFlip_Shared** addon.
  - Any GitHub account at least 7 days old can upload: the helper puts the scan into a secret gist and
    opens an upload issue that the data repository processes and closes.
  - Every kept scan is sealed with a checksum of its lines. The helper checks a scan before sending
    and the data repository checks it again, so a scan edited afterwards is refused.
  - A scan reaches the summaries only after a scan of another player confirms it, and only with the
    items whose prices agree.
  - See [docs/community.md](docs/community.md).
- **Gold of all characters** of the realm and stock at cost on the Analytics page.
- **CSV export** of the journal (`/ff export` or Export CSV on the Journal page).
- **ForeverFlipAPI** for other addons (`GetPrice`, `GetDeal`). auxForever prices are used as a
  fallback for unseen materials.

**Comfort**

- **Sorting:** every table sorts by any column, both ways.
- **Key bindings:** Buy/Confirm, Post next (then Post all), Cancel undercut, Full scan. Set them on
  Settings → Key bindings or in the game's Key Bindings window.
- **Presets:** Careful, Balanced, Aggressive.
- **Settings** in three tabs: General, Key bindings, Sharing.

### Changed

- Statistics by item has fewer, narrower columns so names fit.
  - `-` stands for "nothing yet".
  - Days to sell are shown only for units bought through ForeverFlip.
  - Stale stock is red.
- The price change on the Analytics page compares with the previous five days of the 14 kept.
- New README layout with a hero image, badges and a questions-and-answers section.
- CI uses current versions of the GitHub actions and a pinned StyLua binary. A release also builds
  `ForeverFlipSync.exe`.

### Fixed

- Ukrainian texts showed boxes in place of symbols the game's Cyrillic font lacks; column headers,
  statuses and buttons were cut off or overlapped in Ukrainian.
- The price box of the Sell page kept the last price after posting.

## [1.0.0] - 2026-11-10

First public release.

### Added

- Full auction house scan, read over many frames, with automatic rescans every 15 minutes and reuse
  of scans requested by other addons.
- Vendor deals: lots below the vendor sell price.
- Resale deals with measured demand, the 5% cut, the deposit risk, and caps per deal and per item.
- Live verification of every deal before purchase. Buy is enabled only for a deal checked in the
  last 45 seconds.
- Sniper: re-checks the 150 items most often near a deal between scans.
- Sound, screen and chat alerts for deals that can be bought.
- Buying commodities (quote and confirm) and items or gear (one auction per click).
- Sell my items: price suggestions, Post next bought with a break-even floor.
- My auctions: undercut checks, cancelling, automatic booking of sales.
- Check all statuses for deal pages, bags and own auctions.
- Take auction mail at the mailbox.
- Sell vendor deals at a merchant.
- Merchant → auction house offers.
- Per-character accounting: positions at average cost, a journal, item statistics, a trust factor
  from unsold stock, and settling of unknown purchases.
- Analytics: own results over 7 or 30 days, market lists (below usual, sells most, falling,
  rising, cheap now, sell now) and a time-of-week price pattern.
- Price history lines in item tooltips.
- English and Ukrainian interface.
- Slash commands `/ff`, `/ff diag`, `/ff rescan`, `/ff lang`.

[Unreleased]: ../../compare/v4.0.0-beta.2...HEAD
[4.0.0-beta.2]: ../../compare/v4.0.0-beta.1...v4.0.0-beta.2
[4.0.0-beta.1]: ../../compare/v3.9.0...v4.0.0-beta.1
[3.9.0]: ../../compare/v3.9.0-beta.4...v3.9.0
[3.9.0-beta.4]: ../../compare/v3.9.0-beta.3...v3.9.0-beta.4
[3.9.0-beta.3]: ../../compare/v3.9.0-beta.2...v3.9.0-beta.3
[3.9.0-beta.2]: ../../compare/v3.9.0-beta.1...v3.9.0-beta.2
[3.9.0-beta.1]: ../../compare/v3.8.0...v3.9.0-beta.1
[3.8.0]: ../../compare/v3.8.0-beta.2...v3.8.0
[3.8.0-beta.2]: ../../compare/v3.8.0-beta.1...v3.8.0-beta.2
[3.8.0-beta.1]: ../../compare/v3.7.0...v3.8.0-beta.1
[3.7.0]: ../../compare/v3.7.0-beta.3...v3.7.0
[3.7.0-beta.3]: ../../compare/v3.7.0-beta.2...v3.7.0-beta.3
[3.7.0-beta.2]: ../../compare/v3.7.0-beta.1...v3.7.0-beta.2
[3.7.0-beta.1]: ../../compare/v3.6.0...v3.7.0-beta.1
[3.6.0]: ../../compare/v3.6.0-beta.4...v3.6.0
[3.6.0-beta.4]: ../../compare/v3.6.0-beta.3...v3.6.0-beta.4
[3.6.0-beta.3]: ../../compare/v3.6.0-beta.2...v3.6.0-beta.3
[3.6.0-beta.2]: ../../compare/v3.6.0-beta.1...v3.6.0-beta.2
[3.6.0-beta.1]: ../../compare/v3.5.0-beta.1...v3.6.0-beta.1
[3.5.0-beta.1]: ../../compare/v3.4.0...v3.5.0-beta.1
[3.4.0]: ../../compare/v3.3.0...v3.4.0
[3.3.0]: ../../compare/13eb83b453...v3.3.0
[3.2.0]: ../../compare/49e522cffe...13eb83b453
[3.1.0]: ../../compare/8ee4dc9200...49e522cffe
[3.0.0]: ../../compare/f61302a382...8ee4dc9200
[2.3.0-beta.1]: ../../compare/6cdd1b650f...f61302a382
[2.2.0-beta.2]: ../../compare/10f1983394...6cdd1b650f
[2.2.0-beta.1]: ../../compare/b51497f9ad...10f1983394
[2.1.0-beta.2]: ../../compare/35f67cc71b...b51497f9ad
[2.1.0-beta.1]: ../../compare/1d7b39a8ef...35f67cc71b
[1.2.0-beta.6]: ../../compare/d05ade9f6d...00647f2790
[1.2.0-beta.5]: ../../compare/318997a01c...d05ade9f6d
[1.2.0-beta.4]: ../../compare/a4a9e06781...318997a01c
[1.2.0]: ../../compare/v1.1.0...3f5ecb777f
[1.1.0]: ../../releases/tag/v1.1.0
[1.0.0]: ../../releases/tag/v1.0.0
