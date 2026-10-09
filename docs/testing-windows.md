# RegisterS — manual checklist (Windows)

Run on Windows 10 (2004+) or 11 after each installer build.

1. Install `RegisterS-Setup-<version>.exe` (SmartScreen: Ulteriori informazioni → Esegui comunque). The app starts; the list is empty.
2. REC → the window minimizes, a tray icon appears; use other apps 20 s → click the tray icon (or its menu → Interrompi registrazione). The window comes back and the file is in the list with the right duration.
3. The RegisterS window itself is not in the video (content protection).
4. System audio: play a video with sound while recording; the sound is in the file.
5. Microfono ON: speak while recording; voice and system audio are both in the file.
6. Camera frontale ON: the floating window shows the camera, can be dragged, changes size with Piccolo / Medio / Grande, and is in the video.
7. Evidenzia clic ON: a yellow dot follows the mouse and pulses on every click; it is in the video and disappears when the recording stops.
8. File format: `.mp4` in `Video\RegisterS` that plays in the Windows player (if the PC cannot encode H.264 the app falls back to `.webm`).
9. Editor: Inizio qui / Fine qui / Rimuovi twice → both ranges hatched, play skips them, Annulla restores; dragging a handle shows the frame under it.
10. Pallino: click the video at two moments → dots appear, ticks on the timeline; export → dots in the video at the right moment.
11. Export each quality: duration matches "Durata finale", sizes decrease; Mostra nella cartella opens Explorer on the file.
12. Comprimi from the list on an untouched recording.
13. Close the app while recording: the file up to that point is in the list at the next start.
14. Finestra: REC → pick a window from the previews → only that window is recorded; the hint about camera and dot is shown when they are on.
15. Area: REC → drag a rectangle (Esc cancels) → the video shows exactly that part of the screen and is not black; the tray Stop works while the app is minimized.
16. Linux (AppImage): `chmod +x`, start, record full screen; on Wayland the system asks which screen/window to share.
