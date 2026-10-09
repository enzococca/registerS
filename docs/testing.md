# RegisterS — manual device checklist (iOS)

Run on iPhone and iPad after each TestFlight build.

1. Portrait: REC → Avvia trasmissione → use another app 20 s → stop from the red status indicator. File appears in the list with correct duration.
2. Landscape: rotate before REC; the recording is landscape.
3. Rotate mid-recording: content stays upright, letterboxed into the initial canvas.
4. Microfono ON: speak while recording; export and check the voice is present and in sync (offset from `<name>.json`).
5. Camera frontale ON (iPad): leave the app → floating window stays on screen, shows a *live* image (not black) and appears in the recording; come back to the app → the preview is inline again.
6. Camera frontale ON (iPhone, iOS 18+): same as iPad thanks to the `voip` background mode — floating window with a live image. With REC running the window floats immediately, also when RegisterS is only covered by another window (iPadOS windowed multitasking).
7. Stop from the app: return to RegisterS → STOP button → "Video salvato in RegisterS" → file listed.
8. Editor: open a recording, mark "Inizio qui"/"Fine qui", Rimuovi twice, playback skips both ranges, Annulla restores. Both removed ranges are hatched on the timeline; dragging a selection handle shows the frame under it; play from the video's own controls skips the removed ranges too.
9. Export each quality (Originale / Media / Piccola): durations match "Durata finale"; sizes decrease.
10. Salva in Foto → video in Photos; Condividi → share sheet works.
11. Comprimi from the list context menu on an untouched recording.
12. Low storage (< 500 MB): REC shows the alert.
13. Editor → Pallino: tap the video at two different moments → yellow dots appear (and as ticks on the timeline); Annulla removes the last one; export → dots are in the video at the right moment, also after a cut before them; a dot inside a removed part is not exported.
14. Mac: "Evidenzia clic" ON → while recording a yellow dot follows the mouse and pulses on click, and it is in the video; it disappears when the recording stops.
15. Mac, Finestra: REC → pick a window from the list → only that window is in the video, also after moving it or covering it with another one.
16. Mac, Area: REC → drag a rectangle (Esc cancels, nothing starts) → only that part of the screen is in the video, at the right position; camera and click dot are in it when they are inside the rectangle.
