# Forever Flip 0x39 + Sync 0xAG

This is the verification record for the stable `v3.9.0` release of 29 December 2026. The release title is
**Forever Flip 0x39 + Sync 0xAG**. The betas before it were 0x39b, 0x39b2, 0x39b3 and 0x39b4.

## Published files

- [ForeverFlip-3.9.0.zip](https://github.com/ErorNya/ForeverFlip/releases/download/v3.9.0/ForeverFlip-3.9.0.zip)
  has SHA-256 `f81df7c42a0cc75eb9b6ae1737354c7637fd3ab6284a77fadf861645c4b280f5`. A build of the tagged
  source on the maintainer's PC gives the same file.
- [ForeverFlipSync.exe](https://github.com/ErorNya/ForeverFlip/releases/download/v3.9.0/ForeverFlipSync.exe)
  has SHA-256 `6d34951a80e7f5f9c2778fd457146df33a4649a6a7f05ff35272d93be68936ea`, the same as the build the workflow tested.
- [ForeverFlipSync-linux-x86_64](https://github.com/ErorNya/ForeverFlip/releases/download/v3.9.0/ForeverFlipSync-linux-x86_64)
  has SHA-256 `94769dc679a5895f25e71e8a297451b3c83dcfb1a543e8dd10a1daea2ed61827`, the same as the build the workflow tested.
- `gh attestation verify` confirms for all three that this repository's workflow built them.

## Source and automation

- Addon source revision [`8f2dd31`](https://github.com/ErorNya/ForeverFlip/tree/8f2dd315f265a06c8b97e56b15ced696a900f0d8), Sync source
  revision [`004bb26`](https://github.com/ErorNya/ForeverFlipSync/tree/004bb26b49ccbe617f4b1b88962ab231cf80c494).
- [Addon CI](https://github.com/ErorNya/ForeverFlip/actions/runs/52580795271) and
  [Sync CI](https://github.com/ErorNya/ForeverFlipSync/actions/runs/52579726971) passed on Windows and Linux:
  4,490 addon tests in 376 modules and 605 Sync tests, 20 of them skipped on Windows and 8 on Linux.
- The [release workflow](https://github.com/ErorNya/ForeverFlip/actions/runs/52580800674) built both public Sync files, started the Linux one on
  Ubuntu 22.04 and on the newest Ubuntu, published the release, sent the Discord announcement with HTTP 204 and uploaded the addon to CurseForge, Wago
  and WoWInterface. WoWInterface has no Forever game type, so it took the package for Retail 12.1.7 and 12.1.5 only.
- `SYNC_SIGNING` went back to `unsigned-beta` after publication.

## Decisions

- The maintainer approved an unsigned public Sync for `v3.9.0` only, on 29 December 2026, because no signing provider is set up.
  Windows cannot verify its publisher. Compare the SHA-256 with the value on the GitHub release page before running it. The Linux file is never signed.
- The maintainer chose to publish it on 29 December as soon as the automatic checks passed, with the in-game checks below still open.

## Checked on the maintainer's PC

- The saved files of WoW Forever and Retail, read with `tools/check_savedata.py`: every rule holds.
- The update from 0x38 with the code of `v3.8.0` in the simulated client: settings, journal, stock and prices stay, both versions exchange scans,
  and 0x38 opens the file again.
- Sync's Linux file built by CI for 0x39b4, on Fedora 45: its self-test, the install, the window and finding the game.

## Remaining verification

The [in-game checklist](testing.md#in-game-checklist) has no recorded pass for T1 to T57, T61 to T151 and T153 to T246, in WoW Forever and in Retail.
