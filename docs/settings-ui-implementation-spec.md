# ТЗ для Claude Code

## Settings, типографика, шапка и фон Forever Flip

### Статус документа

- Документ описывает реализацию утверждённого предпросмотра в реальном аддоне.
- Основная цель — перенести поведение и порядок настроек в Modern UI, сохранив совместимость с Classic, Retail, WoW Forever и существующими SavedVariables.
- Изменения должны выполняться в текущей архитектуре Forever Flip. Нельзя добавлять отдельный параллельный Settings runtime.
- Визуальный эталон шапки сохранён в `addon/docs/assets/settings-header-reference.png`.
- Impeccable использован для фиксации incumbent visual system. Это refinement текущей системы, а не замена продукта новым визуальным миром.

## 1. Обязательные ограничения

1. Нельзя менять формат существующих SavedVariables и нельзя удалять старые ключи.
2. Старые preset keys `careful`, `balanced`, `aggressive`, `hardcore`, `vendorHunter` должны продолжать импортироваться и применяться.
3. Видимый список профилей должен использовать следующий порядок

   `Balanced → Opportunity → All Deals → Capital guard → Vendor hunter`.

4. `Safe start` больше не показывается. Старый key `careful` остаётся скрытым legacy alias для миграций, импорта и старых макросов.
5. `Hardcore` переименовывается только в интерфейсе в `Capital guard`. Stable key `hardcore` не меняется.
6. Все покупки, ставки, публикации и отмены требуют отдельного прямого действия игрока.
7. Settings не должен создавать неработающие элементы. Любой новый переключатель обязан менять конкретное состояние или явно вести к существующему маршруту.
8. Lua остаётся Lua 5.1. Нельзя использовать синтаксис более новой версии.
9. Английский source text и украинская локализация должны быть добавлены одновременно. Русский клиент продолжает использовать английский fallback.
10. Modern и Classic используют одну модель данных и названия. Геометрия Classic остаётся собственной.

## 2. Источники истины в коде

Работать с этими файлами и не обходить их локальными копиями логики

| Зона | Файл | Обязанность |
|---|---|---|
| SavedVariables и миграции | `addon/ForeverFlip/Core/Data.lua` | defaults, presets, schema migrations, import-safe values |
| Settings UI | `addon/ForeverFlip/UI/UISettings.lua` | fields, cards, profile controls, unit controls, save flow |
| Deals aggregation | `addon/ForeverFlip/UI/UIDeals.lua` | All routes, route filters, selected-row guards, counts |
| Main settings navigation | `addon/ForeverFlip/UI/UI.lua` | page groups and page order |
| Visual theme | `addon/ForeverFlip/UI/UITheme.lua` | colors, font objects, surfaces, textures, pixel snapping |
| Modern header | `addon/ForeverFlip/UI/UIWindow.lua` | header tabs, active state, scale, drag and edge docking |
| Classic settings | `addon/ForeverFlip/Classic/ClassicSettings.lua` | same fields and semantics with Classic geometry |
| Strategy sources | `Modules/Bids.lua`, `Modules/Transfer.lua`, `Modules/Crafting.lua`, `Modules/Levelling.lua`, `Modules/Shopping.lua` | dedicated data adapters |
| Asset generation | `addon/tools/make_kit.py`, `addon/tools/icons/header.py` | deterministic TGA generation |

Do not put auction-house API calls in UI settings. Do not duplicate market formulas in UI code. Use `Modules/Market.lua` and `Modules/Deals.lua` as the calculation source.

## 3. Page order and information architecture

Settings pages must appear in this exact order from left to right

`Profile, Buying, Selling, Scanning, Alerts, Interface, Tooltips, Shortcuts, Data`.

The chapter order must match the order already used by the user in the main add-on. Inside every chapter, cards follow the source tab order from top to bottom and columns read left to right. The first page is Profile. Data is always last.

Sharing is part of scan history and belongs inside Scanning. Do not duplicate sharing controls in another page.

Cards must auto-size to their content. Two columns are allowed only when both columns fit. A narrow window switches to one reading flow. Do not use equal-height columns, artificial `min-height`, empty placeholder cards or invisible reserved rows.

## 4. Profile page

### 4.1 Visible profile cards

#### Balanced

- Stable key `balanced`.
- Description `Steady turnover with measured risk`.
- Existing calibrated thresholds remain the source values.

#### Opportunity

- Stable key `aggressive` may be retained for compatibility if the current data uses that key.
- Display label is exactly `Opportunity`.
- Description `More volume, thinner margins`.

#### All Deals

- New visible profile key `allDeals`.
- Card title `All Deals`.
- Subtitle `Very High Risk`.
- Red card border, red tinted surface and red icon.
- The card is placed in the middle of the five-card row.
- Summary text is exactly `No limits • All strategies`.
- The card must not promise profit, safety or probability of sale.

Set these values to zero

- `dealMinProfit`
- `dealMinROI`
- `minProfit`
- `minROI`
- `vendorMinProfit`
- `vendorMinDeal`
- `vendorMinROI`
- `spendShare`
- `itemShare`
- `alertMinProfit`
- Buying threshold for Sale chance
- Buying maximum deal cost
- visit budget
- market reset item, day and wallet limits
- vendor margin
- leave-for-others amount
- Selling profit floor
- Selling price floor
- relist gain
- undercut amount
- maximum price cap

Turn off these guard switches

- `profileLimits`
- `allReadyOnly`
- `allHideWeak`
- `belowMin`
- `matchLowest`
- `sellHideNoHistory`
- `sellHideBelowFloor`

All strategy toggles must be enabled. Values where zero is structurally invalid use the explicit unlimited sentinel. `stackShare` stays at `100%` and `listingCap` stays at `0` for unlimited. The UI must explain this in the Why these values dialog.

Applying All Deals must not force `profileLimits` back to true. Applying a profile is atomic across Profile, Buying and Selling. Unsaved fields require the existing confirmation dialog before replacement.

#### Capital guard

- Stable key `hardcore`.
- Visible title `Capital guard`.
- Description `Small exposure, strict exits`.
- No change to the stable key, saved profile data or import format.

#### Vendor hunter

- Stable key `vendorHunter`.
- Display label remains `Vendor hunter`.
- Description `Low-risk merchant flips`.

### 4.2 Profile reset and new install

- New visible default is `Balanced`.
- Reset Settings restores `Balanced` and clears personal profile slots.
- Existing users keep their current values.
- Existing `careful` values are readable and can be imported, but the card is hidden.
- Export and import must preserve stable key, display label, canonical values, units and Buying/Selling switches.

### 4.3 Why these values

The dialog must distinguish measured evidence from assumptions. For All Deals it must say that the profile removes safety gates and is not a profitability guarantee. It must show the exact values applied, the active route switches and the formula used by the add-on.

## 5. Profile fields

Profile contains these groups in this order

1. Every deal
   - `dealMinProfit`
   - `dealMinROI`
2. Resale limits
   - `minProfit`
   - `minROI`
3. Vendor limits
   - `vendorMinProfit`
   - `vendorMinDeal`
   - `vendorMinROI`
4. Spending limits
   - `spendShare`
   - `itemShare`
5. Trade alerts
   - `alertMinProfit`

Every field needs a precise hint with its denominator, unit, range and zero semantics.

## 6. Buying page

Cards must appear in Deals order

1. Filters for Deals, which hold on every page of Deals except Crafting and Levelling
   - `allReadyOnly`
   - `allHideWeak`
   - `allMinSaleChance`
   - `allMaxGold`
2. Checks and buying
   - `profileLimits`
   - `reviewLeads`
3. Market reset
   - item limit
   - day limit
   - wallet share
4. Strategies in All
5. Purchase limits
   - `spendLimit`
6. Vendor safeguards
   - `vendorMargin`
   - `leaveLots`

### 6.1 Strategies in All

The current UI must show seven real switches in this order

`Resale, Market reset, Bids, To vendor, Between houses, Shopping list, Disenchant`.

Crafting and Levelling remain dedicated pages and are not All filters. The header count is `enabled of 7 shown`.

Each switch filters rows in Deals → All only. The dedicated page remains available. A disabled route must not be reintroduced by selected-row exceptions.

The current `UIDeals.lua` `allSwitch` table supports only part of the target. Extend the aggregator with explicit route adapters for the seven listed routes

- Resale and Market reset use existing `F.Deals` rows.
- To vendor and Disenchant use existing deal rows.
- Shopping list uses existing `mode = shop` rows.
- Between houses recognises existing transfer rows with `transfer = true` and must not duplicate them as ordinary Shopping list rows.
- Bids reads `F.Bids.current()` and produces informational rows with a dedicated Bids action.

Bids and transfer plan rows must never become buyable `F.Deals` rows. They must never be passed to Buy or Check all. They may open their dedicated page. Crafting and Levelling are dedicated pages and are outside the All filter set.

All filters must apply consistently to list rows, counts, empty states and selected-row guards. `allReadyOnly`, `profileLimits`, `allMinSaleChance` and `allMaxGold` must be applied after route selection and before display. Transfer rows must be classified once.

## 7. Selling page

Cards and fields

1. Price protection
   - `sellMinReturn`
   - `minPricePercent`
   - `belowMin`
2. Inventory reserve
   - reserve share or units
   - stack share or units
3. My auctions
   - listing cap
   - relist gain
   - `flagStale`
4. Undercuts
   - undercut percent or exact value
   - `matchLowest`
   - `skipOwn`
5. Market limits
   - maximum price percent or exact value
   - `adaptivePrice`
6. Visibility
   - `sellHideNoHistory`
   - `sellHideBelowFloor`

No Copper Ore example or empty illustrative card belongs in Settings.

## 8. Scanning and Sharing

Scanning owns all of these controls

- `backgroundSearch`
- `clearDeals`, `clearDealsMinutes`, `clearDealsOnQuit`, `clearDealsOnSwitch`
- `sniper`
- `sniperNoGear`
- `learnBrowsing`
- Send my scan to the community (a button, no setting)
- `shareReceive`
- `shareChannel`

Keep Sync status and manual history send/import controls in the same chapter. Do not create a second Sharing page or duplicate these rows.

## 9. Alerts, Interface, Tooltips, Shortcuts and Data

### Alerts

- Chat tab
- Auction notices
- Chat channels
- Sound
- banner duration in Percent or Exact
- repeat interval in Percent or Exact

### Interface

- appearance, money format, compact rows, language
- Manual or Pixel Perfect scale
- text size and reduced motion
- opening mode, starting tab and start page
- minimap button, edge docking and merchant window
- accent selection

### Tooltips

Keep each individual line toggle under Item tooltip, Demand and Your data. Do not merge unrelated lines into a single opaque switch.

### Shortcuts

Keep existing bindings and game shortcuts. Each protected action still needs a separate player press.

### Data

Data is the final page. It contains Saved data, Hidden from results, Settings package, Reset, Diagnostics, Advisor and Analytics, and Community. Rows remain visible after a clear operation with zeroed values and disabled actions. Do not leave empty cards or blank rows.

## 10. Percent and Exact system

Each setting has one canonical stored value. The selected display unit is stored separately, for example in a versioned `settingsUnits` map. Never store two independent values that can diverge.

Switching Percent and Exact converts the current draft without losing precision. The conversion must keep the same economic value. Unsaved draft values and selected units survive a page redraw.

Money input accepts forms such as `2g 5s 3c`, `1.5g`, `25s` and plain numeric input according to the field type. Validate field range, integer requirements, copper precision and zero semantics before Save. A malformed field blocks the whole save and cannot partially apply.

Hints must state the denominator, including wallet, starting gold, purchase cost, vendor payout, usual price, available units or remaining gold.

Save updates scan calculations only when a calculation-affecting field changed. Unit choice alone must not trigger a market reprice.

Export and import preserve unit modes. The reader accepts old package versions, rejects unknown format values, validates enums and numeric bounds and never executes imported text.

## 11. Font specification

The screenshot chapter labels use the Cascadia-derived tracked face. In the addon this role is `Codex-Mono.ttf`, exposed through `UITheme.lua` as `T.tracked()` or `T.mono()`. This is the primary UI face for navigation and compact UI chrome.

Use the shipped fonts only

| Role | File | Usage |
|---|---|---|
| Primary body and normal controls | `Media/Codex-Regular.ttf` | settings labels, normal controls, readable copy |
| Long descriptions | `Media/Codex-Body.ttf` | hints, dialogs and explanatory text |
| Strong emphasis | `Media/Codex-SemiBold.ttf` | headings, selected labels and primary button captions |
| Tracked chapter labels | `Media/Codex-Mono.ttf` | BUY, SELL, AUCTIONS, FOREVER FLIP, uppercase headings and table headers |
| Standard mono fallback | `Media/CascadiaMono.ttf` | numeric and localized mono role when the tracked face is unsuitable |
| Small hints | `Media/Codex-Small.ttf` | compact helper text |
| Status | `Media/Codex-Status.ttf` | status line and toast text |
| Figures | `Media/Codex-Figures.ttf` | money, metrics and tabular values |
| Captions | `Media/Codex-Caption.ttf` | small captions |
| Wordmark only | `Media/Codex-Display.ttf` | Forever Flip wordmark. Never use for general copy |

All font assignment goes through `UITheme.lua` factories. Do not scatter direct `SetFont` calls. Do not mutate global Blizzard FontObjects. Keep fallback to native game fonts for locales without verified glyph coverage and for Warcraft look.

The implementation must verify Latin, Cyrillic and Ukrainian glyphs, font load failure fallback and the following locales

`enUS, enGB, deDE, esES, esMX, frFR, itIT, ptBR, ruRU, ukUA, koKR, zhCN, zhTW`.

The existing license files `Media/Inter-OFL.txt` and `Media/Cascadia-OFL.txt` remain in the package.

## 12. Header specification

`UIWindow.lua` is the source of truth. Preserve the existing header structure and behavior

- header height `W.HEAD = 54`
- tab order `Buy, Sell, Auctions, Forever Flip, More`
- brand mark and icon placement from `buildHeader()` and `headerTab()`
- house, gold, mode and close controls at the right
- draggable header
- edge docking and reachable positioning
- stable layout after reload, resize, `UI_SCALE_CHANGED` and `DISPLAY_SIZE_CHANGED`

The active chapter text must be white. Preserve the existing branch in `headerTab():select()`

```lua
local c = on and C.white or C.muted
fs:SetTextColor(c[1], c[2], c[3])
```

Measured reference values from the supplied image are `#EEEEEE` for active text, `#A4A4A4` for inactive text and `#7775FF` for the two-pixel active underline. The active text must not use `C.word`, violet text or a neon text shadow. The active background wash and underline may remain violet.

Reuse `Media/Codex-header.tga` for the header glyphs and wordmark atlas and `Media/Codex-toolbar.tga` for projected active selection and toolbar surfaces. Keep the existing UVs and pixel-perfect branches. Do not hardcode a 155 pixel underline because localized labels have different widths.

## 13. Background specification

The Settings shell must use the existing Modern plate system, not a second CSS-style renderer.

Visual layers from back to front

1. window shadow
2. near-black plate, base approximately `#141414`
3. diagonal 135 degree hatch with one-pixel lines repeating every 14 pixels at the design scale
4. subtle violet radial light near the upper-left shell corner
5. header gradient and one-pixel border
6. card and field surfaces
7. active and focus layers

Use `UITheme.lua` `T.box`, `T.slice9`, tiled hatch and existing window material. Reuse these assets

- `Codex-shadow.tga`
- `Codex-frame.tga`
- `Codex-frame-ring.tga`
- `Codex-frame-lit.tga`
- `Codex-window-light.tga`
- `Codex-hatch.tga`
- `Codex-weave.tga`
- `Codex-weave-small.tga`
- `Codex-toolbar.tga`
- `Codex-header.tga`
- `Codex-sides.tga`
- `Codex-edge.tga`

The current TGA assets are already packaged by `tools/build.py`. No new binary assets are required for this request. If a missing asset is discovered, generate it deterministically with `tools/make_kit.py` and update `tests/test_theme_textures.py` whitelist coverage. Never download assets at runtime. Keep alpha, RLE TGA format, top-left origin, texture filtering and 9-slice margins consistent with the current pipeline.

Do not copy the preview body's gray outer canvas or noise layer into the addon. The gray canvas exists only to frame the screenshot. The in-game shell owns the background.

## 14. UI scale and geometry

Reuse the current scale flow in `UIWindow.lua` and `UITheme.lua`

- manual scale is clamped to 70–130 percent
- Pixel Perfect uses physical-pixel ratio and the existing fit calculation
- `UI_SCALE_CHANGED` and `DISPLAY_SIZE_CHANGED` recompute fit and fonts
- `T.refreshFonts()`, `refreshEdges`, `UI.refreshSettingPixels`, `W.refreshHeaderScale` and reachability checks remain in the flow
- do not multiply an already scaled value a second time
- preserve five-percent manual scale steps if the control currently uses them
- never scale native tooltips or Blizzard containers through the addon window scale
- snap final edges and one-pixel rules against the owning frame's physical ratio

Required QA matrix

| Dimension | Values |
|---|---|
| Viewport | 1280×720, 1920×1080, 2560×1440 |
| Manual scale | 70%, 100%, 130% |
| Pixel Perfect | off, on |
| Locale | English, Ukrainian, Russian fallback, Korean fallback |
| Layout | Modern, Classic |
| Density | compact rows off, compact rows on |
| Motion | reduced motion off, reduced motion on |
| Position | centered, edge-docked, after reload |

The settings content scrolls inside its content region. The footer remains visible. No field, card, header tab or button may exit the window at any scale or locale.

## 15. Accessibility and interaction

- Every switch has a stable key, visible label, hint, role and checked state.
- Percent and Exact controls use one group label and expose the selected unit.
- Profile cards expose title, subtitle, risk level and selected state without relying on color alone.
- All Deals says `Very High Risk` in text as well as red styling.
- Keyboard order follows page order and left-to-right columns.
- Focus rings remain visible at every scale.
- Reduced motion disables page and header transitions while preserving state changes.
- Scroll wheel, keyboard scrolling and controller navigation must remain usable.

## 16. Migrations and compatibility

Add ordered migrations only at the end of the existing migration list.

- Initialize missing seven strategy flags to true.
- Initialize the unit map from current field types.
- Keep `hideUnlearned` readable even though it is no longer a Settings field.
- Keep old `careful` and `hardcore` keys readable.
- Add `allDeals` profile data without overwriting existing user values.
- Set the new-install and reset visible profile to Balanced only when the product decision is accepted. Existing values must remain untouched.
- Preserve old export package versions with a backward reader and bump the current export version.

## 17. Tests and acceptance

Update or add tests in these areas

- `tests/test_settings_merged.py` for page order, profile application, atomic Buying/Selling changes, unit conversions, reset and Modern/Classic parity
- `tests/test_preferences.py` for visible profile labels, hidden Safe start compatibility and seven strategy switches
- `tests/test_tables.py` for route filtering, route counts and no duplicates
- `tests/test_ready_only.py` for ready-only behavior across all routes
- `tests/test_settings_pixels.py` for no overflow, pixel snapping, card sizing, active white header text, hatch and scale matrix
- `tests/test_header_glyphs.py` for atlas UVs, active and inactive glyph states and scale updates
- `tests/test_window.py` and `tests/test_window_details.py` for 70–130 percent, Pixel Perfect, edge docking and display changes
- `tests/test_theme_textures.py` for all reused Codex assets and font objects
- `tests/test_window_parity.py` and `tests/test_warcraft_look.py` for font fallback and Modern/Classic parity

Run focused tests first

```text
./acx test test_settings_merged
./acx test test_preferences
./acx test test_tables
./acx test test_ready_only
./acx test test_settings_pixels
```

Then run the full project check

```text
./acx check
```

### Manual acceptance checklist

1. Open Profile and confirm the five visible cards and their order.
2. Select All Deals and confirm every core, Buying and Selling limit is zero or an explicit unlimited sentinel.
3. Confirm All Deals does not turn `profileLimits` on.
4. Open Buying and toggle every one of the seven strategy filters.
5. Confirm the count changes from `7 of 7 shown` and dedicated pages remain accessible.
6. Confirm transfer rows are not duplicated in Shopping list and Between houses.
7. Confirm Bids, Crafting and Levelling rows never expose a Buy or Check all action.
8. Switch every Percent field to Exact and back, then reload and verify equivalent values.
9. Export, import and reset settings. Confirm unit modes and stable profile keys survive.
10. Open every page at 70%, 100% and 130% on the viewport matrix.
11. Verify no cards, footer, controls or text leave the window.
12. Confirm active `Forever Flip` text is white and inactive chapter text is muted.
13. Confirm the active underline remains two physical pixels and keeps its accent color.
14. Confirm the hatch, plate, glow, frame and header use the existing Codex assets.
15. Repeat Modern and Classic checks in English and Ukrainian.

## 18. Definition of done

The implementation is complete only when the visible Settings order, profile semantics, seven All filters, Percent/Exact persistence, font roles, header colors, background layers, scale behavior, migrations, tests and manual acceptance checklist all pass. A screenshot that looks correct at one size is insufficient.

