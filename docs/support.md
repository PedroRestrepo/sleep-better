# Nightlock Support

Nightlock blocks the apps you choose at bedtime and unlocks them automatically in the morning.
Tap an NFC sticker to lock; only that sticker unlocks early.

## Getting started

1. Open Nightlock, tap **Continue** and allow Screen Time access.
2. Tap **Apps to block** and pick the apps that keep you up.
3. Optional: **Settings → Pair tag** and hold your iPhone near any NFC sticker (NTAG213/215/216 work great).
4. Tap **Lock**. Apps unlock on their own at your wake-up time.

## FAQ

**Do I need an NFC tag?**
No. Without a tag, Nightlock uses *Flexible* mode: hold the unlock button for 5 seconds to unlock early.
Pairing a tag switches to *Strict* mode, where only the tag unlocks early.

**Can I lock without opening the app?**
Yes. In Shortcuts, create an Automation → NFC → scan your sticker → Run Immediately → add *Nightlock › Lock Apps*.
Settings → Shortcuts in the app walks you through it.

**I lost my tag. How do I unlock?**
Wait for the scheduled unlock time. After that you can pair a new tag in Settings. In an emergency, you can turn
off Nightlock in iOS Settings → Screen Time → Apps with Screen Time Access.

**Why can't I delete apps?**
You turned on *Can't delete apps while locked*. iOS applies it to all apps until the lock ends.

**What counts toward my streak?**
A lock of 3 hours or more that runs to the end without unlocking early.

**Where can I see all my locks?**
On the home screen, tap *All locks* under History. Every lock is there, even 15-minute ones, with when it started
and ended, what started it, and whether it ran to the end. Locks from before version 1.1 aren't in the list, but
their nights still count toward your streak.

**How do Sleep insights work?**
Turn on Sleep insights in Settings (or tap Connect Apple Health on the home screen). Nightlock reads your sleep
from Apple Health, which needs an Apple Watch worn to bed or a Sleep Schedule in the Health app, and compares
guarded nights (a lock of 3+ hours that ran to the end) with every other night in the last 60 days. It needs
3 nights of each before showing a result. Your sleep data never leaves your iPhone.

**What is "Scan tag to start the day"?**
With it on (Settings › Mornings), apps stay locked at wake-up time until you scan your tag. Keep the tag
away from your bed, in the kitchen for example, so you have to get up. If you never scan, apps unlock on
their own after the time you choose (30 minutes to 3 hours).

**Can Sleep Focus lock my apps?**
Yes. Settings › Focus › Sleep › Add Filter › Nightlock, then turn on "Lock my apps". Apps lock when Sleep
Focus starts and unlock at your wake-up time. In Strict mode, turning the Focus off early doesn't unlock.

**Can I keep white noise or audiobooks working?**
Yes. Under Block, choose "Everything except…" and pick the apps to allow. Allow Phone and Clock too.

**What is wind-down?**
With a bedtime schedule on, wind-down locks a shorter list of apps (social, video) 30–90 minutes before
bedtime. Everything else locks at bedtime.

**What data does Nightlock collect?**
None. See the [privacy policy](privacy.md).

## Contact

Found a bug or have an idea? Open an issue at <https://github.com/PedroRestrepo/sleep-better/issues>.
