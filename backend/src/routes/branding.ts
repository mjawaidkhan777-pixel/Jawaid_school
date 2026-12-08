import type { FastifyInstance } from 'fastify';
import { z } from 'zod';
import { audit } from '../lib/events.js';
import { badRequest, notFound } from '../lib/errors.js';

const MAX_IMAGE_BYTES = 600_000;

/** Checks the file really is a PNG, JPEG or WebP image (by its first bytes) and not too big. */
export function decodeImage(dataBase64: string): { bytes: Buffer; type: string } {
  const bytes = Buffer.from(dataBase64, 'base64');
  if (bytes.length === 0) throw badRequest('image_empty', 'The image is empty');
  if (bytes.length > MAX_IMAGE_BYTES) throw badRequest('image_too_large', 'The image is too large (600 KB at most)');
  const hex = bytes.subarray(0, 12).toString('hex');
  const type = hex.startsWith('89504e47') ? 'image/png'
    : hex.startsWith('ffd8ff') ? 'image/jpeg'
    : hex.startsWith('52494646') && bytes.subarray(8, 12).toString() === 'WEBP' ? 'image/webp'
    : null;
  if (!type) throw badRequest('image_type', 'Use a PNG, JPEG or WebP image');
  return { bytes, type };
}

const Image = z.object({ dataBase64: z.string().min(10).max(900_000) });
const hex = z.string().regex(/^#[0-9A-Fa-f]{6}$/, 'Use a colour like #0B6E5F');

type SchoolRow = {
  id: string; name: string; short_name: string | null; motto: string | null; brand_color: string;
  phone: string | null; email: string | null; address: string | null; logo_updated_at: Date | null;
};

/** What the apps need to look like this school. Public: shown on the login screen. */
export function branding(s: SchoolRow) {
  return {
    schoolId: s.id,
    schoolName: s.name,
    shortName: s.short_name,
    motto: s.motto,
    brandColor: s.brand_color,
    phone: s.phone,
    email: s.email,
    address: s.address,
    logoUrl: s.logo_updated_at ? `/schools/${s.id}/logo?v=${s.logo_updated_at.getTime()}` : null,
  };
}

export const SCHOOL_COLUMNS = 'id, name, short_name, motto, brand_color, phone, email, address, logo_updated_at';

export default async function brandingRoutes(app: FastifyInstance) {
  const admin = { preHandler: app.requireRole('admin') };

  app.get('/schools/:id/logo', async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    const { rows } = await app.db.query<{ logo: Buffer | null; logo_type: string | null }>('SELECT logo, logo_type FROM schools WHERE id = $1', [id]);
    if (!rows[0]?.logo) throw notFound('Logo');
    // The URL changes when the logo changes, so it can be cached for long.
    return reply.type(rows[0].logo_type!).header('cache-control', 'public, max-age=31536000, immutable').send(rows[0].logo);
  });

  app.get('/settings/school', admin, async (req) => {
    const { rows } = await app.db.query<SchoolRow>(`SELECT ${SCHOOL_COLUMNS} FROM schools WHERE id = $1`, [req.user.schoolId]);
    return branding(rows[0]);
  });

  app.put('/settings/school', admin, async (req) => {
    const b = z.object({
      name: z.string().trim().min(3).max(120),
      shortName: z.string().trim().max(40).nullable().optional(),
      motto: z.string().trim().max(120).nullable().optional(),
      brandColor: hex,
      phone: z.string().trim().max(40).nullable().optional(),
      email: z.email().nullable().optional().or(z.literal('').transform(() => null)),
      address: z.string().trim().max(300).nullable().optional(),
    }).parse(req.body);
    const { rows } = await app.db.query<SchoolRow>(
      `UPDATE schools SET name = $2, short_name = NULLIF($3, ''), motto = NULLIF($4, ''), brand_color = $5,
              phone = NULLIF($6, ''), email = NULLIF($7, ''), address = NULLIF($8, '')
        WHERE id = $1 RETURNING ${SCHOOL_COLUMNS}`,
      [req.user.schoolId, b.name, b.shortName ?? '', b.motto ?? '', b.brandColor, b.phone ?? '', b.email ?? '', b.address ?? ''],
    );
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'school.profile', entity: 'schools', entityId: req.user.schoolId, after: b });
    return branding(rows[0]);
  });

  app.put('/settings/school/logo', admin, async (req) => {
    const img = decodeImage(Image.parse(req.body).dataBase64);
    const { rows } = await app.db.query<SchoolRow>(
      `UPDATE schools SET logo = $2, logo_type = $3, logo_updated_at = now() WHERE id = $1 RETURNING ${SCHOOL_COLUMNS}`,
      [req.user.schoolId, img.bytes, img.type],
    );
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'school.logo', entity: 'schools', entityId: req.user.schoolId });
    return branding(rows[0]);
  });

  // ------------------------------------------------------------ student photos
  app.put('/students/:id/photo', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await app.assertStudentAccess(req.user, id);
    const img = decodeImage(Image.parse(req.body).dataBase64);
    const { rows } = await app.db.query<{ updated_at: Date }>(
      `INSERT INTO student_photos (student_id, content, content_type) VALUES ($1,$2,$3)
       ON CONFLICT (student_id) DO UPDATE SET content = EXCLUDED.content, content_type = EXCLUDED.content_type, updated_at = now()
       RETURNING updated_at`,
      [id, img.bytes, img.type],
    );
    const photoUrl = `/students/${id}/photo?v=${rows[0].updated_at.getTime()}`;
    await app.db.query('UPDATE students SET photo_url = $2 WHERE id = $1', [id, photoUrl]);
    await audit(app.db, { schoolId: req.user.schoolId, actorId: req.user.sub, action: 'student.photo', entity: 'students', entityId: id });
    return { photoUrl };
  });

  app.delete('/students/:id/photo', admin, async (req) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    await app.assertStudentAccess(req.user, id);
    await app.db.query('DELETE FROM student_photos WHERE student_id = $1', [id]);
    await app.db.query('UPDATE students SET photo_url = NULL WHERE id = $1', [id]);
    return { photoUrl: null };
  });

  /**
   * Photos need a login: parents see only their own children, staff their school's.
   * Gate and canteen staff may see photos (to check the card belongs to the child) but no other records.
   */
  app.get('/students/:id/photo', { preHandler: app.requireRole() }, async (req, reply) => {
    const { id } = z.object({ id: z.uuid() }).parse(req.params);
    if (req.user.role === 'gate' || req.user.role === 'canteen') {
      const own = await app.db.query('SELECT 1 FROM students WHERE id = $1 AND school_id = $2', [id, req.user.schoolId]);
      if (!own.rowCount) throw notFound('Student');
    } else {
      await app.assertStudentAccess(req.user, id);
    }
    const { rows } = await app.db.query<{ content: Buffer; content_type: string }>('SELECT content, content_type FROM student_photos WHERE student_id = $1', [id]);
    if (!rows[0]) throw notFound('Photo');
    return reply.type(rows[0].content_type).header('cache-control', 'private, max-age=86400').send(rows[0].content);
  });
}
