// Drives the built app end to end without a human: list → editor → two cuts → dot → export → library.
// Usage: SMOKE_DIR=<dir containing videos/RegisterS/<clip>> npx electron scripts/smoke.cjs
const { app, BrowserWindow, screen } = require('electron')
const path = require('path')
const dir = process.env.SMOKE_DIR
app.setPath('userData', path.join(dir, 'userData'))
app.setPath('videos', path.join(dir, 'videos'))
require('../out/main/index.js')

const sleep = (ms) => new Promise((r) => setTimeout(r, ms))
const fail = (m) => { console.log('SMOKE FAIL:', m); app.exit(1) }
setTimeout(() => fail('timeout'), 150000)

app.whenReady().then(async () => {
  let win
  for (let i = 0; i < 50 && !(win = BrowserWindow.getAllWindows()[0]); i++) await sleep(100)
  win.webContents.on('console-message', (e) => { if (e.level === 'error' || e.level === 'warning') console.log('[renderer]', e.message) })
  const js = (code) => win.webContents.executeJavaScript(`(async () => { ${code} })()`, true)
  const waitFor = async (expr, what, ms = 20000) => {
    for (let t = 0; t < ms; t += 200) { if (await js(`return !!(${expr})`)) return; await sleep(200) }
    fail('waiting for ' + what)
  }
  await waitFor(`document.querySelector('.list .row')`, 'recording row')
  console.log('mode buttons:', await js(`return [...document.querySelectorAll('header > .segmented button')].map(b => b.textContent + (b.className ? '*' : '')).join(' ')`))
  console.log('rows:', await js(`return document.querySelectorAll('.list li').length`), '| lang:', await js(`return navigator.language`))
  console.log('recorder type:', await js(`return ['video/mp4;codecs=avc1.640028,mp4a.40.2','video/mp4','video/webm;codecs=vp9,opus'].filter(c => MediaRecorder.isTypeSupported(c)).join(' | ')`))

  // click dot window: follows the cursor
  await js(`await window.api.showDot()`); await sleep(500)
  const dot = BrowserWindow.getAllWindows().find((w) => w !== win)
  const b = dot.getBounds(), c = screen.getCursorScreenPoint()
  console.log('dot window centre', b.x + b.width / 2, b.y + b.height / 2, 'cursor', c.x, c.y, '| visible', dot.isVisible())
  await js(`await window.api.hideDot()`); await sleep(200)
  console.log('windows after hideDot:', BrowserWindow.getAllWindows().length)

  // area selector overlay: a drag gives the rectangle as fractions of the screen
  const picked = js(`return JSON.stringify(await window.api.pickArea())`)
  let overlay
  for (let i = 0; i < 50 && !(overlay = BrowserWindow.getAllWindows().find((w) => w !== win && w.webContents.getURL().includes('area.html'))); i++) await sleep(100)
  await sleep(600)
  await overlay.webContents.executeJavaScript(`(() => { const ev = (t, x, y) => window.dispatchEvent(new MouseEvent(t, { clientX: x, clientY: y })); const w = innerWidth, h = innerHeight; ev('mousedown', w * 0.25, h * 0.5); ev('mousemove', w * 0.5, h * 0.6); ev('mouseup', w * 0.75, h * 0.9) })()`)
  console.log('area picked:', await picked, '| overlay closed:', !BrowserWindow.getAllWindows().includes(overlay))

  // cropping frames as they are captured (what Area mode does), on a synthetic 640x480 source
  console.log('crop:', await js(`
    const c = document.createElement('canvas'); c.width = 640; c.height = 480; const g = c.getContext('2d')
    const paint = () => { g.fillStyle = 'red'; g.fillRect(0, 0, 320, 480); g.fillStyle = 'blue'; g.fillRect(320, 0, 320, 240); g.fillStyle = 'lime'; g.fillRect(320, 240, 320, 240) }
    paint(); const timer = setInterval(paint, 33)
    const src = c.captureStream(30).getVideoTracks()[0]
    const area = { x: 0.5, y: 0.5, width: 0.5, height: 0.5 }
    const processor = new MediaStreamTrackProcessor({ track: src }), generator = new MediaStreamTrackGenerator({ kind: 'video' })
    processor.readable.pipeThrough(new TransformStream({ transform(frame, ctl) {
      const fw = frame.displayWidth, fh = frame.displayHeight, cw = area.width * fw, ch = area.height * fh
      const oc = (globalThis.__oc ??= new OffscreenCanvas(cw, ch)); oc.getContext('2d').drawImage(frame, area.x * fw, area.y * fh, cw, ch, 0, 0, cw, ch)
      const out = new VideoFrame(oc, { timestamp: frame.timestamp }); frame.close(); ctl.enqueue(out) } })).pipeTo(generator.writable).catch(() => {})
    const type = ['video/mp4;codecs=avc1.640028', 'video/webm;codecs=vp9'].find((t) => MediaRecorder.isTypeSupported(t))
    const rec = new MediaRecorder(new MediaStream([generator]), { mimeType: type }); const chunks = []
    rec.ondataavailable = (e) => chunks.push(e.data); rec.start(); await new Promise((r) => setTimeout(r, 1500))
    await new Promise((r) => { rec.onstop = r; rec.stop() }); clearInterval(timer); src.stop()
    const v = document.createElement('video'); v.muted = true; v.src = URL.createObjectURL(new Blob(chunks, { type }))
    v.loop = true; await v.play(); await new Promise((r) => v.requestVideoFrameCallback(r)); await new Promise((r) => setTimeout(r, 300))
    const o = document.createElement('canvas'); o.width = v.videoWidth; o.height = v.videoHeight; o.getContext('2d').drawImage(v, 0, 0)
    const px = [...o.getContext('2d').getImageData(o.width / 2, o.height / 2, 1, 1).data].slice(0, 3)
    return type + ' → ' + v.videoWidth + 'x' + v.videoHeight + ' centre rgb(' + px + ') (expected 320x240, green)'`))

  await js(`document.querySelector('.list .row').click()`)
  await waitFor(`document.querySelector('.editor video')?.readyState >= 2 && document.querySelectorAll('.timeline img').length >= 14`, 'editor + thumbnails', 40000)
  const text = () => js(`return [...document.querySelectorAll('.editor .mono')].map(e => e.textContent).join(' || ')`)
  console.log('editor:', await text())
  const at = async (t) => { await js(`const v = document.querySelector('.editor video'); v.currentTime = ${t}; await new Promise(r => v.addEventListener('seeked', r, { once: true }))`); await sleep(150) }
  const btn = (i, line) => js(`document.querySelectorAll('.editor > .line')[${line}].querySelectorAll('button')[${i}].click()`)
  // cut 1: 3 s → 30 s ; cut 2: 33 s → 70 s  ⇒ kept 0–3, 30–33, 70–end
  for (const [a, z] of [[3, 30], [33, 70]]) { await at(a); await btn(0, 1); await at(z); await btn(1, 1); await btn(0, 2); await sleep(150) }
  console.log('after cuts:', await text())
  // dot at source time 31 s (second kept piece → exported 4 s), at 30% / 40% of the picture
  await at(31); await btn(2, 2); await sleep(100)
  await js(`const m = document.querySelector('.marks'); const r = m.getBoundingClientRect(); m.dispatchEvent(new MouseEvent('click', { bubbles: true, clientX: r.left + r.width * 0.3, clientY: r.top + r.height * 0.4 }))`)
  await sleep(200)
  console.log('dots on screen:', await js(`return document.querySelectorAll('.tap').length`))
  await btn(3, 2)
  await waitFor(`document.querySelector('.sheet .option')`, 'export sheet')
  await js(`document.querySelectorAll('.sheet .option')[2].click()`); await sleep(100)
  console.log('estimates:', await js(`return [...document.querySelectorAll('.sheet .est')].map(e => e.textContent).join(', ')`))
  const t0 = Date.now()
  await js(`document.querySelector('.sheet .primary').click()`)
  await waitFor(`document.querySelector('.sheet .center .primary') || document.querySelector('.sheet .center span')?.textContent === ''`, 'export end', 90000)
  console.log('export took', ((Date.now() - t0) / 1000).toFixed(1), 's | sheet:', await js(`return document.querySelector('.sheet .center').innerText.replace(/\\n/g, ' | ')`))
  await js(`document.querySelector('.sheet-head .link').click(); document.querySelector('.editor .bar .link').click()`)
  await sleep(800)
  console.log('library:', await js(`return [...document.querySelectorAll('.list .meta')].map(e => e.innerText.replace(/\\n/g, ' ')).join(' ## ')`))
  console.log('SMOKE DONE'); app.exit(0)
})
