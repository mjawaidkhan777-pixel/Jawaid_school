import type { FastifyInstance, FastifyRequest } from 'fastify';
import { z } from 'zod';
import { audit } from '../lib/events.js';
import { notFound } from '../lib/errors.js';
import { standardHelpVideo } from '../lib/media.js';
import { AUDIENCES, BUILT_IN_BY_SLUG, BUILT_IN_GUIDES, type Audience } from '../domain/helpGuides.js';
import { GUIDES_UR, TOPIC_UR } from '../domain/helpGuidesUr.js';
import { langFromHeader, type Lang } from '../lib/urdu.js';
import type { AuthUser, Role } from '../app.js';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** A video link: a web address (YouTube, Vimeo, Google Drive…) or one of the server's own files. */
const videoUrl = z
  .string()
  .trim()
  .max(500)
  .nullable()
  .transform((v) => (v ? v : null))
  .refine((v) => v === null || /^https:\/\/[^\s]+$/i.test(v) || /^\/media\/[\w./-]+$/.test(v), 'Paste a link that starts with https://');

const guideBody = z.object({
  audience: z.enum(AUDIENCES as [Audience, ...Audience[]]),
  topic: z.string().trim().min(1).max(40),
  title: z.string().trim().min(3).max(100),
  summary: z.string().trim().max(200).nullable().optional().transform((v) => (v ? v : null)),
  steps: z.array(z.string().trim().min(1).max(300)).max(12),
  videoUrl: videoUrl.optional().transform((v) => v ?? null),
  hidden: z.boolean().optional().default(false),
}).refine((g) => g.steps.length > 0 || g.videoUrl, { message: 'Add at least one step or a video', path: ['steps'] });

const OFFICE: Role[] = ['admin', 'accountant'];

/**
 * Which guides a person sees: their own role's (teachers also scan at the gate).
 * The office sees, and manages, every guide.
 */
function audiencesFor(role: Role): Audience[] {
  switch (role) {
    case 'parent': return ['parent'];
    case 'teacher': return ['teacher', 'gate'];
    case 'gate': return ['gate'];
    case 'canteen': return ['canteen'];
    default: return AUDIENCES;
  }
}

/**
 * Help centre: short step-by-step guides, most with a video, for each kind of user.
 * The standard guides ship with the app; the school can use its own video, hide a guide or add
 * guides of its own. People can say whether a guide helped, so the office knows what to improve.
 */
export default async function helpRoutes(app: FastifyInstance) {
  const anyone = { preHandler: app.requireRole() };

  /** The language the app asked for, or else the person's saved choice. */
  async function languageOf(req: FastifyRequest): Promise<Lang> {
    const h = req.headers['accept-language'];
    if (h) return langFromHeader(h);
    const { rows } = await app.db.query<{ language: Lang }>('SELECT language FROM users WHERE id = $1', [req.user.sub]);
    return rows[0]?.language ?? 'en';
  }
  const office = { preHandler: app.requireRole(...OFFICE) };

  async function listFor(user: AuthUser, opts: { audience?: Audience; includeHidden: boolean; lang?: Lang }) {
    const isOffice = OFFICE.includes(user.role);
    let audiences = audiencesFor(user.role);
    if (opts.audience) audiences = audiences.filter((a) => a === opts.audience);
    const [settings, custom, feedback] = await Promise.all([
      app.db.query<{ slug: string; video_url: string | null; hidden: boolean }>(
        'SELECT slug, video_url, hidden FROM help_guide_settings WHERE school_id = $1',
        [user.schoolId],
      ),
      app.db.query(
        `SELECT id, audience, topic, title, summary, steps, video_url, hidden, updated_at
           FROM help_guides WHERE school_id = $1 AND audience = ANY($2) ORDER BY created_at`,
        [user.schoolId, audiences],
      ),
      app.db.query<{ guide_key: string; yes: number; no: number; mine: boolean | null }>(
        `SELECT guide_key, count(*) FILTER (WHERE helpful)::int AS yes, count(*) FILTER (WHERE NOT helpful)::int AS no,
                bool_or(helpful) FILTER (WHERE user_id = $2) AS mine
           FROM help_feedback WHERE school_id = $1 GROUP BY guide_key`,
        [user.schoolId, user.sub],
      ),
    ]);
    const setting = new Map(settings.rows.map((r) => [r.slug, r]));
    const votes = new Map(feedback.rows.map((r) => [r.guide_key, r]));
    const extra = (key: string) => {
      const v = votes.get(key);
      return {
        myAnswer: v?.mine ?? null,
        ...(isOffice ? { feedback: { helpful: v?.yes ?? 0, notHelpful: v?.no ?? 0 } } : {}),
      };
    };

    const guides = [
      ...BUILT_IN_GUIDES.filter((g) => audiences.includes(g.audience)).map((g) => {
        const s = setting.get(g.slug);
        const standard = standardHelpVideo(g.slug);
        const text = (opts.lang === 'ur' && GUIDES_UR[g.slug]) || g;
        return {
          key: g.slug,
          builtIn: true,
          audience: g.audience,
          // topicKey stays English so the apps can pick an icon and colour for it.
          topicKey: g.topic,
          topic: text.topic,
          title: text.title,
          summary: text.summary,
          steps: text.steps,
          videoUrl: s?.video_url ?? standard,
          standardVideoUrl: standard,
          ownVideo: !!s?.video_url,
          hidden: s?.hidden ?? false,
          ...extra(g.slug),
        };
      }),
      ...custom.rows.map((g) => ({
        key: g.id as string,
        builtIn: false,
        audience: g.audience as Audience,
        topicKey: g.topic as string,
        topic: (opts.lang === 'ur' && TOPIC_UR[g.topic as string]) || (g.topic as string),
        title: g.title as string,
        summary: g.summary as string | null,
        steps: g.steps as string[],
        videoUrl: g.video_url as string | null,
        standardVideoUrl: null,
        ownVideo: !!g.video_url,
        hidden: g.hidden as boolean,
        ...extra(g.id),
      })),
    ];
    return opts.includeHidden && isOffice ? guides : guides.filter((g) => !g.hidden);
  }

  app.get('/help', anyone, async (req) => {
    const q = z
      .object({ audience: z.enum(AUDIENCES as [Audience, ...Audience[]]).optional(), all: z.enum(['0', '1']).optional() })
      .parse(req.query);
    return { guides: await listFor(req.user, { audience: q.audience, includeHidden: q.all === '1', lang: await languageOf(req) }) };
  });

  /** The school's own video for a standard guide (null goes back to the standard one), or hide it. */
  app.put('/help/builtin/:slug', office, async (req) => {
    const { slug } = req.params as { slug: string };
    if (!BUILT_IN_BY_SLUG.has(slug)) throw notFound('Guide');
    const body = z.object({ videoUrl: videoUrl.optional(), hidden: z.boolean().optional() }).parse(req.body);
    const { rows } = await app.db.query(
      `INSERT INTO help_guide_settings (school_id, slug, video_url, hidden, updated_by)
       VALUES ($1, $2, $3, COALESCE($4, false), $5)
       ON CONFLICT (school_id, slug) DO UPDATE SET
         video_url = CASE WHEN $6 THEN EXCLUDED.video_url ELSE help_guide_settings.video_url END,
         hidden = COALESCE($4, help_guide_settings.hidden),
         updated_by = EXCLUDED.updated_by, updated_at = now()
       RETURNING video_url, hidden`,
      [req.user.schoolId, slug, body.videoUrl ?? null, body.hidden ?? null, req.user.sub, body.videoUrl !== undefined],
    );
    await audit(app.db, {
      schoolId: req.user.schoolId,
      actorId: req.user.sub,
      action: 'help.guide_changed',
      entity: 'help_guide',
      entityId: null,
      after: { slug, ...rows[0] },
    });
    return { ok: true };
  });

  app.post('/help/guides', office, async (req, reply) => {
    const g = guideBody.parse(req.body);
    const { rows } = await app.db.query<{ id: string }>(
      `INSERT INTO help_guides (school_id, audience, topic, title, summary, steps, video_url, hidden, created_by)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9) RETURNING id`,
      [req.user.schoolId, g.audience, g.topic, g.title, g.summary, JSON.stringify(g.steps), g.videoUrl, g.hidden, req.user.sub],
    );
    await audit(app.db, {
      schoolId: req.user.schoolId,
      actorId: req.user.sub,
      action: 'help.guide_added',
      entity: 'help_guide',
      entityId: rows[0].id,
      after: g,
    });
    reply.status(201);
    return { id: rows[0].id };
  });

  app.put('/help/guides/:id', office, async (req) => {
    const { id } = req.params as { id: string };
    if (!UUID.test(id)) throw notFound('Guide');
    const g = guideBody.parse(req.body);
    const { rows } = await app.db.query(
      `UPDATE help_guides SET audience = $3, topic = $4, title = $5, summary = $6, steps = $7, video_url = $8,
              hidden = $9, updated_at = now()
        WHERE id = $1 AND school_id = $2 RETURNING id`,
      [id, req.user.schoolId, g.audience, g.topic, g.title, g.summary, JSON.stringify(g.steps), g.videoUrl, g.hidden],
    );
    if (!rows[0]) throw notFound('Guide');
    await audit(app.db, {
      schoolId: req.user.schoolId,
      actorId: req.user.sub,
      action: 'help.guide_changed',
      entity: 'help_guide',
      entityId: id,
      after: g,
    });
    return { ok: true };
  });

  app.delete('/help/guides/:id', office, async (req) => {
    const { id } = req.params as { id: string };
    if (!UUID.test(id)) throw notFound('Guide');
    const { rows } = await app.db.query(
      'DELETE FROM help_guides WHERE id = $1 AND school_id = $2 RETURNING title',
      [id, req.user.schoolId],
    );
    if (!rows[0]) throw notFound('Guide');
    await app.db.query('DELETE FROM help_feedback WHERE school_id = $1 AND guide_key = $2', [req.user.schoolId, id]);
    await audit(app.db, {
      schoolId: req.user.schoolId,
      actorId: req.user.sub,
      action: 'help.guide_removed',
      entity: 'help_guide',
      entityId: id,
      before: rows[0],
    });
    return { ok: true };
  });

  /** "Was this helpful?" Answering again changes the answer. */
  app.post('/help/:key/feedback', anyone, async (req) => {
    const { key } = req.params as { key: string };
    const { helpful } = z.object({ helpful: z.boolean() }).parse(req.body);
    const visible = await listFor(req.user, { includeHidden: false });
    if (!visible.some((g) => g.key === key)) throw notFound('Guide');
    await app.db.query(
      `INSERT INTO help_feedback (school_id, guide_key, user_id, helpful) VALUES ($1, $2, $3, $4)
       ON CONFLICT (guide_key, user_id) DO UPDATE SET helpful = EXCLUDED.helpful, created_at = now()`,
      [req.user.schoolId, key, req.user.sub, helpful],
    );
    return { ok: true };
  });
}
