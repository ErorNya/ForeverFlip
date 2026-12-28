# QA protocol

Protect the player's gold, inventory, settings, journal and history first. Use this procedure for every change
described in the [shared workflow](../ai/AI_WORKFLOW.md), including migrations and release builds.

## Record the case

Assign a stable ID from a native check, a test method or the [manual checklist](../testing.md#in-game-checklist).
Record the objective, build and environment, starting state, input, actions, expected value, observed value,
status and a path to sanitized evidence. Keep severity and priority on any defect. A named fixture and
assertions in source can supply the repeatable parts of a case. Use the [bug record](BUG_REPORT_TEMPLATE.md)
for observations that need follow-up.

| Status | Evidence required |
|---|---|
| PASS | The stated action ran and the expected value matched in the named environment. |
| FAIL | The outcome differed, an assertion failed or the check threw an error. |
| BLOCKED | A named dependency, permission or capability prevented the check. |
| NOT RUN | The check was omitted, cancelled or has not yet finished. Keep completed results. |
| REQUIRES IN-GAME VALIDATION | The conclusion needs a client observation. Name the client and the missing step. |

Keep automated results from the simulator, automated results from the game and manual observations in
separate rows. A failed gate stays visible even if a diagnostic rerun succeeds in a different environment.

## Investigate a defect

Move through New → Confirmed → Assigned → In Progress → Fixed → Retest → Regression Verified → Closed.
Record who or what owns the next step. A report starts at New. Confirm the smallest repeatable example
or retain a direct trace when repetition is unsafe. Record the affected versions, conditions, frequency
and root cause. Demonstrate a failing regression before changing code when feasible. Make the smallest
correction, rerun it and the adjoining workflows, then verify under the original conditions.
Close only with regression and required native evidence. Use Reopened for a recurrence, Duplicate with
the original ID, Rejected with contrary evidence, Deferred with owner and reason, or Blocked with the
specific missing prerequisite. Preserve the earlier evidence.

| Severity | Impact | Priority | Scheduling rule |
|---|---|---|---|
| S0 | Data loss, corruption, major security issue or unusable addon | P0 | Immediate action or stop shipment |
| S1 | Core workflow fails or performance severely degrades | P1 | High, address before the affected release |
| S2 | Partial functionality fails | P2 | Normal planned work |
| S3 | Minor visual or usability defect | P3 | Low, schedule when practical |
| S4 | Observation or improvement | | |

Choose the columns independently. Account for exposure, reproducibility, recurrence, recovery and the
next release. Do not manufacture a live trade for a reproduction. Use a fixture or the player's existing
evidence. Follow the [test strategy](TEST_STRATEGY.md), [performance procedure](PERFORMANCE_TESTING.md),
[native procedure](WOW_RUNTIME_TESTING.md) and [quality gates](QUALITY_GATES.md).
