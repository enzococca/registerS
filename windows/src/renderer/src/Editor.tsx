import { useCallback, useEffect, useRef, useState } from 'react'
import { EditModel, type TimeRange } from '@shared/editModel'
import { formatDuration } from '@shared/format'
import { tapAppearance, tapDiameter, type TapMark } from '@shared/tapMark'
import type { RecordingFile } from '@shared/types'
import ExportSheet from './ExportSheet'
import Timeline from './Timeline'
import { realDuration, seekTo } from './media'
import { t } from './strings'

const THUMBS = 14

export default function Editor({ file, onBack }: { file: RecordingFile; onBack: () => void }): React.JSX.Element {
  const video = useRef<HTMLVideoElement>(null)
  const [model, setModel] = useState(() => new EditModel(0))
  const [selection, setSelection] = useState<TimeRange>({ start: 0, end: 0 })
  const [currentTime, setCurrentTime] = useState(0)
  const [isPlaying, setPlaying] = useState(false)
  const [marks, setMarks] = useState<TapMark[]>([])
  const [isMarking, setMarking] = useState(false)
  const [history, setHistory] = useState<('cut' | 'mark')[]>([]) // one undo stack for cuts and dots
  const [thumbnails, setThumbnails] = useState<string[]>([])
  const [frame, setFrame] = useState({ width: 0, height: 0 })
  const [showExport, setShowExport] = useState(false)
  const modelRef = useRef(model)
  modelRef.current = model
  const duration = model.duration

  // Load: real duration, initial selection, timeline thumbnails.
  useEffect(() => {
    let alive = true
    void (async () => {
      const v = video.current!
      const d = file.duration ?? (await realDuration(v))
      if (!alive) return
      setModel(new EditModel(d))
      setSelection({ start: 0, end: Math.min(5, d) })
      const probe = document.createElement('video')
      probe.crossOrigin = 'anonymous'
      probe.muted = true
      probe.src = file.url
      await new Promise<void>((r) => probe.addEventListener('loadeddata', () => r(), { once: true }))
      const c = document.createElement('canvas')
      c.height = 144
      c.width = Math.max(2, Math.round((144 * probe.videoWidth) / Math.max(1, probe.videoHeight)))
      const out: string[] = []
      for (let i = 0; i < THUMBS && alive; i++) {
        await seekTo(probe, (d * (i + 0.5)) / THUMBS)
        c.getContext('2d')!.drawImage(probe, 0, 0, c.width, c.height)
        out.push(c.toDataURL('image/jpeg', 0.6))
        setThumbnails([...out])
      }
      probe.removeAttribute('src')
      probe.load()
    })()
    return () => {
      alive = false
    }
  }, [file])

  // Playhead; while playing, removed ranges are skipped so the preview shows the result.
  useEffect(() => {
    let raf = 0
    const tick = (): void => {
      const v = video.current
      if (v && !v.seeking) {
        const m = modelRef.current
        setCurrentTime(v.currentTime)
        if (!v.paused && m.isRemoved(v.currentTime)) {
          const next = m.nextKeptStart(v.currentTime)
          if (next !== undefined) v.currentTime = next
          else v.pause()
        }
      }
      raf = requestAnimationFrame(tick)
    }
    raf = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(raf)
  }, [])

  const seek = useCallback((time: number) => {
    const v = video.current!
    const c = Math.min(Math.max(0, time), modelRef.current.duration)
    v.currentTime = c
    setCurrentTime(c)
  }, [])

  const togglePlay = (): void => {
    const v = video.current!
    if (!v.paused) return v.pause()
    if (currentTime >= duration - 0.05) seek(0)
    if (model.isRemoved(v.currentTime)) seek(model.nextKeptStart(v.currentTime) ?? 0)
    void v.play()
  }

  const markStart = (): void => {
    const start = Math.min(currentTime, duration - 0.2)
    setSelection({ start, end: selection.end < start + 0.2 ? Math.min(duration, start + 0.2) : selection.end })
  }
  const markEnd = (): void => {
    const end = Math.max(currentTime, 0.2)
    setSelection({ start: selection.start > end - 0.2 ? Math.max(0, end - 0.2) : selection.start, end })
  }
  const removeSelection = (): void => {
    const next = model.remove(selection)
    if (next !== model) setHistory([...history, 'cut'])
    setModel(next)
    let sel = { start: selection.end, end: Math.min(duration, selection.end + 5) }
    if (sel.end - sel.start < 0.2) sel = { start: 0, end: Math.min(5, duration) }
    setSelection(sel)
    seek(next.nextKeptStart(selection.end) ?? selection.end)
  }
  const undo = (): void => {
    const last = history[history.length - 1]
    if (last === 'cut') setModel(model.undo())
    if (last === 'mark') setMarks(marks.slice(0, -1))
    setHistory(history.slice(0, -1))
  }
  const addMark = (e: React.MouseEvent<HTMLDivElement>): void => {
    const r = e.currentTarget.getBoundingClientRect()
    video.current!.pause()
    const clamp = (v: number): number => Math.min(Math.max(v, 0), 1)
    setMarks([...marks, { id: crypto.randomUUID(), time: currentTime, x: clamp((e.clientX - r.left) / r.width), y: clamp((e.clientY - r.top) / r.height) }])
    setHistory([...history, 'mark'])
  }

  const dotSize = tapDiameter(frame.width, frame.height)
  return (
    <div className="editor">
      <div className="bar">
        <button className="link" onClick={onBack}>‹ {t.back}</button>
        <strong>{new Date(file.mtime).toLocaleString()}</strong>
      </div>
      <div className="stage">
        <div className="player">
          <video
            ref={video}
            src={file.url}
            crossOrigin="anonymous"
            preload="auto"
            onPlay={() => setPlaying(true)}
            onPause={() => setPlaying(false)}
            onLoadedMetadata={(e) => setFrame({ width: e.currentTarget.clientWidth, height: e.currentTarget.clientHeight })}
          />
          {/* Sits exactly on the picture, so 0…1 positions match the video. */}
          <div
            className={`marks ${isMarking ? 'marking' : ''}`}
            onClick={isMarking ? addMark : undefined}
            ref={(el) => {
              if (el && (el.clientWidth !== frame.width || el.clientHeight !== frame.height)) setFrame({ width: el.clientWidth, height: el.clientHeight })
            }}
          >
            {marks.map((m) => {
              const a = tapAppearance(currentTime - m.time)
              return a ? (
                <span
                  key={m.id}
                  className="tap"
                  style={{ left: `${m.x * 100}%`, top: `${m.y * 100}%`, width: dotSize, height: dotSize, opacity: a.alpha, transform: `translate(-50%, -50%) scale(${a.scale})` }}
                />
              ) : null
            })}
          </div>
        </div>
      </div>
      <div className="line">
        <button className="round" onClick={togglePlay} aria-label={isPlaying ? t.pause : t.play}>{isPlaying ? '❚❚' : '▶'}</button>
        <span className="mono dim">
          {formatDuration(currentTime)} / {formatDuration(duration)}
        </span>
        <span className="grow" />
        <span className="mono">
          {t.finalDuration}: {formatDuration(model.keptDuration)}
        </span>
      </div>
      {isMarking && <small className="dim">{t.dotHint}</small>}
      <Timeline
        model={model}
        selection={selection}
        currentTime={currentTime}
        marks={marks}
        thumbnails={thumbnails}
        onScrub={seek}
        onSelection={(s, moved) => {
          setSelection(s)
          video.current!.pause()
          seek(moved === 'start' ? s.start : s.end) // show the frame under the handle
        }}
      />
      <div className="line">
        <button onClick={markStart}>{t.markStart}</button>
        <button onClick={markEnd}>{t.markEnd}</button>
        <span className="grow" />
        <span className="mono dim">
          {t.selection}: {formatDuration(selection.end - selection.start)}
        </span>
      </div>
      <div className="line">
        <button className="danger-fill" onClick={removeSelection}>{t.remove}</button>
        <button onClick={undo} disabled={history.length === 0}>{t.undo}</button>
        <span className="grow" />
        <button className={isMarking ? 'yellow' : ''} aria-pressed={isMarking} onClick={() => setMarking(!isMarking)}>{t.dot}</button>
        <button className="primary" disabled={model.kept.length === 0} onClick={() => (video.current!.pause(), setShowExport(true))}>{t.export}</button>
      </div>
      {showExport && <ExportSheet file={file} kept={model.kept} marks={marks} onClose={() => setShowExport(false)} />}
    </div>
  )
}
