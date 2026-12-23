# Forever Flip 0x37 + Sync 0xAE

This is the verification record for the stable `v3.7.0` release of 23 December 2026. The release title is
**Forever Flip 0x37 + Sync 0xAE**. The betas before it were 0x37b, 0x37b2 and 0x37b3.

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
