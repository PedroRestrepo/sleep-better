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

## Running on a device

Open the project in Xcode, pick the iPhone, Run. Signing is automatic for team
`54M26SQ86D`. Each of the four bundle IDs needs the App Group, and the app/monitor/shield need
Family Controls; Xcode registers them on first run. Wi-Fi debugging works after one USB run.

## Verifying changes

There's no test target yet. What's been done so far:
- Build for device and simulator with no warnings after every change.
- Logic changes (history, lock lifecycle) checked with a temporary self-test calling the real
  `LockEngine` in the simulator, removed before committing.
- UI changes checked with demo-mode screenshots at several `NIGHTLOCK_TIME`s.
- Things only a real phone can check: shields, schedules firing, NFC, Live Activity, Focus.

Adding a unit test target for `LockEngine` (with an injectable defaults suite and clock) and
`DayCycle`/`Sky` is the most valuable next step for safety.

## TestFlight and App Store

```bash
scripts/testflight.sh             # archive, sign, upload to App Store Connect
scripts/testflight.sh --no-upload # archive + export .ipa only (checks signing)
```

The script archives Release with `-allowProvisioningUpdates` and exports with
`scripts/ExportOptions.plist` (method App Store Connect, destination upload). Bump
`CURRENT_PROJECT_VERSION` in `project.yml` (and regenerate) before each upload.

Status (Dec 22, 2026):
- 1.0 (build 3) was submitted for App Store review.
- 1.1 (build 4: Health insights and later features) is built but **not uploaded**; the owner
  is testing on device first. Don't upload until asked.

App Store screenshots: launch each demo screen, screenshot it, and frame it with
`Design/app-store/frame.py` (raw captures in `Design/app-store/raw`, framed output next to them).

App Store listing text and URLs are in [docs/app-store.md](../app-store.md); the privacy and
support pages it links to are [privacy.md](../privacy.md) and [support.md](../support.md).
