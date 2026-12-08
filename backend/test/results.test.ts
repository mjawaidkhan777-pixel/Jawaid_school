import { describe, expect, it } from 'vitest';
import { classResults, gradeFor, ordinal, scaleProblem, type Mark, type Paper } from '../src/domain/results.js';

const papers: Paper[] = [
  { id: 'eng', subject: 'English', maxMarks: 100 },
  { id: 'math', subject: 'Mathematics', maxMarks: 75 },
];
const mark = (paperId: string, studentId: string, obtained: number | null, absent = false): Mark => ({ paperId, studentId, obtained, absent });

describe('grades', () => {
  it('uses the board scale', () => {
    expect(gradeFor(80).grade).toBe('A1');
    expect(gradeFor(79.9).grade).toBe('A');
    expect(gradeFor(60).grade).toBe('B');
    expect(gradeFor(33).grade).toBe('E');
    expect(gradeFor(32.9).grade).toBe('F');
    expect(gradeFor(0).label).toBe('Needs to improve');
  });

  it('writes ordinals', () => {
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 101, 111].map(ordinal)).toEqual(
      ['1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '22nd', '101st', '111th'],
    );
  });
});

describe('class results', () => {
  it('totals, grades and subject statistics', () => {
    const [ali] = classResults(papers, ['ali', 'sara'], [
      mark('eng', 'ali', 85), mark('math', 'ali', 60),
      mark('eng', 'sara', 65), mark('math', 'sara', 30),
    ]);
    expect(ali).toMatchObject({ obtained: 145, maxMarks: 175, percent: 82.9, grade: 'A1', passed: true, complete: true, position: 1 });
    expect(ali.subjects[0]).toMatchObject({ subject: 'English', percent: 85, grade: 'A1', classAverage: 75, highest: 85 });
    expect(ali.subjects[1]).toMatchObject({ percent: 80, classAverage: 60, highest: 60 });
  });

  it('fails a subject below 33% (or the paper\'s own pass mark) and counts absence as zero', () => {
    const [r] = classResults(
      [...papers, { id: 'urdu', subject: 'Urdu', maxMarks: 50, passMarks: 25 }],
      ['ali'],
      [mark('eng', 'ali', 90), mark('math', 'ali', null, true), mark('urdu', 'ali', 24)],
    );
    expect(r.subjects[1]).toMatchObject({ absent: true, obtained: null, percent: 0, grade: 'F', passed: false });
    expect(r.subjects[2]).toMatchObject({ percent: 48, grade: 'D', passed: false });
    expect(r).toMatchObject({ obtained: 114, maxMarks: 225, passed: false, complete: true });
  });

  it('shares positions on equal totals and leaves unfinished results unranked', () => {
    const rs = classResults(papers, ['a', 'b', 'c', 'd', 'e'], [
      mark('eng', 'a', 90), mark('math', 'a', 70),
      mark('eng', 'b', 80), mark('math', 'b', 60),
      mark('eng', 'c', 80), mark('math', 'c', 60),
      mark('eng', 'd', 50), mark('math', 'd', 40),
      mark('eng', 'e', 99), // maths not marked yet
    ]);
    expect(rs.map((r) => r.position)).toEqual([1, 2, 2, 4, null]);
    expect(rs[4]).toMatchObject({ complete: false, obtained: 99, maxMarks: 100, percent: 99 });
    expect(rs[4].subjects[1]).toMatchObject({ obtained: null, grade: null, passed: null });
  });

  it('handles an exam with nothing marked', () => {
    const [r] = classResults(papers, ['ali'], []);
    expect(r).toMatchObject({ percent: null, grade: null, passed: null, complete: false, position: null });
    expect(r.subjects[0]).toMatchObject({ classAverage: null, highest: null });
  });
});

describe("a school's own scale", () => {
  const scale = [
    { grade: 'A+', min: 90, label: 'Exceptional' },
    { grade: 'A', min: 75, label: 'Very good' },
    { grade: 'B', min: 50, label: 'Satisfactory' },
    { grade: 'U', min: 0, label: 'Ungraded' },
  ];

  it('grades and passes by the school rules', () => {
    const [r] = classResults(papers, ['ali'], [mark('eng', 'ali', 92), mark('math', 'ali', 30)], scale, 50);
    expect(r.subjects[0]).toMatchObject({ grade: 'A+', passed: true });
    expect(r.subjects[1]).toMatchObject({ percent: 40, grade: 'U', passed: false }); // 40% passes the board but not this school
    expect(r).toMatchObject({ percent: 69.7, grade: 'B', gradeLabel: 'Satisfactory', passed: false });
  });

  it('explains what is wrong with a scale', () => {
    expect(scaleProblem(scale)).toBeNull();
    expect(scaleProblem(scale.slice(0, 1))).toMatch(/between 2 and 12/);
    expect(scaleProblem([...scale, { grade: 'a', min: 60, label: 'x' }])).toMatch(/used once/);
    expect(scaleProblem([...scale, { grade: 'C', min: 75, label: 'x' }])).toMatch(/same percentage/);
    expect(scaleProblem(scale.slice(0, 3))).toMatch(/0%/);
  });
});
