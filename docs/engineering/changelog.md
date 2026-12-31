# Changelog

Newest first. One line per change with the why; link the decision when there is one.
App Store versions are noted in brackets.

## 2026-12-31

- [1.1 (7)] Resubmitted to App Review with the NFC demo video and a reply covering both rejection reasons.
- App Store listing for 1.1: new screenshots in the current design (5 iPhone, 3 Apple Watch; Watch
  ones are required now that the app has a Watch app), description mentions sticker taps, focus
  stickers, +15 min, the alarm and the Watch; App Privacy declares the opt-in analytics (Device ID,
  Product Interaction; analytics only, not linked, no tracking). Version renumbered 1.0 → 1.1 in App
  Store Connect with build 7 attached.
- Privacy policy date refreshed to cover the sticker links, Watch app and Screen Time flag.
- Build 1.1 (7) uploaded: the App Review resubmission build (Continue buttons, D43).
- App Review fix (guideline 5.1.1(iv), D43): the welcome and Apple Health buttons say "Continue"
  instead of "Allow…"/"Connect…"; the welcome screen says what Screen Time is used for. Reviewer
  notes and an NFC demo-video shot list (guideline 2.1) are in docs/app-store.md.

## 2026-12-28

- Build 1.1 (6) uploaded to TestFlight.
- No more "Tag paired ✓" alert after scanning: the iOS scan sheet already confirms it ("Paired ✓",
  "Focus sticker ready ✓").
- Onboarding: after allowing Screen Time access, new users land on Apps to block with Apple's
  picker already open. Refusing access now shows a plain message instead of the system error.
- Fixed: the welcome screen flashed on every cold launch (D42); the launch screen is now dark on
  light-mode phones too.
- Fixed: tapping a sticker opened Nightlock but didn't start the lock (the link arrives as a
  "browsing web" user activity, which `onOpenURL` alone missed).

## 2026-12-27

- **Sticker links** (D41): pairing writes a Nightlock link on the sticker; with the app closed,
  tapping the sticker shows "Open in Nightlock" and starts the lock. New **focus sticker**
  (Settings › NFC tag): any sticker can start a 30 min–4 hr lock, e.g. at a desk. Apple's
  association file is hosted free at pedrorestrepo.github.io.
- **Lock with one tap** (D40): the lock button no longer asks for the sticker; the sticker is for
  unlocking early and the morning. Pairing writes a plain "Nightlock" label over whatever the
  sticker held, so stray taps no longer offer to open a website.
- **"+15 min" replaces Extend** on the locked screen (D39): one tap per 15 minutes with a rolling
  time, a floating running total, a haptic and Lupita snuggling down; no more OK alert. Locks
  are capped at 24 hours from now. The Live Activity now moves its end time after an extend.
- Fixed: the Watch Smart Stack countdown sat to the right of the other lines.
- **New app icon** (D38): the crescent and keyhole in cream-to-amber on night navy, for iPhone and
  Watch.
- Watch titles ("Locks at…", "Good morning") use the serif; the `locked` demo starts a Live
  Activity so the Dynamic Island can be checked in the Simulator.
- **Design pass** (D37): warm amber accent with navy text on buttons (app, widgets, Live
  Activity, shield, alarm, Watch); serif titles; new dawn-sky morning screen
  (`App/MorningScreen.swift`); "Apps to block" moved from home to Settings; the check-in rates
  nights with moon phases instead of emoji; shorter Insights and onboarding copy.
- **Theme** (D36): every colour and custom font now comes from `Shared/Theme.swift`, shared by
  the app, widgets, shield and Watch. Lint rules `theme_colors` / `theme_fonts` block raw
  values elsewhere; `ThemeTests` keeps `AccentColor` equal to `Theme.accent`. Watch folders
  are linted now. New doc [Design system](09-design-system.md). No visible change. 1 test (145).
- **Lupita moves** (D34): blinks, ear flicks, tail wags, breathing and floating Zs, from
  layers cut by `Design/mascot/generate.py` (`App/LupitaView.swift`). Still image with
  Reduce Motion.
- **Going to sleep** (D34): when you lock, she nods off, moon dust drifts onto her and a puff
  of sleepy dust covers her while she curls up.
- **Locked screen, stripped down** (D35): Lupita, "Until 6:20 AM", and quiet Extend / Unlock
  early buttons on navy and moon-cream. No countdown, streak or stats; the Strict warning shows
  only when you try to unlock. New `App/LockedScreen.swift`.
- **Settings reorganised** (D35): Sleep schedule, Wind-down, Alarm (with the morning tag scan)
  and Bedtime reminder each get a row; "Locking rules" is now "Unlocking". 7 tests (144).

## 2026-12-26

- **TestFlight build 5** uploaded (tag `v1.1-build5`): everything since build 4, plus the first
  Watch app. Installs on the Watch from TestFlight, no developer registration needed.
- **Apple Watch app and complications** (D33): countdown, Extend, "Go to sleep now", morning
  state; complications for every face size plus the Smart Stack. iPhone sends `WatchState` over
  WatchConnectivity (`App/WatchSync.swift`); the Watch sends `WatchAction`s back. New lock
  source "Apple Watch". `LockStatus` text helpers shared by both platforms' widgets.
  8 tests (137).

## 2026-12-25

- **Tomorrow** row on home (D32): change tomorrow's wake-up or skip its alarm, like iOS Clock.
  Locks, the morning gate and the alarm follow it; the weekly schedule is untouched.
  `SleepSchedule.OneNight`, 6 tests (129). LockEngine's unlock helpers moved to
  `Shared/LockEngine+Unlocks.swift` (lint: file length).
- Apple Watch: the Live Activity now has a Watch layout (Lupita, countdown, "until 7:00 AM")
  instead of "Open on iPhone". The widget extension targets iOS 18 (D31).
- Bedtime notification buttons (D30): "Go to sleep now" locks (also from the Apple Watch) and
  "Remind me in 15 min". New `AppDelegate` (`App/NotificationActions.swift`), History source
  "Notification", 1 test (123).
- Home in the evening: "Winding down" on the sky card when wind-down apps are resting; the
  Lock button reads "Go to sleep early" / "Go to sleep". Shield: same nap fix as the locked screen.
- Locked screen (D29): **Extend lock** (15 min / 30 min / 1 hour) is the main button, and the
  Lock button morphs into it. Unlock early is now small and grey. `LockEngine.extend(by:)`,
  3 tests (122). Event `Lock.extended`.
- Tone: removed emoji from all app text (about 30: home, locked and morning screens, messages,
  notifications, shield, Shortcuts, widgets, alarm). Streaks use a flame SF Symbol instead.
- Fix: with the app open, the locked screen stayed at 0:00 when the timer ended. The app now
  refreshes itself at the next change (`nextStateChange`, 3 tests).
- Fix: a 10 PM lock said "Lupita's napping". Only "day" phase before 6 PM counts as a nap
  (`DayCycle.isNap`, 3 tests). AppModel's alarm and emergency methods moved to an extension
  (lint: the class body was over 500 lines).

## 2026-12-23

- **Emergency unlock** (D28): Strict mode with a paired tag shows "Can't reach your tag?" on the
  locked and morning screens. There are 3 a month; each ends the streak and shows in History as
  "Emergency unlock (no tag)". 7 tests (113).
- **Wake-up alarm** (D26, iOS 26.1+): Your night › Alarm rings a real AlarmKit alarm at the
  wake-up time (weekend time on Saturday and Sunday mornings). `WakeAlarmPlan` + 3 tests (106).
  Build number is now 5; build 4 went to TestFlight (`v1.1-build4`).
- **Lock transition** (D27): locking from home now "morphs" in place: Lupita glides to the
  middle and falls asleep, the Lock button becomes the unlock button, night sweeps down. The
  locked screen's title is a small "Nightlock" in the home sky's spot.
- **Release fix:** added `NSHealthUpdateUsageDescription` (App Store Connect requires it with
  HealthKit even for read-only use; it rejected the first build 4 upload).
- **Fix:** between noon and 1 PM the morning check-in asked about (and saved under)
  tonight, because night keys switch at noon. It now always rates last night
  (`LockEngine.lastNightKey`, tested). The whole "ask now, about which night?" decision
  moved from `AppModel` to `LockEngine.checkInNight` so it runs on the test clock;
  `CheckInTests` (9) cover the time window, locked, once per night, rated, no apps. 103 tests.
- **Weekends** (D25): "Different on weekends" in Your night gives Friday and Saturday
  nights their own wake-up and lock time. New `SleepSchedule` used by the engine, home
  screen, widgets and reminders; weekly Screen Time schedule when on. 15 new tests (93).
- **Progress while locked**: the locked screen's streak line opens Progress. On a daytime
  lock (which doesn't count as a night) it reads "🔥 N nights in a row".
- **Code quality**: `scripts/check.sh` prints test coverage (logic vs screens; new
  `scripts/coverage.sh`). New `SleepInsightsTests` and `ProgressTests` (78 tests). Dependabot
  for GitHub Actions. `scripts/testflight.sh` tags each upload (`v1.1-build4`).
- **Widgets**: Lock Screen (round, rectangular, inline) and Home Screen (small, medium) with
  the lock status, Lupita and the streak. Timelines built from the engine at future times;
  reloaded when locks start/end or settings change. `LockStatus` + 4 tests (65 total).
- **Simpler home screen** (D24): lock button right under the sky with a one-line summary,
  what to block, and a one-line streak that opens the new **Progress** page (streak, history,
  sleep). The Tonight rows are gone. Status says when the nightly schedule will lock.
- **"Unlock anyway after" removed** (D23): the morning gate always gives up after 2 hours.
- **`Settings.changed` analytics event**: which setting changed and its new value, when the
  user opted in. 3 tests (61 total). Privacy policy updated.
- **Settings wording pass**: shorter labels and one-line notes; "tag" everywhere (no
  "sticker"); headers read into their options ("Each lock lasts… until you wake up").
- **Settings redesign** (D22): main list of five groups (Your night, Locking rules, NFC tag,
  Automations, Health & privacy), each its own page. Wake-up set in one place; one control
  style; the hours/minutes wheel and the "Use" button are gone. Tonight rows open the right page.

## 2026-12-22

- **Wind-down row on Tonight**: shows when the early lock starts ("From 10:00 PM") and opens
  its settings. Only shown with the nightly schedule on, since wind-down needs it.
- **Bedtime reminder** (D21): Settings › Sleep goal › "Remind me to lock", off by default;
  local notifications, skipped on nights already locked. 6 tests.
- **Block screen refresh**: Lupita in a round sky badge (moon and stars, dusk, sunrise),
  opaque night colours, "· 7 hr 40 min to go" in the subtitle.
- **CI fix, round 2**: the Settings save-on-change chain moved into two view modifiers.
- **CI fix**: `SettingsView`'s form split into three groups; CI's compiler timed out
  type-checking it as one expression.
- **Southern hemisphere moon**: lit side mirrored when the time zone is south of the equator.
  4 tests (52 total).
- **Testable clock**: `LockEngine` reads the time through an injected `clock`; 11 new
  `ClockTests` (morning gate, Focus timing, late/early endings, streak across midnight). 48 tests.
- **Tonight rows are tappable**: each opens Settings scrolled to the section that changes it
  (`SettingsSection`, `ScrollViewReader`). Replaces the "Change in Settings" link.
- **Opt-in analytics** (D20): Settings › Privacy › "Help improve Nightlock", off by default,
  anonymous events to TelemetryDeck. First third-party package. Privacy policy updated.
  Namespace `com.nightlock` set; verified events are accepted, and none are sent when off.
- **"Hold to unlock in the morning" setting** (D19), off by default: a backup to the tag on
  the morning screen. Closed an unreachable code path that let holding skip the tag.
- **Code quality tooling** (D18): swift-format, SwiftLint, `scripts/check.sh`, pre-commit hook,
  29 unit tests, GitHub Actions CI, optional Muter mutation testing, Swift 6 strict mode with
  warnings as errors, `REVIEW.md`. Whole codebase formatted once.
- **No analytics SDK** (D17); opt-in option added to the backlog.
- **Backlog** moved to the GitHub project board.
- **Engineering docs** added in `docs/engineering/`, plus `CLAUDE.md` with the rule to keep
  them current on every change.
- **Sky follows the real sun and moon** (D16). Positions from the time zone's reference city;
  colours by sun altitude; real sun path arc. Lupita still follows the user's schedule.
- **Sticky status bar** on the home screen once the sky scrolls away (status, plan, gear).
- **Past bedtime shows Lupita asleep** instead of yawning.
- **Full-bleed sky header** under the status bar (D15).
- **Sky card** on home: day/night by the user's schedule, real moon phase (D14).
- **Lock history**: every lock recorded with source, ending, duration (D13).
- **Lupita redrawn in code**, six poses (D12).
- **Sleep features**: morning gate, Sleep Focus filter, allowlist mode, wind-down, sleep goal,
  morning check-in. [1.1]
- **Apple Health sleep insights**, guarded vs other nights (D10). [1.1, build 4, not uploaded]
- **iPhone-only targets**, App Store screenshots. [1.0, build 3, submitted]
- **Public App Store prep** (D9), TestFlight script, export compliance.
- **Can't-delete-apps option** (D8).
- **Streaks** (D7).
- **Settings screen**; simpler home screen.
- **Strict / Flexible early unlock** (D6).
- **Lupita mascot** (first version, from photos) in app, shield and Live Activity.
- **Duration picker** with hour/minute wheels and presets.
- **Nightly bedtime schedule** and custom block screen.
- **App icon** and **Live Activity** countdown.
- **Initial app**: NFC tag lock, Screen Time shielding, auto-unlock via DeviceActivity (D1–D5).
