# Nightlock Privacy Policy

_Last updated: December 22, 2026 (added Apple Health sleep insights)_

Nightlock is a bedtime app blocker. It is built to work entirely on your iPhone.

## The short version

**Nightlock does not collect, store, sell or share any personal data.** There are no accounts, no analytics,
no ads, no tracking and no servers. Nothing you do in Nightlock leaves your device.

## What stays on your device

To work, Nightlock keeps a few settings on your iPhone, in storage only Nightlock and its own extensions can read:

- **The apps, categories and websites you choose to block.** These come from Apple's Screen Time picker as
  opaque tokens. Nightlock cannot see which apps they are, and can't read your app usage.
- **Your lock settings:** wake-up time, lock length, bedtime schedule, Strict/Flexible mode, and the
  "can't delete apps while locked" option.
- **The ID of the NFC tag you pair** (a short hardware serial number), so only that tag can unlock early.
  Nightlock doesn't write anything to your tag.
- **Your streak:** the dates of nights you completed. Only dates are stored.
- **Your lock history:** when each lock started and ended, what started it (button, tag, bedtime, Focus or
  Shortcut) and how it ended. It never includes which apps were blocked.
- **Your morning check-ins:** the 1–5 "How'd you sleep?" answers, by date.

## Apple Health (optional)

If you turn on **Sleep insights**, Nightlock asks to **read** your sleep data (Sleep Analysis) from Apple Health.
It uses it only to show, on your iPhone, how your sleep on guarded nights compares with other nights.

- Nightlock only reads sleep data. It never writes to Apple Health.
- Health data is never uploaded, shared, sold, used for advertising, or stored outside Apple Health.
- You can turn this off in Nightlock's Settings, and remove access in Settings › Health › Data Access & Devices.

Deleting Nightlock deletes all of this.

## Apple frameworks Nightlock uses

- **Screen Time (Family Controls, Managed Settings, Device Activity)** to block the apps you choose and unlock
  them on schedule. Apple handles this on-device; Nightlock receives no usage information.
- **Core NFC** to read your tag's ID when you scan it.
- **HealthKit** (only if you turn on Sleep insights) to read your sleep, as described above.
- **Live Activities** to show the countdown on your Lock Screen.
- **App Intents** so you can lock from the Shortcuts app.

## Children

Nightlock doesn't collect data from anyone, including children.

## Changes

If this policy ever changes, the new version will be posted here with a new date.

## Contact

Questions? Open an issue at <https://github.com/PedroRestrepo/sleep-better/issues>.
