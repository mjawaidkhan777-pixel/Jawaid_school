import { useState } from 'react';
import { Link, useNavigate, useSearchParams } from 'react-router-dom';
import { api, qs, session } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { money } from '../lib/format';
import type { SchoolClass, Student } from '../lib/types';
import { Alert, Badge, Card, Empty, Loading, Modal, PageHeader, StatusBadge, Field } from '../components/ui';

export default function Students() {
  const [params, setParams] = useSearchParams();
  const q = params.get('q') ?? '';
  const classId = params.get('classId') ?? '';
  const [text, setText] = useState(q);
  const classes = useLoad(() => api.get<SchoolClass[]>('/classes'));
  const students = useLoad(() => api.get<Student[]>(`/students${qs({ q, classId, status: 'active' })}`), [q, classId]);
  const [issuing, setIssuing] = useState<Student | null>(null);
  const isAdmin = session.user?.role === 'admin';

  const setFilter = (patch: Record<string, string>) => {
    const next = { q, classId, ...patch };
    setParams(Object.fromEntries(Object.entries(next).filter(([, v]) => v)));
  };

  const withoutCard = students.data?.filter((s) => !s.active_card_id).length ?? 0;

  return (
    <>
      <PageHeader title="Students & ID cards" subtitle="Each card carries a signed QR code used for gate attendance, the bus, the library and canteen payments." />
      <Card>
        <form className="toolbar" onSubmit={(e) => { e.preventDefault(); setFilter({ q: text }); }}>
          <input type="search" placeholder="Search name or admission no." value={text} onChange={(e) => setText(e.target.value)} />
          <select value={classId} onChange={(e) => setFilter({ classId: e.target.value })} aria-label="Class">
            <option value="">All classes</option>
            {classes.data?.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
          </select>
          <button className="btn">Search</button>
        </form>
        {withoutCard > 0 && <Alert kind="info">{withoutCard} student{withoutCard > 1 ? 's have' : ' has'} no active card.</Alert>}
        <Alert>{students.error}</Alert>
        {students.loading && !students.data ? <Loading /> : students.data?.length === 0 ? <Empty>No students found.</Empty> : (
          <table className="table">
            <thead>
              <tr><th>Name</th><th>Admission no.</th><th>Class</th><th>Family</th><th className="num">Wallet</th><th>Card</th><th /></tr>
            </thead>
            <tbody>
              {students.data?.map((s) => (
                <tr key={s.id}>
                  <td><Link to={`/students/${s.id}`}>{s.first_name} {s.last_name}</Link> {s.allergies.length > 0 && <Badge tone="warn">allergy</Badge>}</td>
                  <td className="mono">{s.admission_no}</td>
                  <td>{s.class_name ?? '—'}</td>
                  <td><Link to={`/families/${s.family_id}`}>{s.family_code}</Link></td>
                  <td className="num">{money(s.wallet_balance_minor ?? 0)}</td>
                  <td>{s.active_card_id ? <Badge tone="good">Active</Badge> : <Badge tone="bad">No card</Badge>}</td>
                  <td className="num">
                    {isAdmin && (
                      <span className="row-actions">
                        {s.active_card_id && <Link className="btn btn-sm" to={`/students/${s.id}/card`}>Print card</Link>}
                        <button className="btn btn-sm" onClick={() => setIssuing(s)}>{s.active_card_id ? 'Replace' : 'Issue card'}</button>
                      </span>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        )}
      </Card>
      {issuing && <IssueCard student={issuing} onClose={() => setIssuing(null)} />}
    </>
  );
}

function IssueCard({ student, onClose }: { student: Student; onClose: () => void }) {
  const navigate = useNavigate();
  const replacing = !!student.active_card_id;
  const [reason, setReason] = useState(replacing ? 'lost' : 'new admission');
  const { busy, error, run } = useAction();
  const issue = () =>
    void run(async () => {
      await api.post(`/students/${student.id}/cards`, { reason });
      navigate(`/students/${student.id}/card`);
    });
  return (
    <Modal title={replacing ? 'Replace ID card' : 'Issue ID card'} onClose={onClose}>
      <div className="form">
        <Alert>{error}</Alert>
        <p>{student.first_name} {student.last_name} · {student.class_name}</p>
        {replacing && <Alert kind="info">The current card will stop working immediately at the gate, bus and canteen.</Alert>}
        <Field label="Reason">
          <select value={reason} onChange={(e) => setReason(e.target.value)}>
            {replacing ? <>
              <option value="lost">Lost</option>
              <option value="damaged">Damaged</option>
              <option value="stolen">Stolen</option>
              <option value="new photo">New photo / details changed</option>
            </> : <>
              <option value="new admission">New admission</option>
              <option value="first card">First card</option>
            </>}
          </select>
        </Field>
        <div className="form-actions">
          <button className="btn btn-ghost" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" onClick={issue} disabled={busy}>{replacing ? 'Replace and print' : 'Issue and print'}</button>
        </div>
      </div>
    </Modal>
  );
}
