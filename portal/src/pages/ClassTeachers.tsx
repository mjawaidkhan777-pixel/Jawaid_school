import { useState, type FormEvent } from 'react';
import { api } from '../lib/api';
import { useAction, useLoad } from '../lib/hooks';
import { Alert, Badge, Card, Empty, Field, Loading, Modal, PageHeader } from '../components/ui';

interface ClassRow {
  id: string;
  name: string;
  level: number;
  students: number;
  teachers: { id: string; name: string; email: string; isClassTeacher: boolean }[];
}
interface Teacher {
  id: string;
  email: string;
  full_name: string;
  role: string;
  is_active: boolean;
}

/** Which teachers teach which class, and who is the class teacher (they take the register and write report card remarks). */
export default function ClassTeachers() {
  const classes = useLoad(() => api.get<ClassRow[]>('/class-teachers'));
  const teachers = useLoad(() => api.get<Teacher[]>('/users?role=teacher'));
  const [editing, setEditing] = useState<ClassRow | null>(null);
  const [adding, setAdding] = useState(false);
  const [notice, setNotice] = useState<string | null>(null);

  const classesOf = (teacherId: string) => classes.data?.filter((c) => c.teachers.some((t) => t.id === teacherId)) ?? [];
  const noTeacher = classes.data?.filter((c) => !c.teachers.some((t) => t.isClassTeacher)) ?? [];

  return (
    <>
      <PageHeader
        title="Classes & teachers"
        subtitle="Teachers see only their own classes in the Staff app. The class teacher takes the daily register and writes the report card remarks."
        actions={<button className="btn btn-primary" onClick={() => setAdding(true)}>+ Add teacher</button>}
      />
      <Alert kind="success">{notice}</Alert>
      <Alert>{classes.error ?? teachers.error}</Alert>
      {noTeacher.length > 0 && (
        <Alert kind="info">
          {noTeacher.map((c) => c.name).join(', ')} {noTeacher.length === 1 ? 'has' : 'have'} no class teacher yet, so nobody can take the register there.
        </Alert>
      )}
      <div className="grid-2 align-start">
        <Card title="Classes">
          {classes.loading && !classes.data ? <Loading /> : classes.data?.length === 0 ? <Empty>No classes yet. Add them under Fee setup.</Empty> : (
            <table className="table">
              <thead><tr><th>Class</th><th className="num">Students</th><th>Class teacher</th><th>Other teachers</th><th></th></tr></thead>
              <tbody>
                {classes.data?.map((c) => {
                  const ct = c.teachers.find((t) => t.isClassTeacher);
                  const others = c.teachers.filter((t) => !t.isClassTeacher);
                  return (
                    <tr key={c.id}>
                      <td className="nowrap"><strong>{c.name}</strong></td>
                      <td className="num">{c.students}</td>
                      <td>{ct ? ct.name : <Badge tone="warn">None</Badge>}</td>
                      <td>{others.length ? others.map((t) => t.name).join(', ') : <span className="muted">—</span>}</td>
                      <td className="num"><button className="btn btn-sm" onClick={() => setEditing(c)}>Change</button></td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          )}
        </Card>
        <Card title="Teachers">
          {teachers.loading && !teachers.data ? <Loading /> : teachers.data?.length === 0 ? <Empty>No teachers yet. Click “Add teacher”.</Empty> : (
            <table className="table compact">
              <thead><tr><th>Name</th><th>Signs in with</th><th>Classes</th></tr></thead>
              <tbody>
                {teachers.data?.map((t) => {
                  const cs = classesOf(t.id);
                  return (
                    <tr key={t.id}>
                      <td className="nowrap">{t.full_name}{!t.is_active && <Badge tone="bad">Inactive</Badge>}</td>
                      <td className="muted">{t.email}</td>
                      <td>{cs.length ? cs.map((c) => <Badge key={c.id} tone={c.teachers.find((x) => x.id === t.id)?.isClassTeacher ? 'good' : 'neutral'}>{c.name}</Badge>) : <span className="muted">No classes</span>}</td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          )}
          <p className="muted small">Green = class teacher of that class.</p>
        </Card>
      </div>

      {editing && teachers.data && (
        <AssignModal
          cls={editing}
          teachers={teachers.data.filter((t) => t.is_active)}
          onClose={() => setEditing(null)}
          onSaved={async () => {
            setNotice(`${editing.name} updated.`);
            setEditing(null);
            await classes.reload();
          }}
        />
      )}
      {adding && (
        <AddTeacher
          onClose={() => setAdding(false)}
          onAdded={async (name) => {
            setAdding(false);
            setNotice(`${name} can now sign in to the Staff app. Assign them to a class with “Change”.`);
            await teachers.reload();
          }}
        />
      )}
    </>
  );
}

function AssignModal({ cls, teachers, onClose, onSaved }: { cls: ClassRow; teachers: Teacher[]; onClose: () => void; onSaved: () => void }) {
  const [chosen, setChosen] = useState<Set<string>>(new Set(cls.teachers.map((t) => t.id)));
  const [classTeacher, setClassTeacher] = useState<string | null>(cls.teachers.find((t) => t.isClassTeacher)?.id ?? null);
  const { busy, error, run } = useAction();

  const toggle = (id: string) => {
    const next = new Set(chosen);
    if (next.has(id)) {
      next.delete(id);
      if (classTeacher === id) setClassTeacher(null);
    } else next.add(id);
    setChosen(next);
  };
  const save = () =>
    void run(async () => {
      await api.put(`/classes/${cls.id}/teachers`, { teachers: [...chosen].map((userId) => ({ userId, isClassTeacher: userId === classTeacher })) });
      onSaved();
    });

  return (
    <Modal title={`Teachers of ${cls.name}`} onClose={onClose}>
      <Alert>{error}</Alert>
      {teachers.length === 0 ? <Empty>Add a teacher first.</Empty> : (
        <table className="table compact">
          <thead><tr><th>Teaches this class</th><th className="num">Class teacher</th></tr></thead>
          <tbody>
            {teachers.map((t) => (
              <tr key={t.id}>
                <td>
                  <label className="check">
                    <input type="checkbox" checked={chosen.has(t.id)} onChange={() => toggle(t.id)} /> {t.full_name}
                  </label>
                </td>
                <td className="num">
                  <input
                    type="radio"
                    name="class-teacher"
                    aria-label={`${t.full_name} is the class teacher`}
                    checked={classTeacher === t.id}
                    onChange={() => {
                      setChosen(new Set(chosen).add(t.id));
                      setClassTeacher(t.id);
                    }}
                  />
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
      {!classTeacher && chosen.size > 0 && <p className="muted">Choose one class teacher so the register can be taken.</p>}
      <div className="form-actions">
        <button className="btn btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn btn-primary" disabled={busy} onClick={save}>Save</button>
      </div>
    </Modal>
  );
}

function AddTeacher({ onClose, onAdded }: { onClose: () => void; onAdded: (name: string) => void }) {
  const [form, setForm] = useState({ fullName: '', email: '', phone: '', password: '' });
  const { busy, error, run } = useAction();
  const set = (k: keyof typeof form) => (e: { target: { value: string } }) => setForm({ ...form, [k]: e.target.value });
  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      await api.post('/users', { ...form, phone: form.phone || undefined, role: 'teacher' });
      onAdded(form.fullName);
    });
  };
  return (
    <Modal title="Add a teacher" onClose={onClose}>
      <form className="form" onSubmit={submit}>
        <Alert>{error}</Alert>
        <Field label="Full name"><input value={form.fullName} onChange={set('fullName')} required autoFocus /></Field>
        <div className="grid-2">
          <Field label="Email" hint="They sign in to the Staff app with this"><input type="email" value={form.email} onChange={set('email')} required /></Field>
          <Field label="Phone (optional)"><input value={form.phone} onChange={set('phone')} /></Field>
        </div>
        <Field label="First password" hint="At least 8 characters. Share it with the teacher privately.">
          <input value={form.password} onChange={set('password')} minLength={8} required autoComplete="new-password" />
        </Field>
        <div className="form-actions">
          <button type="button" className="btn btn-ghost" onClick={onClose}>Cancel</button>
          <button className="btn btn-primary" disabled={busy}>Add teacher</button>
        </div>
      </form>
    </Modal>
  );
}
