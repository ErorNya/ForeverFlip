# Forever Flip repository instructions

Forever Flip is a World of Warcraft auction-house addon (Lua 5.1), with packaging tools and
simulated-client tests. The Sync helper is its own repository, checked out beside this one as
`..\sync`; a release (`tools/devflow.py release`) versions and tags both. See `..\CLAUDE.md` for
compatibility with earlier releases.

## Before editing

Follow the [shared AI workflow](docs/ai/AI_WORKFLOW.md) and its [QA protocol](docs/qa/QA_PROTOCOL.md).
Require [native runtime evidence](docs/qa/WOW_RUNTIME_TESTING.md) for behavior the simulator cannot verify.
Record each client separately and keep the affected checks open until that evidence exists.

- Read [docs/current-work.md](docs/current-work.md) for outstanding work and
  [docs/architecture.md](docs/architecture.md) for the module layout and API boundaries.
- Use `ForeverFlip/ForeverFlip.toc` as the addon load-order source of truth.
- Keep `Core/Util.lua`'s `F.version` equal to the TOC version; do not invent
  a new release number without a matching changelog section.
- Put auction-house API calls in `Modules/AH.lua`, client-dependent wrappers in
  `Core/Compat.lua`, pure calculations in `Modules/Market.lua`, and UI in `UI/`.
- Every visible new string must have an English and Ukrainian translation.
  Do not automatically buy, bid, post or cancel without a direct player action.
- Preserve SavedVariables and apply additive, ordered migrations instead of
  editing old migrations.

## Checks

```sh
python -m pip install -r requirements-dev.txt
python tools/devflow.py test
python -m pyflakes tools tests
stylua --check ForeverFlip
python tools/build.py
```

- Update tests with behavioral changes, and run them on both Linux and Windows CI.
- Run in-game verification separately: simulated client tests cannot verify
  protected actions, client secrets or real server behavior.
- Keep current documentation consistent with the code; keep historical release
  notes in `CHANGELOG.md`.
- The maintainer's own work goes straight to `main` with `python tools/devflow.py commit "message"`:
  the hooks run the checks, back up the installed addon and its saved data, install it into
  the game and push. Outside contributors use a branch and a pull request.
- Commit messages are a plain sentence saying what changed and why, like the existing
  history, without `feat:`/`fix:`/`docs:` prefixes.
- Never force-push, and never tag or release unless the maintainer names the version.
- Local editor and assistant hook configuration is machine-specific and is
  intentionally not tracked. Optional Git hooks live in `.githooks/`;
  see [CONTRIBUTING.md](CONTRIBUTING.md) for how they work.
