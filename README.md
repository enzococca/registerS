# RegisterS

Registratore di schermo per iPhone, iPad, Mac, Android e Windows: un tasto, due interruttori
(Microfono, Camera frontale), una lista di registrazioni. Ogni video si può
tagliare (rimuovendo più pezzi), comprimere, salvare in Foto/Galleria e condividere.

Spec: `docs/superpowers/specs/2026-09-04-registers-design.md`.

**Scarica**: <https://enzococca.github.io/registerS/> (Windows, Linux, Android; iPhone, iPad e Mac
dall'App Store, in revisione da Apple). Privacy: <https://enzococca.github.io/registerS/privacy.html>.

## Sito (`sito/`)

`python3 sito/genera.py` costruisce in `sito/_pubblica/` la pagina di download (italiano e inglese)
e l'informativa privacy, con i link presi dalle Release. L'action `.github/workflows/sito.yml` la
pubblica su GitHub Pages a ogni modifica di `sito/` e quando finiscono i workflow dei pacchetti.
Quando l'app è approvata sull'App Store, il link va messo in `sito/genera.py` (schede `mac` e `ios`).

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

## Windows e Linux (`windows/`)

- App Electron (TypeScript + React, electron-vite). `cd windows && npm install`, poi `npm run dev` per
  provarla (gira anche su macOS), `npm test` per i test della logica condivisa.
- Registrazioni ed export in `Video\RegisterS`.
- Installer: il workflow `.github/workflows/desktop-release.yml` compila a ogni tag `desktop-v*`
  (o su avvio manuale) l'installer Windows (`RegisterS-Setup-<versione>.exe`) e l'AppImage Linux
  (`RegisterS-<versione>.AppImage`) e li pubblica nella stessa release.
  L'installer Windows non è firmato: al primo avvio Windows mostra "PC protetto da Windows" → *Ulteriori informazioni* →
  *Esegui comunque*.
- Prova automatica dell'intero flusso su una registrazione esistente:
  `npm run build && SMOKE_DIR=<cartella con videos/RegisterS/clip.mp4> npx electron scripts/smoke.cjs`.
- Checklist manuale: `docs/testing-windows.md`.
