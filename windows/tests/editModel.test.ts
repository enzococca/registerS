import { describe, expect, it } from 'vitest'
import { EditModel } from '../src/shared/editModel'

describe('EditModel', () => {
  it('keeps the whole video without removals', () => {
    const m = new EditModel(10)
    expect(m.kept).toEqual([{ start: 0, end: 10 }])
    expect(m.keptDuration).toBeCloseTo(10)
  })
  it('splits on a single removal', () => {
    const m = new EditModel(10).remove({ start: 2, end: 4 })
    expect(m.kept).toEqual([{ start: 0, end: 2 }, { start: 4, end: 10 }])
  })
  it('merges overlapping and adjacent removals', () => {
    const m = new EditModel(10).remove({ start: 5, end: 7 }).remove({ start: 1, end: 3 }).remove({ start: 2, end: 5 })
    expect(m.mergedRemoved).toEqual([{ start: 1, end: 7 }])
    expect(m.kept).toEqual([{ start: 0, end: 1 }, { start: 7, end: 10 }])
  })
  it('clamps to the duration and ignores empty or inverted ranges', () => {
    const m = new EditModel(10).remove({ start: -5, end: 1 }).remove({ start: 9, end: 20 }).remove({ start: 6, end: 6 }).remove({ start: 5, end: 4 })
    expect(m.removed).toEqual([{ start: 0, end: 1 }, { start: 9, end: 10 }])
    expect(m.kept).toEqual([{ start: 1, end: 9 }])
  })
  it('drops kept pieces shorter than 0.1 s', () => {
    const m = new EditModel(10).remove({ start: 0.05, end: 3 }).remove({ start: 3.05, end: 10 })
    expect(m.kept).toEqual([])
    expect(m.keptDuration).toBe(0)
  })
  it('undo removes the last removal only', () => {
    const m = new EditModel(10).remove({ start: 1, end: 2 }).remove({ start: 3, end: 4 })
    expect(m.canUndo).toBe(true)
    expect(m.undo().removed).toEqual([{ start: 1, end: 2 }])
    expect(new EditModel(10).undo().canUndo).toBe(false)
  })
  it('finds the next kept start', () => {
    const m = new EditModel(10).remove({ start: 2, end: 4 }).remove({ start: 8, end: 10 })
    expect(m.isRemoved(3)).toBe(true)
    expect(m.isRemoved(4)).toBe(false)
    expect(m.nextKeptStart(1)).toBe(1)
    expect(m.nextKeptStart(3)).toBe(4)
    expect(m.nextKeptStart(9)).toBeUndefined()
  })
})
