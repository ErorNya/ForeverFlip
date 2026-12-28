# Choose checks by what could go wrong

Start with the smallest example that catches a wrong result. Add a simulated session when a second
event, frame, house, character or reload can change that result. Require separate WoW Forever and
Retail evidence for client behavior. Keep the affected IDs from the [in-game checklist](../testing.md#in-game-checklist)
open until someone records what happened on the installed build.

## Risk and coverage

The test names below are modules in `addon/tests/`. Run a row with one command per module from ACX,
for example `./acx test test_scan_invariants`. The table identifies where to start and which gaps
need observation. A module name in the table makes no claim about the latest run.

| What the player could lose | Main offline checks | What still needs the client |
|---|---|---|
| Gold or items after a quote changes, a stale click, a duplicate event or a refused action | `test_spending_limits`, `test_buy_guards`, `test_bid_flow`, `test_post_limits`, `test_cancel_fee`, `test_trade_accounting` | Compare selected item, quantity, purse, total and confirmation with the game's own panels. Each bid, purchase, post or cancellation requires separate player input and prior authorization. Stop at preview otherwise. |
| History, profiles, journal or inventory on login, upgrade, logout or rollback | `test_persistence_recovery`, `test_release38`, `test_save_limit`, `test_error_evidence`, `test_profiles`, `test_other_characters` | Use a disposable profile on a test account. Compare a clean launch, deliberate reload, normal logout and return, then character switch. Check schema, counts and selected totals after each save. |
| Unusable startup or partial initialization | `test_startup_steps`, `test_new_defaults`, `test_new_profile_preset`, `test_client_api`, `test_qa_cases` | Cold start with only required dependencies, then repeat with the usual optional addons. Check the first error, frame registration, build, window and auction house open and close. A missing addon cannot report its own load failure. |
| Phantom sales or lost prices after a short, delayed or interrupted Full Scan | `test_scan_frames`, `test_scan_pipeline`, `test_scan_recovery`, `test_scan_invariants`, `test_simulation` | Compare rows received with the last complete scan. Record the request, first partial reply, final reply or timeout, close and reopen and any other addon's request. Preserve the account cooldown. |
| Wrong quote after a commodity page, a different gear suffix, stale item cache or competing search | `test_search_stalls`, `test_exact_page_order`, `test_gear_keys`, `test_check_during_scan`, `test_forever12` | Compare the selected version, stack and cheapest lot before and after the cache warms. Capture throttle events, missing data and which request received the reply. |
| Misleading profit or Sale chance | `test_formulas`, `test_parse_money`, `test_deposits`, `test_market_reference`, `test_offer_expiry`, `test_deal_filter` | Compare the game's deposit and auction duration, the cut for this house, price step, sort order and behavior after a profile change. Inspect stale and unknown prices separately. |
| A relay, pasted scan or Sync import changes the wrong house or merges twice | `test_share`, `test_share_channel`, `test_share_packed`, `test_share_sections`, `test_qa_transfer`, `test_raw`, `test_stream_import`, `test_site_demand` plus `./acx sync-test` | Test codec support and import completion on both clients. Real message throttling, recipients and the website need separately authorized end-to-end checks. Never send a fixture to players. |
| Lost input, frozen lists, excessive memory or a taint warning | `test_event_listeners`, `test_core_events`, `test_blocked_actions`, `test_scan_memory`, `test_frame_limit`, `test_benchmark_fixtures` | Record slow events, frame gaps and redraw waits at login, while scanning and while idle. Observe lockdown and any blocked action. Compare matched runs using [Performance testing](PERFORMANCE_TESTING.md). |
| Inaccessible controls, wrong tooltip or misleading fallback text | `test_classic_ui`, `test_window_parity`, `test_tooltip`, `test_ukrainian_letters`, `test_locale`, `test_gamepad_and_skins` | Check Modern and Classic, reduced and high UI scales, English, Ukrainian and the Russian client's English fallback. Inspect the actual glyphs, focus, clipping and mouse targets. |

## Build a case

Use the full unittest ID or native case ID plus the client and input variant. State what to protect,
the fixture, initial state, steps and independently calculated answer. Record the observed value, status,
evidence path, severity and priority in the defect record. Keep the smallest reproducer with the fix.

- For money, use integer copper. With seven units at 30 copper the total is 210, the five percent cut
  rounds down to 10 on the lot, and the seller gets 200 before other costs. Check one copper below,
  at and above a threshold. A change to a quantity or seller must change the expected lot too.
- For limits, test absent, wrong type, empty, zero, negative, minimum, maximum, adjacent and oversized
  inputs. Cross item kind with price step, quantity and availability. Cover sparse tables, duplicate
  IDs, non-finite numbers, missing names and Unicode separators. Change a single field at a time.
- For transfers, compare decoded fields as well as a canonical re-encoding. Check FF1 prices, FF2
  without trusted sales, FF3 history, FF4 compression, sections and FFR1 raw rows. Exercise late,
  missing, duplicate and reordered chunks, a changed part total, timeout, cancellation and clean retry.
  At the current limits in `Modules/Share.lua`, probe 239/240/241 payload bytes, 4,999/5,000/5,001
  parts, 299/300/301 seconds since the last part, and declared FF4 lengths around 4,800,000 bytes.
  Include invalid base64 and truncation. Watch allocation before rejection. Use synthetic text only,
  never evaluate a player's saved file as Lua.
- For state machines, preserve a trace of who owns each query. Run delayed, duplicate, missing and
  nested events, errors in the first listener, bursts between frames, changes of scope and late replies
  after cancellation. Assert which results may update a book, which queues wake and which references
  must be released. A scan may read arriving rows while still waiting for the rest.

## Reproduce an intermittent failure

`tests/test_addon.py` loads Lua 5.1 with the TOC files in a fresh runtime. Its usual `runtime()` helper
uses an existing profile, hides the first-run question and opens the house. For startup cases, load
`tests/mock.lua` and the TOC files before firing `ADDON_LOADED` as in `test_startup_steps`.
The mock distinguishes wall time and uptime. `run(0.05)` advances one simulated update. A jump in
`now` alone delivers no callbacks. `fire` and `run` call the engine directly, so tests about registration,
timing or error handling in a frame script must also drive the registered script. Check new API names
against both build snapshots. The broad name check in `test_client_api` accepts either client. A separate
test requires the native QA calls and events it lists on each target independently.

From ACX with the existing Fedora toolchain, replay the fixed seeds before trying new ones.

```bash
source setup/linux/environment.sh
./acx test test_simulation
"$FF_PYTHON" -B addon/tools/soak.py --seed 6
FF_ORDERS=80 ./acx test test_action_order
"$FF_PYTHON" -B addon/tools/soak.py --minutes 5
```

The last command draws new random seeds. Preserve its first failure and repeat with the reported
`--seed`. Record the version, exact order, random seed, clocks, input sizes and error. The action-order
test shortens a failing sequence. Run that sequence alone, then in its original order, and compare the
first divergent state. Keep every failing run even if a retry passes. Use fault injection to check
the assertion itself, as in `test_benchmark_fixtures` where a wrong price fails despite matching counts.

### A regression in the simulated house

On the working tree based on `292b2a0`, `tools/soak.py --seed 6` failed twice with
`[string "mock.lua"]:705: cooldown`. The simulated response replaced the old list before the
other addon's post-hook read it. At ticks 3, 6 and 9 polling mistook a short new list for the old
one. Three missed replies extended the wait to 1,800 seconds. At tick 10 only 1,524 had passed.
The mock now returns the list after the request hook. The two-row regression
`SimulationTests.test_another_addons_short_reply_is_seen_before_the_timeout` changed from
`no answer` to `partial, not used`. It also checks that the last complete scan survives and the
miss counter stays clear. The game's cooldown logic is unchanged.
