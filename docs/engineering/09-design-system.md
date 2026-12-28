# Design system

Every colour and custom font lives in **`Shared/Theme.swift`** (decision D36). Screens, the
widgets, the Live Activity, the block screen (shield), the alarm and the Watch all use names
from it, like design tokens in a web app: `Theme.accent`, `Theme.Night.cream`,
`.font(Theme.display)`. To change how the app looks, change a value there.

`Theme.swift` sits in `Shared/`, so it's compiled into every target (the Watch targets list
it by name in `project.yml`). It's plain SwiftUI: one `enum` with `static let` constants, the
Swift way to write a namespace of constants. The block screen needs UIKit colours, so it
converts them: `UIColor(Theme.accent)`.

## Colours

| Name | Used for |
|---|---|
| `Theme.accent` | warm lamplight amber: buttons, links, highlights, charts, the alarm, the shield button |
| `Theme.onAccent` | text and icons on an amber fill (dark navy; white on amber is unreadable) |
| `Theme.streak` | streak flame, "Night" tag in history |
| `Theme.success` | "Done" tag, "Paired" |
| `Theme.stale` | Live Activity showing old data |
| `Theme.health` | Apple Health heart |
| `Theme.Night.top` / `.bottom` | night screens' background (navy, not black) |
| `Theme.Night.cream` | text and marks on night screens (not white) |
| `Theme.Night.moonlight` | the moon's lit side, shield titles |
| `Theme.Night.widgetTop` / `.widgetBottom` | widget background |
| `Theme.Night.liveActivity` | Live Activity background |
| `Theme.Night.shield` / `.shieldMorning` | block screen background |
| `Theme.Dawn.top` / `.bottom` | the morning screen: the sky just before sunrise |
| `Theme.Dust.light` / `.warm` / `.sparkle` | the sleepy dust when locking |

- **AccentColor.** iOS paints system controls (alerts, toggles, back buttons) with the
  `AccentColor` colour in the App and Watch asset catalogs, which code can't redirect. It
  must equal `Theme.accent`; `ThemeTests` reads both catalog files and fails if they differ.
  Change both together.
- **Exception:** the sky and moon in `App/SkyView.swift` keep their own palette
  (`SkyPalette`), because they blend colours by the sun's height. Lupita's own colours live
  in `Design/mascot/generate.py`, which draws her.
- System colours that adapt by themselves (`.primary`, `.secondary`, `.white`, `.black`,
  `.clear`) are fine to use directly.

## Type

Text uses Apple's **text styles** (`.headline`, `.body`, `.footnote`, …), which follow the
user's chosen text size (Dynamic Type, like rem units). `Theme` only covers the exceptions:

| Name | Used for |
|---|---|
| `Theme.display` | the one big line on the locked and morning screens ("Until 6:20 AM", "Good morning"), serif |
| `Theme.title(.title2)` | screen titles: the sky greeting, "How'd you sleep?", "Meet Lupita"; `.headline` on the Watch (serif, follows text size) |
| `Theme.number(.title2)` | numbers that are the point of a card, rounded bold |
| `Theme.number(size: 44)` | the same at a fixed size (Progress hero, Watch countdown) |
| `Theme.fixed(size: 9)` | tiny widget labels that can't grow |
| `Theme.icon(size: 38)` | SF Symbols and emoji drawn at a set size |

## Enforced by lint

Two SwiftLint custom rules in `.swiftlint.yml` fail `scripts/check.sh` (and the pre-commit
hook) outside `Theme.swift`:
- `theme_colors`: `Color(red:…)`, `UIColor(white:…)`, `Color.orange`, `.foregroundStyle(.pink)`,
  `Color.accentColor` and the like. `SkyView.swift` and tests are excluded.
- `theme_fonts`: `.font(.system(…))` and custom fonts.

The fix is always the same: use an existing `Theme` name, or add one to `Theme.swift` with a
comment saying what it's for.

## Look and voice (the "doesn't feel AI-made" rules)

Owner feedback: centered stacks of cards, explanation lines everywhere, emoji and the default
purple make the app feel generated. When designing a screen:
- **One thing per screen.** Say what matters now; move the rest to where it's needed (stats in
  the morning, warnings when you try the risky thing).
- **No explaining.** No sentence that describes what the screen already shows. Labels, not
  paragraphs.
- **No emoji in copy,** anywhere (the check-in uses moon phases; see UI › Tone).
- **Night screens are warm and dim:** navy and moon-cream, quiet text buttons, no bright
  buttons at 11 PM.
- **A scene, not a form,** where Lupita is on screen: she and the sky carry the screen; text
  sits small around them.

Applied in the design pass (D37): amber accent, serif titles, the morning screen, home without
the block settings, moon-phase check-in, shorter Insights copy.

## App icon

`Design/icon.svg` is the source: a cream-to-amber crescent with a keyhole cut out, on the
night navy, with a faint amber glow (the "Lamplight" icon, D38). The iPhone and Watch icon sets
each hold one 1024 px PNG and Xcode makes every other size. To change it, edit the SVG and
re-render both PNGs. They must have **no transparency**, or App Store upload fails:

```bash
rsvg-convert -w 1024 -h 1024 -b '#080A1C' Design/icon.svg -o /tmp/icon.png
sips -s format jpeg -s formatOptions 100 /tmp/icon.png --out /tmp/icon.jpg   # drops alpha
sips -s format png /tmp/icon.jpg --out App/Assets.xcassets/AppIcon.appiconset/AppIcon.png
cp App/Assets.xcassets/AppIcon.appiconset/AppIcon.png Watch/Assets.xcassets/AppIcon.appiconset/
```

