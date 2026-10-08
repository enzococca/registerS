/** MediaRecorder container: MP4 (H.264 + AAC) where Chromium can encode it, WebM otherwise. */
export function pickRecorderType(): { mimeType: string; ext: 'mp4' | 'webm' } {
  const candidates = [
    'video/mp4;codecs=avc1.640028,mp4a.40.2',
    'video/mp4;codecs=avc1.42E01F,mp4a.40.2',
    'video/mp4',
    'video/webm;codecs=vp9,opus',
    'video/webm;codecs=vp8,opus',
    'video/webm'
  ]
  const mimeType = candidates.find((c) => MediaRecorder.isTypeSupported(c)) ?? ''
  return { mimeType, ext: mimeType.startsWith('video/mp4') ? 'mp4' : 'webm' }
}

/** Appends MediaRecorder chunks to a file sink in order; `flush` resolves when everything is on disk. */
export function chunkWriter(sink: number): { push(blob: Blob): void; flush(): Promise<void> } {
  let chain: Promise<void> = Promise.resolve()
  return {
    push(blob) {
      if (!blob.size) return
      chain = chain.then(async () => window.api.writeSink(sink, new Uint8Array(await blob.arrayBuffer()))).catch((e) => console.error('write', e))
    },
    flush: () => chain
  }
}

export function once(target: EventTarget, event: string): Promise<void> {
  return new Promise((resolve) => target.addEventListener(event, () => resolve(), { once: true }))
}

export async function seekTo(video: HTMLVideoElement, time: number): Promise<void> {
  if (Math.abs(video.currentTime - time) < 0.001 && !video.seeking) return
  const done = once(video, 'seeked')
  video.currentTime = time
  await done
}

/** Files written by MediaRecorder may report an infinite duration until the player has scanned to the end. */
export async function realDuration(video: HTMLVideoElement): Promise<number> {
  if (video.readyState < 1) await once(video, 'loadedmetadata')
  if (Number.isFinite(video.duration) && video.duration > 0) return video.duration
  await new Promise<void>((resolve) => {
    const check = (): void => {
      if (Number.isFinite(video.duration) && video.duration > 0) {
        video.removeEventListener('durationchange', check)
        video.removeEventListener('timeupdate', check)
        resolve()
      }
    }
    video.addEventListener('durationchange', check)
    video.addEventListener('timeupdate', check)
    video.currentTime = 1e9
    setTimeout(resolve, 8000)
  })
  const d = Number.isFinite(video.duration) ? video.duration : 0
  await seekTo(video, 0)
  return d
}
