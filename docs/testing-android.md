# RegisterS — Android manual test checklist

Build and install the release APK:

```bash
android/scripts/build_release.sh        # creates the keystore on first run, then assembleRelease
# APK: android/app/build/outputs/apk/release/app-release.apk (installed automatically if a device is connected)
```

Debug build on the emulator/device:

```bash
cd android
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
./gradlew installDebug
adb shell am start -n com.enzo.registers/.MainActivity
```

Unit tests: `./gradlew testDebugUnitTest` (EditModel, ExportPreset, AudioMixer, RecordingNames).

## Recording

- [ ] First REC: notification permission (13+), microphone permission (needed for internal audio too), then the system "Start recording" consent → recording starts, persistent notification with **Stop** appears, the REC button becomes a STOP square.
- [ ] Portrait recording of another app (leave RegisterS, use any app, return).
- [ ] Landscape recording: rotate before tapping REC; the file is landscape.
- [ ] Rotate mid-recording: content stays upright and letterboxed in the locked canvas, no restart.
- [ ] **Microfono** on: your voice is in the file. Off: only app/system audio (where the source app allows capture).
- [ ] Mic permission denied: toggle reverts off with a note, recording still works.
- [ ] **Camera frontale** on: "display over other apps" is requested once; a draggable front-camera window floats above every app and is visible in the recording. It disappears when the recording stops.
- [ ] Camera permission denied: toggle reverts off with a note.
- [ ] Stop from the notification action.
- [ ] Stop from the in-app STOP button.
- [ ] Stop from the system cast/record chip ("Stop sharing"): the file is still finalised.
- [ ] After stop the new row appears at the top with thumbnail, date, duration and size.
- [ ] Low storage (< 500 MB free): REC shows the "Spazio insufficiente" alert and refuses to start.

## Library

- [ ] Tap a row → editor.
- [ ] Swipe a row → deleted.
- [ ] Long-press a row → **Comprimi** (export sheet for the whole recording) / **Elimina**.
- [ ] Exports appear in the list with the "export" tag.

## Editor

- [ ] Video plays/pauses; time and duration are shown.
- [ ] Drag the two handles, tap **Rimuovi**: the range turns hatched, "Durata finale" decreases.
- [ ] Remove a second, non-adjacent range; then an overlapping one: they merge.
- [ ] Playback skips every removed range; scrubbing into a removed range while playing jumps to the next kept part.
- [ ] **Annulla** restores the last removal (repeatable).
- [ ] Handles at the very start/end are draggable with gesture navigation enabled.

## Export

- [ ] **Originale**: same resolution as the source, ~8 Mbps or more.
- [ ] **Media**: long edge 1280, 4 Mbps.
- [ ] **Piccola**: long edge 854, 1.5 Mbps.
- [ ] Portrait source stays portrait; aspect ratio preserved; dimensions even.
- [ ] Progress bar advances; closing the sheet during export cancels it and leaves no partial file.
- [ ] **Salva in Galleria**: the file appears in Movies/RegisterS in the Gallery/Photos app.
- [ ] **Condividi**: the system share sheet offers the MP4 to other apps.
- [ ] Export failure shows an error with **Riprova**.

## Localisation

- [ ] Device in Italian: all strings Italian. Device in English: English.
- "Mostra tocchi" chip: opens the explanation, then Developer options (or About phone when they are still hidden); back in the app the chip is selected once the system "Show taps" is on, and the taps are visible in the recording.
