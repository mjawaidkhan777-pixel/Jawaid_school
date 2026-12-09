import { useEffect, useState, type FormEvent } from 'react';
import { Link, useParams } from 'react-router-dom';
import { api } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { dateLabel, dateTimeLabel } from '../lib/format';
import { Alert, Badge, Card, Field, Loading, PageHeader } from '../components/ui';

const BLOOD = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

interface Contact { name: string; relation: string; phone: string; canCollect: boolean }
interface Profile {
  student: {
    id: string; firstName: string; lastName: string; admissionNo: string; className: string | null; dateOfBirth: string;
    admittedOn: string; status: string; gender: 'male' | 'female' | null; bFormNo: string | null; homeAddress: string | null; previousSchool: string | null;
  };
  health: { allergies: string[]; bloodGroup: string | null; conditions: string | null; medications: string | null; doctorName: string | null; doctorPhone: string | null };
  family: { id: string; familyCode: string; guardianName: string; guardianPhone: string | null; guardians: { name: string; relation: string; phone: string | null; email: string }[] };
  contacts: Contact[];
  updated: { at: string; by: string; byParent: boolean } | null;
  canEdit: { details: boolean; health: boolean; contacts: boolean };
}

/** One student's profile for the office: official details, health, and the family's emergency contacts. */
export default function StudentProfile() {
  const { id } = useParams();
  const p = useLoad(() => api.get<Profile>(`/students/${id}/profile`), [id]);
  if (p.loading && !p.data) return <Loading />;
  if (!p.data) return <Alert>{p.error}</Alert>;
  const d = p.data;
  const s = d.student;
  return (
    <>
      <PageHeader
        title={`${s.firstName} ${s.lastName}`}
        subtitle={
          <>
            {s.className ?? 'No class'} · Adm. no. <span className="mono">{s.admissionNo}</span> · Family{' '}
            <Link to={`/families/${d.family.id}`}>{d.family.familyCode}</Link>{' '}
            ({d.family.guardianName})
            {d.updated && (
              <>
                {' '}· Last changed {dateTimeLabel(d.updated.at)} by {d.updated.by}
                {d.updated.byParent && <> <Badge tone="info">parent</Badge></>}
              </>
            )}
          </>
        }
        actions={<Link className="btn" to="/students">All students</Link>}
      />
      {d.health.allergies.length > 0 && (
        <Alert>
          <b>Allergies:</b> {d.health.allergies.join(', ')}. The canteen refuses food with these.
        </Alert>
      )}
      <div className="profile-grid">
        <Details p={d} onSaved={(n) => p.setData(n)} />
        <Health p={d} onSaved={(n) => p.setData(n)} />
        <Contacts p={d} onSaved={(n) => p.setData(n)} />
      </div>
    </>
  );
}

function Details({ p, onSaved }: { p: Profile; onSaved: (p: Profile) => void }) {
  const s = p.student;
  const init = () => ({
    firstName: s.firstName, lastName: s.lastName, dateOfBirth: s.dateOfBirth, gender: s.gender ?? '',
    bFormNo: s.bFormNo ?? '', homeAddress: s.homeAddress ?? '', previousSchool: s.previousSchool ?? '',
  });
  const [f, setF] = useState(init);
  const [saved, setSaved] = useState(false);
  const { busy, error, run } = useAction();
  useEffect(() => setF(init()), [p]); // eslint-disable-line react-hooks/exhaustive-deps
  const set = (k: keyof typeof f) => (e: { target: { value: string } }) => { setSaved(false); setF({ ...f, [k]: e.target.value }); };
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      onSaved(await api.put<Profile>(`/students/${s.id}/profile/details`, { ...f, gender: f.gender || null }));
      setSaved(true);
    });
  };
  return (
    <Card title="Details">
      <form onSubmit={submit} className="stack">
        <div className="form-row">
          <Field label="First name"><input value={f.firstName} onChange={set('firstName')} required /></Field>
          <Field label="Last name"><input value={f.lastName} onChange={set('lastName')} required /></Field>
        </div>
        <div className="form-row">
          <Field label="Date of birth"><input type="date" value={f.dateOfBirth} onChange={set('dateOfBirth')} required /></Field>
          <Field label="Gender">
            <select value={f.gender} onChange={set('gender')}>
              <option value="">Not recorded</option>
              <option value="male">Boy</option>
              <option value="female">Girl</option>
            </select>
          </Field>
        </div>
        <Field label="B-Form number" hint="13 digits, as on the NADRA B-Form, e.g. 35202-1234567-1">
          <input value={f.bFormNo} onChange={set('bFormNo')} placeholder="35202-1234567-1" />
        </Field>
        <Field label="Home address"><textarea rows={2} value={f.homeAddress} onChange={set('homeAddress')} /></Field>
        <Field label="Previous school"><input value={f.previousSchool} onChange={set('previousSchool')} /></Field>
        <p className="muted">Admitted {dateLabel(s.admittedOn)}</p>
        <Alert>{error}</Alert>
        {saved && <Alert kind="success">Details saved.</Alert>}
        <div className="form-actions"><button className="btn btn-primary" disabled={busy}>Save details</button></div>
      </form>
    </Card>
  );
}

function Health({ p, onSaved }: { p: Profile; onSaved: (p: Profile) => void }) {
  const h = p.health;
  const init = () => ({
    allergies: h.allergies.join(', '), bloodGroup: h.bloodGroup ?? '', conditions: h.conditions ?? '', medications: h.medications ?? '',
    doctorName: h.doctorName ?? '', doctorPhone: h.doctorPhone ?? '',
  });
  const [f, setF] = useState(init);
  const [saved, setSaved] = useState(false);
  const { busy, error, run } = useAction();
  useEffect(() => setF(init()), [p]); // eslint-disable-line react-hooks/exhaustive-deps
  const set = (k: keyof typeof f) => (e: { target: { value: string } }) => { setSaved(false); setF({ ...f, [k]: e.target.value }); };
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      onSaved(await api.put<Profile>(`/students/${p.student.id}/profile/health`, {
        ...f,
        allergies: f.allergies.split(',').map((a) => a.trim()).filter(Boolean),
        bloodGroup: f.bloodGroup || null,
      }));
      setSaved(true);
    });
  };
  return (
    <Card title="Health">
      <form onSubmit={submit} className="stack">
        <Field label="Allergies" hint="Separate with commas. The canteen refuses food with these.">
          <input value={f.allergies} onChange={set('allergies')} placeholder="peanuts, milk" />
        </Field>
        <Field label="Conditions"><textarea rows={2} value={f.conditions} onChange={set('conditions')} placeholder="e.g. Asthma, uses an inhaler before sport" /></Field>
        <Field label="Medicines at school"><textarea rows={2} value={f.medications} onChange={set('medications')} /></Field>
        <div className="form-row">
          <Field label="Blood group">
            <select value={f.bloodGroup} onChange={set('bloodGroup')}>
              <option value="">Not known</option>
              {BLOOD.map((b) => <option key={b}>{b}</option>)}
            </select>
          </Field>
          <Field label="Family doctor"><input value={f.doctorName} onChange={set('doctorName')} /></Field>
        </div>
        <Field label="Doctor's phone"><input value={f.doctorPhone} onChange={set('doctorPhone')} placeholder="0300 1234567" /></Field>
        <Alert>{error}</Alert>
        {saved && <Alert kind="success">Health notes saved. Teachers of the class can see them.</Alert>}
        <div className="form-actions"><button className="btn btn-primary" disabled={busy}>Save health</button></div>
      </form>
    </Card>
  );
}

function Contacts({ p, onSaved }: { p: Profile; onSaved: (p: Profile) => void }) {
  const [rows, setRows] = useState<Contact[]>(p.contacts);
  const [saved, setSaved] = useState(false);
  const { busy, error, run } = useAction();
  useEffect(() => setRows(p.contacts), [p]);
  const update = (i: number, patch: Partial<Contact>) => { setSaved(false); setRows(rows.map((r, j) => (j === i ? { ...r, ...patch } : r))); };
  const move = (i: number) => { const r = [...rows]; [r[i - 1], r[i]] = [r[i], r[i - 1]]; setRows(r); setSaved(false); };
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      onSaved(await api.put<Profile>(`/students/${p.student.id}/contacts`, { contacts: rows.filter((r) => r.name || r.phone) }));
      setSaved(true);
    });
  };
  return (
    <Card title="Emergency contacts" className="span-2">
      <p className="muted">Called in this order. Shared by all the children of family {p.family.familyCode}. Only people who can collect may take the children home.</p>
      <form onSubmit={submit}>
        <table className="table contacts-table">
          <thead><tr><th>#</th><th>Name</th><th>Relation</th><th>Phone</th><th>Can collect</th><th /></tr></thead>
          <tbody>
            {rows.map((r, i) => (
              <tr key={i}>
                <td>{i + 1}</td>
                <td><input aria-label={`Contact ${i + 1} name`} value={r.name} onChange={(e) => update(i, { name: e.target.value })} /></td>
                <td><input aria-label={`Contact ${i + 1} relation`} value={r.relation} onChange={(e) => update(i, { relation: e.target.value })} /></td>
                <td><input aria-label={`Contact ${i + 1} phone`} value={r.phone} onChange={(e) => update(i, { phone: e.target.value })} /></td>
                <td>
                  <label className="check"><input type="checkbox" checked={r.canCollect} onChange={(e) => update(i, { canCollect: e.target.checked })} /> Yes</label>
                </td>
                <td className="num">
                  <span className="row-actions">
                    {i > 0 && <button type="button" className="btn btn-ghost btn-sm" aria-label={`Move contact ${i + 1} up`} onClick={() => move(i)}>↑</button>}
                    <button type="button" className="btn btn-ghost btn-sm" aria-label={`Remove contact ${i + 1}`} onClick={() => { setRows(rows.filter((_, j) => j !== i)); setSaved(false); }}>×</button>
                  </span>
                </td>
              </tr>
            ))}
          </tbody>
        </table>
        {rows.length === 0 && <p className="muted">No contacts yet. Parents can add them in the app, or add them here.</p>}
        <Alert>{error}</Alert>
        {saved && <Alert kind="success">Contacts saved for the whole family.</Alert>}
        <div className="form-actions">
          <button type="button" className="btn" disabled={rows.length >= 6} onClick={() => setRows([...rows, { name: '', relation: '', phone: '', canCollect: false }])}>+ Add contact</button>
          <button className="btn btn-primary" disabled={busy}>Save contacts</button>
        </div>
      </form>
      {p.family.guardians.length > 0 && (
        <p className="muted">
          Parent accounts: {p.family.guardians.map((g) => `${g.name} (${g.relation}${g.phone ? `, ${g.phone}` : ''})`).join('; ')}
        </p>
      )}
    </Card>
  );
}
