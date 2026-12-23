# Swift and iOS primer

Only what this codebase actually uses, with pointers to where. If you know TypeScript,
Kotlin, C# or Rust, most of Swift will feel familiar; the iOS platform rules are the
bigger surprise.

## Language

### Value types vs reference types
- `struct` and `enum` are **value types**: copied on assignment, like a TS object you always
  spread. Most model types here are structs (`LockRecord`, `DayCycle`, `Sky`, `SleepReport`).
- `class` is a **reference type**. Used where identity matters or a framework demands it:
  `LockEngine` (a singleton), `AppModel` (observable state), `NFCScanner` (a delegate),
  `NightlockMonitor` (subclass of an Apple class).

### Optionals
`Date?` means "Date or nil", enforced by the compiler (like `Date | null` with strict null
checks). Ways to unwrap you'll see:
```swift
if let until = lockedUntil { … }          // bind if non-nil
guard let tag = tags.first else { return } // early exit; `tag` is non-nil afterwards
let x = defaults.object(forKey: k) as? Int ?? 60   // cast-or-nil, then default
```

### Enums
Swift enums are closer to Rust's than to C's: they can have raw values (`String`) and
methods, and `switch` must be exhaustive. `LockRecord.Source`, `UnlockMode`,
`DayCycle.Phase` are examples. `String` raw values make them easy to persist.

### Extensions
`extension LockEngine { … }` adds methods/computed properties to a type from another file
(or another module's type, e.g. `extension DeviceActivityName`). It's how `LockEngine.swift`
groups streak and history code, and how `DayCycle.swift` adds `LockEngine.dayCycle(at:)`.
No new stored properties allowed in extensions.

### Computed properties
`var isLocked: Bool { … }` runs code on every read. `LockEngine` uses get/set computed
properties that read and write `UserDefaults` directly, so the engine itself holds no state
in memory (important: four processes share it, see [Architecture](02-architecture.md)).

### Codable
`Codable` = auto-generated JSON (de)serialization, like `serde` derive. `LockRecord` and
Apple's `FamilyActivitySelection` are encoded with `JSONEncoder` and stored as `Data`.

### Errors
`throws` / `try` / `do { } catch { }`. Errors are values conforming to `Error`;
`LocalizedError` adds a user-facing `errorDescription` (see `LockEngine.LockError`).
`try?` turns an error into `nil`.

### async/await and continuations
Swift has structured concurrency like JS async/await. Old callback/delegate APIs are bridged
with a **continuation**: `NFCScanner.scan` creates one, Core NFC calls the delegate later,
and the delegate resumes it. Same idea as wrapping a callback API in `new Promise`.

### `@MainActor`
Marks code that must run on the UI thread. `AppModel` is `@MainActor` so all its published
state changes happen there.

### Conditional compilation
`#if DEBUG … #endif` code is stripped from release builds. All demo/screenshot helpers live
inside it.

### Access control
`private` (this declaration/file), `fileprivate`, `internal` (the default: whole target),
`public`. Because each target compiles `Shared/` separately, `internal` is enough.

## SwiftUI

Declarative UI, conceptually close to React:

| React | SwiftUI |
|-------|---------|
| Component | `struct Foo: View` with a `var body: some View` |
| `useState` | `@State private var x` |
| Context provider / consumer | `.environmentObject(model)` / `@EnvironmentObject var model` |
| External store (MobX/Redux) | `class AppModel: ObservableObject` with `@Published` properties |
| `useMemo`/owned store | `@StateObject` (the view owns and keeps the object alive) |
| Props | plain `let` properties on the view struct |
| Controlled input | `@Binding` / `$model.someValue` |
| Router | `NavigationStack`, `.navigationDestination`, `.sheet` |

Things that differ:
- **Modifiers** (`.padding()`, `.background {…}`) wrap views; order matters, like nested HOCs.
- `some View` is an opaque return type: "some concrete View, the compiler knows which".
- `Form` / `Section` give the grouped iOS Settings look for free (the home screen is a `Form`).
- `GeometryReader` gives you the size/position of a container (used for the scrolling hero).
- `TimelineView(.periodic(…))` re-renders on a timer (the sky refreshes every minute).
- `Canvas` is an immediate-mode drawing surface, like HTML canvas, used for the sky.

## iOS platform concepts

- **App sandbox.** Every app and extension gets its own container; nothing is shared unless
  you opt in. Nightlock opts in with an **App Group** (a shared container + shared
  `UserDefaults` suite).
- **App extensions.** Separate small binaries bundled inside the app, run by iOS in their own
  process when iOS decides (a schedule fires, a blocked app opens, a widget renders). They
  have tight memory limits and short lifetimes. Nightlock has three.
- **Entitlements.** Signed capabilities (Family Controls, NFC, HealthKit, App Groups). Declared
  in `project.yml` → generated `.entitlements` files. Some need Apple's approval (Family
  Controls Distribution did).
- **Info.plist.** Per-target metadata: permission prompt strings, extension type, and our own
  `AppGroupID` key that `LockEngine` reads to find the shared defaults.
- **Bundle IDs.** `com.pedrorestrepo.nightlock` plus `.monitor`, `.shield`, `.widget`.
- **Scene phase.** SwiftUI tells you when the app becomes active; `NightlockApp` calls
  `model.refresh()` then, which reconciles state the extensions may have changed.

## Tooling

- **Xcode** is the IDE and toolchain; `xcodebuild` is its CLI.
- **XcodeGen** generates `Nightlock.xcodeproj` from `project.yml`, so project config is
  reviewable YAML instead of a giant `.pbxproj`. Run `xcodegen generate` after adding files.
- **Swift Package Manager** exists but isn't used: there are no third-party dependencies.
- **Simulator** runs the app on the Mac, but Screen Time and NFC don't work there, hence
  the demo mode ([UI](06-ui.md#demo-mode)).
