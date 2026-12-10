import { Link, useParams } from 'react-router-dom';
import { api, ApiError } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { dateLabel } from '../lib/format';
import { Alert, Loading } from '../components/ui';

interface Subject {
  paperId: string;
  subject: string;
  maxMarks: number;
  obtained: number | null;
  absent: boolean;
  percent: number | null;
  grade: string | null;
  passed: boolean | null;
  classAverage: number | null;
  highest: number | null;
  remark: string | null;
}

interface Card {
  exam: { id: string; name: string; startsOn: string; endsOn: string; published: boolean };
  school: { name: string; motto: string | null };
  student: { id: string; name: string; admissionNo: string; dateOfBirth: string; className: string };
  classTeacher: string | null;
  subjects: Subject[];
  total: { obtained: number; maxMarks: number; percent: number | null; grade: string | null; gradeLabel: string | null; passed: boolean | null; complete: boolean };
  positionText: string | null;
  classSize: number;
  classAverage: number | null;
  remark: { text: string; by: string | null } | null;
  attendance: { days: number; present: number; absent: number; late: number; leave: number; percent: number | null };
  gradingScale: { grade: string; min: number; label: string }[];
  passPercent: number;
}

interface Branding {
  logoUrl: string | null;
  brandColor: string;
  phone: string | null;
  email: string | null;
  address: string | null;
}

const marks = (n: number | null) => (n === null ? '—' : Number.isInteger(n) ? String(n) : n.toFixed(1));

/** Printable report cards, one A4 page per student, for a whole class. */
export default function ReportCards() {
  const { examId, classId } = useParams<{ examId: string; classId: string }>();
  const data = useLoad(async () => {
    const sheet = await api.get<{ className: string; exam: { name: string }; students: { id: string }[] }>(`/classes/${classId}/exams/${examId}`);
    const cards: Card[] = [];
    for (const s of sheet.students) {
      try {
        cards.push(await api.get<Card>(`/students/${s.id}/report-cards/${examId}`));
      } catch (e) {
        if (!(e instanceof ApiError && e.status === 404)) throw e; // no marks for this student
      }
    }
    const branding = await api.get<Branding>('/settings/school').catch(() => null);
    return { sheet, cards, branding };
  }, [examId, classId]);
  const pdf = useAction();

  if (data.loading && !data.data) return <Loading />;
  if (data.error || !data.data) return <Alert>{data.error}</Alert>;
  const { sheet, cards, branding } = data.data;
  const color = branding?.brandColor ?? '#0B6E5F';

  return (
    <>
      <div className="no-print toolbar">
        <Link to="/exams" className="btn btn-ghost">← Exams</Link>
        <span className="muted">{sheet.className} · {sheet.exam.name} · {cards.length} report card{cards.length === 1 ? '' : 's'}</span>
        <span style={{ flex: 1 }} />
        <button
          className="btn"
          onClick={() => void pdf.run(() => api.download(`/exams/${examId}/classes/${classId}/report-cards.pdf`, 'report-cards.pdf'))}
          disabled={!cards.length || pdf.busy}
          title="One PDF with every card, to save or email"
        >
          {pdf.busy ? 'Making PDF…' : 'Download PDF'}
        </button>
        <button className="btn btn-primary" onClick={() => window.print()} disabled={!cards.length}>Print all</button>
      </div>
      {pdf.error && <div className="no-print"><Alert>{pdf.error}</Alert></div>}
      {cards.length === 0 && <Alert kind="info">No marks have been entered for this class yet.</Alert>}
      {cards.length > 0 && !cards[0].exam.published && (
        <div className="no-print"><Alert kind="info">Draft: these results are not published yet, so parents cannot see them.</Alert></div>
      )}
      {cards.map((c) => (
        <article className="report-card" key={c.student.id} style={{ ['--rc' as string]: color }}>
          <header className="rc-head">
            {branding?.logoUrl ? <img src={`/api${branding.logoUrl}`} alt="" className="rc-logo" /> : <div className="rc-logo rc-logo-text">{c.school.name.slice(0, 1)}</div>}
            <div>
              <h1>{c.school.name}</h1>
              {c.school.motto && <p className="rc-motto">{c.school.motto}</p>}
              {branding && <p className="rc-contact">{[branding.address, branding.phone, branding.email].filter(Boolean).join(' · ')}</p>}
            </div>
            <div className="rc-title">
              <span>Report card</span>
              <strong>{c.exam.name}</strong>
              <small>{dateLabel(c.exam.startsOn)} – {dateLabel(c.exam.endsOn)}</small>
            </div>
          </header>

          <section className="rc-student">
            <div><span>Student</span><strong>{c.student.name}</strong></div>
            <div><span>Class</span><strong>{c.student.className}</strong></div>
            <div><span>Admission no.</span><strong>{c.student.admissionNo}</strong></div>
            <div><span>Date of birth</span><strong>{dateLabel(c.student.dateOfBirth)}</strong></div>
            <div><span>Class teacher</span><strong>{c.classTeacher ?? '—'}</strong></div>
          </section>

          <table className="rc-table">
            <thead>
              <tr><th>Subject</th><th className="num">Total</th><th className="num">Obtained</th><th className="num">%</th><th className="num">Grade</th><th className="num">Class avg</th><th className="num">Highest</th><th>Teacher's note</th></tr>
            </thead>
            <tbody>
              {c.subjects.map((s) => (
                <tr key={s.paperId} className={s.passed === false ? 'rc-fail' : ''}>
                  <td>{s.subject}</td>
                  <td className="num">{marks(s.maxMarks)}</td>
                  <td className="num">{s.absent ? 'Absent' : s.obtained === null ? 'Not marked' : marks(s.obtained)}</td>
                  <td className="num">{s.percent === null ? '—' : s.percent.toFixed(1)}</td>
                  <td className="num"><strong>{s.grade ?? '—'}</strong></td>
                  <td className="num">{s.classAverage === null ? '—' : `${Math.round(s.classAverage)}%`}</td>
                  <td className="num">{marks(s.highest)}</td>
                  <td className="rc-note">{s.remark ?? ''}</td>
                </tr>
              ))}
            </tbody>
            <tfoot>
              <tr>
                <td>Total</td>
                <td className="num">{marks(c.total.maxMarks)}</td>
                <td className="num">{marks(c.total.obtained)}</td>
                <td className="num">{c.total.percent?.toFixed(1) ?? '—'}</td>
                <td className="num">{c.total.grade ?? '—'}</td>
                <td className="num">{c.classAverage === null ? '—' : `${Math.round(c.classAverage)}%`}</td>
                <td></td>
                <td></td>
              </tr>
            </tfoot>
          </table>

          <section className="rc-summary">
            <div className="rc-big"><span>Grade</span><strong>{c.total.grade ?? '—'}</strong><small>{c.total.gradeLabel ?? ''}</small></div>
            <div className="rc-big"><span>Percentage</span><strong>{c.total.percent === null ? '—' : `${c.total.percent.toFixed(1)}%`}</strong><small>{marks(c.total.obtained)} / {marks(c.total.maxMarks)}</small></div>
            <div className="rc-big"><span>Position</span><strong>{c.positionText ?? '—'}</strong><small>{c.positionText ? `out of ${c.classSize}` : 'not all papers marked'}</small></div>
            <div className="rc-big"><span>Result</span><strong className={c.total.passed === false ? 'bad' : ''}>{c.total.passed === null ? '—' : c.total.passed ? 'Pass' : 'Retake'}</strong><small>{c.total.passed === false ? 'in the subjects marked' : 'all subjects'}</small></div>
            <div className="rc-big"><span>Attendance</span><strong>{c.attendance.percent === null ? '—' : `${Math.round(c.attendance.percent)}%`}</strong><small>{c.attendance.days ? `${c.attendance.present + c.attendance.late} of ${c.attendance.days} days` : 'not recorded'}</small></div>
          </section>

          <section className="rc-remark">
            <span>Class teacher's remarks</span>
            <p>{c.remark?.text ?? ' '}</p>
          </section>

          <footer className="rc-foot">
            <div className="rc-key">
              <strong>Grades:</strong>{' '}
              {c.gradingScale.map((b, i) => `${b.grade} ${b.min}${i === 0 ? '%+' : `–${c.gradingScale[i - 1].min - 1}%`}`).join(' · ')}. Pass mark {c.passPercent}% per subject.
            </div>
            <div className="rc-signs">
              <div><span /><small>Class teacher</small></div>
              <div><span /><small>Principal</small></div>
              <div><span /><small>Parent / guardian</small></div>
            </div>
          </footer>
        </article>
      ))}
    </>
  );
}
