# App Store listing (copy into App Store Connect)

## App Information
- **Name:** Nightlock
- **Subtitle (30 max):** Bedtime app blocker with NFC
- **Primary category:** Productivity
- **Secondary category:** Health & Fitness
- **Age rating:** 4+ (answer "None" / "No" to every question)
- **Privacy Policy URL:** https://github.com/PedroRestrepo/sleep-better/blob/main/docs/privacy.md
- **Copyright:** 2026 Pedro Jose Restrepo Martinez

## Pricing and Availability
- **Price:** Free
- **Availability:** All countries (or uncheck China mainland to skip its extra compliance forms)

## App Privacy
- **1.0 (rejected):** "No, we do not collect data from this app"
- **From 1.1 (opt-in TelemetryDeck analytics), set 2026-12-31:** "Yes, we collect data".
  Apple wants opt-in data declared too. Declared, following TelemetryDeck's guide
  (docs.telemetrydeck.com/articles/apple-app-privacy): **Identifiers › Device ID** and
  **Usage Data › Product Interaction**, each used for **Analytics** only, **not linked** to the user,
  **not used for tracking**. The product page shows "Data Not Linked to You: Identifiers, Usage Data".

## Version 1.1 (first release; 1.0 was rejected and renumbered)
- **Support URL:** https://github.com/PedroRestrepo/sleep-better/blob/main/docs/support.md
- **Marketing URL:** (leave empty)

**Promotional text (170 max):**
Put your phone to bed. Tap an NFC sticker to lock distracting apps tonight. Lupita guards them until morning, then unlocks everything on her own. Now on Apple Watch.

**Keywords (100 max, no spaces after commas):**
sleep,bedtime,screen time,app blocker,nfc,focus,detox,wellbeing,habit,lock,phone,limit,routine

**Description:**
Scrolling in bed again? Nightlock puts your phone to bed so you can go to sleep.

Pick the apps that keep you up, tap an NFC sticker at bedtime, and they're locked until morning. When you wake up, everything unlocks on its own. No subscription, no account.

MEET LUPITA
Lupita is a scruffy little dog who guards your phone at night. Open a blocked app and she's fast asleep, reminding you to get some rest too.

HOW IT WORKS
• Choose apps, categories or websites to block with Apple's Screen Time picker
• Tap your NFC sticker (or Lock now) to lock
• Apps unlock automatically at your wake-up time, even if Nightlock is closed
• Lock Screen and Dynamic Island countdown shows how long is left
• Need a little longer? Tap +15 min

STRICT OR FLEXIBLE
• Strict: only your paired NFC sticker can unlock early
• Flexible: no tag needed; hold for 5 seconds to unlock early

SEE IF IT WORKS
• Connect Apple Health and Nightlock compares your sleep on guarded nights with every other night
• "+52 min of sleep on guarded nights": proof, not just a streak
• Read-only, and your sleep data never leaves your iPhone

BUILT FOR SLEEP
• Scan to start the day: apps stay locked in the morning until you get up and scan the tag
• Sleep Focus: apps lock when your Sleep Focus turns on
• Wind-down: social and video go to sleep an hour before everything else
• Block everything except sleep apps like white noise and audiobooks
• Sleep goal: Nightlock tells you when to lock to get your 8 hours
• Wake-up alarm that rings even when your phone is on silent
• Morning check-in: rate your sleep and see which nights work

BUILD THE HABIT
• Bedtime schedule: lock automatically every night
• Streaks: see how many nights in a row you've stayed off your phone
• Optional: block app deletion while locked, so there's no easy way out

TAP TO LOCK
Pair a sticker once, then tap it to lock, no setup needed. Put a focus sticker on your desk too: tap it at work to block apps for 30 minutes, an hour, or however long you choose.

APPLE WATCH
See how long is left, lock from your wrist, and add 15 minutes without picking up your phone. Complications and Smart Stack widgets included.

PRIVATE BY DESIGN
No accounts, no ads, no tracking. Your apps, history and sleep data stay on your iPhone. Anonymous usage stats only if you turn them on.

Works with any NFC sticker (NTAG213, 215 or 216 recommended). An NFC tag is optional.

## Screenshots
- **iPhone 6.9"** (1320×2868): `Design/app-store/1-locked.png` … `5-settings.png`; App Store Connect asks for 6.3" (1206×2622), so `6.3in/` holds copies made with `sips -z 2622 1206`. Regenerate: capture
  `NIGHTLOCK_DEMO=locked|home|insights|morning|settings` on an iPhone Pro Max simulator into
  `Design/app-store/raw/` (status bar: `xcrun simctl status_bar <UDID> override --time 9:41`), then
  `python3 Design/app-store/frame.py Design/app-store/raw Design/app-store`.
- **Apple Watch** (416×496, Series 46mm simulator): `Design/app-store/watch/`, raw captures of
  `NIGHTLOCK_DEMO=home|locked|morning` in the NightlockWatch scheme. Required since 1.1 includes a Watch app.

## App Review Information
- **Sign-in required:** No
- **Contact:** your name, phone and email (only Apple sees these)

**Notes for the reviewer:**
Nightlock uses the Family Controls (individual authorization), Managed Settings and Device Activity frameworks to let a person block their own distracting apps at bedtime. It is a personal productivity tool; no data leaves the device unless the person turns on anonymous usage stats (off by default).

No account or NFC tag is needed to review the app:
1. Launch, tap "Continue" and approve Screen Time access.
2. Apple's app picker opens: choose any app (e.g. Safari) and tap Done.
3. The app starts in Flexible mode (no NFC tag needed). Tap "Lock now".
4. Opening the blocked app shows Nightlock's custom shield. The Lock Screen shows a Live Activity countdown. "+15 min" extends the lock.
5. To unlock early, tap "Unlock early", then press and hold "Hold to unlock early" for 5 seconds. Otherwise apps unlock automatically at the wake-up time.
6. Apple Watch (optional): the Watch app shows the same lock and can start or extend it.

NFC: pairing a tag (Settings → NFC tag → Pair tag) reads the sticker's hardware UID and writes a Nightlock link to it, then switches to Strict mode, where only that tag can unlock early. Tapping the paired sticker later starts a lock. Scanning is optional and never required to use the app. NFC needs an iPhone (iPads have no NFC reader), and the app is iPhone-only. Demo video (real iPhone and NFC sticker: pairing, tapping the sticker to start a lock, and unlocking early with the sticker): https://drive.google.com/file/d/1VM7F8D26TtVoH6R9a4QiDeDs2aFel1U5/view?usp=sharing

**Demo video shot list (guideline 2.1, filmed on a real iPhone with a real NFC sticker):**
Film with a second phone or camera so both the iPhone screen and the sticker are in frame. About 60–90 s, no editing needed.
1. Show the NFC sticker in hand, then the iPhone home screen; open Nightlock (the current version).
2. Settings (gear) → NFC tag → Pair tag. Hold the top of the iPhone to the sticker; the iOS scan sheet shows "Paired ✓". Show the "Strict mode is on" message.
3. Back on home, tap Lock now (or lock the phone and tap the sticker: iOS shows the Nightlock banner and the lock starts).
4. Open a blocked app to show the shield.
5. In Nightlock, tap "Unlock early", then "Scan tag", and hold the iPhone to the sticker; apps unlock.
6. Optional: Settings → NFC tag → Write focus sticker on a second sticker, then tap it to start a focus lock.
Upload as an unlisted YouTube video (or any link that plays without signing in) and paste the link above and in App Review Information → Notes.
