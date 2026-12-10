import Fastify, { type FastifyInstance, type FastifyRequest } from 'fastify';
import fastifyJwt from '@fastify/jwt';
import fastifyStatic from '@fastify/static';
import fastifyCors from '@fastify/cors';
import { existsSync } from 'node:fs';
import path from 'node:path';
import { ZodError } from 'zod';
import type { AppConfig } from './config.js';
import type { Db } from './db/pool.js';
import { HttpError, forbidden, notFound, unauthorized } from './lib/errors.js';
import authRoutes from './routes/auth.js';
import adminRoutes from './routes/admin.js';
import billingRoutes from './routes/billing.js';
import paymentRoutes from './routes/payments.js';
import cardRoutes from './routes/cards.js';
import walletRoutes from './routes/wallet.js';
import scanRoutes from './routes/scan.js';
import brandingRoutes from './routes/branding.js';
import parentRoutes from './routes/parent.js';
import academicsRoutes from './routes/academics.js';
import resultsRoutes from './routes/results.js';
import timetableRoutes from './routes/timetable.js';
import coverRoutes from './routes/cover.js';
import messageRoutes from './routes/messages.js';
import profileRoutes from './routes/profiles.js';
import helpRoutes from './routes/help.js';
import { MEDIA_DIR } from './lib/media.js';

export type Role = 'admin' | 'accountant' | 'teacher' | 'parent' | 'canteen' | 'gate';

export interface AuthUser {
  sub: string;
  schoolId: string;
  role: Role;
}

declare module '@fastify/jwt' {
  interface FastifyJWT {
    payload: AuthUser;
    user: AuthUser;
  }
}

declare module 'fastify' {
  interface FastifyInstance {
    db: Db;
    config: AppConfig;
    /** preHandler: require a logged-in user with one of the given roles. */
    requireRole: (...roles: Role[]) => (req: FastifyRequest) => Promise<void>;
    /** Throws unless the user may see this student (staff of the same school, or the student's guardian). */
    assertStudentAccess: (user: AuthUser, studentId: string) => Promise<{ familyId: string }>;
  }
  interface FastifyRequest {
    rawBody?: string;
  }
}

export const STAFF: Role[] = ['admin', 'accountant', 'teacher'];

export async function buildApp(config: AppConfig, db: Db, opts: { logger?: boolean; portalDir?: string } = {}): Promise<FastifyInstance> {
  const app = Fastify({ logger: opts.logger ?? false, bodyLimit: 1_000_000 });
  app.decorate('db', db);
  app.decorate('config', config);

  // Keep the raw JSON body so payment webhooks can verify their HMAC signature.
  app.addContentTypeParser('application/json', { parseAs: 'string' }, (req, body, done) => {
    req.rawBody = body as string;
    if (!body) return done(null, {});
    try {
      done(null, JSON.parse(body as string));
    } catch {
      done(new HttpError(400, 'invalid_json', 'Body is not valid JSON'), undefined);
    }
  });

  // Browsers only: lets the parent app's web build (and local development) call the API.
  // Phone apps are not affected by CORS. Comma-separated list, e.g. "https://parents.school.pk".
  const corsOrigins = (process.env.CORS_ORIGINS ?? '').split(',').map((o) => o.trim()).filter(Boolean);
  if (corsOrigins.length) await app.register(fastifyCors, { origin: corsOrigins, methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'] });

  await app.register(fastifyJwt, { secret: config.jwtSecret, sign: { expiresIn: '12h' } });

  app.decorate('requireRole', (...roles: Role[]) => async (req: FastifyRequest) => {
    try {
      await req.jwtVerify();
    } catch {
      throw unauthorized();
    }
    if (roles.length && !roles.includes(req.user.role)) throw forbidden();
  });

  app.decorate('assertStudentAccess', async (user: AuthUser, studentId: string) => {
    const { rows } = await db.query<{ family_id: string; school_id: string }>(
      'SELECT family_id, school_id FROM students WHERE id = $1',
      [studentId],
    );
    const s = rows[0];
    if (!s || s.school_id !== user.schoolId) throw notFound('Student');
    if (user.role === 'parent') {
      const g = await db.query('SELECT 1 FROM family_guardians WHERE family_id = $1 AND user_id = $2', [
        s.family_id,
        user.sub,
      ]);
      if (!g.rowCount) throw notFound('Student');
    } else if (!STAFF.includes(user.role)) {
      throw forbidden();
    }
    return { familyId: s.family_id };
  });

  app.setErrorHandler((err, req, reply) => {
    if (err instanceof ZodError) {
      return reply.status(400).send({ error: 'validation_error', message: 'Invalid request', details: err.issues });
    }
    if (err instanceof HttpError) {
      return reply.status(err.statusCode).send({ error: err.code, message: err.message, details: err.details });
    }
    const pgCode = (err as { code?: string }).code;
    if (pgCode === '23505') return reply.status(409).send({ error: 'conflict', message: 'Record already exists' });
    if (pgCode === '23503') return reply.status(400).send({ error: 'invalid_reference', message: 'Referenced record does not exist' });
    if (pgCode === '22P02') return reply.status(400).send({ error: 'invalid_input', message: 'Malformed identifier or value' });
    const status = (err as { statusCode?: number }).statusCode;
    if (status && status < 500) return reply.status(status).send({ error: 'bad_request', message: (err as Error).message });
    req.log.error(err);
    return reply.status(500).send({ error: 'internal', message: 'Something went wrong' });
  });

  app.get('/health', async () => {
    await db.query('SELECT 1');
    return { ok: true };
  });

  // All API routes live under /api so the admin portal can be served from the same origin.
  await app.register(
    async (api) => {
      await api.register(authRoutes);
      await api.register(adminRoutes);
      await api.register(billingRoutes);
      await api.register(paymentRoutes);
      await api.register(cardRoutes);
      await api.register(walletRoutes);
      await api.register(scanRoutes);
      await api.register(brandingRoutes);
      await api.register(parentRoutes);
      await api.register(academicsRoutes);
      await api.register(resultsRoutes);
      await api.register(timetableRoutes);
      await api.register(coverRoutes);
      await api.register(messageRoutes);
      await api.register(profileRoutes);
      await api.register(helpRoutes);
    },
    { prefix: '/api' },
  );

  // Help videos and other files that ship with the server.
  if (existsSync(MEDIA_DIR)) {
    await app.register(fastifyStatic, { root: MEDIA_DIR, prefix: '/media/', decorateReply: false, maxAge: '7d' });
  }

  // Serve the built admin portal (single-page app) if it is present.
  if (opts.portalDir && existsSync(path.join(opts.portalDir, 'index.html'))) {
    await app.register(fastifyStatic, { root: opts.portalDir });
    app.setNotFoundHandler((req, reply) => {
      // Client-side routes (/families/123) get the app shell; missing files (/assets/x.js) get a real 404.
      const pathname = req.url.split('?')[0];
      if (req.method === 'GET' && !pathname.startsWith('/api/') && !path.extname(pathname)) {
        return reply.sendFile('index.html');
      }
      return reply.status(404).send({ error: 'not_found', message: 'Route not found' });
    });
  }
  return app;
}
