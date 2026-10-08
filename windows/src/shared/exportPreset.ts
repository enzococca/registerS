export type ExportPreset = 'original' | 'medium' | 'small'
export const EXPORT_PRESETS: ExportPreset[] = ['original', 'medium', 'small']

const MAX_LONG_EDGE: Record<ExportPreset, number | null> = { original: null, medium: 1280, small: 854 }
const VIDEO_BITRATE: Record<ExportPreset, number | null> = { original: null, medium: 4_000_000, small: 1_500_000 }
export const AUDIO_BITRATE = 128_000

export interface Size {
  width: number
  height: number
}

/** Target frame size: scaled down to the preset's long edge (never up), even dimensions, aspect kept. */
export function outputSize(preset: ExportPreset, source: Size): Size {
  let { width: w, height: h } = source
  const maxEdge = MAX_LONG_EDGE[preset]
  if (maxEdge !== null) {
    const long = Math.max(w, h)
    if (long > maxEdge) {
      const k = maxEdge / long
      w = Math.round(w * k)
      h = Math.round(h * k)
    }
  }
  const even = (v: number): number => {
    const i = Math.round(v)
    return i - (i % 2)
  }
  return { width: even(w), height: even(h) }
}

export function videoBitrate(preset: ExportPreset, sourceBitrate?: number | null): number {
  const b = VIDEO_BITRATE[preset]
  if (b !== null) return b
  return Math.max(sourceBitrate ?? 0, 8_000_000)
}
