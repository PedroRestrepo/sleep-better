#!/bin/bash
# Prints test coverage per file from an .xcresult bundle (written by scripts/check.sh).
#   scripts/coverage.sh                    summary (from build/test.xcresult)
#   scripts/coverage.sh <bundle> --all     every file, not just the summary
set -euo pipefail
cd "$(dirname "$0")/.."
BUNDLE=${1:-build/test.xcresult}
ALL=${2:-}
xcrun xccov view --report --json "$BUNDLE" | python3 -c '
import json, sys
show_all = sys.argv[1] == "--all"
report = json.load(sys.stdin)
# Shared/ files are compiled into several targets: keep each file once (best coverage).
best = {}
for target in report["targets"]:
    if target["name"].endswith("Tests.xctest"):
        continue
    for f in target["files"]:
        if "/build/" in f["path"]:
            continue  # third-party packages (TelemetryDeck) are checked out under build/
        if f["executableLines"] and (f["path"] not in best or f["coveredLines"] > best[f["path"]][1]):
            best[f["path"]] = (f["name"], f["coveredLines"], f["executableLines"])
# Screens (files declaring a SwiftUI View) are not unit tested; report logic separately.
def is_screen(path):
    try:
        return ": View {" in open(path).read()
    except OSError:
        return False
logic = [v for p, v in best.items() if not is_screen(p)]
screens = [v for p, v in best.items() if is_screen(p)]
pct = lambda rows: 100 * sum(r[1] for r in rows) / max(sum(r[2] for r in rows), 1)
print(f"  Logic:   {pct(logic):.0f}% of {sum(r[2] for r in logic)} lines")
print(f"  Screens: {pct(screens):.0f}% (SwiftUI views; checked by hand in the simulator)")
files = logic
rows = sorted(files, key=lambda r: r[1] / r[2])
for name, c, t in rows if show_all else [r for r in rows if r[2] >= 20][:6]:
    print(f"  {100 * c / t:4.0f}%  {name} ({t} lines)")
if not show_all:
    print("  (least covered logic files with 20+ lines; scripts/coverage.sh build/test.xcresult --all for every file)")
' "$ALL"
