import { Fragment } from 'react';
import { NavLink, Outlet, useNavigate } from 'react-router-dom';
import { session } from '../lib/api';

const NAV: { to: string; label: string; icon: string; roles: string[]; section?: string }[] = [
  { to: '/', label: 'Dashboard', icon: '▦', roles: ['admin', 'accountant'] },
  { to: '/families', label: 'Families', icon: '⌂', roles: ['admin', 'accountant'] },
  { to: '/students', label: 'Students & cards', icon: '☺', roles: ['admin', 'accountant'] },
  { section: 'Fees', to: '/billing', label: 'Fee vouchers', icon: '₨', roles: ['admin', 'accountant'] },
  { to: '/fees', label: 'Fee setup', icon: '≡', roles: ['admin', 'accountant'] },
  { to: '/sibling-discount', label: 'Sibling discount', icon: '%', roles: ['admin', 'accountant'] },
  { section: 'Academics', to: '/class-teachers', label: 'Classes & teachers', icon: '☷', roles: ['admin'] },
  { to: '/timetable', label: 'Timetable', icon: '◷', roles: ['admin'] },
  { to: '/cover', label: 'Cover', icon: '⇄', roles: ['admin'] },
  { to: '/exams', label: 'Exams & results', icon: '✎', roles: ['admin'] },
  { to: '/grading', label: 'Grading scale', icon: '★', roles: ['admin'] },
  { to: '/calendar', label: 'School calendar', icon: '▤', roles: ['admin'] },
  { to: '/notices', label: 'Notice board', icon: '✉', roles: ['admin'] },
  { to: '/messages', label: 'Messages', icon: '✆', roles: ['admin'] },
  { section: 'School', to: '/canteen', label: 'Canteen items', icon: '☕', roles: ['admin'] },
  { to: '/help', label: 'Help guides', icon: '?', roles: ['admin', 'accountant'] },
  { to: '/audit', label: 'Audit log', icon: '⎘', roles: ['admin'] },
];

export default function Layout() {
  const user = session.user;
  const navigate = useNavigate();
  const logout = () => {
    session.clear();
    navigate('/login');
  };
  return (
    <div className="shell">
      <aside className="sidebar">
        <div className="brand">
          <span className="brand-mark">S</span>
          <span>School Admin</span>
        </div>
        <nav>
          {NAV.filter((n) => user && n.roles.includes(user.role)).map((n) => (
            <Fragment key={n.to}>
              {n.section && <div className="nav-section">{n.section}</div>}
              <NavLink to={n.to} end={n.to === '/'} className={({ isActive }) => (isActive ? 'active' : '')}>
                <span className="nav-icon" aria-hidden>{n.icon}</span>
                {n.label}
              </NavLink>
            </Fragment>
          ))}
        </nav>
        <div className="sidebar-foot">
          <div className="who">
            <strong>{user?.name}</strong>
            <span>{user?.role}</span>
          </div>
          <button className="btn btn-ghost btn-sm" onClick={logout}>Sign out</button>
        </div>
      </aside>
      <main className="content">
        <Outlet />
      </main>
    </div>
  );
}
