# Forever Flip UI rebuild

## Назначение

Этот документ является исчерпывающим техническим заданием для Claude Code. Цель работы — пересобрать весь пользовательский интерфейс Forever Flip по текущему утверждённому виду, сохранив поведение аддона, совместимость сохранённых данных и ограничения WoW API.

Сборка должна использовать существующий Lua-рендерер аддона. HTML-файлы из `studio/addon/sketches/` нужны как визуальная эталонная модель и источник измерений. Они не должны становиться вторым runtime, встроенным webview или заменой WoW-виджетам.

Канонический тёмный стиль, токены, шрифты и пиксельные материалы уже находятся в `ForeverFlip/UI/UITheme.lua` и `ForeverFlip/Media`. Не придумывать близкие аналоги, если нужный ресурс уже есть.

## Результат

В конце работы должны быть готовы следующие части.

- Единое окно Forever Flip с верхней шапкой, собственной навигацией, страницами и режимом Simple.
- Все страницы из раздела Windows ниже, включая состояния загрузки, пустые результаты, ошибки, hover, focus, selected, disabled и progress.
- Общая тема Modern и палитра Warcraft в качестве переключаемого оформления. Layout и поведение у них общие.
- Первая настройка и окно после обновления с пятью шагами, ссылками Discord и Sync через GitHub и флажком `Don't show after updates`.
- Системный item tooltip с дополнительными блоками Forever Flip при наведении. Отдельная кнопка `Item tooltip` в окнах не используется.
- Графики с режимами `History`, `Buy time`, `Sell time` и остальными режимами, которые уже поддерживает текущий код.
- Валютные иконки, табличные колонки, анимации, нижние панели и карточки из текущей версии.
- Оптимизированный комплект ассетов из `ForeverFlip/Media` и воспроизводимый pipeline их генерации.
- Автоматические и ручные проверки из раздела QA.

## Обязательные ограничения

- Lua остаётся Lua 5.1. Нельзя использовать синтаксис более новой версии.
- Сохранённые переменные, их имена, wire format и версии релиза сохраняются. Новые поля добавляются только через последнюю миграцию.
- Вызовы `C_AuctionHouse` остаются в `Modules/AH.lua`. Настройки не вызывают API аукциона напрямую.
- Расчёты остаются в `Modules/Market.lua`, `Modules/Deals.lua`, `Modules/Analytics.lua`, `Modules/Trade.lua` и соответствующих сервисах.
- Любая покупка, ставка, публикация или отмена требует отдельного прямого нажатия игрока.
- Автоматическое повторение защищённого действия после закрытия подтверждения запрещено.
- Английская строка и украинский перевод добавляются одновременно. Русский клиент использует английский fallback.
- Classic, Modern и Warcraft используют одну модель данных. Геометрия Classic может отличаться, но смысл и порядок страниц не расходятся.
- Classic 3.5 не показывается как отдельный продуктовый стиль. Нужный внешний вид называется `Warcraft` и использует общую современную компоновку. Старый `classicUI` остаётся читаемым для миграций и старых сохранений, но новый selector предлагает Modern и Warcraft.
- Нельзя копировать серый внешний canvas или шум из HTML-превью внутрь игрового окна.
- Нельзя добавлять пустые карточки, невидимые резервные строки, равную высоту колонок или искусственные отступы.

## Источники истины

| Зона | Канонический источник | Что брать оттуда |
|---|---|---|
| Окно и шапка | `ForeverFlip/UI/UIWindow.lua` | frame, drag, tabs, house, wallet, Simple, close, docking, scale |
| Палитра и материалы | `ForeverFlip/UI/UITheme.lua` | цвета, font factories, TGA surfaces, 9-slice, pixel snapping, Warcraft palette |
| Навигация | `ForeverFlip/UI/UI.lua` | `UI.GROUPS`, `UI.NAV_ICONS`, page aliases, counters, chip order |
| Deals и Journal | `ForeverFlip/UI/UIDeals.lua`, `UIJournal.lua` | columns, filters, route guards, All, counts, journal strategy rows |
| Shopping | `ForeverFlip/UI/UIShopping.lua` | plan editor, quantity, budget, hidden list, import and buy actions |
| Selling | `ForeverFlip/UI/UISelling.lua` | For sale, Hidden, My auctions, Undercuts, posting controls and lower bar |
| Analytics | `ForeverFlip/UI/UIAnalytics.lua`, `UIHistory.lua`, `UIStatus.lua` | tiles, chart ranges, history data, mode selectors and text placement |
| Advisor | `ForeverFlip/UI/UIAdvisor.lua` | Plan, Stock review, Gathering, Houses, Rivals and Warehouse tables |
| Crafting and Levelling | `UICrafting.lua`, `UILevelling.lua` | recipe table, learned-only control, material table, queue and level plan |
| Transfer | `UITransfer.lua` | Between houses route and offer cards |
| Merchant | `UIMerchant.lua` | merchant offers, buyback and native merchant bridge |
| Settings | `UISettings.lua`, `UISettingsForm.lua`, `Core/Rules.lua` | page order, fields, profiles, unit conversion and atomic save |
| Tooltip | `UITooltip.lua`, `UI.lua` | item hover lifecycle and Forever Flip blocks |
| Data and migration | `Core/Data.lua`, `Core/Rules.lua` | defaults, migration, import/export and unit storage |
| Preview | `studio/addon/sketches/forever_flip_web.html` | visual proportions and interaction model only |
| Asset generation | `tools/make_kit.py`, `tools/icons/render.mjs`, `tools/icons/goods.mjs`, `tools/icons/header.py` | deterministic source for every bundled material |

## Information architecture

### Main window order

The side navigation is always rendered from top to bottom in this order.

1. Deals
2. Shopping list
3. Selling
4. Advisor
5. Analytics
6. Settings

The open group exposes its subpages as chips or a second row. Chips are read left to right. The order must never be alphabetically sorted by locale.

### Group pages

| Group | Page order |
|---|---|
| Deals | All, Resale, Market reset, Bids, To vendor, Between houses, Disenchant, Crafting, Levelling |
| Shopping list | My list, My bids, Hidden |
| Selling | For sale, Hidden, My auctions, Undercuts |
| Advisor | Plan, Stock review, Gathering, Houses, Rivals, Warehouse |
| Analytics | Overview, By item, Journal and profit |
| Settings | Profile, Buying, Selling, Scanning, Alerts, Interface, Tooltips, Shortcuts, Data |

`Sharing` is part of `Scanning`. Do not add a second Sharing page.

The Journal chips follow the strategy order exposed by `F.STRATEGIES`. All has its own button and each strategy has its own count. Rows from transfer, crafting, levelling and bids remain informational and never become buyable Deals rows.

### Header

The header is one horizontal row with a fixed base height of 54 logical pixels.

- Brand mark and Forever Flip wordmark on the left.
- Native auction-house tabs in this order `Buy`, `Sell`, `Auctions`.
- Add-on tab `Forever Flip`.
- `More` appears only when another auction add-on exposes a tab. Its menu lists only those external tabs.
- Right side contains house name, wallet, Simple/Expert control and close icon.
- Alliance AH, house label and wallet have their own divider. The divider between Alliance AH and currency matches the divider before Simple and Exit.
- The current `Simple` and close glyphs use the current UI atlas and are not replaced with text symbols.
- Header drag keeps the window reachable. Right-clicking the header restores the default position.
- The active chapter text is white `#EEEEEE`. Inactive text is muted `#A4A4A4`. The active underline is two physical pixels in the accent violet `#7775FF`. Violet may be used for the wash and underline, never for active text.

### Shell geometry

- Expert base window is 1180 × 787 logical pixels.
- Native house fallback is 800 × 538.
- Welcome/update window is 760 × 548 with a 186-pixel step rail.
- Expert content starts below the 54-pixel header. The normal content inset is 12 pixels.
- Sidebar width is 219 pixels at the design size. Main content fills the remaining width.
- Cards are content-sized. Columns collapse to one reading flow when both columns no longer fit.
- Tables own their scrolling region. The shell, header and footer never scroll away.
- Settings pages fit their visible cards at the supported scale matrix. A page may use one controlled content scroll when a locale requires it, but no nested scrollbars or empty expansion regions are allowed.
- A compact row preference shortens table rows only. It must not change the order, hide necessary columns or create clipped text.

## Visual system

### Palette

Modern uses the following canonical RGB values from `UITheme.lua`.

| Token | Hex | Use |
|---|---|---|
| ink | `#0E0E0E` | field and deepest surface |
| plate | `#141414` | window plate |
| plateHi | `#161616` | upper plate highlight |
| panel | `#181818` | cards and panels |
| panel2 | `#222222` | selected controls and secondary surface |
| head | `#1E1E1E` | table headers |
| line | `#2B2B2B` | dividers |
| hair | `#4A4A4A` | outlines |
| white | `#EEEEEE` | primary text and active header text |
| muted | `#A4A4A4` | secondary text |
| dim | `#7A7A7A` | hints and inactive labels |
| gold | `#A5A3FF` | headings and selected labels in Modern |
| blue | `#7775FF` | active accent, links and primary action |
| green | `#85CA70` | positive result, live and safe state |
| red | `#FF5A4F` | danger, loss and All Deals risk |
| amber | `#E3A008` | warning and pending work |
| info | `#8CACE0` | informational result |

Warcraft swaps the neutral surface and text tokens to the warm values in `UITheme.lua`. It keeps the same semantic accent roles, spacing, cut corners, icons and typography fallback.

The exact Warcraft neutral tokens are these values.

| Token | Hex |
|---|---|
| ink | `#0F0B07` |
| plate | `#17110B` |
| plateHi | `#1B140D` |
| panel | `#1E170F` |
| panel2 | `#2B2115` |
| head | `#251C12` |
| hair | `#6E5835` |
| line | `#3D2F1C` |
| white | `#F2E8D5` |
| muted | `#B9A98B` |
| soft | `#DDD0B5` |
| off | `#8B7B5F` |

The look selector changes these theme tokens through `UITheme.applyPreferences`. It must not duplicate page markup or data logic.

### Surfaces

Layer order from back to front is fixed.

1. `Codex-shadow.tga` window shadow.
2. Near-black plate or Warcraft plate.
3. Tiled 135-degree hatch and subtle weave.
4. Violet upper-left light and lower-right light.
5. Header material and one-pixel shell edge.
6. Cards, fields, table headers and chips.
7. Selection, hover, focus and progress overlays.

Cards and controls have a 45-degree cut at the top-left and bottom-right. The other corners stay square. Window cuts are deeper. The cut is drawn from textures and 9-slice margins, not CSS clipping or a screenshot.

- Card and control cut is 7 pixels in the source tile with an 8-pixel slice margin.
- Window cut is 18 pixels in the source frame with a 20-pixel slice margin.
- Window shadow uses a 48-pixel slice margin.
- Borders are one physical pixel after scale snapping.
- No broad empty block is allowed above or below a compact card. `Market reset`, `Vendor safeguards`, analytics panels and update notes stop at the last real row.

### Components

- Buttons use `Codex-btn.tga` or `Codex-btn-primary.tga`, one-pixel border and a visible focus edge.
- Selected chips use the accent border and a small top-left cut. They do not expand neighboring content.
- Tables use a sticky dark header, the full current column set, alternating row tint, selected-row accent bar and a real scroll thumb.
- Empty states have a short explanation and a useful next action. They do not contain blank table rows.
- Loading states use a deterministic progress fill or a muted spinner. Reduced motion keeps the same state without animation.
- Risk is communicated by text as well as color. `All Deals` always says `Very High Risk`.
- Inline coin icons use the atlas and keep baseline alignment at every scale.

## Scale and pixel placement

Manual window scale is clamped to 70–130 percent in five-percent steps. Pixel Perfect derives the ratio from the physical viewport and the 1180 × 787 design size. The two paths are mutually exclusive.

- `UI_SCALE_CHANGED` and `DISPLAY_SIZE_CHANGED` recompute fit, fonts, edge positions and header placement.
- A value that is already scaled must not be scaled a second time.
- Final frame edges, one-pixel borders, chart lines, icon contours and the two-pixel header underline snap to the owning frame's physical ratio.
- Native Blizzard tooltips and native containers are never scaled through the add-on window scale.
- At 70%, 100% and 130% no text, field, chip, footer, table header or action button may leave the frame.
- A translated caption can change width. Header tabs and chips must measure their FontString and reflow from the measured width instead of using a fixed underline or hard-coded caption width.

## Typography

All font assignment goes through `UITheme.lua`. Do not call `SetFont` directly in page modules and do not mutate Blizzard global FontObjects.

| Role | File | Use |
|---|---|---|
| Body | `Media/Codex-Regular.ttf` | labels, controls, normal copy |
| Body explanation | `Media/Codex-Body.ttf` | hints, dialogs and longer notes |
| Strong | `Media/Codex-SemiBold.ttf` | headings and selected labels |
| Tracked | `Media/Codex-Mono.ttf` | chapter labels, table headers and compact chrome |
| Mono fallback | `Media/CascadiaMono.ttf` | numeric and localized mono role |
| Small | `Media/Codex-Small.ttf` | helper text and dense rows |
| Status | `Media/Codex-Status.ttf` | status line and toasts |
| Figures | `Media/Codex-Figures.ttf` | money, metrics and table values |
| Caption | `Media/Codex-Caption.ttf` | uppercase small captions |
| Wordmark | `Media/Codex-Display.ttf` | Forever Flip wordmark only |

`Inter-OFL.txt` and `Cascadia-OFL.txt` ship beside the fonts. Use the bundled face for Latin and Cyrillic locales after a successful load. Fall back to the client's font for Korean, Chinese, missing glyphs or a failed file load. Test `enUS`, `enGB`, `deDE`, `esES`, `esMX`, `frFR`, `itIT`, `ptBR`, `ruRU`, `ukUA`, `koKR`, `zhCN` and `zhTW`.

## Asset kit

The asset kit is the contents of `ForeverFlip/Media`. It is deliberately generated from source, packed as 32-bit RLE TGA with a top-left origin and power-of-two dimensions. No runtime download is allowed.

### TGA materials

| File family | Purpose | Generation source |
|---|---|---|
| `Codex-frame.tga`, `Codex-frame-ring.tga`, `Codex-frame-lit.tga` | window fill, outline and corner light | `tools/make_kit.py` |
| `Codex-round.tga`, `Codex-ring.tga`, `Codex-clip-ring.tga` | cards, buttons and cut borders | `tools/make_kit.py` |
| `Codex-btn.tga`, `Codex-btn-primary.tga` | normal and primary button gradients | `tools/make_kit.py` |
| `Codex-chip.tga`, `Codex-tab.tga`, `Codex-tab-ring.tga`, `Codex-square.tga`, `Codex-square-ring.tga` | chips, tabs and fields | `tools/make_kit.py` |
| `Codex-weave.tga`, `Codex-weave-small.tga`, `Codex-hatch.tga` | expert and Simple background materials | `tools/make_kit.py` |
| `Codex-window-light.tga`, `Codex-simple-light.tga`, `Codex-shadow.tga` | glow, Simple light and shadow | `tools/make_kit.py` |
| `Codex-toolbar.tga`, `Codex-header.tga`, `Codex-sidebar.tga`, `Codex-sides.tga`, `Codex-edge.tga`, `Codex-fade.tga` | header, sidebar, edges and projected selection | `tools/make_kit.py`, `tools/icons/header.py` |
| `Codex-rules.tga`, `Codex-search.tga`, `Codex-switch.tga`, `Codex-keycap.tga`, `Codex-keycap-ring.tga` | table rules, fields, switches and keycaps | `tools/make_kit.py` |
| `Codex-allocation.tga`, `Codex-scan.tga`, `Codex-stroke.tga`, `Codex-glow.tga` | charts, progress and chart strokes | `tools/make_kit.py` |
| `Codex-merchant-light.tga`, `Codex-item-ring.tga`, `Codex-orb.tga`, `Codex-tooltip-rule.tga` | merchant, item rims, tile glow and tooltip rules | `tools/make_kit.py` |
| `Codex-icons.tga` | all tintable line icons and coin atlas | `tools/icons/render.mjs` |
| `Codex-goods-*.tga` | deterministic fallback item category art | `tools/icons/goods.mjs` |
| `Logo.tga`, `LogoMini.tga` | add-on icon and compact emblem | `tools/icons/render.mjs` |
| `Codex-dot.tga` | compatibility house dot retained by the existing package and tests | legacy generated output, do not delete without a migration |

The exact file list, dimensions, byte sizes, hashes and generation commands is recorded in `docs/assets/ui-asset-manifest.json`. Do not add a screenshot, SVG page capture, WebP or unreferenced texture to the package.

Rebuild from source with the following commands from `addon`.

```text
cd tools/icons
npm ci
node render.mjs
node goods.mjs
cd ../..
python tools/make_kit.py
python tools/icons/header.py
```

The command sequence must be deterministic. After generation run the TGA checks in `tests/test_theme_textures.py`. The package must contain alpha, 32-bit, RLE TGA output. Preserve texture filtering and slice margins from `UITheme.lua`.

## Window and page contracts

### Deals

Deals is the first trading group. The first chip is a separate `All` button on the left. The remaining strategy chips stay in the current two-row arrangement and show a count per strategy. The All filters apply to rows, counts, empty states and selected-row guards in the same pass.

The main table keeps the current columns and their order. The selected row shows its item tooltip on hover and a lower action bar with only actions valid for that row. `Check all` never bypasses the selected-row confirmation or protected-action rules.

`All` includes seven informational strategy switches in Buying. Resale, Market reset, Bids, To vendor, Between houses, Shopping list and Disenchant. Crafting and Levelling stay available on their dedicated pages. Bids and transfer plan rows have dedicated actions and never expose Buy or Check all.

### Shopping list

My list shows intent and live deals together. It contains the current quantity, budget, daily limit, source, status, hidden state and direct actions. My bids and Hidden remain separate chips. Search and import fields use the same dark field surface as Settings.

### Selling

Selling is a four-chip group.

- `For sale` shows the posting table, item tooltip on hover, duration choices, price boxes and the lower post bar.
- `Hidden` shows intentionally hidden rows without duplicating visible rows.
- `My auctions` shows every current listing with the current table columns and the current status values. Include check prices, relist and cancel actions only when the row supports them.
- `Undercuts` repeats the current undercut menu and keeps the lower action panel visible when at least one undercut exists. The panel contains the current listing, cheapest competitor, chosen response, duration, price and the protected action button.

The lower panel uses gold, silver and copper boxes. It supports the current Quick/Patient posting mode and never leaves blank rows below a missing optional field. Do not place an `Item tooltip` toggle in Settings or Selling.

### Analytics

Analytics keeps the preferred current compact arrangement. The top section contains the current KPI tiles and a compact summary. Text in the analytics block follows the current UI alignment, with values beside their labels and no oversized empty panel.

The chart must expose every current range and mode. At minimum show `History`, `Buy time`, `Sell time`, `24 H`, `7 D` and `30 D` where data supports the mode. Keep chart hover, legend, empty state and the facts panel. Data is read from the existing Analytics and History services, never fabricated in the UI.

The `Overview`, `By item` and `Journal and profit` pages keep their existing tables. The Journal has one All button at the left and two strategy rows with record counts as in the current UI. Pixel Perfect and Manual may have different density, but the semantic order and count placement remain stable.

### Advisor

Advisor keeps six pages and the compact Plan table. The first row exposes the next recommended action with its reason. Tables for Stock review, Gathering, Houses, Rivals and Warehouse keep current columns and use the same tooltip behavior as the main window. The Advisor table must not be stretched to fill unused vertical space.

### Crafting and Levelling

Crafting includes the additional material or recipe table that appears above sales history in the current UI. It has the current `?` help button and `Learned recipes only` control at the bottom. The latter remains a page control and is not copied into Settings.

Levelling uses the same item table, input row, progress state and shopping actions as the current implementation. Missing data produces a useful explanation rather than an empty card.

### Transfer

Between houses keeps its route summary, source and destination house, estimated cut, bag slots, budget and stop/resume state. Transfer rows are classified once and do not duplicate into Shopping list.

### Merchant

The merchant frame is a separate add-on-owned window with the same header material and cut corners. It keeps square item art, offer cards, buyback and the native Game window bridge. It does not show the game frame beside it. Buyback and repair still require the player's click.

### Simple mode

Simple is the compact everyday window. It shows the three everyday jobs, item list, posting controls and the Expert button. It docks beside the auction-house window, shares the wallet and house context, and returns to the saved Expert position after closing. The same header icons, currency icons, tooltip-on-hover and current posting animations are used.

### Welcome and update

The welcome window has a fixed 760 × 548 frame with a left five-step rail.

1. Welcome to Forever Flip. Release notes or first-run explanation.
2. How Forever Flip looks. Modern or Warcraft look, Simple or Expert workspace, manual scale and Pixel Perfect.
3. Your trading profile. Balanced, Opportunity, All Deals, Capital guard and Vendor hunter.
4. Spending limits. Visit gold and share of gold per deal.
5. Helpers. Scan, verify, sniper, browsing and other existing helper switches.

Footer controls are `Skip setup` or `Close`, `Back`, `Next` or `Finish`, step indicator and `Don't show after updates`. Discord and Sync via GitHub are one compact row under the introductory notes. The checkbox persists in `F.db.hideWelcomeAfterUpdate`.

## Settings contract

The canonical field-level contract remains `docs/settings-ui-implementation-spec.md`. Claude Code must implement it, not replace it with a shorter local interpretation.

The visible Settings order is `Profile`, `Buying`, `Selling`, `Scanning`, `Alerts`, `Interface`, `Tooltips`, `Shortcuts`, `Data`.

- Profile shows Balanced, Opportunity, All Deals, Capital guard and Vendor hunter. Safe start is hidden but its legacy key remains readable. Hardcore is displayed as Capital guard while the stable key remains `hardcore`.
- All Deals is a red card with the text `Very High Risk`, `No limits · All strategies`, all seven strategies enabled and every safety limit disabled or explicitly unlimited according to the Rules contract.
- Buying contains the filters for Deals, checks, Market reset, Strategies in All, purchase limits and vendor safeguards.
- Selling contains price protection, inventory reserve, My auctions, Undercuts, market limits and visibility.
- Scanning contains scan, verify, sniper, learning, raw scan and Sharing controls.
- Alerts, Interface, Tooltips, Shortcuts and Data keep only settings that map to existing runtime state.
- Percent and Exact is one canonical value with a separately stored unit. Changing units converts the draft without changing economic value. Invalid values block the whole save.
- `Why these values` explains measured data versus assumptions and lists exact values applied by a profile.
- Profile application is atomic across Profile, Buying and Selling. Existing users keep their current values. New installs and Reset settings start at Balanced.

Cards auto-size. No collapsed `Global floors` or other hidden content leaves blank vertical space. No illustrative Copper Ore card belongs in Settings.

## Item tooltips

Use the native game tooltip lifecycle through `UITooltip.lua` and `UI.bindRowItem`.

- Hovering an item icon or name opens the normal item tooltip.
- Forever Flip adds its own header and sections only when the corresponding preference is enabled.
- Item, Demand and Your data lines stay individually switchable.
- Shift and the existing tooltip preference behavior remain unchanged.
- Tooltips restore Blizzard art and alpha after hide, clear and ownership changes.
- Tooltip text uses the same font fallback and coin atlas. It is never scaled by the add-on window scale.

## Motion and state behavior

- Keep current scan progress fill, spinner, row flash, selected-row highlight, chart hover and Simple docking animations.
- Reduced motion disables movement, pulsing, spinning and page transition animation. It keeps progress and selected state visible as static changes.
- Animation must not be used to communicate an irreversible action.
- Every interactive control has hover, pressed, disabled and keyboard/controller focus states.
- Focus order follows the page order and reads columns left to right.
- Scroll wheel, keyboard and gamepad navigation continue to work.
- An asynchronous update must preserve the selected row and scroll offset whenever the row still exists.

## Data, safety and compatibility

- Use `F.Data.open`, `F.Rules.apply`, `F.Rules.export` and `F.Rules.import` for saved state.
- Add ordered migrations only at the end of `D.MIGRATIONS`.
- Keep legacy preset keys `careful`, `balanced`, `aggressive`, `hardcore` and `vendorHunter` readable.
- Keep `hideUnlearned` readable even though it is a Crafting page control.
- Unknown imported fields are ignored and counted. Unknown enum values, malformed numbers, out-of-range values and executable text are rejected.
- The UI must report blocked client actions without retrying them automatically.
- No character, account or seller identity is exposed through tooltip or shared data.

## Implementation order for Claude Code

1. Read `addon/docs/current-work.md`, `addon/docs/architecture.md`, `addon/CLAUDE.md` and this document.
2. Run the existing tests before edits and record the baseline.
3. Build a page inventory from `UI.GROUPS`, `UI.NAV_ICONS`, every `create*` page builder and the Classic equivalents.
4. Freeze shared token factories in `UITheme.lua`. Do not style individual pages with one-off colors or direct font calls.
5. Verify the asset kit and regenerate only through the documented scripts. Do not create runtime downloads.
6. Refactor the shell and header first. Verify header tabs, active white text, dividers, icons, docking, scale and close behavior.
7. Refactor navigation and chip rows. Verify group order, page order, All counts and Journal counts.
8. Refactor one page family at a time in this order. Deals, Shopping, Selling, Advisor, Analytics, Crafting and Levelling, Transfer, Merchant, Simple, Welcome, Settings, tooltip.
9. Keep data and action paths unchanged while changing presentation. Add a test whenever a row or action changes meaning.
10. Run focused tests after each family. Run the full check only after focused tests pass.
11. Capture the QA screenshots at every scale and locale in the matrix below. Compare affected regions first, then the complete window.
12. Remove only assets that are proven unreferenced by runtime, tests and generation scripts. Keep `Codex-dot.tga` until the compatibility test and all release branches no longer require it.

## QA matrix

| Dimension | Required values |
|---|---|
| Viewport | 1280 × 720, 1920 × 1080, 2560 × 1440 |
| Window scale | 70%, 100%, 130% |
| Pixel Perfect | off, on |
| Locale | enUS, ukUA, ruRU fallback, deDE, frFR, esES, itIT, ptBR, koKR, zhCN, zhTW |
| Layout | Modern, Warcraft, Classic |
| Density | compact rows off, compact rows on |
| Motion | reduced motion off, reduced motion on |
| Position | centered, edge docked, after reload |
| Data state | fresh, populated, stale, empty, partial item data, blocked action |

## Focused tests

Run these first when touching the corresponding area.

```text
./acx test test_theme_textures
./acx test test_header_glyphs
./acx test test_window
./acx test test_window_details
./acx test test_window_parity
./acx test test_ui_pages
./acx test test_settings_merged
./acx test test_settings_pixels
./acx test test_tables
./acx test test_chart_ranges
./acx test test_tooltip
./acx test test_welcome
./acx test test_merchant_window
```

Then run the complete project check.

```text
./acx check
```

Manual acceptance requires all of the following.

- Main group order and all subpage chip orders match this document.
- Header active text is white and its underline is two physical pixels.
- Alliance AH has a divider before currency and another matching divider before Simple and Exit.
- Currency icons, current table columns and lower action panels are present on every relevant page.
- Deals All has its separate left button and strategy counts. Journal has its separate All button and two strategy rows with counts.
- Crafting has the material table above sales history plus `?` and `Learned recipes only` at the bottom.
- Undercuts has the full current menu and the visible current-state panel when rows exist.
- Analytics has History, Buy time and Sell time modes and current text alignment.
- Hovering an item opens the native tooltip with Forever Flip sections. No standalone Item tooltip button exists.
- Settings has no artificial blank expansion under Market reset, Vendor safeguards or hidden sections.
- First setup and update window have the fixed size, no shell overflow, Discord and Sync links and the update suppression checkbox.
- Modern and Warcraft use the same layout and assets. Classic remains readable and semantically equivalent.
- At every matrix value no card, field, table header, footer or button leaves the window.
- Every protected trade action still requires a direct player press.

## Definition of done

The rebuild is complete only when the behavior, page order, asset pipeline, typography, header, background, scale matrix, settings semantics, tooltips, motion, tests and manual acceptance checklist all pass. A screenshot that looks correct at one resolution is insufficient.

