import { useCallback, useEffect, useRef, useState } from 'react'
import { formatBytes, formatDuration } from '@shared/format'
import { DEFAULT_SETTINGS, type AreaRect, type CameraSize, type CaptureMode, type RecordingFile, type Settings, type WindowSource } from '@shared/types'
import ExportSheet from './ExportSheet'
import { startRecording, type ActiveRecording } from './recording'
import { t } from './strings'

const MIN_FREE_BYTES = 500 * 1024 * 1024
const SIZES: [CameraSize, string][] = [
  ['small', t.sizeSmall],
  ['medium', t.sizeMedium],
  ['large', t.sizeLarge]
]

const MODES: [CaptureMode, string][] = [
  ['screen', t.captureScreen],
  ['window', t.captureWindow],
  ['area', t.captureArea]
]

export default function Home({ onOpen, visible }: { onOpen: (f: RecordingFile) => void; visible: boolean }): React.JSX.Element {
  const [settings, setSettings] = useState<Settings>(DEFAULT_SETTINGS)
  const [recordings, setRecordings] = useState<RecordingFile[]>([])
  const [isRecording, setRecording] = useState(false)
  const [busy, setBusy] = useState(false)
  const [elapsed, setElapsed] = useState(0)
  const [message, setMessage] = useState<string | null>(null)
  const [compress, setCompress] = useState<RecordingFile | null>(null)
  /** Windows offered in the picker; null = picker closed. */
  const [windows, setWindows] = useState<WindowSource[] | null>(null)
  const active = useRef<ActiveRecording | null>(null)

  const reload = useCallback(() => window.api.listRecordings().then(setRecordings), [])
  const update = (patch: Partial<Settings>): void => {
    const next = { ...settings, ...patch }
    setSettings(next)
    void window.api.setSettings(next)
  }

  useEffect(() => {
    void window.api.getSettings().then((s) => {
      // The camera window does not survive a restart: start with it off.
      setSettings({ ...s, cameraEnabled: false })
    })
    void reload()
  }, [reload])
  useEffect(() => {
    if (visible) void reload()
  }, [visible, reload])
  useEffect(() => {
    if (!isRecording) return
    const started = Date.now()
    const id = setInterval(() => setElapsed((Date.now() - started) / 1000), 500)
    return () => clearInterval(id)
  }, [isRecording])

  const ended = useCallback(async () => {
    active.current = null
    setRecording(false)
    await window.api.recordingEnded()
    await reload()
  }, [reload])

  const stop = useCallback(async () => {
    if (!active.current) return
    setBusy(true)
    try {
      await active.current.stop()
    } catch (e) {
      setMessage(`${t.recordingFailed}: ${(e as Error).message}`)
    }
    await ended()
    setBusy(false)
  }, [ended])

  /** REC pressed: full screen starts right away, the other two modes first ask what to record. */
  const start = async (): Promise<void> => {
    if ((await window.api.freeBytes()) < MIN_FREE_BYTES) return setMessage(t.lowSpace)
    if (settings.captureMode === 'window') return setWindows(await window.api.listWindows())
    if (settings.captureMode === 'area') {
      const area = await window.api.pickArea()
      if (area) await begin({ area })
      return
    }
    await begin({})
  }

  const begin = async (what: { windowId?: string; area?: AreaRect }): Promise<void> => {
    setBusy(true)
    try {
      await window.api.setCaptureSource(what.windowId ?? null)
      // The dot is its own window: it cannot be in a single-window capture, so it would only be in the way.
      if (settings.clicksEnabled && !what.windowId) await window.api.showDot()
      active.current = await startRecording({
        mic: settings.micEnabled,
        area: what.area,
        onMicDenied: () => setMessage(t.micDenied),
        onSystemStop: () => {
          setMessage(t.stoppedBySystem)
          void ended()
        }
      })
      setElapsed(0)
      setRecording(true)
      await window.api.recordingStarted()
    } catch (e) {
      await window.api.hideDot()
      const err = e as Error
      setMessage(err.name === 'NotAllowedError' ? t.screenDenied : `${t.recordingFailed}: ${err.message}`)
    } finally {
      setBusy(false)
    }
  }

  // Stop from the tray icon while the window is minimized.
  useEffect(() => window.api.onStopRequest(() => void stop()), [stop])

  const setCamera = async (on: boolean, size = settings.cameraSize): Promise<void> => {
    if (!on) {
      await window.api.hideCamera()
      return update({ cameraEnabled: false })
    }
    if (await window.api.showCamera(size)) update({ cameraEnabled: true, cameraSize: size })
    else setMessage(t.cameraDenied)
  }

  return (
    <div className="home">
      <header>
        <button
          className={`rec ${isRecording ? 'on' : ''}`}
          disabled={busy}
          aria-label={isRecording ? t.stopRecording : t.tapToRecord}
          onClick={() => void (isRecording ? stop() : start())}
        >
          <span />
        </button>
        <p className="status">{isRecording ? `${t.recordingInProgress} ${formatDuration(elapsed)}` : t.tapToRecord}</p>
        <div className="segmented">
          {MODES.map(([mode, label]) => (
            <button key={mode} className={settings.captureMode === mode ? 'sel' : ''} disabled={isRecording} onClick={() => update({ captureMode: mode })}>
              {label}
            </button>
          ))}
        </div>
        {settings.captureMode === 'window' && (settings.cameraEnabled || settings.clicksEnabled) && <small>{t.windowModeHint}</small>}
        <div className="chips">
          <Chip label={t.microphone} on={settings.micEnabled} disabled={isRecording} onChange={(v) => update({ micEnabled: v })} />
          <Chip label={t.frontCamera} on={settings.cameraEnabled} disabled={isRecording} onChange={(v) => void setCamera(v)} />
          <Chip label={t.highlightClicks} on={settings.clicksEnabled} disabled={isRecording} onChange={(v) => update({ clicksEnabled: v })} />
        </div>
        {settings.cameraEnabled && (
          <div className="sizes">
            <small>{t.cameraWindowSize}</small>
            <div className="segmented">
              {SIZES.map(([size, label]) => (
                <button key={size} className={settings.cameraSize === size ? 'sel' : ''} onClick={() => void setCamera(true, size)}>
                  {label}
                </button>
              ))}
            </div>
          </div>
        )}
      </header>
      {recordings.length === 0 ? (
        <div className="empty">
          <strong>{t.noRecordings}</strong>
          <span>{t.noRecordingsHint}</span>
        </div>
      ) : (
        <ul className="list">
          {recordings.map((f) => (
            <li key={f.name}>
              <button className="row" onClick={() => onOpen(f)}>
                <video src={`${f.url}#t=0.5`} preload="metadata" muted />
                <span className="meta">
                  <strong>
                    {new Date(f.mtime).toLocaleString()} {f.isExport && <em>{t.exportTag}</em>}
                  </strong>
                  <span>
                    {f.duration !== null ? `${formatDuration(f.duration)} · ` : ''}
                    {formatBytes(f.size)}
                  </span>
                </span>
              </button>
              <button className="link" onClick={() => setCompress(f)}>{t.compress}</button>
              <button className="link" onClick={() => void window.api.reveal(f.name)}>{t.showInFolder}</button>
              <button className="link danger" onClick={() => void window.api.deleteRecording(f.name).then(reload)}>{t.delete}</button>
            </li>
          ))}
        </ul>
      )}
      {compress && <ExportSheet file={compress} kept={null} marks={[]} onClose={() => (setCompress(null), void reload())} />}
      {windows && (
        <div className="backdrop">
          <div className="sheet" role="dialog" aria-modal="true">
            <div className="sheet-head">
              <strong>{t.pickWindow}</strong>
              <button className="link" onClick={() => setWindows(null)}>{t.cancel}</button>
            </div>
            {windows.length === 0 && <small>{t.noWindows}</small>}
            <div className="windows">
              {windows.map((w) => (
                <button key={w.id} onClick={() => (setWindows(null), void begin({ windowId: w.id }))}>
                  <img src={w.thumbnail} alt="" />
                  <span>{w.name}</span>
                </button>
              ))}
            </div>
          </div>
        </div>
      )}
      {message && (
        <div className="toast" role="alert">
          <span>{message}</span>
          <button onClick={() => setMessage(null)}>{t.ok}</button>
        </div>
      )}
    </div>
  )
}

function Chip(p: { label: string; on: boolean; disabled: boolean; onChange: (v: boolean) => void }): React.JSX.Element {
  return (
    <button className={`chip ${p.on ? 'on' : ''}`} disabled={p.disabled} aria-pressed={p.on} onClick={() => p.onChange(!p.on)}>
      {p.label}
    </button>
  )
}
