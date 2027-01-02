# Forever Flip user guide

This guide covers everything you see in game: the auction house tab and its pages, the mailbox,
merchant and profession window, tooltips, alerts, key bindings, settings and slash commands. To learn
how the numbers are calculated, read [How it works](how-it-works.md).

- [The Forever Flip tab](#the-forever-flip-tab)
- [Top bar](#top-bar)
- [Deals pages](#deals-pages) (Deals)
- [Buying](#buying)
- [Shopping list and ignored items](#shopping-list-and-ignored-items)
- [Bids](#bids) (Deals → Bids)
- [Sell my items](#sell-my-items) (Selling → For sale)
- [My auctions](#my-auctions) (Selling → My auctions)
- [Statistics by item](#statistics-by-item) (Analytics → By item)
- [Analytics](#analytics) (Analytics → Overview)
- [Crafting](#crafting)
- [Journal and profit](#journal-and-profit) (Analytics → Journal and profit)
- [Farm](#farm)
- [Price history window](#price-history-window)
- [Settings](#settings)
- [Sharing scans](#sharing-scans)
- [Outside the auction house](#outside-the-auction-house)
- [Key bindings](#key-bindings)
- [Slash commands](#slash-commands)
- [Messages](#messages)
- [Troubleshooting](#troubleshooting)
- [A typical session](#a-typical-session)

---

## Version names

**Forever Flip 0x39 + Sync 0xAG** is release `3.9.0`. The archive is `ForeverFlip-3.9.0.zip`,
the app is `ForeverFlipSync.exe` or `ForeverFlipSync-linux-x86_64`, and both source tags are `v3.9.0`. A **b** marks a beta.
Check the number the game loaded with `/ff diag`.

If you are [upgrading from 0x34](saved-data.md#upgrading-from-0x34), close WoW and Sync, back up
your files, update Sync first if you use it, then replace the addon folder. Start WoW again.
If you see a restart message after `/reload`, the game still has the previous file list.

## The Forever Flip tab

The auction house opens in Forever Flip's own window, dragged by its header and kept where you
leave it. The header holds the house's **Buy**, **Sell** and **Auctions** pages, **Forever Flip**
with the pages below, and **More** for the tabs other addons add (hidden when none do). On the right
are the house, your gold, the Simple mode switch and close. On the first visit, choose a mode or
dismiss the welcome panel to continue in Expert mode. To use the game's own auction window for one
visit, press **Open standard auction** under **Settings → Interface → Opening**; its **Forever Flip**
tab brings you back. **Settings → Interface** also switches every window between **Modern**,
**Warcraft** (the same window in the game's own stone, bronze and gold, with the game's fonts) and
**Classic 3.5** after `/reload`. Type `/ff guide` for a short guide to the numbers, the kinds of
deals and what to check before you buy.

The top bar shows scan controls and the current task. The foot of the left menu shows the last scan:
its age, the auctions and items it read, how many deals are checked and ready, and what the sniper is
doing. **Discord** and **Sync** under it open a link to copy.
Use the chips above the table to choose a page of the group. Scroll a long table with the wheel, or use
the page buttons under it. Shift-click an item to put its link in chat.

A click on a row chooses it. The panel on the right then shows the item's prices, its chart and the best
hours to buy and sell, and the bar at the bottom holds the buttons for that row. Actions you need less
often, such as **Ignore item** and **Ignore seller**, are behind the **…** button of the bar. Rest the
pointer on the middle of the bar for the deal's figures: cost, profit, the average outcome, how soon it sells, the
sellers and what to know before buying.

| Entry | Tabs |
|---|---|
| **Deals** | All · Resale · Market reset · Bids · To vendor · Between houses · Disenchant · Crafting · Levelling |
| **Farm** | Everything · Gather · Vendors · Map · Run · My runs |
| **Shopping list** | My list · My bids · Hidden |
| **Selling** | For sale · Hidden · My auctions · Undercuts |
| **Advisor** | Plan · Stock review · To learn · Houses · Rivals · Warehouse |
| **Analytics** | Overview · By item · Journal and profit · Loot |
| **Settings** | Profile · Buying · Deal checks · Selling · Scanning · Alerts · Interface · Tooltips · Farm · Shortcuts · Data |

Forever Flip remembers the last page you opened, and each entry opens the tab you used last.

- **Sort any table** by clicking a column header. Click it again to reverse the order; an arrow marks
  the column. Names sort A to Z first, numbers largest first, and empty values always go last.
- **Right-click any item row** in any table to open its
[price history](#price-history-window).

### Buy, Sell and Auctions

These three pages in the header replace the game's own tabs. They share the addon's search queue, price
checks and purchase confirmation.

- **Buy.** Pick a category from the list on the left or type a name and press **Search**. Shift-click an
  item in your bags, a chat link or a list to search for it; if you are typing in chat, the link goes there.
  To search for several items at once, type their names with **;** between them, such as `copper ore; tin ore`. The auction house takes one name
  at a time, so each adds about a second. Names before the last load up to four pages each; a longer list keeps its **+**.
  A click into the search line opens your last 8 searches: click one to repeat it, or **Clear** to forget them.
  A category opens its subcategories; a second click on the chosen one leaves it, up to **All**.
  **Filter** sets the level range, the rarity, usable items and the least units available. Each change is kept and
  searched for by itself, and a click outside the panel closes it. Weapons, Armor and Consumables show a **Level** column
  before the number available, Containers show **Slots** and Recipes **Skill**, as the game's own list does. On Retail the level
  of weapons and armor is the item level, which also stands in brackets behind the name. Reagents and crafted gear show the game's quality icon there,
and a caged pet has the name of its species. Click an item to open its listings, choose
  a lot and press **Buyout**, or **Buy** for a commodity after you type the quantity. The prices that quantity
  buys from are lit, and the last one is dimmer when you buy only a part of it. **Back** returns to the results. Right-click an item to keep it among your favorites.
  Bags, gear and other single auctions have a **Quantity** box of their own under the list. It adds up that many of the cheapest auctions and shows the
  total and the average price, without bid-only auctions and the sellers you ignore. It only checks the price: **Buyout** still buys the one auction you chose.
  The results stay while you look at another tab, until you search again or close the auction house. Before a search the list holds the prices
  of your last full scan, and the line under it says so. The number beside a category counts the items loaded so far. A **+** means that
  the auction house has more: scroll down to load them.
  The line over the auctions says whether the item is worth flipping: what it **sells at**, the most to pay for one, how many stand at or
  under that and for how much, the profit, and how many sell a day. When it does not pay, it says why. These are the figures of Deals.
  **Fill quantity** writes that number into the quantity box and buys nothing. Type another selling price to see what it would bring;
  an empty field goes back to the addon's price. Green prices are at or under the limit, and the orange quantity is the price with the
  most units. The second line says what a merchant gives back if it never sells, and when the item is usually cheapest. The line needs a
  complete search of the last 5 minutes. The Classic 3.5 look has none, because it buys in the game's own tab.
  The **star** beside the search line shows your favorites. **Check my list** there asks for the lowest price of every favorite and of
  your shopping list in one go. **Pays** marks the items no dearer than **Buy up to**: your own price for an item of the shopping list, and for the
  others the price that leaves the profit your settings ask, if sales of the item were seen. It waits while a full scan, **Check all** or
  another search is running, and the mark goes away after 5 minutes, because the auction may be gone. On WoW Forever **Add levelling materials** stars the 30
  materials levelling players buy that bring the most gold a day in this house. Press it again to take off the ones it starred.
- **Sell.** Drop an item on the slot, right-click it in your bags or pick it under **Items in bags**. Set
  the quantity, the price and the duration, and press **Post auction**. Past your [selling
  rules](#selling-rules) the button reads **Approve once**; hover it to see which limit. The page shows the total, the
  deposit and the auction cut before you post, and the sellers you compete with beside it. **Best**, **Quick**
  and **Patient** fill in the price for you.
- **Auctions.** Your active auctions and your active bids. **Cancel auction** cancels the chosen one.
  **Bid again** places the next bid on an auction where you were outbid. **Refresh** is behind the **…**
  button.

At a neutral auction house (Booty Bay, Gadgetzan, Everlook and the goblin auctioneers elsewhere) Forever Flip
keeps a separate price history, because the listings are separate, and counts the 15% cut.

## Simple and expert mode

The first time you open the auction house, the setup window opens before the auction window. It has five
steps: **Profile** (one of the five [trading profiles](#trading-presets)), **Interface** (Modern,
Warcraft or Classic 3.5, Simple or Expert, money, text size, scale, compact rows and motion), **Limits** (what one
visit, deal and item may take, and the selling rules), **Scanning** (background search, checks, the
sniper, saved scans and alerts) and **Review**, which lists every choice with an **Edit** link.
Everything you choose there is a draft. **Apply settings** on the last step saves it, and a different
interface then asks for a reload. **Skip setup** leaves the settings as they were. **English** and
**Українська** at the top change the words of this window at once; when it closes in the other language it
offers the reload that changes the rest.

The setup opens before the addon's window, on your first visit to the auction house and on the first one after an update. The
window follows when you finish or close the setup. If the auction house closes first, the setup comes again.

After an update the window opens once with a line about what changed; click it for the full notes.
When the version has new default settings, a second line says how many of yours they change. **See what changes**
lists each one with what you have now and what it becomes, and **Apply settings** shows that list first if you have
not opened it. Turn a scanning switch back on its step to keep it. **Keep previous settings** closes the window
without changes and is not asked again; closing it with the cross asks the next time the setup opens. Tick **Don't show setup after updates** to skip it from then
on, or turn **Show setup after updates** off under **Settings → Interface**. **Open setup** on the same
page and **Welcome window** in the [launcher](#launcher-options-and-bug-reports) open it at any time.

- **Simple mode** puts a compact window beside Forever Flip Buy. It has
  **Full scan**, a progress bar (it fills while the next full scan recharges), and four tabs, **Buy**, **Sell**, **My auctions** and **Farm**, each with one big button. Pick a deal and press
  **Buy**; on **Sell** the prices are read as the tab opens, and each click posts the next item the auction
  house pays more for than a vendor. The game allows one post per press, so to get through a bag
  quickly roll the mouse wheel over that button: one item per notch;
  on **My auctions** each click cancels one undercut auction. **Farm** has the pages of the [Farm tab](#farm). **Expert mode** at the bottom switches.
  **Shift-click** an item to search for it in the game's **Buy** tab (while you are typing in chat, it
  puts the link there instead). The window stands beside Buy; drag it by its header and it stays where you
  leave it.
- **Expert mode** gives you access to all pages. Set the mode, starting tab and preferred
  page under **Settings → Interface**.

## Between houses

**Deals → Between houses** plans what to buy at your faction's auction house and sell at a neutral
one, or back. The footer shows the route and the bag slots it needs. **Other direction** beside it
reverses the route before you start a trip, and **Houses** opens the Advisor's comparison. Scan both houses first,
unless shared data newer than your scans covers them.

**Update from history** here and in **Advisor → Houses** compares saved prices without asking
the auction house for new ones. After a full scan the houses are compared when you open either page, and a large
house takes about 15 seconds. Until then **All** and the number beside the tab leave its trips out. The comparison
lasts until you log out or reload the interface.

1. **Add to list.** The trip's items become shopping deals at the house you buy in.
2. There, press **Check prices** and buy the deals.
3. Walk to the other house and post from **Selling**. Until you are there, **Post next** and
   **Post all** leave these items alone.
4. **End the trip** when done. Ending it earlier makes the bought items ordinary stock again.

## Top bar

| Control | What it does |
|---|---|
| **Full scan** | Requests all auctions as soon as the house is ready. The button shows the remaining cooldown between requests. |
| **Sniper: ON / OFF** | Turns the [sniper](#sniper) on or off. |
| **Check all** | Checks prices across the list and reads the listings of the first 100 offers. **Shift-click** for exact checks of every offer. |
| Auction house (bottom bar, beside the money display) | Which auction house is open: **Alliance AH** (blue), **Horde AH** (red) or **Neutral AH, 15% cut** (gold, at Booty Bay, Gadgetzan or Everlook). Each house keeps its own scans, prices and deals; the window title says it too. |
| Status line | Active purchases/posts and single-item checks take precedence over bulk progress. Otherwise it shows the scan (`Reading auctions 12000 / 231000`), batch, last message or deal counts. The sniper's figures are in the summary on the left. |

### Full scan

1. **Request.** A click sends the request immediately when the house is ready. If another query
   is finishing, the request can stay queued for up to 20 seconds. You can cancel it while queued.
2. **Waiting for the server.** The timer now counts time since the request went out. A complete
   reply starts reading immediately. If the server stays silent, the usual timeout is 10 minutes.
3. **Reading auctions and loading items.** The addon reads small batches between frames and
   requests missing item information. Incomplete items keep their last reliable history.
4. **Evaluating items.** Each strategy checks the same listings independently. Sales estimates
   use the changes since the last complete scan.

The server allows **one full scan per 15 minutes per account**. Forever Flip adds 20 seconds
to that interval and extends it after unanswered requests. A full scan starts only when you press the button.
**Stop scan** ends it for good. If you close the auction house during a scan, it goes on when you open it again.

If another addon (Auctionator, TSM, auxForever, ...) requests a full scan, its request uses up the 15 minutes.
Forever Flip counts the time that is left on its own button and offers **Quick scan** meanwhile. Hover the button to
see whose scan it was. Such a scan also updates your prices, sales and deals, once all of it has arrived. Forever Flip starts none
by itself and shares nothing without your click. Turn off **Read other addons' full scans** in Settings, Scanning to use only
your own scans. The game does not tell addons whether
the server would answer now, so the wait is counted from every request Forever Flip can see. If the game holds a
scan nobody told it of, the whole wait counts from that moment.

The last scan and its deals are saved. After a `/reload` or a new login they are shown again until
the next scan, but every deal has to be checked again before you can buy it.

### Check all

**Check all** follows the current table from top to bottom, including rows below the scroll area.
It takes the filter and order at the click, so changing the filter later leaves the running check alone.
On Crafting, **Learned recipes only** limits the check to those recipes, their products and ingredients.
On Levelling, **Route** checks products and ingredients for the plan. **Materials** checks just its
materials. A material that appears several times gets one price check.

With **40 or more distinct offers** on a Deals list, supported clients check prices in groups
of up to 100 auction keys. The addon then checks the actual listings of the first 100 offers
and of items whose price it could not establish. A failed group can trigger one broader
browse to recover missing prices.

**Verified** means the live listings still support an offer. **Price only** means the quantity
and profit are estimates from the earlier scan. Select an offer to check live lots before
buying. **Shift-click Check all** for exact verification of the
entire list. Smaller lists and clients without group queries do this automatically.

On other pages, Check all checks shopping entries, bids, bag items, your auctions or crafting
materials and products. Crafting uses those prices for five minutes. Some searches receive no
answer if you are the only seller. The status shows progress and the number left unanswered.

In public Sync, choose **Auction prices → Get 7 day prices [Beta]**. No sign-in is needed.
**7-day prices** and **GitHub** show site and community data separately.
Restart WoW after the first download so it discovers the price addon. Use `/reload` for later
downloads. Sync detects your characters' markets, including the matching neutral auction house.
The [public site download](community.md#site-prices) covers up to seven dates per item.

On Retail, choose the `_retail_` folder under **Game** first. The pack holds the stackable goods of your region and the gear,
pets and other items of up to six realms you played on last. The site collects a realm once somebody asks for it, so the first
time the goods come at once and the rest within about two hours. Days from before the site's first own day come from
AzerothAuctions, only for stackable goods. The chart then says **Data: AzerothAuctions**. These days have prices and no sales, so
**Est./day** and **Sale chance** leave them out.

**Site • 7/30 days** means the site has prices for seven dates in the selected 30-day window.
Choose **7 D** for the last week or **24 H** for hourly prices. An item with fewer than two prices in the chosen
period opens on the next longer one that has them, until you click a period. Local scans take priority where
the times overlap. An empty stretch means there was no recorded price for those dates.

Hover over the item name for the website quote and its age. The large price is the latest local
scan low when available, otherwise the market median when enough data exists. The preview shows
the first item until you select a row. Forever Flip still checks the live auction house
before it allows a purchase or post. **Sale chance** estimates whether the whole quantity will sell at the
proposed price within the listing time. **Est./day** estimates how many units sell per day at that price.
The row and the details panel flag thin or approximate histories.

### Sniper

Between full scans, the sniper watches the whole auction house:

1. **A round** reads the lowest price of every item on the auction house, page by page. On WoW
   Forever this takes a few seconds. The rounds repeat with a pause of 2.5 seconds.
2. **During the pause,** the items most often near a deal and the items of your shopping list are
   read again, 100 items per request.
3. **A candidate** is an item whose lowest price is low enough to hold a deal: below the vendor
   price, far below the usual price of an item that sells, below the price on your shopping list,
   of a buy-out order, a trip between houses or a plan from the site, or below the disenchant value. Each candidate is read with an exact search and evaluated with the
   full deal rules. A deal that holds is listed as **ready** and raises an [alert](#alerts).

The sniper pauses during purchases, posts and manual checks. It skips an unchanged lowest
price for two minutes.

### Quick scan

Quick scan reads the house once, including during the Full scan cooldown. It can fetch the next
page while processing the current one. Then it checks up to 200 leading finds against live lots, only those your
filters in **Settings → Buying** let a page of Deals show, and what you look for on the shopping list. The other finds
stay unchecked as **Quick**: relax a filter to see them, and choose one or press **Check all** to check it.
A partial scan keeps usable results and reports missing data. The house says which version of a gear
item a price belongs to. While the addon does not know the name of that version, only a sale to a
merchant is listed before the exact check.

You can narrow what the sniper and the quick scan look at, so their checks go to what you trade. Under **Settings → Scanning → Sniper and
quick scan**:

- **Lowest unit price** and **Highest unit price** leave out what costs less or more a unit.
- **Least units on sale** leaves out goods that stack while fewer units than that are listed. Weapons, armor and other single
  items are not counted.

The switches under **Settings → Buying → Kinds of items** skip weapons and armor, materials, consumables, recipes and everything else. They
also take those items off the pages of Deals. **Disenchant** still lists its gear.

What is on your shopping list is still looked for, whatever these say. The full scan reads everything, so a kind is back in Deals
as soon as you turn its switch off.

## Deals pages

An item can appear in **every strategy it qualifies for**. Each page shows its own quantity,
cost and profit. Buying uses the strategy on the selected row. For example, buying a vendor deal
leaves a separate shopping order for the same item open.

- **Unique items** are offered up to the number you can still carry. Your bags, bank and mail count,
  because a second one could not be taken out of the mail beside the first.
- **All** shows each item once, using a qualifying alternative if a filter hides the first choice.
  Bids, trips between houses, crafts and levelling steps stand below the deals. A click on such a
  row opens its own page with the row chosen. They are never bought or checked from All and stay out
  of its cost and profit totals. A lot that belongs to a trip is listed once, as Between houses.
  [Strategies in All](#strategies-in-all) decides what shows.
- **Market reset** targets the listings below a relist price. With limited sales history the
  strategy may accept a single speculative unit. Ordinary Resale requires evidence of demand, unless you
  loosen its [checks](#deal-checks).
- **To vendor:** lots priced below what a vendor pays. You buy them and sell them to any merchant.
  Profit is certain as long as the lot is still there and the vendor price is confirmed (a yellow
  `*` marks a vendor price not yet seen at a merchant, see [Vendor safeguards](#limits)). Item data
  prices some items a merchant refuses (a rogue's poisons, Blinding Powder). An item whose own game
  tooltip has no sell price is treated as not bought by merchants. A refusal is also
  learned from your own right-click that the merchant
  answers with "doesn't want that item", or from a stack **Sell to vendor** cannot sell (three
  tries, with the merchant open). From then on the item has no vendor price anywhere and no scan puts
  its deals back, also after a reload; a later sale to any merchant takes the refusal back. `/ff refused` lists what has been learned and `/ff refused clear` forgets it,
  for the rare case of a sale the server was too busy to take.
  While no merchant has paid your account for a stackable item, the deal suggests trying one unit:
  **Shift-click Buy** takes a single unit, and a plain click still takes the whole offer.
- **Resale:** lots priced well below the next seller, for items that are measured to sell at the
  resale price. You buy them and post them again on the auction house.
- **Shopping list deals** (with the list itself): lots at or below the price on your [shopping list](#shopping-list-and-ignored-items).
- **Bids:** see [Bids](#bids).

**Disenchant** shows eligible gear for characters who know the profession. Its value comes from
the expected materials. That is an average, so the deal also names its **chance of a loss**: how often the
materials are worth less than you pay at today's prices, for all the items of the deal and for a single one.
**Disenchant risk** in **Settings → Profile → Resale limits** sets the highest chance you accept.
Blue items up to item level 20 have no value at first, because nobody has confirmed what they give on WoW Forever. Once you have
disenchanted 15 alike, your own results count.
[Between houses](#between-houses) has its own planning page.

**Show leads for review** in **Settings → Buying** adds rows below the qualifying
deals. **No sales** indicates a possible resale based on competing listings while sales data
is still missing. **Below limits** indicates a positive vendor margin that passes the per-unit
minimum but misses your total profit or return. Review rows contribute to the strategy's tab
count. Check all includes the review rows you see. They stay out of profit totals and need
a live check before you can buy. Use **Vendor limits** to inspect your thresholds.

<a id="rare-endings"></a>
**Rare ending** on Resale is the third type, on WoW Forever only: gear such as *Northern Shortsword of the Whale* with one or two auctions of
its ending, at half or less of the middle price of the item's other endings. At least three others have to be listed. Nobody
has seen this ending sell, so it is a guess: in the site's data 56% of such auctions sold, and 41 to 50% of those at about the price of the others.
The row carries 45% as its Sale chance, so a higher **Minimum sale chance** hides it. The details name the
deposit you can lose and what a merchant pays. Check the price, then **Approve once** allows one purchase at that price. Type the selling price on the Sell page
yourself, because Sell only knows what this ending was asked for.

**Settings → Data → Diagnostics** shows the last scan's rejection counts. When no rows are available,
the strategy page explains common exclusions.

### Columns

| Column | Meaning |
|---|---|
| Item | Icon and name. Hover for the game tooltip; right-click for the price history. |
| Qty | Units to buy. |
| Buy at | The price of one unit (the average when the deal buys lots of different prices). Qty × Buy at is the whole cost; the total of the page is in the line under the table. |
| Sells at | For a resale, the unit price Best picks after removing the lots you would buy. Est./day at that price and the stock you already hold limit how many to buy. A vendor deal shows what a merchant pays for one. `*` marks a price without observed sales or a vendor price with a safety margin. |
| Profit | The whole deal's profit: what selling all the units brings after the 5% cut and the deposits, minus what buying them costs. For a shopping deal: the saving against your price. For a disenchant deal: the material value minus the cost. |
| Est./day | For a resale: units per day that disappear near the Sells at price (how popular it is at that price). For other deals: the kind of deal. Hover the header for what it counts. |
| Sale chance | The chance that buyers take the whole quantity at **Sells at** during the duration Best picks, including stock you already hold. Cheaper units left after your purchase sell first. Changes in Selling leave this forecast alone. Green starts at 70%, yellow at 40%, red below. A merchant pays at once (100%). For Disenchant it estimates demand for the materials. |
| Status | See below. |

Deals uses the longest listing time the game offers, normally 24 hours on WoW Forever and 48 hours on
Retail. The addon remembers all three times the first time it can read them. Your choice on Selling
does not change the time used to compare deals.

For example, if you hold 5 pieces of cloth and buy 15 more, the chance covers all 20. A fresh **Full scan**
updates the queue and sales for the local estimate. **Check price** still checks what you can buy.
A different quantity or selling price can change the forecast. The estimate measures demand across
the auction house. Other sellers can post under you before you sell.

On EU Normal-Alliance, past demand helps correct the 24-hour estimate for one kind of resale.
You buy every unit below 90% of the usual price and list that quantity at the usual price.
The [sales model](analytics-model.md#2-formulas) describes when this correction applies.

Type `chance>50` to see deals with a sale chance above 50%. To include 50%, use `chance>=50`.
A deal with an unknown chance fails both filters. Combine rules to narrow the list, for example
`chance>50 qty>5`.
The filter, the column, its sort order and **Expected** all use the same estimate.

Click a column header to sort by it, and click it again to reverse the order. Use **<** and **>** to
change pages.

### Statuses

| Status | Meaning |
|---|---|
| **Ready** (green) | Checked on the auction house in the last 5 minutes. You can buy it. |
| **Priced** | Group screening kept the offer. Select it to verify the current listings. |
| **Checking** | The exact search for this item is running now. |
| **Queued** | Waiting for its turn to be checked. |
| **Retry** | The last check got no usable answer. Click it to check it again. |
| **Recheck** | It was checked more than 5 minutes ago, or your limits changed since. Click it to check it again. |
| **From scan** | Found by the full scan and not checked yet. |
| **Quick** | Found by Quick scan and not checked yet. |
| **Few sales** | Found by the scan with little sales history behind the estimate. |
| **Over limits** (red) | The deal costs more than your spending limits allow. |
| **Old scan** | Found by a scan more than 20 minutes ago. The lots may be gone. |
| **Review** | A lead below your limits or without sales. It needs a live check and stays out of the totals. |
| **Rare ending** | One or two auctions of a random ending, far under the item's other endings. See [Rare endings](#rare-endings). |
| **Funds** (red) | The deal costs more than you carry. |

Unchecked deals remain leads until refreshed or removed. A deal that no longer holds when checked
disappears from the list; buying always requires a fresh check. Classic writes some of these in full, such as
**check again** and **not enough money**.

### Details of the selected deal

Under the table, the selected deal is explained in one or two sentences:

- For a vendor deal: its return. It is sold to a vendor at once, with no risk.
- For a resale: its return and roughly how many days the units take to sell at the measured rate.
  The sentence also says when the sales data is old.
- For a shopping or disenchant deal: what it is based on.
- When the [time-of-week pattern](how-it-works.md#time-of-week-pattern) of the item is known, it says
  when prices are usually higher, which is the better time to post.

**Ignore item**, behind the **…** button, puts the selected item on the ignore list: it never becomes a deal
again until you remove it on **Shopping list → Hidden**. **Ignore seller** does the same for a seller's lots.
A row shows its dimmed name and the word **Ignored** until the page is drawn again.

Select an offer to check its price or press **Check all** for the list. An old list can contain
lots that have already sold because Forever Flip no longer checks it on a timer.

## Buying

1. Click a deal. If its price is stale or an item/gear deal is no longer the server's current
   search, Forever Flip prepares it now. Wait for **Buy** to become enabled.
2. Click **Buy** (or press the [Buy key](#key-bindings)).
   - **Stackable goods (commodities)** are bought by quantity. The game first quotes the total price.
     The button reads **Buy (2 clicks)**: the first click asks the price, the same button then
     shows **Confirm** and the total, and the second click buys.
     - If the quoted price is higher than the checked deal, the purchase is cancelled and the deal is
       checked again.
     - If the quote is about to expire when you confirm, Forever Flip asks for a new quote instead,
       because a stale quote fails with an error on WoW Forever. Click **Confirm** again when it
       arrives.
     - Use **Cancel** to drop the quote.
   - **Items and gear** are bought one auction per click, because the server sells one lot per
     purchase. After a purchase the deal is worked out again from the lots its check read, without
     the lot just bought: the next click buys the next lot at once, with no new search, while the
     check is fresh (5 minutes).
   - Selection briefly pauses background searches. Keeping the pointer on **Buy** extends that
     pause and also defers periodic owned-auction refreshes. Hovering restores the selected item's
     search if needed, and the button waits for any already-sent search to finish. Once enabled,
     one click sends the purchase of one item/gear auction. Preparing never buys by itself.
3. When the purchase goes through, the status line shows *Purchase recorded*. The units are added to
   your stock at their real cost and logged in the journal.

The auction house takes about two messages a second, and the game lets an addon buy only on a real click. If you
press too early, the button reads **One moment...**; press again when it reads **Buy now**.

If someone was faster, the purchase fails and costs nothing. The deal is checked again.

Units of a vendor deal bought while you hold the item for resale join the resale stock. **Sell
vendor deals** never sells an item whose average cost is above the vendor price.

If the game does not answer within 30 seconds, the purchase is kept as **unknown**. Settle it on the
[Journal](#journal-and-profit) page with **It was bought** or **Not bought**. The chat line *You won
an auction for ...* tells you which one is right. When the game says so, Forever Flip settles the
purchase by itself. Until then its gold and units count toward your limits, the shopping list and its plans, because
you may already have paid. **Not bought** gives them back.

**Check price** next to Buy runs an exact search for the selected item without buying.

Searching an item yourself in the game's **Buy** tab counts as a check too: if its listings hold a
deal, the deal is listed as **ready** at once.

### Buy first

On **Deals → To vendor** and **Deals → Disenchant**, **Buy first (N)** buys the top row of the table as you have it sorted
now — never a row further down while an upper one can be bought. Sort by Profit, Cost or any other
column first and the button follows that order. The first click checks that deal's lot on the
auction house; then the button reads **Buy next (N left)** and each click buys one lot of the row
now on top. For stackable goods one click asks the price and the next confirms it
(**Confirm**). The next deal is checked while you click, just before its turn: the server sells an
item only right after a search of that same item, so deals cannot all be checked in advance. While
the run goes on, Check all and the sniper wait. A deal that cannot be confirmed after two checks
is skipped. **Stop** ends the run, and so does leaving the page. Sell what you bought on To vendor at any merchant with **Sell all**.

On Disenchant each click buys one auction, because the game sells gear one auction at a time. The run leaves out a piece that is over your
gold limits, as Buy does. Take what you bought from the mailbox, then press **Disenchant bought** under the profession book.

### Item levels on Retail

Retail sells the same piece of gear at many item levels, each with its own price. The addon keeps them apart and writes the level after
the name: **Oilskin Vest (610)**. Prices, deals, your stock and the tooltip are of that level alone. Caged pets are kept apart by species.
When the game has not loaded a level yet, the piece waits for it and is not priced.

An entry added to the shopping list by name or item ID is for every level. Shift-click a link instead to want one level. Items you put on the
list, hid or ignored before this version still mean every level. Gear with a random ending such as "of the Quickblade" keeps one price per ending.

## Shopping list and ignored items

The **Shopping list** page holds items you want to buy and the most you pay for one.

- **Add an entry:** press **Add item**. Type a name, an item ID or Shift-click a link into the window, pick
  the item, then set **the most you pay for one** and a quantity, or leave them empty. A name the game
  does not know yet is looked up on the auction house; an item nobody is selling needs a link or its ID.
- **What it does:** the full scan, the sniper and your own searches find lots at or below that price.
  The row then reads **For sale now**, and the bar offers **Buy**. They also show under **Deals → All**.
- **Which deal wins:** if the same item also has a vendor deal or a resale with more profit, that
  deal is shown instead.
- **What you buy:** items bought from the shopping list are for your own use. **Post next** and
  **Post all** leave them alone.

Click **Price range** or **Qty** in a row to change it. The price also takes a share of the usual price
(`80%`), which then follows the market. **Review list** opens the whole list in one window where you can
check prices, change quantities and buy. **Plan** sets a budget, a daily limit and the hours for one item.
**Export** gives the list as one line of text and **Import** reads such a line (Goldwright's lists too).
**Sellers** opens the sellers you ignore. The buttons that do not fit the bar are behind **…**. A few
seconds after login a chat line says which items of the list are listed cheap enough.

The table shows each entry's price range, quantity, the cheapest price seen today and its status:
**For sale now**, **At your price**, **Above your price**, **Below your minimum**, **Not on sale** or
**Watching**. **Shopping list → Hidden** lists the ignored items. Choose one and press **Show again** to let
it become a deal again.

## Bids

Items (not stackable goods) can carry a bid. **Deals → Bids** lists auctions found by the last full
scan that end within 2 hours (**Settings → Deal checks → Time left**) and whose next bid is well below what the item is worth. An item's
worth is its vendor price, or its usual auction price after the cut if it sells.

When Deals clears, these auctions disappear from **Bids** and **All**. Bids you placed stay in
**Shopping list → My bids**. Run another **Full Scan** to find new offers.

1. Click a row. The auction is read with an exact search (**Check price**), and the status turns
   **Ready** when a bid is still worth placing.
2. Click **Place bid**. Forever Flip bids the minimum the game accepts.
3. If you win, the item arrives by mail. The chat line or the "Auction won" mail books it as stock.
   If you are outbid, the money comes back by mail at once, while the auction still runs.

### My bids

**Shopping list → My bids** lists every bid of yours: those placed here and those placed in the
game's own window. While the auction house is open, Forever Flip reads the game's bids list every
minute (and at once after you are outbid).

| Column | Meaning |
| --- | --- |
| My bid | What you bid. |
| Next bid | The lowest bid the auction house accepts now. |
| Worth | What the item brings you: the vendor price, or its usual price after the cut and deposit. |
| Status | **Winning**, **Outbid**, **Ended** (you led when it was last seen, or the bids list never showed the bid; the mail tells, and a bid the list never showed is forgotten an hour after its auction's latest end), **Won** or **Lost**. |
| Up to | The most worth bidding, from the rule below. |
| Advice | **Bid again**, **Buy out**, **Wait**, **Let it go** or **No money**. |

The advice comes from one rule. A bid that is outbid costs nothing, because the money comes back.
So bidding again pays whenever winning at that price would. The most worth bidding is

    worth - minimum profit,  and at most  worth / (1 + minimum return)

using **Minimum profit** and **Minimum return** from Settings. An outbid bid gets **Bid again** while the
next bid is within that, and **Let it go** past it. When the auction has hours left (more than
2 hours) and its buyout is within that limit too, the advice is **Buy out**. Other bidders have
time to come back, and the buyout ends the auction now.

Select a row to see the numbers, then click **Bid again**. **Buy out**, **Refresh** and **Plan** are behind the
**…** button. **Plan** limits one item: the most you bid, the hours and how many bids a day. **Bid up to** also holds for a bid you
send from the Bids page or an item's listings. Won and lost bids stay
listed for two days. Bids without news for two days are closed.

## Sell my items

This page lists the items in your bags that can be sold on the auction house. Bound items are left
out.

| Column | Meaning |
|---|---|
| Qty | Units in the bags. |
| Paid/each | What you paid for one unit, without lost deposits. `~` marks an average: the units cost different amounts, the price does not divide evenly, or the bags hold more units than you bought. A crafted item costs what its materials did, and the materials of a disenchanted item share its price. A dash means that no purchase is known. Hover the price for the details. |
| Best | Where one unit brings the most: **Vendor** (a merchant pays at least what the auction house leaves after the cut and the deposits), **AH** (the auction house pays more), **AH / V** (both pay; you decide), **Disenchant** (a character who can disenchant), **Craft** (a recipe you know makes more of it), or *no price yet* when no scan priced the item. It is the same comparison as the item tooltip. **Craft (12)** means the product sells slowly, so only 12 of your units go into it for a day of sales. The hover of the item's price says where the rest goes. |
| Sells at | The price per unit for the selected way to sell. For an auction, it follows your price mode. A **Vendor** row shows what the merchant pays, also while it is selected. Type a price to preview that auction in the selected row. |
| Patient | The higher price to try if you can post again for three days. A dash means that nothing backs a higher price now. |
| Sale chance | The chance of selling the whole quantity at the proposed price. A **Craft** row uses the product and a **Disenchant** row uses the materials (marked `~`). **Vendor** is 100%. When you post, the forecast uses the actual quantity, price and duration of that listing. |
| Note | Whether the item was bought for resale or as a vendor deal, **Low value** for an item that brings almost nothing on the auction house, and other warnings. |

**For sale** and **Hidden** above the table switch between the items for sale and the items you hid.
**Hide** under the list takes the selected item off it; the posting queues skip it from then on. Use it for items
you want to keep, such as consumables, tools or keepsakes. On **Hidden**, **Show again** puts the item
back. Hidden items that are no longer in your bags stay listed there.

**Selecting an item** reads its current listings at once. The bar at the bottom then holds:

- **Quantity**, filled with the suggested number. It follows your bags, for example while you empty the mail,
  until you type your own. When the game takes fewer in one post than your bags hold, that number stands there. The hover
  of **Post** names both. Post the rest with the next click.
- **Price per unit** in gold, silver and copper boxes. **Quick** wants the money soon and
  goes in front of the cheapest seller when that sells sooner, within your selling rules.
  **Best** brings the most from one listing. It weighs what you receive against the chance of selling and the
  deposits you may lose, and often stands just under a higher seller. **Patient** asks more: a price that likely sells if you post
  again for three days, or one the item was at on half of the last 14 days. Hover a button for its price now and
  the reason. The modes agree when only one price makes sense, and the hint says so.
  If sellers ask less than your minimum, all three ask the minimum and the label above names its setting, such as **Price per unit: Minimum profit 8%**.
  Deposits you already lost do not raise it.
  Type your own price to clear the highlight. Changing the quantity or duration keeps your price and
  updates **Sale chance**. Pick a mode or another item to go back to suggestions.
  **Check price** reads the listings again. A price stays fresh for 5 minutes.
- **Duration** offers 2, 8 or 24 hours on WoW Forever and 12, 24 or 48 hours on Retail.
  Hover **Best** to see how long the selected item will be listed. Best compares expected deposit
  losses and picks a longer post when the difference is small. It picks the longest time without
  a sales estimate. Your choice here is kept for the next posts.
- **You receive**: the price times the quantity, less the auction house's cut.
- **Post** creates the auction. It is grey while the auction house cannot take the post, about half a second after a
  price check, and turns on by itself. Hover it for what buyers paid lately, what the units cost you and the
  warnings for this item. With nothing selected the button reads **Post next**.

- The [selling rules](#selling-rules) apply to every item alike: the price floor, the reserve, units per
  post and the listing cap. The quantity filled in follows them, and the hover of **Post** says when a part
  stays in the bags. You can type another quantity or price. If the post then goes beyond a limit, the button
  reads **Approve once** and its hover names the limit. The click posts that item once and changes no limit. If the
  price or the quantity changed since you looked, nothing is posted and the button asks again. Post all, the mouse wheel and the keys never go beyond them.
- **Post next** posts what the bar shows: first the items you bought to resell, then everything else under **For sale** that
  has a price, from the top of the list. In Classic the button reads **Post next bought** and stops after the purchases.
- **Post all** also handles other sellable bag items. It is on a [key](#key-bindings), in Simple mode and
  in Classic. Both queues protect shopping stock,
  items directed to a merchant and active transfers. Disenchant
  purchases require an explicit auction choice before posting.
- **Post AH-worthy** (Classic) is Post all without the items whose Best is **Vendor**: only what the
  auction house pays more for is posted, and the rest stays in the bags for a merchant. Items with no
  auction price yet are posted (nothing says a vendor pays more).

How the two posting queues work:

- **Each click:** posts the units of the first ready item across bag stacks, within the client's
  posting limit and your [selling rules](#selling-rules), at the suggested price, using a fresh local scan
  price immediately when available. Checks of unrelated items do not occupy the connection first.
- **When no item is ready:** the click prepares missing prices as a bulk queue (*Reading the current
  prices of the items to post*). A single-item Check price takes priority over remaining bulk work.
  Click again when a price is ready; the game allows one post per hardware click.
- Opening Selling alone does not start a bag-wide price search. Use Check price, Check all or one
  of the posting queues when you want that work.
- **Below the floor:** the item is posted at the floor, or skipped with **Wait for a better price**
  under **Settings → Selling**.

Selling remembers why you bought a deal. When the returns are close, the original strategy
wins. A fresh price check can favor another option if the original sale stops paying or the
alternative pays substantially more. For an item marked **AH / V**, press **Choose AH** or **Choose vendor**
beside the page buttons; **Reset** returns to the automatic recommendation. Until you choose, the item stays off the merchant's list.
The item tooltip and the merchant window say so too. **Vendor (6)** means that you bought six of the units for a merchant
and the rest wait for the same choice.

The **Best** route compares vendor proceeds with auction proceeds at observed market prices.
Raising a suggested post to your minimum profit or global floor does not prove buyers will pay it.
When the market is below that minimum, the tooltip shows market proceeds separately. For an item in your bags it recommends the way **Best** shows,
and a grey line says so when that price is unlikely to sell. Winter Veil goods bought to resell are not held after 30 December: when nobody is likely to pay your price, Best is **Vendor**. When only the usual price is
below it and **Ignore prices above** leaves out a dearer seller, the page names that seller and the setting.

The **suggested price** is one legal step below the cheapest other seller, or the **Undercut by**
of Settings. Prices go to the copper on WoW Forever, gear too.

- **No other seller,** or the cheapest one asks more than the configured maximum-price share: the
  usual price from the scans is used.
- **Never above what buyers paid:** once sales were seen, the price is at most the price a quarter
  of them reached. Asking prices above that rarely sell.
  Resale on Deals and the tooltip's recommendation use this same price, and each says why.
- **No other seller and no price history** (an item that is never on the auction house), in this
  order:
  1. your last posting price of the item;
  2. auxForever's usual price;
  3. your cost plus 25%;
  4. 1.5 × the vendor price, the game's own default.

  This also happens without waiting for a check when the item was not on the auction house at the
  last full scan (up to 20 minutes old), or when the auction house did not answer the check: on WoW
  Forever a search for an item without any lot gets no answer.

  The last two are guesses: they are shown in yellow, and Post next and Post all skip them.
  Check the price, change it if needed and press **Post**. Every price you post is remembered for
  the next time.
- **The floor** is the highest of:
  - the price that returns what stock bought through Forever Flip cost you, plus your
    **Minimum profit**, after the cut;
  - the **Price floor** under **Settings → Selling**.
- **A confirmation from the game** (for example, the price is far from the market): the status line
  says so and the next **Post** click confirms.

## My auctions

Your active auctions, with:

| Column | Meaning |
|---|---|
| Qty | Units in the auction. |
| My price | Your unit price. |
| Cheapest other | The cheapest listing of another seller, after a check. |
| Status | **Lowest**, **Undercut**, **Only yours** (nobody else sells the item; with a * the last full scan says so), **Only yours?** (the check got no answer, and the last full scan saw no other seller), **Sold** (the gold is in the mail), **Not checked** or **No answer** (the check got no answer). **Below floor** marks an auction that asks less than the item may be posted at now, with **Flag auctions below the floor** on. |
| Time | The game's remaining time band. For a sold auction, the time until the mail with its gold. |

The foot of the page adds the deposits your open auctions hold. They come back with a sale.

On WoW Forever your auctions in the other house stand greyed under the ones of this house, with the house and how long ago you
saw them, because the game shows only the house you are at. From here they can be neither checked nor cancelled.

Buttons:

- **Check all** over the table (**Check prices** in Classic) checks your listed items one after another, one search per second. An item a
  full scan of the last 20 minutes saw only as many units of as you have listed is marked **only
  yours** without a search: WoW Forever does not answer a search for an item that nobody else sells.
  A lost reply looks the same as that silence, so **Only yours?** and **No answer** are not certain:
  an auction listed after the scan would not show. The next full scan tells.
- The list loads by itself once a minute and after each post or cancel. Classic also has **Refresh**, which loads it now, and **Search**,
  which asks the server for the chosen item's listings.
- **Cancel auction** cancels the selected auction. The item comes back by mail. **The deposit is
  lost**, and the game may charge more for cancelling. Hover the button to see both sums before you click. The loss is booked in the journal once the
  cancel is confirmed (the next list of your auctions, about 2 seconds later, or the "Auction
  cancelled" mail), once per auction; a cancel the server refused costs nothing.
- **Relist cheaper**, behind the **…** button, is there when the chosen auction is undercut and a new post
  would still pay. It cancels that auction; post the item again when the mail brings it back.
- **Cancel undercut** (Classic, Simple mode and a [key](#key-bindings)) cancels the next undercut auction on each click. It only counts auctions
  whose repost price would still reach the item's floor; an auction that could only be reposted
  below its floor is left alone, and so is one that would not bring the **Gain to relist** you set. Items you keep are left alone too, and
  ignored ones you did not buy to resell, because **Post next** and **Post all** would not put them up again.
  Each cancel still costs the deposit. When the items are back from
  the mail, post them again with **Post next** or **Post all**.

When a buyer is found, a chat line under the game's own names the price you listed at, before the auction house's cut, wherever you are:
**Linen Bag sold for 12s 50c.** The game does not say how many units of a stack were bought, so a stack shows the price of one unit and of all. There is no
line for an auction the addon has not seen in your list, and none for a sale in its last minute, which can be a bid.
**Settings → Alerts → Chat lines about my auctions** turns it off.

When an auction is marked sold, the sale is booked once with its real quantity and price. The
profit is calculated against the average cost of your stock. The mail invoice later confirms it
without booking it twice.

## Undercuts (anti-undercut)

When another seller lists your item cheaper than your auction, this page prices every way out and
advises the one that brings the most money. You choose.

Each undercut auction is listed with your price, the cheaper price, the units ahead of yours, and
the advice. The first undercut auction opens by itself; click a row to open another. The card beside the
list shows your listing, the cheapest competitor, how fast rivals answer, when the cheaper lots end and what each way out brings.
The bar under it has a button for every option that is possible now. After you answer one, the next opens, and the button
waits a moment so a double click cannot answer it too. With no undercut auctions the card is hidden.

| Option | What it does | How it is valued |
|---|---|---|
| **wait** | Keep the auction. | The units of yours expected to sell before it ends, behind the cheaper units and your own cheaper lots of the item, at your price after the cut, with the deposit back; unsold units come back and are worth posting again. |
| **undercut** | Cancel (the deposit is lost, and the game may charge more) and post again one step below the cheaper seller. The item comes back by mail; post it from For sale. | The units expected to sell at the new price, less what cancelling costs and the new deposit. Not offered below the item's floor. |
| **buy out** | Buy the cheaper units, so yours is the cheapest again, and sell them at your price too. You buy them [on this page](#buying-the-cheaper-units). | Yours and the bought units sold at your price, less what they cost. Not offered for more than 50 units or more money than one deal may use. |
| **raise** | Buy every other seller's lot below a higher target (the next seller above you less a step, at most the price sales reach), cancel yours and post everything at the target. You buy the lots [on this page](#buying-the-cheaper-units) after the cancel; once they are bought, posting again lands just below the next seller. | The units expected to sell at the target during the new listing, less the lots' cost, what cancelling costs and the new deposit. Offered only when the target is above your price; same limits as buy out. |
| **to a vendor** | Cancel and sell to a merchant (the item joins the merchant's Sell all). | The merchant's price less what cancelling costs. |

**Wait** uses the time left on your auction. Posting again uses the new listing time.
Buyers take cheaper lots first, so every buyer helps clear the queue. Then your lot needs
buyers at your price. **Sale chance** covers the whole lot. The expected number of units sold
also counts partial sales. With no sales estimate, the page suggests waiting unless a merchant pays more. Scans that watched less than 4 hours and saw
no sale count as no estimate.

**Rivals.** Some sellers answer every undercut. How often the item is undercut between full scans
(new lots posted below the cheapest) and how often you answered it in the last day give the rivals'
answer rate; the page shows it when it is notable. It is not taken off the expected units, because the sales were counted while
others undercut.

- **Answer next** answers the next auction whose advice is to act (undercut or to a vendor), one
  auction per click. It passes over a row that says **kept** or **ignored** instead of an advice. The buttons under the card still
  work for it.
- A **!** after the advice marks a price war: you answered three times in a day, or rivals answer
  every 4 hours or sooner. Each round costs a deposit.
- After each full scan your auctions are checked against it without searches (when the scan names
  the owners), and the chat says how many are worth answering.

### Buying the cheaper units

**Buy out** and **Raise** turn the panel into the buy out: units, average price, total and the price you sell them for. The main button at
the right says what the next click does and what it costs. The line beside **Cancel** explains it.

1. A commodity checked in the last 5 minutes: **Buy out** asks the auction house for the final price, and **Confirm** with that price pays it.
   After an older check the page reads the price again first, and you press **Buy 2 for 13s 96c** before **Confirm**.
2. Gear and single items: the page always reads the auctions first. Then each click on **Buy 1 for …** buys one auction, the cheapest
   first, and the panel counts them (**Bought 1 of 3**).

If the price went up since the check, nothing is bought and the page reads it again. **Cancel** stops the buy out until you pay. After **Raise** it
does not bring your cancelled auction back. The buy out ends by itself when its units are bought or nobody sells below your price any more.

One buy out runs at a time. You can open other auctions meanwhile: the main button then reads **Back to the buy out** and buys nothing, and a line in the
card names the item. **Buy out** or **Raise** on another auction stops the open buy out and starts the new one. Units you already bought stay yours. While a
purchase waits for the auction house, only **Wait** works. **Check again** appears
when the last check is too old or got no answer, or your gold or limits do not allow the units.

## Statistics by item

One row per item you have traded through Forever Flip. The page opens on your own results when there are
any. **Market** switches to the [market lists](#analytics) and **My results** back. **This character**
switches to every character of the realm.

| Column | Meaning |
|---|---|
| Bought | Units bought through Forever Flip. |
| Sold | Units sold (auction house and vendor). |
| In stock | Units bought and not sold yet. **Red** when they have been held for 3 days or more without a sale. |
| Profit | Money received minus the cost of the units sold. A dash while nothing has sold. |
| Days to sell | Average days between buying and selling a unit; only for units bought through Forever Flip. |
| Posts sold | Share of your posts that sold, from auction mail (sold against expired and cancelled). Shown after 3 posts. |

Right-click a row with stock when you no longer have the item, because you used it or sold it where Forever Flip
could not see it. After a confirmation the units stop counting as stock on this page, in the totals and in Stock
review. The row leaves the list if none of the item was ever sold. Your sales and the Journal stay, a new purchase
counts only the new units, and **Settings → Data → Bring back** undoes it.

A dash means "nothing yet". Each ending of a gear item ("of the Bear", "of the Wolf") has its own row;
hover a row to see its full name.

When your own results for an item are poor, Forever Flip trusts the scan estimate for that item less,
so fewer resale deals are suggested for it:

- **Unsold stock:** half after a day without a sale, a quarter after three days.
- **Low sale rate:** a sale rate below 50% scales the estimate down by the same proportion, no lower
  than a quarter.

## Analytics

The page shows today, the last 7 or the last 30 days, for this character or for all your characters of
the realm. Four figures stand on top: **Earned** (completed sales of the period), **On sale now**,
**Undercut auctions** and **Deals expected** (a forecast of the current offers). A click opens the page a
figure comes from. Hover over **Deals expected** here or **Profit** under the Deals table to see which
estimates count and how much the profitable and losing deals contribute. 

**Sale chance** sets how much weight to give the sale after the cut and how much to give the stock
that comes back. Unsold stock counts at the merchant price or half the usual price after the cut,
whichever is higher, less the lost deposit.
For example, you buy for 20s, a sale brings 31s after the cut and the deposit is 1s. At 60% the forecast is
**+4s 40c**, with 18s 60c from the sale and 5s 80c from unsold stock, less the 20s. At 10% it is **−3s 85c**. A low
chance of selling can make the forecast negative even when a sale would be profitable. Review rows and deals without an estimate are excluded.

Under the figures:

- **Where your gold is**: gold in the purse, on the auction house, in undercut auctions and in the bags.
- **Earned by item**: the items that brought the most in the period. **By item** opens the full list.
- **Profit by day** and **Sold by day**, for 7 and 30 days, behind **Profit** and **Sold**: what each day brought, a loss
  under the line, or the units sold on it, at auction and to merchants. Point at a day for its figures. Click it to see the
  items sold on it beside the chart. Items are kept for 30 days, also when the sales have left the journal. A day from before
  the update that brought this can have a bar and no items. In Sold by day such a bar is pale and shows the least that was
  sold.
- **When things sell**, behind **By hour** and always for Today: units sold at auction by hour of the day, all days of the period
  together. Click an hour to filter the items beside it.
- **Gold over time**, a choice of the strategy card: the gold of all your characters on the realm at the end of each day, with their
  stock at cost on top, so buying stock does not look like a loss. Units on sale are part of the stock. The stock is written down from
  this version on, so earlier days show gold alone. In Classic, press the coin beside the period buttons.
- **Profit by strategy**: **Current deals** shows what the offers of each strategy would bring now,
  **Purchased lots** what the lots you bought in the period turned into. Click a strategy to open it.

Open **Analytics → By item → Market** for the current auction house. The lists are worked out when you first
open it after a full scan, and a quick scan updates items whose prices it confirms. After logging in or reloading the interface,
press **Update from history** to build the lists from saved prices without a new scan.
Hover a list's name to see what you can do with it.

| List | Shows |
|---|---|
| Bargains | Items selling today far below their usual price. Click one to check it and buy. |
| Popular | Items bought the most every day: the easiest to resell. |
| Cheaper | Items whose price is dropping: wait before buying, sell yours soon. |
| Dearer | Items whose price is rising: a good time to sell what you hold. |
| Buy now | Items usually cheapest at this time of the week: buy now, sell at the time shown. |
| Sell now | Items you hold that are usually dearest at this time of the week. |

Columns: usual price, cheapest today (the best time of the week on the two time-of-week tabs), change, and how many sell a day. The lists fill in after a
few full scans; price changes need scans on two different days, and the time-of-week tabs scans on
at least four weekdays.

## Crafting

Open each of your own profession windows and let the recipe list finish loading.
Forever Flip saves the recipes automatically for this character. Open **Deals → Crafting** and
hover **?** for the import steps and saved count. Run a full scan for material and product
prices. Switch to **All recipes** to include recipes this character cannot craft yet.

| Column | Meaning |
|---|---|
| Materials | Cost of the materials. Each material costs the cheapest of its usual auction price, a merchant's price and making it with a recipe you have learned. |
| Product | What one craft brings: the usual auction price of the product after the cut and the deposit, or its vendor price, whichever is higher. |
| Profit | Product minus materials. |
| Est./day | Measured sales of the product per day. |
| Sale chance | The chance that the products of one craft sell at today's price in the listing time Selling picks. Only a vendor is 100%. |
| Sell to | Auction or vendor. |

The table counts one craft. Select a recipe and the line above its materials says how likely the whole batch sells, for example
*Sale chance 71% for all 200 in 2 h*. Hover over that line for the chance in the longest listing time and the price below which the products bring
less than their materials cost. Classic 3.5 shows all of it under the table. If you make a material
yourself, the list shows it as **make** and adds what it is made of.

A merchant's price is the one this character saw in a merchant window. Profession supplies sold in any quantity
(threads, vials, flux, dyes) have WoW Forever's price built in, less the discount merchants give you. Forever Flip reads that
discount from the supplies of the last five merchants you opened and takes the smallest, because reputation counts only with its own
faction. Other merchant reagents not seen yet are estimated and marked so. Transmutes and Mooncloth are never
counted as a way to get a material: their cooldown cannot supply a run of crafts.

Item and recipe tooltips warn when the market is flooded (twice the usual units listed), has more
sellers than usual. A price that fell 15% since the scan before is told in grey as news: after a fall most prices rose a
little again. The warnings come from your own full scans of the last day.

If a material has no price yet, the row shows `?`: it needs a full scan or a merchant that sells it.
If auxForever is installed, its prices fill in materials Forever Flip has not seen.

**Only with a profit** under the list hides the recipes that bring no more than their materials cost.
**All professions** opens a menu to list the recipes of one profession. Recipes on cooldown are left out until they are
ready; **Show recipes on cooldown** in the same menu lists them with the time left. The button is there when you have recipes of two
professions or one on cooldown.

### Quality ranks on Retail

Open each profession once, and Forever Flip asks the game which ranks you can make with which materials. Do it again when you learn a specialisation or change your tools.

The list shows each recipe in the rank that brings the most gold, with the cheapest materials that reach it. That can be a mix of two ranks of the same material. The rank stands behind
the name. Hover over the recipe for the profit in every rank.

**Gold a point** is what one point of concentration adds to the best craft without it. Sort by it and spend concentration on the recipes at the top. Concentration comes back slowly, so Forever Flip
never picks it for you: a dash means it adds nothing.

Select a recipe and click **Best rank** to go through the other ranks, with and without concentration. The materials, the profit, the plan, **Buy materials** and **Restock** are those of your choice
until you come back to **Best rank**. The button is there when a recipe has more than one way to make it.

Multicraft, resourcefulness, finishing reagents and crafting orders are not counted. Enchants are left out when the game names no item for them.

### Buying the materials

Select a learned recipe and enter the number of **Products**. **Buy materials** also opens for
a recipe that loses gold. Hover over a disabled button to see which requirement is missing.

1. The window lists every material of the plan: **Need** for all of it, **Have** and what to **Buy**. Rows without a tick are
   not bought here, because you have the material or a merchant sells it for less. If both sell a material, its row names the
   other price too, and in orange when that one is lower. The button on the row switches between them.
   Compare what you have with the **Buy** amount. Change the quantity or turn off
   materials you intend to get elsewhere. Raise **Products** if your bags already cover the plan.
2. Set **Price limit** to the plan price, **+10%** or **+25%**. Set **Buy order** to plan order,
   cheapest first or dearest first. The window remembers both choices.
3. Check **Total** and **Maximum** against **Available**. The button names the next purchase, such as
   *Buy Silk Cloth (1/4)*. If the quote changes, check the new price and quantity. For commodities, review
   the total and click **Confirm purchase**. **Stop** keeps your quantities and switches. The shopping list
   stays unchanged.

### Keep a product in stock

Choose the recipe in the game's profession window and type a number under **Keep in stock** in the [panel](#profession-window) beside it.
Forever Flip then counts the product in the bags, bank, mail and auctions of all your characters on the realm. With fewer
than that, **Advisor → Plan** says how many products are short. On **Deals → Crafting**, with no recipe chosen, the materials button
reads **Restock (N)** and opens the purchase window for the materials of all the missing crafts. Nothing is bought or crafted without your click.
Clear the number to stop.

## Levelling a profession

In **Deals → Levelling**, choose the profession, a route (cheapest, balanced or fastest) and the skill you
want to reach under **Target**, then press **Plan**. **From** holds your current skill; type another
number to plan for a character that is further on. It lists what to craft for each stretch of skill, what to learn on the
way and what the materials cost at today's prices. **Materials** shows what you need.
**Buy materials** opens the same [purchase window](#crafting) for the whole plan.
**Product** is what the products of one craft bring after the auction house's cut and the deposit, so you can compare it with **Each**.
**Sale chance** is for everything the step makes. A step counts only what the steps before it leave in your bags.
Crafts are averages. The number in brackets is enough 49 times in 50.
The materials are counted the same way: choose one under **Materials** in the Modern look to see the recipes that use it and the
**Reserve for unlucky crafts** the plan adds.
Cooking and Mining are there too. Mining ore raises the skill as well, so you may need fewer bars than the plan says.
Open a trainer's window once and the plan uses that trainer's price and name, for all your characters of the faction.
Transmutes, Mooncloth and other recipes with a cooldown are never steps, because you cannot make them in a row.
Scan the auction house first.

## Journal and profit

The third-level menu under **Analytics → Journal and profit** offers **All**, **Resale**,
**To vendor** and **Bids**. The selected view is remembered. Won bids have their own view even
when the item can later be sold to a merchant; purchases using different strategies are not
merged into one purchase lot.

- The line under the table sums the last 7 days: spent, received, profit on closed sales and stock not
  sold yet. It counts the daily totals, so a busy week is not cut short by the 500-entry journal.
- Choose a purchase to read its own history in the same line: what it cost, the deposits lost, what sold
  and what is still in stock.
- What you craft or disenchant takes the cost of its materials along. Materials used up say **Used** in the Profit column and make neither a profit nor
  a loss of their own. Choose the row to see what they became, and the row of the product to see what it brought. Materials the addon
  never saw you buy, such as gathered ones, cost nothing.
- **Unknown purchases**, if any, with **It was bought** and **Not bought** to settle them.
- The latest entries of the journal: purchases, auction sales, vendor sales, posts that came back
  unsold and failed purchases.
- **Export CSV** opens the whole journal as CSV text. Press **Copy text**, then Ctrl+C, and paste it into a
  spreadsheet. `/ff export` does the same.

**Remove purchase** takes a purchase you never made out of the books. Choose it in the table; in Modern the button is behind **…**. The addon
asks first. The units leave your stock, and what you sold since gets its real cost and profit. Things you crafted from the item since
keep the cost they had. A purchase older than the
journal, or one that went into a craft or a disenchant, cannot be taken out. Sync does not remove it from the website's journal.

**Next character** and **All houses** choose whose trades and which auction houses are listed.

The journal keeps the latest 500 entries per character.

## Price history window

Right-click an item in a Forever Flip table, including Deals, to open its price history.
On Crafting and Levelling, right-click a recipe for its product or a material for its own
prices. In Modern, left-click a material in the detail panel to open the shopping list.
An existing entry keeps its settings. New materials open as drafts with a suggested quantity.
Drag the title bar to move the window and order book together.

The window starts on **30 D**. Choose **7 D** for the past week or **24 H** for hourly prices; the charts on
the pages keep their own choice. Hours use local time. Price days are UTC days, because
they are shared with other players and the site; your own profit is counted by your own days. The market reference keeps its 14-day window;
hover it for every figure.

In Modern the curve is the price of each hour or day; a missing stretch has no price. Rest the pointer on
a day for its lowest and usual price, the units listed and the source, such as Auctionator, which fills
up to 14 days that Forever Flip has not seen. **Buy time** and **Sell time** show the best hours, and
**Sales** the units sold.

Left-click another of these names to lay its chart over the one shown, and right-click a name to remove it. The
last chart stays. Green marks the cheapest price, yellow the dearest and teal the units sold. The units have no scale
of their own beside prices, so rest the pointer on a day to read them. The charts stay together until you
choose another item. The charts under the tables work the same way.

Classic draws bars instead: yellow for the usual price, blue for the lowest, green for units sold and
purple for Auctionator lows.

**Best time to buy** and **Best time to sell** show when the usual price was lowest and highest
in the selected period. If only lows are available, the window compares those and labels the
source. With one price or no variation, it says so.

**Best time to post** is a separate forecast based on recurring price patterns. When your own
scans are sparse, Sync can supply enough history for a preliminary **Site estimate**. Changing
the chart period leaves this forecast unchanged.

The card over the chart shows the cheapest price of your last scan, the usual price, **Est./day** at that price beside all
the units sold a day at any price, the days
to buy and sell, how soon a unit sells and how far the price swings. **Listed now, by price** on the right
is the order book of your newest price check or scan, with its age: click a price to add all units up to it to your shopping list.
Scroll it with the mouse wheel or the bar beside it.

A price in red is fake: over 3 times what the item usually costs, long cost or sold for. Almost nobody buys at such a price, so
Deals and the Sell page do not go by it. The line under the list names the limit.

Close the window with **X**.

## Advisor

The Advisor says what to do next with your money, your stock and your time. It buys, posts and
cancels nothing: it shows where to do it.

- **Plan.** What to do now, the most gold a minute first: buy the deals found, post your items, sell
  junk to a merchant, repost undercut auctions, sell stock that loses value, craft profitable
  products, make what is off its cooldown, turn essences into their other form and restock what you [keep](#keep-a-product-in-stock). Cooldowns count for all your characters
  of the realm once each has opened its profession window; the hover names the ones still running. **Gold**
  is what doing it gains: the profit of a purchase; for posting and losing stock, what the auction
  house pays above a merchant; for junk, what the merchant pays less what it cost. Hover a line to
  see its largest items. Click it to choose it; the button in the bar goes there. **Good day to sell** names items that usually sell dearer at this time of the week. Under them,
  **Best buys for your gold**: the deals with the most expected money per day that your gold covers,
  leaving out items that have lost you money before. The plan opens the relevant page for each action.
  Sniper and price-learning controls are in Settings, where their current values and explanations are
  kept with the other scan and posting rules. On a hardcore realm, the plan also offers the Hardcore
  limits preset.
  **Turn essences** says how many lesser or greater essences to buy, what to make of them and the price to post at, when that pays after the cut and
  the deposit. It needs prices of the last hour and seen sales of what you make, and it buys no more than a day's sales. Its click opens Buy
  with the quantity filled in (the Classic 3.5 look searches the name only). You turn the essences yourself, away from an open mailbox, merchant or trade. The journal then moves what
  you paid to the ones you made.
  The small line under each action says why it is there. Before the first full scan the plan starts with
  **Run a full scan**, because the other advice needs prices. Beside the plan, **Trading budget** shows
  your gold, what is left of the visit budget and what one deal may use, and **Stock** counts what is
  for sale, listed and undercut.
- **Stock review.** Every unit you bought and still hold, against the market now: where it sells
  (the price For sale would post; orange when
  the market is below your minimum), what that brings or loses, the days the market needs to take it,
  and what to do: **Sell now** (below its cost and slow, or nothing sold for 3 days), **To a
  merchant**, **Slow: price lower**, **Wait** or **Hold**. Choose a line and press **For sale** to open the item there. Stock bought from the shopping list or to disenchant is
  not listed.
- **To learn.** WoW Forever only: the recipes your skill already allows, the most profit a craft first. It shows what learning one costs, at a
  trainer you visited or for the cheapest recipe on sale, who teaches it, and after how many crafts it has paid for itself.
  Dishes made only at an Iron Oven, and what is made only at a Molten Foundry, appear once you know the recipe that builds it.
- **Houses.** Items cheap in one auction house of your realm and selling in another by 20% or more,
  after the cut of the house you sell in. Scan the neutral house of a goblin town too to fill it.
  **Seen** says how old the buy price is; one older than a day is grey and listed last.
- **Rivals.** Sellers who were the cheapest when you checked the price of your items, on which item,
  and how often they were under your last price in the last 7 days (**Watch** from the first time).
  Hover a seller for all their items. Choose one and press **For sale** or **My auctions** to open the item
  there; **Ignore seller** is behind the **…** button. One who did it 5 times or more is marked
  **Do not fight**, and For sale and Undercuts warn you while that seller is the cheapest.
- **Warehouse.** What your characters hold who sell at the same auction house (bags as they change, the bank when it
  opens). On WoW Forever those are the characters of your faction on the realm, on Retail also those of connected realms. Bound items are left out. A
  deal on an item that has lost you money before says so under the Deals list.

What to gather, and merchants that sell an item a few at a time, are on [Farm](#farm) now.

After a login, the first mailbox visit ends with a line on the Forever Flip chat tab: what sold and
came back while you were away.

Crafting no longer uses a separate Advisor queue. Enter the number of **Products** on Crafting and
press **Buy materials** there. Levelling has the same in-place action for the whole plan. Selling
settings apply globally to all items.

If you already have plans from an account-enabled build, remove them one at a time. Right-click
the plan header or an item row and confirm **Remove**. This hides the row locally and survives Sync
refreshes. Right-click a `site` row in Stock review to hide that stale stock entry. These actions do
not delete prices, sales or journal history, and they do not change the plan on the website.

## Farm

Farm says where to spend the time you have: which ore, herbs or cloth to gather in which zone, and which merchant sells goods that bring more at
the auction house. It opens anywhere, through the minimap button or `/ff show`, because farming starts away from the auction house. In the Classic 3.5
look a small window opens there with the same pages.

The entry is marked **NEW**, because much of Farm has not been tested in the game yet and mistakes are possible. The tooltip of the entry says so too.

The columns are those of Deals: units, what one costs, what it sells at, profit, Est./day, Sale chance and a status. Choose the time under the table:
**20 min**, **1 hour** or **No limit**. For a timed run Farm takes off the way there and three minutes for posting.
With **No limit** you compare an hour of farming. Both Gather and Where to go use that choice.

Prices, Est./day and Sale chance come from your scans. After a full scan an open page shows the new ones within about five seconds, and goods that stopped paying leave the list.

- **Everything.** Gathering and merchants in one list, the best first. Its number is Gather and Vendors together, and the line under the table says how many of each. What is already
  in your bags is not here: Selling lists it for posting, and Analytics counts it under **In bags, for sale**. **Where to go** compares the zones, **Which server** the prices of the servers where you have a character,
  and **One trip** draws the best way through a merchant, the loop and a mailbox.
- **Gather.** Each material in its best zone, and mixed loops when they pay more. **~** marks a careful first figure. Your own runs replace it minute by minute, in
  full after an hour of farming that material in that zone. A material your skill cannot gather yet stands grey with the skill it needs.
  The hint says when a recipe of yours makes more of it than selling it does.
  On WoW Forever the first estimate counts two herbs per plant for nine herbs with enough recent records. It counts one for the others and leaves Black Lotus out.
  Your own finds can add it. A material with no known places adds nothing to the first estimate.
  Retail needs three separate stops for a first estimate. It divides 120 units an hour equally among materials on the route.
  This starting figure is a rule of thumb. A run or a recent shared measurement can give you a figure sooner. The tooltip totals up to three qualities and prices each separately. A zone known only through Sync can enter the plan when two players confirm a place there.
  Your own finds can enter it before a reload.
  The **~** beside travel time means Farm used other players' flight records or the distance. Your own flight time takes over in that direction.
- **Vendors.** Goods of merchants that sell for more than they cost, with the merchant, the zone and what was last seen on the shelf. Only what you or two other players
  saw in stock is in the sum. With **Count my gold** on, only what you can pay for is counted. **Start run** [leads you to him](#a-run), and while you farm the button says
  **Add to run**.
- **Map.** Every known place of ore and herbs, and the page on which you [draw a route of your own](#the-map-page).
- **Run.** The runs that are not finished, the one under way first. Choose one, and under the runs stands what it brought or what you are on the way to buy.
  **Delete run** takes it off the list, here and in My runs. What you farmed on it still counts for the rate of the zone and on the Loot page. **Undo** brings back the last 20 you
  deleted, until you reload or leave the game. One that was under way comes back paused.
- **My runs.** The last 100 runs and visits to dungeons: what was expected, what it was worth and what it really sold for. Sales of all your characters count, never for
  more than the run brought.

**Analytics → Loot** lists everything you looted in the last 30 days by itself, with or without a run: from veins, plants, enemies, chests, quests and fishing.
What you bought, traded, crafted or took from the mail or the bank is left out.

### What the estimate uses

Farm times the whole trip. Your hourly rate uses only the time and loot in the destination zone, leaving out pauses, merchant visits and mail stops.
Finish a run after at least a minute there. A loop with empty stops changes the estimate and stays in My runs. Waiting without a stop or a find teaches nothing.
A route through several zones stays in My runs without changing the rate of any one zone. After eight weeks without a run for a goal in a zone, Farm starts estimating it again.

Hover over the line under **Gather** to see how much of the first hour you measured and how often your stops paid off.
With reports from at least three players in the same market, the starting figure is halfway between the usual starting estimate and the median of those players' hourly yields.
Where no starting estimate exists, Farm uses the median alone. Each minute of your own runs replaces another sixtieth of this figure.
Empty stops already cost time, so Farm does not take them off again. After 30 stops your own success rate takes over on the card.

**Fishing and Skinning.** If you have the profession, open **Gather** in the zone and hover over the line under the list.
On WoW Forever, the hint can name fish or hides players found here. On Retail, the fishing journal supplies examples in five Midnight zones and six zones of The War Within.
Where the journal lists a preference, the hint suggests open water or pools. Four Midnight zones also name a lure for a beast. Each lure needs its own spot.
Other zones appear after your first unbound catch or hide recorded in the last 30 days. Skinning needs the profession. Start a run to measure the hourly value at your prices. Farm records the zone only, so the card has no loop of fishing schools or beasts.
The loot window identifies fishing. For hides, Farm uses the leather on a creature, so it cannot always tell a normal drop from skinning.
These goals stay local even when you share other farm data.

### A run

**Start run** puts a card in the lower right corner of the screen: an arrow and the distance to the next stop, the worth of the loot and the gold an hour. **Skip stop**, **Map**, **Pause** and
**Finish** are on it, and **Smaller** leaves one line. Drag it where you want it and it stays there, also after the game restarts. It asks when your bags are full, when the time is up, when a merchant of the trip has what you came for, and when
far more stops are empty than usual, which often means that somebody farms the same way. A run survives `/reload`. When you leave the game it pauses and keeps its loot.

**Start run** also opens the **Run** page. Starting another run does not end the first: it is paused with what it brought, and **Resume** takes it up again. Up to five runs wait
like this, and the oldest is finished when a sixth would join them. The same material in the same zone goes on with the run you already have. A run belongs to the character who began it. On another one
**Resume** starts the same run anew, and the first one waits on the **Run** page.

A merchant is a run too. **Start run** on **Vendors** points the arrow at him, and after him at the auction house, where the run ends. Start farming on the way and both become one run: the
merchant first, then the farming. **Add to run** puts him on the run you are on, and several merchants come nearest first. Buying still needs your own click at his window.
There the card goes through **Buy here, sell on the auction house** of the merchant window from the top: the same goods, quantities and sums, and beside his name what all of them bring for the gold you
have. **Buy** or **Skip** leads to the next one, and what you buy in the window leaves the card too. On the way the card says **maybe**, because it knows only the list and your last visit. The
window also lists what the run came for when it brings less by now than it did at the start.

The loop goes through as many places as your time allows, because a vein comes back somewhere else in the zone. **Leave out** takes a stop you cannot reach off the loop.
The light lines between its stops are straight and only show the order.

**Empty stops.** A zone keeps up only some of its veins and plants at a time. Teldrassil has 14 places for ore and about 3 veins, so about one stop in five has something, and the tooltip of the marks on the
card says how many that usually is. No addon can read the dots that Find Minerals puts on the minimap. So when you stand within 15 yards of a stop and gather nothing, the card says **Empty? Next in 4 s**, counts down
and points at the next one: after 4 seconds with Find Minerals or Find Herbs on, after 10 without. It waits while you fight, while you mine, and for 45 seconds when your pointer was on a vein there.

- You need not ride up to a stop when the minimap shows nothing there. **Skip stop** counts it as empty and goes on, and **Farm run: skip the stop** under **Options → Keybindings** does the same with a key.
- A vein you find after the card went on counts for that stop, and the empty one is taken back.
- After three return visits, the map dot can show the median time between your finds. It uses up to seven intervals of one to 60 minutes during this session.
  It includes time you spent elsewhere, so it cannot tell you when the next vein or plant will appear.
- **Leave empty stops by itself** in **Settings → Farm** turns the countdown off.
- **Hide the card in combat** in **Settings → Farm** takes the card off the screen during a fight. The run goes on.

**Another layer.** When a whole loop was empty, or far more stops in a row than usual, the card names a better zone if there is one and, on WoW Forever, offers **Other layer**. A busy zone runs in several copies
side by side, and each has its own veins. The game alone moves you: join the group of someone on another layer, and click the message it shows over the chat. It waits while you fight. **Ask in General** writes
the line shown on the card into the General channel, one line per click and not more than once in two minutes. An addon cannot see which layer you are on, only that it changes. Then the loop starts again at the nearest stop.

On WoW Forever the arrow leads over ground you can walk: round cliffs, walls and lakes, up the slope that can be climbed, through the mouth of the cave. The distance is that of the way, and the last line of the
card names the next thing on it with the yards to it: **Climb starts**, **Cave entrance**, **Way out**, **Water**, and the ship, zeppelin, tram, lift or portal to take. It swims only when going round takes
much longer. When you leave the way by more than 25 yards, the addon looks for a new one from where you are. The small card has room for the name alone, and shows it in the last 100 yards.

The way is the bright green line on the Farm map, the game's world map and the minimap. It knows the ground, buildings, caves and rocks of the game's own map files, but no doors that need a key, no enemies and no
jumps, so a shortcut you know may be quicker. To some caves it finds no way. Then, on another continent, and everywhere on Retail, where you can fly, the arrow points straight at the goal.

### The Map page

It opens on your zone with every known place: ore is blue, herbs are pink. The list beside the map has the same marks. **Left click** goes into the zone under the pointer and **right click** goes back out to the continent and the world, as on the game's own map.
There each zone shows how many places it has, and the list beside the map names those with the most. Click a material in the list to see it alone.

The **mouse wheel** zooms in at the pointer, up to almost five times, and out again. Hold the left button and drag to move the enlarged map. Dots keep their size, so places that stand close together come
apart. Another zone opens whole.

- **Only what I can gather** leaves out the places your Mining or Herbalism is not enough for, and the count says how many that is. Turned off, they show faint.
- **Merchants** stand on the map as squares with a bag, those of your side only. A large golden bag has goods that bring 5 silver or more in all, 10 gold on Retail, or something from your shopping
  list. A small golden one brings less, and a grey one has nothing for you now. Point at one for his goods, what they cost and what they bring. It is the list his window shows under **Buy here, sell on
  the auction house**, by the same rule: a good counts when it brings a profit and sells at least once in two days, or once in ten days when one piece brings 5 silver or more. What you already hold, your gold
  and the lots he sells in count in both. Several merchants with the same good are all golden, while the Vendors page names the best one.
  When his window does list more than the map, he has something no list knew of, because Blizzard adds goods and nobody had told of it yet. The map keeps everything you saw in a window, also what does not pay yet.
  Until you have opened a merchant once, his card says **Nothing known here pays now** instead of **Nothing here pays now**.
  A click on a golden bag opens him, and **Start run** leads you there. **Places** under the map has **All**, **Ore**,
  **Herbs** and **Merchants**; with the last one the list beside the map names those who pay. In a city the page opens on its merchants.
- **Build route** lays a route through the whole zone on the map, by what **Places** is set to: **Ore** or **Herbs** alone, **Merchants**, or **All** of them together. With one material chosen in the
  list it takes that one. The route starts at the stop nearest to you and leaves out what your skill is not enough for and the stops you left out of the loop. Of the merchants it takes only the large
  golden bags, and of several with the same good the one who brings most, because you would buy nothing at the next. Press it again after you change **Places**, and the new route replaces the old one; **Undo** brings the old one back. **Start run** then leads you along it: to a merchant once, with
  what to buy there on the card, and around the veins and plants again and again. Merchants alone are visited one after the other, and then the arrow leads to the auction house.
- **Your own route.** Click the places you want in the order you want to ride them, or change what Build route made. Another click takes a stop off, **Undo** goes one step back and **Clear route** starts over. The route may
  go on in another zone: right click out, go into the next one and click on. It holds 500 stops and stays when you leave the game. With more than 30 the map numbers every tenth. **Start run** follows it, and in My runs
  **Run again** takes the same way.
- **Show loop** draws the loop the addon would take, and **Change route** makes it your own route to edit.
- **Map** on the other pages and on the card of a run opens this page on what you came from: a loop, a merchant, or the run with your next stop in white. **All places** goes back to
  everything.

### Cloth in the new zones of WoW Forever

The stops mark where players looted enemies. Look around the stop for the same kind of enemy. The map shows the estimated chance of cloth per kill and how many solo kills players recorded.
Farm takes empty bodies into account. It starts with one enemy a minute and keeps the lower of the local estimate and its usual estimate for that cloth.

| Cloth | Zone | Enemies to look for | Levels | Solo kills |
| --- | --- | --- | --- | ---: |
| Linen | Zephras Isle | Al'Aketh Brawlers, Stormchasers and Bandit Highwaymen | 8–11 | 157 |
| Silk | Riverglades | Redridge Brutes, Scouts, Mystics and Trappers, Twilight Neophytes, Raiders and Shadowmancers | 35–40 | 329 |
| Mageweave | Riverglades | Eastsea Musketeers and Buccaneers, Twilight Champions | 41–44 | 98 |
| Runecloth | Mount Hyjal | Ashen Acolytes and Fleshflay Raveners | 56–58 | 86 |

### Places on the maps

On WoW Forever, point at a dot to see where each material came from and the date of the list. **Seen nearby in WoW Forever** means a player recorded that kind of vein or plant
within about 40 yards. **Classic records only** means the place comes from the older game and the list has no such find nearby. A report of tin says nothing about silver at the same spot.
Of 18,028 places, 7,756 have a recording for at least one material. Another 519 have a nearby sighting only.
**Spotted nearby in WoW Forever** means someone came close to the same kind of vein or plant. Farm has no record of gathering it at that spot.
The other 9,753 places come from Classic alone. Mount Hyjal, Zephras Isle, the Riverglades and Shen'dralas have 795 places, all from recordings.
The recorder kept where the player stood to a tenth of a percent of the map, so a dot can be a dozen yards from the vein. Your own find within 30 yards moves the dot and the arrow there.
It counts once even if Sync brings back the same place. On Mount Hyjal, Heavy Thorium needs **Mining 300**. Demonsage and Marefoil need **Herbalism 300**.
Farm has eight places for Heavy Thorium and two for Demonsage there. Choose Herbs with Herbalism 300 to see two areas to search for Marefoil. The hint disappears once Farm knows a spot. Your own finds, shared finds and places from an installed Questie can fill the gaps.
A loop needs three stops. A cluster of nearby places makes one stop.

On **Retail**, the map starts with 436 places from VoidLayer. **Reported in Retail** means a player reported that material nearby.
Farm also recognises materials on 102 maps without bundled pins. Open the map and choose Ore or Herbs to see which materials you could find there.
Self-grown and transplanted herbs count in Loot. They add no wild spots and teach no gathering rate.
The list date tells you when the data was prepared. A dot cannot tell you whether the material is there now.
Farm builds a loop from the places it knows, including your own finds, reports from two other players through Sync and places from [other addons](#other-addons).

| Zone | Ore places | Herb places |
| --- | ---: | ---: |
| Eversong Woods | 7 | 8 |
| Voidstorm | 32 | 29 |
| Harandar | 2 | 15 |
| Zul'Aman | 108 | 92 |
| The Coiled Isle | 67 | 30 |
| Slayer's Rise | 10 | 9 |
| Atal'Aman | 10 | 9 |
| Eastern Plaguelands | 0 | 1 |
| Ohn'ahran Plains | 0 | 2 |
| The Azure Span | 0 | 1 |
| Thaldraszus | 0 | 2 |
| Hallowfall | 0 | 2 |

In Harandar, start with herbs or a mixed loop. Ore alone needs at least one more stop.

The world map on **M** shows every place of ore and herbs in the zone and its merchants, and during a run its loop and the way to the next stop over them, with the other places fainter. Without a run it shows the route you are drawing.
The button with the pickaxe in the upper right corner of the map hides all of it with a click and brings it back with another. A right click chooses ore, herbs, merchants, the run alone or nothing.
Merchants are the bags of the Farm map: large and golden, small and golden, or grey. Point at one for his goods, what they cost and what they bring.
The minimap shows only the stops of the run until you choose more, and never merchants. The filter menu of either map has its choices under **Forever Flip**, **Settings → Farm** has a row for each map, and both have
**Only what I can gather**. It goes by each vein: a small vein of thorium needs Mining 245 and a rich one 275, so at 250 the loop passes only the small ones. A dot says where something can appear. An addon cannot see whether a vein is there now. In dungeons, battlegrounds and wherever the game hides
positions nothing is drawn.

### Where the merchants come from

The game tells an addon what a merchant sells only while his window is open. So Farm comes with a list for each game, with the goods that can be bought for gold alone.

- **WoW Forever: 907 merchants.** Players' records back 11,193 of 11,870 offers. Farm checks the lists against forever-db, ForeverDB, Polestar and EG Link. The rest is named by AllTheThings for WoW Forever, or by two
  databases of the old game that were made apart (CMaNGOS and VMaNGOS), and then only for a merchant somebody has met in this game. Merchants stand where players met them.
- **Retail: 428 merchants.** AllTheThings names them, and each is compared with the database of TrinityCore. A merchant whom the two put in different places is left out. So are merchants of zones that look
  different after later quests (Darnassus, the Undercity, the old Silvermoon), of garrisons and class halls, and those who sell only on some days. AllTheThings keeps recipes, clothes and other
  things worth collecting, so everyday goods are missing until you open a merchant's window.

**Status** says how sure it is. **In stock** was seen by you, or by other players where he never runs out of it, and counts in the sum. **Maybe there** was seen too, but he has only a few at a time and one may have
bought them. **Not seen** means Farm lacks a reliable record or the records disagree about a limit. The last two are not in the sum.

Prices are those of the game's own item data, less the discount you have with merchants, as on Crafting. What you see at a merchant always stands before the list, with his price for you and what he has
left. Where the sources name different numbers of a limited item, Farm counts the smaller one. For 21 limited offers on WoW Forever, players saw up to five at a time.
That is an upper estimate for the shopping list. The time of the next delivery stays unknown. A few merchants walk far from where they start. Farm says so when one of them is the best, and names another
who stands still if there is one.

The list can still be wrong about one merchant. Open his window once, and an item he does not have is marked **not sold** there for 30 days. An item that has sold out leaves his window too, so what he
has only a few of is marked **sold out** instead.
Where the list has no delivery time, Farm says it is unknown. If you see the item sold out and then back in stock three times in one session,
Farm shows the median wait for that item at that merchant. It keeps up to seven intervals, each between one minute and six hours.
Only a complete window with the item visible counts. The item could have returned before you looked again. The figure clears on reload.

### Other addons

Farm needs no other addon. When one of these is installed, it is read as well:

- **GatherMate2** and **GatherLite**: the places you have in them, on WoW Forever and on Retail. They draw their own dots on the game's maps, so Forever Flip shows these places only on its
  own Map page.
- **Questie**: places of ore and herbs, more of them in Mount Hyjal and Zephras Isle, and merchants that are new in WoW Forever. A merchant only Questie names stands after those of the
  list and is not in the sum until somebody has seen him.

Only places the addon does not have yet are added, and the tooltip of such a dot says **Known from** with the addon's name. Nothing of theirs is saved or sent. **Use other addons' places** in
**Settings → Farm** turns this off.

### Sharing runs and stock

**Share and see** starts off. It tells other users the zone and goal while you gather there and what a merchant has left when you open his window.
Riding to the zone, pausing and visiting a merchant leave you out of the count. Your place, gold and bags are never sent. The game itself puts your character name on every addon message; Forever Flip does not show or keep it. In return you see how
many others farm in a zone and what merchants had. What one player reports is shown, and counts once a second one confirms it.

The status for a gathering goal counts players who reported looking for the same goods. A mixed loop overlaps ore and herbs.
When two or more players report an overlapping goal, Farm lowers the estimate by 8% per player, up to 60%, and marks it **~**.
This is a rule of thumb. The channel cannot tell who is on your layer or how many people play without sharing.

Sync has a separate switch, **Share farm data publicly**. It sends merchant stock with your realm and faction and, after the week ends, new gathering places and time by zone and hour.
**Also share weekly yields publicly** starts off even if you already share other Farm data. Turn Farm sharing off and back on to see the choice.
It includes completed weeks still saved on your computer, with zone, goal, run count, seconds spent there, stops, successful stops and quantities of target items.
It takes two runs and ten minutes for one goal in one zone in a week. Each upload is public on GitHub under your GitHub name.
The three-player minimum applies to estimates in the download. You can receive them with both switches off.

## Settings

In the Modern interface, open **Forever Flip → Settings** and choose a page, or type a word into **Find a setting** and click the
one you meant. The field searches names and explanations, in Classic too.

- **Profile** holds the five [trading profiles](#trading-presets) and the numbers they set: the least
  profit and return of each kind of deal, how much gold one deal and one item may take, and the
  smallest profit worth an alert. **Every deal** sets a minimum profit and return across strategies.
  These two raise lower limits and stay in place when you switch profiles. Set either to zero to
  turn it off.
- **Buying** chooses which [strategies](#strategies-in-all) All shows, the [filters for Deals](#filters-for-deals), the
  [kinds of items](#quick-scan) you skip, the Market reset budgets, the [visit budget and vendor safeguards](#limits) and the review rows.
- **Deal checks** holds what an offer must pass before it is listed as a deal. See [Deal checks](#deal-checks).
- **Selling** holds the price floor, the reserve, stack size, the listing cap, undercutting and what For
  sale leaves out. Badges name the page each group works on. See [Selling rules](#selling-rules).
- **Scanning** controls full scans, how many auctions of an item they keep, the sniper and [its limits](#quick-scan), sending a scan to the community and learning from your searches.
  [Scan sharing](#sharing-scans) and the Sync status are on the same page.
  **Clear deals after closing** keeps offers for 3 minutes by default. Change the number of minutes
  here. Reopening the same auction house in time stops the timer. Changing characters or using
  `/reload` leaves it running. **Clear deals on exit** and **Clear deals when switching houses**
  work independently. All three are on by default. They clear offers from **Bids** and **All**
  along with the other deals. **My bids** and the price history used by Selling stay available.
- **Sniper** sets the prices, the units on sale and the kinds of items the [sniper and the quick scan](#quick-scan) look at. The kinds hold for
  Deals too.
- **Alerts** controls the [deal banner](#alerts), sounds, taskbar flash and chat messages.
- **Interface** controls appearance, opening behaviour, the setup window and window scale. **Pixel Perfect**
  uses one screen pixel per design pixel when the window fits. It scales down for a smaller
  display. **Manual** uses the number under it, from 70% to 130%, typed as a percent or as a factor such
  as 1.1. It applies when you press **Save**. If you tuck the window
  behind a screen edge, right-click its header to bring it back. **Lock the windows** keeps every Forever Flip window where you put it.
- **Tooltips** sets the [item lines](#item-tooltips) to **Off**, **Only with Shift** or **Always**, and which
  lines appear. **Professions** there switches the [panel](#profession-window) beside the game's profession window.
- **Farm** sets the [card of a run](#a-run), what the game's maps show, whether places of [other addons](#other-addons) are used, and whether you share runs and stock.
- **Shortcuts** lets you assign [shortcuts](#key-bindings).
- **Data** shows what is saved, ignored items and sellers, the [settings package](#settings-package)
  and reset options. Open **Diagnostics** to see how long each part of a full scan took and why
  offers were rejected. Use **Slow searches** to see what delayed a check. Turn on **DEV**
  to trace clicks, game events and frame timings while reproducing a problem. DEV keeps the
  last 5,000 lines. **DEV MODE** on the left stays through `/reload`. It turns off when you quit
  the game. **Show trace** and **Clear trace** let you review
  and clear the log.

Classic 3.5 has the same eleven pages in the same order, with the opening mode, starting tab and start page
under **Interface → Opening**. It leaves out the options that only the Modern window has.

### Percent and Exact

Every number has two buttons beside its box. **%** reads the number as a share, **Exact** as an
amount: gold, silver, units, seconds or minutes. The line under the name says what the share is
taken of and what zero means.

- **One number is saved, with its unit.** 50g stays 50g when your gold grows; 80% stays 80% of what
  you carry.
- **Limits on your gold** are converted at the gold you have now when you switch the unit.
- **Limits on an item**, such as a profit, cannot be converted, because every item has its own price.
  The box starts empty, and the old limit stays in use until you type a value and save.
- Money accepts `1g 20s 5c`, `20s`, `1.5g` or a bare number. A bare number is silver, or gold in the
  boxes that limit your gold. Where a limit can be lifted, type `no limit`.
- Click **Save** to apply numbers and units. If one box holds something that cannot be read, nothing is
  saved and the box is marked. **Discard** restores the last saved numbers on every page. Switches
  apply immediately.

**Shortcuts**

- click the button next to an action, then press the key, with Shift, Ctrl or Alt if you like. The button shows what
  you hold. Mouse buttons 3 and up, the wheel and a gamepad work too;
- **Allow or forbid selling and posting** starts on **Alt + Left-click**. It also takes a key, or a left or right
  click with Alt held;
- right-click a button to clear its shortcut, Escape to cancel;
- the keys are saved in the game's own key bindings and also appear in the game's Key Bindings window
  under AddOns;
- keys cannot be changed in combat.

**Common settings of a new install**

A new install starts on **Balanced**. An update keeps the numbers you had.

| Setting | Balanced | Meaning |
|---|---|---|
| Profit per unit (Vendor limits) | 10c | Vendor lots that earn less on each unit are not listed. |
| Resale profit | 1s | Smaller resale deals are not listed. Also the minimum profit of disenchant deals and bids. |
| Resale return | 20% | Profit divided by cost, for resale deals. |
| Disenchant risk | no limit | The highest chance that a disenchant deal gives materials worth less than you pay. Riskier items are only listed for review. |
| One deal | 80% | The share of the gold you carry that one deal may spend. |
| One item | 30% | The share of your gold one item may hold, counting stock already bought plus the new resale. |
| Profit for an alert | 50c | Smaller deals are listed without an alert. |
| Undercut by | 0% | How far below the cheapest other seller to post. 0 means one legal price step. |
| Price floor | 90% | A floor for every post, of the usual price. 0 turns it off. |
| Ignore prices above | 180% | A cheapest seller above this share of the usual price is ignored, and the item is posted at its usual price. A seller who asks no more than buyers paid lately always counts, unless you typed the limit in money. With 0 only a fake price, over 3 times the usual, is ignored. |
| Search in the background | on | Off: Sniper waits for a player action. Deal checks are started by a click, Check all, Quick Scan or Sniper. |
| Clear deals after closing | on, 3 minutes | Offers expire while the auction house is closed. |
| Clear deals on exit | on | Quitting the game clears offers from all houses. |
| Clear deals when switching houses | on | Opening a different house clears offers from the previous one. |
| Sniper between scans | on | See [Sniper](#sniper). |
| Deal banner, Deal sound | on | See [Alerts](#alerts). |
| Forever Flip lines in item tooltips | on | See [Item tooltips](#item-tooltips). |
| Wait for a better price | off | Off: an item whose market is below its floor is posted at the floor. On: it is skipped and stays in your bags. |
| Learn from my searches | on | Your searches in the game's Buy tab update prices and check deals. |
| Read other addons' full scans | on | A full scan Auctionator, TSM or another addon starts also updates prices, sales and deals here. |
| Mark deals in the game's Buy tab | on | See [Marks in the Buy tab](#marks-in-the-buy-tab). |
| Compare with merchants | on | Says whether a merchant or the auction house sells an item for less: in Buy materials, on the shopping list (green in **Vendor buy**) and in item tooltips (**A merchant asks**). Your discount is counted. |
| Disenchant deals | on | Only for a character who knows Disenchant. **Settings → Buying → Strategies in All → Disenchant** decides whether they also show in All. |
| Language | client | English or Ukrainian. Ukrainian clients start in Ukrainian; other clients start in English. Takes effect after `/reload`. |

### Trading presets

A profile sets the numbers and switches of the Profile, Buying, Deal checks and Selling pages, and **Lots kept** on the
Scanning page. Only **Kinds of items** on Buying stays as you set it, because it says what you trade. Nothing else on those pages keeps a
value from the profile before it. Click a card under
**Settings → Profile** and it applies at once. If you have numbers you did not save, Forever Flip
asks first. A new install and **Reset settings** start on **Balanced**; an update keeps your numbers.

- **Balanced** aims for steady turnover with measured risk.
- **Opportunity** takes thinner margins for more volume.
- **All Deals** is marked **Very High Risk**: no limits, all seven strategies and none of the
  [deal checks](#deal-checks) except the exclusive ones. It shows more than you should buy. It promises
  neither a profit nor a sale, and it leaves **Only deals within profile limits** off.
- **Capital guard** puts little gold into each deal and asks for wide margins.
- **Vendor hunter** lists every lot a merchant pays more for, from 1c. It keeps 100 auctions of each item from
  a full scan, because a merchant takes any number. The other strategies stay in All with careful limits.
  Expect few such lots: sellers know the merchant's price and stop at it. In a scan of 195,620 auctions on 25 December
  three items were below it and 709 exactly at it. **Bids** also lists auctions you can win for less than a merchant pays.

All seven strategies are on in every profile, and no profile turns on **Only deals ready to buy** or **Hide resales
with limited data**, because both can leave Deals empty. **Minimum sale chance** is 60% at most for the same reason.

**Why these values** lists every number of the profile and says which facts were measured and which
values are assumptions to be checked against your own sales.

**Profile page**

| Profile | Resale return | Resale profit | Vendor per unit | Vendor total | Vendor return | Per deal | Per item | Alert from |
|---|---|---|---|---|---|---|---|---|
| Balanced | 20% | 1s | 10c | 1s | 2% | 80% | 30% | 50c |
| Opportunity | 10% | 50c | 5c | 5c | 0% | 85% | 40% | 20c |
| All Deals | 0% | 0c | 0c | 0c | 0% | no limit | no limit | 0c |
| Capital guard | 40% | 5s | 10c | 1s | 2% | 25% | 10% | 1s |
| Vendor hunter | 30% | 2s | 0c | 0c | 0% | 50% | 15% | 1s |

**Profile page: limits on every deal, and on disenchant deals**

| Profile | Every deal: profit | Every deal: return | Disenchant risk |
|---|---|---|---|
| Balanced | 0c | 0% | no limit |
| Opportunity | 0c | 0% | no limit |
| All Deals | 0c | 0% | no limit |
| Capital guard | 0c | 0% | 25% |
| Vendor hunter | 0c | 0% | 50% |

**Buying page**

| Profile | Minimum sale chance | Maximum deal cost | Visit budget | Reset per item | Reset per day | Per reset | Vendor price margin | Leave for others |
|---|---|---|---|---|---|---|---|---|
| Balanced | 60% | 30% | 80% | 30% | 60% | 50% | 0% | 0 |
| Opportunity | 45% | 50% | 100% | 40% | 85% | 80% | 0% | 0 |
| All Deals | 0% | no limit | no limit | no limit | no limit | no limit | 0% | 0 |
| Capital guard | 60% | 15% | 25% | 10% | 25% | 25% | 0% | 0 |
| Vendor hunter | 60% | 50% | 50% | 15% | 35% | 50% | 0% | 0 |

**Selling page**

| Profile | Minimum profit | Price floor | Keep in bags | Stack size | Listing cap | Gain to relist | Undercut by | Ignore prices above |
|---|---|---|---|---|---|---|---|---|
| Balanced | 12% | 90% | 10% | 100% | 5 | 5% | 0% | 180% |
| Opportunity | 8% | 85% | 0% | 100% | 8 | 2% | 0.5% | 250% |
| All Deals | 0% | 0% | 0% | 100% | no limit | 0% | 0% | 0% |
| Capital guard | 25% | 95% | 25% | 50% | 2 | 12% | 0% | 150% |
| Vendor hunter | 15% | 90% | 15% | 100% | 3 | 5% | 0% | 180% |

**Deal checks page: resales, bids and trips**

| Profile | Resale sales a day | Resale days of sales | Units of a new item | Bid sales a day | Bids kept | Return of a trip |
|---|---|---|---|---|---|---|
| Balanced | 0.5 | 1 | 2 | 0.5 | 100 | 25% |
| Opportunity | 0.3 | 2 | 3 | 0.3 | 200 | 15% |
| All Deals | 0 | no limit | no limit | 0 | 500 | 0% |
| Capital guard | 1 | 1 | 1 | 1 | 50 | 40% |
| Vendor hunter | 0.5 | 1 | 2 | 0.5 | 100 | 25% |

**Deal checks page: Market reset, and Lots kept on the Scanning page**

| Profile | Reset days of sales | Least sale chance | Auctions to buy | Undercuts expected | Lots kept |
|---|---|---|---|---|---|
| Balanced | 3 | 10% | 40 | 1 | 40 |
| Opportunity | 4 | 5% | 60 | 2 | 60 |
| All Deals | no limit | 0% | no limit | no limit | 100 |
| Capital guard | 2 | 30% | 20 | 0.5 | 40 |
| Vendor hunter | 2 | 20% | 20 | 1 | 100 |

**Time left** of a bid is 2 hours on Balanced and Vendor hunter, 12 hours on Opportunity, any on All Deals and
30 minutes on Capital guard. On Capital guard and Vendor hunter an item whose market is below its floor stays in
your bags, and auctions below the floor are flagged.

Percent limits on gold are shares of what you carry. A listing cap counts lots of one item.

Changing a trading limit cancels any pending purchase quote. The addon works out the deals of the last
scan again, whether you picked a profile or saved a number. After `/reload` the scan's prices are no
longer in memory: looser limits then bring no new deals until the next Full scan, and the message
says so. A fresh check is required before buying. When your numbers match no profile, the
page says **Custom**. An update that changes a profile's numbers moves yours along if you had not changed
any of them, and says so in the chat. A player who kept the earlier **Safe start** numbers sees that name, although it
has no card any more.

**My profiles** keeps three sets of your own. Choose **1**, **2** or **3**, set your numbers and press
**Remember**; the slot then holds the numbers, units and switches of the four pages and **Lots kept**. Click its
name to give it one of your own, up to 24 letters. **Apply** restores the slot after you try another profile, and
**Update** writes the current numbers into it. A personal
profile saved by an earlier version is in slot 1. Classic has one slot, with **Remember** and **Use mine**.

### Deal checks

**Settings → Deal checks** holds what an offer must pass before it is listed. A new install and an update
start with the values below, so your list stays as it was until you change one or choose a profile.

| Setting | Start | What it does |
|---|---|---|
| Resale: Sales a day | 0.5 | The least an item must sell at the resale price. The sniper uses it too. |
| Resale: Days of sales to buy | 1 | One resale buys at most what sells in this many days. One unit is always possible. |
| Resale: Units of a new item | 2 | The most units while only one pair of scans has measured the item. |
| No more than buyers took | on | Buys no more units than your scans saw bought at that price. |
| Skip items without sales data | on | Leaves out resales that no pair of scans has measured. |
| Skip items nobody buys | on | Leaves out resales and resets of an item watched for an hour or more without a sale. |
| Market reset: Days of sales to buy | 3 | All units of the reset must sell in this many days. |
| Market reset: Least sale chance | 10% | The least chance that the whole reset sells. Counts an estimate marked `~` too. |
| Market reset: Auctions to buy | 40 | A reset of more auctions is left out. |
| Market reset: Undercuts expected | 1 | How often others may be expected to post under you before the units sell. |
| Skip resets that lose gold · Exclusive | on | Leaves out a reset that loses on average, weighted by Sale chance. |
| Usual price until a sale is seen · Exclusive | on | A resale price stays at the usual price until someone is seen paying more. |
| Never above what buyers paid · Exclusive | on | Keeps the price to sell at within what buyers were seen paying. |
| Stay under a price jump · Exclusive | on | A reset sells below a jump in the listed prices, unless buyers paid more. |
| Price sources must agree · Exclusive | on | No reset while your scans and shared ones are more than a quarter apart. |
| Hide what you cannot afford | on | Off: resales and resets over your gold or limits are listed too. **Buy** refuses them. |
| Count the stock you hold | on | Units you hold use up part of the days of sales to buy. |
| Unsold stock lowers Est./day · Exclusive | on | Your units that do not sell lower the item's estimate. |
| Keep to the carry limit · Exclusive | on | No more of a unique item than you can still carry. |
| Bids: Time left | 2 h | The longest time left of a bid the Bids page lists. |
| Bids: Sales a day | 0.5 | An item that sells less often counts at its vendor price. |
| Bids: Bids kept | 100 | The best bids of a full scan. |
| Return of a trip | 25% | The least a trip between houses returns on its cost. |
| Only if I can disenchant · Exclusive | on | Off: every character looks for items to disenchant. |
| Scanning: Lots kept | 40 | The cheapest auctions of each item a full scan keeps. More of them take more memory. |

**Exclusive** marks the checks every profile turns on, All Deals too. Without them the profit is not real,
or you could not use what you buy. You can turn one off yourself, and choosing a profile turns it on again.

A deal that is listed only because you loosened a check looks like any other and sorts with the rest: see its **Est./day**,
**Qty** and **Sale chance** before you buy. One over your gold says **Funds**, and one over your spending
limits says **Over limits**. Alerts and the Buy next key skip both.
**Time left**, **Bids kept** and **Lots kept** work from the next full scan, the rest at once.

### Strategies in All

**Settings → Buying → Strategies in All** has a switch for each of the seven strategies: Resale,
Market reset, Bids, To vendor, Between houses, Shopping list and Disenchant. The title counts how many
are shown. A switch changes **Deals → All** and the **Buy** list of Simple mode. The strategy's own page
stays, with everything on it. Crafting and Levelling have their own pages and are not listed in All.

### Filters for Deals

**Settings → Buying → Filters for Deals** holds on every page of Deals: All, Resale, Market reset, Bids, To vendor, Between houses
and Disenchant, and on **Buy** in Simple mode. Crafting, Levelling and your shopping list are not filtered.
The numbers in the menu, **Buy first** and **Buy next** follow the filters too.

- **Only deals ready to buy** leaves the checked offers you can buy now. **Check all** on a strategy page or on Bids
  also checks the offers it hides, and they appear once they are ready. In Simple mode it does the same.
  On All, Check all takes only the rows you see.
  Between houses ignores this switch, because nothing is checked before a trip starts.
- **Hide resales with limited data** needs two measured sales intervals. It holds for resales, market resets and bids on items you would resell.
- **Minimum sale chance** hides resales, market resets, bids and **Between houses** goods less likely to sell. **Market reset** also has
  its own **Least sale chance** on the Deal checks page (30% on Capital guard), and a deal has to pass both. Vendor deals are not affected.
- **Maximum deal cost** hides anything that costs more. **Between houses** fills the bags with the next goods instead.

A trip you have already started keeps all its goods. A deal you open from its banner is shown even when a filter would hide it.

**Only deals within profile limits**, under **Checks and buying**, hides offers below the profit and return of the
Profile page, the two **Every deal** limits included.

When these filters hide rows, the line under the table says how many and which setting did it, for
example "Hidden by the filters: 80 below Minimum sale chance 60%". A strategy you switched off is not counted there.

### Selling rules

These rules are under **Settings → Selling**. They shape what Forever Flip suggests and what **Post
next bought** and **Post all** do. A price or a quantity you type yourself is posted as typed.

| Setting | Meaning |
|---|---|
| Minimum profit | What a sale must bring over your cost, after the cut and lost deposits. It sets the item's floor. |
| Price floor | No post goes below this share of the usual price, or this price per unit. |
| Keep in bags | Units of each item that stay in your bags. A share counts the units you hold with those already on sale and is rounded down, so a single item can still be sold. 0 keeps nothing back. A quantity you type yourself is posted as typed. |
| Stack size | The most units one click posts. 100% posts everything at once; with 50% or 20 units the rest goes with the next click. |
| Active listing cap | The most lots of one item on sale. Each unit of gear is a lot of its own. |
| Gain to relist | An undercut auction is offered for cancelling only if a new post is expected to bring at least this much more per unit than waiting. Without measured sales it is left alone. |
| Flag auctions below the floor | Marks your auctions that ask less than the item may be posted at now. Nothing is cancelled for you. |
| Undercut by, Match at the floor | How far below the cheapest seller to post. When that would go below your floor, **Match at the floor** posts at the seller's own price if your floor allows it. |
| Match instead of undercutting | Posts at the cheapest seller's own price instead of under it. Players report that at an equal price the newest auction sells first. Off by default; while it is on, **Undercut by** is not used. |
| Skip my own auctions | On: only other sellers count. Off: a new post joins your own cheapest auction at its price and never undercuts it. |
| Ignore prices above | Sellers asking more than this are ignored. A percentage never leaves out a seller who asks no more than buyers paid lately. At 0 only fake prices are, over 3 times the usual price. |
| Hide items without price history, Hide items below the floor | Leaves such items out of **For sale**, **Post next** and **Post all**. Stock you bought for a merchant stays in the list. |

### Settings package

**Settings → Data → Settings package** turns your settings into a text. **Export** opens it in a window;
press **Copy text**, then Ctrl+C. **Import** reads one you paste. The package holds the numbers with their
units, the switches and your three profiles. It leaves out the language, the window's look and
place, key bindings and the sharing switches, so nobody's text can turn sharing on for you.

The whole text is checked before anything changes. A text that is cut short, comes from a newer
version or holds a value out of range is refused, and your settings stay as they were.

**Reset settings** restores **Balanced** and clears your three profiles. Prices, the journal and
stock stay.

### Limits

Open **Settings → Buying**. **Purchase limits** sets the budget of a visit.
**Vendor safeguards** sets the price margin and how many units to leave for others.
To change profit or return thresholds, use [Profile](#trading-presets).

| Setting | Balanced | Meaning |
|---|---|---|
| Vendor price margin | 0% | A safety margin for vendor deals. The game's Sell Price is what merchants pay (113 of 115 items sold by hand matched it; the other two were worn gear), so it is off. Set it if **Data** lists items a merchant paid less for. A vendor deal on a price with the margin shows a yellow `*`. |
| Visit budget | 80% | A share of the gold the visit began with, or an amount. Buying stops for the visit once this much was spent. 0 = no limit. |
| Leave for others | 0 | The priciest of the cheap units stay listed, so you do not empty the market. |

The **Data** tab lists the vendor prices learned at merchants that differ from the game's data, how many
of your own disenchants were recorded (they count from the first one, mixed with the known table), what you spent this visit, and how often the auction house
throttle got stuck.

## Sharing scans

Each Forever Flip user sees only their own full scans, at most one per 15 minutes. Sharing scans pools
them:

- **More days of history**, and a time-of-week pattern that fills in faster.
- **A fresh usual price** when your own scan is older, or while your scan is on cooldown. Tooltips
  then say who shared it, for example `(5 min ago, shared by Friend)`.

A shared scan carries, for every item seen, its usual price, cheapest price and units listed. It never
creates deals by itself: deals still come from your own scans and live checks.

On the **Settings → Scanning** page:

| Control | What it does |
|---|---|
| Accept scans from other players | Off by default. Add scans sent by guild and group members or by whisper to your price history. Join the realm channel to receive scans there too. |
| Join the realm channel | On by default. The hidden channel `ForeverFlipPrices` receives offers and requests. Joining, finishing a scan or hearing another player's request sends none of your prices. |
| Send my price history | Choose a destination to send the latest full scan and seven days of prices, units listed and units seen sold. An older guild setting no longer sends scans for you. You can still send your history after Deals expires. |
| Server | Offers your scan once on the realm channel. Forever Flip waits seven seconds for requests, then sends one copy in each format requested. If nobody asks, the offer ends. |
| Guild / Group | Sends your history once to your guild or your current party or raid. Forever Flip asks who can read the shorter form and sends a longer copy if a player might need it. |
| Player + Send | Enter one player's name and click Send. Include the surname in WoW Forever. The player needs Forever Flip and must accept scans. A message tells you if they already have the scan, decline it or are offline. |
| Export as text / Import text | The price history as a text you can send anywhere, for example in Discord, and import on another account or by a friend. The import window does not show the pasted text, only how many characters came. After **Import** the prices are read while you play, and a message says when they are in. The text of a very large house is packed, and the other player needs 0x38 or newer to read it. |
| Send my scan to the community | **Send** lights up after a full scan. After your consent the interface reloads, because the game writes files only then, and Forever Flip Sync puts the scan on GitHub for the [community prices](community.md). Sync has to be running, signed in to GitHub and with its sharing switch on. A scan you do not send is not saved for Sync. A partial answer cannot be sent. |

**Sync status** on the page shows the community data the Sync helper wrote, the newest scan of this
house, how many of your scans wait for Sync and the scans you exchanged with other players.

How a scan is sent and received:

- **Hidden addon messages** carry the scan, not chat lines: one message a second, and up to five in two
  seconds to one player outside instances. A house of 34,000 items takes about 20 minutes, or under 10 to
  one player. Goods sold by the unit go first and arrive in 2 to 4 minutes.
- **What arrived stays** when the sender logs out in the middle, and the scan can be received again.
- **Players with 0x37 or older** get the longer text, about six times as many messages. A scan that would need more than
  5,000 of them is not sent to these players. Between two players with 0x38 prices arrive within 1% of the
  sender's, and the counts are exact.
- **What is accepted:** scans of your own realm, at most 7 days old, each scan once, and never your
  own scan back. An item whose shared price is more than 10 times off the usual price you know is
  left out.
- **Shared scans** in the Sync status lists the last 12 scans you sent, offered, received or imported. **asked for by 2** counts the players
  who answered that they want your scan. The game does not tell whether it arrived whole. On the realm channel one request can serve several
  players, and versions before 0x38 do not answer in a guild, a group or a whisper, so more of them may have it. Prices from Sync are not in this list.

## Outside the auction house

### Launcher, options and bug reports

A click on the add-on compartment entry or the minimap button opens Forever Flip anywhere, and so does `/ff show`. Away
from the auction house the window opens on **Analytics**, or on the page you left it on, and holds only Forever Flip's own pages.
Buying, posting, cancelling and scanning need the auction house and stay off. A second click, the close button or Escape closes it. At the auction
house it goes on with the page of your last visit. Before the first visit, while the setup is still to come, the click opens the launcher. The
**Classic 3.5** look is part of the game's auction window, so away from it the click opens the game's options.

A right-click always opens the launcher: three quick switches, links to
Discord and GitHub, the **Welcome window** and **Open Settings**. The game's **Options → AddOns → Forever
Flip** page has the common switches too. `/ff bug` gives one block of text to copy into a bug report.
Reading the mailbox ends with one chat line of what it brought.

### Controller and other interfaces

With the game's gamepad interface the price history, welcome and copy windows join the controller's
windows: B closes them, the D-pad scrolls lists past the last row, and A on a number or price box
lets left and right change it (A keeps, B undoes). With ElvUI or EllesmereUI, Forever Flip's own
windows and buttons take their look.

### Saved data that was not read

If the game hands Forever Flip no saved data at login, a window asks what to do. On a first install
press **Continue**. If you used Forever Flip before, the game did not read the file: press **Reload**.
Playing on would replace your history with an empty one at logout.

### Alerts

When a checked deal is available and meets **Settings → Profile → Trade alerts**, the addon
logs it in Forever Flip chat. By default a banner appears at the bottom for four seconds, with the item and
the profit it should bring. **Open Buy** opens the deal with its item chosen. If somebody bought the lot first, the
status line says so, and the banner goes away with its deal. **Hide** counts down to the moment the banner goes
away and puts only the banner away; the deal stays in the list. The count waits while you point at it.
Under **Settings → Alerts → Auction notices**, choose a side, top or bottom and a duration
from 1 to 60 seconds. **Manual** shows a sample notice: drag it where you want the notices and press **Done**
(**Own position** in Classic). **Deal sound** and **Flash the taskbar** work independently. Turn off
**Deal banner** for chat only. **Repeat after** sets the interval for the same item, up to a day.
Other sounds have switches of their own under **Sound**: a sale, an outbid, an undercut, an auction that ended unsold and an error. The game does not
tell about an undercut, so its sound comes when a price check or a scan finds one, once a minute at most. Items you keep or ignore make none.
The default is 10 minutes. A profit increase of more than 20% triggers an earlier notice.

### Item tooltips

Under **Settings → Tooltips**, set **Forever Flip lines** to **Always**, **Only with Shift** or **Off** and
choose which lines appear. With **Only with Shift** the lines stay hidden until
you press Shift. Pressing Shift over an open tooltip adds them. They disappear the next time
the game draws the tooltip after you let go.

Item tooltips get a **Forever Flip** block, headed with the auction house its prices belong to
(for example `Forever Flip: Alliance AH`; outside the auction house, your faction's house). Each line
appears only when there is something to show, so items you only hold or could sell to a vendor get
a block too.

The block needs auction scan data of the house from the last 24 hours. Either way of getting them
is enough: a complete **Full scan** in the game, or a scan brought by Forever Flip Sync (optional).
When the newest data are 24 hours old or more, or there are none, the block is replaced by a
warning with their age. Run a Full scan, or Sync and then `/reload`. The addon hides stale prices,
sales estimates and recommendations. An independent **Auctionator median low** can still appear
if available and enabled. Running Sync
counts only when it brings a newer scan of the house. The game's own lines and other addons' lines
stay.

| Line | Meaning |
|---|---|
| **Usual price** (age, shared by) | The typical asking price of the last scan (yours, or a newer shared one) and how old it is. |
| **Cheapest today** (N listed) | The lowest price seen today, and how many units the last scan listed. |
| **Sold per day** … at … | Units measured sold per day between scans, and the median price of the sales seen. Until two scans measured it: *Sales: not measured yet*. |
| **cheapest / dearest time** | When the time-of-week pattern is known. It names the time without a percentage. Single hours come from the site and only for the few items where they differ by more than chance. |
| **You hold** | Stock you bought (through Forever Flip, a bid, or elsewhere) and what you paid for each, as **Paid/each** on Selling. Lost deposits stand beside it. |
| **On sale by you** | Your auctions of the item now, and the lowest price among them. |
| **Deal lots, price each** | What one unit of the lots in the item's current deal costs (the average, and the dearest when it differs). The count and the profit are on the deal's row. |
| **Vendor pays** | What a merchant pays: the game's Sell Price, marked `*` only when the safety margin is set. |
| **Auction house, after the cut and N deposits** | One unit's money from the auction house: the usual (or sale) price after the cut, less the deposits of the posts expected to expire first. The number of posts comes from the Sale chance for the whole lot and the selected listing duration. Commodities pay the deposit of a stack of 20, per unit. The deposit uses the Duration setting or Best's choice for the item. |
| **Disenchant** | The materials' value after the cut, for a character who can disenchant. |
| **As …** | For an essence: what one brings after the cut when it is turned into its other form and sold as that. |
| **Levellers use it** | WoW Forever only: the professions that level on the item and at what skill, up to three and how many more. Only recipes a trainer teaches or a merchant sells count, up to skill 300. |
| **Cost to make** | For a product of a recipe this character has learned: what its materials cost now, and the profit or loss of one. |
| **Best: …** | Which of these pays the most. The auction house is left out for a soulbound or warbound item. |
| **30-day price** | The item's long price (its usual price averaged over about a month) and how far today's usual price is from it, once a week of scans kept it. 30% or more above it, the tooltip warns of a **peak** (buying to resell is riskier, and resales count that); 25% or more below it, a **dip** (cheap to buy, sell without hurry). |

### Marks in the Buy tab

In the game's own Buy tab, rows get a green stripe on the left when their price is low enough to
hold a deal: below the vendor price, far below the usual price of an item that sells, at or below
your shopping list price, or below the disenchant value.

- **List of items:** a row is also marked when the item has a deal now.
- **Auctions of one item and price tiers of a commodity:** each row is judged by its own price.

The marks follow the list as you scroll. An item sold at exactly its vendor price, for example,
gets no mark: there is no profit in it.

### Mailbox

At a mailbox, the **Auction mail** window opens beside the game's own and lists the auction house letters:
what sold, what you bought or won, and what came back. **Take auction mail** takes everything in them:
gold and items. Close the window and its button stays on the mailbox for that visit. The window closes with
the mailbox. Turn off **Auction mail window** under **Settings → Interface → In the game** and it never opens; the button
stays. Classic 3.5 has only the button.

- It takes one mail every 0.4 seconds, because faster looting causes errors.
- It skips player mail and any mail with cash on delivery.
- A letter the game refuses, such as a second copy of an item you can carry only one of, stays in the mailbox
  and the rest is taken. With full bags the gold still comes out.
- It stops when the mailbox closes or nothing more can be taken, and prints a summary in chat with the number
  of letters left.

The game deletes auction mail with what it holds after 30 days. When that is three days away or less for any of your characters, the chat says so
at login.

Every auction mail is read for the books as it appears in the mailbox, whether you take it with this
button, with the game's own mailbox or with another mail addon:

- **Sale invoices** give the real sale price and cut. They are booked as soon as the invoice is visible,
  including an item you posted with the game's own Sell tab.
- **Expired and cancelled mails** count against the item's sale rate when their items are taken.
- **Won and outbid mails** settle [bids](#bids) when their money or items are taken.
- **The cut** of each auction house is learned from the invoices.

### Merchant

In Modern, the merchant opens in a window with **Merchant**, **Buyback** and **Forever Flip** tabs and the
merchant's name in the header. The buttons under the list repair your gear and sell to the merchant.
**Game window** on the Forever Flip tab shows the game's own merchant window. Click **Forever Flip** to return.

- Only the **Buy** button buys, and only **Buy back** on the Buyback tab. **A click buys** above the goods sets how many one
  click takes. Shift-click **Buy** for a full stack.
- **Only what I can buy** hides goods that are sold out or that you cannot pay for. Goods with a red icon stay: you can buy
  them, but this character cannot use them. The choice is kept for the next merchant.
- **Ctrl-click an item** to see it in the dressing room, and Shift-click it to link it in the chat.
- **Buy back** returns the item to your stock with the price you paid, and its sale leaves the journal. It works the same in the game's own window.
- **Always open** on the Forever Flip tab is the setting **Forever Flip merchant window**.
- **Sell junk (N)** sells every grey item in your bags. Hover it for the list and the money. Items you keep, send to the
  auction house or bought to resell stay, and so do boxes you have not opened.
- **Quests and equipment sets.** Sell to vendor, Sell junk and Gear I can't use leave the pieces of your equipment sets and as many units as
  the quests in your log ask for. A stack is sold whole, so one that holds a needed unit stays. The window says how many items stay in your bags and
  names them on hover. Choose **Vendor** for an item on Selling → For sale to sell it all the same. Stock you bought for a merchant is sold too.
- **Alt + Left-click an item in your bags** to keep it, also at the auction house and a mailbox. Sell to vendor, Sell junk and
  posting then leave it alone. Click it the same way again to undo. The last lines of its tooltip say **Selling and posting:
  ALLOWED** or **FORBIDDEN**, and what the click changes. The click also works on the rows of Forever Flip's own lists.
  Auctionator, Goldwright, Auctioneer and aux open an item for sale with the same click at the auction house, and Postal
  attaches one to a letter. There the click is left to them: choose another click or a key under [Shortcuts](#key-bindings).
- An amount above one stack is bought stack by stack. When the bags have less room, only what fits is bought and the chat
  says how much. Nothing is bought when your gold does not cover the whole amount.
- **Sell to vendor (N)** empties N bag slots; hover it for the stacks and what you receive. It sells, in one click, everything a merchant
  pays the most for: every bag item whose **Best** on Selling → For sale is **Vendor**. Stock bought as a vendor deal is sold
  too, unless it cost more than the merchant pays and the auction house brings more. Deposits you lost on it do not count here, because they
  are gone either way. Sales of stock are booked in the journal. Left out:
  **Hidden** items, items without an auction price yet, stock bought
  for resale (it goes to the auction house), lockboxes and other containers you have not opened (unless
  bought as a vendor deal), soulbound items, and items a merchant has been seen to refuse (a
  rogue's poisons). The Forever Flip tab says how many of your items no merchant buys and names them on hover.
  When an item's tooltip recommends **Vendor** and **Sell all** leaves the item in your bags, the line under the recommendation says why.
  Sell a soulbound item with a right-click at the merchant.
- **Gear I can't use (N): total** (below it) sells the equipment in your bags your class can never
  wear or wield (a druid's axes, a mage's mail): bound pieces, which never go on the list above, and
  unbound ones the auction house would not pay more for. Cloaks, rings, necks, trinkets and off-hand
  items fit every class and are kept; so are hidden items and stock bought for resale.
- When the materials of such a piece are worth more than this merchant pays and you can disenchant, its row on the Forever Flip tab has a
  **Disenchant** button. It destroys the piece. The button does not work in combat.
- What is on your [shopping list](#shopping-list-and-ignored-items) and costs no more here than your price stands above the profitable goods, marked
  **Buy here**. Units bought this way count the list down.
- The **Forever Flip** tab lists the same items under **Sell to this merchant**, each with what the
  merchant pays; **Sell all** and **Gear I can't use** sell them. **Keep** on a row takes the item
  off the list for good (a skinning knife, bandages): it is the same as **Hide** on Selling → For
  sale. **Kept (N)** above the list shows the kept items in your bags, each with **Return to sale**;
  **For sale** goes back.
- Below, **Buy here, sell on the auction house** lists the items this merchant sells for less than
  they fetch on the auction house. Each row shows the item (hover it for its tooltip), **Vendor** (the
  price here) and **AH** (the expected auction price), the profit each after the cut and deposit, the
  measured sales per day, and on the right **Buy N** with the cost of the purchase under it. Four
  rows show at a time, best first; with more offers the title shows which (for example `1-4 / 9`)
  and the mouse wheel over the list scrolls it. **Buy N** purchases the suggested
  quantity (no more than about one day of sales, within your budget and what your bags hold, and in whole
  lots when the merchant sells several at once), one
  stack per purchase, so items that do not stack are bought one by one. They are booked as stock for
  resale once they reach your bags: units the merchant did not sell (no room, sold out) are not
  booked.
- While a sale to the merchant runs, **Sell all** and both gear buttons show **Selling...** and wait;
  the chat tells what really sold when it ends.

The merchant's prices are remembered for the [Crafting](#crafting) page.

### Profession window

Opening a profession window saves its recipes for the Crafting page.

A panel beside the window shows what the chosen recipe costs to make, what the product sells at, the profit and how many sell a day. Type the number of
crafts, and the cost, the profit and the missing materials are counted for all of them. **Sells at** then reads `5 x 97s 99c`: the units made and the price of one.
Press **Add missing** to put the materials you lack on the shopping list at their usual price. What a merchant
sells, such as vials and thread, then stands under **Buy here** in the [merchant window](#merchant).
**Keep in stock** sets how many of the product you want to [have at all times](#keep-a-product-in-stock).
**Use the lowest price now** counts **Sells at** and **Profit** with the lowest price on the auction house instead of the usual one. The time beside the
switch says how long ago it was seen. A dash means none was seen today: scan the auction house or search for the item.
On Retail a recipe with quality ranks has two more lines at the foot: the profit **With concentration** and the button that [changes the rank](#quality-ranks-on-retail). Point at the figures
to see how many materials of each rank to put in.
Drag the panel by its top to either side of the window, and it opens there from then on. A right-click on the top puts it back to the right of the window
and its profession tabs.
The cross closes the panel for this visit. Turn off **Always open** at its foot and it no longer opens from the next visit on.
**Settings → Tooltips → Professions** has the same switch and turns it back on.

## Key bindings

Set them on **Settings → Shortcuts** in the Forever Flip tab, or in the game's **Key Bindings**
window under **AddOns → Forever Flip**:

| Binding | Action |
|---|---|
| Buy or confirm the selected deal | Confirms a quoted purchase, otherwise buys the selected deal (or checks it first). |
| Buy the next best deal | Each press moves on: selects the best deal you can afford (and checks it), buys it, confirms a commodity price. |
| Post next bought (then Post all) | One step of Post next bought; when nothing is left, one step of Post all. |
| Cancel the next undercut auction | One step of Cancel undercut. |
| Full scan | Starts a full scan. |
| Farm run: skip the stop | Goes on to the next stop of the run. |
| Farm run: show or hide its card | Hides the card of the run, or brings it back. The run goes on. |
| Allow or forbid selling and posting | Alt + Left-click an item in your bags or in a Forever Flip list, or point at it and press your key: Forever Flip leaves the item alone, or takes it back for sale. Also works at the auction house and a mailbox. |

A key press is an action of yours, like a click, so it may buy, post and cancel.

## Slash commands

| Command | Action |
|---|---|
| `/ff`, `/foreverflip` | Version and a short hint. |
| `/ff show` | Opens Forever Flip, also away from the auction house. The same command closes it there. |
| `/ff dump` | How the auction house window is built, frame by frame (sizes, anchors, textures, fonts, colours), in a box to copy: for rebuilding Forever Flip's look. Open it on the Buy tab. |
| `/ff bug` | One block of text to copy into a bug report: the version and game build, the last full scan, changed settings, other addons, recent errors, blocked actions and the newest requests and messages. |
| `/ff probe` | After a full scan, saves item links for work on language-independent gear prices. |
| `/ff diag` | Statistics of the last full scan: auctions total, read, skipped and your own; items; items with a known vendor price; items below vendor price; items still collecting sales data; deals; then how the last 5 full scan requests ended (read, no answer, list kept changing, dropped by the server, closed while waiting) and how many auctions the server had sent. |
| `/ff rescan` | Clears the scan cooldown. Use it when the server did not answer a scan and you do not want to wait 15 minutes. The server may still refuse. After a scan it did answer the wait stays, and the command says how long. |
| `/ff bags` | Lists bag items that are not on the Sell page, with the reason: `bound`, `not_sellable` (the auction house refuses it) or `unknown_kind` (the game has not told what it is yet). Open the auction house first. |
| `/ff refused` | Lists the items a merchant refused (saved; left off **Sell to vendor** and **To vendor**). `/ff refused clear` forgets them, for a sale the server was too busy to take. |
| `/ff export` | Opens the journal as CSV. |
| `/ff log` | Opens Forever Flip's own message window. |
| `/ff trace` | Opens a window with the text to copy (Ctrl+A, Ctrl+C): where the processor time went, timing statistics, the slowest searches and the last 20 trace lines. |
| `/ff trace cpu` | The game's current FPS, Forever Flip's memory and processor time, the busiest events and the heaviest frames. FPS covers the whole game. It cannot tell you which addon caused a slowdown. |
| `/ff trace stats` · `/ff trace slow` · `/ff trace N` | Timing totals, the processor report with the slowest searches (their time is waiting for the server, not processor time), or the last `N` trace entries. |
| `/ff trace on` · `/ff trace off` · `/ff trace clear` | Enables/disables diagnostics or erases the stored trace and measurements. These three answer in the chat; every other `/ff trace` report opens the copy window. |
| `/ff trace load` · `/ff trace actions` · `/ff trace memory` | Shows the game's current FPS with the addon's memory and time per frame, your last clicks and page changes with their times, or the item records each house holds open in memory. |
| `/ff client` | Tries the newer game calls the addon uses once and lists which work, with the time to compress saved history. It also sends 30 whispers to your own character, which only the addon sees, and tells how many came back and how fast. The report opens within 40 seconds. |
| `/ff dev` | Toggles detailed traces of actions and events. Turning off DEV stops tracing. Use `/ff trace on` for the basic trace. |
| `/ff stats rollback` | Restores the prior derived sales statistics for the current house, if a rebuild backup exists and is not still rebuilding. |
| `/ff reset` | Opens a confirmation to clear saved addon data while preserving settings. |
| `/ff look` | Prints UI layer/anchor diagnostics for the auction house category button. |
| `/ff lang en`, `/ff lang uk` | Sets the language and offers the reload it needs. |

## Messages

| Message | Meaning |
|---|---|
| A full scan is allowed once per 15 minutes. | Wait for the countdown on the Full scan button. |
| The server sent no full scan in 10 minutes ... | It is busy, or another addon or character of the account used the 15-minute window. Each unanswered call makes the next try wait 5 minutes longer; do not press Full scan sooner. |
| The auction house returned an empty scan. | Try again later. |
| The auction house is busy. | The server is throttling requests. Try again in a moment. |
| Checking the current price first... | Buy was clicked on a deal that is not freshly checked. It is being checked now. |
| The price changed. The deal is checked again. | The quote for a commodity was higher than the checked price. |
| The price offer was about to expire; a new one was asked. | Click Confirm when the new quote arrives. |
| The price offer expired. Press Buy again. | A new quote could not be asked for. |
| The purchase failed (someone was faster). | The lot was sold to someone else. Nothing was spent. |
| No answer from the auction house. Settle the purchase in the Journal. | See [Buying](#buying). |
| The game asks for a confirmation: press Post again. | The game warns about the posting price. |
| No undercut auction worth reposting. | Run **Check prices** on My auctions first, or nothing would be reposted above its floor. |
| Unknown item. | The shopping list needs a link (Shift-click) or the exact name of an item the game has loaded. |
| Bid placed. / Auction won. | See [Bids](#bids). |
| Not enough money. | The deal costs more than you carry. |
| Wait for the current action. | A purchase or post is still running. |
| The spending limit of this auction house visit is reached. | Check **Settings → Buying → Purchase limits** or close and reopen the auction house for a new visit. |
| No deal to buy right now. | The Buy next key found no deal you can afford. |

Errors inside the addon are printed once in chat, as `Forever Flip error: ...`. The latest 20 are
saved in the SavedVariables file (see [Troubleshooting](#troubleshooting)).

## Troubleshooting

- **Nothing opens at the auctioneer on a Free Trial account or without game time:** the game closes the auction house to these accounts. The chat
  says so once.
- **The auction house is named "EU Normal" instead of a realm:** the WoW Forever client no longer
  gives a realm name, so the house is named after the region and ruleset. Prices saved before under
  "?" or an empty name move there by themselves.

**No deals after a scan.**
- Vendor deals depend on the market at that moment; often there are none.
- Two scans can measure partial purchases; whole lots that disappear need a later scan to rule
  out reposting. Scan count alone never guarantees a profitable offer.
- The Sales data figure counts items with measured observations, including observed zero sales;
  it is not the number of missing-data rejections or the number of resale offers.
- An empty Resale page shows the current spending budget and per-item limit. For example, with
  6s 6c, an 80% spending share allows 4s 84c and a 30% item share allows at most 1s 81c per item
  before existing stock. Sales history can be present while no purchase fits those limits.
- Money gains re-evaluate local scan rows while the five-minute cache is still available. Leads
  still need a fresh live check before buying; this does not launch another full scan.
- `/ff diag` shows how many items are still collecting data.

**The scan never starts, or waits forever.** Another addon may have used the account's
15-minute window. Wait for the countdown, or use `/ff rescan` if the server did not answer.

**Buy stays disabled.** The deal must be **ready** (checked in the last 5 minutes) and no other
search or purchase may be running. Click the deal to check it again.

**Resale estimates look too optimistic.** On a client that reports each auction's time left, sales
are tracked lot by lot, and expired or cancelled auctions are not counted. Otherwise they look like
sales between two scans. Either way, Forever Flip limits each purchase to about one day of sales (two
units while only one pair of scans exists), caps the resale price at what real sales reached, and
lowers its trust when your own stock does not sell. Raise **Resale return** or use the
**Capital guard** profile.

**Crafting page is empty.** Open your own profession windows, wait for the recipe lists to load and check **?** for the saved count.

**Reporting a bug.** The trace is off on a new install: type `/ff trace on` and repeat what went wrong. Then type
`/ff trace` for timing diagnostics and `/ff diag` for scan results.
If you need an extended trace, reproduce the problem with `/ff dev` enabled, then turn it off
again. Diagnostic entries are saved in `ForeverFlipData` and may include item keys, search names
and timestamps; review them before sharing publicly. Type `/reload`, then open
`WTF/Account/<ACCOUNT>/SavedVariables/ForeverFlip.lua` and copy the `errors` section into an issue.
The result of `/ff diag` helps too.

## A typical session

1. Open the auction house and start a full scan. The sniper, if it is on, watches the house until the
   next one.
2. Buy the **ready** vendor deals and react to alerts (bind the Buy key to be quick).
3. Check the **Resale** page after a few scans. Buy deals with a good return and a good Est./day.
4. Use **Selling → For sale → Post next** (or Post all) to list your purchases.
5. Every so often, run **Selling → My auctions → Check prices**, then **Cancel undercut**, and repost
   when the items are back.
6. At a mailbox, **Take auction mail**. At a merchant, **Sell to vendor**.
7. Look at **Analytics** (Overview, and By item for the Sell %) and **Crafting** to see what actually
   makes money, and drop or ignore what does not.

## Background work and click priority

A single-item check goes before the rest of a batch. Clicking a key already
queued promotes the same request; it does not duplicate it. A gear batch can pause between its
unsent versions and resume with the results already read. Purchases and posts have priority in
the status line; click feedback is painted on the next frame.

A request already sent to the auction house must still receive its answer or time out before the
connection can be reused. The same applies to a full scan waiting for its reply. Independent local
processing continues in small slices while the server answers; there are no extra Lua threads.
Purchases, bids, posts and cancels are never replayed automatically after a delay: when the way is
busy, wait for it to clear and press again. The server's throttle and required price/context checks
remain in effect.
