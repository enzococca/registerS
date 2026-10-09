import { contextBridge, ipcRenderer } from 'electron'
import type { AreaRect, CameraSize, RecordingFile, Settings, SinkKind, WindowSource } from '../shared/types'

const api = {
  getSettings: (): Promise<Settings> => ipcRenderer.invoke('settings:get'),
  setSettings: (s: Settings): Promise<void> => ipcRenderer.invoke('settings:set', s),
  listRecordings: (): Promise<RecordingFile[]> => ipcRenderer.invoke('library:list'),
  deleteRecording: (name: string): Promise<void> => ipcRenderer.invoke('library:delete', name),
  reveal: (name: string): Promise<void> => ipcRenderer.invoke('library:reveal', name),
  freeBytes: (): Promise<number> => ipcRenderer.invoke('disk:free'),
  askMic: (): Promise<boolean> => ipcRenderer.invoke('mic:ask'),
  openSink: (kind: SinkKind, base: string, ext: string): Promise<number> => ipcRenderer.invoke('sink:open', kind, base, ext),
  writeSink: (id: number, chunk: Uint8Array): Promise<void> => ipcRenderer.invoke('sink:write', id, chunk),
  /** `meta` null discards the file. Resolves with the final path. */
  closeSink: (id: number, meta: { duration: number } | null): Promise<string | null> => ipcRenderer.invoke('sink:close', id, meta),
  showCamera: (size: CameraSize): Promise<boolean> => ipcRenderer.invoke('camera:show', size),
  hideCamera: (): Promise<void> => ipcRenderer.invoke('camera:hide'),
  showDot: (): Promise<void> => ipcRenderer.invoke('dot:show'),
  hideDot: (): Promise<void> => ipcRenderer.invoke('dot:hide'),
  listWindows: (): Promise<WindowSource[]> => ipcRenderer.invoke('capture:windows'),
  /** Window to capture with the next getDisplayMedia; null = the primary screen. */
  setCaptureSource: (id: string | null): Promise<void> => ipcRenderer.invoke('capture:source', id),
  pickArea: (): Promise<AreaRect | null> => ipcRenderer.invoke('area:pick'),
  areaResult: (r: AreaRect | null): void => ipcRenderer.send('area:result', r),
  recordingStarted: (): Promise<void> => ipcRenderer.invoke('rec:started'),
  recordingEnded: (): Promise<void> => ipcRenderer.invoke('rec:ended'),
  onStopRequest: (cb: () => void): (() => void) => {
    const l = (): void => cb()
    ipcRenderer.on('rec:stop-request', l)
    return () => ipcRenderer.removeListener('rec:stop-request', l)
  },
  onDotPress: (cb: (pressed: boolean) => void): void => {
    ipcRenderer.on('dot:press', (_e, pressed: boolean) => cb(pressed))
  }
}

export type Api = typeof api
contextBridge.exposeInMainWorld('api', api)
