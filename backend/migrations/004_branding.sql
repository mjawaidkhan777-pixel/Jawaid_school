-- Each school's own look in the apps, and student photos.
ALTER TABLE schools ADD COLUMN short_name TEXT;
ALTER TABLE schools ADD COLUMN motto TEXT;
ALTER TABLE schools ADD COLUMN brand_color TEXT NOT NULL DEFAULT '#0B6E5F' CHECK (brand_color ~ '^#[0-9A-Fa-f]{6}$');
ALTER TABLE schools ADD COLUMN phone TEXT;
ALTER TABLE schools ADD COLUMN email TEXT;
ALTER TABLE schools ADD COLUMN address TEXT;
ALTER TABLE schools ADD COLUMN logo BYTEA;
ALTER TABLE schools ADD COLUMN logo_type TEXT;
ALTER TABLE schools ADD COLUMN logo_updated_at TIMESTAMPTZ;

-- students.photo_url holds the API path of the photo (e.g. /students/<id>/photo?v=…), served with login only.
CREATE TABLE student_photos (
  student_id   UUID PRIMARY KEY REFERENCES students(id),
  content      BYTEA NOT NULL,
  content_type TEXT NOT NULL,
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
