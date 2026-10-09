import { app, BrowserWindow, Menu, Tray, desktopCapturer, ipcMain, nativeImage, protocol, screen, session, shell, systemPreferences } from 'electron'
import { createReadStream, createWriteStream, existsSync, mkdirSync, readFileSync, readdirSync, renameSync, rmSync, statSync, writeFileSync, type WriteStream } from 'fs'
import { stat, statfs } from 'fs/promises'
import { basename, extname, join } from 'path'
import { Readable } from 'stream'
import { is } from '@electron-toolkit/utils'
import icon from '../../build/icon.png?asset'
import { stringsFor } from '../shared/i18n'
import { DEFAULT_SETTINGS, type AreaRect, type CameraSize, type RecordingFile, type Settings, type SinkKind, type WindowSource } from '../shared/types'

protocol.registerSchemesAsPrivileged([
  { scheme: 'media', privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true, corsEnabled: true } }
])

let mainWindow: BrowserWindow | null = null
let cameraWindow: BrowserWindow | null = null
let dotWindow: BrowserWindow | null = null
let dotTimer: NodeJS.Timeout | null = null
let tray: Tray | null = null
/** Window chosen in the picker for the next recording; null = the primary screen. */
let captureSourceId: string | null = null
let areaWindow: BrowserWindow | null = null
let areaDone: ((r: AreaRect | null) => void) | null = null
const t = (): ReturnType<typeof stringsFor> => stringsFor(app.getLocale())

// ---------- storage ----------

function recordingsDir(): string {
  const dir = join(app.getPath('videos'), 'RegisterS')
  mkdirSync(dir, { recursive: true })
  return dir
}
const settingsPath = (): string => join(app.getPath('userData'), 'settings.json')

function loadSettings(): Settings {
  try {
    return { ...DEFAULT_SETTINGS, ...JSON.parse(readFileSync(settingsPath(), 'utf8')) }
  } catch {
    return { ...DEFAULT_SETTINGS }
  }
}
function saveSettings(s: Settings): void {
  writeFileSync(settingsPath(), JSON.stringify(s))
}

const VIDEO_EXT = ['.mp4', '.webm']
const MIME: Record<string, string> = { '.mp4': 'video/mp4', '.webm': 'video/webm' }

/** A crash leaves `<name>.part`: what was written is playable, so give it its real name back. */
function recoverPartFiles(): void {
  const dir = recordingsDir()
  for (const f of readdirSync(dir).filter((n) => n.endsWith('.part'))) {
    const p = join(dir, f)
    try {
      if (statSync(p).size > 0) renameSync(p, p.slice(0, -'.part'.length))
      else rmSync(p)
    } catch {
      /* still locked or gone: leave it */
    }
  }
}

function listRecordings(): RecordingFile[] {
  const dir = recordingsDir()
  return readdirSync(dir)
    .filter((n) => VIDEO_EXT.includes(extname(n).toLowerCase()))
    .map((name) => {
      const path = join(dir, name)
      const st = statSync(path)
      const base = name.slice(0, -extname(name).length)
      let duration: number | null = null
      try {
        duration = JSON.parse(readFileSync(join(dir, base + '.json'), 'utf8')).duration ?? null
      } catch {
        /* no sidecar */
      }
      return { name, base, path, url: `media://local/${encodeURIComponent(name)}`, size: st.size, mtime: st.mtimeMs, isExport: base.includes('-export'), duration }
    })
    .sort((a, b) => b.mtime - a.mtime)
}

// ---------- file sinks (recording / export chunks appended as they arrive) ----------

interface Sink {
  stream: WriteStream
  part: string
  final: string
}
const sinks = new Map<number, Sink>()
let nextSink = 1

function openSink(kind: SinkKind, base: string, ext: string): number {
  const safe = basename(base).replace(/[^\w-]/g, '')
  const name = (kind === 'export' ? `${safe}-export` : safe) + (ext === 'mp4' ? '.mp4' : '.webm')
  const final = join(recordingsDir(), name)
  const part = final + '.part'
  const id = nextSink++
  sinks.set(id, { stream: createWriteStream(part), part, final })
  return id
}

function closeSink(id: number, meta: { duration: number } | null): Promise<string | null> {
  const s = sinks.get(id)
  if (!s) return Promise.resolve(null)
  sinks.delete(id)
  return new Promise((resolve) => {
    s.stream.end(() => {
      if (meta === null) {
        rmSync(s.part, { force: true })
        return resolve(null)
      }
      rmSync(s.final, { force: true })
      renameSync(s.part, s.final)
      writeFileSync(s.final.slice(0, -extname(s.final).length) + '.json', JSON.stringify(meta))
      resolve(s.final)
    })
  })
}

// ---------- windows ----------

function load(win: BrowserWindow, page: string): void {
  if (is.dev && process.env['ELECTRON_RENDERER_URL']) win.loadURL(`${process.env['ELECTRON_RENDERER_URL']}/${page}`)
  else win.loadFile(join(__dirname, `../renderer/${page}`))
}
const preload = (): string => join(__dirname, '../preload/index.js')

function createMainWindow(): void {
  mainWindow = new BrowserWindow({
    width: 560,
    height: 760,
    minWidth: 440,
    minHeight: 560,
    show: false,
    autoHideMenuBar: true,
    title: 'RegisterS',
    icon,
    // The export renders in this window even when it is minimized or covered.
    webPreferences: { preload: preload(), sandbox: false, backgroundThrottling: false }
  })
  // Keeps the app's own window out of the recording (Windows 10 2004+).
  mainWindow.setContentProtection(true)
  mainWindow.on('ready-to-show', () => mainWindow?.show())
  mainWindow.on('closed', () => {
    mainWindow = null
    cameraWindow?.destroy()
    hideDot()
  })
  mainWindow.webContents.setWindowOpenHandler((d) => {
    shell.openExternal(d.url)
    return { action: 'deny' }
  })
  load(mainWindow, 'index.html')
}

/** Long side of the camera window; the short side is 3/4 of it. */
const CAMERA_LONG: Record<CameraSize, number> = { small: 200, medium: 280, large: 380 }

async function showCamera(size: CameraSize): Promise<boolean> {
  if (process.platform === 'darwin' && !(await systemPreferences.askForMediaAccess('camera'))) return false
  const w = CAMERA_LONG[size]
  const h = Math.round(w * 0.75)
  if (cameraWindow) {
    const b = cameraWindow.getBounds()
    cameraWindow.setBounds({ x: b.x + b.width - w, y: b.y + b.height - h, width: w, height: h })
    cameraWindow.showInactive()
    return true
  }
  const area = screen.getPrimaryDisplay().workArea
  cameraWindow = new BrowserWindow({
    width: w,
    height: h,
    x: area.x + area.width - w - 24,
    y: area.y + area.height - h - 24,
    frame: false,
    transparent: true,
    resizable: false,
    maximizable: false,
    fullscreenable: false,
    skipTaskbar: true,
    hasShadow: false,
    show: false,
    webPreferences: { preload: preload(), sandbox: false, backgroundThrottling: false }
  })
  cameraWindow.setAlwaysOnTop(true, 'floating')
  cameraWindow.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true })
  cameraWindow.once('ready-to-show', () => cameraWindow?.showInactive())
  cameraWindow.on('closed', () => (cameraWindow = null))
  load(cameraWindow, 'camera.html')
  return true
}
function hideCamera(): void {
  cameraWindow?.destroy()
  cameraWindow = null
}

const DOT_SIDE = 140

/** Yellow dot that follows the mouse while recording; it is on screen, so it ends up in the video. */
function showDot(): void {
  if (!dotWindow) {
    dotWindow = new BrowserWindow({
      width: DOT_SIDE,
      height: DOT_SIDE,
      frame: false,
      transparent: true,
      resizable: false,
      focusable: false,
      skipTaskbar: true,
      hasShadow: false,
      show: false,
      webPreferences: { preload: preload(), sandbox: false, backgroundThrottling: false }
    })
    dotWindow.setIgnoreMouseEvents(true)
    dotWindow.setAlwaysOnTop(true, 'screen-saver')
    dotWindow.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true })
    dotWindow.on('closed', () => (dotWindow = null))
    load(dotWindow, 'dot.html')
  }
  const follow = (): void => {
    if (!dotWindow) return
    const p = screen.getCursorScreenPoint()
    dotWindow.setBounds({ x: Math.round(p.x - DOT_SIDE / 2), y: Math.round(p.y - DOT_SIDE / 2), width: DOT_SIDE, height: DOT_SIDE })
  }
  follow()
  dotWindow.showInactive()
  if (!dotTimer) dotTimer = setInterval(follow, 16)
  startClickHook()
}
function hideDot(): void {
  if (dotTimer) clearInterval(dotTimer)
  dotTimer = null
  stopClickHook()
  dotWindow?.destroy()
  dotWindow = null
}

// Global mouse-button hook, Windows only: on macOS it would need the Accessibility permission.
// If it cannot load, the dot still follows the cursor, it just does not pulse.
let hook: { uIOhook: { on(e: string, cb: () => void): void; start(): void; stop(): void; removeAllListeners(): void } } | null = null
function startClickHook(): void {
  if (process.platform !== 'win32' || hook) return
  try {
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    hook = require('uiohook-napi')
    hook!.uIOhook.on('mousedown', () => dotWindow?.webContents.send('dot:press', true))
    hook!.uIOhook.on('mouseup', () => dotWindow?.webContents.send('dot:press', false))
    hook!.uIOhook.start()
  } catch (e) {
    console.error('click hook unavailable', e)
    hook = null
  }
}
function stopClickHook(): void {
  try {
    hook?.uIOhook.removeAllListeners()
    hook?.uIOhook.stop()
  } catch {
    /* already stopped */
  }
  hook = null
}

/** Full-screen see-through overlay where the user drags the rectangle to record. Resolves null on Esc. */
function pickArea(): Promise<AreaRect | null> {
  return new Promise((resolve) => {
    const b = screen.getPrimaryDisplay().bounds
    areaWindow = new BrowserWindow({
      ...b,
      frame: false,
      transparent: true,
      resizable: false,
      movable: false,
      fullscreenable: false,
      skipTaskbar: true,
      hasShadow: false,
      enableLargerThanScreen: true,
      webPreferences: { preload: preload(), sandbox: false }
    })
    areaWindow.setAlwaysOnTop(true, 'screen-saver')
    areaWindow.setBounds(b)
    areaDone = (r) => {
      areaDone = null
      areaWindow?.destroy()
      areaWindow = null
      // Let the overlay leave the screen before the capture starts.
      setTimeout(() => resolve(r), 150)
    }
    areaWindow.on('closed', () => areaDone?.(null))
    load(areaWindow, 'area.html')
  })
}

async function listWindows(): Promise<WindowSource[]> {
  const sources = await desktopCapturer.getSources({ types: ['window'], thumbnailSize: { width: 320, height: 200 }, fetchWindowIcons: false })
  const own = new Set(BrowserWindow.getAllWindows().map((w) => w.getMediaSourceId()))
  return sources
    .filter((s) => !own.has(s.id) && s.name.trim() !== '' && !s.thumbnail.isEmpty())
    .map((s) => ({ id: s.id, name: s.name, thumbnail: s.thumbnail.toDataURL() }))
}

// ---------- recording state (tray + window) ----------

function recordingStarted(): void {
  if (!tray) {
    tray = new Tray(nativeImage.createFromPath(icon).resize({ width: 16, height: 16 }))
    tray.setToolTip(t().recordingInProgress)
    const stop = (): void => mainWindow?.webContents.send('rec:stop-request')
    tray.setContextMenu(
      Menu.buildFromTemplate([
        { label: t().stopRecording, click: stop },
        { label: t().openRegisterS, click: () => mainWindow?.restore() }
      ])
    )
    tray.on('click', stop)
  }
  mainWindow?.minimize()
}
function recordingEnded(): void {
  tray?.destroy()
  tray = null
  hideDot()
  if (mainWindow?.isMinimized()) mainWindow.restore()
  mainWindow?.show()
}

// ---------- app ----------

if (!app.requestSingleInstanceLock()) app.quit()
app.on('second-instance', () => {
  if (mainWindow?.isMinimized()) mainWindow.restore()
  mainWindow?.focus()
})

app.whenReady().then(() => {
  app.setAppUserModelId('com.enzo.registers')
  recoverPartFiles()

  // Plays the recordings in the renderer, with range requests so the editor can seek.
  protocol.handle('media', async (req) => {
    const file = join(recordingsDir(), basename(decodeURIComponent(new URL(req.url).pathname)))
    let size: number
    try {
      size = (await stat(file)).size
    } catch {
      return new Response(null, { status: 404 })
    }
    const headers: Record<string, string> = {
      'Content-Type': MIME[extname(file).toLowerCase()] ?? 'application/octet-stream',
      'Accept-Ranges': 'bytes',
      'Access-Control-Allow-Origin': '*',
      'Cache-Control': 'no-store'
    }
    const web = (s: Readable): BodyInit => Readable.toWeb(s) as unknown as BodyInit
    const m = /bytes=(\d*)-(\d*)/.exec(req.headers.get('range') ?? '')
    if (m && (m[1] || m[2])) {
      let start = m[1] ? Number(m[1]) : Math.max(0, size - Number(m[2]))
      const end = m[1] && m[2] ? Math.min(Number(m[2]), size - 1) : size - 1
      if (start >= size) return new Response(null, { status: 416, headers: { 'Content-Range': `bytes */${size}` } })
      start = Math.max(0, start)
      return new Response(web(createReadStream(file, { start, end })), {
        status: 206,
        headers: { ...headers, 'Content-Range': `bytes ${start}-${end}/${size}`, 'Content-Length': String(end - start + 1) }
      })
    }
    return new Response(web(createReadStream(file)), { status: 200, headers: { ...headers, 'Content-Length': String(size) } })
  })

  // getDisplayMedia in the renderer gets the primary screen without a picker; on Windows also the system audio.
  session.defaultSession.setDisplayMediaRequestHandler(async (_req, callback) => {
    try {
      const wanted = captureSourceId
      captureSourceId = null
      const sources = await desktopCapturer.getSources({ types: wanted ? ['window'] : ['screen'], thumbnailSize: { width: 0, height: 0 } })
      const primary = String(screen.getPrimaryDisplay().id)
      const source = wanted ? sources.find((s) => s.id === wanted) : (sources.find((s) => s.display_id === primary) ?? sources[0])
      if (!source) throw new Error('no capture source')
      callback(process.platform === 'win32' ? { video: source, audio: 'loopback' } : { video: source })
    } catch (e) {
      console.error('display media', e)
      callback({})
    }
  })
  session.defaultSession.setPermissionRequestHandler((_wc, permission, cb) => cb(permission === 'media' || permission === 'display-capture'))
  session.defaultSession.setPermissionCheckHandler((_wc, permission) => permission === 'media' || permission === 'display-capture')

  ipcMain.handle('settings:get', () => loadSettings())
  ipcMain.handle('settings:set', (_e, s: Settings) => saveSettings(s))
  ipcMain.handle('library:list', () => listRecordings())
  ipcMain.handle('library:delete', (_e, name: string) => {
    const p = join(recordingsDir(), basename(name))
    rmSync(p, { force: true })
    rmSync(p.slice(0, -extname(p).length) + '.json', { force: true })
  })
  ipcMain.handle('library:reveal', (_e, name: string) => {
    const p = join(recordingsDir(), basename(name))
    if (existsSync(p)) shell.showItemInFolder(p)
    else shell.openPath(recordingsDir())
  })
  ipcMain.handle('disk:free', async () => {
    try {
      const s = await statfs(recordingsDir())
      return s.bavail * s.bsize
    } catch {
      // Shared/network folders (e.g. the Mac home in a Parallels VM) cannot be queried: do not block the recording.
      return Number.MAX_SAFE_INTEGER
    }
  })
  ipcMain.handle('mic:ask', async () => (process.platform === 'darwin' ? systemPreferences.askForMediaAccess('microphone') : true))
  ipcMain.handle('sink:open', (_e, kind: SinkKind, base: string, ext: string) => openSink(kind, base, ext))
  ipcMain.handle(
    'sink:write',
    (_e, id: number, chunk: Uint8Array) =>
      new Promise<void>((resolve, reject) => {
        const s = sinks.get(id)
        if (!s) return reject(new Error('sink closed'))
        s.stream.write(Buffer.from(chunk.buffer, chunk.byteOffset, chunk.byteLength), (err) => (err ? reject(err) : resolve()))
      })
  )
  ipcMain.handle('sink:close', (_e, id: number, meta: { duration: number } | null) => closeSink(id, meta))
  ipcMain.handle('camera:show', (_e, size: CameraSize) => showCamera(size))
  ipcMain.handle('camera:hide', () => hideCamera())
  ipcMain.handle('dot:show', () => showDot())
  ipcMain.handle('dot:hide', () => hideDot())
  ipcMain.handle('capture:windows', () => listWindows())
  ipcMain.handle('capture:source', (_e, id: string | null) => void (captureSourceId = id))
  ipcMain.handle('area:pick', () => pickArea())
  ipcMain.on('area:result', (_e, r: AreaRect | null) => areaDone?.(r))
  ipcMain.handle('rec:started', () => recordingStarted())
  ipcMain.handle('rec:ended', () => recordingEnded())

  createMainWindow()
  app.on('activate', () => {
    if (!mainWindow) createMainWindow()
  })
})

app.on('window-all-closed', () => {
  // Close whatever is still being written so the files stay playable.
  for (const id of [...sinks.keys()]) sinks.get(id)?.stream.end()
  app.quit()
})
