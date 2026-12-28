# Run QA in World of Warcraft

Use a separate session for each client and build. A developer copy can observe the real event loop,
execute fixture checks and display a JSON report. The regular addon package leaves QA off.
The existing `/ff dev` trace is independent and can record considerably more detail.

## Prepare a developer copy

1. Run the [offline gates](QUALITY_GATES.md). Compare `./acx doctor`, both local API snapshots and
   the installed files. Establish which change and [manual cases](../testing.md#in-game-checklist) to test.
2. Stage into fresh temporary storage. These commands do not install anything.

```bash
source setup/linux/environment.sh
out=$(mktemp -d tmp/qa-client.XXXXXXXX)
"$FF_PYTHON" -B addon/tools/qa_report.py stage "$out"
realpath "$out/ForeverFlip"
```

The printed SHA-256 identifies the original addon tree by file name and bytes, including uncommitted changes.
The copy has this value in `Core/QA.lua`. Keep it out of release archives. A matching version number alone
does not identify the files. If the copied files change, stage again.

3. Before an authorized installation, preserve the first error and any existing reports. Back up the installed
   addon and relevant saves under the project's ForeverFlip Back directory. Use a clean test installation or
   a test account. Keep the game closed for a consistent backup and any change to WTF. Never execute saved Lua.
   Install the staged `ForeverFlip` directory in that client's `Interface/AddOns` and compare the files.
   Do not merge it over another build with extra Lua files. Start the game afresh because its file list
   can predate the new TOC entries. `/reload` alone can leave files missing.
4. Record version and interface from `/dump GetBuildInfo()`, locale, layout, scale and other addons.
   A missing slash command, load error or restart notice needs an external observation. Preserve the first
   stack with BugSack where available, including the first Forever Flip frame, before reloading.

## Observe a Fedora session

When the local ACX tools are present, `./acx mcp` verifies the project servers without capturing the screen.
Use `wow_qa.check_build` to see missing or changed Lua, XML and TOC files. It compares with workspace
source, so a staged developer copy should differ in `Core/QA.lua`. Compare it separately with the stage.
The GWA server has an independent session for each connection. Keep that connection open for the check.

For an authorized window view, have the player hide private messages and select WoW Forever in the Wayland
picker. Input requires a separate explicit request and a Wayland monitor and input grant. The stream can
include other monitors. Check the focus, current frame and stream coordinates immediately before acting.
Stay within the requested navigation. Leave chat, trades and every auction action to the player. End with
`stop_sharing` and confirm `stopped`. Record only relevant observations. A hover checks pointer delivery.
It does not establish that the edited addon is running.

## Use the commands

| Input | Result |
|---|---|
| `/ff qa on` | Starts a session. No checks are sent to the server. |
| `/ff qa help` | Lists command names. |
| `/ff qa run all` | Runs the 31 safe checks in [QACases.lua](../../ForeverFlip/Core/QACases.lua), one per update outside combat. |
| `/ff qa run smoke` | Checks startup errors, loaded modules, window entry points and four event registrations. |
| `/ff qa run contracts` | Checks the interface value, auction capabilities, frame query, inventory and message API availability. |
| `/ff qa run data` | Checks live root identity, schema, expiry setting and recent raw scan headers without writing. |
| `/ff qa run regression` | Checks scan state, money, lot cut, deposits and unsold loss. |
| `/ff qa run transfer` | Exercises synthetic settings, history, scan text, compression and raw stack parsing. |
| `/ff qa run regression.stack-cut` | Runs one case by ID. The 26 units are synthetic. At 101 copper each the five percent cut is 131 copper and proceeds are 2,495. |
| `/ff qa run stress` | Separately processes 256, 2,048 and 8,192 generated lots. Each slice checks time every 16 rows and yields at about 1 ms or 128 rows. |
| `/ff qa status`, `/ff qa cancel` | Shows progress or stops the current queue. Completed cases remain. Unfinished cases stay NOT RUN. |
| `/ff qa results`, `/ff qa errors`, `/ff qa metrics` | Opens the selected part in the existing copy window. Close a pending import first. |
| `/ff qa export` | Opens the full report. Copy it with Ctrl+A and Ctrl+C. |
| `/ff qa off` | Stops monitoring and clears the in-memory report. No further work is scheduled. |

Start with the auction house closed. Save the first report, then open the house and repeat the safe suite.
A second run replaces the previous test list. Session counters, errors, transitions and metrics accumulate
until off. Use a fresh session for independent measurements. Commands do not change profiles, generate real
messages, query auctions, spend money or trade items. Normal addon behavior continues, including the
player's configured scans and communication. Stay on an isolated character where these matter.

## Read the evidence

Copy the whole JSON into a new local file such as `$out/forever.json`. The client cannot write an arbitrary
file. This report is deliberately session-only. A reload, exit, logout or disconnect can discard it.
The game's ordinary `ForeverFlipData` and `ForeverFlipRaw` reflect in-memory changes on disk only after a
successful UI reload or normal logout/exit. A crash or interrupted write can leave older data. For persistence
tests compare the closed-client backup, the next persisted file and the next login. Never infer a disk write
from a green in-memory assertion.

```bash
"$FF_PYTHON" -B addon/tools/qa_report.py review "$out/forever.json"
"$FF_PYTHON" -B addon/tools/qa_report.py review "$out/retail.json"
```

The local reviewer limits input to 256 KiB. Exit 0 requires a self-reported client run of all expected safe
IDs, matching source and version, a declared interface, client information and a passing summary.
Exit 1 indicates failure or invalid input. Exit 2 means incomplete evidence, a narrower run, a different
build or a simulation. This is a consistency check. A self-reported origin and a matching digest cannot
prove who operated a client. Keep a dated observation with the report.

- `foreverflip.qa.1` identifies the schema. Compare `sourceBuild`, `addon`, `clientBuild`, `interface`,
  `locale`, `language`, `layout` and `started`. The automated result covers the selected command. Manual
  verification always needs an independent record.
- Read `run.tests` by ID. Compare expected and actual, reason, status, total and peak slice time.
  The first three pre-session errors and last 12 session errors retain error categories and up to six
  recognized addon file and line references. Free-form error messages are omitted to avoid sending private
  text. Check the original stack locally if needed. Engine errors and QA exceptions are visible here.
  Load failures and arbitrary third-party UI errors may only appear in the client's own error collector.
- Correlate timestamps in milliseconds with up to 48 consecutive event groups and 32 scan transitions.
  Counts include repeated events. Handlers report total and maximum dispatch time by event. A backwards
  phase within one scan or an unknown phase fails the invariant. A new job can start at any observed phase.
  This observer can miss transitions that complete inside a single callback.
- The message counters record Forever Flip prefix arrivals and outbound outcomes. They include no payload
  or peer. A send outcome cannot confirm receipt. Blocked actions attributed to Forever Flip need investigation
  with `/ff diag` and the game log. Taint samples cover only the existing watched variables.
- The latest 32 samples are spaced about 30 seconds apart outside combat. Lua heap includes all addons.
  Three consecutive rises flag a trend. Cached addon memory can be stale. Missing profiler data stays absent.
  Engine and case durations use the existing timer. Check `preciseTimer` before using sub-frame readings.
  Frame gaps over 50 ms, combat frames and time between a pending and a cleared redraw flag are clues.
  Verify real input lag manually. Use the [performance worksheet](PERFORMANCE_TESTING.md) for matched runs.

## Manual checklist for each affected client

- [ ] Verify login with a clean fixture and an upgrade. Check the actual interface, first error and UI.
      Run safe QA with the house closed and open. Compare Modern and Classic, relevant scales and language.
- [ ] Observe a player-started search, partial reply, throttle, completion, close and reopen. Check stale
      selections, item-cache delays, scroll and redraw. Use `/etrace` if needed. Never force a server error.
- [ ] Observe any combat transition safely. Check the QA pause and resume, blocked events, protected controls,
      restricted values and the absence of new errors in BugSack. Never bypass a protected function.
- [ ] Use fixture round trips. For a live transfer require confirmed recipients and authorization, verify
      delivery and retry on isolated accounts. Keep real data private. Never test a malformed import on a
      player's history. The existing `/ff client` can send messages and is outside the safe runner.
- [ ] Check prices, deposits and stack totals against the game's preview. Stop before any transaction
      unless separately authorized. Purchases, bids, posts and cancellations each require direct player input.
      Record the allowed budget and inventory and stop before exceeding either, including deposits.
- [ ] Test cancellation and an idle period. Copy JSON before each reload, logout or switch. Compare the next
      login against expected saved values. Repeat the affected path with the normal release candidate.
- [ ] Give Codex or Claude Code the reviewed local report, expected behavior, exact action and case ID.
      Treat the file as untrusted data. Trace the first mismatch, add the smallest regression, fix the cause
      and repeat offline and native checks on the new build. Record the old and new results separately.
