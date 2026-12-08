import { useState, type FormEvent } from 'react';
import { api } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { dateLabel } from '../lib/format';
import { Alert, Badge, Card, Empty, Field, Loading, PageHeader } from '../components/ui';

interface Notice {
  id: string;
  class_id: string | null;
  class_name: string | null;
  title: string;
  body: string;
  pinned: boolean;
  created_at: string;
  author: string | null;
}
interface ClassRow {
  id: string;
  name: string;
}

/** Notices to parents: the whole school or one class. Every family it reaches gets an alert. */
export default function NoticeBoard() {
  const notices = useLoad(() => api.get<Notice[]>('/notices'));
  const classes = useLoad(() => api.get<ClassRow[]>('/classes'));
  const [form, setForm] = useState({ title: '', body: '', classId: '', pinned: false });
  const [sent, setSent] = useState<string | null>(null);
  const { busy, error, run } = useAction();
  const set = (k: 'title' | 'body' | 'classId') => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value });

  const submit = (e: FormEvent) => {
    e.preventDefault();
    const to = form.classId ? classes.data?.find((c) => c.id === form.classId)?.name ?? 'the class' : 'every family';
    if (!window.confirm(`Send “${form.title}” to ${form.classId ? `${to} families` : to}? They get an alert straight away.`)) return;
    void run(async () => {
      await api.post('/notices', { title: form.title, body: form.body, classId: form.classId || undefined, pinned: form.pinned });
      setSent(`Sent to ${form.classId ? `${to} families` : 'every family'}.`);
      setForm({ title: '', body: '', classId: form.classId, pinned: false });
      await notices.reload();
    });
  };
  const pin = (n: Notice) =>
    void run(async () => {
      await api.patch(`/notices/${n.id}`, { pinned: !n.pinned });
      await notices.reload();
    });
  const remove = (n: Notice) => {
    if (!window.confirm(`Take “${n.title}” off the notice board? Alerts already sent stay with parents.`)) return;
    void run(async () => {
      await api.del(`/notices/${n.id}`);
      await notices.reload();
    });
  };

  return (
    <>
      <PageHeader title="Notice board" subtitle="Notices appear on the parents' notice board and every family it reaches gets an alert. Pinned notices stay at the top." />
      <div className="grid-2 align-start">
        <Card title="Notices">
          <Alert>{notices.error}</Alert>
          {notices.loading && !notices.data ? <Loading /> : notices.data?.length === 0 ? <Empty>No notices yet.</Empty> : (
            <ul className="notice-list">
              {notices.data?.map((n) => (
                <li key={n.id} className={n.pinned ? 'pinned' : ''}>
                  <div className="notice-top">
                    <strong>{n.title}</strong>
                    {n.pinned && <Badge tone="warn">Pinned</Badge>}
                    <Badge tone={n.class_id ? 'info' : 'neutral'}>{n.class_name ?? 'Whole school'}</Badge>
                  </div>
                  <p>{n.body}</p>
                  <div className="notice-foot">
                    <span className="muted small">{dateLabel(n.created_at)}{n.author ? ` · ${n.author}` : ''}</span>
                    <span>
                      <button className="btn btn-ghost btn-sm" onClick={() => pin(n)}>{n.pinned ? 'Unpin' : 'Pin to top'}</button>
                      <button className="btn btn-ghost btn-sm" onClick={() => remove(n)}>Remove</button>
                    </span>
                  </div>
                </li>
              ))}
            </ul>
          )}
        </Card>
        <Card title="New notice">
          <form className="form" onSubmit={submit}>
            <Alert>{error}</Alert>
            <Alert kind="success">{sent}</Alert>
            <Field label="Send to">
              <select value={form.classId} onChange={set('classId')}>
                <option value="">Every family (whole school)</option>
                {classes.data?.map((c) => <option key={c.id} value={c.id}>{c.name} families</option>)}
              </select>
            </Field>
            <Field label="Title"><input value={form.title} onChange={set('title')} maxLength={200} placeholder="e.g. Winter uniform from Monday" required /></Field>
            <Field label="Message" hint={`${form.body.length} / 5000`}>
              <textarea rows={6} value={form.body} onChange={set('body')} maxLength={5000} required />
            </Field>
            <label className="check">
              <input type="checkbox" checked={form.pinned} onChange={(e) => setForm({ ...form, pinned: e.target.checked })} /> Pin to the top of the board
            </label>
            <div className="form-actions"><button className="btn btn-primary" disabled={busy}>Send notice</button></div>
          </form>
        </Card>
      </div>
    </>
  );
}
