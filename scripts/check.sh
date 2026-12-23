#!/bin/bash
# One command for everything CI checks: formatting, lint, build, unit tests.
#   scripts/check.sh          check only (what CI runs)
#   scripts/check.sh --fix    format files and auto-fix lint first
#   scripts/check.sh --fast   formatting + lint only (no build/test)
set -euo pipefail
cd "$(dirname "$0")/.."

SOURCES=(App Shared Monitor ShieldConfig Widget LiveActivity NightlockTests)
FIX=false; FAST=false
for arg in "$@"; do
  case "$arg" in
    --fix) FIX=true ;;
    --fast) FAST=true ;;
    *) echo "Unknown option: $arg"; exit 2 ;;
  esac
done

step() { printf "\n▸ %s\n" "$1"; }

if $FIX; then
  step "Formatting (swift-format)"
  xcrun swift-format format --in-place --recursive --parallel "${SOURCES[@]}"
  step "Auto-fixing lint (SwiftLint)"
  swiftlint lint --fix --quiet
fi

step "Checking formatting (swift-format)"
xcrun swift-format lint --strict --recursive --parallel "${SOURCES[@]}"

step "Linting (SwiftLint)"
swiftlint lint --strict --quiet

$FAST && { echo; echo "✓ Format and lint passed"; exit 0; }

# First available iPhone simulator (CI machines have different ones than yours).
SIM=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devs = json.load(sys.stdin)["devices"]
ios = sorted((k for k in devs if "iOS" in k), reverse=True)
print(next((d["udid"] for k in ios for d in devs[k] if d["name"].startswith("iPhone")), ""))')
[[ -n "$SIM" ]] || { echo "No iPhone simulator found"; exit 1; }

mkdir -p build
rm -rf build/test.xcresult
step "Building and testing on the simulator"
set -o pipefail
xcodebuild test -project Nightlock.xcodeproj -scheme Nightlock \
  -destination "id=$SIM" -derivedDataPath build/test -enableCodeCoverage YES \
  -resultBundlePath build/test.xcresult \
  CODE_SIGNING_ALLOWED=NO 2>&1 | tee build/test.log | grep -E "error:|warning: |✔|✘|Test run|passed|failed|TEST (SUCCEEDED|FAILED)" | grep -v appintents || true
grep -q "TEST SUCCEEDED" build/test.log || { echo "✘ Tests failed (full log: build/test.log)"; exit 1; }

step "Test coverage (lines the tests run; informational, not a gate)"
scripts/coverage.sh build/test.xcresult || echo "(coverage report unavailable)"

step "Building for device"
xcodebuild build -project Nightlock.xcodeproj -scheme Nightlock -destination 'generic/platform=iOS' \
  -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E "error:|warning: |BUILD (SUCCEEDED|FAILED)" | grep -v appintents | tee build/device.log
grep -q "BUILD SUCCEEDED" build/device.log

echo; echo "✓ All checks passed"
