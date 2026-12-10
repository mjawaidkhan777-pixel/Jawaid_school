-- Class timetables.

-- The school's bell schedule, set day by day so a short Friday or a Saturday half-day fits.
-- A day with no bells is not a school day. Periods are numbered 1, 2, 3 ... in order, breaks included.
CREATE TABLE timetable_bells (
  school_id   UUID NOT NULL REFERENCES schools(id),
  weekday     SMALLINT NOT NULL CHECK (weekday BETWEEN 1 AND 7),   -- ISO: 1 = Monday ... 7 = Sunday
  position    SMALLINT NOT NULL CHECK (position BETWEEN 1 AND 20),
  label       TEXT,                                               -- e.g. "Break", "Assembly"; NULL = "Period n"
  starts_at   TIME NOT NULL,
  ends_at     TIME NOT NULL CHECK (ends_at > starts_at),
  is_break    BOOLEAN NOT NULL DEFAULT false,
  PRIMARY KEY (school_id, weekday, position)
);

-- What a class has in each period. Teachers cannot be in two classes at once.
CREATE TABLE timetable_slots (
  school_id   UUID NOT NULL,
  class_id    UUID NOT NULL REFERENCES classes(id) ON DELETE CASCADE,
  weekday     SMALLINT NOT NULL,
  position    SMALLINT NOT NULL,
  subject     TEXT NOT NULL,
  teacher_id  UUID REFERENCES users(id) ON DELETE SET NULL,
  room        TEXT,
  updated_by  UUID REFERENCES users(id),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (class_id, weekday, position),
  FOREIGN KEY (school_id, weekday, position) REFERENCES timetable_bells(school_id, weekday, position) ON DELETE CASCADE
);
CREATE UNIQUE INDEX timetable_teacher_once ON timetable_slots(teacher_id, weekday, position) WHERE teacher_id IS NOT NULL;
