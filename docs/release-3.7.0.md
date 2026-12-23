# Forever Flip 0x37 + Sync 0xAE

This is the verification record for the stable `v3.7.0` release of 23 December 2026. The release title is
**Forever Flip 0x37 + Sync 0xAE**. The betas before it were 0x37b, 0x37b2 and 0x37b3.

## Published files

- [ForeverFlip-3.7.0.zip](https://github.com/ErorNya/ForeverFlip/releases/download/v3.7.0/ForeverFlip-3.7.0.zip)
  has SHA-256 `549bdcb2b9d233a3cb3470176b4b7f3e1ed6ca12d0c65c9d96cb383c94f90c1c`. A build of the tagged
  source on the maintainer's PC gives the same file.
- [ForeverFlipSync.exe](https://github.com/ErorNya/ForeverFlip/releases/download/v3.7.0/ForeverFlipSync.exe)
  has SHA-256 `43552f5d56d7678decf8c4374956f54ab0416c4c97816caf359b71dbcbf0adf3`.

## Source and automation

- Addon source revision [`b25934c`](https://github.com/ErorNya/ForeverFlip/tree/b25934c2e26dee7cc58e663dc8ad2c314a0ff59d), Sync source
  revision [`14af5b6`](https://github.com/ErorNya/ForeverFlipSync/tree/14af5b69a5f5338063b816d76c4264e0071c9dac).
- [Addon CI](https://github.com/ErorNya/ForeverFlip/actions/runs/51274868861) and
  [Sync CI](https://github.com/ErorNya/ForeverFlipSync/actions/runs/51274760348) passed on Windows and Linux:
  3,210 addon tests in 276 modules and 468 Sync tests.
- The [release workflow](https://github.com/ErorNya/ForeverFlip/actions/runs/51275492323) built the public EXE, checked its runtime, published the
  release, sent the Discord announcement with HTTP 204 and uploaded the addon to CurseForge, Wago and WoWInterface.
  WoWInterface has no Forever game type, so it took the Retail 12.1.5 package only.
- `SYNC_SIGNING` went back to `unsigned-beta` after publication.

## Decisions

- The maintainer approved an unsigned public Sync for `v3.7.0` only, because no signing provider is set up.
  Windows cannot verify its publisher. Compare the SHA-256 with the value on the GitHub release page before
  running it.
- The maintainer confirmed T58 to T60 of the [checklist](testing.md#in-game-checklist) in the client: the frame rate
  while new prices are read, opening the pages with a full scan, and the logout. No figures were recorded.

## Remaining verification

The rest of the [in-game checklist](testing.md#in-game-checklist) has no recorded pass: T1 to T57 and T61 to T74. It
covers purchases, bids, posts and cancels, the merchant, the mailbox, the setup after an update and the update
from 0x36 itself. Sync's wheel scrolling and saved sign-in on Linux passed their tests on GitHub's Linux and were
not tried on a desktop.
