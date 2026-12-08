import { useState, type FormEvent } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { api, qs } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import type { FamilyRow } from '../lib/types';
import { Alert, Badge, Card, Empty, Field, Loading, Modal, PageHeader } from '../components/ui';

export default function Families() {
  const [params, setParams] = useSearchParams();
  const [q, setQ] = useState(params.get('q') ?? '');
  const search = params.get('q') ?? '';
  const { data, error, loading } = useLoad(() => api.get<FamilyRow[]>(`/families${qs({ q: search })}`), [search]);
  const creating = params.get('new') === '1';

  return (
    <>
      <PageHeader
        title="Families"
        subtitle="Siblings are grouped by guardian CNIC. The sibling discount is worked out per family."
        actions={<button className="btn btn-primary" onClick={() => setParams({ new: '1' })}>New admission</button>}
      />
      <Card>
        <form className="toolbar" onSubmit={(e) => { e.preventDefault(); setParams(q ? { q } : {}); }}>
          <input type="search" placeholder="Search family code, guardian, CNIC, student name or admission no." value={q} onChange={(e) => setQ(e.target.value)} />
          <button className="btn">Search</button>
        </form>
        <Alert>{error}</Alert>
        {loading && !data ? <Loading /> : data && data.length === 0 ? <Empty>No families found.</Empty> : (
          <table className="table">
            <thead>
              <tr><th>Family</th><th>Guardian</th><th>CNIC</th><th>Phone</th><th className="num">Active children</th><th>Discount</th></tr>
            </thead>
            <tbody>
              {data?.map((f) => (
                <tr key={f.id}>
                  <td><Link to={`/families/${f.id}`}>{f.family_code}</Link></td>
                  <td>{f.guardian_name}</td>
                  <td className="mono">{f.guardian_national_id}</td>
                  <td>{f.guardian_phone ?? '—'}</td>
                  <td className="num">{f.active_children}</td>
                  <td>{f.sibling_discount_override !== null ? <Badge tone="info">Custom {f.sibling_discount_override}%</Badge> : <span className="muted">School policy</span>}</td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Card>
      {creating && <NewAdmission onClose={() => setParams({})} />}
    </>
  );
}

interface LookupResult { id: string; family_code: string; guardian_name: string; students: { id: string; name: string; status: string }[] }

/** Step 1: search CNIC. Existing family -> go there and add the child. New -> create family (+ optional parent login). */
function NewAdmission({ onClose }: { onClose: () => void }) {
  const navigate = useNavigate();
  const [cnic, setCnic] = useState('');
  const [lookup, setLookup] = useState<LookupResult | null | undefined>(undefined);
  const [form, setForm] = useState({ familyCode: '', guardianName: '', guardianPhone: '', parentEmail: '', parentPassword: '' });
  const { busy, error, run } = useAction();
  const set = (k: keyof typeof form) => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value });

  const doLookup = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => setLookup(await api.get<LookupResult | null>(`/families/lookup${qs({ nationalId: cnic })}`)));
  };

  const create = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      const guardianUserIds: string[] = [];
      if (form.parentEmail) {
        const u = await api.post<{ id: string }>('/users', {
          email: form.parentEmail, fullName: form.guardianName, phone: form.guardianPhone || undefined, role: 'parent', password: form.parentPassword,
        });
        guardianUserIds.push(u.id);
      }
      const fam = await api.post<{ id: string }>('/families', {
        familyCode: form.familyCode, guardianName: form.guardianName, guardianNationalId: cnic,
        guardianPhone: form.guardianPhone || undefined, guardianUserIds,
      });
      navigate(`/families/${fam.id}?addStudent=1`);
    });
  };

  return (
    <Modal title="New admission" onClose={onClose}>
      <form className="form" onSubmit={doLookup}>
        <Field label="Guardian CNIC" hint="We check whether this family already has children in the school.">
          <div className="input-row">
            <input value={cnic} onChange={(e) => { setCnic(e.target.value); setLookup(undefined); }} placeholder="35202-1234567-1" required minLength={5} autoFocus />
            <button className="btn" disabled={busy}>Check</button>
          </div>
        </Field>
      </form>
      <Alert>{error}</Alert>

      {lookup && (
        <div className="callout">
          <strong>Existing family found: {lookup.family_code} ({lookup.guardian_name})</strong>
          <ul>{lookup.students.map((s) => <li key={s.id}>{s.name} <span className="muted">· {s.status}</span></li>)}</ul>
          <p className="muted">Add the new child to this family so the sibling discount applies.</p>
          <button className="btn btn-primary" onClick={() => navigate(`/families/${lookup.id}?addStudent=1`)}>Add child to {lookup.family_code}</button>
        </div>
      )}

      {lookup === null && (
        <form className="form" onSubmit={create}>
          <Alert kind="info">No family with this CNIC. Create a new family.</Alert>
          <div className="grid-2">
            <Field label="Family code"><input value={form.familyCode} onChange={set('familyCode')} placeholder="FAM-002" required /></Field>
            <Field label="Guardian name"><input value={form.guardianName} onChange={set('guardianName')} required /></Field>
          </div>
          <Field label="Guardian phone"><input value={form.guardianPhone} onChange={set('guardianPhone')} placeholder="+92 300 1234567" /></Field>
          <fieldset className="fieldset">
            <legend>Parent app login (optional)</legend>
            <div className="grid-2">
              <Field label="Email"><input type="email" value={form.parentEmail} onChange={set('parentEmail')} /></Field>
              <Field label="Temporary password" hint="At least 8 characters">
                <input type="text" value={form.parentPassword} onChange={set('parentPassword')} minLength={8} required={!!form.parentEmail} />
              </Field>
            </div>
          </fieldset>
          <div className="form-actions">
            <button type="button" className="btn btn-ghost" onClick={onClose}>Cancel</button>
            <button className="btn btn-primary" disabled={busy}>Create family</button>
          </div>
        </form>
      )}
    </Modal>
  );
}
