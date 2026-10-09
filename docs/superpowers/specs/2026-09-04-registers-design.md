# RegisterS — Design

Date: 2026-09-04
Status: approved by Enzo (chat), implementation starts immediately.

## 1. Goal

A screen-recording app for iPhone, iPad and Android that is trivially simple to
use: one big record button, two switches, a list of recordings. Each recording
can be trimmed (remove any number of unwanted ranges), compressed, saved to the
photo library and shared. iOS build is delivered on TestFlight; Android as a
signed release APK.

## 2. Non-goals (YAGNI)

- No cloud, accounts, analytics, ads, in-app purchases.
- No live streaming.
- No drawing / annotations / text overlays.
- No multi-clip merging: one recording in, one video out.
- No Android Play Store upload (APK only).
- No "reaction" mode (recording the face after the fact).

## 3. Identity

| Item | Value |
|------|-------|
| App name | RegisterS |
| iOS bundle id | `com.enzo.registers` |
| iOS broadcast extension bundle id | `com.enzo.registers.broadcast` |
| iOS App Group | `group.com.enzo.registers` |
| Apple team | `668967U5LQ` |
| Android applicationId | `com.enzo.registers` |
| iOS deployment target | iOS 17.0 (iPhone + iPad, all orientations) |
| Android minSdk / targetSdk | 29 / 35 |
| UI languages | Italian (base), English |

## 4. User experience

### 4.1 Home screen (the only "main" screen)

- Large circular red REC button in the center top area.
- Two toggles right under it: **Microfono** and **Camera frontale**.
- Below: list of recordings (newest first), each row shows thumbnail, date,
  duration, file size. Tap → Editor. Swipe → delete.
- Nothing else. Settings are not needed: quality is chosen at export time.

### 4.2 Recording flow

**iOS**

1. Tap REC → the system broadcast picker appears (Apple requires it);
   user taps "Avvia trasmissione" → 3-second countdown → recording starts.
   The status bar / Dynamic Island turns red.
2. The user leaves the app and does whatever they want. Rotation is allowed.
3. Stop: tap the red status indicator → "Interrompi", or return to the app
   and tap the STOP button (the REC button becomes STOP while recording).
4. The new recording appears at the top of the list.

Extra entry point: because the app ships a Broadcast Upload Extension, it is
also selectable from Control Center's screen-recording long-press menu.

**Android**

1. Tap REC → system MediaProjection consent dialog → recording starts
   immediately (a persistent notification with a Stop action appears).
2. Same freedom as iOS. Rotation allowed.
3. Stop: notification Stop action, or STOP button in the app.

### 4.3 Front camera window

When the "Camera frontale" toggle is on, a small draggable window showing the
front camera floats above everything and is therefore part of the recording.

- **Android**: overlay window (`SYSTEM_ALERT_WINDOW`, "display over other
  apps"), CameraX preview, draggable, closed when recording stops.
  MediaProjection captures it because it is on screen.
- **iOS**: Picture-in-Picture window built with
  `AVPictureInPictureVideoCallViewController` fed by an `AVCaptureSession`
  with `isMultitaskingCameraAccessEnabled = true`. When the user leaves the
  app the PiP window stays on screen and the camera keeps running.
  - iPad (iOS 16+): works without special entitlement.
  - iPhone: Apple requires the entitlement
    `com.apple.developer.avfoundation.multitasking-camera-access`, granted on
    request via developer.apple.com. Until it is granted, the camera
    window on iPhone freezes when the app is backgrounded; the toggle shows
    an explanatory note on iPhone. The code path is identical.

### 4.4 Audio

- **Microfono** toggle on → the microphone track is recorded.
- App/system audio is always recorded when available:
  - iOS: ReplayKit delivers app audio and mic as separate sample buffers;
    both are written into a single AAC track after mixing (mic + app audio)
    or app audio only when mic is off.
  - Android 10+: `AudioPlaybackCaptureConfiguration` captures internal audio
    from apps that allow it; mixed with the mic (16-bit PCM sum with clipping)
    when the mic toggle is on.
- If a permission is missing the recording still proceeds without that track.

### 4.5 Orientation

Recording locks its canvas to the orientation of the first frame
(e.g. 1179×2556 portrait or 2556×1179 landscape). If the device rotates
mid-recording, subsequent frames are rotated so content stays upright and are
letterboxed into the locked canvas. No restart, no lost frames.

- iOS: the extension reads `RPVideoSampleOrientationKey` from each buffer and
  rotates through Core Image when it differs from the locked orientation.
- Android: the VirtualDisplay keeps its size; the system already scales the
  rotated screen into it (letterbox). Ok as-is.

### 4.6 Editor

Opens from a list row. One screen:

- Video player with play/pause, current time / duration.
- Timeline strip with thumbnails and a playhead; pinch/zoom not needed.
- A **selection range** with two handles (in / out). Buttons:
  - **Rimuovi** — marks the selected range as removed (shown hatched/grey).
    Repeat for as many ranges as desired. Ranges may overlap; they are merged.
  - **Annulla** — undoes the last removal.
  - **Esporta** — opens the export sheet.
- Playback skips removed ranges so the user previews the result.

Model: a recording plus an ordered list of removed `[start, end]` ranges →
the complement inside `[0, duration]` = **kept segments**. Pure, unit-tested,
shared by preview and export.

### 4.7 Export / compression sheet

Three quality choices (radio):

| Label | Max long edge | Video bitrate | Notes |
|-------|---------------|---------------|-------|
| Originale | source | source-ish (passthrough re-encode at high bitrate) | |
| Media | 1280 | 4 Mbps | default |
| Piccola | 854 | 1.5 Mbps | |

Audio: AAC 128 kbps stereo (or mono if source mono). Container MP4, H.264
(maximum device compatibility). Aspect ratio preserved.

Buttons: **Salva in Foto** (writes to photo library, then offers share) and
**Condividi** (system share sheet with the exported file). Progress bar during
export. The original recording is never modified; exports are also kept in the
list (marked "export").

"Comprimi" from the list is the same sheet with zero removed ranges.

### 4.8 Permissions asked lazily

- Microphone: when the mic toggle is first switched on.
- Camera: when the camera toggle is first switched on.
- Photos add-only: when "Salva in Foto" is pressed.
- Android additionally: notifications (13+), "display over other apps" (when
  camera toggle on), MediaProjection consent per recording.

## 5. Architecture

### 5.1 iOS (Swift 5.10, SwiftUI, iOS 17)

```
ios/
  project.yml                 # xcodegen
  RegisterS/                  # main app
    App/RegisterSApp.swift
    Home/HomeView.swift, HomeViewModel.swift, RecordButton.swift
    Recording/BroadcastController.swift    # RPSystemBroadcastPickerView wrapper + state via App Group
    Camera/CameraPiPController.swift       # AVCaptureSession + PiP video-call controller
    Library/RecordingStore.swift           # lists/deletes files in the App Group container
    Editor/EditorView.swift, EditorViewModel.swift, TimelineView.swift
    Editor/EditModel.swift                 # removed ranges → kept segments (pure)
    Export/Exporter.swift                  # AVMutableComposition + AVAssetExportSession / AVAssetWriter
    Export/ExportPreset.swift
    Export/PhotoSaver.swift
    Resources/Localizable.xcstrings, Assets.xcassets, Info.plist
  BroadcastExtension/
    SampleHandler.swift                    # RPBroadcastSampleHandler
    ScreenWriter.swift                     # AVAssetWriter, orientation lock, rotation, audio mixing
    Info.plist
  Shared/
    AppGroup.swift                         # container URL, defaults keys (isRecording, micEnabled)
    RecordingFile.swift                    # naming, metadata sidecar
  RegisterSTests/
    EditModelTests.swift, ExportPresetTests.swift, OrientationMathTests.swift
```

Key decisions:
- **Broadcast Upload Extension** (not in-app `RPScreenRecorder`) so any app
  can be recorded. The extension has a 50 MB memory ceiling: frames are
  written straight to `AVAssetWriter` with `AVAssetWriterInputPixelBufferAdaptor`;
  no buffering beyond one frame; Core Image rotation only when needed.
- The main app and the extension talk through the App Group: the extension
  reads the mic preference from shared `UserDefaults(suiteName:)` at start,
  writes `isRecording` and the current file name; the app observes with a
  Darwin notification (`CFNotificationCenter`) + polling fallback.
- Stop from the app: the app sets a `stopRequested` flag in the shared
  defaults and posts a Darwin notification; the extension finishes the file
  and calls `finishBroadcastWithError` with a user-cancel error so ReplayKit
  ends the session cleanly.
- Video codec H.264 High profile, keyframe every 2 s, bitrate ~ 8 Mbps at
  native resolution (scaled down to max 1920 long edge to stay inside the
  extension's memory and encoder budget).
- Export is writer-based for all three presets: an `AVMutableComposition`
  built from the kept segments is read with `AVAssetReader` (video output
  scaled through an `AVMutableVideoComposition` `renderSize`) and written
  with `AVAssetWriter` using the preset's H.264 bitrate and AAC audio.
  `AVAssetExportSession` is not used because it cannot set the bitrate.

### 5.2 Android (Kotlin 2.x, Jetpack Compose, Media3 Transformer)

```
android/
  settings.gradle.kts, build.gradle.kts, gradle/libs.versions.toml
  app/
    src/main/AndroidManifest.xml
    src/main/java/com/enzo/registers/
      App.kt
      ui/HomeScreen.kt, HomeViewModel.kt, RecordButton.kt
      ui/EditorScreen.kt, EditorViewModel.kt, Timeline.kt, ExportSheet.kt
      recording/RecordingService.kt        # foreground service: mediaProjection|microphone|camera
      recording/ScreenRecorder.kt          # MediaProjection + VirtualDisplay + MediaCodec + MediaMuxer
      recording/AudioMixer.kt              # AudioRecord(mic) + AudioRecord(playback capture) → AAC
      camera/CameraOverlay.kt              # WindowManager overlay with CameraX PreviewView
      library/RecordingStore.kt            # app-private Movies dir, metadata
      edit/EditModel.kt                    # removed ranges → kept segments (pure)
      export/Exporter.kt                   # Media3 Transformer composition of kept segments
      export/ExportPreset.kt
      export/GallerySaver.kt               # MediaStore insert
    src/test/java/.../EditModelTest.kt, ExportPresetTest.kt, AudioMixerTest.kt
```

Key decisions:
- Recording is done in a foreground service with types
  `mediaProjection|microphone|camera` (Android 14 requirement). The service
  owns MediaProjection, VirtualDisplay, MediaCodec (H.264 surface input),
  the audio mixer thread and MediaMuxer.
- Camera overlay lives in the same service (needs `SYSTEM_ALERT_WINDOW`), a
  `TYPE_APPLICATION_OVERLAY` window with `PreviewView`, draggable via touch.
- Export via Media3 `Transformer` with a `Composition` of one
  `EditedMediaItem` per kept segment (clipping configuration), `Presentation`
  effect for scaling, `VideoEncoderSettings` for bitrate, H.264 + AAC output.
- Release signing with a locally generated keystore stored outside git
  (`android/keystore.properties` + `*.jks` are ignored).

### 5.3 Shared edit model (both platforms, identical semantics)

```
input:  duration D, removed ranges R = [(s,e)...] with 0 ≤ s < e ≤ D
step 1: clamp, drop empty, sort by s, merge overlapping/adjacent
step 2: kept = complement of merged R in [0, D], drop segments < 0.1 s
output: kept segments [(s,e)...] in order; total kept duration
```

## 6. Error handling

- Extension/service crash or kill mid-recording: the file is written
  progressively (fragmented MP4 on iOS via `movieFragmentInterval`,
  MediaMuxer on Android finalizes on stop only, so Android additionally
  writes to a `.tmp` name and the app offers "recupera" if a `.tmp` remains
  and is playable; otherwise it is deleted).
- Missing mic/camera permission: toggle reverts off, small inline note.
- Low disk (< 500 MB free): REC shows an alert and refuses to start.
- Export failure: alert with retry; temp files cleaned.
- iPhone camera PiP without entitlement: note under the toggle, no crash.

## 7. Testing

- Unit tests (both platforms): EditModel (merging, clamping, complement,
  tiny-segment drop), ExportPreset (target size math keeps aspect, even
  dimensions), orientation math (iOS), AudioMixer sum/clip (Android).
- Manual device checklist (documented in `docs/testing.md`): portrait,
  landscape, rotate mid-recording, mic on/off, camera on/off, stop from
  status bar / notification, trim multiple ranges, each export quality,
  save to Photos, share.

## 8. Build & distribution

- iOS: `ios/scripts/build_testflight.sh` → `xcodegen generate`,
  `xcodebuild archive` with automatic signing
  (`-allowProvisioningUpdates`, App Store Connect API key from
  `~/.appstoreconnect/private_keys/AuthKey_D8MBA6J23R.p8`, issuer id read from
  `~/.appstoreconnect/issuer_id`), `xcodebuild -exportArchive` with
  `destination: upload`. Build number = UTC timestamp. Requires an app
  record for `com.enzo.registers` in App Store Connect (checked via API
  before archiving; created through the ASC website if missing).
- Android: `android/scripts/build_release.sh` → creates keystore if absent,
  `./gradlew assembleRelease`, output `android/app/build/outputs/apk/release/`,
  installs with `adb` when a device is connected.

## 9. Open risks

1. iPhone camera PiP needs Apple's entitlement (documented; iPad unaffected).
2. ReplayKit extension memory ceiling: mitigated by capping long edge at
   1920 px and avoiding buffering; verified on device.
3. Android internal-audio capture only works for apps that permit it; the
   recording still succeeds with silence for those apps.

## 10. macOS addendum (approved 2026-09-04)

Native macOS 15+ target `RegisterSMac` in the same xcodegen project, same UX
(REC button, Microfono / Camera frontale toggles, list, editor, export).

- **Recording**: ScreenCaptureKit. `SCStream` on the main display with
  `SCRecordingOutput` (H.264 MP4 written by the system), `capturesAudio` for
  system audio and `captureMicrophone` when the toggle is on. Cursor shown.
  Stop from the in-app button or the menu-bar item. Screen Recording,
  Microphone and Camera permissions are requested by macOS on first use.
- **Camera window**: floating, non-activating `NSPanel` (always on top,
  draggable, 240×180) with an `AVCaptureVideoPreviewLayer`; it is part of the
  display so ScreenCaptureKit records it. No entitlement needed.
- **Storage**: sandboxed app container `Application Support/RegisterS/Recordings`
  (no App Group on Mac: no extension). "Salva in Filmati" copies the export
  to `~/Movies` (movies read-write entitlement); "Condividi" uses the system
  share picker.
- **Shared code**: `Shared/`, `Editor/`, `Export/` are compiled into both
  targets; UIKit-only bits are isolated behind `PlatformImage` and
  `#if os(iOS)`.
- **Distribution**: TestFlight for Mac, same App Store Connect record
  (universal bundle id `com.enzo.registers`, macOS platform added by Enzo on
  the website). Profiles `MAC_APP_DEVELOPMENT` / `MAC_APP_STORE` created by
  `provision.py`; the .pkg upload needs a Mac Installer Distribution
  certificate, created through the API if missing.

## 11. Windows addendum (approved 2026-10-08)

Electron app in `windows/` (TypeScript, React, electron-vite, electron-builder).
Same UX: REC button, Microfono / Camera frontale toggles, "Evidenzia clic",
list, editor with cuts and yellow dots, export. It also runs on macOS, which
is how it is developed and smoke-tested; Windows is the shipping target.

- **Recording**: `getDisplayMedia` of the primary screen, chosen by
  `session.setDisplayMediaRequestHandler` with `audio: 'loopback'` (system
  audio, Windows only). Mic via `getUserMedia`, mixed with the system audio in
  Web Audio. `MediaRecorder` to MP4 (H.264 + AAC) when Chromium supports it,
  otherwise WebM; chunks are appended to the file as they arrive, so a crash
  keeps what was recorded. The app window is excluded from the capture
  (`setContentProtection(true)` → `WDA_EXCLUDEFROMCAPTURE`); the camera window
  and the click dot are not, so they end up in the video. While recording the
  main window minimizes and a tray icon offers Stop.
- **Camera window**: frameless, transparent, always-on-top, draggable,
  mirrored, sizes Piccolo / Medio / Grande (saved).
- **Click dot**: click-through transparent always-on-top window that follows
  the cursor (60 Hz, main process) and pulses on mouse down (global hook via
  `uiohook-napi`; without it the dot still follows the cursor).
- **Storage**: `Videos\RegisterS` (recordings and exports, exports marked
  `-export` as on the other platforms). "Salva in Foto" becomes "Mostra nella
  cartella"; no share sheet on Windows.
- **Editor / export**: the same edit model (TypeScript port, unit-tested) and
  TapMark dots. Export re-renders the kept segments through a canvas at the
  preset size and records it with `MediaRecorder` at the preset bitrate: it
  takes as long as the final video (progress shown), needs no ffmpeg.
- **Languages**: Italian base, English, by system locale.
- **Distribution**: NSIS installer for x64 built by GitHub Actions on `win-v*`
  tags (`.github/workflows/windows-release.yml`), published as its own GitHub
  release (the Android `v*` release is untouched). Unsigned: the first launch shows the SmartScreen notice
  ("Ulteriori informazioni → Esegui comunque"); documented in the README.
- **Non-goals**: code signing, auto-update, Microsoft Store.

## 12. Desktop capture modes and Linux (approved 2026-10-09)

Mac, Windows and Linux get a three-way choice above the toggles: **Schermo intero / Finestra / Area** (saved).

- **Finestra**: REC opens a picker (Mac: list with app icon and title from `SCShareableContent`; Electron:
  previews from `desktopCapturer`). Mac records with `SCContentFilter(desktopIndependentWindow:)`, Electron
  passes the chosen source to the display-media handler. Camera window and click dot are separate windows and
  are not in a single-window capture: a hint says so and the dot is not shown.
- **Area**: REC shows a dimmed full-screen overlay on the main display; drag a rectangle (min 40 pt), Esc
  cancels. Mac sets `SCStreamConfiguration.sourceRect`; Electron crops each captured frame on an
  `OffscreenCanvas` inside a `MediaStreamTrackProcessor` → `MediaStreamTrackGenerator` pipeline (a frame that
  only carries a smaller `visibleRect` is recorded black by MediaRecorder).
- **Linux**: the Electron app packaged as an x64 AppImage by the same workflow (`desktop-release.yml`, tags
  `desktop-v*`), published in the same release as the Windows installer. No system-audio loopback and no
  click pulse there (Windows-only), the dot still follows the cursor.
