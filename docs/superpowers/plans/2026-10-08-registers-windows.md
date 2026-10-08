# RegisterS Windows Implementation Plan

**Spec:** `docs/superpowers/specs/2026-09-04-registers-design.md` §11.

Global constraints: Electron (current stable), TypeScript, React, electron-vite, electron-builder NSIS x64; Italian base strings, English; developed and smoke-tested on the Mac, device-tested by Enzo on Windows; plain commit messages.

### Task W1: project + shared model
- [x] `windows/` scaffold (electron-vite: main / preload / renderer), `package.json` scripts: `dev`, `build`, `test`, `dist`.
- [x] `src/shared/editModel.ts` (removed ranges → kept segments, merge, clamp, drop < 0.1 s), `src/shared/tapMark.ts` (appearance curve, exported time), `src/shared/exportPreset.ts`; vitest tests mirroring the Swift ones.
- [x] `src/shared/i18n.ts` with the Italian/English strings (same wording as Android `strings.xml`).
- [x] `build/icon.png` from `ios/scripts/make_icon.swift`; electron-builder config (appId `com.enzo.registers`, productName RegisterS, NSIS x64, artifact `RegisterS-Setup-${version}.exe`).

### Task W2: home + recording + library
- [x] Main: `recorder.ts` (display media handler with loopback audio, file sink appending chunks, tray icon with Stop, window minimize/restore, content protection on the main window).
- [x] Renderer: `Home` (REC button, Microfono / Camera frontale / Evidenzia clic chips, camera size picker, list rows with thumbnail, date, duration, size, delete), `recording.ts` (getDisplayMedia + getUserMedia mix, MediaRecorder MP4/WebM, chunk IPC).
- [x] Low-disk check (< 500 MB), lazy permission handling, error toasts.

### Task W3: camera window + click dot
- [x] `camera.ts` + `camera.html`: transparent always-on-top draggable window with mirrored `getUserMedia` video, size presets.
- [x] `clickDot.ts` + `dot.html`: click-through window following the cursor at 60 Hz; `uiohook-napi` mouse down/up → ripple animation; graceful fallback.

### Task W4: editor + export
- [x] `Editor`: video player, canvas timeline (thumbnails, hatched removed ranges, selection handles, dots), Inizio qui / Fine qui / Rimuovi / Annulla / Pallino / Esporta; playback skips removed ranges; handle drag previews the frame.
- [x] `exporter.ts`: hidden video → canvas at preset size with dots burned in → MediaRecorder at preset bitrate; progress; cancel; result row with "Mostra nella cartella".
- [x] "Comprimi" from the list = export with no cuts.

### Task W5: CI, docs, verification
- [x] `.github/workflows/windows-release.yml` (windows-latest: `npm ci`, `npm test`, `npm run dist`, publish the installer as its own release on `win-v*` tags, so the Android `v*` release is untouched).
- [x] README section, `docs/testing-windows.md` checklist.
- [x] Mac smoke test of the whole flow (record 10 s with camera + dot, cut twice, add a dot, export each preset, probe the files); Enzo tests on Windows.

**Status 2026-10-08:** code complete. On the Mac: 15 unit tests pass; `scripts/smoke.cjs` drives list → editor → two cuts → dot → export on a real 71 s recording (export 7.5 s for 7.4 s kept, H.264 854×554 + AAC, dot found at its time and position, click-dot window centred on the cursor). Not verifiable on the Mac: screen capture with system audio, the camera window, content protection and the click pulse (Windows-only hook) — covered by `docs/testing-windows.md` on Enzo's PC.
