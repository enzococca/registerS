import { useRef, useState } from 'react'
import type { TimeRange } from '@shared/editModel'
import { EXPORT_PRESETS, videoBitrate, AUDIO_BITRATE, type ExportPreset } from '@shared/exportPreset'
import { formatBytes, formatDuration } from '@shared/format'
import type { TapMark } from '@shared/tapMark'
import type { RecordingFile } from '@shared/types'
import { ExportCancelled, runExport } from './exporter'
import { t } from './strings'

const LABELS: Record<ExportPreset, [string, string]> = {
  original: [t.qualityOriginal, t.qualityOriginalSub],
  medium: [t.qualityMedium, t.qualityMediumSub],
  small: [t.qualitySmall, t.qualitySmallSub]
}

type Phase = { kind: 'choosing' } | { kind: 'exporting'; progress: number } | { kind: 'done'; path: string } | { kind: 'failed'; message: string }

/** `kept` null = whole recording (plain compression). */
export default function ExportSheet(p: { file: RecordingFile; kept: TimeRange[] | null; marks: TapMark[]; onClose: () => void }): React.JSX.Element {
  const [phase, setPhase] = useState<Phase>({ kind: 'choosing' })
  const [preset, setPreset] = useState<ExportPreset>('medium')
  const cancel = useRef<(() => void) | null>(null)
  const keptDuration = p.kept ? p.kept.reduce((s, r) => s + (r.end - r.start), 0) : p.file.duration
  const sourceBitrate = p.file.duration ? (p.file.size * 8) / p.file.duration : null

  const start = (): void => {
    setPhase({ kind: 'exporting', progress: 0 })
    const job = runExport({ file: p.file, kept: p.kept, marks: p.marks, preset, onProgress: (progress) => setPhase((ph) => (ph.kind === 'exporting' ? { kind: 'exporting', progress } : ph)) })
    cancel.current = job.cancel
    job.done.then(
      (path) => setPhase({ kind: 'done', path }),
      (e) => setPhase(e instanceof ExportCancelled ? { kind: 'choosing' } : { kind: 'failed', message: (e as Error).message === 'empty' ? t.nothingToExport : String((e as Error).message) })
    )
  }
  const close = (): void => {
    cancel.current?.()
    p.onClose()
  }

  return (
    <div className="backdrop">
      <div className="sheet" role="dialog" aria-modal="true">
        <div className="sheet-head">
          <strong>{p.kept ? t.export : t.compress}</strong>
          <button className="link" onClick={close}>{t.close}</button>
        </div>
        {phase.kind === 'choosing' && (
          <>
            <small>{t.quality}</small>
            {EXPORT_PRESETS.map((id) => (
              <button key={id} className={`option ${preset === id ? 'sel' : ''}`} onClick={() => setPreset(id)}>
                <span className="radio" />
                <span className="meta">
                  <strong>{LABELS[id][0]}</strong>
                  <span>{LABELS[id][1]}</span>
                </span>
                {keptDuration !== null && <span className="est">≈ {formatBytes(((videoBitrate(id, sourceBitrate) + AUDIO_BITRATE) / 8) * keptDuration)}</span>}
              </button>
            ))}
            {keptDuration !== null && (
              <small>
                {t.finalDuration}: {formatDuration(keptDuration)}
              </small>
            )}
            <button className="primary" onClick={start}>{t.export}</button>
          </>
        )}
        {phase.kind === 'exporting' && (
          <div className="center">
            <progress value={phase.progress} max={1} />
            <span>{t.exporting}</span>
            <strong>{Math.round(phase.progress * 100)} %</strong>
            <button className="link" onClick={() => cancel.current?.()}>{t.cancel}</button>
          </div>
        )}
        {phase.kind === 'done' && (
          <div className="center">
            <strong>{t.exportDone}</strong>
            <button className="primary" onClick={() => void window.api.reveal(phase.path)}>{t.showInFolder}</button>
          </div>
        )}
        {phase.kind === 'failed' && (
          <div className="center">
            <strong>{t.exportError}</strong>
            <span>{phase.message}</span>
            <button className="primary" onClick={() => setPhase({ kind: 'choosing' })}>{t.retry}</button>
          </div>
        )}
      </div>
    </div>
  )
}
