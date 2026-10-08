export interface TimeRange {
  start: number
  end: number
}

export const duration = (r: TimeRange): number => r.end - r.start

/** Removed ranges → kept segments. Immutable: every edit returns a new model (React state friendly). */
export class EditModel {
  static readonly minSegment = 0.1
  readonly duration: number
  readonly removed: readonly TimeRange[]

  constructor(duration: number, removed: readonly TimeRange[] = []) {
    this.duration = Math.max(0, duration)
    this.removed = removed
  }

  remove(r: TimeRange): EditModel {
    const s = Math.max(0, Math.min(r.start, this.duration))
    const e = Math.max(0, Math.min(r.end, this.duration))
    if (e <= s) return this
    return new EditModel(this.duration, [...this.removed, { start: s, end: e }])
  }

  undo(): EditModel {
    return this.removed.length ? new EditModel(this.duration, this.removed.slice(0, -1)) : this
  }

  get canUndo(): boolean {
    return this.removed.length > 0
  }

  get mergedRemoved(): TimeRange[] {
    const out: TimeRange[] = []
    for (const r of [...this.removed].sort((a, b) => a.start - b.start)) {
      const last = out[out.length - 1]
      if (last && r.start <= last.end) last.end = Math.max(last.end, r.end)
      else out.push({ ...r })
    }
    return out
  }

  get kept(): TimeRange[] {
    const out: TimeRange[] = []
    let cursor = 0
    for (const r of this.mergedRemoved) {
      if (r.start - cursor >= EditModel.minSegment) out.push({ start: cursor, end: r.start })
      cursor = r.end
    }
    if (this.duration - cursor >= EditModel.minSegment) out.push({ start: cursor, end: this.duration })
    return out
  }

  get keptDuration(): number {
    return this.kept.reduce((sum, r) => sum + duration(r), 0)
  }

  isRemoved(t: number): boolean {
    return this.mergedRemoved.some((r) => t >= r.start && t < r.end)
  }

  /** Start of the first kept segment at or after `t`; undefined if none. */
  nextKeptStart(after: number): number | undefined {
    if (!this.isRemoved(after)) return after
    return this.kept.find((r) => r.start > after)?.start
  }
}
