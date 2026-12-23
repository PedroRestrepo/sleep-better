#!/bin/bash
# Archive Nightlock and upload it to App Store Connect / TestFlight.
# Usage: scripts/testflight.sh            (archive + upload)
#        scripts/testflight.sh --no-upload (archive + export .ipa only, to test signing)
set -euo pipefail
cd "$(dirname "$0")/.."

# The tag this upload gets, e.g. v1.1-build4, from project.yml.
version() { grep -m1 "^    $1:" project.yml | sed -E 's/.*"(.*)"/\1/'; }
TAG="v$(version MARKETING_VERSION)-build$(version CURRENT_PROJECT_VERSION)"
UPLOAD=true; [[ "${1:-}" == "--no-upload" ]] && UPLOAD=false
if $UPLOAD; then
  # The tag must point at exactly the code that was built.
  [[ -z "$(git status --porcelain)" ]] || { echo "Commit your changes first (the build is tagged)."; exit 1; }
  if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
    echo "$TAG already exists. Bump CURRENT_PROJECT_VERSION in project.yml first."; exit 1
  fi
fi

BUILD_DIR=build/release
ARCHIVE="$BUILD_DIR/Nightlock.xcarchive"
OPTIONS=scripts/ExportOptions.plist
rm -rf "$BUILD_DIR"; mkdir -p "$BUILD_DIR"

if [[ "${1:-}" == "--no-upload" ]]; then
  sed 's#<string>upload</string>#<string>export</string>#' "$OPTIONS" > "$BUILD_DIR/ExportOptions.plist"
  OPTIONS="$BUILD_DIR/ExportOptions.plist"
fi

echo "▸ Archiving…"
xcodebuild -project Nightlock.xcodeproj -scheme Nightlock -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  -allowProvisioningUpdates archive | grep -E "error:|warning: |ARCHIVE" || true
[[ -d "$ARCHIVE" ]] || { echo "Archive failed"; exit 1; }

echo "▸ Exporting${1:+ (no upload)}…"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist "$OPTIONS" \
  -exportPath "$BUILD_DIR/export" -allowProvisioningUpdates

if $UPLOAD; then
  git tag -a "$TAG" -m "TestFlight $TAG"
  git push -q origin "$TAG"
  echo "▸ Tagged this commit $TAG (git show $TAG)"
fi

echo "✓ Done. Builds appear in App Store Connect → TestFlight after processing (~10–30 min)."
