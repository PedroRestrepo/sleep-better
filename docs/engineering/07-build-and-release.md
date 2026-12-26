# Build and release

## Project generation

`project.yml` is the source of truth for targets, sources, Info.plist keys, entitlements and
build settings. The `.xcodeproj` is generated **and committed** (so Xcode opens without
XcodeGen installed).

```bash
brew install xcodegen
xcodegen generate     # after adding/removing files or editing project.yml
```

Adding a Swift file to an existing folder still needs `xcodegen generate`, since the
`.pbxproj` lists every file.

Key settings: `BUNDLE_PREFIX` (`com.pedrorestrepo`), `DEVELOPMENT_TEAM` (`54M26SQ86D`),
`APP_GROUP`, `MARKETING_VERSION` (user-facing, e.g. `1.1`), `CURRENT_PROJECT_VERSION`
(build number; must increase for every upload). Deployment target iOS 17.

## Building from the command line

Compile for a device without signing (fast check that everything builds):
```bash
xcodebuild -project Nightlock.xcodeproj -scheme Nightlock -destination 'generic/platform=iOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build
```

`build/` is git-ignored.

## Simulator

```bash
xcrun simctl list devices available | grep iPhone
```

```bash
xcodebuild -project Nightlock.xcodeproj -scheme Nightlock -destination "id=<UDID>" -derivedDataPath build/sim build
```

```bash
xcrun simctl install <UDID> build/sim/Build/Products/Debug-iphonesimulator/Nightlock.app
```

```bash
SIMCTL_CHILD_NIGHTLOCK_DEMO=home SIMCTL_CHILD_NIGHTLOCK_TIME=23:50 xcrun simctl launch <UDID> com.pedrorestrepo.nightlock
```

`SIMCTL_CHILD_` passes the variable into the app's environment. Screenshot with
`xcrun simctl io <UDID> screenshot out.png`. See [UI › Demo mode](06-ui.md#demo-mode).

### Apple Watch simulator

The Watch app has its own scheme. Needs the watchOS simulator runtime (one-time download:
`xcodebuild -downloadPlatform watchOS`).

```bash
xcodebuild -project Nightlock.xcodeproj -scheme NightlockWatch -destination "id=<WATCH_UDID>" -derivedDataPath build/watch build
```

```bash
xcrun simctl install <WATCH_UDID> build/watch/Build/Products/Debug-watchsimulator/NightlockWatch.app
```

```bash
SIMCTL_CHILD_NIGHTLOCK_DEMO=locked xcrun simctl launch <WATCH_UDID> com.pedrorestrepo.nightlock.watchkitapp
```

Demo screens: `locked`, `home`, `morning` (fake `WatchState`, Debug builds only). Buttons can't
reach an iPhone in the simulator.

## Running on a device

Open the project in Xcode, pick the iPhone, Run. Signing is automatic for team
`54M26SQ86D`. Each bundle ID (four on iPhone, two on the Watch) needs the App Group, and the app/monitor/shield need
Family Controls; Xcode registers them on first run. Wi-Fi debugging works after one USB run.

The Watch app is embedded in the iPhone app ("Embed Watch Content"), so installing the iPhone
app also offers it to the paired Watch. If it doesn't appear, open the iPhone's Watch app ›
General › scroll to Available Apps › Nightlock › Install.

## Verifying changes

```bash
scripts/check.sh
```

Formatting, lint, unit tests on a simulator, and a device build. Details in
[Code quality](08-code-quality.md). Beyond that:
- UI changes: demo-mode screenshots at several `NIGHTLOCK_TIME`s.
- Things only a real phone can check: shields, schedules firing, NFC, Live Activity, Focus.

## TestFlight and App Store

```bash
scripts/testflight.sh             # archive, sign, upload to App Store Connect
scripts/testflight.sh --no-upload # archive + export .ipa only (checks signing)
```

The script archives Release with `-allowProvisioningUpdates` and exports with
`scripts/ExportOptions.plist` (method App Store Connect, destination upload). Bump
`CURRENT_PROJECT_VERSION` in `project.yml` (and regenerate) before each upload.

App Store Connect checks the purpose strings in `Info.plist` (set under `info.properties`
in `project.yml`). With the HealthKit entitlement it requires `NSHealthUpdateUsageDescription`
too, even though Nightlock only reads; build 4's first upload was rejected for that.

Each upload **tags the commit** it was built from, e.g. `v1.1-build4`, and pushes the tag,
so a TestFlight build can always be traced to its code (`git show v1.1-build4`,
`git diff v1.1-build4..main`). Before archiving, the script stops if there are uncommitted
changes (the tag would point at different code) or if that tag already exists (you forgot
to bump the build number; App Store Connect would reject it anyway). `--no-upload` doesn't
tag. Builds 1–3 were uploaded before this and have no tags.

Status (Dec 22, 2026):
- 1.0 (build 3) was submitted for App Store review.
- 1.1 (build 4: Health insights and later features) is built but **not uploaded**; the owner
  is testing on device first. Don't upload until asked.

App Store screenshots: launch each demo screen, screenshot it, and frame it with
`Design/app-store/frame.py` (raw captures in `Design/app-store/raw`, framed output next to them).

App Store listing text and URLs are in [docs/app-store.md](../app-store.md); the privacy and
support pages it links to are [privacy.md](../privacy.md) and [support.md](../support.md).
