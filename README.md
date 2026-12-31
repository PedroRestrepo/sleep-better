# Nightlock 🌙

A tiny, subscription-free iOS app that blocks chosen apps at bedtime with a tap of an NFC sticker, and unlocks them automatically in the morning.

## How it works

- **Pick apps** with Apple's Screen Time picker (apps, whole categories, or websites).
- **Tap the tag → locked.** Blocked apps show the system "Restricted" screen.
- **Auto unlock** at a wake-up time (e.g. 7:00 AM) or after a duration. A background
  DeviceActivity extension clears the block, so it works even if the app was never opened.
- **Unlock early** only by scanning the same tag (the app checks the sticker's UID).
- **Live Activity countdown** on the Lock Screen and in the Dynamic Island while locked.
- **Bedtime schedule**: optionally lock every night at a set time, even without tapping the tag.
- **Custom block screen**: blocked apps show a Nightlock "It's bedtime" screen with the wake-up time.

Built natively (SwiftUI + FamilyControls / ManagedSettings / DeviceActivity + Core NFC + App Intents).
Expo isn't used because Screen Time blocking needs a native app extension.

## Requirements

- Mac with Xcode 15+, iPhone on iOS 17+ (iPhone 7 or newer for NFC)
- **A paid Apple Developer account ($99/yr).** The Family Controls entitlement doesn't work with a free personal team.
- Any NFC stickers (NTAG213/215/216 are ideal). Nothing has to be written to them.

## Setup

1. `brew install xcodegen && xcodegen generate` (only needed if you change `project.yml`; the generated project is committed).
2. Open `Nightlock.xcodeproj`.
3. In **Build Settings** of the project (or in `project.yml`), set:
   - `DEVELOPMENT_TEAM` to your team ID
   - `BUNDLE_PREFIX` to something unique to you (default `com.pedrorestrepo`)
4. Select each target (Nightlock, NightlockMonitor) → Signing & Capabilities and let Xcode register the
   App Group (`group.<BUNDLE_PREFIX>.nightlock`), Family Controls and NFC capabilities.
5. Plug in the iPhone, pick it as the destination, Run. Repeat on any other phone (each phone has its own
   apps, tag and schedule).

> Development builds with the Family Controls (Development) entitlement install straight from Xcode to your
> registered devices. To use TestFlight instead, request the **Family Controls (Distribution)**
> entitlement from Apple for both bundle IDs: <https://developer.apple.com/contact/request/family-controls-distribution>

## TestFlight (install without Xcode)

1. **Request Family Controls (Distribution)** (one-time, Apple reviews it, usually days to a few weeks):
   <https://developer.apple.com/contact/request/family-controls-distribution>. The request is for your whole
   developer team, so one approval covers the app and its extensions. Until it's approved,
   `scripts/testflight.sh --no-upload` fails with "Provisioning profile … doesn't include the
   com.apple.developer.family-controls entitlement".
2. **Create the app** in [App Store Connect](https://appstoreconnect.apple.com) → Apps → **+** → New App:
   iOS, bundle ID `com.pedrorestrepo.nightlock`, any unique name (e.g. "Nightlock Lupita"), SKU `nightlock`.
   It's never released publicly; TestFlight only.
3. **Upload a build:** `scripts/testflight.sh`. It archives, signs and uploads. Bump `CURRENT_PROJECT_VERSION` in `project.yml` first.
   Builds show up under TestFlight after ~10–30 minutes of processing.
4. **Add testers** (internal testing, no Apple review):
   - Users and Access → **+** → invite the tester's Apple ID email (role: *Customer Support* is enough).
   - TestFlight → Internal Testing → **+** group → add yourselves → enable the build.
   - On the phone: install **TestFlight** from the App Store, accept the invite, tap Install.

TestFlight builds expire after 90 days: run `scripts/testflight.sh` again to refresh.

## Daily use

1. First launch: tap **Continue**, then allow Screen Time access (Face ID confirms).
2. **Apps to block**: pick them.
3. **Auto unlock**: "At a time" → 7:00 AM, or "After" → 8 h.
4. **Pair NFC tag**: hold the phone near the sticker.
5. At bedtime: **Go to sleep** (one tap). The sticker is for unlocking early and for the morning.

### Tap the sticker to lock

Pairing writes a Nightlock link onto the sticker. With Nightlock closed, touch the phone to
the sticker and tap **Open in Nightlock**: the lock starts. For a desk, **Settings › NFC tag ›
Write focus sticker** makes one that locks for a set time (e.g. 2 hours).

### Lock by tapping the tag, without opening the app at all

Shortcuts app → **Automation** → **+** → **NFC** → Scan the sticker → **Run Immediately** →
add the action **Nightlock › Toggle Lock** (or **Lock Apps** if you only want the tag to lock).

Now tapping the sticker with an unlocked phone locks it instantly.

## Notes and limits

- iOS enforces a 15-minute minimum lock.
- Screen Time access can always be revoked in Settings → Screen Time, so this is a speed bump, not a jail. That's an Apple rule.
- Don't block Phone or Messages if you need them for emergencies (calls still come in regardless).
- NFC and Screen Time don't work in the Simulator; test on a real device.
- With **Toggle Lock** in a Shortcut, anyone can unlock early by running the shortcut manually. Use **Lock Apps** in the automation
  if you want unlocking to *only* happen with the in-app tag scan or the morning timer.

## How it's built

Engineering docs (architecture, lock lifecycle, storage, Apple frameworks, UI, build and
release, decisions, changelog) are in [docs/engineering](docs/engineering/README.md).

## Project layout

```
App/        SwiftUI app, NFC scanner, Shortcuts intents
Shared/     LockEngine: shared state (App Group), shielding, scheduling; DayCycle/Sky
Monitor/    DeviceActivityMonitor extension: unlocks at the scheduled time
ShieldConfig/ Custom block screen shown on blocked apps
Widget/     Live Activity (Lock Screen + Dynamic Island countdown)
LiveActivity/ ActivityKit attributes shared by app and widget
Design/     App icon SVG; mascot generator (Design/mascot/generate.py)
docs/       App Store pages; docs/engineering for how it's built
project.yml XcodeGen spec
```
