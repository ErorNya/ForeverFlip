# Quality gates

Use these checks for the risks in the [test strategy](TEST_STRATEGY.md). Run from the ACX root on Fedora
with the configured toolchain. Check your working tree first. No command below installs into WoW or publishes.

```bash
source setup/linux/environment.sh
git -C addon status --short --branch
./acx doctor
./acx api C_AuctionHouse.SendSearchQuery
./acx test test_bids
./acx test test_qa
./acx check
./acx sync-test
out=$(mktemp -d tmp/qa-build.XXXXXXXX)
"$FF_PYTHON" -B addon/tools/build.py --output "$(realpath "$out")"
```

- Choose the affected modules as well. `test_qa` matches the native case, runtime, transfer and gate tests.
  `./acx check` checks Lua 5.1, XML and TOC, StyLua, Pyflakes, LuaLS errors and the addon suite. It
  stops on the first failed stage. Run later stages independently for diagnosis and then rerun the gate.
- Require Sync tests for changes to shared prices, saved data, codecs, website exchange or Sync. Use its
  separate environment and locked dependencies. Record each error, failure and skip. An alternate environment
  can isolate a cause. Keep the original result visible until the configured environment passes.
- For a performance risk follow [the measured budgets](PERFORMANCE_TESTING.md). For an order-dependent
  failure preserve the seed, minimize the sequence and rerun it in isolation and in the suite.
- Run the [native checklist](WOW_RUNTIME_TESTING.md) for each affected client. This includes changes to QA
  itself, login and reload, persistence, real auction events and throttling, client APIs, frames and input,
  taint, combat, restricted values, transport, timing or memory. Preserve matching build evidence.
- Check package contents, load order, bindings, libraries, licensed assets, translations and compatible
  version metadata. A staged developer copy fails the normal package check.

## Standalone and CI

Use Python 3.12 with the versions in [requirements-dev.txt](../../requirements-dev.txt), Lua 5.1
through Lupa, StyLua 2.6.0 and luacheck 1.2.0. See [Contributing](../../CONTRIBUTING.md) for setup.
From the addon checkout with those tools already available, run the following. Choose an empty output
directory outside the source tree. With no Sync checkout, the build cannot check the companion version.

```bash
python tools/devflow.py test test_qa
python -m pyflakes tests tools
stylua --check ForeverFlip
luacheck ForeverFlip -q
python tools/build.py --output ../qa-package
```

[CI](../../.github/workflows/ci.yml) runs tests and packages on Linux and Windows, runs static checks
on Linux and checks the catalog layout and workflows. The scheduled [soak](../../.github/workflows/soak.yml)
varies sessions and action order and checks client interface drift. The [release job](../../.github/workflows/release.yml)
runs the addon tests with the matching Sync tag before building the helper. These jobs cannot attest to what
a player saw. The reviewer owns the native gate.

## Decision

Require the stated acceptance cases, applicable gates and regression checks to pass. Document data integrity,
separate client compatibility, measured performance where relevant, documentation changes and residual risk.
A required failure, blocked gate, missing native evidence or unresolved critical defect prevents release approval.
Use the [status definitions](QA_PROTOCOL.md) for incomplete work. Never relabel a skipped test or a dry package
as a verified release.
