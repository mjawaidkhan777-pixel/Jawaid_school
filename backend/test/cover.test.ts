import { describe, expect, it } from 'vitest';
import { freeTeachers, lessonsNeedingCover, planCover, type DayData } from '../src/domain/cover.js';

const day = (over: Partial<DayData> = {}): DayData => ({
  teachers: [
    { id: 'a', name: 'Asma' },
    { id: 'b', name: 'Babar' },
    { id: 'c', name: 'Chand' },
  ],
  absences: [{ teacherId: 'a', periods: null }],
  lessons: [1, 2, 3, 4].map((p) => ({ classId: 'g1', position: p, subject: 'Maths', teacherId: 'a' })),
  covers: [],
  coversThisWeek: new Map(),
  teaches: new Map(),
  ...over,
});

describe('cover', () => {
  it('only the away periods need cover', () => {
    expect(lessonsNeedingCover(day({ absences: [{ teacherId: 'a', periods: [3, 4] }] })).map((l) => l.position)).toEqual([3, 4]);
    expect(lessonsNeedingCover(day({ absences: [] }))).toEqual([]);
  });

  it('prefers whoever has covered least this week, then a teacher of the subject', () => {
    const d = day({
      coversThisWeek: new Map([['b', 2]]),
      teaches: new Map([['c', { classes: new Set(['g9']), subjects: new Set(['maths']) }]]),
    });
    expect(freeTeachers(d, d.lessons[0]).map((t) => t.name)).toEqual(['Chand', 'Babar']);
  });

  it('shares the work and gives no one more than two covers a day', () => {
    const plan = planCover(day({ lessons: [1, 2, 3, 4, 5].map((p) => ({ classId: 'g1', position: p, subject: 'Maths', teacherId: 'a' })) }));
    expect(plan.assigned.map((c) => c.teacherId)).toEqual(['b', 'c', 'b', 'c']);
    expect(plan.left.map((l) => l.position)).toEqual([5]);
  });
});
