# Nightlock: notes for Claude

iOS app (SwiftUI, iOS 17) that blocks apps at bedtime with an NFC sticker. Engineering docs
live in `docs/engineering/`; start with its README.

## Keep the docs current (required)

The owner is a senior engineer who is new to Swift and relies on these docs to understand the
project. With **every** code change, in the same commit:

1. Update the `docs/engineering/` page(s) describing the code you touched (behaviour, data
   keys, file names, commands). Explain Swift/iOS specifics in terms a non-Swift senior dev gets.
2. If you chose between alternatives, add an entry to `docs/engineering/decisions.md`
   (context, what was considered, why).
3. Add a line to `docs/engineering/changelog.md`.
4. If stored data or permissions change, update `docs/privacy.md` too.

## Working rules

- Run `scripts/check.sh --fix` before committing; it must pass (CI runs `scripts/check.sh`).
- Logic changes need tests in `NightlockTests/`; review against `REVIEW.md`.
- Backlog: GitHub project https://github.com/users/PedroRestrepo/projects/6 (`gh project item-list 6 --owner PedroRestrepo`).
  Move cards as work starts/finishes; add new ideas there instead of only mentioning them.

- Run `xcodegen generate` after adding or removing files; the `.xcodeproj` is committed.
- Check builds with the commands in `docs/engineering/07-build-and-release.md`.
- Commit and push every change to `origin` (the owner wants everything in the repo).
- Do not run `scripts/testflight.sh` or upload builds unless the owner asks.
