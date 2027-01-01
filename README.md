<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/hero-dark.svg" />
    <img alt="Forever Flip — auction house trading assistant for WoW Forever" src=".github/assets/hero-light.svg" width="900" />
  </picture>
</div>

<p align="center">
  <a href="https://github.com/ErorNya/ForeverFlip/releases/latest"><img src="https://img.shields.io/github/v/release/ErorNya/ForeverFlip?display_name=release&label=release&color=f5b52e" alt="Latest release" /></a>
  <a href="https://github.com/ErorNya/ForeverFlip/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/ErorNya/ForeverFlip/ci.yml?branch=main&label=tests" alt="Tests" /></a>
  <a href="https://github.com/ErorNya/ForeverFlip/releases"><img src="https://img.shields.io/github/downloads/ErorNya/ForeverFlip/total?color=2ea44f" alt="Downloads" /></a>
  <a href="https://www.wowhead.com/forever"><img src="https://img.shields.io/badge/WoW-Forever%201.60.1%20%2B%20Retail-8a2be2" alt="WoW Forever 1.60.1 and Retail" /></a>
  <a href="https://www.lua.org/manual/5.1/"><img src="https://img.shields.io/badge/Lua-5.1-000080?logo=lua&logoColor=white" alt="Lua 5.1" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-blue" alt="GNU GPL version 3 only" /></a>
</p>

**See what a flip could earn before you buy.** Forever Flip is an auction house addon for WoW Forever
and Retail. Compare profit after the cut and deposits, estimated sales per day and the chance of a
sale within two days. The addon checks the live price before you buy. Your own scans work without Sync.

[CurseForge](https://www.curseforge.com/wow/addons/foreverflip) ·
[Wago](https://addons.wago.io/addons/foreverflip) ·
[WoWInterface](https://www.wowinterface.com/downloads/info27314-ForeverFlip.html) ·
[GitHub ZIP](https://github.com/ErorNya/ForeverFlip/releases/latest) ·
[First scan](docs/first-scan.md) · [Українською](docs/first-scan-uk.md) ·
[Discord](https://discord.gg/4GCQkCXE2S)

<p align="center">
  <a href="docs/first-scan.md"><img src=".github/assets/screenshots/scan-deals.gif" width="800" alt="The scan finishes and Deals lists offers below the vendor price" /></a>
  <br /><sub>Forever Flip 0x37 simulator with sample data. <a href=".github/assets/screenshots/deals.png">View the resale table</a> · <a href="#classic-layout">Find Classic 3.5</a></sub>
</p>

The current stable release is [Forever Flip 0x39 + Sync 0xAG](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.9.0).
See the [release verification record](docs/release-3.9.0.md) for what was checked and the live-client
checks that remain open.

<p align="center">
  <a href="docs/user-guide.md">User guide</a> ·
  <a href="docs/how-it-works.md">How it works</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="https://github.com/ErorNya/ForeverFlip/issues/new/choose">Report a bug</a>
</p>

> [!IMPORTANT]
> **Forever Flip never trades on its own.** Every purchase, bid, post and cancel starts with your click
> or key press. In the background it only reads the auction house, at the pace the server allows.

> [!CAUTION]
> For a manual install, get the ZIP from [Releases](https://github.com/ErorNya/ForeverFlip/releases).
> GitHub shows each file's SHA-256 on the release page. Compare it with
> `certutil -hashfile ForeverFlip-<version>.zip SHA256` (Windows) or `sha256sum` (Linux, macOS).
> **Sync 0xAG for 3.9.0 is unsigned.** Windows cannot verify its publisher. Before you run it,
> compare `Get-FileHash .\ForeverFlipSync.exe -Algorithm SHA256` in PowerShell, or
> `sha256sum ForeverFlipSync-linux-x86_64` on Linux, with the SHA-256 shown beside the file on GitHub.

> **AI disclosure**
> AI coding tools help write the code, tests and documentation. The examples in Deals use the
> addon simulator. See the release record for in-game checks.

## Why Forever Flip

- **Choose your interface.** In **Settings → Interface**, select **Modern**, **Warcraft** or
  **Classic 3.5** and reload to apply the style to all windows. Warcraft is the same window in the
  game's own frames, fonts and gold.
- **Compare prices over time.** Price history and the buy and sell timing panels offer 24 hourly
  slots, 7 days or 30 days. Gaps mean no observation. Public Sync adds up to seven daily prices
  per item from the site, including neutral auctions. Your scans can cover a longer period.
- **Free and on its own.** No subscription, no desktop app required, no other addon needed.
- **Tells you what a deal is worth before you buy.** Profit after the auction cut and deposits,
  how many sell a day (**Est./day**) and the chance that the whole batch sells at your price
  (**Sale chance**). For a resale, Deals picks the price and duration with **Best**.
- **Checks every deal live.** Nothing can be bought from an old scan: an exact search confirms the
  price first.
- **Gets better with every player.** Scans shared through [Forever Flip Sync](docs/community.md) fill
  in the prices of items you have not seen sell yet; **Settings → Scanning** shows how many players
  share scans of your auction house.
- **Shows what really paid.** **Analytics → Overview → By strategy** books every sale against what it cost.

## Screenshots

The addon windows below show the simulator with sample data.

<p align="center">
  <img src=".github/assets/screenshots/deals.png" width="800"
       alt="Deals → Resale: buy price, sell price, profit, sales a day and the chance to sell for each deal" />
  <br /><sub><b>Deals.</b> Heavy Hide has the highest estimated profit here. Wool Cloth moves faster. <a href="docs/first-scan.md">Compare the two offers</a>.</sub>
</p>

<p align="center">
  <img src=".github/assets/screenshots/deals-check-buy.gif" width="800"
       alt="Illustrated live price check and Buy sequence" />
  <br /><sub><b>Live check.</b> For a stack, click Buy to request a quote. Check the total before you click Confirm.</sub>
</p>

<table>
  <tr>
    <td width="50%"><img src=".github/assets/screenshots/tooltip.png" alt="Item tooltip with vendor and auction prices, demand and inventory" /><br />
      <sub><b>Tooltip.</b> Vendor and auction prices, sales a day, the two-week trend and what you paid.</sub></td>
    <td width="50%"><img src=".github/assets/screenshots/professions.png" alt="Deals → Crafting with the cost and profit of each recipe" /><br />
      <sub><b>Professions.</b> Each recipe you know: materials against the product, and where to sell it.</sub></td>
  </tr>
  <tr>
    <td><img src=".github/assets/screenshots/selling.png" alt="Selling → For sale: best place to sell each item from the bags" /><br />
      <sub><b>Selling.</b> Auction or vendor for each item in the bags, with price, quantity and duration.</sub></td>
    <td><img src=".github/assets/screenshots/settings.png" alt="Settings → Interface, with the layout and Simple mode options" /><br />
      <sub><b>Settings.</b> Choose Classic 3.5 or turn on Simple mode.</sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src=".github/assets/screenshots/sync-helper.png" width="380" alt="Forever Flip Sync window: game, sharing, updater and community prices" /><br />
      <sub><b>Forever Flip Sync</b> (optional). Community prices, shared scans and automatic updates.</sub></td>
  </tr>
</table>

### Classic layout

Choose **Settings → Interface → Classic 3.5** and type `/reload`. For one visit, use
**Settings → Interface → Opening → Open standard auction**. Simple mode gives you a compact window.

<p align="center">
  <img src=".github/assets/screenshots/classic-3.5.png" width="800"
       alt="Classic 3.5 layout with Deals and the Buy action" />
  <br /><sub><b>Classic 3.5.</b> The old auction-house layout is available under Settings → Interface.</sub>
</p>

### Beta preview

Open the [shopping list in Ukrainian](.github/assets/screenshots/shopping-uk.png)
or the [journal in Ukrainian](.github/assets/screenshots/journal-uk.png).

| Shopping list | Journal and profit |
|---|---|
| ![Shopping list with quantity and maximum unit price](.github/assets/screenshots/shopping-en.png) | ![Journal with three sales and profit after costs](.github/assets/screenshots/journal-en.png) |

## Feature highlights

**Finding deals**

- **Auctionator 359:** see local price history while building your own, or review shopping
  lists from **From Auctionator**, pasted exports and `i:ID` rows. Shopping imports keep
  minimum and maximum unit prices. The chart skips the neutral
  house and ambiguous gear. Imported price history stays local and leaves Est./day and Sale chance unchanged.
- **Ignore seller:** hide offers in Deals, Sniper and Bids when every owner is ignored.
  Restore sellers in Settings. Their prices still count when listing your own goods.
- **Full scans:** Forever Flip reads the auction house in small batches. The server allows one full
  scan every 15 minutes, and each one starts with your click. If another addon used it, the button
  counts down the rest of that time and offers **Quick scan** meanwhile. Such a scan updates your prices and
  deals too, and a switch in Settings, Scanning turns that off.
- **Fast sniper:** browse rounds read the lowest price of every item in seconds; hot items and your
  shopping list are re-read 100 at a time; every suspicious price is checked at once. Equipment can
  be left out.
- **Vendor deals:** look for lots below what a vendor pays. Check the merchant price before
  spending gold. The addon learns what a merchant pays from the buyback list because
  WoW Forever's server pays less than the game's item data for some items.
- **Resale:** lots far below the next seller, for items that really sell at the resale price.
  - Sales are tracked auction by auction.
  - Profit counts the auction cut and the deposit risk.
- **Shopping list:** your items and your price; cheaper lots become deals. Add by Shift-click, name or item ID.
- **Advisor:** what to do next with your gold, stock and time: a ranked plan, stock review,
  other auction houses, rivals and every character's stock.
- **Farm:** where to gather and which merchants to visit in the time you have, a map with every known place and your own routes, an arrow to the next stop, and what each run
  really sold for. Places of ore and herbs come with the addon for the old zones of WoW Forever; elsewhere it learns them from your finds and through Sync.
- **Disenchant deals** for enchanters.
- **Bids** on auctions about to end.
- **Crafting and Levelling.** Price a recipe or plan, check your bags and choose which materials
  to buy, how many and in what order. Set **Pay up to** before confirming purchases.
- **Live check:** nothing can be bought until an exact search confirms the deal in the last 5 minutes.
- **Alerts:** a sound, a screen message and a green mark in the game's Buy tab.

**Selling**

- **Selling safeguards:** undercut by a step or a percent, global minimum and maximum price limits,
  hold below the minimum when selected, and never post below your break-even.
- **Quick**, **Best** or **Patient**: sell soon, earn the most from one listing, or hold out for
  a higher price over three days. The hint of each button shows its price and chance. Set a duration or let **Best** pick it.
  Type your own price to see how it changes **Sale chance** for the selected item.
- **Post next bought / Post all** use the selected price mode and duration, one click per item.
- **Cancel undercut:** cancels undercut auctions one by one, only when the repost still pays.
- **One-click chores:** take all auction mail, sell all vendor deals at a merchant.

**Accounting and analytics**

- **Books from auction mail:** the real sale amounts, the learned cut, and the sale rate of every item.
- **Analytics:**
  - profit per day, return and hit rate;
  - best and worst items;
  - gold and stock of all your characters;
  - market lists and the time-of-week price pattern.
- **History.** Right-click an item to compare hourly prices over 24 hours or daily prices over
  7 or 30 days. Item tooltips show prices and how old they are.
- **Shared scans:** pool full scans with every Forever Flip user of your realm over a hidden channel,
  with your guild, group or friends, or with the whole community through GitHub ([Forever Flip Sync](docs/community.md)); full scans are archived unchanged
  in [Forever Flip community data](https://github.com/ErorNya/ForeverFlip-Data).
- Use **This character / All characters** in Analytics or the Journal to see one character or
  everyone on this realm. The combined Journal is read-only. **Next character** filters it further.
  Days begin at your own midnight. The CSV includes the owner,
  house and retained interval for each character, up to 500 events each. A purchase can be filtered
  by its house. An invoice without a recorded house stays under **Unknown**.
- Ctrl-click rows to toggle them and Shift-click to select a range in the Journal, Selling or
  Analytics. The footer totals the selected rows without placing orders or changing stock.
- A LibDataBroker display can show wallet gold, deal count and scan age. Click the entry to open
  Forever Flip at the auction house or its options elsewhere.
- **Safety:** a spending limit per visit, cheap lots left for others, and tooltip advice: vendor,
  disenchant or auction house.
- **Comfort:** key bindings (including "buy the next best deal"), five trading profiles and one
  personal profile, `ForeverFlipAPI` for other addons, English and Ukrainian.

## Installation

**Current stable release: [0x39](https://github.com/ErorNya/ForeverFlip/releases/tag/v3.9.0)**.
See the [changelog](CHANGELOG.md) for what changed in each version.

### Forever Flip 0x39 + Sync 0xAG

The addon and the app share version `3.9.0`. The app is optional. It is `ForeverFlipSync.exe` on Windows and
`ForeverFlipSync-linux-x86_64` on [Linux](https://github.com/ErorNya/ForeverFlipSync#linux).

1. Download the addon ZIP and, if you use it, the app from the same
   [release](https://github.com/ErorNya/ForeverFlip/releases/latest).
2. Exit WoW and quit Sync from the tray. Back up `Interface/AddOns/ForeverFlip` and each account's
   `WTF/Account/<ACCOUNT>/SavedVariables/` folder. Keep a copy of your Sync profile too.
3. Update Sync first if you use it. Let Sync install the addon or replace the `ForeverFlip` folder
   under `Interface/AddOns/` with the one from the archive. Start WoW again so it reads the new files.
4. Open the auction house to choose a layout, trading profile and limits. Open each profession
   once to load your recipes. Set shortcuts under **Key Bindings → AddOns → Forever Flip**.

> [!IMPORTANT]
> **Upgrading from 0x38** keeps your settings, journal, stock and price history. Full scans and sending them now start only with
> your click. If you had a switch for that on, the chat names it at login with the button that does it now.
>
> **Upgrading from 0x37** keeps your settings, journal, stock and price history. 0x37 cannot read the compressed price
> history, so keep your backup.
>
> **Upgrading from 0x36** keeps them too. The setup window opens once and lists every setting it would change.
>
> **Upgrading from 0x34** keeps your journal, stock and price history too. Posting limits now apply to
> all items. The craft queue and per-item posting rules are gone. Keep your
> [backup](docs/saved-data.md#upgrading-from-0x34) because 0x34 cannot read the new history layout.
>
> If you installed while playing, exit the game completely. A `/reload` alone misses the new files.

> [!TIP]
> To update, replace the `ForeverFlip` folder or let the
> [Forever Flip Sync helper](docs/community.md#addon-updates-and-beta-testing) do it: it installs new
> releases by itself, and new betas too if you tick **Beta versions**. Your data lives in
> `WTF/Account/<ACCOUNT>/SavedVariables/ForeverFlip.lua`; Forever Flip Sync keeps its own settings
> in `%APPDATA%\ForeverFlipSync` or the portable copy's `data` folder.
> [Get seven days of site prices](docs/community.md#site-prices) without signing in.

| Requirement | |
|---|---|
| Game | WoW Forever 1.60.1 (Interface `16001`). Retail (`120105`, `120107`) still needs in-game verification. |
| Dependencies | LibStub, [LibAHTab](https://www.curseforge.com/wow/addons/libahtab), CallbackHandler and LibDataBroker are bundled. The optional Sync app shares the addon's version number. |
| Optional | [auxForever](https://github.com/TylerHampton/aux-forever) prices fill in materials Forever Flip has not seen yet |
| Works next to | Auctionator, TradeSkillMaster and other auction addons |

## Quick start

1. Open the auction house. Choose **Expert mode** in Forever Flip for the full list of strategies.
2. Click **Full scan** and let the progress bar finish. The sniper can be enabled in Settings.
3. Open **Deals → To vendor** and select a qualifying deal. After a live check shows **ready**,
   click **Buy**. For stackable goods, also click **Confirm purchase** once the game quotes the price.
4. Sell vendor deals, and everything else a merchant pays the most for, at any merchant with
   **Sell to vendor**. Post resale purchases with
   **Selling → For sale → Post next bought**.

**Resale** can show asking prices for review after the first scan. Run **Full scan** again
when the cooldown ends to start measuring sales. Check **To vendor** for positive margins
below your limits. Review rows stay out of purchases, Check all and profit totals.

## Commands and key bindings

| Command | Action |
|---|---|
| `/ff`, `/foreverflip` | Version and a short hint |
| `/ff diag` | Statistics of the last full scan |
| `/ff probe` | After a full scan: save item links for work on language-independent gear prices |
| `/ff rescan` | Allow a full scan right away after the server did not answer |
| `/ff export` | The journal as CSV, ready to copy |
| `/ff trace` | Show the recent trace and slow-operation diagnostics |
| `/ff client` | Try the newer game calls the addon uses once, and list which work, for a report to the developer |
| `/ff dev` | Toggle DEV mode (off by default). Open **Settings → Data → Diagnostics** for scan timings, deal diagnostics and trace controls. |
| `/ff lang en` · `/ff lang uk` | Switch the language (after `/reload`) |

The Key Bindings window has six bindings (also set on **Settings → Shortcuts**):

- Buy or confirm the selected deal
- Buy the next best deal (each press: check, buy, confirm)
- Post next bought (then Post all)
- Cancel the next undercut auction
- Full scan
- Allow or forbid selling and posting (the item under the mouse, in your bags)

## Documentation

| Document | What is inside |
|---|---|
| [User guide](docs/user-guide.md) | Every page, button, status, setting and message |
| [How it works](docs/how-it-works.md) | Scans, the sniper, sales tracking, deal maths, limits and safety rules |
| [Sales model](docs/analytics-model.md) | How **Sale chance** and **Est./day** are calculated |
| [Architecture](docs/architecture.md) | Modules, load order, events and data flow |
| [Saved data](docs/saved-data.md) | Layout of the `ForeverFlipData` SavedVariables file |
| [Community scans](docs/community.md) | The Forever Flip Sync helper and the community data repository |
| [Promotion](docs/promotion.md) | Addon-site uploads, release posts, the shot list and the public numbers |
| [First scan](docs/first-scan.md) · [Перший скан](docs/first-scan-uk.md) | Compare two offers and check a price without buying anything |
| [API](docs/api.md) | `ForeverFlipAPI` for other addons |
| [Testing](docs/testing.md) | The in-game checks and the automated tests (Ukrainian) |

## Questions and answers

### Is there a free flipping addon for WoW Forever?

Yes. Forever Flip is free software under the GNU GPL version 3. It shows a deal's profit before you
buy and leaves the final action to you.

### Does it work without Sync?

Yes. Local scans, the journal, price history and live checks work without Sync. The optional
desktop app adds community prices, shared scans and updates.

### Does it buy by itself?

No. Every purchase, bid, post and cancel needs your click or key press. Background work only reads
the auction house.

### Does it run beside Auctionator?

Yes. Forever Flip can run beside Auctionator and other auction-house addons. It does not import TSM
prices. Sync is the optional source for community prices.

### Why do I see mostly Market reset?

A reset can qualify for one speculative unit before there are measured sales. Resale needs
evidence of demand. **To vendor** checks profit per unit, total profit and return separately.
See **Settings → Data → Diagnostics** for the rejection counts. **Settings → Buying** controls review
rows. Check the minimum profit and return under **Settings → Profile → Vendor limits**.
The vendor price margin is under **Settings → Buying → Vendor safeguards**.

### The Buy button stays grey

A deal can be bought only when it is **ready**, checked in the last 5 minutes, while no purchase or
post of yours runs and no search you asked for is waiting. The sniper and Check all do not turn Buy
off: if the auction house is still answering one of their searches, the click says so and pauses
them, and the next click buys. Use **Check price** to refresh a listing. Rows marked **no sales** or
**below limits** are for review until they qualify.

### The scan does not start

The server allows one full scan per 15 minutes **per account**, and another addon may have used the
window. Wait for the countdown on the button, or use `/ff rescan` if the server did not answer.

### Is the profit guaranteed?

No. Other players see the same lots, and sales are an estimate. Several safeguards limit the risk:

- each resale buys at most about one day of sales;
- the resale price is capped at what real sales reached;
- items whose stock does not sell, or keeps coming back unsold, are trusted less;
- a purchase that fails because someone was faster costs nothing.

### What has not been confirmed on WoW Forever yet?

These are taken from Classic and checked in a simulated client only:

- the 15% cut of neutral auction houses, which is corrected from your sale invoices;
- the disenchanting table.

The [in-game checklist](docs/testing.md#in-game-checklist) lists what to try.

### Can someone spoil the community prices with a fake scan?

Not easily. Anyone with a GitHub account can share scans, but:

- every scan is sealed by the addon while it reads it, so a scan edited afterwards is refused;
- a scan reaches the community prices only when another player's scan confirms it, and only with the
  items whose prices agree;
- deals always come from your own scans and live checks.

See [Safeguards](docs/community.md#safeguards).

### How do I report a bug?

1. Type `/reload`.
2. Copy the `errors` section of `WTF/Account/<ACCOUNT>/SavedVariables/ForeverFlip.lua`, plus the
   output of `/ff diag`.
3. Paste both into a [bug report](https://github.com/ErorNya/ForeverFlip/issues/new/choose).

Questions go to [Discussions](https://github.com/ErorNya/ForeverFlip/discussions). A security
problem is reported privately: see the [security policy](SECURITY.md).

## Local development

You need Python 3.12 and [StyLua](https://github.com/JohnnyMorganz/StyLua). The tests run the real
addon code in Lua 5.1 through [lupa](https://github.com/scoder/lupa), against a simulated WoW client
and auction house.

```bash
python -m pip install -r requirements-dev.txt
python tools/devflow.py test          # one process per module; `test <word>` narrows it
stylua --check ForeverFlip
python -m pyflakes tools tests
python tools/build.py
python tools/savedata.py backup       # copy the saved data out of the game (`list`, `restore <name>`)
```

`tools/build.py` checks the TOC and the version, runs the tests, writes `dist/ForeverFlip-<version>.zip`
and prints its SHA-256.

## Community Discord

**EN**

Join the [Forever Flip Discord](https://discord.gg/4GCQkCXE2S) for help, auction strategies, shared scans and beta feedback.

**UA**

Приєднуйся до [Discord Forever Flip](https://discord.gg/4GCQkCXE2S), щоб отримати допомогу, обговорити стратегії аукціону, спільні скани й бета-тестування.

## Contributing

Bug reports, observations of how the WoW Forever server behaves, ideas and pull requests are welcome.

- [Contributing guide](CONTRIBUTING.md): the code style, tests, the local flow and releases.
- [Code of conduct](CODE_OF_CONDUCT.md): how we talk to each other.
- [Security policy](SECURITY.md): how to report a security problem privately.
- [Discussions](https://github.com/ErorNya/ForeverFlip/discussions): questions, ideas and beta
  feedback that is not a bug.

## License

This version of the original addon code uses [GNU GPL version 3 only](LICENSE).
Read [NOTICE.md](NOTICE.md) for the additional permission to use the WoW interfaces and
LibDataBroker, the earlier MIT grants and the separate icon, font and data terms.
If you redistribute a modified version, identify the changes and their dates, preserve
the notices and provide the corresponding source under the GPL. Do not imply endorsement.

The addon embeds LibStub (public domain) and LibAHTab
(MIT, [its licence](ForeverFlip/Libs/LibAHTab/LICENSE)), plus unchanged copies of
[CallbackHandler-1.0](ForeverFlip/Libs/CallbackHandler-1.0/LICENSE.txt) (BSD) and
[LibDataBroker-1.1](ForeverFlip/Libs/LibDataBroker-1.1/NOTICE.txt) (all rights reserved,
embedded per the [author's instructions](https://www.wowace.com/projects/libdatabroker-1-1)).

<sub>World of Warcraft is a trademark of Blizzard Entertainment. Forever Flip is a fan-made addon and
is not affiliated with or endorsed by Blizzard Entertainment.</sub>
