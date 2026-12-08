import { useEffect, useState } from 'react';
import { api } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { Alert, Badge, Card, Field, Loading, PageHeader } from '../components/ui';

interface Band {
  grade: string;
  min: number;
  label: string;
}
interface Grading {
  scale: Band[];
  passPercent: number;
  custom: boolean;
  boardScale: Band[];
  boardPassPercent: number;
}
interface Row {
  grade: string;
  min: string;
  label: string;
}

const toRows = (s: Band[]): Row[] => s.map((b) => ({ grade: b.grade, min: String(b.min), label: b.label }));

/** Same rules as the server, so the office sees problems while typing. */
function problem(rows: Row[], pass: string): string | null {
  if (rows.length < 2 || rows.length > 12) return 'Use between 2 and 12 grades.';
  if (rows.some((r) => !r.grade.trim() || !r.label.trim())) return 'Every grade needs a name and a description.';
  const names = rows.map((r) => r.grade.trim().toLowerCase());
  if (new Set(names).size !== names.length) return 'Each grade name can be used once.';
  const mins = rows.map((r) => Number(r.min));
  if (mins.some((m) => r(m))) return 'Lowest marks must be numbers from 0 to 100.';
  if (new Set(mins).size !== mins.length) return 'Two grades start at the same percentage.';
  if (!mins.includes(0)) return 'One grade must start at 0% so every score gets a grade.';
  const p = Number(pass);
  if (r(p)) return 'The pass mark must be a number from 0 to 100.';
  return null;
  function r(n: number) {
    return !Number.isFinite(n) || n < 0 || n > 100;
  }
}

/** The grading scale on every report card. Starts as the board scale; a school can set its own. */
export default function Grading() {
  const g = useLoad(() => api.get<Grading>('/settings/grading'));
  const [rows, setRows] = useState<Row[]>([]);
  const [pass, setPass] = useState('33');
  const [saved, setSaved] = useState<string | null>(null);
  const [test, setTest] = useState('72');
  const { busy, error, run } = useAction();

  useEffect(() => {
    if (g.data) {
      setRows(toRows(g.data.scale));
      setPass(String(g.data.passPercent));
    }
  }, [g.data]);

  if (g.loading && !g.data) return <Loading />;
  if (!g.data) return <Alert>{g.error}</Alert>;
  const board = g.data;

  const sorted = [...rows].map((r, i) => ({ ...r, i, n: Number(r.min) })).sort((a, b) => b.n - a.n);
  const issue = problem(rows, pass);
  const upper = (idx: number) => (idx === 0 ? 100 : sorted[idx - 1].n - (Number.isInteger(sorted[idx - 1].n) ? 1 : 0.1));
  const t = Number(test);
  const testBand = Number.isFinite(t) ? sorted.find((b) => t >= b.n) : undefined;
  const dirty = JSON.stringify({ rows, pass }) !== JSON.stringify({ rows: toRows(board.scale), pass: String(board.passPercent) });

  const update = (i: number, k: keyof Row, v: string) => setRows(rows.map((r, j) => (j === i ? { ...r, [k]: v } : r)));
  const save = (useBoard = false) =>
    void run(async () => {
      const body = useBoard
        ? { scale: null, passPercent: board.boardPassPercent }
        : { scale: rows.map((r) => ({ grade: r.grade.trim(), min: Number(r.min), label: r.label.trim() })), passPercent: Number(pass) };
      await api.put('/settings/grading', body);
      setSaved(useBoard ? 'Back to the board scale.' : 'Grading scale saved. Every report card now uses it, including published ones.');
      await g.reload();
    });

  return (
    <>
      <PageHeader
        title="Grading scale"
        subtitle="Grades and the pass mark on every report card. Pakistani board grading (A1 from 80%, pass from 33%) is used until you set your own."
        actions={board.custom ? <Badge tone="info">Your own scale</Badge> : <Badge>Board scale</Badge>}
      />
      <Alert kind="success">{saved}</Alert>
      <div className="grid-2 align-start">
        <Card title="Grades">
          <Alert>{error}</Alert>
          <table className="table compact grading-table">
            <thead><tr><th>Grade</th><th>From (%)</th><th>Range</th><th>Description</th><th></th></tr></thead>
            <tbody>
              {sorted.map((r, idx) => (
                <tr key={r.i}>
                  <td><input aria-label="Grade name" value={r.grade} maxLength={4} onChange={(e) => update(r.i, 'grade', e.target.value)} className="w-grade" /></td>
                  <td><input aria-label="Lowest percentage" inputMode="decimal" value={r.min} onChange={(e) => update(r.i, 'min', e.target.value)} className="w-num" /></td>
                  <td className="muted nowrap">{Number.isFinite(r.n) ? `${r.n}–${upper(idx)}%` : '—'}</td>
                  <td><input aria-label="Description" value={r.label} maxLength={30} onChange={(e) => update(r.i, 'label', e.target.value)} /></td>
                  <td><button className="btn btn-ghost btn-sm" aria-label={`Remove grade ${r.grade}`} disabled={rows.length <= 2} onClick={() => setRows(rows.filter((_, j) => j !== r.i))}>×</button></td>
                </tr>
              ))}
            </tbody>
          </table>
          <div className="toolbar" style={{ marginTop: 10 }}>
            <button className="btn btn-sm" disabled={rows.length >= 12} onClick={() => setRows([...rows, { grade: '', min: '', label: '' }])}>+ Add grade</button>
          </div>
          <Field label="Pass mark per subject (%)" hint="Below this a subject shows as failed, and the report card says “Retake”.">
            <input inputMode="decimal" value={pass} onChange={(e) => setPass(e.target.value)} className="w-num" />
          </Field>
          {issue && dirty && <Alert kind="info">{issue}</Alert>}
          <div className="form-actions">
            {board.custom && <button className="btn btn-ghost" disabled={busy} onClick={() => save(true)}>Use the board scale</button>}
            <button className="btn" disabled={!dirty} onClick={() => { setRows(toRows(board.scale)); setPass(String(board.passPercent)); }}>Undo changes</button>
            <button className="btn btn-primary" disabled={busy || !dirty || !!issue} onClick={() => save()}>Save scale</button>
          </div>
        </Card>
        <Card title="Try it">
          <Field label="A score (%)">
            <input inputMode="decimal" value={test} onChange={(e) => setTest(e.target.value)} className="w-num" />
          </Field>
          <div className="grade-preview">
            <strong>{testBand?.grade || '—'}</strong>
            <span>{testBand?.label}</span>
            {Number.isFinite(t) && Number.isFinite(Number(pass)) && (
              <Badge tone={t >= Number(pass) ? 'good' : 'bad'}>{t >= Number(pass) ? 'Pass' : 'Below the pass mark'}</Badge>
            )}
          </div>
          <p className="muted small">
            Changing the scale changes every report card, including ones already published, because grades are worked out from the marks each time.
          </p>
          <h4>Board scale for reference</h4>
          <p className="small">
            {board.boardScale.map((b) => `${b.grade} ${b.min}%+`).join(' · ')} · pass {board.boardPassPercent}%
          </p>
        </Card>
      </div>
    </>
  );
}
