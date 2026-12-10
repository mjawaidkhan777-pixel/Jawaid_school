import { useMemo, useState, type FormEvent, type ReactNode } from 'react';
import { api } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { Alert, Badge, Card, Empty, Field, Loading, Modal, PageHeader } from '../components/ui';

interface Bell {
  position: number;
  label: string | null;
  startsAt: string;
  endsAt: string;
  isBreak: boolean;
}
interface Day {
  weekday: number;
  bells: Bell[];
}
interface Slot {
  weekday: number;
  position: number;
  subject: string;
  room: string | null;
  teacherId?: string | null;
  teacherName?: string | null;
  classId?: string;
  className?: string;
}
interface Busy {
  teacherId: string;
  weekday: number;
  position: number;
  className: string;
}
interface ClassRow {
  id: string;
  name: string;
  level: number;
  filled: number;
  periods: number;
}
interface Teacher {
  id: string;
  full_name: string;
  is_active: boolean;
}
interface ClassWeek {
  classId: string;
  className: string;
  days: Day[];
  slots: Slot[];
  busy: Busy[];
}

const DAYS = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const SHORT = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/** "13:10" -> "1:10" — school timetables read in 12-hour time without am/pm. */
const clock = (t: string) => {
  const [h, m] = t.split(':').map(Number);
  return `${h % 12 === 0 ? 12 : h % 12}:${String(m).padStart(2, '0')}`;
};
const span = (b: Bell) => `${clock(b.startsAt)} – ${clock(b.endsAt)}`;

/** Clearly different soft colours, one per subject (or class), in a steady order so the week reads at a glance. */
const HUES = [210, 152, 32, 275, 352, 188, 48, 320, 105, 235, 12, 295];
function palette(names: string[]) {
  const order = [...new Set(names)].sort((a, b) => a.localeCompare(b));
  return (name: string) => {
    const h = HUES[Math.max(0, order.indexOf(name)) % HUES.length];
    return { background: `hsl(${h} 75% 95.5%)`, borderColor: `hsl(${h} 45% 82%)`, ['--tt-accent' as string]: `hsl(${h} 55% 40%)` };
  };
}

/** Rows of the grid: every period number used on any day, with the time most days use. */
function rowsOf(days: Day[]) {
  const max = Math.max(0, ...days.map((d) => d.bells.length));
  return Array.from({ length: max }, (_, i) => {
    const bells = days.map((d) => d.bells[i]).filter(Boolean);
    const counts = new Map<string, number>();
    for (const b of bells) counts.set(span(b), (counts.get(span(b)) ?? 0) + 1);
    const common = [...counts.entries()].sort((a, b) => b[1] - a[1])[0]?.[0] ?? '';
    const allBreak = bells.length > 0 && bells.every((b) => b.isBreak);
    return { position: i + 1, time: common, allBreak, label: bells.find((b) => b.label)?.label ?? null };
  });
}

export default function Timetable() {
  const [view, setView] = useState<'class' | 'teacher'>('class');
  const [showBells, setShowBells] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);
  const bells = useLoad(() => api.get<{ days: Day[] }>('/timetable/bells'));
  const classes = useLoad(() => api.get<ClassRow[]>('/timetable/classes'));
  const teachers = useLoad(() => api.get<Teacher[]>('/users?role=teacher'));
  const days = bells.data?.days ?? [];

  return (
    <>
      <PageHeader
        title="Timetable"
        subtitle="Set the bell times once, then fill each class's week. Parents see their child's timetable and teachers see their own week in the apps."
        actions={
          <>
            <button className="btn" onClick={() => setShowBells(true)}>⏰ Bell times</button>
            <button className="btn" onClick={() => window.print()} disabled={!days.length}>🖨 Print</button>
          </>
        }
      />
      <Alert kind="success">{notice}</Alert>
      <Alert>{bells.error ?? classes.error ?? teachers.error}</Alert>

      {bells.loading && !bells.data ? <Loading /> : days.length === 0 ? (
        <Card>
          <div className="tt-start">
            <div className="tt-start-icon" aria-hidden>⏰</div>
            <div>
              <h2>Start with your bell times</h2>
              <p className="muted">When does each period start and end? Set it once for the whole school. A shorter Friday or a Saturday half-day is fine.</p>
              <button className="btn btn-primary" onClick={() => setShowBells(true)}>Set bell times</button>
            </div>
          </div>
        </Card>
      ) : (
        <>
          <div className="seg no-print" role="radiogroup" aria-label="View">
            {(['class', 'teacher'] as const).map((v) => (
              <label key={v} className={view === v ? 'on' : ''}>
                <input type="radio" name="view" checked={view === v} onChange={() => setView(v)} />
                {v === 'class' ? 'By class' : 'By teacher'}
              </label>
            ))}
          </div>
          {view === 'class' ? (
            <ClassView days={days} classes={classes.data ?? []} teachers={(teachers.data ?? []).filter((t) => t.is_active)} onChanged={() => void classes.reload()} setNotice={setNotice} />
          ) : (
            <TeacherView days={days} teachers={teachers.data ?? []} />
          )}
        </>
      )}

      {showBells && bells.data && (
        <BellsModal
          days={days}
          onClose={() => setShowBells(false)}
          onSaved={async (next) => {
            bells.setData({ days: next });
            setShowBells(false);
            setNotice('Bell times saved.');
            await classes.reload();
          }}
        />
      )}
    </>
  );
}

// ------------------------------------------------------------ by class

function ClassView({ days, classes, teachers, onChanged, setNotice }: {
  days: Day[];
  classes: ClassRow[];
  teachers: Teacher[];
  onChanged: () => void;
  setNotice: (s: string | null) => void;
}) {
  const [classId, setClassId] = useState<string | null>(null);
  const current = classes.find((c) => c.id === classId) ?? classes[0];
  const week = useLoad(() => (current ? api.get<ClassWeek>(`/classes/${current.id}/timetable`) : Promise.resolve(null)), [current?.id, days]);
  const subjects = useLoad(() => api.get<string[]>('/timetable/subjects'), [week.data]);
  const [editing, setEditing] = useState<{ weekday: number; bell: Bell; slot?: Slot } | null>(null);
  const [copying, setCopying] = useState(false);
  const notify = useAction();
  const colorOf = useMemo(() => palette(week.data?.slots.map((x) => x.subject) ?? []), [week.data]);

  if (!classes.length) return <Card><Empty>No classes yet. Add them under Fee setup.</Empty></Card>;

  const tellParents = async () => {
    if (!current || !confirm(`Send "New timetable for ${current.name}" to every family in ${current.name}?`)) return;
    const r = await notify.run(() => api.post<{ sent: number }>(`/classes/${current.id}/timetable/notify`));
    if (r) setNotice(`${r.sent} ${r.sent === 1 ? 'parent was' : 'parents were'} told about the new timetable.`);
  };

  return (
    <div className="exams-layout tt-layout">
      <Card title="Classes" className="no-print">
        <ul className="pick-list">
          {classes.map((c) => {
            const done = c.periods > 0 && c.filled >= c.periods;
            return (
              <li key={c.id}>
                <button className={c.id === current?.id ? 'active' : ''} onClick={() => setClassId(c.id)}>
                  <strong>{c.name}</strong>
                  <span className="tt-progress" aria-hidden><span style={{ width: `${c.periods ? Math.min(100, (c.filled / c.periods) * 100) : 0}%` }} /></span>
                  <Badge tone={done ? 'good' : c.filled ? 'warn' : 'neutral'}>{done ? 'Complete' : `${c.filled} of ${c.periods} lessons`}</Badge>
                </button>
              </li>
            );
          })}
        </ul>
      </Card>

      <Card
        className="tt-card"
        title={<>{current?.name} <span className="muted tt-print-only">· Timetable</span></>}
        actions={
          <div className="actions no-print">
            <button className="btn btn-sm" onClick={() => setCopying(true)} disabled={!week.data}>Copy a day…</button>
            <button className="btn btn-sm" onClick={tellParents} disabled={notify.busy || !week.data?.slots.length}>Tell parents</button>
          </div>
        }
      >
        <Alert>{week.error ?? notify.error}</Alert>
        {week.loading && !week.data ? <Loading /> : week.data && (
          <>
            <p className="muted small no-print tt-hint">Click a period to set the subject, teacher and room. Teachers already busy in another class are shown as busy.</p>
            <Grid
              days={days}
              render={(weekday, bell) => {
                const slot = week.data!.slots.find((s) => s.weekday === weekday && s.position === bell.position);
                if (!slot) {
                  return (
                    <button className="tt-cell tt-empty" onClick={() => setEditing({ weekday, bell })} aria-label={`${DAYS[weekday]}, period ${bell.position}: add a lesson`}>
                      <span className="no-print">+ Add</span>
                    </button>
                  );
                }
                return (
                  <button className="tt-cell" style={colorOf(slot.subject)} onClick={() => setEditing({ weekday, bell, slot })}>
                    <strong>{slot.subject}</strong>
                    {slot.teacherName && <span>{slot.teacherName}</span>}
                    {slot.room && <span className="tt-room">{slot.room}</span>}
                  </button>
                );
              }}
            />
          </>
        )}
      </Card>

      {editing && week.data && current && (
        <LessonModal
          cls={current}
          weekday={editing.weekday}
          bell={editing.bell}
          slot={editing.slot}
          teachers={teachers}
          busy={week.data.busy}
          subjects={subjects.data ?? []}
          onClose={() => setEditing(null)}
          onSaved={async () => {
            setEditing(null);
            await week.reload();
            onChanged();
          }}
        />
      )}
      {copying && current && week.data && (
        <CopyDayModal
          cls={current}
          days={days}
          slots={week.data.slots}
          onClose={() => setCopying(false)}
          onCopied={async (msg) => {
            setCopying(false);
            setNotice(msg);
            await week.reload();
            onChanged();
          }}
        />
      )}
    </div>
  );
}

/** The week as a grid: periods down the side, days across the top. */
function Grid({ days, render }: { days: Day[]; render: (weekday: number, bell: Bell) => ReactNode }) {
  const rows = useMemo(() => rowsOf(days), [days]);
  return (
    <div className="table-scroll">
      <table className="tt-grid">
        <thead>
          <tr>
            <th className="tt-period-head">Period</th>
            {days.map((d) => <th key={d.weekday}><span className="tt-day-long">{DAYS[d.weekday]}</span><span className="tt-day-short">{SHORT[d.weekday]}</span></th>)}
          </tr>
        </thead>
        <tbody>
          {rows.map((r) => (
            <tr key={r.position} className={r.allBreak ? 'tt-break-row' : ''}>
              <th scope="row" className="tt-period">
                <strong>{r.allBreak ? r.label ?? 'Break' : lessonNumber(days, r.position)}</strong>
                <span>{r.time}</span>
              </th>
              {days.map((d) => {
                const bell = d.bells[r.position - 1];
                if (!bell) return <td key={d.weekday} className="tt-none"><span className="sr-only">No period</span></td>;
                const odd = span(bell) !== r.time;
                if (bell.isBreak) {
                  return <td key={d.weekday} className="tt-break">{bell.label ?? 'Break'}{odd && <small>{span(bell)}</small>}</td>;
                }
                return (
                  <td key={d.weekday}>
                    {render(d.weekday, bell)}
                    {odd && <small className="tt-odd-time">{span(bell)}</small>}
                  </td>
                );
              })}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

/** Lessons are numbered 1, 2, 3 ... skipping breaks, the way schools say "third period". */
function lessonNumber(days: Day[], position: number): string {
  const day = days.find((d) => d.bells[position - 1] && !d.bells[position - 1].isBreak);
  if (!day) return String(position);
  return String(day.bells.slice(0, position).filter((b) => !b.isBreak).length);
}

function LessonModal({ cls, weekday, bell, slot, teachers, busy, subjects, onClose, onSaved }: {
  cls: ClassRow;
  weekday: number;
  bell: Bell;
  slot?: Slot;
  teachers: Teacher[];
  busy: Busy[];
  subjects: string[];
  onClose: () => void;
  onSaved: () => void;
}) {
  const [subject, setSubject] = useState(slot?.subject ?? '');
  const [teacherId, setTeacherId] = useState(slot?.teacherId ?? '');
  const [room, setRoom] = useState(slot?.room ?? '');
  const { busy: saving, error, run } = useAction();
  const busyHere = new Map(busy.filter((b) => b.weekday === weekday && b.position === bell.position).map((b) => [b.teacherId, b.className]));
  const path = `/classes/${cls.id}/timetable/${weekday}/${bell.position}`;

  const save = async (e: FormEvent) => {
    e.preventDefault();
    const ok = await run(() => api.put(path, { subject: subject.trim(), teacherId: teacherId || null, room: room.trim() || null }));
    if (ok) onSaved();
  };
  const clear = async () => {
    const ok = await run(() => api.del(path).then(() => true));
    if (ok) onSaved();
  };

  return (
    <Modal title={`${cls.name} · ${DAYS[weekday]} · ${span(bell)}`} onClose={onClose}>
      <form className="form" onSubmit={save}>
        <Alert>{error}</Alert>
        <Field label="Subject">
          <input list="tt-subjects" value={subject} onChange={(e) => setSubject(e.target.value)} required maxLength={60} autoFocus placeholder="e.g. Mathematics" />
          <datalist id="tt-subjects">{subjects.map((s) => <option key={s} value={s} />)}</datalist>
        </Field>
        <Field label="Teacher" hint={busyHere.size ? 'Busy teachers are teaching another class at this time.' : undefined}>
          <select value={teacherId} onChange={(e) => setTeacherId(e.target.value)}>
            <option value="">— No teacher —</option>
            {teachers.map((t) => (
              <option key={t.id} value={t.id} disabled={busyHere.has(t.id)}>
                {t.full_name}{busyHere.has(t.id) ? ` — busy with ${busyHere.get(t.id)}` : ''}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Room" hint="Optional. Leave empty for the class's own room.">
          <input value={room} onChange={(e) => setRoom(e.target.value)} maxLength={40} placeholder="e.g. Science lab" />
        </Field>
        <div className="form-actions">
          {slot && <button type="button" className="btn btn-ghost text-bad" onClick={clear} disabled={saving}>Remove lesson</button>}
          <span className="spacer" />
          <button type="button" className="btn" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={saving || !subject.trim()}>{saving ? 'Saving…' : 'Save'}</button>
        </div>
      </form>
    </Modal>
  );
}

function CopyDayModal({ cls, days, slots, onClose, onCopied }: { cls: ClassRow; days: Day[]; slots: Slot[]; onClose: () => void; onCopied: (msg: string) => void }) {
  const withLessons = days.filter((d) => slots.some((s) => s.weekday === d.weekday));
  const [from, setFrom] = useState(withLessons[0]?.weekday ?? days[0].weekday);
  const [to, setTo] = useState<Set<number>>(new Set());
  const { busy, error, run } = useAction();
  const toggle = (d: number) => setTo((s) => {
    const n = new Set(s);
    if (n.has(d)) n.delete(d);
    else n.add(d);
    return n;
  });
  const submit = async (e: FormEvent) => {
    e.preventDefault();
    const r = await run(() => api.post<{ copied: number; skipped: number }>(`/classes/${cls.id}/timetable/copy-day`, { from, to: [...to] }));
    if (r) onCopied(`Copied ${r.copied} ${r.copied === 1 ? 'lesson' : 'lessons'} from ${DAYS[from]}.${r.skipped ? ` ${r.skipped} did not fit (shorter day or break).` : ''}`);
  };
  return (
    <Modal title={`Copy a day · ${cls.name}`} onClose={onClose}>
      <form className="form" onSubmit={submit}>
        <Alert>{error}</Alert>
        <p className="muted">A quick start: copy one day's lessons, then change what differs. Lessons already on the chosen days are replaced. A teacher who is busy in another class at that time is left out.</p>
        <Field label="Copy from">
          <select value={from} onChange={(e) => { setFrom(Number(e.target.value)); setTo(new Set()); }}>
            {days.map((d) => <option key={d.weekday} value={d.weekday}>{DAYS[d.weekday]}</option>)}
          </select>
        </Field>
        <div className="field">
          <span className="field-label">To</span>
          <div className="tt-days-pick">
            {days.filter((d) => d.weekday !== from).map((d) => (
              <label key={d.weekday} className="check"><input type="checkbox" checked={to.has(d.weekday)} onChange={() => toggle(d.weekday)} /> {DAYS[d.weekday]}</label>
            ))}
          </div>
        </div>
        <div className="form-actions">
          <span className="spacer" />
          <button type="button" className="btn" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={busy || to.size === 0}>{busy ? 'Copying…' : 'Copy'}</button>
        </div>
      </form>
    </Modal>
  );
}

// ------------------------------------------------------------ by teacher

function TeacherView({ days, teachers }: { days: Day[]; teachers: Teacher[] }) {
  const [teacherId, setTeacherId] = useState<string>('');
  const chosen = teachers.find((t) => t.id === teacherId) ?? teachers[0];
  const week = useLoad(() => (chosen ? api.get<{ slots: Slot[] }>(`/teacher/timetable?userId=${chosen.id}`) : Promise.resolve(null)), [chosen?.id]);
  const colorOf = useMemo(() => palette(week.data?.slots.map((x) => x.className!) ?? []), [week.data]);
  if (!teachers.length) return <Card><Empty>No teachers yet. Add them under Classes & teachers.</Empty></Card>;
  const lessons = week.data?.slots.length ?? 0;
  const perDay = days.map((d) => week.data?.slots.filter((s) => s.weekday === d.weekday).length ?? 0);
  return (
    <Card
      className="tt-card"
      title={<>{chosen?.full_name} <span className="muted tt-print-only">· Timetable</span></>}
      actions={
        <select className="no-print" value={chosen?.id} onChange={(e) => setTeacherId(e.target.value)} aria-label="Teacher">
          {teachers.map((t) => <option key={t.id} value={t.id}>{t.full_name}</option>)}
        </select>
      }
    >
      <Alert>{week.error}</Alert>
      {week.loading && !week.data ? <Loading /> : (
        <>
          <p className="muted tt-hint">
            {lessons === 0 ? 'No lessons yet. Choose this teacher when filling a class timetable.' : `${lessons} ${lessons === 1 ? 'lesson' : 'lessons'} a week, at most ${Math.max(...perDay)} in a day.`}
          </p>
          <Grid
            days={days}
            render={(weekday, bell) => {
              const slot = week.data?.slots.find((s) => s.weekday === weekday && s.position === bell.position);
              if (!slot) return <div className="tt-cell tt-free">Free</div>;
              return (
                <div className="tt-cell" style={colorOf(slot.className!)}>
                  <strong>{slot.className}</strong>
                  <span>{slot.subject}</span>
                  {slot.room && <span className="tt-room">{slot.room}</span>}
                </div>
              );
            }}
          />
        </>
      )}
    </Card>
  );
}

// ------------------------------------------------------------ bell times

interface EditBell {
  label: string;
  startsAt: string;
  endsAt: string;
  isBreak: boolean;
}

const addMinutes = (t: string, m: number) => {
  const [h, mm] = t.split(':').map(Number);
  const total = Math.min(23 * 60 + 59, h * 60 + mm + m);
  return `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}`;
};

/** A typical school day to start from: eight 40-minute periods with a break after the third. */
function typicalDay(): EditBell[] {
  const out: EditBell[] = [];
  let t = '08:00';
  for (let i = 0; i < 9; i++) {
    const isBreak = i === 3;
    const end = addMinutes(t, isBreak ? 30 : 40);
    out.push({ label: isBreak ? 'Break' : '', startsAt: t, endsAt: end, isBreak });
    t = end;
  }
  return out;
}

function BellsModal({ days, onClose, onSaved }: { days: Day[]; onClose: () => void; onSaved: (d: Day[]) => void }) {
  const [plan, setPlan] = useState<Record<number, EditBell[] | null>>(() => {
    const p: Record<number, EditBell[] | null> = {};
    for (let w = 1; w <= 7; w++) {
      const d = days.find((x) => x.weekday === w);
      p[w] = d ? d.bells.map((b) => ({ label: b.label ?? '', startsAt: b.startsAt, endsAt: b.endsAt, isBreak: b.isBreak })) : days.length === 0 && w <= 5 ? typicalDay() : null;
    }
    return p;
  });
  const [day, setDay] = useState(1);
  const { busy, error, run } = useAction();
  const bells = plan[day];
  const set = (next: EditBell[] | null) => setPlan((p) => ({ ...p, [day]: next }));
  const update = (i: number, patch: Partial<EditBell>) => set(bells!.map((b, j) => (j === i ? { ...b, ...patch } : b)));
  const add = (isBreak: boolean) => {
    const last = bells?.at(-1);
    const start = last?.endsAt ?? '08:00';
    set([...(bells ?? []), { label: isBreak ? 'Break' : '', startsAt: start, endsAt: addMinutes(start, isBreak ? 20 : 40), isBreak }]);
  };
  const removedDays = days.filter((d) => !plan[d.weekday]).map((d) => DAYS[d.weekday]);

  const save = async () => {
    const body = { days: Object.entries(plan).filter(([, b]) => b?.length).map(([w, b]) => ({ weekday: Number(w), bells: b!.map((x) => ({ ...x, label: x.label.trim() || null })) })) };
    const r = await run(() => api.put<{ days: Day[] }>('/timetable/bells', body));
    if (r) onSaved(r.days);
  };

  let lesson = 0;
  return (
    <Modal title="Bell times" onClose={onClose} wide>
      <Alert>{error}</Alert>
      <p className="muted">Set each school day's periods. Days that are off stay empty. Changing a time keeps every class's lessons in place.</p>
      <div className="tt-daytabs" role="tablist">
        {[1, 2, 3, 4, 5, 6, 7].map((w) => (
          <button key={w} role="tab" aria-selected={day === w} className={`tt-daytab ${day === w ? 'on' : ''} ${plan[w] ? '' : 'off'}`} onClick={() => setDay(w)}>
            {SHORT[w]}
            <small>{plan[w] ? `${plan[w]!.filter((b) => !b.isBreak).length} periods` : 'Off'}</small>
          </button>
        ))}
      </div>

      <div className="tt-bells-head">
        <label className="check"><input type="checkbox" checked={!!bells} onChange={(e) => set(e.target.checked ? plan[1] ?? typicalDay() : null)} /> {DAYS[day]} is a school day</label>
        <span className="spacer" />
        {bells && day !== 1 && plan[1] && <button className="btn btn-sm" onClick={() => set(plan[1]!.map((b) => ({ ...b })))}>Same as Monday</button>}
        {bells && <button className="btn btn-sm" onClick={() => setPlan((p) => Object.fromEntries(Object.entries(p).map(([w, b]) => [w, b && Number(w) !== day ? bells.map((x) => ({ ...x })) : b])))}>Use for all school days</button>}
      </div>

      {bells ? (
        <table className="table compact tt-bells">
          <thead><tr><th></th><th>Starts</th><th>Ends</th><th>Name</th><th>Break</th><th></th></tr></thead>
          <tbody>
            {bells.map((b, i) => {
              if (!b.isBreak) lesson++;
              return (
                <tr key={i} className={b.isBreak ? 'tt-bell-break' : ''}>
                  <td className="muted nowrap">{b.isBreak ? '—' : `Period ${lesson}`}</td>
                  <td><input type="time" value={b.startsAt} onChange={(e) => update(i, { startsAt: e.target.value })} aria-label="Starts" /></td>
                  <td><input type="time" value={b.endsAt} onChange={(e) => update(i, { endsAt: e.target.value })} aria-label="Ends" /></td>
                  <td><input value={b.label} onChange={(e) => update(i, { label: e.target.value })} placeholder={b.isBreak ? 'Break' : 'Optional, e.g. Assembly'} maxLength={40} aria-label="Name" /></td>
                  <td><input type="checkbox" checked={b.isBreak} onChange={(e) => update(i, { isBreak: e.target.checked })} aria-label="Break" /></td>
                  <td className="num"><button className="icon-btn" onClick={() => set(bells.filter((_, j) => j !== i))} aria-label="Remove" disabled={bells.length === 1}>×</button></td>
                </tr>
              );
            })}
          </tbody>
        </table>
      ) : (
        <Empty>No school on {DAYS[day]}.</Empty>
      )}
      {bells && (
        <div className="actions">
          <button className="btn btn-sm" onClick={() => add(false)} disabled={bells.length >= 20}>+ Period</button>
          <button className="btn btn-sm" onClick={() => add(true)} disabled={bells.length >= 20}>+ Break</button>
        </div>
      )}
      {removedDays.length > 0 && <Alert kind="info">{removedDays.join(', ')} will no longer be a school day. Lessons on {removedDays.length === 1 ? 'that day' : 'those days'} will be removed.</Alert>}
      <div className="form-actions">
        <span className="spacer" />
        <button className="btn" onClick={onClose}>Cancel</button>
        <button className="btn btn-primary" onClick={save} disabled={busy}>{busy ? 'Saving…' : 'Save bell times'}</button>
      </div>
    </Modal>
  );
}
