# Architecture

This document is for developers. It describes the modules, how they talk to each other, and the
rules that keep the addon testable.

## Repository layout

```
ForeverFlip/            the addon, exactly as it is installed in Interface/AddOns
  ForeverFlip.toc       metadata and load order
  Bindings.xml          key bindings (loaded by the game automatically)
  Core/                 the base: Util, Compat, Log, Data, Raw, Report, and Core (the wiring, loaded last)
  Data/                 generated game tables and hand-written welcome notes in Changes.lua
  Locale/               Locale.lua, the Ukrainian translation
  Modules/              the maths and the services: Market, AH, Scan, Deals, Trade, ...
  UI/                   the window, its pages and the tooltip
  Media/                pictures and fonts (tools/make_kit.py and tools/icons/render.mjs write them);
                        a white picture carries its shape in the alpha channel, the addon tints it
tests/                  automated tests (Python + lupa running Lua 5.1)
  mock.lua              simulated WoW client and WoW Forever auction house
  test_*.py             test suites
tools/                  developer tools (Python)
  devflow.py            local version preparation, commit hooks, installation and publication
  preview_release.py    offline preview of release notes and the bilingual Discord card
  build.py              checks and packages a release archive into dist/ (with LICENSE, README, CHANGELOG)
  release_notes.py      the release notes of one version, from CHANGELOG.md (used by CI)
  catalog_stage.py      prepares the zip for CurseForge, Wago and WoWInterface (used by CI)
  promo.py              release post drafts and download numbers
  savedata.py           copies and restores the game's saved data
  check_savedata.py     holds your real saved data to rules and time budgets (reads only)
  backtest.py           replays the buying strategies on saved full scans
  calibrate.py          compares the sales estimates with TradeSkillMaster's region data
  make_static.py        generates ForeverFlip/Data/*.lua (never edit those by hand)
  make_levelling.py     writes Data/Levellers.lua from the recipe book; make_static.py runs it
  make_icon.py          draws ForeverFlip/Media/Logo.tga
  probe_official.py     tries Blizzard's web API for official auction data
.githooks/              the git hooks that call tools/devflow.py (git config core.hooksPath .githooks)
docs/                   documentation
.github/                CI, release workflow, issue and PR templates, README images (assets/)
```

## Modules and load order

The TOC loads the files in this order (it writes their folders with the game's `\`,
for example `Core\Util.lua`). Every module adds a table to the global `ForeverFlip`
namespace, here written as `F`.

| File | Namespace | Responsibility |
|---|---|---|
| `Util.lua` | `F.Util` | Creates `ForeverFlip`, `F.version`, item keys, legal price steps, money formatting and parsing, safe `itemInfo`. |
| `Compat.lua` | `F.Compat` | **Client capabilities:** `caps` (fullScan, commodities, replicateCooldown, spellBook, item, container, tradeSkill, merchantFrame, addonMessages; read live) and the wrappers whose calls differ between clients (spells, item info, item count and icon, bags and the bag and bank numbers of the client, merchant items). The documented `C_*` function first, the bare deprecated global only when its namespace is missing. Never calls `C_AuctionHouse`, only asks whether its functions exist. |
| `Data/*.lua` | `F.Static` | Generated tables: item suffixes, items that never disenchant, what merchants sell, recipes and recipe items, and what Waylaid Crates and Craftsman's Writs ask for (`Orders.lua`, by `tools/make_orders.py`). The places, merchants and ways of Farm are for one game each: such a file returns at once in the other client. |
| `Release38.lua` | `F.Release38` | Reads 0x38 settings, profile keys, sales counters and FF3 rate records. Keeps a profile upgraded from 0x38 readable on rollback. |
| `Locale.lua` | `F.Locale` | English is the code text; Ukrainian translation table; language selection. |
| `Log.lua` | `F.Log` | Messages in the Forever Flip chat tab, and the **trace** (`Log.trace`, `Log.stat`, `Log.action`): searches, checks, slow frames and actions with their times and reasons, kept in `ForeverFlipData.trace` / `traceStats` / `traceSlow` (`/ff trace`, shown in a copy window). It also keeps a processor ledger without DEV mode (`Log.cpuNote`, `Log.frameEnd`: time by frame part and event, the heavy frames and what ran in them; `/ff trace cpu`). DEV mode (`settings.dev`, `/ff dev`) also traces every click, check box, page and event. |
| `Market.lua` | `F.Market` | **Pure maths:** price histogram, usual price, sales between scans, demand, time-of-week pattern, deposit, cut, break-even, deal evaluation, Sale chance (`saleChance`, `saleBook`, `saleFromScan`) and expected units sold. Calls no game API and no game-facing module: what it needs from them (item kind, vendor price, deposit, sale rate, durations, disenchant value, sales added up from the packed days, clock) comes through `M.env`, which `Core` sets with `M.use` (`Engine.wireMarket`). Unwired, it answers with defaults. |
| `Rules.lua` | `F.Rules` | The numbers of Settings: each field's unit, range, hint and how a typed text is read and shown, applying a profile in one step, the seven strategies of All, the checks of a deal and which of them are exclusive (`Rules.EXCLUSIVE`; their starting values are `Market.CHECKS`), and the settings package (`Rules.export`, `Rules.import`), which checks every line and never runs text. Calls no game API. |
| `Data.lua` | `F.Data` | SavedVariables layout, ordered migrations in `Data.open`, positions, journal and item statistics. At logout `D.fitSave` rounds history estimates while counting Lua constants. |
| `History.lua` | `F.Data` | The price history as it is held and saved: daily records packed into strings, cold, warm and frozen fields, a house's saved chunks, and the census of them. Loads after `Data.lua`. A file may hold 200 locals; `tests/test_local_limit.py` asks for a split before that. |
| `Shopping.lua` | `F.Shopping` | Shopping list, ignored items, shopping deals. Looks an item up by link, ID or name, the last through an auction house search. Check my list (`S.checkList`) is a lookup of the same queue, so whatever waits for one waits for it. |
| `AH.lua` | `F.AH` | **The only file that calls the auction house API** (`C_AuctionHouse`: full scan, browse and key queries, exact searches, buying, bidding, posting, deposits, own auctions; bags; item data). It also notes every auction house request, whoever sent it (`AH.hookRequests`, secure hooks), so a refused full scan can be told from a request of another add-on. Everything else goes through it. |
| `Scan.lua` | `F.Scan` | Full scan job: request, paced reading, grouping, lot sequences, evaluation, sales tracking, history update, save and restore, hot list. |
| `Deals.lua` | `F.Deals` | The deal list, the exact-search queue, live verification started by player actions or scans, learning from the player's searches, trust factor, alerts. |
| `DealChance.lua` | `F.Deals` | Sale chance and Est./day of an item at a price for every page: own sales, the site's rates, and the estimate from similar items with the reading it needs. |
| `DealBatch.lua` | `F.Deals` | Check all and Check prices with the one price query they begin with. It takes the queue's functions from `Deals.shared`. |
| `Sniper.lua` | `F.Sniper` | Fast sniper: browse rounds, key batches, candidate thresholds and queue. |
| `Trade.lua` | `F.Trade` | Buying (quotes, confirmations, outcomes), the material run, posting with its queue and rules, the way an item is sold, journal summary. The files below add to it and take its helpers from `Trade.shared`. |
| `TradePrice.lua` | `F.Trade` | Prices of the last searches, the floor and the cap of a post, the suggestion of the Sell page and the duration of a post. |
| `TradeOwned.lua` | `F.Trade` | The player's own auctions: the list, the copy Sync reads, undercut checks, cancels and what they cost. |
| `TradeBooks.lua` | `F.Trade` | Invoices, failed posts and merchant sales booked into the journal and the stock, sale rate, repairs of older entries. |
| `TradeFight.lua` | `F.Trade` | The answers to an undercut and the order they are carried out in. |
| `TradeVendor.lua` | `F.Trade` | What to sell to a merchant and the paced sale of it. |
| `TradePrepare.lua` | `F.Trade` | The ways to sell the bags, priced a few items a frame before Plan or My items is drawn. `T.prepared` holds them for that one redraw; a click never reads them. |
| `Mail.lua` | `F.Mail` | Paced looting of auction house mail; reading every auction mail once for the books; filling the letter the player writes with stock to sell (`Mail.attach`, never sends). |
| `Analytics.lua` | `F.Analytics` | Own results, market lists (cached per scan), realm gold and stock, CSV export. |
| `Season.lua` | `F.Season` | 25 December to 4 January: the dates, the Winter Veil goods and when they stop being a resale, the greeting, the figures of the 2026 card. |
| `Merchant.lua` | `F.Merchant` | What the shopping list wants from a merchant, merchant → auction house offers (one list for the merchant window and the card of a run), buying from a merchant, items bought back, what merchants really pay (buyback list). |
| `Disenchant.lua` | `F.Disenchant` | Disenchanting table, own disenchant results, material value (essence forms), disenchant deals. Essences that pay to turn into their other form (`DE.conversions`), and the journal entry once they are turned. |
| `CraftRanks.lua` | `F.CraftRanks` | Quality ranks of Retail crafts: asks the game about each choice of materials, finds the cheapest mix for a rank, keeps the player's choice. |
| `Crafting.lua` | `F.Crafting` | Recipes from profession windows, merchant prices, recipe profits, materials to the shopping list. |
| `Levelling.lua` | `F.Levelling` | The profession levelling plan: which recipes to craft from the current skill to a target, ranks, what to learn and buy. Also trainers' prices, the recipes worth learning now, and who levels on a material (`P.users`, `P.materials`). |
| `Bids.lua` | `F.Bids` | Bid candidates, checks, placing bids, won and outbid bids. |
| `Share.lua` | `F.Share` | Shared scans: snapshot, text form, addon messages, the realm channel (ask / have / request), receiving and merging. |
| `ShareSections.lua` | `F.Share` | The binary form of a scan between two clients with 0x38 (FF5): writing and reading a section, a slice at a time. Sends nothing and merges nothing. |
| `ShareCheck.lua` | `F.Share` | `/ff client`: whispers from the player to the player through the queue of `Share.lua`, and what came back of them. |
| `Advisor.lua` | `F.Advisor` | What to do next: the plan (gold a minute), turnover of deals, the stock review (sell now / wait / hold), the sniper's catch (`sniperStats`), prices that learn from sell-through, other houses of the realm, rivals named by price checks, every character's stock, limited merchants, the craft queue, the login report. Calls no game API but `Compat`'s. |
| `FarmRoute.lua` | `F.FarmRoute` | **Pure maths:** the text form of places, stops out of places, the loop and the part of it that fits a time. `tools/make_places.py` runs the same file before a release. |
| `Farm.lua` | `F.Farm` | What enters the bags and where it came from, runs (one under way, up to five set aside, each of one character: `Farm.mine`) and visits to dungeons, own rates, what loot is worth, and which sales belong to which run. `Farm.examples` reads zone hints from `Static.places.activities`. These item IDs stay out of personal history, income and sharing. |
| `FarmTrip.lua` | `F.FarmTrip` | The places of a zone (bundled, own, shared), including the south-to-north lists written by `tools/make_places.py` for both clients, the loop or the player's own route over several zones, the route through everything in one zone (`T.through`), the next stop, merchants on the way, flights, mailboxes and the seconds to a place. Also when a stop counts as empty (`T.LOOK`, `T.SEARCH`), how many usually are (`T.odds`) and what a change of layer does (`T.onLayer`). |
| `FarmWalk.lua` | `F.FarmWalk` | The way on foot to a goal on WoW Forever, from `Data/WalkForever.lua`: first over blocks of 8 x 8 squares, then over the squares and floors in them, in slices of 3 ms (`W.work`). `W.lead` gives the next corner, the yards left and the next climb, cave, ship, lift or portal. Without the data, as on Retail, `FarmTrip` keeps the straight line. |
| `FarmStock.lua` | `F.FarmStock` | Merchant stock by market, NPC and item, and the merchants met, with the side of the character who met them. Only explicit returns contribute to the session median. A listed estimate starts at the first empty observation. `K.judge` is the only rule for whether a good of a merchant pays and how many make a day, `K.held` and `K.amount` say how many to buy: the merchant window (`Merchant.offers`), the Vendors page and trips (`K.offer`, one merchant for each good) and the map (`K.at`, every good of one merchant) all ask them, so none names what another leaves out. `K.learn` keeps every good of a window that the bundled list does not vouch for, also one that does not pay yet. |
| `FarmAddons.lua` | `F.FarmAddons` | Places and merchants of GatherMate2, GatherLite and Questie, read while they are installed, in slices, from 10 seconds after login. Keeps only what the bundled list lacks, in memory alone. Two digits encode the material index in each seven-character record. An addon that raises an error is left alone for the session. |
| `FarmShare.lua` | `F.FarmShare` | The in-game channel counts overlapping goals and reports shelves. Sync reads `farm.out`, where the time by zone is counted by the weeks and hours of UTC, because one file serves every time zone. Its separate `farmRates` opt-in adds completed UTC week totals from `yields`. FFM1 sample lines are optional and never feed back into those totals. |
| `FarmPlan.lua` | `F.FarmPlan` | What pays now in the player's time: the rows of the pages, the trip and the zones, worked out in slices (`P.work`). `E.update` calls `P.prepare` before the page is opened, and while a page waits for its first list (`P.waited`) each frame gives it at least `P.SLICE` ms, also during a scan or a fight. Prices of another house are never shown. `P.stands` has everything each asked merchant has, `P.round` the merchants a round needs when a good is bought once, `P.errands` what to ask each of them for. |
| `FarmView.lua` | `F.FarmView` | What a page says, once for every look: rows, the sentence, the button, the facts beside the chart. The Map page keeps which map it shows and what another page sent the player there for (`V.at`). |
| `Raw.lua` | `F.Raw` | Full scans auction by auction for the Sync helper; import of community data, a slice a frame at login. |
| `Report.lua` | `F.Report` | The bug report text: versions, house, changed settings, errors, last requests and messages; no character or account name. |
| `Transfer.lua` | `F.Transfer` | Between houses: the trip from the faction's auction house to the neutral one and back (plan within money and bag slots, shopping entries at the buying house, stock held out of the posting queues until the selling house). |
| `DealAll.lua` | `F.DealAll` | What All and the page of each strategy show: the deals and leads with the bids and trips of their own pages, after the switches and limits of Settings, Buying, and how long an answer is kept. The page hands in what it has chosen (`UI.common.allView`). |
| `DealFilter.lua` | `F.DealFilter` | The words and rules typed into the Deals filter (`parse`, `matches`). Sale chance and Est./day are asked last. Calls no game API. |
| `Orders.lua` | `F.Orders` | What a crate's bundles or a writ's item cost, the cheapest first. WoW Forever's item numbers only. |
| `QA.lua` and `QACases.lua` | `F.QA` | Developer commands, the recorder, isolated assertions and a JSON report. `tools/qa_report.py` stages the marked copy and checks an exported report. |
| `Core.lua` | `F.Engine` | Wiring (`wireMarket`), events between services and UI (`emit`/`listen`, the `screen()` reader), event frame, event dispatch, the per-frame update loop, scope and cut, error reporting (login and each auction house visit run every step on its own, so one error stops no other step), key binding actions, `ForeverFlipAPI`, slash commands. |
| `UI.lua` | `F.UI` | The window: widgets (`text`, `button`, `table_`, ...), main frame, menu, page switching, status messages; `UI.shared` holds the locals the page files use. |
| `UITheme.lua` | `F.UI.theme` | The Forever Flip look: palette, fonts, flat buttons, boxes, windows and the side menu, and the recolouring of the game's auction house (textures and fonts only). `UI.skin` falls back to it. |
| `UISkin.lua` | `F.UI` | Hands our own widgets to ElvUI or EllesmereUI when one runs (`UI.skin`). |
| `UIGamepad.lua` | `F.UI` | Controller support: our windows in the game's window list, list scrolling and number boxes with the D-pad. |
| `UIIcons.lua` | `F.UI.ICONS` | The cell of each line icon in `Codex-icons.tga`, written by `tools/icons/render.mjs`. |
| `UIHistory.lua` | `F.UI` | The right click that opens the price history, and the chart Classic draws in it. |
| `UISelection.lua` | `F.UI` | Ranges of rows marked with Shift and their sums, and whose figures a page shows (this character or all). |
| `UIDeals.lua` | `F.UI` | The Deals page, the panel of a deal and what buys it. |
| `UIInsight.lua` | `F.UI` | The price chart of every page with its four facts, and the Modern price history window. |
| `UIShopList.lua` | `F.UI` | The Shopping list page and the plan of an entry. |
| `UIBids.lua` | `F.UI` | The Bids and My bids pages and the plan of a bid. |
| `UIShopping.lua` | `F.UI` | The shopping list's actions and windows (Add item, Review list, plans), and the run that buys materials one by one. |
| `UISelling.lua` | `F.UI` | Sell, My auctions and Undercuts pages. |
| `UIAnalytics.lua` | `F.UI` | Statistics, Analytics and KPI pages. |
| `UISeason.lua` | `F.UI` | The coin's picture in every window of both looks, the header's snowflakes, the minimap button's greeting and the 2026 card. |
| `UICrafting.lua` | `F.UI` | Crafting page. |
| `UILevelling.lua` | `F.UI` | Professions → Levelling page. |
| `UIJournal.lua` | `F.UI` | Journal page, and the question before a purchase leaves the journal in both windows. |
| `UIAdvisor.lua` | `F.UI` | Advisor pages: Plan, Stock review, To learn, Houses, Rivals, Warehouse. |
| `UIFarm.lua` | `F.UI.common.farm` | What the buttons of a Farm page do in every look, the consent to sharing, and the pages of the Modern window. |
| `UIFarmSheet.lua` | `F.UI.common.farm.sheet` | The Farm page in one panel, for Simple and for the small window of Classic 3.5. |
| `UIFarmMap.lua` | `F.UI.common.farmMap` | Dots, lines, clicks, zoom and dragging on the page's map, dots and lines on the world map and the minimap, merchants on the world map, their filter menus, the button on the world map, and the tooltip of a vein. It draws in frames of its own over the game's maps. The one on the world map stands on level 2010: above the explored ground (2002) and the areas of quests, below the game's first pins (2014). |
| `UIFarmRun.lua` | `F.UI.common.farmRun` | The card of a run and the questions it asks. |
| `UISettingsForm.lua` | `F.UI.common.form` | What both windows' Settings pages share: number boxes with their unit and draft, saving all or nothing, profile cards' texts, the package dialogs, the switches' words. |
| `UISettings.lua` | `F.UI` | Settings pages of the Modern window; `ClassicSettings.lua` draws the Classic ones. |
| `UISettingSearch.lua` | `F.UI.common` | The search field of Settings in both windows: it reads the names and explanations off the pages and leads to the row. |
| `UIProfession.lua` | `F.UI.common` | The panel beside the game's profession window, in every look. The chosen recipe comes from the game's `EventRegistry`, so none of that window's own functions are called and nothing in it is written. The place of its profession tabs is read through the widget API, to stand clear of them. |
| `UIScanCard.lua` | `F.UI` | The foot of the side menu: the last scan, the sniper's state, Discord and Sync. |
| `UIPageFoot.lua` | `F.UI` | What stands under a page's table: the foot with totals and pages, and the action bar. |
| `UIDialog.lua` | `F.UI` | The shell of the pop-up windows: header, list panel and the panel of buttons. |
| `UIConfirm.lua` | `F.UI` | The question before something that cannot be taken back. `UI.common.ask` sends it here in Modern and to the game's popup in Classic. |
| `UIMaterials.lua` | `F.UI` | The materials window of Crafting and Levelling. The rules are shared; Modern draws it here, Classic in `ClassicMaterials.lua`. |
| `UIStatus.lua` | `F.UI` | Status line, the scan button's caption, `UI.refresh`, `UI.refreshTimers`, Buy tab marks. |
| `UITab.lua` | `F.UI` | Auction house tab and attach (through the embedded LibAHTab), best-price text, mailbox button, age text. |
| `UIWindow.lua` | `F.UI.win` | The Modern window: header, tabs, scale, position, and the game's auction house frame kept open off screen. |
| `UIBrowseCategories.lua` | `F.UI` | The categories of the Buy page, after the game's own list. |
| `UIHouseBuy.lua` | `F.UI` | The Buy page of the header: search, filter, results and listings. Its live answer (`p.live`) outlives a look at another tab and goes when the window closes (`p.forget`). |
| `UIHouse.lua` | `F.UI` | The Sell and Auctions pages of the header; it opens the page the player chose of the three. |
| `UITooltip.lua` | `F.UI` | Item tooltips and the post price reasons. |
| `UINotice.lua` | `F.UI` | The banner over the game when a deal reaches the player's limits. |
| `UIMail.lua` | `F.UI` | The auction letters beside the mailbox. `F.Mail.list` reads them. |
| `UIMerchant.lua` | `F.UI` | The Forever Flip window at a merchant; the game's frame waits off screen. |
| `UILauncher.lua` | `F.UI` | Add-on compartment and minimap button, the window away from the auction house they open (`UI.openAway`, `UI.win.away`), the launcher, the page in the game's Options, bug report window. |
| `UITransfer.lua` | `F.UI` | The Between houses page. |
| `UIButtonTips.lua` | `F.UI` | The hovers of the buttons that buy and bid. `UI.common.showCard` in `UIPageFoot.lua` draws them. |
| `UISimple.lua` | `F.UI` | Simple mode's window; `Engine.screen` reports it (`simple`) while it is the window in use. |
| `UIWelcome.lua` | `F.UI` | The setup window: a copy of the settings in five steps, written by Apply settings. After an update it shows the notes of `Data/Changes.lua` and, until the player answers, lists what the starting settings (`Data.START`) change. |

`Core.lua` and the UI files load last, because they wire the other modules together. The UI page
files load after `UI.lua` in the order above: each starts with `local S = UI.shared` and takes the
locals it uses from earlier UI files (`local button = S.button`). Every public name stays on `F.UI`.
A new file needs a game restart, not a `/reload`, to be loaded. Until then `filesMissing` in `Core.lua` stops the start and tells the
player to restart. It asks for one name of every file added since the last release, and `tests/test_startup_steps.py` fails when one is not covered.

The game runs an edit box's `OnTextChanged` on a later frame than `SetText`. A page that fills a box uses
`UI.common.put(box, value)`, and the box's handler asks `UI.common.typed(box)` before it treats the text as
the player's. A flag raised around `SetText` is down again when the event comes.

The Classic 3.5 window opens for a profile that has `classicUI`. It loads after the Modern files. `Classic.lua` removes the Modern page copies that
read only shared state and keeps the shared implementations in `UI.common`. Helpers that read Classic's
own tables stay local to Classic. `tests/test_classic_keep.py` fails when a function Classic can still reach uses a
removed name without asking for it first. Both layouts therefore use the same pricing, demand, Sale chance, tooltip and
key-binding rules while keeping their own frame geometry.

What a deal, a sale or a tooltip says is written once, in the Modern file of the page: `UI.dealStateText`, `UI.dealDetail`, `UI.bestLines`,
`UI.common.saleNotes`, `UI.common.priceLines`, `UI.common.tipDemand` and their neighbours. Classic decides where the lines go. A word or a colour that
differs is an `UI.classic and …` in the shared function. `tests/test_classic_rules.py` fails when a Classic file writes a name again that stands
on the `keep` list.

### Layers

1. **Pure:** `Util`, `Locale`, `Market`. No game API, no game-facing module.
2. **Storage:** `Data` (layout, schema version, migrations), `Raw`.
3. **Adapters:** `AH` (auction house) and `Compat` (client capabilities).
4. **Services:** `Scan`, `Deals`, `Sniper`, `Trade`, `Bids`, `Mail`, `Crafting`, `Disenchant`,
   `Merchant`, `Analytics`, `Share`, `Advisor`. They never use `F.UI`: they read what the window shows through
   `F.Engine.screen()` (frame, shown, section, filter, selected, selectedAt, buyHoverKey,
   runOrder) and ask it to act through `F.Engine.emit` (`"select"`, key). `Core` still calls
   `F.UI` as the wiring layer.
5. **UI:** `UI.lua` and the page files.

## Runtime flow

In a [developer build](qa/WOW_RUNTIME_TESTING.md), `/ff qa on` starts an in-memory observer.
The existing event frame reports dispatch time, scan transitions and frame intervals. The sharing queue reports
send outcomes. A frame advances at most one QA case or stress slice. The observer stops on an internal fault.
No new SavedVariables, event registrations, timers or game hooks are needed.

```
ADDON_LOADED ──► Data.open(ForeverFlipData) ─► Locale.apply (UI.noSavedData when nothing was read)
             ─► Engine.hookReplicate ─► AH.hookBrowse/hookRequests ─► Engine.rehome/applyCut
             ─► Mail.hook ─► Merchant.hook ─► Share.register
             ─► Raw.startImport (ForeverFlip_Shared, a slice per frame) ─► Raw.announceUpdate/prune
             ─► Bids.prune ─► UI.tooltips
PLAYER_ENTERING_WORLD ──► Share.join (realm channel, 8 seconds later)
AUCTION_HOUSE_SHOW ──► Engine.detectHouse ─► Engine.applyCut ─► Scan.restore(scope) ─► UI.attach

OnUpdate (every frame, Engine.update)
  UI.refresh         urgent input feedback when requested
  AH.pump            up to 100 item requests per 0.1 s, 4 ms budget, 400 outstanding slots
  AH.ready(peek)     watch the throttle, so a stuck "not ready" is noticed
  Scan.step          poll and prefetch / read and capture / recover / evaluate
  Shopping.step      imports and item lookups
  Deals.step         batch prechecks, timeouts, queued requests and retries already started
  Sniper.step        process browse rows, advance Quick Scan, browse rounds and key batches
  Trade.step         purchase timeouts and own-auction price checks (Trade.stepChecks); ten times a second when none runs
  Mail.step          paced mail looting
  Share.step         delayed realm-channel answers, the next shared-scan message, the scan text and its sections built in slices
  Raw.step           import shared data
  Analytics.step     calculate market lists, which a full scan leaves to the page that shows them (Analytics.opened); before Scan.step
                     while that page is empty (Analytics.awaited)
  UI.prepareRedraw   ways to sell the bags for Plan or My items, 4 ms a frame, while the page stays as it is; any change starts it over
  UI.sortStep        figures for sorting Deals by Sale chance or Est./day, 10 ms a frame, while the rows keep their order
  Advisor.houses     the next Between houses comparison, in slices, while the last one shows; after a full scan its page starts it; only changed items where Share.changesSince can name them
  Data.repack        pack again item records unused for 5 minutes, not in combat
  gc.assist          help the collector during and after a scan, after an import, Check all or house comparison, not in combat;
                     runs before the jobs, which would leave it no time
  Advisor.tick       refresh bag advice when due
  Crafting.learn     scheduled recipe updates
  CraftRanks.step    questions about the ranks of the recipes just read, while the profession window is open (Retail)
  Crafting.settle    Retail crafts whose results came half a second ago
  UI.highlightBrowse marks in the game's Buy tab, twice a second
  UI.refresh         at most 4 times a second for changes, then a pause 20 times as long as the redraw took (E.REDRAW_REST)
  UI.refreshTimers   toolbar and house pages each second while the Modern page is idle
  Engine.wakeAt      redraw at the first status change or after 15 seconds if still idle

Events ──► Engine.handle ──► Scan / Deals / Sniper / Trade / Mail / Share / Crafting / Merchant /
                              Disenchant / UI handlers
  browse results ─► AH.browseAnswer ─► first handler to claim the reply
                    Shopping.onBrowse / Deals.onPreBrowse / Deals.onBrowse
                    otherwise Engine.emit("houseBrowse") and Sniper.onResults
  MERCHANT_SHOW / MERCHANT_UPDATE: Merchant.learnBuyback (what merchants really pay)
  UNIT_SPELLCAST_START / LOOT_OPENED: Disenchant.onCast / onLoot (own disenchant results)
  UNIT_SPELLCAST_SUCCEEDED: Crafting.onCast (books the craft on WoW Forever)
  TRADE_SKILL_ITEM_CRAFTED_RESULT: Crafting.onResult (Retail, what the craft gave)
C_AuctionHouse.ReplicateItems (hooked): Scan.onOtherScan when another addon starts a full scan (starts the wait, and reads the list unless readOtherScans is off)
```

`F.Engine.changed()` marks the UI dirty and raises `E.version`, which drops the caches made from bags,
gold and prices alike. It also raises `E.prices`, unless it is called as `changed(true)` for a change
of the bags, the gold or a cast alone. The recipe rows (`Crafting.kept` for the page, `Crafting.few`
for the recipes of single items) hold on to `E.prices`. A cache that reads the bags or the gold has
to use `E.version`. A chat line that is not about an auction and a single `BAG_UPDATE` raise neither.

`F.Engine.notify(key)` sets the status message, which the
UI translates through `MESSAGES` and `F.Locale`. `F.Engine.emit(event, ...)` takes a snapshot of
the listeners registered with `F.Engine.listen(event, fn)`. They run in registration order.
One that fails is reported and does not keep the event from the others.
Events emitted by a listener wait until that snapshot finishes. The dispatcher clears its
argument and listener buffers on success and on error.

`AH.onItemInfo` routes item data to Scan and Sniper throughout the session. A temporary
listener can hold a record until it returns false, fails, expires or leaves the auction house.
The engine releases pending review and post holds on close. A late creation event can still
settle the original listing. Runtime holds never enter the journal or SavedVariables.

Deals schedules a redraw for the first second after a check, a price or a scan expires.
Each full redraw replaces the previous deadline.

A redraw of Deals goes through every deal of the scan several times, so its loops ask once for what is the same for all of them: the limits (`Deals.limitsNow`), whether any kind is
switched off (`Sniper.skipsKinds`) and, for the reviews, the index of the deals. `Deals.eachRoute` skips the search for other routes of a deal that has one. The Advisor keeps its plan and
its best buys (`Advisor.shownPlan`, `shownBasket`) for 2 seconds while nothing changes, puts in order and names only the five items the hover shows, and does not ask again for
10 seconds (`Advisor.SILENT_KEEP`) about a deal without a Sale chance. `tests/test_page_cost.py` holds the cost of each.

`Compat.readAuctionHours` checks the saved triple for this client on login. A valid triple
needs no game text. When the three auction duration labels are late, each remaining startup
event, including the first auction house visit, can retry once. The fallback stays in memory.
`Compat.auctionHours(index)` and `Trade.DURATION_HOURS` use the same table.
`Compat.maxAuctionHours()` sets `Market.MAX_LISTING_HOURS` for Deals.

A complete scan builds `saleBooks` on demand for candidates. `Scan.trackLots` processes the
sales history once. The book copies the measured sales or the fallback flow and counts units
by price, including lots beyond the 300 tracked for sales. The job publishes these inputs with
`Scan.last`. A later price check can change a deal without overwriting its scan inputs.
A changed profile prices the same scan again (`Scan.scheduleReprice`) and lists items that had no book. `scannedBook` in
`Deals.lua` builds theirs from the lots of that scan in the item's history. The history keeps 300 lots, so the scan makes a book at once
for an item with more. After a scan with unreadable rows no book is added.
Where the site's rate leads, the book keeps it as `quote` (`Deals.freezeSaleRate`) with the item's daily prices in one string
(`quote.history.dz`). `Market.saleFromScan` reads it back. Books saved by 3.9.0-beta.1 and earlier hold the rows as tables, and so does
a book whose days have a field this version does not know.
`Market.setSaleChance` keeps the winning probability and inputs on the deal. `Deals.dealSaleChance`
checks item, house, scan time, price, units bought, units to sell and maximum duration before
reuse. A book without sales falls back to `Deals.saleChanceOf`, kept once `Deals.estimatesDue` is false. Sorting, the `chance>50` filter, the displayed percentage and expected profit share that value.
`Deals.saleChanceOf` takes the price, quantity, queue and duration for other pages. A post records
`saleChance` and `saleHours` for the whole lot. `Analytics.calibration` needs both fields and waits
until the recorded time has elapsed. Only books for saved deals and disenchanting materials survive a reload.
If the file approaches the Lua constant limit, `Data.fitSave` drops those books first. The
saved forecast still applies while its inputs match. A change then needs a new full scan.

`Data.open` calls `Release38.open` before filling defaults, then runs `D.migrate`: `db.schemaVersion` counts the applied
`D.MIGRATIONS`; each runs once, in order, and is idempotent. A fresh file gets the current version;
a file from a newer Forever Flip keeps its data and version, with a warning in the log. The sales
statistics keep their own `D.STATS_VERSION`. A change to the saved layout adds a migration at the
end of the list; never edit or reorder the existing ones.

`Engine.input()` marks a hardware callback for feedback on the next frame and holds new automatic
queries for half a second. It never replays the protected action later. `Engine.workSlice(ms, soft)`
caps local jobs at 2 ms during trades. Input and foreground checks use the job's soft limit
(2 ms by default). Full Scan reads and evaluates for up to 12 ms, or 6 ms during input and foreground checks.
Recovery gets 4 ms and browse processing gets 3 ms. The evaluation packs only the daily rows of each record. Its
sales tables stay open until the deals are shown, then `Scan.step` packs them for up to 6 ms a frame
(`Scan.packing()`). A logout before that packs the rest. Jobs check their time
between work units and use count limits when the profiler is unavailable.
`Engine.paceFrame` sets the shared background budget from the recent frame time: a quarter of
the frame (`Engine.BACKGROUND_SHARE`), so 1.6 ms at 160 FPS and 4.2 ms at 60. While a full scan is
read at the auction house the share is 0.6 (`Engine.SCAN_SHARE`). While the houses are compared or the market lists worked out for a page that has no rows yet
(`Advisor.housesJob.waited`, `Analytics.awaited`), it is 1.5 (`Engine.WAITED_SHARE`). That job also runs before the scan's step, which would leave it no time. In combat the budget is at most
2 ms. An import of prices gets a tenth (`Engine.AWAY_SHARE`) while the auction house and the window are closed. Over both stands a limit for slow frames: 12 ms at 40 FPS or more, half at 20 FPS, never
under 3 ms. It drops in the first slow frame and climbs back 1 ms a frame. A frame that is long only because of the game's own frame limit
(`Compat.frameLimits`, for example 8 FPS in the background) is not a slow one: after three such frames (`Engine.capped`) the
budget is a quarter of what the limit leaves. `AH.pump` scales its item
requests by that limit (`Engine.pace`). Once the budget is spent, other jobs wait for the next
frame, except the one that has waited longest.

The game has two clocks. `Engine.clock()` is the date (`time()`), `Engine.uptime()` is `GetTime()`, which
`Engine.update` passes to its parts as `now`. A due time must be set and compared on the same one.

Tables ask for the items of the rows on screen first (`AH.requestItem(id, true)` from
`UI.common.visibleRows`). Only the newest screen keeps that priority. Items scrolled away go
to the end of the ordinary queue, so every request still finishes.
`AH.pump` skips a queued item if its data arrived early and the client still has it.
Failed replies and evicted items keep their place. When all requests are in use, the next
timeout check waits until the oldest request can expire.

### Scope and owner

- `Engine.scope()` = `<realm>-<side>` identifies an auction house (` (HC)` follows the realm on
  hardcore realms). The side is `Alliance`, `Horde`, `Neutral` (a goblin town's house, 15% cut) on
  WoW Forever, `Server` on Retail, where one house serves both factions (`Compat.caps.factionHouses`
  off). Which game runs is told by the interface number (`Compat.isRetail`), because Retail 12.1.7 has WoW Forever's
  experience presets too. Connected realms share a house (`Engine.sameHouseRealm`): Share files their scans under the
  player's own realm. Scan history and deals are stored per scope.
- `Engine.owner()` = `<realm>-<character>` identifies a character. Positions, journal and
  statistics are stored per owner.

### Exact-search scheduling

Only one exact search is in flight at a time (`F.Deals.search`). `Deals.step` gives individual
clicks priority over batches. Requests normally remain FIFO within each priority class. Clicking
a queued batch key promotes it and shares its result across distinct callbacks. Once queued work
clears, `D.backgroundRetry` gets the next slot. Quick Scan and Sniper can then check their
candidates. A stale list alone never starts a search.

Closing the auction house records the time in `market.offersClosedAt`. The frame loop checks only
the nearest deadline. `Scan.expireOffers` retires the saved and live offers and cancels work that
could restore them. `Bids.expireCandidates` clears the same house's candidates and quotes before
`dealsExpired` tells both layouts to release rows, sorting data and tooltip readers. Placed bids
belong to the character and stay in My bids.
Selling can still use the scan's prices for five minutes and the saved history afterwards.

`D.sent` limits new search starts to 200 per rolling minute. The minimum interval is 0.2 s for
manual or fast work, 0.4 s for new sniper candidates and 1 s for ordinary background work.
Non-commodity searches reuse keys learned from owned auctions or browse results. Gear without
cached keys starts with a name browse. Recent version prices or a price query can narrow the
set of keys searched. If prices do not arrive in 3 s, all candidate versions remain eligible.
UPDATED and ADDED events advance pagination. Unanswered search steps time out after 5 s for
fast checks or 10 s otherwise. The cumulative reply budget is 30 s per request
(12 s for bag batches), excluding intentional waits between versions. A dropped search can
retry after 2 s, up to three attempts.

Deal selection and Buy hover call `Trade.prepareBuy` to restore an item/gear's search context
before its hardware purchase callback. `Trade.readyToBuy` gates the button on actual connection
availability. Hovering extends the brief selection hold; owned-auction refreshes also yield.
`AH.available` observes readiness (including the existing stuck-throttle allowance) without
consuming it during rendering. Preparation callbacks never replay protected purchase actions.

`Trade.postShown` does the same for Post, and `UI.common.gatePost` asks it every frame while the button is
visible. It stays on beside searches that go on by themselves (`Deals.resting`), or it would blink with each
of them. A search the player asked for keeps Post, Cancel, Bid and Buy off until it is over (`Deals.asking`), also between two versions of gear,
where the way is free for one frame. The pointer on a button that would post sets `Deals.holdUntil`, for `POST_HOLD` seconds at most.

An already sent query cannot be cancelled by clearing a Lua field: its reply must still be
drained, or time out, before another request owns the connection. Only an unsent gear-version
step (`waitKey`) can be parked in the queue; it resumes with the same keys and accumulated rows.
Sniper pagination also waits for manual work and pending trades. Merely rendering Selling no
longer starts price requests for bag contents; explicit checks and posting queues do that work.

### Scan coordination

- **Full Scan.** `Scan.window` starts at 920 s from the last call, adding 300 s per unanswered
  call up to 1,800 s. A click behind an active background query expires after 20 s.
  `Scan.last.stats.timing` separates queue, server, reading and evaluation times. Only the
  server wait sets `Scan.blocking()`. During that wait, new exact
  searches require a direct player click. Local reading and evaluation can overlap searches.
  Only a click starts a scan. `Scan.onOtherScan` starts the window for one of another addon and
  `F.db.scanOther` tells the button whose it is. Unless `readOtherScans` is off, `Scan.awaited` watches the
  list once a second and makes it a job when it is whole, so nothing is blocked before. A list in the client that no call explains
  (`Scan.canStart`) starts it too. **Stop scan** ends the job for good, closing the house does not.
  Recovery keeps a cursor over item IDs and a row position per ID to preserve lot order. Its
  idle limit is 30 s, reduced to 5 s for at most 100 remaining rows, with a 300 s absolute cap.
  Live scans and raw replay skip sales updates for incomplete items. Saved scans retain unread
  IDs so a reload cannot turn missing data into a claim of absence. The cleanup pass copies absent
  keys in slices. An import that adds keys restarts the unfinished snapshot because the Lua table
  can change order. Each slice reuses purchase totals from the journal and its overflow.
  `Bids.rank` resumes across frames and restarts if
  exclusions or profit thresholds change. `Bids.finish` publishes the result in one step.
- **Check all.** `Deals.startBatch` captures the filtered table in display order. Crafting and
  Levelling keep a pending item ID in its original position for up to three seconds. Each step
  retries up to 64 positions. The final pass reports any missing IDs and sends each resolved
  key once. A manual search can start while item data loads. `UI.checkBatch` requests price
  screening on supported Deals lists of 40 or more keys unless Shift is down. `groupBatch`
  groups variants by item ID after the UI prioritizes profitable estimates. `startPre` sends
  up to 100 auction keys. `preStep` accepts complete replies for the active house and query.
  Rejected rows keep their item IDs so other results remain usable. Oversized groups split
  after five extra pages. Large failures trigger one broader browse. `bulkResults` never sets
  `verified`. `startLive` queues remaining unresolved keys and up to ten leading survivors for
  listing checks. An exact result for a selected offer takes priority.
  In exact mode, unresolved keys proceed to individual checks. `shareSweep` can apply a complete
  gear search to later variants. Eligible failures retry once ahead of the remaining batch.
- **Deals.** `Deals.evaluate` attaches eligible alternatives to a single item. `eachRoute` visits
  all strategies. `route` resolves a filter and `forPurchase` requires the chosen strategy to
  survive verification. Live listings and provisional prices stay out of saved deal summaries.
  Both layouts reuse the displayed order when the same offers still sort in that order.
  A new offer with the same item key forces a fresh sort. During Check all, the table keeps
  the order from the click. Classic now calculates Est./day for the visible rows and the
  selection unless the player sorts the full list by demand.
- **Quick Scan.** `Sniper.query` tracks browse ownership by serial. A displaced query yields
  without completing the round. `pageStart` allows one page of prefetch while processing the
  current page. `quick.done` means every page arrived. `Deals.snipe` waits for the local backlog
  to drain and for `siftQuick` to drop the finds no page of Deals shows (`DealAll.onSomePage`), a slice a
  frame, before checking the best 200 candidates. Up to 1000 wait while the house is read, so hidden finds
  take no place from the shown ones. Completion also waits for queued and active
  searches and the background retry slot. On replacement pages the scanner compares price,
  quantity and ownership per item version. It removes withdrawn offers from the unread rows,
  retries and provisional deals, keeping exact checks. Item events return unresolved rows to the same
  frame budget. After the last page, a missing item type has three more seconds to load.
  Unreadable rows or unresolved types leave the valid results available with `quick_partial`.

Exact searches retain one quantity and the lowest known time band per unit price for sales
inference. The original lots remain available for verification. A frame checks up to 128
observations for expiry. `Trade.packPrices` inspects up to 128 old quotes and encodes at most
16 per pass. The history window caches the selected item's raw points and newest order book
together. Both window styles draw sales from `Market.salesPoints`.

Crafting shares stock, lot positions and spare output across the whole plan. The purchase
review checks the selected quantities, current prices, profit warning and wallet again on
confirmation. Each purchase still needs a player click.
Tooltips find the recipes that use a material through `Crafting.rowsUsing`, an index built in
one pass over the rows of `Crafting.profits` and replaced with those rows.

Only a manual send can start an outgoing scan. A server offer takes requests for seven seconds.
Sharing reads the history in slices, including the first pass through the keys. If an import
adds keys during that pass, it starts again and keeps the waiting requests.
It queues the completed scan text once per destination and builds the next message when
it can be sent. A throttle leaves the cursor on that part. A permanent refusal ends that
transfer. `Share.messagesLeft` counts unsent parts and channel control messages.

Full Scan and **Update from history** start the market and house reports. Quick Scan supplies
confirmed changes to an existing report. Each market ranking keeps its best 50 rows and up to
50 replacements so it can update without reading every item again. Only the visible 50 are sorted.

## Design rules

1. **One gateway to the game.** Only `AH.lua` calls `C_AuctionHouse` (Core adds a passive hook on
   `ReplicateItems`). Calls that differ between clients go through `Compat.lua`, which also says
   what the client can do (`F.Compat.caps`); the UI touches only frames. Tests replace these APIs
   with `tests/mock.lua`. `tests/test_architecture.py` checks the layer rules.
2. **Pure maths in `Market.lua`.** Deal rules are plain functions of their inputs, so they can be
   tested exhaustively. Market reaches other modules only through `M.env`.
3. **Nothing heavy in a single frame.** Scans are read and evaluated under a per-frame time budget
   (`debugprofilestop`); deal pages prepare lazily. A sweep that reads every item of a house reads
   the packed records in place (`Data.reading`) instead of unpacking them.
4. **No automatic trading.** Every hardware-protected action (buy, quote and confirm, bid, post,
   cancel) is sent only inside a click handler or a key binding. Selling to a merchant and taking
   auction mail are not hardware-protected: a click starts them as paced jobs, `Trade.stepVendor`
   and `Mail.step` continue them from OnUpdate, and they stop when the merchant or mailbox closes.
5. **Fail soft.** Every event and frame handler runs under `xpcall`. API calls that may be missing
   on WoW Forever are guarded in `Compat.lua` (`C_Item.GetItemInfo` vs `GetItemInfo`,
   `C_Container` bag access, and `C_MerchantFrame.GetItemInfo` vs `GetMerchantItemInfo`) or
   `AH.lua` (`SendSellSearchQuery`); a missing full scan shows "No full scan" instead of an error.
   When a caller must continue after an error in our own code, `Engine.try(name, fn, ...)`
   reports it once in the saved Errors log and returns whether the call ran successfully.
6. **Bounded event history.** Transient records have caps or expiry; user catalogues such as shopping
   lists, posting rules, recipes and lifetime item statistics remain until explicitly changed.
   Do not discard accounting or settings as cache data.

   | Data | Limit |
   |---|---|
   | Journal | 500 entries |
   | Sales that left the journal | 30 days, one line of text a day |
   | Auction purchases that left the journal | Up to 2,000 per character for seven days |
   | Exact searches used to estimate sales | Three hours |
   | Errors | 20 |
   | Invoices | 200 |
   | Scan history | pruned after 14 days without the item |
   | Daily records | 14 days |
   | Purchase lots | 300 per character; open lots are never dropped |
   | Waiting pool | 6000 items |
   | Cheapest rows per item | 40 |
   | Bid candidates | 100 |
   | Gold records | 60 days |
   | Bids | 2 days |
   | Raw full scans | 3; uploaded older scans removed |
   | Item-key versions | 14 days without the item |
   | Rivals (Advisor) | 30 days without seeing the seller |
   | Time at the auction house (Advisor) | 30 days |

Full-scan working groups expire after five minutes; the lightweight listed-unit snapshot remains
available for its twenty-minute no-seller check. Market analytics refreshes its cache each minute.

Every second `UI.refreshTimers` redraws Simple mode's window for its countdowns with `UI.refreshSimple(true)`. The Buy list
is filtered again then only after a change (`Engine.version`), another choice or ten seconds, with **Only deals ready to buy** on,
or while a purchase is under way (`UI.common.simpleDeals`). `UI.common.releaseSimpleRows` drops the kept list with the window.

7. **Bulk actions start with the visible sort order.** Tables keep their sorted rows (`t.sorted`).
   Services read the rank through `Engine.screen().order` and sort with `U.inOrder`. Price
   screening groups repeated item IDs to avoid requesting the same gear variants twice.
8. **Every hang leaves a trace.** A batch that stops making progress gives up its item after
   `Deals.STALL_GIVEUP` seconds (`Deals.unstick`) and says what held it in the trace; a slow frame
   or action is traced with its time whether or not DEV mode is on.
9. **Read item records by field name.** A record in `markets[scope].history[key]` can hold
   daily rows in `h.dz` and the tables listed in `Data.COLD_FIELDS` in `h.z`. Reading `h.days`
   or `h.sales` brings the table back. `pairs(h)`, `next(h)` and `rawget(h, "sales")` skip
   the packed fields without reporting an error. Use `Data.ownDays(h)` to change daily rows
   and `Data.openHistory(h)` before walking the whole record. Use `Data.reading` for a read-only
   pass over a house because changes to its temporary tables disappear when the pass ends.
   After a login a record is unread (`Data.unread(h)`): a table with one number, the place of its text in
   a string of `m.hz3`. A read or a write by field name loads it into the same table. Inside `Data.reading`
   the fields come from a scratch copy and the record stays unread. `Data.setCold(h, key, nil)` does not load a
   record that has no such field. Call `Data.thaw(h)` before `rawget` or `pairs`, or `Data.plainRecord(h)`
   where nothing is changed. For a partial read prefer `Data.sampleKeys` because each string is unpacked whole.
   `Deals.churnShare` uses `Data.keysOf(history).plain` so a tooltip, a background pass and the hourly refresh
   all use the same first 400 qualifying commodities. `Data.restChunks` drops unpacked texts after a few idle minutes.
   A packed record left unused for `Data.FREEZE_AFTER` seconds keeps its strings compressed
   in `h.cz` (in memory only, through `Compat.deflate`). A read by field name, `Data.openHistory`
   and every logout step bring them back first. A full scan's records are packed as soon as its deals are shown
   (`Scan.packLoose`, `Data.settle`), except those with a deal, which the list reads at every redraw. After a login or an import, away from the auction house,
   `Engine.restPass` compresses all of them at once instead, and `Data.repackStep` seals them into strings of `m.hz3`
   (`Data.SEAL`, [when](saved-data.md#hz3)), so logout has little left to write. A sealed record is unread again, and `Data.historyStats` counts
   `sealed` and `moved`. The pass also runs 20 seconds after a visit to the auction house (`Engine.REST_AFTER`). `tests/test_sealed_records.py` covers it.
   Opening the auction house ends that pass. While the player stays there it runs once for each full scan of the visit, a minute after it
   (`Engine.REST_SCAN`), in the 2 ms slices of other upkeep (`tests/test_away_from_house.py`). A record read later stays open as before. Code that reads `h.dz`, `h.z`, `h.wz` or `h.sz`
   with `rawget` must call `Data.thaw(h)` before it.
   A site pack merges into a packed record through `Data.mergeView(h, day, back)`, which holds
   only the daily rows of the last `back` days and decodes the other tables when they are asked
   for, and `Data.mergeCommit(view)`, which writes back what changed. `Data.mergeTrim(h, limit)`
   drops the days past the limit. A record whose tables are already read back is merged as
   before. `tests/test_hourly_site_merge.py` compares both paths.
   `mergeCommit` writes the site's tables (`shared`, `hp`, `community`) first in `h.z`, in one fixed form. The next
   pack reads and writes such a record as text (`Data.hourOpen`, `Data.hourWrite`), without the view, unless
   a price is out of line. `tests/test_hourly_quick_merge.py` compares the results, in play and in the saved file.
   At logout `Data.chunkHistories` puts the text of a packed record's `wz` and `sz` into the save as it is, and
   a string whose records were never read goes back whole. New strings are compressed through `Compat.packText`
   where the client can ([format](saved-data.md#hz3)). `tests/test_unread_records.py` covers the round trips,
   damaged strings and a logout that fails.
   The exceptions for Sniper, Share, Scan and Raw are listed in `tests/test_architecture.py`.
   `tests/test_packed_equivalence.py` plays the same market with packed and open records
   and compares deals, Sale chance, Est./day, prices and shared scans.

## Adding a feature

- Put calculations in `Market.lua` (or a new pure module) and test them directly.
- Put new auction house calls in `AH.lua`, other calls that differ between clients in
  `Compat.lua`, and add matching fakes to `tests/mock.lua`.
- A data file for one of the two games asks `F.Compat.isRetail()` in its first lines (`opening` in `tools/make_places.py`).
  A condition behind its name in the TOC stops the package, because Sync up to 0xAHb2 refuses such an addon.
- A service that must change the window emits an event (`F.Engine.emit`); the UI listens.
- A page goes into its own `UI*.lua` file, listed in the TOC after `UI.lua`.
- Every visible string goes through `L(...)`; add the Ukrainian text to `Locale.lua`.
  `tests/test_locale.py` fails when a string written as `L("...")` has no translation.
- For a release, see [CONTRIBUTING.md](../CONTRIBUTING.md#releasing).
