import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { verifySecret } from '../lib/password.js';
import { unauthorized } from '../lib/errors.js';
import type { Role } from '../app.js';

const Login = z.object({
  schoolId: z.uuid(),
  email: z.email().transform((e) => e.toLowerCase()),
  password: z.string().min(1),
});

export default async function authRoutes(app: FastifyInstance) {
  app.post('/auth/login', async (req) => {
    const body = Login.parse(req.body);
    const { rows } = await app.db.query<{ id: string; role: Role; password_hash: string; full_name: string; is_active: boolean }>(
      'SELECT id, role, password_hash, full_name, is_active FROM users WHERE school_id = $1 AND email = $2',
      [body.schoolId, body.email],
    );
    const u = rows[0];
    // Same error for unknown user and wrong password, so accounts cannot be enumerated.
    if (!u || !u.is_active || !(await verifySecret(body.password, u.password_hash))) {
      throw unauthorized('Invalid email or password');
    }
    const token = app.jwt.sign({ sub: u.id, schoolId: body.schoolId, role: u.role });
    return { token, user: { id: u.id, name: u.full_name, role: u.role } };
  });

  /**
   * Which school the login page should use. Single-school installs (or DEFAULT_SCHOOL_ID set)
   * get it pre-filled; multi-school installs return null and the login form asks for a school ID.
   */
  app.get('/auth/config', async () => {
    const preset = process.env.DEFAULT_SCHOOL_ID;
    const { rows } = preset
      ? await app.db.query<{ id: string; name: string }>('SELECT id, name FROM schools WHERE id = $1', [preset])
      : await app.db.query<{ id: string; name: string }>('SELECT id, name FROM schools ORDER BY created_at LIMIT 2');
    return rows.length === 1 ? { schoolId: rows[0].id, schoolName: rows[0].name } : { schoolId: null, schoolName: null };
  });

  app.get('/auth/me', { preHandler: app.requireRole() }, async (req) => {
    const { rows } = await app.db.query('SELECT id, email, full_name, role, phone FROM users WHERE id = $1', [req.user.sub]);
    return rows[0];
  });
}
