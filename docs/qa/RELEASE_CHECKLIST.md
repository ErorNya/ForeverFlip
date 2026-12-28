# Release checklist

Use with [Contributing](../../CONTRIBUTING.md#releasing) and [current work](../current-work.md).
A validation request grants no authority to version, sign, publish or deploy.

- [ ] Confirm the agreed version, matching addon and Sync revisions, TOC, Util, helper version, notes,
      translations, licensing and signing policy. Record the files the game will load.
- [ ] Review the [quality gates](QUALITY_GATES.md) for both repositories. Require passing mandatory checks on
      the proposed revisions and investigate skipped tests. Check red CI, open S0/S1 reports and outstanding
      release risks with the maintainer. Record the disposition of every item.
- [ ] Build into an empty scratch directory. Check release metadata, archive root, TOC and bindings, library
      XML, media and licenses. Check that the copied developer identifier is absent and QA remains off.
- [ ] Back up installed files and relevant saves before any authorized installation. Use a disposable fixture to
      check upgrade, rollback compatibility, clean login, reload, logout, reconnect and character switch.
- [ ] Attach separate [native cases](WOW_RUNTIME_TESTING.md) for Forever and Retail. Compare the candidate with
      the tested developer source. Repeat startup, UI and affected workflows on the unmarked candidate.
      Keep protected actions under direct player control throughout.
- [ ] Check the relevant [performance worksheet](PERFORMANCE_TESTING.md), transfer compatibility and release
      notes against actual results. Keep evidence outside the package. Disclose remaining limitations.
- [ ] Record the decision, date, verifier and evidence. Stop if a mandatory gate is incomplete.
      Follow the existing release procedure only with explicit release authorization.
