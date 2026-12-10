-- Help centre: short guides with a video for parents and staff.
-- The standard guides ship with the app (src/domain/helpGuides.ts); a school can swap in its own
-- video or hide one, and add guides of its own (for example "Our school uniform" or "Bus routes").

CREATE TABLE help_guide_settings (
  school_id   UUID NOT NULL REFERENCES schools(id),
  slug        TEXT NOT NULL,                  -- a built-in guide
  video_url   TEXT,                           -- the school's own video instead of the standard one
  hidden      BOOLEAN NOT NULL DEFAULT false,
  updated_by  UUID REFERENCES users(id),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (school_id, slug)
);

CREATE TABLE help_guides (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id   UUID NOT NULL REFERENCES schools(id),
  audience    TEXT NOT NULL CHECK (audience IN ('parent', 'teacher', 'gate', 'canteen', 'office')),
  topic       TEXT NOT NULL,
  title       TEXT NOT NULL,
  summary     TEXT,
  steps       JSONB NOT NULL DEFAULT '[]',    -- ["Open the Fees tab", ...]
  video_url   TEXT,
  hidden      BOOLEAN NOT NULL DEFAULT false,
  created_by  UUID REFERENCES users(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX help_guides_school_idx ON help_guides(school_id, audience);

-- "Was this helpful?" One answer per person per guide; the office sees the totals.
CREATE TABLE help_feedback (
  school_id   UUID NOT NULL REFERENCES schools(id),
  guide_key   TEXT NOT NULL,                  -- built-in slug or custom guide id
  user_id     UUID NOT NULL REFERENCES users(id),
  helpful     BOOLEAN NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (guide_key, user_id)
);
CREATE INDEX help_feedback_school_idx ON help_feedback(school_id, guide_key);
