import { describe, expect, it } from 'vitest'
import { formatBytes, formatDuration, newBaseName } from '../src/shared/format'

describe('format', () => {
  it('formats durations', () => {
    expect(formatDuration(0)).toBe('0:00')
    expect(formatDuration(65.4)).toBe('1:05')
    expect(formatDuration(3725)).toBe('1:02:05')
  })
  it('formats sizes', () => {
    expect(formatBytes(512)).toBe('1 KB')
    expect(formatBytes(14_044_287)).toBe('13.4 MB')
  })
  it('names files by local date and time', () => {
    expect(newBaseName(new Date(2026, 8, 11, 18, 17, 25))).toBe('20260911-181725')
  })
})
