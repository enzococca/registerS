#!/bin/bash
# Builds the signed release APK. Creates a local keystore on first run
# (~/.android/registers-release.jks + android/keystore.properties, both outside git).
set -euo pipefail
cd "$(dirname "$0")/.."
export JAVA_HOME="${JAVA_HOME:-/Applications/Android Studio.app/Contents/jbr/Contents/Home}"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
KS="$HOME/.android/registers-release.jks"

if [ ! -f "$KS" ] || [ ! -f keystore.properties ]; then
  mkdir -p "$(dirname "$KS")"
  PW="$(openssl rand -base64 24)"
  rm -f "$KS"
  "$JAVA_HOME/bin/keytool" -genkeypair -v -keystore "$KS" -alias registers -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass "$PW" -keypass "$PW" -dname "CN=RegisterS, O=enzo cocca, C=IT" >/dev/null 2>&1
  printf 'storeFile=%s\nstorePassword=%s\nkeyAlias=registers\nkeyPassword=%s\n' "$KS" "$PW" "$PW" > keystore.properties
  chmod 600 keystore.properties
  echo "Created keystore $KS and keystore.properties"
fi
[ -f local.properties ] || echo "sdk.dir=$SDK" > local.properties

./gradlew -q assembleRelease
APK=app/build/outputs/apk/release/app-release.apk
echo "APK: $APK ($(du -h "$APK" | cut -f1))"

ADB="$SDK/platform-tools/adb"
if [ -x "$ADB" ] && [ "$("$ADB" get-state 2>/dev/null || true)" = "device" ]; then
  "$ADB" install -r "$APK" && echo "Installed on connected device"
fi
