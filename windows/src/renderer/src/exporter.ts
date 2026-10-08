import type { TimeRange } from '@shared/editModel'
import { outputSize, videoBitrate, AUDIO_BITRATE, type ExportPreset } from '@shared/exportPreset'
import { drawTapMarks, exportedTime, tapAppearance, type TapMark } from '@shared/tapMark'
import type { RecordingFile } from '@shared/types'
import { chunkWriter, once, pickRecorderType, realDuration, seekTo } from './media'

export class ExportCancelled extends Error {}

/**
 * Re-renders the kept segments at the preset size and bitrate: the source plays into a canvas (dots
 * drawn on top) and the canvas is recorded. Takes as long as the final video.
 */
export function runExport(opts: {
  file: RecordingFile
  /** null = the whole recording */
  kept: TimeRange[] | null
  marks: TapMark[]
  preset: ExportPreset
  onProgress: (p: number) => void
}): { done: Promise<string>; cancel: () => void } {
  let cancelled = false
  const done = (async (): Promise<string> => {
    const video = document.createElement('video')
    video.crossOrigin = 'anonymous'
    video.preload = 'auto'
    video.src = opts.file.url
    // In the page (invisible) so frames keep being presented while it plays.
    video.style.cssText = 'position:fixed;left:0;top:0;width:2px;height:2px;opacity:0.01;pointer-events:none'
    document.body.appendChild(video)
    let audioContext: AudioContext | null = null
    let sink: number | null = null
    try {
      const sourceDuration = opts.file.duration ?? (await realDuration(video))
      if (video.readyState < 1) await once(video, 'loadedmetadata')
      const kept = opts.kept ?? [{ start: 0, end: sourceDuration }]
      const total = kept.reduce((s, r) => s + (r.end - r.start), 0)
      if (total <= 0 || !video.videoWidth) throw new Error('empty')

      const size = outputSize(opts.preset, { width: video.videoWidth, height: video.videoHeight })
      const canvas = document.createElement('canvas')
      canvas.width = size.width
      canvas.height = size.height
      const ctx = canvas.getContext('2d')!
      const dots = opts.marks.flatMap((m) => {
        const start = exportedTime(kept, m.time)
        return start === null ? [] : [{ start, mark: m }]
      })
      const draw = (exportedNow: number): void => {
        ctx.drawImage(video, 0, 0, size.width, size.height)
        const visible = dots.filter((d) => tapAppearance(exportedNow - d.start)).map((d) => ({ mark: d.mark, age: exportedNow - d.start }))
        if (visible.length) drawTapMarks(ctx, size.width, size.height, visible)
      }

      // The element's audio goes to the recorder only, not to the speakers.
      audioContext = new AudioContext()
      const audioOut = audioContext.createMediaStreamDestination()
      audioContext.createMediaElementSource(video).connect(audioOut)
      const stream = new MediaStream([...canvas.captureStream(30).getVideoTracks(), ...audioOut.stream.getAudioTracks()])

      const { mimeType, ext } = pickRecorderType()
      const sourceBitrate = sourceDuration > 0 ? (opts.file.size * 8) / sourceDuration : null
      const recorder = new MediaRecorder(stream, { mimeType, videoBitsPerSecond: videoBitrate(opts.preset, sourceBitrate), audioBitsPerSecond: AUDIO_BITRATE })
      sink = await window.api.openSink('export', opts.file.base, ext)
      const writer = chunkWriter(sink)
      recorder.ondataavailable = (e) => writer.push(e.data)

      let before = 0
      for (const seg of kept) {
        if (cancelled) break
        await seekTo(video, seg.start)
        draw(before)
        await video.play()
        await new Promise<void>((resolve) => {
          const step = (): void => {
            const now = video.currentTime
            if (cancelled || video.ended || now >= seg.end - 0.005) return resolve()
            // Record only once the piece is really playing, or each cut would add a moment of frozen picture.
            if (recorder.state === 'inactive') recorder.start(1000)
            else if (recorder.state === 'paused') recorder.resume()
            draw(before + Math.max(0, now - seg.start))
            opts.onProgress(Math.min(0.99, (before + now - seg.start) / total))
            video.requestVideoFrameCallback(step)
          }
          video.requestVideoFrameCallback(step)
          // Safety net if no more frames are presented near the end of the file.
          video.addEventListener('ended', () => resolve(), { once: true })
        })
        video.pause()
        if (recorder.state === 'recording') recorder.pause() // nothing is recorded while seeking to the next piece
        before += seg.end - seg.start
      }

      if (recorder.state === 'inactive') throw new Error('empty')
      const stopped = once(recorder, 'stop')
      recorder.stop()
      await stopped
      await writer.flush()
      if (cancelled) throw new ExportCancelled()
      const path = await window.api.closeSink(sink, { duration: total })
      sink = null
      opts.onProgress(1)
      return path!
    } finally {
      if (sink !== null) await window.api.closeSink(sink, null)
      video.pause()
      video.removeAttribute('src')
      video.load()
      video.remove()
      await audioContext?.close()
    }
  })()
  return { done, cancel: () => (cancelled = true) }
}
