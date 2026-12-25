# Forever Flip 0x38 + Sync 0xAF

This is the verification record for the stable `v3.8.0` release of 25 December 2026, the Christmas update. The release title is
**Forever Flip 0x38 + Sync 0xAF**. The betas before it were 0x38b and 0x38b2.

## Published files

- [ForeverFlip-3.8.0.zip](https://github.com/ErorNya/ForeverFlip/releases/download/v3.8.0/ForeverFlip-3.8.0.zip)
  has SHA-256 `8e677c5ce59da617e941416a011549b4f1100d386ee4b48d3fdc004aa90a8431`. A build of the tagged
  source on the maintainer's PC gives the same file.
- [ForeverFlipSync.exe](https://github.com/ErorNya/ForeverFlip/releases/download/v3.8.0/ForeverFlipSync.exe)
  has SHA-256 `ea63b0d9e2c9e071052b22a1a3dc7fecf4390c1fe7d459aecb7bf7803738f4b4`, the same as the build the workflow tested.

## Source and automation

- Addon source revision [`1d5cd07`](https://github.com/ErorNya/ForeverFlip/tree/1d5cd0778a7c5e65ea1731e2258b7c6cebc3f7ff), Sync source
  revision [`ba692fe`](https://github.com/ErorNya/ForeverFlipSync/tree/ba692fecbdcd02e6edd49f78bd831bfddc978ca4).
- [Addon CI](https://github.com/ErorNya/ForeverFlip/actions/runs/51764972280) and
  [Sync CI](https://github.com/ErorNya/ForeverFlipSync/actions/runs/51764975905) passed on Windows and Linux:
  3,895 addon tests in 337 modules and 557 Sync tests, 9 of them skipped on Windows.
- The [release workflow](https://github.com/ErorNya/ForeverFlip/actions/runs/51764981737) built the public EXE, checked its runtime, published the
  release, sent the Discord announcement with HTTP 204 and uploaded the addon to CurseForge, Wago and WoWInterface.
  WoWInterface has no Forever game type, so it took the package for Retail 12.1.7 and 12.1.5 only.
- `SYNC_SIGNING` went back to `unsigned-beta` after publication.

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
