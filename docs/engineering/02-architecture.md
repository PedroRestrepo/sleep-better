# Architecture

## Four processes, one shared brain (plus the Watch)

Screen Time blocking can't be done by an app alone: iOS only lets specific **extensions**
react to schedules and draw block screens. So Nightlock is four iPhone binaries, plus two on
the Apple Watch:

| Target | Kind | Runs when | Job | Code |
|--------|------|-----------|-----|------|
| `Nightlock` | App | You open it, or a Shortcut/Focus intent runs | UI, NFC, settings, starting locks | `App/`, `Shared/`, `LiveActivity/` |
| `NightlockMonitor` | DeviceActivity monitor extension | iOS wakes it at the start/end of a scheduled interval | Apply shields at bedtime, remove them in the morning | `Monitor/`, `Shared/` |
| `NightlockShield` | Shield configuration extension | Someone opens a blocked app | Return the text/icon/colours of the block screen | `ShieldConfig/`, `Shared/` |
| `NightlockWidget` | Widget extension | iOS renders the Live Activity and widget timelines | Lock Screen + Dynamic Island + Apple Watch countdown; Lock Screen and Home Screen widgets (reads the App Group). Needs iOS 18 (D31) | `Widget/`, `LiveActivity/`, `Shared/` |

| `NightlockWatch` | watchOS app (embedded in the iPhone app) | You open it on the Watch | Shows the lock, "Go to sleep now", Extend (D33) | `Watch/`, `Shared/WatchState.swift`, `Shared/LockStatus.swift` |
| `NightlockWatchWidget` | watchOS widget extension | watchOS renders complications and the Smart Stack | Watch face complications, Smart Stack card | `WatchWidget/`, same two `Shared/` files |

`Shared/` is compiled into the app **and** into the Monitor and Shield extensions (see
`sources:` in `project.yml`). It's source sharing, not a library.

```mermaid
flowchart LR
  subgraph Phone
    App["Nightlock app<br/>(SwiftUI, NFC, intents)"]
    Mon["Monitor extension"]
    Shield["Shield extension"]
    Wid["Widget extension<br/>(Live Activity)"]
    AG[("App Group UserDefaults<br/>group.com.pedrorestrepo.nightlock")]
    MS[["ManagedSettingsStore<br/>(the actual blocking)"]]
    DA[["DeviceActivityCenter<br/>(schedules)"]]
  end
  App -- "LockEngine read/write" --> AG
  Mon -- "LockEngine read/write" --> AG
  Shield -- "LockEngine read" --> AG
  App -- "shield apps" --> MS
  Mon -- "shield / clear" --> MS
  App -- "register schedules" --> DA
  DA -- "intervalDidStart / End" --> Mon
  MS -- "blocked app opened" --> Shield
  App -- "ActivityKit start/end" --> Wid
```

### The Apple Watch side

The Watch has no Screen Time and can't read the iPhone's App Group (that's a file on the
iPhone). So it never touches `LockEngine`. Instead:

1. `App/WatchSync.swift` (iPhone) builds a `WatchState` snapshot (lock end, morning gate, next
   bedtime and when it ends, streak, "can lock") and sends it with WatchConnectivity's
   *application context*. iOS keeps only the latest one and delivers it when it can. It's sent
   from `AppModel.syncLockState()`/`loadStreak()`, so after every refresh; unchanged state isn't
   re-sent. With a complication on the face it also uses `transferCurrentComplicationUserInfo`,
   which wakes the Watch to redraw (about 50 a day allowed).
2. `Watch/WatchStore.swift` (Watch) keeps it in memory for the screen and saves it in the
   Watch's own App Group for the complications.
3. Buttons on the Watch send a `WatchAction` (`lock` or `extend(minutes:)`) with `sendMessage`.
   iOS wakes the iPhone app in the background; `WatchSync.run` locks or extends through
   `LockEngine`, and the reply carries the new state.

The nightly bedtime lock starts in the Monitor extension, when the iPhone app isn't running,
so nothing is sent then. `WatchState.status(at:)` predicts it instead: a scheduled bedtime that
has come is shown as a lock until that night's wake-up.

```mermaid
flowchart LR
  subgraph iPhone
    Eng["LockEngine"] --> Sync["WatchSync"]
  end
  subgraph Watch
    Store["WatchStore"] --> Screen["WatchHome"]
    Store --> AG2[("Watch App Group")] --> Comp["Complications"]
  end
  Sync -- "WatchState (application context)" --> Store
  Screen -- "WatchAction (sendMessage)" --> Sync
```

## LockEngine: stateless façade over shared state

`Shared/LockEngine.swift` is the core. Design points:

- **No in-memory state.** Every property is a computed get/set over the App Group
  `UserDefaults`. Any process can construct `LockEngine.shared`, and the extension that
  wakes at 7:00 AM sees exactly what the app wrote at 11:00 PM. This was the main reason
  for the design: processes come and go, and the defaults are the single source of truth.
- **It owns the side effects:** `ManagedSettingsStore` (shields), `DeviceActivityCenter`
  (schedules), history records, and streak keys. Views never touch Apple's Screen Time
  APIs directly.
- **Entry points per caller:**
  - App/intents: `lock(source:)`, `unlock(via:)`, `finishNight(_:)`, `reconcile()`,
    `applyBedtimeSchedule()`, `focusChanged(active:)`.
  - Monitor: `bedtimeStarted()`, `scheduledUnlock()`, `windDownStarted()/Ended()`,
    `applyShields()`.
  - Shield: read-only (`awaitingMorningScan`, `countdownEnd`, `dayCycle()`, streak).

The `UserDefaults` suite is found via the Info.plist key `AppGroupID`, which each target sets
to `$(APP_GROUP)`. If it were missing, `LockEngine` would silently fall back to
`.standard` defaults and the extensions would stop seeing the app's state, so keep the key on
every target that compiles `Shared/`.

## AppModel: the UI's view of the engine

`App/NightlockApp.swift` defines `AppModel`, an `ObservableObject` with `@Published` copies
of the settings and lock state. Flow:

1. On launch and whenever the app becomes active, `refresh()` reloads from the engine and
   calls `engine.reconcile()` (catch-up if the monitor missed an event).
2. Settings screens edit the published copies; `saveSettings()` writes them back to the
   engine and re-registers schedules.
3. Actions (`lockFromButton`, `unlockWithTag`, `unlockByHolding`, `pairTag`) call `NFCScanner`
   and the engine, then start/stop the Live Activity.

The model is a cache, the engine is the truth. That's why the extensions can change state
behind the app's back without corrupting anything: the next `refresh()` picks it up.

## Who triggers a lock

```mermaid
flowchart TD
  Tag["Tap tag in app"] --> L["LockEngine.lock(source: .tag)"]
  Btn["'Lock now' (Flexible)"] --> L2["lock(source: .app)"]
  SC["Shortcut / Siri / NFC automation"] --> L3["lock(source: .shortcut)"]
  Focus["Sleep Focus turns on"] --> F["focusChanged(active: true)"]
  Sched["Nightly schedule start"] --> B["Monitor → bedtimeStarted()"]
  L & L2 & L3 & F --> S["startLock(): write state, shield, schedule unlock, open history record"]
  B --> S2["write state, shield, open history record"]
```

Details of every transition are in [Lock lifecycle](03-lock-lifecycle.md).

## No backend, by design

There is no server or account. The only network traffic is the optional, off-by-default
"Help improve Nightlock" analytics (`App/Analytics.swift` → TelemetryDeck, see D20). Consequences:
- Nothing to keep running or pay for, which is what makes "no subscription" sustainable.
- Privacy policy is simple: data stays on the phone unless the user opts in to anonymous
  usage events ([privacy.md](../privacy.md)).
- No sync between phones; each phone has its own tag, apps and history. A "couple streak"
  (two phones sharing one streak) was considered and dropped as not needed; it would also
  have been the first feature to require some kind of sharing between phones.
