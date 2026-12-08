import { useEffect, useState, type FormEvent } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { dateLabel } from '../lib/format';
import { Alert, Badge, Card, Empty, Field, Loading, Modal, PageHeader } from '../components/ui';

interface ExamRow {
  id: string;
  name: string;
  starts_on: string;
  ends_on: string;
  published_at: string | null;
  papers: number;
  marks_entered: number;
}

interface ClassProgress {
  id: string;
  name: string;
  students: number;
  papers: number;
  marks_entered: number;
  marks_expected: number;
  remarks: number;
  complete: boolean;
}

interface Progress {
  exam: { id: string; name: string; startsOn: string; endsOn: string; published: boolean; publishedAt: string | null };
  classes: ClassProgress[];
}

/** Exams: create them, watch teachers' marking class by class, publish results to parents, print report cards. */
export default function Exams() {
  const exams = useLoad(() => api.get<ExamRow[]>('/exams'));
  const [selected, setSelected] = useState<string | null>(null);
  const [creating, setCreating] = useState(false);
  const [confirm, setConfirm] = useState<'publish' | 'unpublish' | 'delete' | null>(null);
  const [notice, setNotice] = useState<string | null>(null);
  const action = useAction();

  useEffect(() => {
    if (!selected && exams.data?.length) setSelected(exams.data[0].id);
  }, [exams.data, selected]);

  const progress = useLoad(() => (selected ? api.get<Progress>(`/exams/${selected}/progress`) : Promise.resolve(null)), [selected]);
  const p = progress.data;
  const withPapers = p?.classes.filter((c) => c.papers > 0) ?? [];
  const totals = withPapers.reduce((t, c) => ({ entered: t.entered + c.marks_entered, expected: t.expected + c.marks_expected }), { entered: 0, expected: 0 });
  const unfinished = withPapers.filter((c) => !c.complete);

  const doConfirmed = () =>
    void action.run(async () => {
      if (!p) return;
      if (confirm === 'publish') {
        const r = await api.post<{ parentsNotified: number }>(`/exams/${p.exam.id}/publish`);
        setNotice(`${p.exam.name} results are published. ${r.parentsNotified} parent alert${r.parentsNotified === 1 ? '' : 's'} sent.`);
      } else if (confirm === 'unpublish') {
        await api.post(`/exams/${p.exam.id}/unpublish`);
        setNotice(`${p.exam.name} is hidden from parents again. Teachers can correct marks now.`);
      } else if (confirm === 'delete') {
        await api.del(`/exams/${p.exam.id}`);
        setSelected(null);
        setNotice(`${p.exam.name} was deleted.`);
      }
      setConfirm(null);
      await Promise.all([exams.reload(), progress.reload()]);
    });

  return (
    <>
      <PageHeader
        title="Exams & results"
        subtitle="Add an exam, let teachers enter marks in the Staff app, then publish. Parents see the report card in their app straight away."
        actions={<button className="btn btn-primary" onClick={() => setCreating(true)}>+ New exam</button>}
      />
      <Alert kind="success">{notice}</Alert>
      <Alert>{exams.error}</Alert>
      <div className="exams-layout">
        <Card title="Exams">
          {exams.loading && !exams.data ? <Loading /> : exams.data?.length === 0 ? (
            <Empty>No exams yet. Click “New exam” to add the first one.</Empty>
          ) : (
            <ul className="pick-list">
              {exams.data?.map((e) => (
                <li key={e.id}>
                  <button className={selected === e.id ? 'active' : ''} onClick={() => { setSelected(e.id); setNotice(null); }}>
                    <span className="pick-title">{e.name}</span>
                    <span className="pick-sub">{dateLabel(e.starts_on)} – {dateLabel(e.ends_on)}</span>
                    {e.published_at ? <Badge tone="good">Published</Badge> : e.marks_entered > 0 ? <Badge tone="info">Marking</Badge> : <Badge>Not started</Badge>}
                  </button>
                </li>
              ))}
            </ul>
          )}
        </Card>

        <div>
          {!selected ? null : progress.loading && !p ? <Loading /> : progress.error ? <Alert>{progress.error}</Alert> : p && (
            <Card
              title={
                <span>
                  {p.exam.name} {p.exam.published ? <Badge tone="good">Published {dateLabel(p.exam.publishedAt)}</Badge> : <Badge tone="warn">Not published</Badge>}
                </span>
              }
              actions={
                p.exam.published ? (
                  <button className="btn" onClick={() => setConfirm('unpublish')}>Unpublish to correct</button>
                ) : (
                  <>
                    {totals.entered === 0 && <button className="btn btn-ghost" onClick={() => setConfirm('delete')}>Delete</button>}
                    <button className="btn btn-primary" disabled={totals.entered === 0} onClick={() => setConfirm('publish')}>Publish results</button>
                  </>
                )
              }
            >
              <p className="muted">
                {dateLabel(p.exam.startsOn)} – {dateLabel(p.exam.endsOn)} ·{' '}
                {totals.expected === 0 ? 'No subjects added yet.' : `${totals.entered} of ${totals.expected} marks entered (${Math.round((totals.entered / totals.expected) * 100)}%).`}
              </p>
              <table className="table">
                <thead>
                  <tr><th>Class</th><th className="num">Students</th><th className="num">Subjects</th><th style={{ width: '32%' }}>Marks entered</th><th className="num">Remarks</th><th></th><th></th></tr>
                </thead>
                <tbody>
                  {p.classes.map((c) => {
                    const pct = c.marks_expected ? Math.round((c.marks_entered / c.marks_expected) * 100) : 0;
                    return (
                      <tr key={c.id}>
                        <td><strong>{c.name}</strong></td>
                        <td className="num">{c.students}</td>
                        <td className="num">{c.papers || '—'}</td>
                        <td>
                          {c.papers === 0 ? <span className="muted">Teacher has not added subjects</span> : (
                            <div className="meter-row">
                              <div className="meter"><span style={{ width: `${pct}%` }} className={c.complete ? 'done' : ''} /></div>
                              <span className="num">{c.marks_entered}/{c.marks_expected}</span>
                            </div>
                          )}
                        </td>
                        <td className="num">{c.papers ? `${c.remarks}/${c.students}` : '—'}</td>
                        <td>{c.papers === 0 ? <Badge>Not started</Badge> : c.complete ? <Badge tone="good">Complete</Badge> : <Badge tone="info">In progress</Badge>}</td>
                        <td className="num">
                          {c.marks_entered > 0 && <Link className="btn btn-sm" to={`/exams/${p.exam.id}/classes/${c.id}/report-cards`}>Report cards</Link>}
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </Card>
          )}
        </div>
      </div>

      {creating && <NewExam onClose={() => setCreating(false)} onCreated={async (id) => { setCreating(false); await exams.reload(); setSelected(id); }} />}

      {confirm && p && (
        <Modal
          title={confirm === 'publish' ? `Publish ${p.exam.name} results?` : confirm === 'unpublish' ? `Unpublish ${p.exam.name}?` : `Delete ${p.exam.name}?`}
          onClose={() => setConfirm(null)}
        >
          <Alert>{action.error}</Alert>
          {confirm === 'publish' && (
            <>
              <p>Parents will see their child’s report card in the app and get an alert. Teachers can no longer change marks unless you unpublish.</p>
              {unfinished.length > 0 && (
                <Alert kind="info">
                  Marking is not finished in {unfinished.map((c) => c.name).join(', ')}. Missing marks show as “Not marked” and those students get no class position.
                </Alert>
              )}
            </>
          )}
          {confirm === 'unpublish' && <p>Parents will no longer see these report cards until you publish again. Teachers can then correct marks.</p>}
          {confirm === 'delete' && <p>This removes the exam and its subjects. No marks have been entered.</p>}
          <div className="form-actions">
            <button className="btn btn-ghost" onClick={() => setConfirm(null)}>Cancel</button>
            <button className={`btn ${confirm === 'delete' ? 'btn-danger' : 'btn-primary'}`} disabled={action.busy} onClick={doConfirmed}>
              {confirm === 'publish' ? 'Publish and tell parents' : confirm === 'unpublish' ? 'Unpublish' : 'Delete exam'}
            </button>
          </div>
        </Modal>
      )}
    </>
  );
}

function NewExam({ onClose, onCreated }: { onClose: () => void; onCreated: (id: string) => void }) {
  const [form, setForm] = useState({ name: '', startsOn: '', endsOn: '' });
  const { busy, error, run } = useAction();
  const set = (k: keyof typeof form) => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value });
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      const r = await api.post<{ id: string }>('/exams', { ...form, endsOn: form.endsOn || form.startsOn });
      onCreated(r.id);
    });
  };
  return (
    <Modal title="New exam" onClose={onClose}>
      <form className="form" onSubmit={submit}>
        <Alert>{error}</Alert>
        <Field label="Name" hint="e.g. First term, Mid-term, December test">
          <input value={form.name} onChange={set('name')} list="exam-names" required autoFocus />
          <datalist id="exam-names">{['First term', 'Mid-term', 'Final term', 'Monthly test'].map((n) => <option key={n} value={n} />)}</datalist>
        </Field>
        <div className="grid-2">
          <Field label="First paper"><input type="date" value={form.startsOn} onChange={set('startsOn')} required /></Field>
          <Field label="Last paper"><input type="date" value={form.endsOn} min={form.startsOn} onChange={set('endsOn')} /></Field>
        </div>
        <p className="muted">Teachers then add their subjects and enter marks in the Staff app.</p>
        <div className="form-actions">
          <button type="button" className="btn btn-ghost" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={busy}>Create exam</button>
        </div>
      </form>
    </Modal>
  );
}
