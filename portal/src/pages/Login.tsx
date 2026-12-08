import { useEffect, useState, type FormEvent } from 'react';
import { useNavigate } from 'react-router-dom';
import { api, session, type SessionUser } from '../lib/api';
import { useAction } from '../lib/hooks';
import { Alert, Field } from '../components/ui';

const SCHOOL_KEY = 'school.lastSchoolId';

export default function Login() {
  const navigate = useNavigate();
  const [config, setConfig] = useState<{ schoolId: string | null; schoolName: string | null } | null>(null);
  const [schoolId, setSchoolId] = useState(localStorage.getItem(SCHOOL_KEY) ?? '');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const { busy, error, run } = useAction();

  useEffect(() => {
    api.get<{ schoolId: string | null; schoolName: string | null }>('/auth/config').then(setConfig).catch(() => setConfig({ schoolId: null, schoolName: null }));
  }, []);

  const submit = (e: FormEvent) => {
    e.preventDefault();
    void run(async () => {
      const sid = config?.schoolId ?? schoolId.trim();
      const res = await api.post<{ token: string; user: SessionUser }>('/auth/login', { schoolId: sid, email, password });
      if (!['admin', 'accountant'].includes(res.user.role)) {
        throw new Error('This portal is for school admin and accounts staff. Parents use the mobile app.');
      }
      session.set(res.token, res.user);
      localStorage.setItem(SCHOOL_KEY, sid);
      navigate('/');
    });
  };

  return (
    <div className="login-page">
      <form className="login-card" onSubmit={submit}>
        <div className="brand brand-dark">
          <span className="brand-mark">S</span>
          <span>School Admin</span>
        </div>
        <h1>Sign in</h1>
        {config?.schoolName && <p className="muted">{config.schoolName}</p>}
        <Alert>{error}</Alert>
        {config && !config.schoolId && (
          <Field label="School ID">
            <input value={schoolId} onChange={(e) => setSchoolId(e.target.value)} required />
          </Field>
        )}
        <Field label="Email">
          <input type="email" autoComplete="username" value={email} onChange={(e) => setEmail(e.target.value)} required autoFocus />
        </Field>
        <Field label="Password">
          <input type="password" autoComplete="current-password" value={password} onChange={(e) => setPassword(e.target.value)} required />
        </Field>
        <button className="btn btn-primary btn-block" disabled={busy || !config}>{busy ? 'Signing in…' : 'Sign in'}</button>
      </form>
    </div>
  );
}
