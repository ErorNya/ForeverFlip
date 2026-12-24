# Sales model: Sure, Est./day, and how they are rebuilt

What the two numbers a resale rests on are made of, which biases were proven in them, what was
changed, and how the derived statistics are rebuilt from raw scans. Implementation:
[`ForeverFlip/Modules/Market.lua`](../ForeverFlip/Modules/Market.lua) (pure formulas),
[`ForeverFlip/Modules/Scan.lua`](../ForeverFlip/Modules/Scan.lua) (lot tracking and rebuild),
[`ForeverFlip/Core/Data.lua`](../ForeverFlip/Core/Data.lua) (versions, backups and rollback),
[`ForeverFlip/Core/Raw.lua`](../ForeverFlip/Core/Raw.lua) (raw scan reader).
Tests: [`tests/test_analytics_model.py`](../tests/test_analytics_model.py).

## 1. Inputs

| Data | Where | Kind |
|---|---|---|
| Lots of the last full scan per item (`price:count:band`, owner flags) | `h.lots`, `h.lotsAt`, `h.lotOwners` | observed |
| Listed units by price level, usual price, daily min/median | `h.scan`, `h.days[].min/m/n`, `h.units` | observed |
| Raw full scans, one line per auction, no seller name, own flag only | `ForeverFlipRaw.scans` (at most `R.KEEP` = 3, removed once uploaded) | observed |
| Journals, invoices, settings | `F.db.chars`, `F.db.settings` | observed, never touched |
| Lot-tracked sales: price histogram `s.b` (part sales + whole lots), `s.bl` (whole lots only, new), sale log, `pairs`, `hours`, `sure`, `lots` | `h.sales` | derived |
| Units that disappeared per price level | `h.flow` | derived |
| Units seen sold per day | `h.days[].s` | derived |
| Whole lots waiting for the next scan | `h.pending`, `h.pendingAt` | derived |

Units: prices in copper per unit, rates in units per day, hours are the decayed sum of the
intervals between compared scans (half-life `M.SALE_HALF_LIFE` = 3 days).

## 2. Formulas

**Lot tracking** (`S.trackLots`, `M.trackSales`, `M.confirmGone`, `M.recordSales`). Two full scans
300 s to 3 h apart are compared lot by lot. A lot that shrank is a sure part sale. A lot that
vanished whole is a suspect only if its time band guarantees it could not have expired
(`M.BAND_MIN`) and it was not dearer than the cheapest lot still there (else: cancelled); it is
confirmed by the next scan within 3 h unless the same lot or a new one of the same seller shows up (a repost).
At most one commodity lot is left bought in part, and all under it was bought. The player's
own purchases (`S.ownBought`) are taken out. Partial scans and scans with unreadable rows are not
used for vanished items.

**Est./day** (`lotDemand`): `(part units + 0.85 · whole-lot units, at ≥ 85% of price) /
(hours + 4) · 24` (`M.LOT_WEIGHT`). Fallback `demandAt` on `h.flow` (disappearances at levels 0.6/0.75/0.9/1.05 ×
market) while no lot pair exists.

**Sure** (`M.confidence`): chance the lot sells within `M.SURE_HOURS` = 48 h. Units sold at ≥ 85%
of price (`M.SOLD_FLOOR`, as in Est./day), share of them real (part sales count 1, whole lots `M.SURE_LOT_WEIGHT` = 0.5), units per
purchase `m`, the queue ahead (units listed below the price at the last scan, `M.listedBelow`, when
that scan is under 24 h old); a negative binomial tail on the purchase rate (prior 0.5 purchases over 4 h, × own trust),
× freshness `0.5^(age/30 days)`, at most `M.UNSEEN_SURE_MAX` = 0.5 while no unit was seen sold at the price. One Sure for an
item and a price, whatever the
quantity: the chance a lot listed at that price sells (`Deals.sureAt` asks for one unit), the same
on the tooltip, Deals and Selling; the quantity is Est./day's to say. Deals still weigh all their
units when judging the money (`M.expectedProfit`, "not selling"). The 80% limits are not shown.
Fallback on `h.flow`, capped at 0.5, with the same listed-below queue.

What is not in it any more, and why: a share of the buyers for rivals who undercut, a factor for shelves cleared in one go, a
limit in a price war, a half-life of 2 days, and a prior of 0.1 purchases over 24 h. Together they said 25% where 72% of
48,000 posts sold. The purchases were counted while rivals undercut, so the discount took the same thing off twice.

Est./day limits a scan pair to `M.SWEEP` = 10 × the median rate of the last 12 pairs, at least 5 units. At 3 × it cut off
normal busy hours, and Est./day added up to 71% of what sold.

How Sure moves with the price: with `n(p)` the units bought at ≥ 0.85·p and `L(p)` the units
listed below p, `n` never grows and `L` never shrinks as p rises. The purchase size `m` is read from the purchases near p
and can break this a little: a dearer price read surer by more than 0.02 in 0.3 to 1.1% of the steps. The pass over all lower
prices that used to prevent it did not change the error and took most of the time on items with a long log.

## 3. Biases found

Proven by tests (old behaviour on the left):

1. **Whole lot = full sale in Est./day, half in Sure.** A lot that vanished whole may have been
   cancelled or moved; Sure already counted it at 0.5, Est./day at 1. On held-out days of Blizzard's data Est./day at 0.5 added up to 57 to 79% of
   what sold and at 0.85 to 97 to 103%, while Sure stayed most accurate at 0.5. So there are two weights (`s.bl` keeps the whole-lot part
   per price). `test_a_whole_lot_counts_most_of_a_sale_in_est_per_day_and_half_in_sure`.
2. **Any new lot of the same count = repost.** From beta 2 a vanished lot of an unknown seller was a repost when a new lot of the same count
   appeared at any price. Lots have ids in Blizzard's data, and there such a lot came as often in hours when none had gone, so real sales were
   thrown away: gear counted 0.52 of what sold, plain items 0.26. Now the price or the seller must match, and the counts are 0.84 and 0.61.
   Commodities counted 2.7 times too much, because several lots could each look bought in part. Now 0.80.
3. **Disappearance fallback** (`h.flow`) counts expired and cancelled units. Kept, but marked:
   `M.quality` reports `flow_only`, so a page can say the number is inferred.
4. **One pair, full confidence.** One 15-minute pair with a sale gave a full Est./day (prior only
   4 h). `M.quality` now reports `few_pairs` below 4 pairs and `few_hours` below 8 h watched.
5. **Stale data shown as current.** Est./day had no age limit; `M.quality` reports `stale` past
   3 days since the last pair.

Checked and not biased: incomplete scans are excluded (live: `S.isShort`, unreadable > 0.5%, scan
< 60% of the previous; the rebuild applies the same unreadable/size rules); a repost at the same
price is not double counted; realms never mix (history is per `scope`, raw scans are filtered by
`scope`, `test_scans_of_another_realm_never_mix`).

Known limits, not fixed: lots beyond `M.LOTS` = 300 per item are not tracked; raw lines carry no
seller, so a rebuild sees reposts less well than a live scan with owners (a seller tag in a future
`FFR2` format would close it); `h.days[].s` counts units unweighted by price.

## 4. Sample quality

`M.quality(h, price, now, own)` → `level` none/low/ok, `reliable`, `reason` (`no_data`,
`flow_only`, `few_pairs`, `few_hours`, `stale`), the sample (pairs, hours watched, part and
whole-lot units, own sold/failed), `perDay` with 80% limits (`M.rateRange`, Jeffreys prior,
Wilson-Hilferty quantile), counted in purchases of `m` units: twenty units bought at once are one event. Zero sales over enough hours is reliable: 0 with an upper limit.
`M.sureLimits(sure, parts)` gives Sure at the lower and upper rate limits from the parts `M.confidence` returned (kept for
the calibration; pages show only the figure itself). `M.calibration` (Brier score, five
bins) and `M.rateCheck` (predicted vs invoiced units) compare predictions with what happened, once
posts record the Sure/Est./day they were made with.

Thresholds: `M.RELIABLE_PAIRS` = 4, `M.RELIABLE_HOURS` = 8 (after 2 hours the typical Est./day was off × 6.5,
after 8 × 2.0), `M.RELIABLE_AGE` = 3 days,
`M.LIMIT_Z` = 1.2816. A market reset stops trusting an item without a sale already after `M.RESET_TRUST_HOURS` = 2.

## 5. Rebuild, migration and rollback

- `D.STATS_VERSION` = 2; each house carries `statsVersion`. A new house starts current.
- On the first frame with data `S.planRebuild` lists houses below the version. `S.rebuildStep`
  (a 4 ms slice per frame, full scans blocked meanwhile: `canStart`/`start` return "busy",
  `auto` waits) replays `R.scansFor(scope)` oldest first, deduplicated by time, through
  `S.trackLots` and `M.recordFlow` into separate shadow tables, only for items the history knows.
- A complete replay is committed at once (`D.commitStats`): `h.sales`, `h.flow`, `h.days[].s`
  replaced; the last lots and suspects only when the replay saw a newer scan. If a live scan of the
  house finished meanwhile, the house is replayed again. An error leaves the old tables and
  `market.statsError`; the next login tries again.
- Not touched: raw scans, prices, listed units, daily min/median, journals, invoices, settings
  (`test_rebuild_measures_from_raw_and_leaves_raw_journals_and_settings_alone`). Replaying twice
  gives the same tables (`test_rebuild_is_idempotent`).
- An item no raw scan covers starts from no data (`no_data`) until new scans measure it.
- Rollback: `market.statsBackup` keeps the replaced tables for 7 days; `D.rollbackStats(market)`
  puts them back and sets `statsHold`, so the same version is not rebuilt again.
