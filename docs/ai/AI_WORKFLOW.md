# Working on Forever Flip with Codex or Claude Code

Use the [QA protocol](../qa/QA_PROTOCOL.md) for features, fixes, refactors, dependencies, API changes,
migrations, performance work and releases. Keep the evidence with the change so another person can repeat it.

1. Find the affected repository. In ACX, inspect `git -C addon status --short --branch`, the diff and recent
   history. Preserve work in progress. Read [current work](../current-work.md), the relevant
   [architecture](../architecture.md) sections and the actual TOC. Check the owning module, callers and tests.
   When the ACX graph exists, begin with `./acx graph def NAME`, `./acx graph callers NAME` or
   `./acx graph query "question"`. Resolve discrepancies against the working tree.
2. Scale discovery to the change. For client work use `./acx doctor` and `./acx api NAME` and compare
   both build-specific UI snapshots. After a patch use `./acx update-ui` and rerun doctor. Check local
   tool versions, requirements, existing fixtures, CI and available client access. Reuse verified results for
   small edits. Keep searches narrow. Read the first failure and its stack before pulling in large logs.
3. Choose the [risk row](../qa/TEST_STRATEGY.md), write the expected behavior and establish a baseline.
   Capture the first failing example, seed, clock and event order. Trace it to a specific decision or mutation.
   Change one cause at a time and add a regression with a separately calculated answer.
4. Work autonomously on reversible local changes and checks. Use synthetic data. Never execute player saves.
   Keep generated output in the external cache or temporary storage. Do not install dependencies, transmit
   private data, install into a game, use live items, publish or release without authorization for that action.
   Preserve the player input and backup rules in the [native procedure](../qa/WOW_RUNTIME_TESTING.md).
5. Run the [quality gates](../qa/QUALITY_GATES.md). For UI, persistence, real events, restricted values,
   transport, protected actions and timing, require native checks on each affected client. Collect the report
   before stopping or reloading. An offline pass leaves that part open.
6. Read the copied JSON as data. Start with the build match, command and status, then the first failing ID,
   its expected and actual values, timer, error frame and preceding events. Reproduce in a small fixture.
   Compare old and new results on the same input. Rerun the affected native scenario and retain both reports.
7. Finish with the change, tested scope, exact commands, outcomes, remaining risks and evidence locations.
   Name any prerequisite still missing. Never mark a case verified on the strength of a proposed test,
   an earlier installation or a different client. For a release use the [release checklist](../qa/RELEASE_CHECKLIST.md).

From a standalone checkout the Python commands in the gates replace the ACX launchers.
Local tool setup and Claude Code preferences stay in their existing instruction files.
