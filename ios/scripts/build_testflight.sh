#!/bin/bash
# Archives RegisterS with automatic signing and uploads it to TestFlight.
set -euo pipefail
cd "$(dirname "$0")/.."
KEY_ID="${ASC_KEY_ID:-D8MBA6J23R}"
KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_${KEY_ID}.p8"
ISSUER="$(tr -d '[:space:]' < "$HOME/.appstoreconnect/issuer_id")"
BUILD_NUMBER="${BUILD_NUMBER:-$(date -u +%Y%m%d%H%M)}"
# Upload auth only (signing is manual with profiles from provision.py)
AUTH=(-authenticationKeyPath "$KEY_PATH" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ISSUER")
[ "${SKIP_PROVISION:-0}" = 1 ] || python3 scripts/provision.py store
mkdir -p build
xcodegen generate -q
rm -rf build/RegisterS.xcarchive
echo "Archiving build ${BUILD_NUMBER}..."
xcodebuild -project RegisterS.xcodeproj -scheme RegisterS -configuration Release -destination 'generic/platform=iOS' \
  -archivePath build/RegisterS.xcarchive CURRENT_PROJECT_VERSION="$BUILD_NUMBER" archive > build/archive.log 2>&1 \
  || { grep -E "error:|error " build/archive.log | head -20; exit 1; }
echo "Uploading to App Store Connect..."
xcodebuild -exportArchive -archivePath build/RegisterS.xcarchive -exportOptionsPlist scripts/ExportOptions.plist \
  -exportPath build/export "${AUTH[@]}" > build/export.log 2>&1 \
  || { grep -E "error|Error" build/export.log | head -20; exit 1; }
grep -E "Upload succeeded|EXPORT SUCCEEDED" build/export.log || tail -5 build/export.log
echo "Uploaded build ${BUILD_NUMBER}"
