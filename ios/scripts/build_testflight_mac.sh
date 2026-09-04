#!/bin/bash
# Archives the macOS RegisterS app with manual signing and uploads it to TestFlight (Mac App Store).
set -euo pipefail
cd "$(dirname "$0")/.."
KEY_ID="${ASC_KEY_ID:-D8MBA6J23R}"
KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_${KEY_ID}.p8"
ISSUER="$(tr -d '[:space:]' < "$HOME/.appstoreconnect/issuer_id")"
BUILD_NUMBER="${BUILD_NUMBER:-$(date -u +%Y%m%d%H%M)}"
AUTH=(-authenticationKeyPath "$KEY_PATH" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ISSUER")
[ "${SKIP_PROVISION:-0}" = 1 ] || python3 scripts/provision.py mac
mkdir -p build
xcodegen generate -q
rm -rf build/RegisterSMac.xcarchive
echo "Archiving Mac build ${BUILD_NUMBER}..."
xcodebuild -project RegisterS.xcodeproj -scheme RegisterSMac -configuration Release -destination 'generic/platform=macOS' \
  -archivePath build/RegisterSMac.xcarchive CURRENT_PROJECT_VERSION="$BUILD_NUMBER" archive > build/archive-mac.log 2>&1 \
  || { grep -E "error:|error " build/archive-mac.log | head -20; exit 1; }
echo "Uploading to App Store Connect..."
xcodebuild -exportArchive -archivePath build/RegisterSMac.xcarchive -exportOptionsPlist scripts/ExportOptionsMac.plist \
  -exportPath build/export-mac "${AUTH[@]}" > build/export-mac.log 2>&1 \
  || { grep -E "error|Error" build/export-mac.log | head -20; exit 1; }
grep -E "Upload succeeded|EXPORT SUCCEEDED" build/export-mac.log || tail -5 build/export-mac.log
echo "Uploaded Mac build ${BUILD_NUMBER}"
