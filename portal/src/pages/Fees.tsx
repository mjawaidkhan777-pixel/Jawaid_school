import { useState, type FormEvent } from 'react';
import { api, session } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { money, toMinor } from '../lib/format';
import type { FeeStructure, FeeType, SchoolClass } from '../lib/types';
import { Alert, Card, Empty, Field, Loading, PageHeader } from '../components/ui';

export default function Fees() {
  const classes = useLoad(() => api.get<SchoolClass[]>('/classes'));
  const types = useLoad(() => api.get<FeeType[]>('/fee-types'));
  const structures = useLoad(() => api.get<FeeStructure[]>('/fee-structures'));
  const isAdmin = session.user?.role === 'admin';
  const { error, run } = useAction();
  const [savedCell, setSavedCell] = useState<string | null>(null);

  if ((classes.loading && !classes.data) || (types.loading && !types.data)) return <Loading />;

  const amountFor = (classId: string, feeTypeId: string) =>
    structures.data?.find((s) => s.class_id === classId && s.fee_type_id === feeTypeId)?.amount_minor;

  const saveAmount = (classId: string, feeTypeId: string, value: string) => {
    const key = `${classId}:${feeTypeId}`;
    if (value.trim() === '' || toMinorSafe(value) === amountFor(classId, feeTypeId)) return;
    void run(async () => {
      await api.put('/fee-structures', { classId, feeTypeId, amountMinor: toMinor(value) });
      await structures.reload();
      setSavedCell(key);
      setTimeout(() => setSavedCell((k) => (k === key ? null : k)), 1500);
    });
  };

  const toggleSibling = (t: FeeType) =>
    void run(async () => {
      await api.patch(`/fee-types/${t.id}`, { siblingDiscountApplies: !t.sibling_discount_applies });
      await types.reload();
    });

  return (
    <>
      <PageHeader title="Fee setup" subtitle="Monthly fees per class. Tick which fee types get the sibling discount." />
      <Alert>{error ?? classes.error ?? types.error}</Alert>

      <Card title="Monthly fees by class">
        {!classes.data?.length || !types.data?.length ? (
          <Empty>Add at least one class and one fee type below.</Empty>
        ) : (
          <div className="table-scroll">
            <table className="table fee-grid">
              <thead>
                <tr>
                  <th>Class</th>
                  {types.data.map((t) => <th key={t.id} className="num">{t.name}</th>)}
                  <th className="num">Total</th>
                </tr>
              </thead>
              <tbody>
                {classes.data.map((c) => (
                  <tr key={c.id}>
                    <td>{c.name}</td>
                    {types.data!.map((t) => {
                      const amt = amountFor(c.id, t.id);
                      const key = `${c.id}:${t.id}`;
                      return (
                        <td key={t.id} className="num">
                          {isAdmin ? (
                            <input
                              className={`amount-input ${savedCell === key ? 'saved-flash' : ''}`}
                              defaultValue={amt === undefined ? '' : String(amt / 100)}
                              key={`${key}:${amt}`}
                              placeholder="—"
                              inputMode="decimal"
                              aria-label={`${t.name} for ${c.name} (Rs)`}
                              onBlur={(e) => saveAmount(c.id, t.id, e.target.value)}
                              onKeyDown={(e) => e.key === 'Enter' && (e.target as HTMLInputElement).blur()}
                            />
                          ) : money(amt)}
                        </td>
                      );
                    })}
                    <td className="num"><strong>{money(types.data!.reduce((s, t) => s + (amountFor(c.id, t.id) ?? 0), 0))}</strong></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
        {isAdmin && <p className="muted small">Type an amount in rupees and press Enter. Changes apply to vouchers generated after saving.</p>}
      </Card>

      <div className="grid-2 align-start">
        <Card title="Fee types">
          <table className="table compact">
            <thead><tr><th>Code</th><th>Name</th><th>Sibling discount</th></tr></thead>
            <tbody>
              {types.data?.map((t) => (
                <tr key={t.id}>
                  <td className="mono">{t.code}</td>
                  <td>{t.name}</td>
                  <td>
                    <label className="switch">
                      <input type="checkbox" checked={t.sibling_discount_applies} disabled={!isAdmin} onChange={() => toggleSibling(t)} />
                      <span>{t.sibling_discount_applies ? 'Applies' : 'No'}</span>
                    </label>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
          {isAdmin && <NewFeeType onDone={types.reload} />}
        </Card>

        <Card title="Classes">
          <table className="table compact">
            <thead><tr><th>Class</th><th className="num">Level</th></tr></thead>
            <tbody>{classes.data?.map((c) => <tr key={c.id}><td>{c.name}</td><td className="num">{c.level}</td></tr>)}</tbody>
          </table>
          {isAdmin && <NewClass onDone={classes.reload} />}
        </Card>
      </div>
    </>
  );
}

function toMinorSafe(v: string): number | undefined {
  try { return toMinor(v); } catch { return undefined; }
}

function NewFeeType({ onDone }: { onDone: () => Promise<void> }) {
  const [code, setCode] = useState('');
  const [name, setName] = useState('');
  const [sibling, setSibling] = useState(false);
  const { busy, error, run } = useAction();
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      await api.post('/fee-types', { code: code.toUpperCase(), name, siblingDiscountApplies: sibling });
      setCode(''); setName(''); setSibling(false);
      await onDone();
    });
  };
  return (
    <form className="inline-form" onSubmit={submit}>
      <Alert>{error}</Alert>
      <Field label="Code"><input value={code} onChange={(e) => setCode(e.target.value)} placeholder="LAB" required /></Field>
      <Field label="Name"><input value={name} onChange={(e) => setName(e.target.value)} placeholder="Lab fee" required /></Field>
      <label className="switch"><input type="checkbox" checked={sibling} onChange={(e) => setSibling(e.target.checked)} /><span>Sibling discount</span></label>
      <button className="btn" disabled={busy}>Add fee type</button>
    </form>
  );
}

function NewClass({ onDone }: { onDone: () => Promise<void> }) {
  const [name, setName] = useState('');
  const [level, setLevel] = useState('');
  const { busy, error, run } = useAction();
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      await api.post('/classes', { name, level: Number(level) });
      setName(''); setLevel('');
      await onDone();
    });
  };
  return (
    <form className="inline-form" onSubmit={submit}>
      <Alert>{error}</Alert>
      <Field label="Name"><input value={name} onChange={(e) => setName(e.target.value)} placeholder="Grade 7" required /></Field>
      <Field label="Level"><input type="number" value={level} onChange={(e) => setLevel(e.target.value)} placeholder="7" required /></Field>
      <button className="btn" disabled={busy}>Add class</button>
    </form>
  );
}
