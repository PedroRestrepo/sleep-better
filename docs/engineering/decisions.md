# Decisions

Design decisions with the alternatives considered. Newest at the bottom. Add an entry
whenever a change involves a real choice.

Format: **Decision**, then *Context*, *Considered*, *Why*.

---

### D1. Native Swift instead of Expo/React Native
*Context:* first question was whether a cross-platform stack would do.
*Considered:* Expo/React Native; Flutter; native.
*Why native:* Screen Time blocking requires app extensions (DeviceActivity monitor, shield
configuration) written against Apple frameworks. Cross-platform stacks would still need
native extensions plus a bridge, so they add complexity without saving any.

### D2. Read the NFC tag's hardware UID, not an NDEF record
*Considered:* write a secret NDEF record to the sticker; read the UID.
*Why UID:* nothing to write, works with any sticker out of the box, and copying the NDEF
payload to another tag can't fake it. Cloning a UID needs special hardware; fine for a sleep app.

### D3. App Group UserDefaults as the only store
*Considered:* SwiftData/Core Data, JSON files, UserDefaults.
*Why:* four processes share state; UserDefaults is atomic per key, works from extensions with
tiny memory budgets, and the data is a few KB. Details in [Data and storage](04-data-and-storage.md).

### D4. LockEngine holds no in-memory state
*Why:* extensions are launched and killed by iOS at will. Every property reads/writes the
shared defaults, so whichever process runs sees the current truth and nothing needs syncing.

### D5. No backend, no account, no subscription
*Why:* the owner wanted a free app with no subscription. Without a server there's nothing to
pay for or keep secure, and the privacy story is "nothing leaves your phone".
*Trade-off:* no sync between phones.

### D6. Strict vs Flexible early unlock
*Context:* "I can still unlock before time?". A lock you can tap away isn't a lock.
*Decision:* Strict = only the paired tag unlocks early; Flexible = long-press unlock. New users
start Flexible (no tag yet); pairing the first tag switches to Strict.
*Considered:* a cooldown/timer to unlock; typing a phrase. Rejected as more annoying than effective.

### D7. Streak counts only locks ≥ 3 h that run to the end
*Why:* short daytime locks shouldn't inflate the streak, and early unlocks must cost something.
Nights keyed by evening date (before noon = previous day) so one night is one key.

### D8. "Can't delete apps while locked" uses the global switch
*Context:* the obvious escape is deleting Nightlock to drop the shield.
*Limitation:* ManagedSettings can only deny deleting *all* apps. Offered as an opt-in setting.

### D9. Ship to the App Store publicly
*Context:* TestFlight needed the Family Controls Distribution entitlement anyway; once
approved, a public release cost little more. The owner chose fully public.

### D10. Health insights compare guarded vs other nights, read-only
*Considered:* writing sleep data, scoring sleep. *Why:* the app's claim is "you sleep better
with Lupita on guard"; a before/after comparison from Health proves or disproves it without
inventing a sleep score. Needs ≥ 3 nights each side to show anything.

### D11. Couple streak dropped
*Context:* built-in shared streak for two phones was proposed.
*Why dropped:* the owner decided it wasn't needed; it would also have required the first
cross-device feature (CloudKit or similar).

### D12. Mascot drawn in code
*Context:* the first Lupita art (from photos) wasn't good enough.
*Considered:* hand illustration, AI image generation, code-generated SVG.
*Why code:* consistent style across six poses, reproducible, editable by changing numbers,
reviewable in git, no licensing questions. Pipeline in [UI › The mascot](06-ui.md#the-mascot).

### D13. Every lock is recorded, separately from streak data
*Context:* the owner wanted to see all locks, even 15-minute ones.
*Decision:* a `LockRecord` history list alongside `completedNights` (rather than replacing it),
so existing streaks kept working and old nights still count. Capped at 600 records.

### D14. Home screen follows the user's own day
*Decision:* Lupita's pose and the greeting follow the user's wake-up time and bedtime
(`DayCycle`), not the clock or the sun. "Past bedtime" means *your* bedtime.

### D15. Full-bleed hero via Form background + scroll tracking
*Considered:* hero as the first Form row (clipped to row insets); a custom ScrollView instead
of Form (loses native grouped styling). *Chosen:* spacer row + background offset by tracked
scroll position, plus a sticky status bar once it scrolls away.

### D16. Real sky from the time zone, no location permission
*Context:* the sky originally placed the sun between wake-up and bedtime, so at 8 PM in
Calgary in December it showed a sunset while it had been dark since 4:30. The owner asked
for the sun and moon to be in the right place.
*Considered:*
1. Keep the schedule-based sky (simple, wrong in winter/summer).
2. CoreLocation approximate location (exact, but a permission prompt and a privacy-policy change).
3. Estimate location from the time zone's reference city (chosen).
*Why 3:* accurate to minutes for most people (Calgary uses Edmonton), no prompt, nothing
stored or sent. Positions use a low-precision ephemeris (≈1°), plenty for a drawing.
Lupita and the copy still follow the user's schedule (D14); only the picture is astronomical.

### D17. No third-party analytics SDK (for now)
*Context:* asked whether to add Mixpanel, as one would in a React app.
*Considered:* Mixpanel; TelemetryDeck (privacy-focused); App Store Connect analytics + Xcode
Organizer only.
*Why:* "nothing leaves your phone" is part of the product, and the privacy policy and App Store
label say no data is collected. The built-in Apple tools give installs, retention and crashes
without an SDK. An opt-in "Help improve Nightlock" toggle is on the backlog to revisit.

### D18. Quality tooling: Apple-first, minimal
*Decision:* swift-format (bundled with Xcode) for formatting, SwiftLint for lint, Swift Testing
for tests, Swift 6 strict mode with warnings as errors, a plain shell script + git hook instead
of a task runner, GitHub Actions for CI, Muter as optional mutation testing.
*Considered:* SwiftFormat (more rules, extra install), XCTest (older API), Danger/fastlane
(overkill for one developer), running SwiftLint as an Xcode build phase (slows every build,
needs plugin trust). *Why:* fewest moving parts that still catch real problems.
*Note:* the Swift 6 migration surfaced a real ordering issue in the NFC scanner (a late
"session closed" callback could race a successful read), fixed in the same change.

### D19. Morning gate: tag only by default, hold as an opt-in backup
*Context:* the morning gate's purpose is getting out of bed to scan the tag. While documenting,
it looked like holding the button could skip the tag; in fact the morning screen never showed a
hold button, but an unreachable code path allowed it.
*Considered:* tag only (no option); always allow hold; a setting.
*Why a setting:* the owner wanted it configurable. Off by default keeps today's behaviour; on
helps when the tag is lost or away. The engine enforces it (`finishMorningByHolding`), not just
the UI.

### D20. Opt-in analytics with TelemetryDeck (supersedes D17)
*Context:* the owner wanted usage insight, framed as an opt-in "help improve the app" option.
*Considered:* Mixpanel (product analytics built around identified users); TelemetryDeck
(anonymous by design, hashes the identifier on device); staying with Apple's built-in analytics only.
*Why TelemetryDeck, opt-in:* it keeps the spirit of "nothing leaves your phone" for everyone who
doesn't opt in, and what is sent can't identify anyone. Off by default; the engine-level
`Analytics` wrapper sends nothing unless enabled. Events are deliberately few and carry no app
names, tag IDs, history, check-ins or Health data.
*Costs:* first third-party dependency; privacy policy and App Store privacy label had to change.

### D21. Bedtime reminder as rolling one-off notifications
*Context:* an evening "time to lock" nudge that should stay quiet on nights already locked.
*Considered:* one repeating daily notification (simplest, but can't skip a night); scheduling
from the Monitor extension at bedtime (extensions only run on DeviceActivity events, and the
reminder needs to fire before them); rolling one-off notifications.
*Why rolling one-offs:* 14 evenings ahead, rebuilt on every app open, settings change and lock,
so tonight's can be dropped once locked. Cost: they run out after 14 days without opening
the app, which is acceptable for an app opened most evenings.

### D22. Settings as five pages instead of one long list
*Context:* one scroll of 13 sections, wake-up time in two places, three overlapping bedtime
ideas (sleep goal, a "Use" suggestion button, the schedule) and six kinds of controls.
*Considered:* reordering the single list with better headers; collapsing sections behind
disclosure groups; an iOS Settings-style main list that pushes one page per group.
*Why pages:* each page has a few related controls, the main list shows current values at a
glance, wake-up is set once, and the home screen can open a page directly. Cost: one more
tap to reach a setting; the Tonight rows on the home screen cover the common ones.

### D23. Remove "Unlock anyway after" from Settings
*Context:* asked to drop settings that confuse more than they help.
*Considered:* keeping the 30 min–3 h choice; fixing it at 2 hours.
*Why fixed at 2 hours:* it's a safety net (a lost tag can't lock you out all day) that almost
nobody needs to tune, and it added a row to an already busy Mornings section. The footer now
says "at most 2 hours". The other settings each change something users notice, so they stay.
The engine key is kept (always 120) so nothing about lock timing changes.

### D24. Home screen about one action; results move to a Progress page
*Context:* the home screen had the streak card, history, sleep insights, block choice, four
"Tonight" summary rows and the lock button, so the one thing to do (lock) was at the bottom.
*Considered:* moving history and sleep into Settings; a tab bar; a separate Progress page.
*Why Progress:* Settings is for things you set once, and history and sleep are results you
look at, so they'd muddle Settings. A tab bar adds chrome for two screens. Now the lock
button sits right under the sky, one line summarises how the lock will behave, and a
one-line streak opens Progress.

### D25. Weekends: one switch for Friday and Saturday nights, scheduled weekly
*Context:* Brick and Opal schedule by day of the week; people sleep in on weekends.
*Considered:* a per-day grid (7 wake-up and lock times); "weekends" as Sat+Sun nights;
re-registering a one-off schedule every morning for the next night.
*Why:* one switch covers what most people want without a grid. Friday and Saturday
*nights* are the ones before a lie-in, so Saturday and Sunday mornings get the weekend
wake-up and Sunday night is back to normal. Weekly repeating activities (one per night) keep
working if the app isn't opened, unlike a chain of one-off schedules that breaks if one
morning's callback is missed. With the switch off, the old single daily schedule is
untouched. *Not yet verified on a device:* weekday-based `DeviceActivitySchedule`s; check
the first Friday night.

### D26. Wake-up alarm with AlarmKit; stopping it doesn't unlock
*Context:* owner asked whether Nightlock could sync with the phone's alarm.
*Considered:* syncing with Clock alarms (not possible: no API to read or write them); a
loud notification (doesn't ring through silent or Focus); AlarmKit (iOS 26+).
*Why AlarmKit:* real alarms that follow Nightlock's own times, weekend times included,
with no extra account or permission beyond "Alarms". Its alert always offers Stop, so the
tag can't be required to silence it; the morning gate keeps apps locked until the scan
instead, which keeps the "get out of bed" push. Hidden below iOS 26.1.

### D27. Lock transition: a single-screen morph
*Context:* the switch to the locked screen felt like ordinary navigation.
*Considered:* "lights out" (a night overlay, then reveal), "zoom" (the Lock button grows to fill
the screen), and a morph where the shared pieces move. The owner built prototypes of all three
and watched videos of them: the first two still felt like changing pages.
*Why the morph:* nothing is replaced. Lupita and the button are visibly the same things, only
moved. It's built by hand (`MorphFrom`) rather than with `matchedGeometryEffect`, because the
home screen is a `Form` (a UIKit-backed list) and the hand-rolled version can be timed precisely.

### D28. Emergency unlock in Strict mode: 3 a month, ends the streak
*Context:* in Strict mode with a tag, a lost tag or a night away from home means apps stay
locked until the timer, or the morning scan. Other blockers (Brick, Unpluq) offer a few
"emergency" unlocks.
*Considered:* unlimited with a delay (easy to abuse at 1 AM); a code sent to a friend (needs
an account and a server); a few per month, each costing the streak.
*Why:* nothing to set up, and it keeps Strict meaningful: it's limited, it costs the streak,
and it's logged in History. It's only shown when a tag is paired, because without one a strict
lock already ends on its own. The limit is counted from History, so it needs no new stored key.

### D29. North Star: keep apps blocked; Extend is the locked screen's main action
*Context:* the owner's value-proposition exercise: do one thing extremely well. That thing is
blocking apps, and keeping them blocked through the night.
*KPI:* nights completed per active user per week (ran to the end or the morning scan).
Supporting: locking on time, early unlocks per 10 nights, extensions (`Lock.extended`).
*UI consequence:* the big button on the locked screen extends the lock. Unlock early stays
possible (Flexible: hold; Strict: tag, emergency) but is small and grey. The shield's main
button stays "Good night", which closes the blocked app.
*Considered:* keeping unlock as the big button (it invited unlocking); hiding unlock behind a
menu (too hidden for Flexible users, who chose an easy way out).

### D30. "Go to sleep now" on the notification locks without a tag scan
*Context:* the bedtime notification had only Dismiss, which is all the Watch showed. The owner
wanted real options.
*Considered:* opening the app to scan the tag (the button can't run NFC, and it doesn't work
from the Watch); locking without a scan.
*Why:* locking is the safe direction, so making it easier serves the North Star (D29). Strict
mode still needs a paired tag to lock manually, and unlocking still needs the tag. The snooze is
one extra notification, not a schedule change.

### D31. The widget extension requires iOS 18 (the app still supports 17)
*Context:* the Live Activity's Watch layout needs `supplementalActivityFamilies` and
`activityFamily` (iOS 18). Neither the widget configuration builder nor the widget bundle builder
allows `if #available`.
*Considered:* raising the whole app to iOS 18; two widget targets; skipping the Watch layout.
*Why:* it's the smallest change. On iOS 17 the app, locking, notifications and the shield all
still work, but there are no widgets or Live Activity. iOS 17 is two versions behind iOS 27 and
nearly unused. Revisit when the app's minimum moves to 18.

### D32. "Tomorrow only" changes the wake-up, not bedtime
*Context:* the owner liked iOS Clock's sleep schedule: change the next alarm, skip it, or edit
the schedule, all from one place.
*Considered:* overriding bedtime too; one-off Screen Time schedules for every changed night;
moving the alarm into a separate "alarm" concept.
*Why:* the wake-up is what people change for one morning ("sleep in Saturday"), and it already
drives the lock's end, the morning gate and the alarm. Bedtime overrides would need a second
Screen Time schedule each night. Lock and alarm share one wake-up time on purpose, so they can't
disagree. The skipped alarm comes back on its own the next morning.

### D33. Apple Watch app talks to the iPhone; the iPhone does all the locking
*Context:* the owner wants real Watch support (people sleep with it on). Screen Time doesn't
exist on watchOS, and the Watch can't read the iPhone's App Group.
*Considered:* complications only (no app); a Watch app that reads iCloud key-value storage; a
Watch app over WatchConnectivity.
*Why:* WatchConnectivity is direct, works offline, and lets the iPhone wake in the background to
run a lock or extend, so the Watch can act, not just display. iCloud would add a sync delay, an
account dependency, and still couldn't lock. The Watch gets a small `WatchState` snapshot and
predicts the nightly bedtime lock itself, because the Monitor extension that starts it can't
message the Watch. No early unlock on the Watch: unlocking stays on the iPhone (North Star, D29).
Watch targets need watchOS 10, so we can still test on the older simulator runtime.

### D34. Lupita moves as SwiftUI layers; the lie-down is hidden under sleepy dust
*Context:* the owner felt Lupita was too static and asked about Lottie (used at work).
*Considered:* Lottie (After Effects / AI-generated JSON), Rive, SwiftUI layers cut from our own
generator. For locking: morphing sitting into curled-up through drawn in-between poses
(sphinx, half-rolled) with crossfades and wipes.
*Why:* Lottie can't reproduce her blurred fur shading, so she'd look flatter, and it adds a
dependency. Layers from `generate.py` keep her exact look, cost nothing to change, and are
plain SwiftUI. Blending still poses never looked like movement (owner: "still looks
horrible"); a real lie-down needs hand-drawn frames from an animator. So the swap happens
under a puff of sleepy dust, a deliberate effect. An animator-made Rive/Lottie lie-down stays
an option on the board.

### D35. A near-empty locked screen; one Settings row per thing
*Context:* the owner felt the locked screen had too much text and the app felt AI-generated
(centered stacks, explanations everywhere, default lavender), and that Settings was messy
("alarm should be its own entry").
*Considered:* trimming the copy only; hiding details behind a "more" button; moving them.
*Why:* the locked screen is seen in bed: it now shows Lupita and when the apps unlock, with
Extend and Unlock early as quiet text. The countdown went (stressful at night), the streak and
sleep stats belong to the morning, and the Strict warning appears only when you try to unlock.
Navy and moon-cream replace black and lavender there first, to try the warmer look before
changing the whole app. Settings went from "Your night" (six sections) to one row each for
Sleep schedule, Wind-down, Alarm and Bedtime reminder; the morning tag scan moved to Alarm,
and "Locking rules" became "Unlocking".

### D36. One theme file for colours and fonts, enforced by lint
*Context:* before a design pass, the owner asked how the theme is tracked. It wasn't: 21 raw
colours in 7 files, the accent purple defined four times, fonts picked per screen.
*Considered:* colour sets in each asset catalog (one per target: App, Widget, Shield, Watch,
Watch widget); a Swift file with the values; a doc page only.
*Why:* one Swift file in `Shared/` is compiled into every target, so there's a single copy;
asset catalogs would need five copies kept in sync. Lint rules make it stick, and a test keeps
the one unavoidable copy (`AccentColor`, used by iOS for system controls) equal to
`Theme.accent`. Values stayed the same, so this changes nothing visible; the design pass
changes values in one place.

### D37. Design pass: amber accent, serif titles, fewer words
*Context:* the owner felt the app looked AI-generated. With the theme in one file (D36), the
look could change in one place.
*Considered:* keeping lavender and only cutting copy; a cream accent; amber.
*Why:* lavender-on-black is the generic default; warm amber reads as a bedside lamp and matches
the moon-cream night screens. White text is unreadable on amber, so filled buttons use navy
text (`Theme.onAccent`). Serif titles (the system's New York) give it a voice without a font
file to license or ship. The morning screen got the locked screen's treatment on a dawn sky.
What to block is set once, so it moved from home to Settings. The check-in's emoji faces became
moon phases (the app's own symbol) instead of the last emoji in the app. Insights lost its
explanation sentences.

### D38. App icon: "Lamplight" crescent
*Context:* after the amber design pass (D37) the lavender icon no longer matched the app.
*Considered:* A, the same crescent and keyhole recoloured cream-to-amber on night navy; B,
Lupita asleep under the moon; C, a navy crescent on an amber background.
*Why:* the owner picked A. It keeps the shape people already know, matches the locked screen's
navy and moon-cream, and stays readable at Home Screen size, where Lupita (B) gets too small.

### D39. Extend is one "+15 min" button, tapped as often as you like
*Context:* the locked screen's "Extend" was a `Menu` (15 min / 30 min / 1 hour); iOS draws it
next to the button, off centre, covering the bottom row. Each extend also showed an OK alert.
*Considered:* inline pills (+15 / +30 / +1 hr) that replace the bottom row; one "+15 min"
button tapped repeatedly; a small bottom sheet; tapping the time itself.
*Why:* the owner picked "+15 min": the fastest action, and it can be made satisfying to repeat
(rolling time, floating running total, haptic, Lupita snuggling down), which suits the North
Star of keeping apps blocked. The alert went: the time line is the confirmation. Endless
tapping is capped at 24 hours from now. The Watch keeps its three choices.

### D40. Lock with one tap; pairing writes a "Nightlock" label on the sticker
*Context:* after pairing, the owner still had to scan the sticker to lock, and asked what
pairing was for. Then a stray tap showed iOS's "Open tryknowhow.com" banner: the sticker kept
a link from before.
*Considered:* keeping tag-to-lock; making only the first pairing scan also lock; lock with one
tap and keep the tag for unlocking. For the banner: leave it; write a universal link that
opens Nightlock (a deep link); write a plain-text label.
*Why:* the tag exists to make getting *out* of a lock hard (Strict early unlock, the morning
scan). Making getting *in* hard works against the North Star (keep apps blocked), so locking
is one tap. A deep link needs a website domain and Apple's association file, a project of its
own, and the Shortcuts NFC automation already covers "tap the sticker to lock". A text label
needs nothing and stops the banner, because iOS only offers to open links. It overwrites the
sticker, which the owner accepted.

### D41. Sticker links: tapping a sticker opens Nightlock and starts a lock
*Context:* the owner expected tapping the paired sticker (or one at their work desk) to start
a lock without going into the app. D40 had written a silent text label instead.
*Considered:* the Shortcuts NFC automation (the app never opens, but every user builds it by
hand); a universal link on the sticker (zero setup, iOS shows "Open in Nightlock", the app
opens briefly); a custom URL scheme (iOS doesn't open those from stickers).
*Why:* zero setup reaches every user, and the banner is the confirmation the owner wanted.
The website it needs is free: GitHub Pages at pedrorestrepo.github.io holds Apple's
association file and a fallback page. The link says what the sticker does, so a desk sticker
can lock for a set time ("focus sticker"). Links only start locks, never end them. This
replaces D40's text label; one-tap locking from D40 stays. Shortcuts stays documented for
people who want no app at all.

### D42. Remember Screen Time approval instead of adding a splash screen
*Context:* every cold launch flashed the "Allow Screen Time access" screen, because iOS reports
`.notDetermined` until it has loaded the real status. The owner asked whether a splash screen
would help.
*Considered:* a splash screen held until the status arrives; trusting the last known
approval.
*Why:* a splash adds a wait to every launch and only hides the problem. Remembering approval
shows the home screen on the very first frame; the welcome screen still returns if access is
really revoked (`.denied`, or `.notDetermined` for more than 3 s). The white launch screen on
light-mode phones was fixed separately with `UIUserInterfaceStyle: Dark`.

### D43. Pre-permission buttons say "Continue"
*Context:* App Review rejected 1.0 (3) under guideline 5.1.1(iv): the welcome screen's button said
"Allow Screen Time access" before the real system prompt. Apple wants neutral words such as
"Continue" or "Next", so the system prompt stays the only place the person decides.
*Considered:* keep the welcome screen and only rename the button; drop the welcome screen and show
the system prompt at launch.
*Why:* the welcome screen explains why Screen Time is needed, which Apple encourages; only the
wording was the problem. The button now says "Continue", with one line underneath on what
Screen Time is used for. The Apple Health card's "Connect Apple Health" button became
"Continue" too, for the same reason.

