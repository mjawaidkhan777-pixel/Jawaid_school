-- Academics, part 1: teachers' classes, class attendance, homework, notice board, school calendar.

-- Which teachers teach which class. The class teacher takes the daily register.
CREATE TABLE class_teachers (
  class_id          UUID NOT NULL REFERENCES classes(id) ON DELETE CASCADE,
  user_id           UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  is_class_teacher  BOOLEAN NOT NULL DEFAULT false,
  PRIMARY KEY (class_id, user_id)
);
CREATE INDEX class_teachers_user_idx ON class_teachers(user_id);

-- The daily register, one row per student per school day.
CREATE TABLE attendance_records (
  school_id   UUID NOT NULL REFERENCES schools(id),
  student_id  UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  class_id    UUID NOT NULL REFERENCES classes(id),
  day         DATE NOT NULL,
  status      TEXT NOT NULL CHECK (status IN ('present', 'absent', 'late', 'leave')),
  note        TEXT,
  marked_by   UUID REFERENCES users(id),
  marked_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (student_id, day)
);
CREATE INDEX attendance_class_day_idx ON attendance_records(class_id, day);

CREATE TABLE homework (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id   UUID NOT NULL REFERENCES schools(id),
  class_id    UUID NOT NULL REFERENCES classes(id) ON DELETE CASCADE,
  subject     TEXT NOT NULL,
  title       TEXT NOT NULL,
  details     TEXT,
  assigned_on DATE NOT NULL,
  due_on      DATE NOT NULL CHECK (due_on >= assigned_on),
  created_by  UUID REFERENCES users(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX homework_class_due_idx ON homework(class_id, due_on DESC);

-- Notice board. class_id NULL = the whole school.
CREATE TABLE notices (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id   UUID NOT NULL REFERENCES schools(id),
  class_id    UUID REFERENCES classes(id) ON DELETE CASCADE,
  title       TEXT NOT NULL,
  body        TEXT NOT NULL,
  pinned      BOOLEAN NOT NULL DEFAULT false,
  created_by  UUID REFERENCES users(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX notices_school_idx ON notices(school_id, created_at DESC);

-- School calendar: holidays, exams, events, parent-teacher meetings.
CREATE TABLE calendar_events (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id   UUID NOT NULL REFERENCES schools(id),
  title       TEXT NOT NULL,
  kind        TEXT NOT NULL CHECK (kind IN ('holiday', 'exam', 'event', 'meeting')),
  starts_on   DATE NOT NULL,
  ends_on     DATE NOT NULL CHECK (ends_on >= starts_on),
  details     TEXT,
  created_by  UUID REFERENCES users(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX calendar_events_school_idx ON calendar_events(school_id, starts_on);
