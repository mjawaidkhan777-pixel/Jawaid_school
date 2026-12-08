/**
 * Exam results: grades, totals and class positions. Pure functions, no database.
 *
 * The default scale follows the Pakistani boards (BISE): A1 from 80%, pass from 33%.
 */

export interface GradeBand {
  grade: string;
  min: number; // lowest percentage for this grade
  label: string;
}

export const DEFAULT_SCALE: GradeBand[] = [
  { grade: 'A1', min: 80, label: 'Outstanding' },
  { grade: 'A', min: 70, label: 'Excellent' },
  { grade: 'B', min: 60, label: 'Very good' },
  { grade: 'C', min: 50, label: 'Good' },
  { grade: 'D', min: 40, label: 'Fair' },
  { grade: 'E', min: 33, label: 'Pass' },
  { grade: 'F', min: 0, label: 'Needs to improve' },
];

export const DEFAULT_PASS_PERCENT = 33;

export function round1(n: number): number {
  return Math.round(n * 10) / 10;
}

export function gradeFor(percent: number, scale: GradeBand[] = DEFAULT_SCALE): GradeBand {
  const sorted = [...scale].sort((a, b) => b.min - a.min);
  return sorted.find((b) => percent >= b.min) ?? sorted[sorted.length - 1];
}

export interface Paper {
  id: string;
  subject: string;
  maxMarks: number;
  passMarks?: number | null; // default: 33% of max
}

export interface Mark {
  paperId: string;
  studentId: string;
  obtained: number | null;
  absent: boolean;
}

export interface SubjectResult {
  paperId: string;
  subject: string;
  maxMarks: number;
  obtained: number | null; // null = not marked yet
  absent: boolean;
  percent: number | null;
  grade: string | null;
  passed: boolean | null;
  classAverage: number | null; // percent
  highest: number | null; // marks
}

export interface StudentResult {
  studentId: string;
  subjects: SubjectResult[];
  obtained: number;
  maxMarks: number; // of the papers that are marked
  percent: number | null;
  grade: string | null;
  gradeLabel: string | null;
  passed: boolean | null; // passed every subject
  complete: boolean; // every paper marked
  position: number | null; // 1 = top of class; equal totals share a position
}

/**
 * Builds every student's result for one class and one exam.
 * Absent counts as zero. Positions are given only to students with every paper marked.
 */
export function classResults(
  papers: Paper[],
  studentIds: string[],
  marks: Mark[],
  scale: GradeBand[] = DEFAULT_SCALE,
  passPercent: number = DEFAULT_PASS_PERCENT,
): StudentResult[] {
  const byKey = new Map(marks.map((m) => [`${m.paperId}:${m.studentId}`, m]));

  const paperStats = new Map<string, { average: number | null; highest: number | null }>();
  for (const p of papers) {
    const scores = marks
      .filter((m) => m.paperId === p.id && (m.absent || m.obtained !== null))
      .map((m) => (m.absent ? 0 : (m.obtained as number)));
    paperStats.set(p.id, {
      average: scores.length ? round1((scores.reduce((a, b) => a + b, 0) / scores.length / p.maxMarks) * 100) : null,
      highest: scores.length ? Math.max(...scores) : null,
    });
  }

  const results: StudentResult[] = studentIds.map((studentId) => {
    let obtained = 0;
    let maxMarks = 0;
    let passedAll = true;
    let complete = papers.length > 0;
    const subjects = papers.map((p): SubjectResult => {
      const m = byKey.get(`${p.id}:${studentId}`);
      const marked = !!m && (m.absent || m.obtained !== null);
      if (!marked) {
        complete = false;
        return {
          paperId: p.id, subject: p.subject, maxMarks: p.maxMarks, obtained: null, absent: false,
          percent: null, grade: null, passed: null, ...statsOf(p.id),
        };
      }
      const score = m!.absent ? 0 : (m!.obtained as number);
      const percent = round1((score / p.maxMarks) * 100);
      const passMarks = p.passMarks ?? (p.maxMarks * passPercent) / 100;
      const passed = !m!.absent && score >= passMarks;
      if (!passed) passedAll = false;
      obtained += score;
      maxMarks += p.maxMarks;
      return {
        paperId: p.id, subject: p.subject, maxMarks: p.maxMarks, obtained: m!.absent ? null : score, absent: m!.absent,
        percent, grade: gradeFor(percent, scale).grade, passed, ...statsOf(p.id),
      };
    });
    const percent = maxMarks ? round1((obtained / maxMarks) * 100) : null;
    const band = percent === null ? null : gradeFor(percent, scale);
    return {
      studentId, subjects, obtained, maxMarks, percent,
      grade: band?.grade ?? null, gradeLabel: band?.label ?? null,
      passed: maxMarks ? passedAll : null, complete, position: null,
    };
  });

  // Competition ranking ("1, 2, 2, 4") on the exact share of marks, among complete results.
  const ranked = results
    .filter((r) => r.complete && r.maxMarks > 0)
    .sort((a, b) => b.obtained / b.maxMarks - a.obtained / a.maxMarks);
  ranked.forEach((r, i) => {
    const prev = ranked[i - 1];
    r.position = prev && prev.obtained / prev.maxMarks === r.obtained / r.maxMarks ? prev.position : i + 1;
  });
  return results;

  function statsOf(paperId: string) {
    const s = paperStats.get(paperId)!;
    return { classAverage: s.average, highest: s.highest };
  }
}

export interface Grading {
  scale: GradeBand[];
  passPercent: number;
}

/**
 * Checks a school's own scale. Returns a problem in plain words, or null when it is usable:
 * 2–12 grades, unique names, unique lowest marks between 0 and 100, and one grade starting at 0%.
 */
export function scaleProblem(scale: GradeBand[]): string | null {
  if (scale.length < 2 || scale.length > 12) return 'Use between 2 and 12 grades';
  const names = scale.map((b) => b.grade.trim().toLowerCase());
  if (names.some((n) => !n)) return 'Every grade needs a name';
  if (new Set(names).size !== names.length) return 'Each grade name can be used once';
  if (scale.some((b) => !(b.min >= 0 && b.min <= 100))) return 'Lowest marks must be between 0 and 100';
  if (new Set(scale.map((b) => b.min)).size !== scale.length) return 'Two grades start at the same percentage';
  if (!scale.some((b) => b.min === 0)) return 'One grade must start at 0% so every score gets a grade';
  return null;
}

/** "1st", "2nd", "3rd", "11th", "22nd" */
export function ordinal(n: number): string {
  const s = ['th', 'st', 'nd', 'rd'];
  const v = n % 100;
  return n + (s[(v - 20) % 10] ?? s[v] ?? s[0]);
}
