#!/bin/bash
# Archive Nightlock and upload it to App Store Connect / TestFlight.
# Usage: scripts/testflight.sh            (archive + upload)
#        scripts/testflight.sh --no-upload (archive + export .ipa only, to test signing)
set -euo pipefail
cd "$(dirname "$0")/.."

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

echo "✓ Done. Builds appear in App Store Connect → TestFlight after processing (~10–30 min)."
