import { useEffect, useRef } from 'react'
import type { EditModel, TimeRange } from '@shared/editModel'
import type { TapMark } from '@shared/tapMark'

const HEIGHT = 72
const HANDLE = 14

/** Thumbnails strip with the removed ranges hatched, the selection (two handles), the dots and the playhead. */
export default function Timeline(p: {
  model: EditModel
  selection: TimeRange
  currentTime: number
  marks: TapMark[]
  thumbnails: string[]
  onSelection: (s: TimeRange, moved: 'start' | 'end') => void
  onScrub: (t: number) => void
}): React.JSX.Element {
  const canvas = useRef<HTMLCanvasElement>(null)
  const drag = useRef<'start' | 'end' | 'scrub' | null>(null)
  const d = Math.max(p.model.duration, 0.001)

  useEffect(() => {
    const c = canvas.current!
    const w = c.clientWidth
    const dpr = window.devicePixelRatio || 1
    c.width = Math.round(w * dpr)
    c.height = Math.round(HEIGHT * dpr)
    const ctx = c.getContext('2d')!
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
    ctx.clearRect(0, 0, w, HEIGHT)
    const x = (t: number): number => (t / d) * w

    for (const r of p.model.mergedRemoved) {
      const x0 = x(r.start)
      const rw = x(r.end) - x0
      ctx.save() // the clip must not leak into the next range
      ctx.beginPath()
      ctx.rect(x0, 0, rw, HEIGHT)
      ctx.clip()
      ctx.fillStyle = 'rgba(0,0,0,0.6)'
      ctx.fillRect(x0, 0, rw, HEIGHT)
      ctx.strokeStyle = 'rgba(255,255,255,0.35)'
      ctx.lineWidth = 1
      ctx.beginPath()
      for (let hx = x0 - HEIGHT; hx < x0 + rw; hx += 10) {
        ctx.moveTo(hx, HEIGHT)
        ctx.lineTo(hx + HEIGHT, 0)
      }
      ctx.stroke()
      ctx.restore()
    }

    const sx = x(p.selection.start)
    const ex = x(p.selection.end)
    ctx.strokeStyle = '#e53935'
    ctx.lineWidth = 3
    ctx.strokeRect(sx + 1.5, 1.5, Math.max(ex - sx, 2) - 3, HEIGHT - 3)
    for (const hx of [sx, ex]) {
      ctx.fillStyle = '#e53935'
      ctx.beginPath()
      ctx.roundRect(hx - HANDLE / 2, HEIGHT * 0.15, HANDLE, HEIGHT * 0.7, 4)
      ctx.fill()
      ctx.fillStyle = '#fff'
      ctx.fillRect(hx - 1, HEIGHT * 0.35, 2, HEIGHT * 0.3)
    }
    ctx.fillStyle = 'rgb(255, 214, 0)'
    for (const m of p.marks) {
      ctx.beginPath()
      ctx.arc(x(m.time), 7, 4, 0, Math.PI * 2)
      ctx.fill()
    }
    ctx.fillStyle = '#fff'
    ctx.fillRect(x(p.currentTime) - 1, 0, 2, HEIGHT)
  })

  const onPointer = (e: React.PointerEvent<HTMLCanvasElement>, down: boolean): void => {
    const rect = e.currentTarget.getBoundingClientRect()
    const px = Math.min(Math.max(e.clientX - rect.left, 0), rect.width)
    const time = (px / rect.width) * d
    if (down) {
      e.currentTarget.setPointerCapture(e.pointerId)
      const sx = (p.selection.start / d) * rect.width
      const ex = (p.selection.end / d) * rect.width
      drag.current = Math.abs(px - sx) <= 22 ? 'start' : Math.abs(px - ex) <= 22 ? 'end' : 'scrub'
    }
    if (drag.current === 'start') p.onSelection({ start: Math.min(Math.max(0, time), p.selection.end - 0.2), end: p.selection.end }, 'start')
    else if (drag.current === 'end') p.onSelection({ start: p.selection.start, end: Math.max(Math.min(d, time), p.selection.start + 0.2) }, 'end')
    else if (drag.current === 'scrub') p.onScrub(time)
  }

  return (
    <div className="timeline" style={{ height: HEIGHT }}>
      <div className="thumbs">
        {p.thumbnails.map((src, i) => (
          <img key={i} src={src} alt="" draggable={false} />
        ))}
      </div>
      <canvas
        ref={canvas}
        onPointerDown={(e) => onPointer(e, true)}
        onPointerMove={(e) => drag.current && onPointer(e, false)}
        onPointerUp={() => (drag.current = null)}
        onPointerCancel={() => (drag.current = null)}
      />
    </div>
  )
}
