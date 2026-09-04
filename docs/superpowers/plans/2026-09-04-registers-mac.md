# RegisterS macOS Implementation Plan

**Spec:** `docs/superpowers/specs/2026-09-04-registers-design.md` §10.

Global constraints: macOS 15.0 deployment target, bundle id `com.enzo.registers`, team `668967U5LQ`, sandboxed, Italian base strings (same catalog), no third-party code, plain commit messages.

### Task M1: cross-platform shared code
- [ ] `Shared/PlatformImage.swift`: `typealias PlatformImage = UIImage | NSImage`, `Image(platformImage:)`, `PlatformImage(cgImage:)` helper.
- [ ] `RecordingStore`, `EditorViewModel`, `TimelineView`, `RecordingRow`: use `PlatformImage`.
- [ ] `EditorView`/`ExportSheet`: wrap `navigationBarTitleDisplayMode`, `presentationDetents` in `#if os(iOS)`; `PhotoSaver` iOS-only, Mac uses `MacSaver`.
- [ ] `AppGroup.recordingsURL`: on macOS → `Application Support/RegisterS/Recordings`.
- [ ] `ToggleChip` moved to `Shared/ToggleChip.swift`; `RecordButton` shared.
- [ ] iOS still builds and all 29 tests pass.

### Task M2: project target + signing
- [ ] `project.yml`: target `RegisterSMac` (macOS 15.0) sources `Mac/`, `Shared/`, `RegisterS/Editor`, `RegisterS/Export`, `RegisterS/Home/RecordButton.swift`, `RegisterS/Home/RecordingRow.swift`, `RegisterS/Library`, `RegisterS/Resources`; Info.plist with usage descriptions; entitlements: app-sandbox, device.camera, device.audio-input, files.user-selected.read-write, assets.movies.read-write.
- [ ] `provision.py`: profiles "RegisterS Mac Dev" (MAC_APP_DEVELOPMENT, Mac device) and "RegisterS Mac Store" (MAC_APP_STORE).
- [ ] Manual signing settings per configuration as on iOS.

### Task M3: Mac app
- [ ] `Mac/RegisterSMacApp.swift` (WindowGroup 520×640 + `MenuBarExtra` with Stop).
- [ ] `Mac/MacHomeViewModel.swift`, `Mac/MacHomeView.swift` (same layout as iOS).
- [ ] `Mac/ScreenRecorderMac.swift`: `SCShareableContent` → main display → `SCStream` + `SCRecordingOutput`; `start(micEnabled:)`, `stop() async throws -> URL`.
- [ ] `Mac/CameraWindow.swift`: floating NSPanel with preview layer.
- [ ] `Mac/MacSaver.swift`: copy to `~/Movies/RegisterS`, `NSSharingServicePicker`.
- [ ] Build; run on this Mac; record 10 s with mic + camera window; probe the file (tracks, audio level, camera window visible in a frame).

### Task M4: TestFlight for Mac
- [ ] Mac Installer Distribution certificate via API if missing (CSR with openssl, import .cer into login keychain).
- [ ] `scripts/ExportOptionsMac.plist`, `scripts/build_testflight_mac.sh` (archive scheme RegisterSMac, export app-store-connect upload).
- [ ] Enzo adds the macOS platform to the App Store Connect record; upload; wait for VALID.
