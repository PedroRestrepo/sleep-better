# Data and storage

## Where

Everything Nightlock persists lives on the phone in the **App Group `UserDefaults` suite**
`group.com.pedrorestrepo.nightlock`, a plist file in the shared App Group container that
the app and its extensions can all read and write. `LockEngine` opens it here:

One-night change ("Tomorrow"): `oneNightEvening` (Date), `oneNightWake` (minutes, or none) and
`oneNightSkipAlarm` (Bool). It only affects that evening's night and is ignored afterwards.

```swift
private let defaults: UserDefaults = {
    let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String ?? ""
    return UserDefaults(suiteName: group) ?? .standard
}()
```

A few app-only values use `UserDefaults.standard` instead, because only the app needs them:
`healthEnabled`, `analyticsEnabled` (the "Help improve Nightlock" switch),
`analyticsLastSnapshot` (date of the last daily settings event), `bedtimeReminder` and
`bedtimeReminderLead` (the reminder switch and how many minutes before bedtime), `wakeAlarm`
and `wakeAlarmSignature` (the alarm switch, and the last plan given to AlarmKit so it's only
rescheduled when times change). Scheduled alarms are held by iOS (AlarmKit). Pending
reminders themselves are held by iOS's notification center, not by Nightlock. Apple Health data is never
copied; it's queried on demand. The TelemetryDeck SDK keeps its own small queue of unsent
events and session info in the app's container while analytics are on.

## Why UserDefaults, not SwiftData/Core Data/SQLite/files

Considered:
- **SwiftData / Core Data in the App Group container.** Works across processes but needs
  care with concurrent writers, migrations and the extensions' tight memory limits. Overkill
  for a few kilobytes.
- **JSON files in the container.** Same cross-process concerns, and no built-in atomic
  key-level writes.
- **UserDefaults (chosen).** Atomic per key, safe to read from any process, tiny API,
  survives app updates. The largest value is the history list (600 records ≈ 100 KB).

If history ever needs querying or grows much larger, moving it alone to SQLite in the
App Group container would be the next step.

## Keys

All keys are defined in `LockEngine.Key`.

| Key | Type | Default | Written by | Notes |
|-----|------|---------|-----------|-------|
| `selection` | Data (JSON `FamilyActivitySelection`) | empty | app | Apps/categories/sites to block. Tokens are opaque; you can't see app names. |
| `blockMode` | String | `selected` | app | `selected` or `allExcept` |
| `allowSelection` | Data | empty | app | Allowlist for `allExcept` mode |
| `unlockMode` | String | `atTime` | app | `atTime` or `afterDuration` |
| `wakeHour`, `wakeMinute` | Int | 7, 0 | app | Wake-up time |
| `durationMinutes` | Int | 480 | app | For `afterDuration`; floor 15 |
| `earlyUnlock` | String | `flexible` | app | `strict` / `flexible`; pairing the first tag switches to strict |
| `tagID` | String? | nil | app | Hex UID of the paired NFC sticker |
| `preventDeletion` | Bool | false | app | Blocks deleting apps while locked |
| `bedtimeEnabled`, `bedtimeHour`, `bedtimeMinute` | Bool, Int, Int | off | app | Nightly schedule |
| `bedtimeSignature` | String | — | engine | Last registered schedule, to avoid re-registering |
| `weekendDifferent` | Bool | off | app | Friday and Saturday nights use their own times |
| `weekendWakeHour`, `weekendWakeMinute`, `weekendBedtimeHour`, `weekendBedtimeMinute` | Int | 1 h after the weekday times | app | Weekend wake-up and lock time |
| `morningGate`, `morningGateMinutes` | Bool, Int | off, 120 | app | Morning gate and its safety net (the app always writes 120; no longer a setting) |
| `morningHoldUnlock` | Bool | off | app | Morning gate: holding the button also ends the lock |
| `windDownEnabled`, `windDownMinutes`, `windDownSelection` | Bool, Int, Data | off, 60 | app | Wind-down |
| `sleepGoalMinutes` | Int | 480 | app | Drives "Lock by …" and implied bedtime |
| `lockedUntil` | Date? | nil | engine | Locked ⇔ in the future |
| `lockStartedAt` | Date? | nil | engine | Start of current lock |
| `gateOpensAt` | Date? | nil | engine | Morning gate wake-up time |
| `focusLock` | Bool | false | engine | Current lock came from a Focus |
| `completedNights` | [String] | [] | engine | Night keys `yyyy-MM-dd` that count for streaks |
| `ratings` | [String: Int] | [:] | app | Morning check-in, 1–5 by night key (last night's, from `lastNightKey(at:)`) |
| `lastCheckIn` | String? | nil | app | So the check-in asks once per morning |
| `lockHistory` | Data (JSON `[LockRecord]`) | [] | engine | Every lock; cap 600 |

## Inspecting it

On a simulator, the plist is in the App Group container:
```bash
xcrun simctl get_app_container booted com.pedrorestrepo.nightlock groups
```
Then look in `Library/Preferences/group.com.pedrorestrepo.nightlock.plist`
(`plutil -p` prints it). On a device there's no easy access; add a debug view if needed.

## Privacy

Nothing is sent anywhere unless the user turns on "Help improve Nightlock"; then only the
anonymous events listed in [Apple frameworks › TelemetryDeck](05-apple-frameworks.md#telemetrydeck-the-one-third-party-package)
go to TelemetryDeck. The time zone identifier is read locally to estimate the sun's
position (see [UI](06-ui.md#the-sky)); no location permission is requested. The public
policy is [docs/privacy.md](../privacy.md); update it whenever what's stored changes.

## On the Apple Watch

The Watch app keeps one value in its own App Group (`group.com.pedrorestrepo.nightlock` on the
Watch, a separate container from the iPhone's): `watchState`, a JSON-encoded `WatchState` (see
`Shared/WatchState.swift`). It's replaced on every update from the iPhone. The complications
read it. Nothing else is stored on the Watch.
