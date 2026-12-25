# Forever Flip 0x38 + Sync 0xAF

This is the verification record for the stable `v3.8.0` release of 25 December 2026, the Christmas update. The release title is
**Forever Flip 0x38 + Sync 0xAF**. The betas before it were 0x38b and 0x38b2. The file hashes and the workflow runs are added after publication.

## Decisions

- The maintainer approved an unsigned public Sync for `v3.8.0` only, on 25 December 2026, because no signing provider is set up.
  Windows cannot verify its publisher. Compare the SHA-256 with the value on the GitHub release page before running it.
- The maintainer released it on 25 December with the in-game checks below still open.

## Checked on the maintainer's PC

- **Auto-update Sync** with two trial builds and a local copy of the release list: the older build downloaded the newer one, checked its SHA-256
  and its start, took its place and restarted in the tray without a click. A minute later the old file was gone.
- **T152** in WoW Forever 1.60.1, build 71619, on 25 December, outside a dungeon: `/ff client` found every newer call, saved and read back the price history unchanged, and got
  30 of 30 whispers of all bytes back unchanged in 9.4 s without being slowed down.

## Remaining verification

The [in-game checklist](testing.md#in-game-checklist) has no recorded pass for T1 to T57, T61 to T151 and T153 to T164.
