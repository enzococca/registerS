import type { TimeRange } from './editModel'

/** A yellow dot placed by hand in the editor to show where the mouse/finger pressed; burned into the export. */
export interface TapMark {
  id: string
  /** Source-video time at which the dot appears. */
  time: number
  /** Position in the video, 0…1 from the top-left corner. */
  x: number
  y: number
}

export const TAP_DURATION = 0.8
/** Dot diameter as a fraction of the video's short side. */
export const TAP_DIAMETER_FRACTION = 0.075
export const TAP_YELLOW = 'rgb(255, 214, 0)'

/** Opacity and scale `age` seconds after the dot appears: it pops in larger, settles, then fades out. */
export function tapAppearance(age: number): { alpha: number; scale: number } | null {
  if (age < 0 || age >= TAP_DURATION) return null
  const pop = Math.max(0, 1 - age / 0.18)
  const fade = Math.min(1, (TAP_DURATION - age) / 0.3)
  return { alpha: fade, scale: 1 + 0.6 * pop }
}

export function tapDiameter(width: number, height: number): number {
  return TAP_DIAMETER_FRACTION * Math.min(width, height)
}

/** Where source time `t` lands in the video made of these kept segments; null if that moment was cut away. */
export function exportedTime(kept: readonly TimeRange[], t: number): number | null {
  let before = 0
  for (const seg of kept) {
    if (t >= seg.start && t < seg.end) return before + (t - seg.start)
    before += seg.end - seg.start
  }
  return null
}

/** Draws the dots on a 2D context whose coordinate system is the video frame (0,0 top-left, w×h). */
export function drawTapMarks(
  ctx: CanvasRenderingContext2D,
  w: number,
  h: number,
  dots: ReadonlyArray<{ mark: TapMark; age: number }>
): void {
  for (const d of dots) {
    const a = tapAppearance(d.age)
    if (!a) continue
    const r = (tapDiameter(w, h) / 2) * a.scale
    ctx.beginPath()
    ctx.arc(d.mark.x * w, d.mark.y * h, r, 0, Math.PI * 2)
    ctx.fillStyle = `rgba(255, 214, 0, ${0.45 * a.alpha})`
    ctx.fill()
    ctx.lineWidth = Math.max(2, r * 0.14)
    ctx.strokeStyle = `rgba(255, 214, 0, ${0.95 * a.alpha})`
    ctx.stroke()
  }
}
