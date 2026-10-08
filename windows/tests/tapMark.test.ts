import { describe, expect, it } from 'vitest'
import { TAP_DURATION, exportedTime, tapAppearance } from '../src/shared/tapMark'

describe('TapMark', () => {
  it('moves dot times with the cuts', () => {
    const kept = [{ start: 0, end: 2 }, { start: 5, end: 9 }]
    expect(exportedTime(kept, 1)).toBeCloseTo(1)
    expect(exportedTime(kept, 6.5)).toBeCloseTo(3.5) // 2 s kept before + 1.5 s into the second piece
    expect(exportedTime(kept, 3)).toBeNull() // inside the removed part
    expect(exportedTime(kept, 9)).toBeNull() // past the end
  })
  it('pops then fades', () => {
    expect(tapAppearance(-0.01)).toBeNull()
    expect(tapAppearance(TAP_DURATION)).toBeNull()
    expect(tapAppearance(0)!.scale).toBeCloseTo(1.6)
    expect(tapAppearance(0.4)!.scale).toBeCloseTo(1)
    expect(tapAppearance(0.4)!.alpha).toBeCloseTo(1)
    expect(tapAppearance(TAP_DURATION - 0.05)!.alpha).toBeLessThan(0.2)
  })
})
