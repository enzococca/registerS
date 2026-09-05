# RegisterS

Registratore di schermo per iPhone, iPad e Android: un tasto, due interruttori
(Microfono, Camera frontale), una lista di registrazioni. Ogni video si può
tagliare (rimuovendo più pezzi), comprimere, salvare in Foto/Galleria e condividere.

Spec: `docs/superpowers/specs/2026-09-04-registers-design.md`.

## iOS (`ios/`)

- Progetto generato con [xcodegen](https://github.com/yonaskolb/XcodeGen): `cd ios && xcodegen generate`.
- Target: `RegisterS` (app SwiftUI), `RegisterSBroadcast` (estensione ReplayKit che
  registra tutto lo schermo), `RegisterSTests`.
- Test: `xcodebuild -project RegisterS.xcodeproj -scheme RegisterS -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5)' test`
- Firma manuale con profili creati via App Store Connect API:
  `python3 ios/scripts/provision.py all` (richiede `~/.appstoreconnect/private_keys/AuthKey_<ID>.p8`
  e `~/.appstoreconnect/issuer_id`).
- TestFlight: `ios/scripts/build_testflight.sh` (archivia, esporta e carica).
  Serve la scheda app su App Store Connect (`ios/scripts/check_asc_app.sh` la verifica).
- Checklist manuale: `docs/testing.md`.

## Android (`android/`)

- `cd android && ./gradlew assembleDebug` (JDK 17+: usare quello di Android Studio).
- APK release firmato: `android/scripts/build_release.sh` (crea il keystore in
  `~/.android/registers-release.jks` la prima volta; `keystore.properties` resta fuori da git).
- Checklist manuale: `docs/testing-android.md`.
- APK su GitHub: il workflow `.github/workflows/android-release.yml` compila e firma
  l'APK a ogni tag `v*` (o su avvio manuale) e lo pubblica come release scaricabile.
  Servono i secret del repo `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`.
