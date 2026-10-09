import { newBaseName } from '@shared/format'
import type { AreaRect } from '@shared/types'
import { chunkWriter, cropTrack, pickRecorderType } from './media'

export interface ActiveRecording {
  /** Stops and finalizes the file. */
  stop(): Promise<void>
}

export class MicDeniedError extends Error {}

/**
 * Records the primary screen or the window set with `setCaptureSource` (the main process picks it and,
 * on Windows, adds the system audio), optionally only `area` of it,
 * optionally mixed with the microphone. Chunks go to disk every second.
 * `onSystemStop` fires when the capture ends on its own; the file is already finalized then.
 */
export async function startRecording(opts: { mic: boolean; area?: AreaRect | null; onMicDenied: () => void; onSystemStop: () => void }): Promise<ActiveRecording> {
  const screen = await navigator.mediaDevices.getDisplayMedia({ video: { frameRate: 30 }, audio: true })
  let mic: MediaStream | null = null
  if (opts.mic) {
    try {
      if (!(await window.api.askMic())) throw new MicDeniedError()
      mic = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: false, noiseSuppression: true }, video: false })
    } catch {
      opts.onMicDenied() // the recording goes on without the microphone
    }
  }

  // One audio track out of system audio + microphone.
  const picture = screen.getVideoTracks()[0]
  const tracks: MediaStreamTrack[] = [opts.area ? cropTrack(picture, opts.area) : picture]
  let audioContext: AudioContext | null = null
  if (screen.getAudioTracks().length || mic) {
    audioContext = new AudioContext()
    const out = audioContext.createMediaStreamDestination()
    if (screen.getAudioTracks().length) audioContext.createMediaStreamSource(new MediaStream(screen.getAudioTracks())).connect(out)
    if (mic) audioContext.createMediaStreamSource(mic).connect(out)
    tracks.push(...out.stream.getAudioTracks())
  }

  const { mimeType, ext } = pickRecorderType()
  const sink = await window.api.openSink('recording', newBaseName(), ext)
  const writer = chunkWriter(sink)
  const recorder = new MediaRecorder(new MediaStream(tracks), { mimeType, videoBitsPerSecond: 8_000_000, audioBitsPerSecond: 128_000 })
  const startedAt = performance.now()
  let finished: Promise<void> | null = null

  recorder.ondataavailable = (e) => writer.push(e.data)
  const finish = (): Promise<void> => {
    finished ??= (async () => {
      const duration = (performance.now() - startedAt) / 1000
      if (recorder.state !== 'inactive') {
        const stopped = new Promise<void>((r) => recorder.addEventListener('stop', () => r(), { once: true }))
        recorder.stop()
        await stopped
      }
      await writer.flush()
      for (const s of [screen, mic]) s?.getTracks().forEach((t) => t.stop())
      await audioContext?.close()
      await window.api.closeSink(sink, { duration })
    })()
    return finished
  }
  // The capture can end without us (display unplugged, session locked…): keep what was recorded.
  screen.getVideoTracks()[0].addEventListener('ended', () => {
    if (!finished) void finish().then(opts.onSystemStop)
  })
  recorder.start(1000)
  return { stop: finish }
}
