import { useEffect, useState, type FormEvent } from 'react';
import { api, session } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { firstOfMonth, money, monthLabel, ordinal } from '../lib/format';
import type { FeeType, SiblingPolicy } from '../lib/types';
import { Alert, Badge, Card, Field, Loading, PageHeader } from '../components/ui';

interface PolicyResponse { current: SiblingPolicy; history: SiblingPolicy[] }

const EXAMPLE_FEE = 1_000_000; // Rs 10,000 tuition per child

export default function SiblingDiscount() {
  const { data, error, loading, reload } = useLoad(() => api.get<PolicyResponse>('/settings/sibling-discount'));
  const feeTypes = useLoad(() => api.get<FeeType[]>('/fee-types'));
  const isAdmin = session.user?.role === 'admin';
  const [form, setForm] = useState<SiblingPolicy | null>(null);
  const [perPosition, setPerPosition] = useState(false);
  const [effectiveFrom, setEffectiveFrom] = useState(firstOfMonth(1));
  const [reason, setReason] = useState('');
  const [saved, setSaved] = useState<string | null>(null);
  const { busy, error: saveError, run } = useAction();

  useEffect(() => {
    if (data && !form) {
      setForm(data.current);
      setPerPosition(data.current.positionValues.length > 0);
    }
  }, [data, form]);

  if (loading && !data) return <Loading />;
  if (error || !data || !form) return <Alert>{error}</Alert>;

  const isPercent = form.valueType === 'percent';
  const unit = isPercent ? '%' : 'Rs';
  // Fixed amounts are stored in paisa; the form shows rupees.
  const show = (v: number) => (isPercent ? v : v / 100);
  const store = (v: number) => (isPercent ? v : Math.round(v * 100));
  const update = (patch: Partial<SiblingPolicy>) => setForm({ ...form, ...patch });

  const valueFor = (position: number) => {
    if (position === 1 || !form.enabled) return 0;
    if (perPosition && form.positionValues.length) return form.positionValues[Math.min(position - 2, form.positionValues.length - 1)];
    return form.defaultValue;
  };
  const exampleDiscount = (position: number) => {
    const v = valueFor(position);
    return isPercent ? Math.round((EXAMPLE_FEE * Math.min(v, 100)) / 100 / form.roundingUnitMinor) * form.roundingUnitMinor : Math.min(v, EXAMPLE_FEE);
  };

  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      const res = await api.put<SiblingPolicy>('/settings/sibling-discount', {
        ...form, positionValues: perPosition ? form.positionValues : [], effectiveFrom, reason: reason || undefined,
      });
      setSaved(`Saved. The new rule applies to vouchers from ${monthLabel(res.effectiveFrom!)} onwards.`);
      setReason('');
      await reload();
    });
  };

  const applies = feeTypes.data?.filter((f) => f.sibling_discount_applies) ?? [];
  const thisMonth = firstOfMonth();

  return (
    <>
      <PageHeader title="Sibling discount" subtitle="One child pays the full fee; younger siblings get a discount. Changes apply from the month you choose and never alter vouchers already issued." />
      <Alert kind="success">{saved}</Alert>
      <Alert>{saveError}</Alert>

      <div className="grid-2 align-start">
        <Card title="Rule">
          <form className="form" onSubmit={submit}>
            <fieldset disabled={!isAdmin} className="bare">
              <label className="switch">
                <input type="checkbox" checked={form.enabled} onChange={(e) => update({ enabled: e.target.checked })} />
                <span>Sibling discount is {form.enabled ? 'on' : 'off'}</span>
              </label>

              <Field label="Who pays the full fee">
                <select value={form.fullFeeRule} onChange={(e) => update({ fullFeeRule: e.target.value as SiblingPolicy['fullFeeRule'] })}>
                  <option value="eldest_by_age">Eldest child (by date of birth)</option>
                  <option value="highest_fee">Child with the highest fee</option>
                </select>
              </Field>

              <div className="grid-2">
                <Field label="Discount type">
                  <select value={form.valueType} onChange={(e) => {
                    const vt = e.target.value as SiblingPolicy['valueType'];
                    update({ valueType: vt, defaultValue: vt === 'percent' ? 15 : 150_000, positionValues: [] });
                  }}>
                    <option value="percent">Percentage</option>
                    <option value="fixed">Fixed amount (Rs)</option>
                  </select>
                </Field>
                <Field label={`Discount for every younger sibling (${unit})`}>
                  <input type="number" min={0} max={isPercent ? 100 : undefined} step="0.5" value={show(form.defaultValue)}
                    onChange={(e) => update({ defaultValue: store(Number(e.target.value)) })} disabled={perPosition} required />
                </Field>
              </div>

              <label className="switch">
                <input type="checkbox" checked={perPosition} onChange={(e) => {
                  setPerPosition(e.target.checked);
                  if (e.target.checked && form.positionValues.length === 0) update({ positionValues: [form.defaultValue, form.defaultValue, form.defaultValue] });
                }} />
                <span>Different discount for 2nd, 3rd and 4th+ child</span>
              </label>
              {perPosition && (
                <div className="grid-3">
                  {[0, 1, 2].map((i) => (
                    <Field key={i} label={`${ordinal(i + 2)} child${i === 2 ? ' and later' : ''} (${unit})`}>
                      <input type="number" min={0} max={isPercent ? 100 : undefined} step="0.5" value={show(form.positionValues[i] ?? form.defaultValue)}
                        onChange={(e) => {
                          const pv = [...form.positionValues];
                          pv[i] = store(Number(e.target.value));
                          update({ positionValues: pv });
                        }} />
                    </Field>
                  ))}
                </div>
              )}

              <details className="advanced">
                <summary>Scholarships and rounding</summary>
                <Field label="When a child also has a scholarship">
                  <select value={form.stackingRule} onChange={(e) => update({ stackingRule: e.target.value as SiblingPolicy['stackingRule'] })}>
                    <option value="cap">Give both, up to a maximum total</option>
                    <option value="greater">Give only the bigger of the two</option>
                  </select>
                </Field>
                {form.stackingRule === 'cap' && (
                  <Field label="Maximum total discount (%)" hint="The scholarship itself is never reduced; the sibling discount is trimmed to fit.">
                    <input type="number" min={0} max={100} value={form.maxCombinedPercent} onChange={(e) => update({ maxCombinedPercent: Number(e.target.value) })} />
                  </Field>
                )}
                <Field label="Round discounts to">
                  <select value={form.roundingUnitMinor} onChange={(e) => update({ roundingUnitMinor: Number(e.target.value) })}>
                    <option value={1}>Exact (paisa)</option>
                    <option value={100}>Whole rupees</option>
                    <option value={1000}>Nearest Rs 10</option>
                  </select>
                </Field>
              </details>

              <div className="grid-2">
                <Field label="Apply from" hint={effectiveFrom <= thisMonth ? 'Vouchers already generated for this month keep the old rate.' : undefined}>
                  <input type="month" value={effectiveFrom.slice(0, 7)} onChange={(e) => e.target.value && setEffectiveFrom(`${e.target.value}-01`)} required />
                </Field>
                <Field label="Reason (for the audit log)"><input value={reason} onChange={(e) => setReason(e.target.value)} placeholder="e.g. board decision" /></Field>
              </div>
              {isAdmin ? (
                <div className="form-actions"><button className="btn btn-primary" disabled={busy}>Save rule</button></div>
              ) : (
                <p className="muted">Only an admin can change the rule.</p>
              )}
            </fieldset>
          </form>
        </Card>

        <div className="stack">
          <Card title="Example: 4 children, Rs 10,000 tuition each">
            <table className="table compact">
              <tbody>
                {[1, 2, 3, 4].map((p) => (
                  <tr key={p}>
                    <td>{ordinal(p)} child {p === 1 && <Badge>Full fee</Badge>}</td>
                    <td className="num discount">{p === 1 ? '' : `−${money(exampleDiscount(p))}`}</td>
                    <td className="num"><strong>{money(EXAMPLE_FEE - exampleDiscount(p))}</strong></td>
                  </tr>
                ))}
                <tr className="total-row">
                  <td>Family pays</td>
                  <td className="num discount">−{money([2, 3, 4].reduce((t, p) => t + exampleDiscount(p), 0))}</td>
                  <td className="num"><strong>{money(4 * EXAMPLE_FEE - [2, 3, 4].reduce((t, p) => t + exampleDiscount(p), 0))}</strong></td>
                </tr>
              </tbody>
            </table>
          </Card>

          <Card title="Fees it applies to">
            {applies.length ? (
              <p>{applies.map((f) => <Badge key={f.id} tone="good">{f.name}</Badge>)}</p>
            ) : <p className="muted">No fee types are marked yet.</p>}
            <p className="muted">Change this in Fee setup. Transport, exam and admission fees are normally excluded.</p>
          </Card>

          <Card title="History">
            {data.history.length === 0 ? <p className="muted">Using the built-in default: 15% for every younger sibling.</p> : (
              <table className="table compact">
                <thead><tr><th>From</th><th>Rule</th></tr></thead>
                <tbody>
                  {data.history.map((h) => (
                    <tr key={h.id}>
                      <td>{monthLabel(h.effectiveFrom!)}</td>
                      <td>{describe(h)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </Card>
        </div>
      </div>
    </>
  );
}

function describe(p: SiblingPolicy): string {
  if (!p.enabled) return 'Off';
  const fmt = (v: number) => (p.valueType === 'percent' ? `${v}%` : money(v));
  const values = p.positionValues.length ? p.positionValues.map(fmt).join(' / ') : `${fmt(p.defaultValue)} each`;
  return `${values} · ${p.fullFeeRule === 'eldest_by_age' ? 'eldest' : 'highest fee'} pays full`;
}
