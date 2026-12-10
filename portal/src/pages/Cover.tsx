import { useState, type FormEvent } from 'react';
import { api } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { Alert, Badge, Card, Empty, Field, Loading, Modal, PageHeader, Stat } from '../components/ui';

interface Bell {
  position: number;
  label: string | null;
  startsAt: string;
  endsAt: string;
  isBreak: boolean;
}
interface Absence {
  id: string;
  teacherId: string;
  teacherName: string;
  startsOn: string;
  endsOn: string;
  periods: number[] | null;
  reason: string | null;
  selfReported: boolean;
}
interface FreeTeacher {
  teacherId: string;
  name: string;
  coversToday: number;
  coversThisWeek: number;
  lessonsToday: number;
  teachesClass: boolean;
  teachesSubject: boolean;
}
interface Lesson {
  classId: string;
  className: string;
  position: number;
  subject: string;
  room: string | null;
  teacherName: string | null;
  startsAt: string | null;
  endsAt: string | null;
  cover: { teacherId: string; teacherName: string; note: string | null } | null;
  free: FreeTeacher[];
}
interface Board {
  date: string;
  today: string;
  weekday: number;
  holiday: string | null;
  schoolDay: boolean;
  absences: Absence[];
  lessons: Lesson[];
  teachers: { id: string; name: string }[];
  bells: Bell[];
}

const clock = (t: string) => {
  const [h, m] = t.split(':').map(Number);
  return `${h % 12 === 0 ? 12 : h % 12}:${String(m).padStart(2, '0')}`;
};
const longDate = (iso: string) =>
  new Date(`${iso}T00:00:00Z`).toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' });
const shortDate = (iso: string) =>
  new Date(`${iso}T00:00:00Z`).toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short', timeZone: 'UTC' });
const addDays = (iso: string, n: number) => {
  const d = new Date(`${iso}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
};

/** "Periods 4, 5 and 6" */
function periodsText(p: number[] | null) {
  if (!p) return 'Whole day';
  if (p.length === 1) return `Period ${p[0]}`;
  return `Periods ${p.slice(0, -1).join(', ')} and ${p.at(-1)}`;
}

/** Why a teacher is a good choice, in a few words. */
function why(t: FreeTeacher) {
  const bits = [t.coversThisWeek === 0 ? 'no covers this week' : `${t.coversThisWeek} cover${t.coversThisWeek === 1 ? '' : 's'} this week`];
  if (t.teachesSubject) bits.push('teaches this subject');
  else if (t.teachesClass) bits.push('knows the class');
  return bits.join(' · ');
}

export default function Cover() {
  const [date, setDate] = useState<string | null>(null);
  const [marking, setMarking] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const board = useLoad(() => api.get<Board>(`/cover${date ? `?date=${date}` : ''}`), [date]);
  const act = useAction();
  const b = board.data;

  const reload = () => void board.reload();
  const go = (d: string) => {
    setNotice(null);
    act.setError(null);
    setDate(d);
  };

  async function assign(l: Lesson, teacherId: string) {
    if (!b) return;
    setNotice(null);
    const ok = await act.run(() =>
      teacherId
        ? api.put(`/cover/${b.date}/${l.classId}/${l.position}`, { teacherId })
        : api.del(`/cover/${b.date}/${l.classId}/${l.position}`),
    );
    if (ok !== undefined) reload();
  }

  async function fill() {
    if (!b) return;
    const r = await act.run(() => api.post<{ assigned: number; left: number }>('/cover/fill', { date: b.date }));
    if (!r) return;
    setNotice(
      r.left
        ? `${r.assigned} lesson${r.assigned === 1 ? '' : 's'} given out. ${r.left} still need${r.left === 1 ? 's' : ''} someone: no teacher is free then, or everyone free already has two covers today.`
        : `Done: ${r.assigned} lesson${r.assigned === 1 ? '' : 's'} given out fairly. Each teacher has been told.`,
    );
    reload();
  }

  async function removeAbsence(a: Absence) {
    if (!confirm(`Remove ${a.teacherName}'s absence? Any covers arranged for it are cancelled and those teachers are told.`)) return;
    if ((await act.run(() => api.del(`/cover/absences/${a.id}`))) !== undefined) reload();
  }

  if (board.loading && !b) return <Loading />;
  if (!b) return <Alert>{board.error}</Alert>;

  const covered = b.lessons.filter((l) => l.cover).length;
  const open = b.lessons.length - covered;
  const canFill = open > 0 && b.lessons.some((l) => !l.cover && l.free.length > 0);

  return (
    <>
      <PageHeader
        title="Cover"
        subtitle="When a teacher is away, give their lessons to teachers who are free. Teachers can also report an absence from the Staff app."
        actions={
          <>
            <button className="btn" onClick={() => window.print()} disabled={!b.lessons.length}>🖨 Print cover sheet</button>
            <button className="btn btn-primary" onClick={() => setMarking(true)}>+ Mark a teacher away</button>
          </>
        }
      />

      <div className="cv-datebar no-print">
        <button className="btn" onClick={() => go(addDays(b.date, -1))} aria-label="Previous day">‹</button>
        <div className="cv-date">
          <strong>{b.date === b.today ? 'Today' : b.date === addDays(b.today, 1) ? 'Tomorrow' : shortDate(b.date)}</strong>
          <span className="muted">{longDate(b.date)}</span>
        </div>
        <button className="btn" onClick={() => go(addDays(b.date, 1))} aria-label="Next day">›</button>
        <input type="date" value={b.date} onChange={(e) => e.target.value && go(e.target.value)} aria-label="Choose a day" />
        {b.date !== b.today && <button className="btn btn-ghost" onClick={() => go(b.today)}>Back to today</button>}
      </div>
      <h2 className="cv-print-title">Cover · {longDate(b.date)}</h2>

      <Alert kind="success">{notice}</Alert>
      <Alert>{act.error ?? board.error}</Alert>

      {b.holiday ? (
        <Card><Empty>🏖 {b.holiday}: a holiday, so no lessons need cover.</Empty></Card>
      ) : !b.schoolDay ? (
        <Card><Empty>No school on {longDate(b.date).split(' ')[0]}s: there are no bell times for this day.</Empty></Card>
      ) : (
        <>
          <div className="stats cv-stats no-print">
            <Stat label="Teachers away" value={b.absences.length} />
            <Stat label="Lessons to cover" value={b.lessons.length} />
            <Stat label="Still to arrange" value={open} tone={open ? 'bad' : b.lessons.length ? 'good' : undefined} hint={b.lessons.length && !open ? 'Every lesson has a teacher' : undefined} />
          </div>

          <Card title="Away" className="no-print">
            {b.absences.length === 0 ? (
              <Empty>No one is away. When a teacher calls in sick, press “Mark a teacher away”.</Empty>
            ) : (
              <ul className="cv-away">
                {b.absences.map((a) => (
                  <li key={a.id}>
                    <span className="cv-avatar">{a.teacherName.split(' ').map((w) => w[0]).slice(0, 2).join('')}</span>
                    <div>
                      <strong>{a.teacherName}</strong>
                      <div className="muted small">
                        {periodsText(a.periods)}
                        {a.startsOn !== a.endsOn && ` · ${shortDate(a.startsOn)} to ${shortDate(a.endsOn)}`}
                        {a.reason && ` · ${a.reason}`}
                      </div>
                    </div>
                    {a.selfReported && <Badge tone="info">Reported in the Staff app</Badge>}
                    <button className="btn btn-sm btn-ghost" onClick={() => void removeAbsence(a)} disabled={act.busy}>Remove</button>
                  </li>
                ))}
              </ul>
            )}
          </Card>

          {b.lessons.length > 0 && (
            <Card
              title="Lessons to cover"
              actions={
                canFill && (
                  <button className="btn btn-primary no-print" onClick={() => void fill()} disabled={act.busy}>
                    ⚡ Fill {open === 1 ? 'it' : `all ${open}`} fairly
                  </button>
                )
              }
            >
              <p className="muted small no-print cv-hint">
                Free teachers are listed best first: whoever has covered least this week, then someone who teaches the subject or knows the class. “Fill fairly” gives no one more than two covers a day.
              </p>
              <div className="table-scroll">
                <table className="table cv-table">
                  <thead>
                    <tr><th>Period</th><th>Class</th><th>Lesson</th><th>Away</th><th>Cover</th></tr>
                  </thead>
                  <tbody>
                    {b.lessons.map((l) => (
                      <tr key={`${l.classId}-${l.position}`} className={l.cover ? 'cv-done' : 'cv-open'}>
                        <td>
                          <strong className="cv-period">{l.position}</strong>
                          {l.startsAt && <span className="muted small">{clock(l.startsAt)} – {clock(l.endsAt!)}</span>}
                        </td>
                        <td><strong>{l.className}</strong></td>
                        <td>{l.subject}{l.room && <span className="muted"> · {l.room}</span>}</td>
                        <td>{l.teacherName}</td>
                        <td className="cv-pick">
                          <select
                            className="no-print"
                            value={l.cover?.teacherId ?? ''}
                            onChange={(e) => void assign(l, e.target.value)}
                            disabled={act.busy}
                            aria-label={`Cover for ${l.className}, period ${l.position}`}
                          >
                            <option value="">{l.free.length ? (l.cover ? 'No cover' : 'Choose a teacher…') : 'No one is free'}</option>
                            {l.free.map((t, i) => (
                              <option key={t.teacherId} value={t.teacherId}>
                                {t.name}{i === 0 && !l.cover ? ' ★' : ''} — {why(t)}
                              </option>
                            ))}
                          </select>
                          <span className="cv-print-name">{l.cover?.teacherName ?? '________________'}</span>
                          {!l.cover && l.free.length === 0 && <div className="small cv-none no-print">Everyone is teaching or away. The class may need to be supervised or combined.</div>}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </Card>
          )}
          {b.absences.length > 0 && b.lessons.length === 0 && (
            <Card><Empty>The teachers away have no lessons on this day, so nothing needs cover.</Empty></Card>
          )}
        </>
      )}

      {marking && (
        <AbsenceModal
          board={b}
          onClose={() => setMarking(false)}
          onSaved={(msg, startsOn) => {
            setMarking(false);
            setNotice(msg);
            if (startsOn !== b.date) setDate(startsOn);
            else reload();
          }}
        />
      )}
    </>
  );
}

function AbsenceModal({ board, onClose, onSaved }: { board: Board; onClose: () => void; onSaved: (msg: string, startsOn: string) => void }) {
  const away = new Set(board.absences.map((a) => a.teacherId));
  const [teacherId, setTeacherId] = useState(board.teachers.find((t) => !away.has(t.id))?.id ?? '');
  const [startsOn, setStartsOn] = useState(board.date);
  const [endsOn, setEndsOn] = useState(board.date);
  const [whole, setWhole] = useState(true);
  const [periods, setPeriods] = useState<number[]>([]);
  const [reason, setReason] = useState('');
  const act = useAction();
  const lessons = board.bells.filter((x) => !x.isBreak);

  async function save(e: FormEvent) {
    e.preventDefault();
    if (!whole && !periods.length) return act.setError('Choose the periods the teacher will miss');
    const r = await act.run(() =>
      api.post<{ lessons: number; droppedCovers: number }>('/cover/absences', {
        teacherId,
        startsOn,
        endsOn: endsOn < startsOn ? startsOn : endsOn,
        periods: whole ? null : periods,
        reason: reason || null,
      }),
    );
    if (!r) return;
    const name = board.teachers.find((t) => t.id === teacherId)?.name ?? 'The teacher';
    const parts = [`${name} is marked away.`, r.lessons ? `${r.lessons} lesson${r.lessons === 1 ? '' : 's'} need${r.lessons === 1 ? 's' : ''} cover.` : 'They have no lessons then.'];
    if (r.droppedCovers) parts.push(`${r.droppedCovers} cover${r.droppedCovers === 1 ? '' : 's'} they were giving need${r.droppedCovers === 1 ? 's' : ''} someone else.`);
    onSaved(parts.join(' '), startsOn);
  }

  return (
    <Modal title="Mark a teacher away" onClose={onClose}>
      <form onSubmit={save} className="form">
        <Field label="Teacher">
          <select value={teacherId} onChange={(e) => setTeacherId(e.target.value)} required>
            {board.teachers.map((t) => (
              <option key={t.id} value={t.id} disabled={away.has(t.id) && startsOn === board.date}>
                {t.name}{away.has(t.id) && startsOn === board.date ? ' (already away)' : ''}
              </option>
            ))}
          </select>
        </Field>
        <div className="grid-2">
          <Field label="First day">
            <input type="date" value={startsOn} onChange={(e) => { setStartsOn(e.target.value); if (endsOn < e.target.value) setEndsOn(e.target.value); }} required />
          </Field>
          <Field label="Last day" hint="The same day for a single day">
            <input type="date" value={endsOn} min={startsOn} onChange={(e) => setEndsOn(e.target.value)} required />
          </Field>
        </div>
        <div className="seg" role="radiogroup" aria-label="How long">
          <label className={whole ? 'on' : ''}><input type="radio" checked={whole} onChange={() => setWhole(true)} />Whole day</label>
          <label className={!whole ? 'on' : ''}><input type="radio" checked={!whole} onChange={() => setWhole(false)} />Only some periods</label>
        </div>
        {!whole && (
          <Field label="Periods missed" hint="For example, leaving after the break">
            <div className="cv-periods">
              {(lessons.length ? lessons.map((x) => x.position) : Array.from({ length: 8 }, (_, i) => i + 1)).map((p) => (
                <label key={p} className={periods.includes(p) ? 'on' : ''}>
                  <input
                    type="checkbox"
                    checked={periods.includes(p)}
                    onChange={(e) => setPeriods(e.target.checked ? [...periods, p].sort((a, c) => a - c) : periods.filter((x) => x !== p))}
                  />
                  {p}
                </label>
              ))}
            </div>
          </Field>
        )}
        <Field label="Reason (optional)" hint="Only the office sees this">
          <input value={reason} onChange={(e) => setReason(e.target.value)} placeholder="e.g. Sick, family wedding, training" maxLength={200} />
        </Field>
        <Alert>{act.error}</Alert>
        <div className="actions">
          <button type="button" className="btn" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={act.busy || !teacherId}>{act.busy ? 'Saving…' : 'Mark away'}</button>
        </div>
      </form>
    </Modal>
  );
}
