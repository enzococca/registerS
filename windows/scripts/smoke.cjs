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
  console.log('rows:', await js(`return document.querySelectorAll('.list li').length`), '| lang:', await js(`return navigator.language`))
  console.log('recorder type:', await js(`return ['video/mp4;codecs=avc1.640028,mp4a.40.2','video/mp4','video/webm;codecs=vp9,opus'].filter(c => MediaRecorder.isTypeSupported(c)).join(' | ')`))

  // click dot window: follows the cursor
  await js(`await window.api.showDot()`); await sleep(500)
  const dot = BrowserWindow.getAllWindows().find((w) => w !== win)
  const b = dot.getBounds(), c = screen.getCursorScreenPoint()
  console.log('dot window centre', b.x + b.width / 2, b.y + b.height / 2, 'cursor', c.x, c.y, '| visible', dot.isVisible())
  await js(`await window.api.hideDot()`); await sleep(200)
  console.log('windows after hideDot:', BrowserWindow.getAllWindows().length)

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
