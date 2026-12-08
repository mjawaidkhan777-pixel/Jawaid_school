import { useState, type FormEvent } from 'react';
import { Link, useParams, useSearchParams } from 'react-router-dom';
import { api, qs } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { dateLabel, firstOfMonth, money, monthLabel, ordinal } from '../lib/format';
import type { FamilyBill, FamilyDetail as Family, InvoiceRow, SchoolClass } from '../lib/types';
import { Alert, Badge, Card, Empty, Field, Loading, Modal, PageHeader, StatusBadge } from '../components/ui';

export default function FamilyDetail() {
  const { id } = useParams<{ id: string }>();
  const [params, setParams] = useSearchParams();
  const family = useLoad(() => api.get<Family>(`/families/${id}`), [id]);
  const [period, setPeriod] = useState(firstOfMonth());
  const preview = useLoad(() => api.get<FamilyBill>(`/billing/preview${qs({ familyId: id, period })}`), [id, period, family.data]);
  const invoices = useLoad(() => api.get<InvoiceRow[]>(`/invoices${qs({ familyId: id })}`), [id]);
  const [editDiscount, setEditDiscount] = useState(false);

  if (family.loading && !family.data) return <Loading />;
  if (family.error || !family.data) return <Alert>{family.error}</Alert>;
  const f = family.data;
  const addingStudent = params.get('addStudent') === '1';

  return (
    <>
      <PageHeader
        title={`${f.family_code} · ${f.guardian_name}`}
        subtitle={<>CNIC <span className="mono">{f.guardian_national_id}</span>{f.guardian_phone ? ` · ${f.guardian_phone}` : ''}</>}
        actions={<>
          <button className="btn" onClick={() => setEditDiscount(true)}>Family discount</button>
          <button className="btn btn-primary" onClick={() => setParams({ addStudent: '1' })}>Add child</button>
        </>}
      />

      {f.sibling_discount_override !== null && (
        <Alert kind="info">
          Custom sibling discount for this family: <strong>{f.sibling_discount_override}%</strong> for every younger sibling
          {f.sibling_discount_override_reason ? ` (reason: ${f.sibling_discount_override_reason})` : ''}.
        </Alert>
      )}

      <Card title="Children">
        {f.students.length === 0 ? <Empty>No children yet. Add the first child.</Empty> : (
          <table className="table">
            <thead><tr><th>Name</th><th>Admission no.</th><th>Class</th><th>Date of birth</th><th>Allergies</th><th>Status</th></tr></thead>
            <tbody>
              {f.students.map((s) => (
                <tr key={s.id}>
                  <td>{s.first_name} {s.last_name}</td>
                  <td className="mono">{s.admission_no}</td>
                  <td>{s.class_name ?? '—'}</td>
                  <td>{dateLabel(s.date_of_birth)}</td>
                  <td>{s.allergies.length ? s.allergies.map((a) => <Badge key={a} tone="warn">{a}</Badge>) : '—'}</td>
                  <td><StatusBadge status={s.status} /></td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Card>

      <Card
        title="Fee preview with sibling discount"
        actions={<input type="month" value={period.slice(0, 7)} onChange={(e) => e.target.value && setPeriod(`${e.target.value}-01`)} aria-label="Billing month" />}
      >
        <Alert>{preview.error}</Alert>
        {preview.data && <BillPreview bill={preview.data} period={period} />}
      </Card>

      <Card title="Fee vouchers">
        {invoices.data && invoices.data.length === 0 ? <Empty>No vouchers yet.</Empty> : (
          <table className="table">
            <thead><tr><th>Month</th><th>Voucher</th><th>Child</th><th className="num">Amount</th><th className="num">Paid</th><th>Status</th></tr></thead>
            <tbody>
              {invoices.data?.map((i) => (
                <tr key={i.id}>
                  <td>{monthLabel(i.period)}</td>
                  <td><Link className="mono" to={`/vouchers/${i.id}`}>{i.voucher_no}</Link></td>
                  <td>{i.student_name}</td>
                  <td className="num">{money(i.total_minor)}</td>
                  <td className="num">{money(i.paid_minor)}</td>
                  <td><StatusBadge status={i.status} /></td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Card>

      {addingStudent && <AddStudent familyId={f.id} onClose={() => setParams({})} onDone={() => { setParams({}); void family.reload(); }} />}
      {editDiscount && <FamilyDiscount family={f} onClose={() => setEditDiscount(false)} onDone={() => { setEditDiscount(false); void family.reload(); }} />}
    </>
  );
}

export function BillPreview({ bill, period }: { bill: FamilyBill; period: string }) {
  if (bill.students.length === 0) return <Empty>No active children to bill.</Empty>;
  const rule = bill.policy.fullFeeRule === 'eldest_by_age' ? 'eldest child' : 'child with the highest fee';
  return (
    <>
      <p className="muted">
        {monthLabel(period)} · the {rule} pays the full fee.
        {!bill.policy.enabled && ' Sibling discount is switched off.'}
      </p>
      <div className="bill-grid">
        {bill.students.map((s) => (
          <div key={s.studentId} className={`bill ${s.siblingPosition === 1 ? 'bill-full' : ''}`}>
            <div className="bill-head">
              <strong>{s.name}</strong>
              {s.siblingPosition === 1 ? <Badge>Full fee</Badge> : <Badge tone="good">{ordinal(s.siblingPosition)} child</Badge>}
            </div>
            {s.lines.map((l, i) => (
              <div key={i} className={`bill-line ${l.amountMinor < 0 ? 'discount' : ''}`}>
                <span>{l.description}</span>
                <span className="num">{money(l.amountMinor)}</span>
              </div>
            ))}
            <div className="bill-line bill-total"><span>Total</span><span className="num">{money(s.totalMinor)}</span></div>
          </div>
        ))}
      </div>
      <div className="family-total">
        <span>Family total <strong>{money(bill.totalMinor)}</strong></span>
        {bill.savedMinor > 0 && <span className="saved">Discounts {money(bill.savedMinor)}</span>}
      </div>
    </>
  );
}

function AddStudent({ familyId, onClose, onDone }: { familyId: string; onClose: () => void; onDone: () => void }) {
  const classes = useLoad(() => api.get<SchoolClass[]>('/classes'));
  const [form, setForm] = useState({ firstName: '', lastName: '', admissionNo: '', dateOfBirth: '', classId: '', allergies: '' });
  const { busy, error, run } = useAction();
  const set = (k: keyof typeof form) => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value });

  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      await api.post('/students', {
        familyId, classId: form.classId, admissionNo: form.admissionNo, firstName: form.firstName, lastName: form.lastName,
        dateOfBirth: form.dateOfBirth, allergies: form.allergies.split(',').map((a) => a.trim().toLowerCase()).filter(Boolean),
      });
      onDone();
    });
  };

  return (
    <Modal title="Add child" onClose={onClose}>
      <form className="form" onSubmit={submit}>
        <Alert>{error}</Alert>
        <div className="grid-2">
          <Field label="First name"><input value={form.firstName} onChange={set('firstName')} required autoFocus /></Field>
          <Field label="Last name"><input value={form.lastName} onChange={set('lastName')} required /></Field>
          <Field label="Admission no."><input value={form.admissionNo} onChange={set('admissionNo')} required /></Field>
          <Field label="Date of birth" hint="Used to decide who is the eldest"><input type="date" value={form.dateOfBirth} onChange={set('dateOfBirth')} required /></Field>
        </div>
        <Field label="Class">
          <select value={form.classId} onChange={set('classId')} required>
            <option value="">Select class…</option>
            {classes.data?.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
          </select>
        </Field>
        <Field label="Allergies" hint="Comma separated, e.g. peanuts, dairy. The canteen will refuse items containing these.">
          <input value={form.allergies} onChange={set('allergies')} />
        </Field>
        <div className="form-actions">
          <button type="button" className="btn btn-ghost" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={busy}>Add child</button>
        </div>
      </form>
    </Modal>
  );
}

function FamilyDiscount({ family, onClose, onDone }: { family: Family; onClose: () => void; onDone: () => void }) {
  const [useCustom, setUseCustom] = useState(family.sibling_discount_override !== null);
  const [value, setValue] = useState(String(family.sibling_discount_override ?? 25));
  const [reason, setReason] = useState(family.sibling_discount_override_reason ?? '');
  const { busy, error, run } = useAction();

  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      await api.put(`/families/${family.id}/sibling-discount`, { value: useCustom ? Number(value) : null, reason });
      onDone();
    });
  };

  return (
    <Modal title="Family sibling discount" onClose={onClose}>
      <form className="form" onSubmit={submit}>
        <Alert>{error}</Alert>
        <label className="radio"><input type="radio" checked={!useCustom} onChange={() => setUseCustom(false)} /> Use the school policy</label>
        <label className="radio"><input type="radio" checked={useCustom} onChange={() => setUseCustom(true)} /> Custom rate for this family (e.g. staff children, hardship)</label>
        {useCustom && (
          <Field label="Discount for every younger sibling (%)">
            <input type="number" min={0} max={100} step="0.5" value={value} onChange={(e) => setValue(e.target.value)} required />
          </Field>
        )}
        <Field label="Reason" hint="Recorded in the audit log"><input value={reason} onChange={(e) => setReason(e.target.value)} required minLength={3} /></Field>
        <div className="form-actions">
          <button type="button" className="btn btn-ghost" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={busy}>Save</button>
        </div>
      </form>
    </Modal>
  );
}
