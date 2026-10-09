export type CameraSize = 'small' | 'medium' | 'large'

export type CaptureMode = 'screen' | 'window' | 'area'

/** Part of the screen to record, as fractions (0…1) of the primary display from its top-left corner. */
export interface AreaRect {
  x: number
  y: number
  width: number
  height: number
}

export interface WindowSource {
  id: string
  name: string
  /** Small preview as a data URL. */
  thumbnail: string
}

export interface Settings {
  captureMode: CaptureMode
  micEnabled: boolean
  cameraEnabled: boolean
  clicksEnabled: boolean
  cameraSize: CameraSize
}

export const DEFAULT_SETTINGS: Settings = { captureMode: 'screen', micEnabled: false, cameraEnabled: false, clicksEnabled: true, cameraSize: 'medium' }

export interface RecordingFile {
  /** File name with extension, e.g. 20260911-181725.mp4 */
  name: string
  base: string
  path: string
  /** media:// URL the renderer can play (range requests supported). */
  url: string
  size: number
  mtime: number
  isExport: boolean
  /** Seconds, from the sidecar written when the file was closed; null for files that lost it. */
  duration: number | null
}

export type SinkKind = 'recording' | 'export'
