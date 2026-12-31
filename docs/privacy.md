# Nightlock Privacy Policy

_Last updated: December 31, 2026 (sticker links and focus stickers; Apple Watch app; remembering that Screen Time access was allowed)_

Nightlock is a bedtime app blocker. It is built to work entirely on your iPhone.

## The short version

**Nightlock does not collect, store, sell or share any personal data.** There are no accounts, no ads, no
tracking and no servers of our own. Everything you do in Nightlock stays on your device, unless you turn on
**Help improve Nightlock** (off by default), which sends anonymous usage events as described below.

## What stays on your device

To work, Nightlock keeps a few settings on your iPhone, in storage only Nightlock and its own extensions can read:

- **The apps, categories and websites you choose to block.** These come from Apple's Screen Time picker as
  opaque tokens. Nightlock cannot see which apps they are, and can't read your app usage.
- **Your lock settings:** wake-up time (and weekend wake-up time, or a one-off change for tomorrow, if you set one), lock length, bedtime schedule, Strict/Flexible mode, and the
  "can't delete apps while locked" option.
- **The ID of the NFC tag you pair** (a short hardware serial number), so only that tag can unlock early.
  When you pair a sticker (or write a focus sticker), Nightlock replaces whatever was on it with
  a Nightlock link, `https://pedrorestrepo.github.io/nightlock/tag?…`, that says only what
  the sticker does ("bedtime" or "lock for 2 hours"). Nothing about you is written to it. Tapping
  it opens Nightlock; the link is never sent anywhere. Without the app installed, it opens a
  plain page on GitHub Pages explaining the sticker (GitHub may log that visit like any
  website).
- **Whether you allowed Screen Time access** (yes/no), so the app opens straight to your home screen.
- **Your streak:** the dates of nights you completed. Only dates are stored.
- **Your lock history:** when each lock started and ended, what started it (button, tag, bedtime, Focus,
  Shortcut, notification or Apple Watch) and how it ended. It never includes which apps were blocked.
- **Your morning check-ins:** the 1–5 "How'd you sleep?" answers, by date.
- **On your Apple Watch** (if you install the Watch app): a small copy of the lock state, sent
  from your iPhone straight to your Watch by Apple's iPhone–Watch connection. It holds when apps
  lock and unlock, your streak count, and whether you can lock from the Watch. Nothing else.

## Apple Health (optional)

If you turn on **Sleep insights**, Nightlock asks to **read** your sleep data (Sleep Analysis) from Apple Health.
It uses it only to show, on your iPhone, how your sleep on guarded nights compares with other nights.

- Nightlock only reads sleep data. It never writes to Apple Health.
- Health data is never uploaded, shared, sold, used for advertising, or stored outside Apple Health.
- You can turn this off in Nightlock's Settings, and remove access in Settings › Health › Data Access & Devices.

## Help improve Nightlock (optional, off by default)

If you turn on **Settings › Health & privacy › Help improve Nightlock**, Nightlock sends anonymous usage events to
[TelemetryDeck](https://telemetrydeck.com), a privacy-focused analytics service, so we can see which features
are used and where people get stuck.

What is sent:
- **Events:** that a lock started (and whether by tag, button, Shortcut or Focus), that a lock was unlocked
  early (and how), that a morning lock was finished (tag or hold), once a day which features are turned on
  (for example Strict or Flexible mode, bedtime schedule on or off), and when you change one of those settings
  (which setting and its new value, like "Flexible mode" or "8 hr sleep goal"). Never the times you pick.
- **Added automatically by TelemetryDeck:** app version, device model, iOS version, language and region,
  time zone, day and hour, screen size and accessibility settings, and an anonymous identifier that is
  hashed on your iPhone before it's sent, so it can't be turned back into a device ID.

What is never sent: which apps you block, your tag's ID, your lock history, your check-in answers, your
Apple Health data, your name, email or anything you type.

Turning the setting off stops sending immediately and discards anything not yet sent. Data that was already
sent is anonymous, so it can't be connected back to you. See
[TelemetryDeck's privacy policy](https://telemetrydeck.com/privacy/) for how they handle it.

Deleting Nightlock deletes everything stored on your device.

## Apple frameworks Nightlock uses

- **Screen Time (Family Controls, Managed Settings, Device Activity)** to block the apps you choose and unlock
  them on schedule. Apple handles this on-device; Nightlock receives no usage information.
- **Core NFC** to read your tag's ID when you scan it.
- **HealthKit** (only if you turn on Sleep insights) to read your sleep, as described above.
- **Live Activities** to show the countdown on your Lock Screen.
- **Notifications** (only if you turn on "Remind me to lock") for the evening reminder, with
  buttons to lock now or be reminded again in 15 minutes. They're
  scheduled on your iPhone; nothing is sent to a server.
- **Alarms** (only if you turn on "Wake-up alarm", iOS 26.1 or later) to ring at your wake-up
  time. The alarms are kept by iOS on your iPhone; Nightlock can't see or change your Clock app alarms.
- **App Intents** so you can lock from the Shortcuts app.
- **Watch Connectivity** so the Apple Watch app can show the lock and ask your iPhone to lock or
  extend it. It goes directly between your devices, not through a server.

The only third-party code in Nightlock is the **TelemetryDeck SDK**, and it does nothing unless you turn on
Help improve Nightlock.

## Children

Nightlock doesn't collect personal data from anyone, including children. The optional usage events are
anonymous and off unless turned on.

## Changes

If this policy ever changes, the new version will be posted here with a new date.

## Contact

Questions? Open an issue at <https://github.com/PedroRestrepo/sleep-better/issues>.
