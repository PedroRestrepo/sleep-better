# Apple frameworks

What each framework does for Nightlock, and the sharp edges we hit.

## Screen Time APIs (the reason this is a native app)

Three frameworks, all needing the **Family Controls** entitlement:

### FamilyControls: permission and picking
- `AuthorizationCenter.shared.requestAuthorization(for: .individual)` asks the user (Face ID)
  to let Nightlock manage their own Screen Time. Shown on the welcome screen.
- `FamilyActivityPicker` is Apple's app picker. It returns a `FamilyActivitySelection` of
  **opaque tokens**: you never learn which apps were chosen, only how many. That's why the
  UI says "6 apps, 1 category" and can't list names. Tokens are `Codable`, so we store them.
- Distribution builds need Apple to approve **Family Controls (Distribution)** for the
  team. Development builds work without it. This blocked TestFlight until approved.

### ManagedSettings: the actual block
- A `ManagedSettingsStore` holds restrictions; setting `store.shield.applications = tokens`
  shields those apps immediately, system-wide, until cleared. They survive the app
  being killed or the phone rebooting.
- Named stores (`nightlock`, `nightlock.winddown`) are independent; we clear one without
  touching the other.
- "Block everything except" uses `.all(except: tokens)` on categories.
- `application.denyAppRemoval` can only block deleting *all* apps, not one specific app.
  That's what "Can't delete apps while locked" does.

### DeviceActivity: schedules that run without the app
- `DeviceActivityCenter.startMonitoring(name, during: schedule)` registers an interval.
  iOS launches the **Monitor extension** at `intervalDidStart`/`intervalDidEnd`.
- **Minimum interval is 15 minutes**, so `LockEngine.minimumLock`, and why the shortest lock
  in the duration picker is 15 min.
- Repeating schedules use hour/minute components (nightly bedtime); one-off locks use
  full date components with `repeats: false`.
- The Monitor runs with a small memory budget and no UI; keep it to defaults reads/writes
  and store updates. It must not do network or heavy work.
- Without authorization (e.g. in the Simulator) `startMonitoring` throws, which is why
  lock testing has to happen on a device.

### ManagedSettingsUI: the block screen
- The **Shield extension** subclasses `ShieldConfigurationDataSource` and returns a
  `ShieldConfiguration` (title, subtitle, icon, colours, button label). It's synchronous and
  short-lived: it reads `LockEngine` state and picks text and a Lupita pose (guard at night,
  morning during the gate, sleepy during wind-down, "napping" for daytime locks).
- You can't add custom buttons or actions beyond the provided ones.

## Core NFC: the sticker

`App/NFCScanner.swift`. Decisions:
- We read the tag's **hardware UID** with `NFCTagReaderSession` (ISO 14443 / 15693), not an
  NDEF message. Any cheap NTAG works, and a copied NDEF record can't fake it (the UID would
  differ). UIDs of cheap tags can be cloned with special hardware; that's an acceptable risk
  for a sleep app.
- **Stickers carry a Nightlock link** (D41). NDEF is the standard "what's on this tag"
  format. `scan(message:writing:)` reads the UID and then, if the sticker is writable
  (`queryNDEFStatus`), writes one URI record with a `StickerLink` URL
  (`NFCScanner.message(for:)`, tested in `NFCStickerTests`). Pairing writes the bedtime link;
  Settings › NFC tag › "Write focus sticker" writes a fixed-length one onto any sticker
  without pairing it. Read-only stickers still pair; `Scan.wrote` is then false. The scan
  sheet's closing line is the confirmation ("Paired ✓", "Focus sticker ready ✓",
  `doneMessage(for:)`); no alert follows, except the one-time "Strict mode is on" after the
  first pairing and "Couldn't write to that sticker". The UID,
  not the link, still identifies the paired sticker.
- The delegate API is wrapped in an `async` function with a checked continuation.
- User cancel and timeout map to `ScanError.cancelled`, which the UI ignores silently.
- iPhone background tag reading (tap the sticker without opening the app) isn't available
  to our UID read; that's what the **Shortcuts NFC automation** + `LockAppsIntent` path is for.
  The sticker link is the other path: it opens the app (next section).
- `Info.plist` needs `NFCReaderUsageDescription`, and the entitlement lists `TAG`. The
  `iso7816.select-identifiers` entry is required by iOS for that tag family even though we
  don't select any application.

## Universal links: tapping a sticker opens Nightlock

When no app is scanning, an iPhone reads NFC stickers by itself. For a link to a website
that has "claimed" an app, iOS shows a banner, **Open in Nightlock**; one tap opens the app
with that URL. That's a *universal link*: a normal https link that iOS sends to an app
instead of Safari. (A custom `nightlock://` scheme doesn't work from stickers.)

- **The claim:** `https://pedrorestrepo.github.io/.well-known/apple-app-site-association`, a
  JSON file saying the app `54M26SQ86D.com.pedrorestrepo.nightlock` (team ID + bundle ID)
  handles paths `/nightlock/tag*`. It lives in its own repo,
  [PedroRestrepo.github.io](https://github.com/PedroRestrepo/PedroRestrepo.github.io), which
  GitHub Pages serves for free. `.nojekyll` stops GitHub from skipping the dot folder. Apple
  fetches the file through its own CDN (check with
  `curl https://app-site-association.cdn-apple.com/a/v1/pedrorestrepo.github.io`), so a
  change can take a while to reach phones.
- **The app's side:** the Associated Domains entitlement in `project.yml`:
  `applinks:pedrorestrepo.github.io`, plus a `?mode=developer` entry that lets Debug builds
  fetch the file directly (with Settings › Developer › Associated Domains Development on).
- **The link:** `StickerLink` (`Shared/StickerLink.swift`, tested in `StickerLinkTests`):
  `…/nightlock/tag?do=bed` locks like the lock button; `…?do=focus&min=120` locks for 2 hours
  with no morning gate (`LockEngine.lock(forMinutes:)`, which does nothing while already
  locked). Links only *start* locks: anyone can type a URL, so ending one still needs the
  paired sticker's UID.
- **Opening it:** iOS hands a universal link to the app as an `NSUserActivity` of type
  "browsing web" (`activity.webpageURL`). SwiftUI delivers that to
  `.onContinueUserActivity(NSUserActivityTypeBrowsingWeb)`, and only in some cases to
  `.onOpenURL`, so `ContentView` listens for both (`openLink`). The first build listened only
  on `onOpenURL`: a sticker opened the app and nothing happened. `openLink` hands the parsed
  link to `AppModel.openSticker`, which plays the lock transition when the home screen is
  ready. Each link is logged (Console.app: subsystem `com.pedrorestrepo.nightlock`,
  category `sticker`). Test in the Simulator with
  `xcrun simctl openurl <UDID> "https://pedrorestrepo.github.io/nightlock/tag?do=bed"`.
  History records these locks with source `tag`.
- **Without the app,** Safari opens the URL and shows `nightlock/tag/index.html`, a page
  explaining the sticker.

## ActivityKit: Live Activity

- `LiveActivity/NightlockActivityAttributes.swift` is shared by the app (starts it) and the
  Widget extension (renders it). `ContentState` is just `unlockAt`.
- Started on lock, ended on unlock; `LiveActivityController.sync` fixes drift on app open.
- `staleDate = unlockAt`: when the morning comes and the app hasn't run, the system marks
  it stale and the widget switches to "Lupita's up" on its own. Activities can't be
  updated by the Monitor extension without push, so stale-date is the trick.
- Live Activities expire after ~8 hours active (+ up to 4 h on the Lock Screen), which
  roughly matches a night.

## App Intents: Shortcuts, Siri, Focus

`App/Intents.swift`:
- `LockAppsIntent`, `ToggleLockIntent` show up in Shortcuts automatically
  (`AppShortcutsProvider`), with Siri phrases.
- `NightlockFocusFilter: SetFocusFilterIntent` adds Nightlock to Settings › Focus › Sleep ›
  Filters. iOS calls `perform()` when the Focus turns on (with the user's parameter values)
  and again when it turns off (with **default** values). So the parameter defaults to off,
  and the "off" call is detected by `lockApps == false`.

## HealthKit: sleep insights

`App/SleepInsights.swift`:
- Read-only access to `sleepAnalysis`; nothing is written.
- 60 days of samples are merged into nights (overlapping sources like Watch + phone are
  unioned), keyed with the same `nightKey` as streaks, then split into guarded (night is in
  `completedNights`) vs other. Shown only with ≥ 3 nights in each group.
- HealthKit never tells you if read access was denied (privacy); an empty result is all you
  get, so the UI phrases it as "no sleep data yet".

## AlarmKit: wake-up alarm (iOS 26.1+)

`App/WakeAlarm.swift`. Apps can't read or set the Clock app's alarms; since iOS 26, AlarmKit
lets an app schedule **its own** alarms, which ring like Clock alarms (through silent mode
and Focus) and show a full-screen alert. They're listed under Nightlock in Settings.
- Needs `NSAlarmKitUsageDescription` and the user's permission (`AlarmManager.requestAuthorization`),
  asked when the "Wake-up alarm" switch is turned on.
- `WakeAlarmPlan.entries(for: SleepSchedule)` (pure, tested in `WakeAlarmTests`) groups the 7
  mornings by wake-up time; each group is one weekly repeating alarm
  (`Alarm.Schedule.relative(..., repeats: .weekly([...]))`). Weekends different → 2 alarms
  (Mon–Fri, Sat+Sun), else 1. Mornings follow the night before (Saturday and Sunday mornings
  are after the weekend nights).
- `WakeAlarm.reschedule` runs on every app open and settings save but only cancels and
  re-adds alarms when the plan changed (`wakeAlarmSignature`) or alarms went missing.
- The deployment target is iOS 17: everything AlarmKit is behind `#available(iOS 26.1, *)`
  (26.1 because the alert initializer without the deprecated stop button arrived then), and
  the section is hidden on older systems.
- The alert always has a Stop button; an alarm can't demand the NFC tag. With "Scan tag to
  start the day" on, stopping the alarm leaves apps locked until the scan (D26).
- No countdown/snooze UI, so no Live Activity is needed for `AlarmAttributes`.

## UserNotifications: bedtime reminder

Local notifications only (scheduled on the phone, no push server, no extra entitlement).
`UNUserNotificationCenter.requestAuthorization` is called when the user turns the reminder on;
`UNCalendarNotificationTrigger` fires each one at a date. Details in
[UI › Bedtime reminder](06-ui.md#bedtime-reminder).


### Buttons on the reminder (iPhone and Apple Watch)

The reminder has the category `bedtime`, with two actions (`BedtimeReminder.registerCategory()`):
- **Go to sleep now** locks right away (`LockRecord.Source.notification`, D30).
- **Remind me in 15 min** schedules the same notification once more, 15 minutes later
  (`bedtime-snooze`).
The Watch shows a notification's actions as buttons under it, so they work from the wrist with
no Watch app. A tap launches the iPhone app **in the background**, which is why the handler lives
in `App/NotificationActions.swift`. There, `AppDelegate` is hooked into SwiftUI with
`@UIApplicationDelegateAdaptor`. It becomes the `UNUserNotificationCenterDelegate` at launch,
before any screen exists. After locking it posts `.nightlockLockChanged`, so an open app
refreshes. If the lock fails (Strict mode without a tag), it shows a "Couldn't lock"
notification. The delegate methods use the completion-handler form, because the async form
can't hand iOS's notification objects to the main actor under Swift 6.

### On the Apple Watch

The configuration adds `.supplementalActivityFamilies([.small])`, which is the layout the Watch
Smart Stack (and CarPlay) use. `ActivityFamilyView` reads `@Environment(\.activityFamily)` and
draws `WatchView` for `.small`: Lupita, "Apps locked", the countdown, and "until 7:00 AM". After
the unlock time it shows "Lupita's up" and "Good morning". Without this the Watch fell back to
the Dynamic Island's compact pieces: a moon, "Done", and "Open on iPhone". Each layout sets
the countdown's alignment itself: a timer text reserves room for its widest value, and a
`.multilineTextAlignment` inside the shared `Countdown` view overrode the Watch's leading
alignment, which left the countdown sticking out to the right of the other lines. Both APIs are iOS 18,
and a widget configuration can't switch on the OS version (`WidgetBundleBuilder` doesn't allow
`if #available` either), so the widget extension targets iOS 18 (D31). It can't be checked in
the simulator without a paired Watch, so verify it on the real Watch.

## WatchConnectivity: the Apple Watch app

The Watch app and its complications get everything from the iPhone over WatchConnectivity
(D33); see [Architecture › The Apple Watch side](02-architecture.md#the-apple-watch-side). Three
channels are used:

- `updateApplicationContext`: latest-state-wins dictionary, iPhone → Watch. Used for `WatchState`.
- `transferCurrentComplicationUserInfo`: the same data, but it wakes the Watch app so the
  complication redraws (a daily budget, so only on real changes).
- `sendMessage(_:replyHandler:)`: Watch → iPhone for the buttons. Needs the iPhone in reach; iOS
  launches the iPhone app in the background to answer. That's why `WatchSync.start()` runs in
  `AppDelegate`'s launch, before any screen exists.

Delegate callbacks arrive on a background queue, so (as with notifications) they're
`nonisolated`, copy plain values (`Data`, `String`) out of the dictionaries, and hop to the main
actor with `Task { @MainActor in ... }`.

On the Watch, a SwiftUI `.backgroundTask(.watchConnectivity)` scene modifier handles the
background wake-up: it waits until pending data is delivered, then the complications reload.

Complications are a watchOS WidgetKit extension (`WatchWidget/`) with the accessory families:
circular, rectangular, inline and corner. Each timeline entry has a `TimelineEntryRelevance`
score (high while locked and in the hour before bedtime), which is how the Smart Stack decides
to bring the card up.

## WidgetKit: Lock Screen and Home Screen widgets

Timeline-based widgets in the existing `NightlockWidget` extension; see
[UI › Widgets](06-ui.md#widgets). Reads lock state from the App Group, writes nothing.

## Not used, and why

- **CoreLocation**: real sun position comes from the time zone instead (see
  [decisions](decisions.md)).
- **Push notifications / CloudKit**: no backend, no sync. (Local notifications are used; see above.)
- **Third-party packages**: only one, the TelemetryDeck SDK, for opt-in analytics (below).

## TelemetryDeck (the one third-party package)

`App/Analytics.swift` wraps it. Added with Swift Package Manager through `project.yml`
(`packages:` → `TelemetryDeck`, pinned with `exactVersion`); the resolved version is recorded in
`Nightlock.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`, like a lockfile.
Only the app target links it; extensions don't, so `Shared/` can't import it.

- **Off by default.** `Analytics.start()` initialises the SDK only if the user turned on
  Settings › Health & privacy › Help improve Nightlock (`analyticsEnabled` in the app's own defaults).
  Turning it off calls `TelemetryDeck.setAnalyticsDisabled(true)`, which also drops queued events.
- **Config:** App ID and namespace (`com.nightlock`) are constants in `Analytics` (not secret;
  they ship in the app). Events go to `https://nom.telemetrydeck.com/v3/com.nightlock/`.
- **Verified (simulator, Dec 22):** switch on → batches accepted with HTTP 200; switch off → no
  requests at all.
- **Events** (all `Analytics.Event`): `Analytics.optedIn`, `Lock.started` (source),
  `Lock.unlockedEarly` (via), `Lock.morningFinished` (via), `Settings.snapshot` (which features
  are on, once a day), `Settings.changed` (`setting` + new `value`, one event per changed
  setting). Sent from `AppModel` and the App Intents. `Settings.changed` works by diffing:
  `AppModel.reportSettingsChanges()` compares `settingsSnapshot` with the last reported one
  after every save (`Analytics.changes(from:to:)`, tested in `SettingsChangeTests`). The
  snapshot holds switches, modes and durations, never clock times. Locks started by the nightly
  schedule happen in the Monitor extension and aren't reported.
- **Automatic data** from the SDK: app/OS version, device model, locale, time zone, calendar
  context, accessibility and display settings, a session ID, and a user ID that is the
  vendor identifier SHA-256 hashed on device.
- **Debug builds** mark every event as a test event; see them with Test Mode in the dashboard.
- **Tests** inject a recording `sink` instead of TelemetryDeck (`AnalyticsTests`).
