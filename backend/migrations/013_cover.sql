-- Cover for absent teachers.

-- A teacher away from school: whole days, or only some periods (e.g. leaving after the break).
CREATE TABLE teacher_absences (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id   UUID NOT NULL REFERENCES schools(id),
  teacher_id  UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  starts_on   DATE NOT NULL,
  ends_on     DATE NOT NULL CHECK (ends_on >= starts_on),
  periods     SMALLINT[],                  -- NULL = the whole day
  reason      TEXT,
  created_by  UUID REFERENCES users(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX teacher_absences_dates ON teacher_absences(school_id, starts_on, ends_on);

-- Who takes a lesson on a given date while its own teacher is away.
CREATE TABLE lesson_covers (
  school_id         UUID NOT NULL REFERENCES schools(id),
  date              DATE NOT NULL,
  class_id          UUID NOT NULL REFERENCES classes(id) ON DELETE CASCADE,
  position          SMALLINT NOT NULL,
  absent_teacher_id UUID REFERENCES users(id) ON DELETE SET NULL,
  cover_teacher_id  UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  note              TEXT,
  created_by        UUID REFERENCES users(id),
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (class_id, date, position)
);
-- One cover teacher cannot be in two classes at once.
CREATE UNIQUE INDEX lesson_covers_teacher_once ON lesson_covers(cover_teacher_id, date, position);
CREATE INDEX lesson_covers_school_date ON lesson_covers(school_id, date);
