#!/bin/bash
# Optional mutation testing with Muter: it changes the code in small ways (flips <
# to <=, true to false, removes calls…) and re-runs the tests for each change. A change
# the tests don't catch ("survived") points at logic that isn't really tested.
#
# Slow: one build + test run per mutant (expect 30-90 min for the default files).
#   scripts/mutate.sh                        logic files (LockEngine, DayCycle, SleepInsights)
#   scripts/mutate.sh Shared/DayCycle.swift  just the files you name
#
# Install Muter once (it comes from the Muter project's own Homebrew tap):
#   brew tap muter-mutation-testing/formulae
#   brew trust --formula muter-mutation-testing/formulae/muter
#   brew install muter
set -euo pipefail
cd "$(dirname "$0")/.."

command -v muter >/dev/null || { sed -n '9,13p' "$0" | sed 's/^# *//'; exit 1; }

FILES=("$@")
[[ ${#FILES[@]} -gt 0 ]] || FILES=(Shared/LockEngine.swift Shared/DayCycle.swift App/SleepInsights.swift)

SIM=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devs = json.load(sys.stdin)["devices"]
ios = sorted((k for k in devs if "iOS" in k), reverse=True)
print(next((d["udid"] for k in ios for d in devs[k] if d["name"].startswith("iPhone")), ""))')
[[ -n "$SIM" ]] || { echo "No iPhone simulator found"; exit 1; }

# Muter reads muter.conf.yml; it's generated so the simulator matches this machine.
cat > muter.conf.yml <<YAML
executable: /usr/bin/xcodebuild
arguments:
  - test
  - -project
  - Nightlock.xcodeproj
  - -scheme
  - Nightlock
  - -destination
  - id=$SIM
  - -only-testing:NightlockTests
  - CODE_SIGNING_ALLOWED=NO
exclude:
  - NightlockTests
  - Shared/TimeZoneLocations.swift
excludeCalls:
  - print
YAML

mkdir -p build/mutation
args=()
for f in "${FILES[@]}"; do args+=(--files-to-mutate "$f"); done
muter run "${args[@]}" --format html --output build/mutation/report.html
echo "Report: build/mutation/report.html"
