import { useState, type FormEvent } from 'react';
import { api } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { dateLabel } from '../lib/format';
import { Alert, Badge, Card, Empty, Field, Loading, PageHeader } from '../components/ui';

interface SchoolEvent {
  id: string;
  title: string;
  kind: 'holiday' | 'exam' | 'event' | 'meeting';
  starts_on: string;
  ends_on: string;
  details: string | null;
}

const KINDS: { value: SchoolEvent['kind']; label: string; tone: 'good' | 'bad' | 'info' | 'warn' }[] = [
  { value: 'holiday', label: 'Holiday', tone: 'good' },
  { value: 'exam', label: 'Exams', tone: 'bad' },
  { value: 'meeting', label: 'Meeting', tone: 'info' },
  { value: 'event', label: 'Event', tone: 'warn' },
];

const monthOf = (d: string) => new Date(`${d}T00:00:00Z`).toLocaleDateString('en-GB', { month: 'long', year: 'numeric', timeZone: 'UTC' });
const days = (a: string, b: string) => Math.round((Date.parse(b) - Date.parse(a)) / 86_400_000) + 1;

/** The school calendar parents see in their app. Holidays also show on the class register. */
export default function SchoolCalendar() {
  const events = useLoad(() => api.get<SchoolEvent[]>('/calendar'));
  const [form, setForm] = useState({ title: '', kind: 'holiday' as SchoolEvent['kind'], startsOn: '', endsOn: '', details: '' });
  const { busy, error, run } = useAction();
  const set = (k: keyof typeof form) => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value });

  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      await api.post('/calendar', {
        title: form.title,
        kind: form.kind,
        startsOn: form.startsOn,
        endsOn: form.endsOn || undefined,
        details: form.details || undefined,
      });
      setForm({ title: '', kind: form.kind, startsOn: '', endsOn: '', details: '' });
      await events.reload();
    });
  };
  const remove = (ev: SchoolEvent) => {
    if (!window.confirm(`Remove “${ev.title}” from the calendar?`)) return;
    void run(async () => {
      await api.del(`/calendar/${ev.id}`);
      await events.reload();
    });
  };

  // Group by month for easy reading.
  const groups: { month: string; items: SchoolEvent[] }[] = [];
  for (const ev of events.data ?? []) {
    const m = monthOf(ev.starts_on);
    if (groups[groups.length - 1]?.month !== m) groups.push({ month: m, items: [] });
    groups[groups.length - 1].items.push(ev);
  }

  return (
    <>
      <PageHeader title="School calendar" subtitle="Holidays, exams, meetings and events. Parents see these in their app; holidays are also shown on the class register." />
      <div className="grid-2 align-start">
        <Card title="Coming up">
          <Alert>{events.error}</Alert>
          {events.loading && !events.data ? <Loading /> : groups.length === 0 ? <Empty>Nothing on the calendar yet.</Empty> : groups.map((g) => (
            <div key={g.month} className="cal-month">
              <h4>{g.month}</h4>
              <ul className="cal-list">
                {g.items.map((ev) => {
                  const k = KINDS.find((x) => x.value === ev.kind)!;
                  const n = days(ev.starts_on, ev.ends_on);
                  return (
                    <li key={ev.id}>
                      <div className="cal-date">
                        <strong>{new Date(`${ev.starts_on}T00:00:00Z`).getUTCDate()}</strong>
                        <span>{new Date(`${ev.starts_on}T00:00:00Z`).toLocaleDateString('en-GB', { weekday: 'short', timeZone: 'UTC' })}</span>
                      </div>
                      <div className="cal-body">
                        <div><strong>{ev.title}</strong> <Badge tone={k.tone}>{k.label}</Badge></div>
                        <div className="muted small">
                          {n > 1 ? `${dateLabel(ev.starts_on)} – ${dateLabel(ev.ends_on)} · ${n} days` : dateLabel(ev.starts_on)}
                          {ev.details ? ` · ${ev.details}` : ''}
                        </div>
                      </div>
                      <button className="btn btn-ghost btn-sm" onClick={() => remove(ev)} aria-label={`Remove ${ev.title}`}>Remove</button>
                    </li>
                  );
                })}
              </ul>
            </div>
          ))}
        </Card>
        <Card title="Add to the calendar">
          <form className="form" onSubmit={submit}>
            <Alert>{error}</Alert>
            <Field label="What">
              <input value={form.title} onChange={set('title')} placeholder="e.g. Winter vacation, Parent-teacher meeting" required />
            </Field>
            <div className="seg" role="radiogroup" aria-label="Kind">
              {KINDS.map((k) => (
                <label key={k.value} className={form.kind === k.value ? 'on' : ''}>
                  <input type="radio" name="kind" value={k.value} checked={form.kind === k.value} onChange={set('kind')} /> {k.label}
                </label>
              ))}
            </div>
            <div className="grid-2">
              <Field label="From"><input type="date" value={form.startsOn} onChange={set('startsOn')} required /></Field>
              <Field label="To" hint="Leave empty for one day"><input type="date" value={form.endsOn} min={form.startsOn} onChange={set('endsOn')} /></Field>
            </div>
            <Field label="Details for parents (optional)"><textarea rows={3} value={form.details} onChange={set('details')} placeholder="e.g. 9:00 to 12:00 in the classrooms" /></Field>
            <div className="form-actions"><button className="btn btn-primary" disabled={busy}>Add</button></div>
          </form>
        </Card>
      </div>
    </>
  );
}
