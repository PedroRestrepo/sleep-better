# Reviewing a Nightlock change

Checklist for humans and AI reviewers. `scripts/check.sh` must pass first (CI runs it); this
covers what tools can't.

## Correctness that bites on this platform

- **Shared code stays extension-safe.** Anything in `Shared/` also runs in the Monitor and
  Shield extensions: no UI, no network, no heavy work, small memory. New `Shared/` code that
  imports SwiftUI or HealthKit is a red flag.
- **LockEngine keeps no in-memory state.** New properties read and write the App Group
  defaults (`Key` enum), because another process may change them at any time.
- **Locks are ≥ 15 minutes.** DeviceActivity rejects shorter intervals; anything that builds
  a schedule goes through `minimumLock`.
- **Every way a lock starts or ends updates history.** New entry or exit points call
  `openRecord`/`extendRecord`/`closeRecord` (or go through `startLock`/`unlock`/`finishNight`).
- **Early unlocks never count toward the streak.** Only `finishNight` may insert into
  `completedNights`.
- **Strict mode can't be bypassed.** New unlock paths check `earlyUnlock`. Ask "can I get my
  apps back early without the tag?" for every change near unlocking.
- **Time.** Store absolute `Date`s; convert to wall-clock only for display or schedules.
  Watch midnight wrap-around and the "nights are keyed by the evening" rule (`nightKey`).
- **Concurrency.** Swift 6 strict mode is on. Don't silence it with `@unchecked Sendable`
  or `nonisolated(unsafe)` without a comment saying why it's safe.
- **No force unwraps, force tries or force casts** (lint enforces it).

## Privacy

- Nothing leaves the phone. A change that adds networking, a third-party SDK or a new
  permission needs a decision entry and an update to `docs/privacy.md` (and the App Store
  privacy label).
- New stored data: add the key to `docs/engineering/04-data-and-storage.md`.

## Tests

- Logic changes (`LockEngine`, `DayCycle`, `Sky`, `SleepAnalysis`) come with tests in
  `NightlockTests/`, using `makeEngine()` so they never touch real data.
- Would the test fail if the code were wrong? Mutation testing (`scripts/mutate.sh`) answers
  that for real; at least eyeball it.
- UI changes: demo-mode screenshots at the relevant times (`NIGHTLOCK_TIME`).
- Things only a device can verify (shields, schedules firing, NFC, Live Activity, Focus) are
  called out in the PR/commit so they get checked on a phone.

## Docs (required)

- The `docs/engineering/` page for the touched code is updated in the same commit.
- `decisions.md` has an entry if alternatives were weighed; `changelog.md` has a line.

## Release safety

- No `scripts/testflight.sh` runs or uploads unless the owner asked.
- Version/build numbers change only in `project.yml`, then `xcodegen generate`.
