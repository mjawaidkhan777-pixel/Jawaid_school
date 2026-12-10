/**
 * Cover for absent teachers: which lessons need someone, who is free, and a fair way to share the work.
 * Pure functions over one school day, so they can be tested without a database.
 */

export interface Absence {
  teacherId: string;
  /** null = away the whole day */
  periods: number[] | null;
}

export interface Lesson {
  classId: string;
  position: number;
  subject: string;
  teacherId: string | null;
}

export interface Cover {
  classId: string;
  position: number;
  teacherId: string;
}

export interface DayData {
  teachers: { id: string; name: string }[];
  absences: Absence[];
  /** Every lesson on this weekday, all classes. */
  lessons: Lesson[];
  /** Covers already set on this date. */
  covers: Cover[];
  /** Covers per teacher this week (Monday to Sunday), this date included. */
  coversThisWeek: Map<string, number>;
  /** Classes and subjects each teacher teaches in the normal week. */
  teaches: Map<string, { classes: Set<string>; subjects: Set<string> }>;
}

export interface FreeTeacher {
  teacherId: string;
  name: string;
  coversToday: number;
  coversThisWeek: number;
  lessonsToday: number;
  teachesClass: boolean;
  teachesSubject: boolean;
}

/** No teacher is given more than this many covers in a day by "fill all". */
export const MAX_COVERS_A_DAY = 2;

export function isAway(absences: Absence[], teacherId: string | null, position: number): boolean {
  if (!teacherId) return false;
  return absences.some((a) => a.teacherId === teacherId && (a.periods === null || a.periods.includes(position)));
}

/** Lessons whose own teacher is away. */
export function lessonsNeedingCover(d: Pick<DayData, 'absences' | 'lessons'>): Lesson[] {
  return d.lessons
    .filter((l) => isAway(d.absences, l.teacherId, l.position))
    .sort((a, b) => a.position - b.position || a.classId.localeCompare(b.classId));
}

/**
 * Teachers free to cover a lesson: not away, not teaching then, not covering another class then.
 * Best first: the fewest covers this week and today, then the lightest day, then someone who knows
 * the class or the subject.
 */
export function freeTeachers(d: DayData, lesson: Pick<Lesson, 'classId' | 'position' | 'subject'>): FreeTeacher[] {
  const subject = lesson.subject.trim().toLowerCase();
  const out: FreeTeacher[] = [];
  for (const t of d.teachers) {
    if (isAway(d.absences, t.id, lesson.position)) continue;
    if (d.lessons.some((l) => l.teacherId === t.id && l.position === lesson.position)) continue;
    if (d.covers.some((c) => c.teacherId === t.id && c.position === lesson.position && c.classId !== lesson.classId)) continue;
    const coversToday = d.covers.filter((c) => c.teacherId === t.id).length;
    const knows = d.teaches.get(t.id);
    out.push({
      teacherId: t.id,
      name: t.name,
      coversToday,
      coversThisWeek: d.coversThisWeek.get(t.id) ?? 0,
      lessonsToday: d.lessons.filter((l) => l.teacherId === t.id).length + coversToday,
      teachesClass: knows?.classes.has(lesson.classId) ?? false,
      teachesSubject: knows?.subjects.has(subject) ?? false,
    });
  }
  return out.sort(
    (a, b) =>
      a.coversThisWeek - b.coversThisWeek ||
      a.coversToday - b.coversToday ||
      a.lessonsToday - b.lessonsToday ||
      Number(b.teachesSubject) - Number(a.teachesSubject) ||
      Number(b.teachesClass) - Number(a.teachesClass) ||
      a.name.localeCompare(b.name),
  );
}

/**
 * "Fill all": gives each uncovered lesson, period by period, to the best free teacher who has fewer
 * than MAX_COVERS_A_DAY covers that day. Lessons no one can take are left for the office.
 */
export function planCover(d: DayData): { assigned: Cover[]; left: Lesson[] } {
  const covers = [...d.covers];
  const week = new Map(d.coversThisWeek);
  const assigned: Cover[] = [];
  const left: Lesson[] = [];
  for (const l of lessonsNeedingCover(d)) {
    if (covers.some((c) => c.classId === l.classId && c.position === l.position)) continue;
    const best = freeTeachers({ ...d, covers, coversThisWeek: week }, l).find((t) => t.coversToday < MAX_COVERS_A_DAY);
    if (!best) {
      left.push(l);
      continue;
    }
    const c = { classId: l.classId, position: l.position, teacherId: best.teacherId };
    covers.push(c);
    assigned.push(c);
    week.set(best.teacherId, (week.get(best.teacherId) ?? 0) + 1);
  }
  return { assigned, left };
}
