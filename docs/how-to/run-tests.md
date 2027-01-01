> status: current (2027-01-01)

# How to run tests

**When to use:** running unit or UI tests locally, or setting up a fresh simulator.

All commands are `just` recipes (run `just` from the repo root to list them). Don't use
`mcp_xcode_RunAllTests`/`mcp_xcode_RunSomeTests` or any other `mcp_xcode_*` tool to run tests.

## Target simulator

Single source of truth for the iOS/Catalyst target simulator — don't copy this UDID into other
docs, link here instead.

| Property | Value |
|---|---|
| Name | iPhone 17 |
| UDID | `6CEE2FAC-7D50-4BD0-95E2-1361EDD7FAF6` |
| OS | iOS 26.4.1 |

### One-time simulator setup

Disable the crash dialog so a mid-test crash doesn't block subsequent tests (persists across
reboots, reset if the simulator is erased):

```bash
xcrun simctl boot 6CEE2FAC-7D50-4BD0-95E2-1361EDD7FAF6 2>/dev/null; sleep 3
xcrun simctl spawn 6CEE2FAC-7D50-4BD0-95E2-1361EDD7FAF6 \
  defaults write com.apple.CrashReporter DialogType none
```

Verify: `xcrun simctl spawn 6CEE2FAC-7D50-4BD0-95E2-1361EDD7FAF6 defaults read com.apple.CrashReporter DialogType` should print `none`.

## Memory ceiling

16 GB Mac Mini. Each simulator clone adds ~500–750 MB RAM (copy-on-write). **3 workers is the
ceiling** — 5 stalls clone boot indefinitely with no output. `justfile` hardcodes 3; don't raise
it without more RAM.

## Commands

- `just test-unit` — Swift Testing package tests, no simulator.
- `just test-ui-legacy` — UI tests, 3 parallel workers. Temporary until WS3-T3.4 adds the
  `Smoke`/`Live` test plans, at which point `just test-smoke`/`just test-ui` take over.
- `just test-ui-one <SmartTubeUITests/Suite/testMethod>` — a single UI test.
- Device/app log capture during a test run: `docs/how-to/device-logs.md`.

## What CI runs

`.github/workflows/pr.yml` runs four jobs side by side: format, lint and docs on Linux; the unit
tests; and the iOS and tvOS builds, each with its UI tests compiled. No UI test runs in CI: they
need live YouTube.

The Mac jobs reuse the build of the last run, so they only compile what changed. The first run of
a branch has nothing to reuse unless `master` has a saved build. `scripts/ci-stamp-sources.py` is
what makes this work. If a job fails in CI and never locally, delete the saved builds first
(`gh cache delete --all`).

## What not to test

Each of these was deleted in bulk in January 2027. They cost time and never catch a mistake:

- **A copy of the production code.** If the rule is inline in a view or a big method, move it into a
  function the test can call. A formula pasted into the test stays green when the app breaks.
- **What the compiler proves:** stored properties, enum cases, synthesized `Codable`/`Equatable`.
- **A constant against its own value.**
- **A removed feature being gone.**
- **A skip for a failure.** In UI tests, `XCTSkip` is for a missing prerequisite (no network, not
  signed in). If the thing under test is missing, fail.
- **A fixed sleep,** then a check. Await the work (`awaitPendingFetch()`, `waitForPendingWrites()`) or
  inject the delay.
