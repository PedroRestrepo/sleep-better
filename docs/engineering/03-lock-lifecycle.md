# Lock lifecycle

The heart of the app. All of this lives in `Shared/LockEngine.swift`.

## State

All "what time is it" questions go through `LockEngine.clock()` (the real time in the app, a
fake one in tests; see [Code quality › Tests](08-code-quality.md#tests)).

A lock is described by a few keys in the shared defaults (full list in
[Data and storage](04-data-and-storage.md)):

| Key | Meaning |
|-----|---------|
| `lockedUntil` | When the shield comes off. Locked ⇔ `lockedUntil > now`. |
| `lockStartedAt` | When the current lock began (for streaks and history). |
| `gateOpensAt` | Morning gate only: wake-up time. Between this and `lockedUntil` the lock waits for a tag scan. |
| `focusLock` | The current lock was started by a Focus filter. |
| `lockHistory` | JSON list of `LockRecord`; the last one is open while locked. |

The real block is whatever is in `ManagedSettingsStore(named: .nightlock)`. The keys above
are Nightlock's bookkeeping, and `reconcile()` keeps the two in line.

```mermaid
stateDiagram-v2
  [*] --> Unlocked
  Unlocked --> Locked: lock() / bedtimeStarted() / focusChanged(true)
  Locked --> Locked: lock again → extend (same record)
  Locked --> Unlocked: unlock(via:) — early, no streak
  Locked --> AwaitingScan: now ≥ gateOpensAt (morning gate on)
  AwaitingScan --> Unlocked: tag scan → finishNight(.morningScan)
  AwaitingScan --> Unlocked: safety net at lockedUntil → finishNight()
  Locked --> Unlocked: lockedUntil reached → finishNight()
```

## Starting a lock

All manual paths go through `lock(source:)` → `startLock(from:opensAt:until:source:)`:

1. Guards: something must be selected (`hasSelection`), and Strict mode needs a paired tag
   (`canLockManually`), otherwise there'd be no way to unlock early.
2. End time = `plannedUnlockDate()`: next wake-up time (`atTime`) or now + duration
   (`afterDuration`), but never less than 16 minutes because **DeviceActivity rejects
   intervals under 15 minutes**.
3. Morning gate on (and a tag paired, and `atTime` mode): `gateOpensAt` = wake-up,
   `lockedUntil` = wake-up + `morningGateMinutes`: always 2 h now (a safety net; it used to be
   a setting, removed in D23).
4. Write state, `applyShields()`, open or extend the history record.
5. Register a one-off `DeviceActivitySchedule` named `nightlock.session` from now to the end,
   so the Monitor extension gets `intervalDidEnd` and unlocks even if the app is dead.

Locking while already locked keeps `lockStartedAt` and extends the same history record,
so one night is one record.

Other starters:
- **Nightly schedule** (`applyBedtimeSchedule()`): a repeating `nightlock.bedtime` interval
  from bedtime to wake-up (+ gate). At its start the Monitor calls `bedtimeStarted()`, which
  does the same bookkeeping without registering a new schedule (the repeating interval's end
  is the unlock). If you already locked manually for longer, that's kept. The schedule is
  only re-registered when its "signature" (times + wind-down) changes, so saving unrelated
  settings mid-night can't re-lock a phone you unlocked early.
- **Weekends different** (D25): with that on, the one daily interval is replaced by **seven
  weekly ones**, `nightlock.bedtime.1` … `.7` (one per night, numbered by the weekday the
  night starts, 1 = Sunday), plus `nightlock.winddown.N` when wind-down is on: 15 of the 20
  activities Screen Time allows an app. Each is a `DeviceActivitySchedule` whose start and
  end carry a `weekday`, e.g. Friday night is `weekday 6, 23:30` → `weekday 7, 9:00`.
  The intervals are computed by `SleepSchedule.weeklyIntervals` (pure, tested). The Monitor
  matches any of them with `activity.isBedtime` / `isWindDown`. With the setting off,
  nothing changes: the single daily interval is used exactly as before.

### Which night is it? (`Shared/SleepSchedule.swift`)
All nightly times go through one value, `SleepSchedule` (weekday times, weekend times, the
switch, the schedule and the sleep goal), built by `LockEngine.sleepSchedule` from storage
and by `AppModel.schedule` from what's on screen. A night belongs to the evening it starts
(before noon counts as the previous evening, like `nightKey`). **Friday and Saturday nights**
are weekend nights, so Saturday and Sunday *mornings* use the weekend wake-up time and Sunday
night is a weekday night. It answers `nextWake(after:)` (lock end, "Until 9:00 AM"),
`nextBedtime(after:)` / `bedtimes(after:count:)` (status line, widgets, reminders) and
`dayCycle(at:)` (Lupita's mood). Tests: `SleepScheduleTests`.
- **Focus filter** (`focusChanged(active: true)`): locks until next wake-up. Turning the
  Focus off near wake-up (within 10 min) finishes the night; earlier, it unlocks only in
  Flexible mode. In Strict mode a Focus can't be used as an escape hatch.
- **Shortcuts/Siri** (`App/Intents.swift`): `LockAppsIntent` and `ToggleLockIntent` call
  `lock(source: .shortcut)`. Toggle can also unlock, which is a known escape hatch (README
  says to use Lock Apps in NFC automations).

## Tomorrow only (one-night change)

Like iOS Clock's "Change next alarm" (D32). `SleepSchedule.OneNight` holds one evening plus
either a different wake-up time or "no alarm". `LockEngine.oneNight` stores it under the keys
`oneNightEvening`, `oneNightWake` and `oneNightSkipAlarm`. `night(evening:)` swaps in the changed
wake-up for that evening only, so everything that asks the schedule follows automatically:
manual locks (`plannedUnlockDate`), the morning gate, "Until 9:00 AM", the reminder text and
Lupita's day cycle. "Tomorrow" means the night whose wake-up is next
(`nextNightEvening(after:)`), so after midnight it's still the night you're in.

The weekly Screen Time schedule (`weeklyIntervals`) isn't changed. On a changed night,
`bedtimeStarted()` arms its own one-off `.nightlock` end at the changed time (`armEnd`). An
earlier wake-up lifts the block early. With a later one, the weekly end arrives first and
`scheduledUnlock()` ignores it, because `lockedUntil` is still ahead. **Verify on a device**:
this relies on the Monitor extension being allowed to start monitoring.

Alarm: AlarmKit can't skip one repeat of a weekly alarm. So `WakeAlarmPlan.entries` takes that
morning out of the weekly alarms, and `oneOff` adds a fixed alarm at the changed time, unless the
alarm is skipped. Once that morning has passed, the plan changes back, and the next app open
reschedules. Tests: `OneNightTests`.

## Extending a lock

The locked screen's "+15 min" button adds 15 minutes per tap, as often as you like (D39); the
Watch offers 15 min, 30 min or 1 hour. A lock never ends more than 24 hours from now
(`LockEngine.maxLockAhead`): near the cap the last step shrinks to fit, and at the cap
`canExtend` is false and the button greys out. `LockEngine.extend(by:)` moves `lockedUntil`, and `gateOpensAt` if there is one, by the same
amount. It goes through `startLock`, so it re-arms the Screen Time end and updates the
running History record's planned end. It stays the same lock: `lockStartedAt` doesn't change,
and the streak counts the night once. The pure part, `extendedTimes(by:)`, is tested in
`ExtendTests` (including the cap). Analytics: `Lock.extended` (minutes). After each extend,
`LiveActivityController.sync` moves the Live Activity's end too (before D39 it kept the old
time until the next app launch).

## Ending a lock

| Path | Function | Streak? | History ending |
|------|----------|---------|----------------|
| Timer runs out; Monitor gets `intervalDidEnd` | `scheduledUnlock()` → `finishNight()` | yes, if ≥ 3 h | `finished` |
| App opens after the end and the Monitor missed it | `reconcile()` → `finishNight()` | yes, if ≥ 3 h | `finished` |
| Morning gate: tag scanned after wake-up | `finishNight(.morningScan)` | yes, if ≥ 3 h | `morningScan` |
| Morning gate: held, if "Hold to unlock in the morning" is on | `finishMorningByHolding()` | yes, if ≥ 3 h | `finished` |
| Early, scanning the paired tag | `unlock(via: .tag)` | no | `tag` |
| Early, holding the button (Flexible only) | `unlock(via: .hold)` | no | `hold` |
| Focus turned off early (Flexible only) | `unlock(via: .focus)` | no | `focus` |
| Toggle Lock shortcut | `unlock(via: .shortcut)` | no | `shortcut` |
| Emergency, Strict mode with a tag, no tag at hand (3 a month) | `emergencyUnlock()` | no | `emergency` |

**With the app open**, nothing else re-checks the lock when its time comes: the Monitor ends it
in the background, but the screen doesn't know about it. `LockEngine.nextStateChange` is the
next moment the screen should change by itself, either the morning gate opening or the lock
ending. `AppModel.scheduleNextRefresh()` sleeps until then and calls `refresh()`, which runs
`reconcile()`. Before this, the locked screen stayed at 0:00 until the app was reopened.

`scheduledUnlock()` ignores an end event if `lockedUntil` is still more than a minute away:
that happens when you re-lock with a later time and the old schedule's end still fires.

`finishNight` measures from `lockStartedAt` to `min(lockedUntil, now)`. Using `min` matters:
if the app opens at noon to reconcile a lock that ended at 7:00, the record ends at 7:00.

In the morning-gate window, only the tag ends the lock by default: the morning screen shows
just "Scan tag to start the day". The setting **Hold to unlock in the morning**
(`morningHoldUnlock`, off by default) adds a hold button there as a backup;
`finishMorningByHolding()` checks the setting, so no other path can skip the tag. Holding
counts like a scan (ending `finished`), since it's already past wake-up time.

**Emergency unlock** (D28). In Strict mode with a paired tag, a lost or unreachable tag would
otherwise leave apps locked until the timer, or until the scan in the morning. The locked and
morning screens show "Can't reach your tag?", which opens a confirmation dialog.
`emergencyUnlock()` ends the lock as an early unlock: it never counts as a night, even in the
morning, so the streak ends. `emergencyUnlocksLeft` is 3 minus the `emergency` endings in History
this calendar month. It's computed from History rather than kept as a counter, so it can't drift.
History keeps 600 records, which is far more than a month. The link isn't shown without a tag
(the lock already ends on its own), in Flexible mode (hold works), or on the morning screen when
"Hold to unlock in the morning" is on. Tests: `EmergencyUnlockTests`.

## Streaks

- A **night** counts when a lock of at least `minimumNight` (3 h) runs to its end.
- Nights are keyed by the evening they start (`nightKey`): times before noon belong to the
  previous date, so a lock from 11 PM to 7 AM is one night, keyed by the 11 PM date.
- Counted keys go into `completedNights` (a set of `yyyy-MM-dd` strings).
  `currentStreak`, `bestStreak` and `lastSevenNights` are all derived from that set.
- Early unlocks never count. That's the whole incentive.

## History

Every lock, even 15-minute ones, becomes a `LockRecord` (`id, start, plannedEnd, end?,
source, ending?, countedNight`). Bookkeeping:

- `openRecord` closes any record still open (an end event that got lost) as `finished` at
  `min(plannedEnd, newStart)`, then appends a new open one.
- `extendRecord` moves the open record's `plannedEnd`.
- `closeRecord` fills in `end`, `ending`, `countedNight`. If no record is open but a lock
  was running (it began before history existed), it writes one with `source: .unknown`.
- Capped at 600 records (`historyLimit`), about a year of nights plus short locks.

## Wind-down

Optional: a second store (`ManagedSettingsStore(named: .windDown)`) and a repeating
`nightlock.winddown` interval that starts N minutes before bedtime and blocks a shorter list
of apps. Separate stores let the two blocks overlap and clear independently. With weekends
different there's one per night (`nightlock.winddown.N`), starting N minutes before that
night's lock time.

## Known edge cases

- **Time zone or clock changes** mid-lock: stored dates are absolute, so a lock ends at the
  same instant; wake-up for the *next* lock uses the new zone.
- **Revoking Screen Time access** in iOS Settings removes all shields. That's an Apple rule;
  Nightlock is a speed bump, not a jail.
- **Monitor not woken** (rare, after reboot or low memory): `reconcile()` on next app open
  repairs state and history. The shield itself is removed by iOS at the interval end anyway.
