# Forever Flip 0x39 + Sync 0xAG

This is the verification record for the stable `v3.9.0` release of 29 December 2026. The release title is
**Forever Flip 0x39 + Sync 0xAG**. The betas before it were 0x39b, 0x39b2, 0x39b3 and 0x39b4. The file hashes and the workflow runs are added
after publication.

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
