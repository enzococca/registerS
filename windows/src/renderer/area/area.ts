import { stringsFor } from '@shared/i18n'

// Full-screen overlay: drag a rectangle, release to confirm, Esc to cancel.
const sel = document.getElementById('sel')!
const dim = document.getElementById('dim')!
document.getElementById('hint')!.textContent = stringsFor(navigator.language).areaHint
let origin: { x: number; y: number } | null = null

const rect = (e: MouseEvent): { x: number; y: number; width: number; height: number } => ({
  x: Math.min(origin!.x, e.clientX),
  y: Math.min(origin!.y, e.clientY),
  width: Math.abs(e.clientX - origin!.x),
  height: Math.abs(e.clientY - origin!.y)
})

window.addEventListener('mousedown', (e) => {
  origin = { x: e.clientX, y: e.clientY }
  dim.style.display = 'none'
  sel.style.display = 'block'
  Object.assign(sel.style, { left: `${e.clientX}px`, top: `${e.clientY}px`, width: '0px', height: '0px' })
})
window.addEventListener('mousemove', (e) => {
  if (!origin) return
  const r = rect(e)
  Object.assign(sel.style, { left: `${r.x}px`, top: `${r.y}px`, width: `${r.width}px`, height: `${r.height}px` })
})
window.addEventListener('mouseup', (e) => {
  if (!origin) return
  const r = rect(e)
  origin = null
  if (r.width < 40 || r.height < 40) {
    // Too small to be meant: start over.
    sel.style.display = 'none'
    dim.style.display = 'block'
    return
  }
  const w = window.innerWidth
  const h = window.innerHeight
  window.api.areaResult({ x: r.x / w, y: r.y / h, width: r.width / w, height: r.height / h })
})
window.addEventListener('keydown', (e) => {
  if (e.key === 'Escape') window.api.areaResult(null)
})
