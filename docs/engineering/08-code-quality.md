# Code quality tooling

The Swift equivalents of a typical JS setup, and how they're wired.

| JS world | Here | Config |
|----------|------|--------|
| Prettier / Biome format | **swift-format** (Apple's, ships with Xcode: `xcrun swift-format`) | `.swift-format` |
| ESLint | **SwiftLint** (`brew install swiftlint`) | `.swiftlint.yml` |
| `tsconfig` `strict` | **Swift 6 language mode** + **warnings as errors** | `project.yml` (`SWIFT_VERSION`, `SWIFT_TREAT_WARNINGS_AS_ERRORS`) |
| Jest / Vitest | **Swift Testing** (`import Testing`, `@Test`, `#expect`) | `NightlockTests/` target in `project.yml` |
| Stryker | **Muter** (optional, slow) | generated `muter.conf.yml`, `scripts/mutate.sh` |
| `npm run check` | `scripts/check.sh` | |
| husky + lint-staged | `.githooks/pre-commit` (enabled by `scripts/setup.sh`) | |
| GitHub Actions | `.github/workflows/ci.yml`, `mutation.yml` | |
| `.editorconfig` | same | `.editorconfig` |

## Day to day

```bash
scripts/setup.sh          # once per clone: tools + pre-commit hook
scripts/check.sh --fix    # format, auto-fix lint, then check everything
scripts/check.sh --fast   # format + lint only, seconds
scripts/check.sh          # what CI runs: format check, lint, tests, device build
```

The pre-commit hook checks formatting and lint on the staged Swift files only, so it's fast.
Skip it in an emergency with `git commit --no-verify` (CI still catches it).

## Formatting: swift-format

4-space indent, 120 columns. Most of swift-format's *lint* rules that are about naming or
documentation style are turned off in `.swift-format`; it's used as a formatter. The one-time
formatting commit is listed in `.git-blame-ignore-revs` so `git blame` skips it.

Why swift-format over SwiftFormat (Nick Lockwood's, the other popular one): it's Apple's,
already installed with Xcode, and what the Swift project itself uses. SwiftFormat has more
rules; we didn't need them.

## Linting: SwiftLint

Rules that overlap with the formatter are disabled. Opt-ins worth knowing:
- `force_unwrapping`, `force_try`, `force_cast` are **errors**: no `!` crashes.
- Size limits: function body 110 lines (SwiftUI views run long), file 700, type 500.
- `Shared/TimeZoneLocations.swift` is excluded (generated).
- Custom rules `theme_colors` and `theme_fonts`: colours and fonts must come from
  `Shared/Theme.swift` (see [Design system](09-design-system.md)).
- `Watch/` and `WatchWidget/` are linted too.

To silence one line, with a reason:
```swift
// swiftlint:disable:next function_parameter_count
```

## Compiler strictness: Swift 6

Swift 6 mode turns data-race checks into compile errors (think `strict` TypeScript, but for
threads). What it changed here:
- `LockEngine` is marked `@unchecked Sendable`: it's safe to share across threads because it
  holds no state; everything goes through thread-safe system stores. The comment on the class
  says so; keep that true.
- `@preconcurrency import` for DeviceActivity, ManagedSettings and CoreNFC: Apple hasn't
  annotated those frameworks for Swift 6 yet.
- `NFCScanner` is `@MainActor`. Core NFC calls its delegate on another queue, so the delegate
  methods are `nonisolated` and hop back with `Task { @MainActor in … }`. The scan sheet is
  closed *after* the result is delivered, so the "session ended" callback that follows can't
  overwrite a successful read.
- App Intent metadata (`title`, `description`) are `static let`, not `static var`.

## Tests

`NightlockTests` is a unit-test bundle hosted in the app (so `@testable import Nightlock`
sees internal types). It uses Swift Testing:

```swift
@Test func nightAfterBedtime() { #expect(phase(at: 23, 50) == .night) }
```

- `makeEngine()` builds a `LockEngine` on a throwaway `UserDefaults` suite (that's why
  `LockEngine.init(defaults:)` exists), so tests never touch real data.
- **Fake clock.** `LockEngine` never calls `Date()` itself; it asks `clock()`, a closure
  passed to `init(defaults:clock:)` that defaults to the real time. Tests build a `TestClock`
  (a tiny class with a settable `now`) and call `makeEngine(clock:)`, then move time with
  `clock.advance(minutes:)` or `clock.now = …`. Same idea as injecting `Date.now` or using
  fake timers in Jest. `ClockTests` covers the unlock moment, the morning gate opening, late
  and early endings, the minimum lock length, Focus turning off near wake-up vs. early
  (Strict and Flexible), streaks across midnight, and the 7-night strip.
- Functions that took `now: Date = Date()` now take `now: Date? = nil` and fall back to
  `clock()`: Swift default arguments can't read `self`, so the clock can't be the default.
- Sun tests use UTC instants: time zone rules change (Alberta is UTC−6 year-round in this
  system's tz data), positions shouldn't.
- Run one suite from the command line:
  `xcodebuild test … -only-testing:NightlockTests/SkyTests`, or click the diamond in Xcode.
- Not covered yet: anything that needs Screen Time authorization (real shields, schedules)
  or a device (NFC): starting a lock calls `DeviceActivityCenter`, so tests set up locks by
  writing `lockStartedAt`/`lockedUntil` directly instead of calling `lock()`.
- Sanity check done when the clock tests landed: deliberately breaking `isLocked` (`>` → `>=`)
  and the Focus wake-up window (10 → 5 min) made the matching tests fail.

## Coverage

`scripts/check.sh` prints test coverage after the tests (informational; it never fails the
check). `scripts/coverage.sh build/test.xcresult --all` lists every file.

```
Logic:   43% of 1618 lines
Screens: 4% (SwiftUI views; checked by hand in the simulator)
   0%  NFCScanner.swift (74 lines)
   ...
```

How to read it:
- **Logic** is every file that doesn't declare a SwiftUI `View`; **Screens** is the rest.
  Screens aren't unit tested (they change too often to be worth snapshot tests).
- Files in `Shared/` are compiled into several targets; each counts once.
- Don't chase the number. Low coverage is fine where the code only hands work to Apple:
  NFC scanning, Screen Time shields and schedules (`applyShields`, `lock`,
  `applyBedtimeSchedule`), App Intents, the Monitor and Shield extensions. Those need a real
  device and are checked by hand. Coverage matters for decisions the app makes itself:
  timing, streaks, sleep maths, what the widgets and reminders say.
- Last pass (Dec 23): added `SleepInsightsTests` (overlapping Watch/iPhone data, naps,
  time-in-bed fallback, bedtimes across midnight) and `ProgressTests` (best streak, morning
  ratings). Logic went from 37% to 43%.

## Mutation testing (optional)

Muter makes small changes to the code (flips `<` to `<=`, `true` to `false`, deletes calls)
and runs the tests for each. A mutant the tests don't catch ("survived") is logic the
tests don't really check. It's slow (a build per mutant, 30–90 min), so it's not in the
check script.

```bash
brew tap muter-mutation-testing/formulae
brew trust --formula muter-mutation-testing/formulae/muter   # your call: third-party tap
brew install muter
scripts/mutate.sh                         # LockEngine, DayCycle, SleepInsights
scripts/mutate.sh Shared/DayCycle.swift   # just one file
```

Report: `build/mutation/report.html`. In CI: Actions tab → "Mutation testing" → Run workflow.
Not yet verified end to end (Muter wasn't installed when this was set up).

## CI

`.github/workflows/ci.yml` runs `scripts/check.sh` on a GitHub macOS runner for every push
to `main` and every pull request, with the latest stable Xcode. On failure the logs are
attached as an artifact. The scripts pick the first available iPhone simulator, since runner
images have different ones than your Mac.

**Dependabot** (`.github/dependabot.yml`) opens a pull request each month if a GitHub
Action used by CI has a new version; merge it if CI is green. It can't read Xcode projects,
so TelemetryDeck (pinned in `project.yml`) is checked by hand now and then.

## Slow type-checking (a Swift-specific gotcha)

SwiftUI views are one big nested expression, and Swift infers types for the whole thing at
once. A very long `body` can make the compiler give up with "unable to type-check this
expression in reasonable time". It may pass on a fast Mac and fail on CI's slower runner
(this happened to `SettingsView`'s `Form`). Fix: split the body into smaller views and
computed properties (Settings is now one small `struct` per page).
To see what's slow, build with:

```
OTHER_SWIFT_FLAGS='$(inherited) -Xfrontend -warn-long-expression-type-checking=200 -Xfrontend -warn-long-function-bodies=200'
```

which warns about anything taking over 200 ms. After the split, nothing did.

## Analytics and crash reporting

Opt-in only, through TelemetryDeck (D20; details in
[Apple frameworks](05-apple-frameworks.md#telemetrydeck-the-one-third-party-package)). Crash
reports come from Xcode Organizer, and installs/retention from App Store Connect analytics.
