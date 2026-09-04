# RegisterS macOS Implementation Plan

**Spec:** `docs/superpowers/specs/2026-09-04-registers-design.md` §10.

Global constraints: macOS 15.0 deployment target, bundle id `com.enzo.registers`, team `668967U5LQ`, sandboxed, Italian base strings (same catalog), no third-party code, plain commit messages.

### Task M1: cross-platform shared code
- [x] `Shared/PlatformImage.swift`: `typealias PlatformImage = UIImage | NSImage`, `Image(platformImage:)`, `PlatformImage(cgImage:)` helper.
- [x] `RecordingStore`, `EditorViewModel`, `TimelineView`, `RecordingRow`: use `PlatformImage`.
- [x] `EditorView`/`ExportSheet`: wrap `navigationBarTitleDisplayMode`, `presentationDetents` in `#if os(iOS)`; `PhotoSaver` iOS-only, Mac uses `MacSaver`.
- [x] `AppGroup.recordingsURL`: on macOS → `Application Support/RegisterS/Recordings`.
- [x] `ToggleChip` moved to `Shared/ToggleChip.swift`; `RecordButton` shared.
- [x] iOS still builds and all 29 tests pass.

### Task M2: project target + signing
- [x] `project.yml`: target `RegisterSMac` (macOS 15.0) sources `Mac/`, `Shared/`, `RegisterS/Editor`, `RegisterS/Export`, `RegisterS/Home/RecordButton.swift`, `RegisterS/Home/RecordingRow.swift`, `RegisterS/Library`, `RegisterS/Resources`; Info.plist with usage descriptions; entitlements: app-sandbox, device.camera, device.audio-input, files.user-selected.read-write, assets.movies.read-write.
- [x] `provision.py`: profiles "RegisterS Mac Dev" (MAC_APP_DEVELOPMENT, Mac device) and "RegisterS Mac Store" (MAC_APP_STORE).
- [x] Manual signing settings per configuration as on iOS.

### Task M3: Mac app
- [x] `Mac/RegisterSMacApp.swift` (WindowGroup 520×640 + `MenuBarExtra` with Stop).
- [x] `Mac/MacHomeViewModel.swift`, `Mac/MacHomeView.swift` (same layout as iOS).
- [x] `Mac/ScreenRecorderMac.swift`: `SCShareableContent` → main display → `SCStream` + `SCRecordingOutput`; `start(micEnabled:)`, `stop() async throws -> URL`.
- [x] `Mac/CameraWindow.swift`: floating NSPanel with preview layer.
- [x] `Mac/MacSaver.swift`: copy to `~/Movies/RegisterS`, `NSSharingServicePicker`.
- [x] Build; run on this Mac; record 10 s with mic + camera window; probe the file (tracks, audio level, camera window visible in a frame).

### Task M4: TestFlight for Mac
- [x] Mac Installer Distribution certificate via API if missing (CSR with openssl, import .cer into login keychain).
- [x] `scripts/ExportOptionsMac.plist`, `scripts/build_testflight_mac.sh` (archive scheme RegisterSMac, export app-store-connect upload).
- [x] Enzo adds the macOS platform to the App Store Connect record; upload; wait for VALID.

**Status 2026-09-04:** all tasks done. Mac build 202609041750 processed on TestFlight. Mic verified (-36 dBFS with speech vs -58 dBFS silence); camera panel captured; RegisterS window excluded from capture. Fix applied: explicit AVKit.framework dependency (SwiftUI VideoPlayer crashed without it).
