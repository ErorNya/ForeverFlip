# How Sale chance and Est./day are calculated

What the two numbers a resale rests on are made of, which biases were proven in them, what was
changed, and how the derived statistics are rebuilt from raw scans. Implementation:
[`ForeverFlip/Modules/Market.lua`](../ForeverFlip/Modules/Market.lua) (pure formulas),
[`ForeverFlip/Modules/Scan.lua`](../ForeverFlip/Modules/Scan.lua) (lot tracking and rebuild),
[`ForeverFlip/Core/Data.lua`](../ForeverFlip/Core/Data.lua) (versions, backups and rollback),
[`ForeverFlip/Core/Raw.lua`](../ForeverFlip/Core/Raw.lua) (raw scan reader).
[`DealChance.lua`](../ForeverFlip/Modules/DealChance.lua) chooses the data source and reuses a deal's forecast.
The tests cover [sales evidence](../tests/test_analytics_model.py), [the 24-hour fit and reuse](../tests/test_sale_chance.py)
and [lots behind cheaper units](../tests/test_stack_chances.py).

## 1. Inputs

| Data | Where | Kind |
|---|---|---|
| Lots of the last full scan per item (`price:count:band`, owner flags) | `h.lots`, `h.lotsAt`, `h.lotOwners` | observed |
| Listed units by price level, usual price, daily min/median | `h.scan`, `h.days[].min/m/n`, `h.units` | observed |
| Raw full scans, one line per auction, no seller name, own flag only | `ForeverFlipRaw.scans` (at most `R.KEEP` = 3, removed once uploaded) | observed |
| Journals, invoices, settings | `F.db.chars`, `F.db.settings` | observed, never touched |
| Lot-tracked sales: price histogram `s.b` (part sales + whole lots), `s.bl` (whole lots only, new), sale log, `pairs`, `hours`, `confirmedUnits`, `lots` | `h.sales` | derived |
| Units that disappeared per price level | `h.flow` | derived |
| Units seen sold per day | `h.days[].s` | derived |
| Whole lots waiting for the next scan | `h.pending`, `h.pendingAt` | derived |

Units: prices in copper per unit, rates in units per day, hours are the decayed sum of the
intervals between compared scans (half-life `M.SALE_HALF_LIFE` = 3 days).

## 2. Formulas

**Lot tracking** (`S.trackLots`, `M.trackSales`, `M.confirmGone`, `M.recordSales`). Two full scans
300 s to 3 h apart are compared lot by lot. A lot that shrank counts as a confirmed partial sale. A lot that
vanished whole is a suspect only if its time band guarantees it could not have expired
(`M.BAND_MIN`) and it was not dearer than the cheapest lot still there (else: cancelled); it is
confirmed by the next scan within 3 h unless the same lot or a new one of the same seller shows up (a repost).
At most one commodity lot is left bought in part, and all under it was bought. The player's
own purchases (`S.ownBought`) are taken out. Partial scans and scans with more than 0.5% unreadable rows are
not used for vanished items. A row without an item ID below that share can hide a lot, so it can add at most
its own number of false sales.

**Est./day** (`lotDemand`): `(part units + 0.85 · whole-lot units, at ≥ 85% of price) /
(hours + 4) · 24` (`M.LOT_WEIGHT`). Fallback `demandAt` on `h.flow` (disappearances at levels 0.6/0.75/0.9/1.05 ×
market) while no lot pair exists.

**Sale chance** is the probability of selling the whole quantity at the proposed price within
the listing time. In Deals Best compares prices over a common period, normally 24 h on WoW Forever
and 48 h on Retail, in Selling over the duration each price would be posted for. Deals shows the chance for the duration Best picked for the resale.
Selling uses the selected listing time, including when you fix it before comparing prices.
Waiting on an existing auction uses the time left. The estimate can be unknown.

For a local resale, `M.saleChance` reads units sold at 85% of the asking price or more. A partial
sale counts in full and a whole lot disappearing counts half. Let `m` be the units per purchase,
`q` the units bought plus the player's stock and `k` the cheaper units left after the purchase.
The base probability is the negative binomial tail for at least `ceil((k + q) / m)` purchases.
The prior is half a purchase over four hours. The player's results adjust the rate. The freshness
factor is `0.5^(age/30 days)`. With no observed sales at this price the base estimate is capped
at 50%. The fallback from `h.flow` also has a 50% ceiling.

**No sale is certain.** `M.likely` draws every chance above 90% (`M.CHANCE_RIGHT`) together under 97% (`M.CHANCE_MAX`), and
only a merchant is 100%. Forecasts from 12 full scans of the maintainer's EU Normal-Alliance save in December 2026 were compared
with the hourly auction data that followed, for commodities, 1, 20 and 200 units and 2, 8 and 24 hours, at the lowest price and at the
addon's sell price. Of 9,536 forecasts of 99% or more, 96.0% sold: 93.3% in 2 hours, 96.3% in 8 and 96.1% in 24. Without the lots that vanished whole,
which can be cancellations, it is 91.6%. Forecasts of 85 to 95% (90.5% on average) sold in 90.6%, and those of 70 to 85% (77.9%) in 85.3%, for 20 and 200 units in 89.9%.
The order of two prices stays, because at a plain limit Best would see equal chances and take
the dearer price. The fits below read the forecast from before this step. The figures say that the market bought enough units, not whose.

**Calibration of local resales.** The 24 h correction in `M.saleFromScan` applies only to
EU Normal-Alliance. The tested purchase (`buyBelow90`) takes every unit below 90% of the
scan's usual price and lists that exact quantity at the usual price. It requires a commodity
or plain item, measured sales, a known queue, no extra stock, a trust factor of 1 and no peak
discount. Other cases, including Retail, keep the base forecast or an available estimate.
The two fits use the log odds of the base forecast, the batch size, the quantity needed
including the queue, total units listed and number of lots. Commodities also use the time
watched and the age of the last observation.

The Lua replay rebuilt 45 full scans. All 4,869 forecasts on the held-out scans agreed with
the fitted model within 0.000000001. For 4,402 cases on 19, 20 and 22 December 2026 with a
known outcome the mean forecast was 35.74% and demand covered 34.96%. Brier scores were
0.16482 for Sale chance and 0.19222 for the 0x38 one-unit forecast over 48 h on the same batch
outcome. The outcome requires enough market sales to clear both queue and batch and enough
sales at or above the price for the batch. Some sales are inferred from disappearing lots.
These observations cannot establish which seller received the money.

What is not in it any more, and why: a share of the buyers for rivals who undercut, a factor for shelves cleared in one go, a
limit in a price war, a half-life of 2 days, and a prior of 0.1 purchases over 24 h. Together they said 25% where 72% of
48,000 posts sold. The purchases were counted while rivals undercut, so the discount took the same thing off twice.

Est./day limits a scan pair to `M.SWEEP` = 10 × the median rate of the last 12 pairs, at least 5 units. At 3 × it cut off
normal busy hours, and Est./day added up to 71% of what sold.

For the base model, with `n(p)` the units bought at ≥ 0.85·p and `L(p)` the units
listed below p, `n` never grows and `L` never shrinks as p rises. The purchase size `m` is read from the purchases near p
and can break this a little: a higher price raised the estimate by more than 0.02 in 0.3 to 1.1% of the steps. The pass over all lower
prices that used to prevent it did not change the error and took most of the time on items with a long log.

**Above the usual price**, `Deals.siteLeads` checks whether the site has observed more hours than the local scans. The rate needs a price adjustment.

- Est./day × `M.shareAbove`: the share of the item's sales of the last two weeks (half-life 3 days) that fell into hours and days whose
  own usual price came within 5% of the asked one or above it. Half a day of sales is added by the rule of all items, `(usual / price)^4`,
  and the share is never more than `usual / price`.
- The FF3 `fr` record supplies the sales rate and observation hours. The [0x38 reader](saved-data.md#profiles-and-prices-from-0x38)
  extracts the same two values from `fc`. The client supplies the listing duration and queue.
- A lot of q units behind k cheaper ones sells whole when buyers of any price take k + q units and buyers of its own price take q. The
  smaller chance counts. Both follow `M.rateTail`, a negative binomial of shape 1/2 around the known rate, because sales come in bursts.

**Undercuts** (`Trade.fightPlan`) use `M.saleChance` with local scan pairs or `M.rateTail` for
a daily rate. Each option uses the same distribution for its whole-lot chance and the expected
units sold (`M.expectedSold`). Wait keeps the cheaper lots in front, including the player's own.
Buy out removes the rivals' cheaper lots and estimates their resale behind the current lot.
Both keep the current auction's remaining time. Undercut and Raise use the new posting duration.
Raise includes the purchased units in the new batch.

### Historical comparison with 0x38 for pricing and undercuts

This replay predates Sale chance. The old column names describe what the two builds measured at the time.
The rules were fitted on the first five days of ten days of Blizzard's hourly data of one house (15 to 25 December 2026) and then replayed on all
ten through the addon's Lua. The comparison with 0x38 covered 4,000 commodity and 4,000 item observations with its one-unit forecast at 30% or more, and
as many with 50% and more where a purchase had just cleared the shelf. In brackets the last five days alone.

| Commodities | Sold | 0x38 | Earlier replay |
|---|---:|---:|---:|
| Undercuts, Wait: one unit sells before the auction ends | 24% (25%) | 12% (12%) | 28% (28%) |
| … of the lots given under 1% | | 18% of 23,873 sold | 1.3% of 6,459 sold |
| Undercuts, Wait: a quarter of a day's sales, all of it | 12% (13%) | 7% (7%) | 18% (18%) |
| Est./day at 1.1 × the usual price, said / sold | 1 | 4.8 (4.2) | 2.7 (2.2) |
| Est./day at 1.5 × | 1 | 20.7 (19.0) | 4.4 (4.1) |
| Est./day at 1.5 × on a cleared shelf | 1 | 3.9 (5.0) | 1.4 (1.9) |
| 0x38 forecast at 1.25 × on a cleared shelf | 94% (92%) | 84% (84%) | 84% (84%) |
| 0x38 forecast at 1.25 × while cheaper lots stay | 45% (46%) | 70% (70%) | 49% (49%) |
| Whole stack of a tenth of a day's sales, cleared shelf | 72% (72%) | 55% (55%) | 67% (68%) |
| Whole stack of a day's sales | 33% (33%) | 54% (54%) | 31% (31%) |
| Whole stack of two days' sales | 16% (16%) | 2% (2%) | 18% (18%) |

For plain items, waiting sold one unit in 8% of cases. The 0x38 estimate was 13% and the replay gave 11%.
At 1.5 × the usual price, Est./day fell from 6.8 to 2.0. At 1.25 × with cheaper lots ahead, 27% sold,
compared with 50% in 0x38 and 28% in the replay. A stack of a day's sales sold in 38% of cases,
compared with 55% and 36%. The comparison covered one house. The replay still overestimated
Est./day for commodities priced well above the usual price.

## 3. Biases found

Proven by tests (old behaviour on the left):

1. **Whole lots that disappear.** A seller may have cancelled or moved the lot. With the 0x38
   weight of 1, Est./day counted each unit as sold. On held-out days a weight of 0.5 gave 57 to 79%
   of the units sold and 0.85 gave 97 to 103%. The probability estimate was most accurate at 0.5.
   The two calculations use different weights, so `s.bl` keeps the whole-lot count at each price.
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
`M.chanceLimits` uses the duration in the model inputs to estimate rate uncertainty. These limits
stay out of the displayed percentage. `M.calibration` computes the Brier score and five bins.
`M.rateCheck` compares predicted and invoiced units. New posts record the whole-lot forecast
and its duration in `saleChance` and `saleHours`. `Analytics.calibration` needs both fields and
waits until that duration has elapsed. It counts a success when invoices for that item on the
same character cover the whole posted quantity within the window. Overlapping posts can share
the same sales. The report needs at least ten qualifying posts. Historical 0x38 forecasts are
excluded.

The offline tool `tools/calibrate.py` groups resolved posts by forecast duration, listing time and quantity.
Shorter exposures appear for reference and stay out of its Brier score. For snapshots,
`--quantity N` sets the hypothetical listing size (default 1). The CSV records `saleChance`,
`saleChanceQty` and `saleChanceHours` together.

Thresholds: `M.RELIABLE_PAIRS` = 4, `M.RELIABLE_HOURS` = 8 (after 2 hours the typical Est./day was off × 6.5,
after 8 × 2.0), `M.RELIABLE_AGE` = 3 days,
`M.LIMIT_Z` = 1.2816. A market reset stops trusting an item without a sale already after `M.RESET_TRUST_HOURS` = 2.

## 5. Rebuild, migration and rollback

- `D.STATS_VERSION` = 2; each house carries `statsVersion`. A new house starts current.
- On the first frame with data `S.planRebuild` lists houses below the version. `S.rebuildStep`
  uses a 4 ms budget per frame. Full scans wait (`canStart` and `start` return "rebuilding").
  It replays `R.scansFor(scope)` oldest first, deduplicated by time, through
  `S.trackLots` and `M.recordFlow` into separate shadow tables, only for items the history knows.
- After replay, `D.startCommit` lists the items. Each frame `D.commitStats` replaces sales, flow
  and daily local counts for as many items as the budget allows. It replaces the last lots and
  suspects only if it saw a newer scan. Each item reads as a whole, so during the write a page
  can show old figures for one item and new figures for another. The house gets its version and
  backup with the last item. A scan job or logout finishes the write first (`S.settleRebuild`).
- If the history changes under the write, `D.restoreStats` undoes the partial write before the
  replay starts over. A write error also restores the original figures and keeps the previous
  backup. If the restore itself fails, the partial write's backup stays available for
  `/ff stats rollback`. The house records `market.statsError` and tries again on the next login.
- Not touched: raw scans, prices, listed units, daily min/median, journals, invoices, settings
  (`test_rebuild_measures_from_raw_and_leaves_raw_journals_and_settings_alone`). Replaying twice
  gives the same tables (`test_rebuild_is_idempotent`).
- An item no raw scan covers keeps its earlier sales marked `legacy` until new scans measure it.
- Rollback: `market.statsBackup` keeps the replaced tables for 7 days, as strings in the saved file; `D.rollbackStats(market)`
  puts them back and sets `statsHold`, so the same version is not rebuilt again.
