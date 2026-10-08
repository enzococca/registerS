// Builds build/icon.ico from build/icon.png with PNG-compressed entries (no ImageMagick needed).
// Usage: node scripts/make-ico.mjs   (macOS: uses sips to make the sizes)
import { execFileSync } from 'node:child_process'
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'

const sizes = [16, 24, 32, 48, 64, 128, 256]
const tmp = mkdtempSync(join(tmpdir(), 'registers-ico-'))
const pngs = sizes.map((s) => {
  const p = join(tmp, `${s}.png`)
  execFileSync('sips', ['-z', String(s), String(s), 'build/icon.png', '--out', p], { stdio: 'ignore' })
  return readFileSync(p)
})
const header = Buffer.alloc(6)
header.writeUInt16LE(0, 0) // reserved
header.writeUInt16LE(1, 2) // type: icon
header.writeUInt16LE(sizes.length, 4)
let offset = 6 + 16 * sizes.length
const entries = sizes.map((s, i) => {
  const e = Buffer.alloc(16)
  e[0] = s === 256 ? 0 : s // width (0 means 256)
  e[1] = s === 256 ? 0 : s // height
  e.writeUInt16LE(1, 4) // color planes
  e.writeUInt16LE(32, 6) // bits per pixel
  e.writeUInt32LE(pngs[i].length, 8)
  e.writeUInt32LE(offset, 12)
  offset += pngs[i].length
  return e
})
writeFileSync('build/icon.ico', Buffer.concat([header, ...entries, ...pngs]))
rmSync(tmp, { recursive: true, force: true })
console.log(`build/icon.ico: ${sizes.join(', ')} px`)
