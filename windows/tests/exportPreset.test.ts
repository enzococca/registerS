import { describe, expect, it } from 'vitest'
import { outputSize, videoBitrate } from '../src/shared/exportPreset'

describe('ExportPreset', () => {
  it('scales down to the long edge keeping the aspect, never up', () => {
    expect(outputSize('medium', { width: 1600, height: 900 })).toEqual({ width: 1280, height: 720 })
    expect(outputSize('small', { width: 900, height: 1600 })).toEqual({ width: 480, height: 854 })
    expect(outputSize('medium', { width: 640, height: 480 })).toEqual({ width: 640, height: 480 })
    expect(outputSize('original', { width: 2560, height: 1662 })).toEqual({ width: 2560, height: 1662 })
  })
  it('keeps dimensions even', () => {
    const s = outputSize('medium', { width: 1179, height: 2556 })
    expect(s.width % 2).toBe(0)
    expect(s.height % 2).toBe(0)
    expect(s.height).toBe(1280)
  })
  it('uses the preset bitrate, or at least 8 Mbps for the original', () => {
    expect(videoBitrate('medium')).toBe(4_000_000)
    expect(videoBitrate('small')).toBe(1_500_000)
    expect(videoBitrate('original', 3_000_000)).toBe(8_000_000)
    expect(videoBitrate('original', 12_000_000)).toBe(12_000_000)
  })
})
