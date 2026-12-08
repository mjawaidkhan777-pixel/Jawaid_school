-- Academics, part 2: exams, marks, report cards, syllabus.

-- An exam for the whole school, e.g. "First term 2026". Parents see results once it is published.
CREATE TABLE exams (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id     UUID NOT NULL REFERENCES schools(id),
  name          TEXT NOT NULL,
  starts_on     DATE NOT NULL,
  ends_on       DATE NOT NULL CHECK (ends_on >= starts_on),
  published_at  TIMESTAMPTZ,
  published_by  UUID REFERENCES users(id),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX exams_school_idx ON exams(school_id, starts_on DESC);

-- One paper per subject per class.
CREATE TABLE exam_papers (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  exam_id     UUID NOT NULL REFERENCES exams(id) ON DELETE CASCADE,
  class_id    UUID NOT NULL REFERENCES classes(id) ON DELETE CASCADE,
  subject     TEXT NOT NULL,
  max_marks   NUMERIC(6,2) NOT NULL CHECK (max_marks > 0),
  pass_marks  NUMERIC(6,2) CHECK (pass_marks >= 0 AND pass_marks <= max_marks),
  held_on     DATE,
  created_by  UUID REFERENCES users(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX exam_papers_subject_uq ON exam_papers(exam_id, class_id, lower(subject));

CREATE TABLE exam_marks (
  paper_id    UUID NOT NULL REFERENCES exam_papers(id) ON DELETE CASCADE,
  student_id  UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  obtained    NUMERIC(6,2) CHECK (obtained >= 0),
  absent      BOOLEAN NOT NULL DEFAULT false,
  remark      TEXT,
  entered_by  UUID REFERENCES users(id),
  entered_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (paper_id, student_id),
  CHECK (absent OR obtained IS NOT NULL)
);

-- The class teacher's comment on the report card.
CREATE TABLE report_remarks (
  exam_id     UUID NOT NULL REFERENCES exams(id) ON DELETE CASCADE,
  student_id  UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  remark      TEXT NOT NULL,
  written_by  UUID REFERENCES users(id),
  written_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (exam_id, student_id)
);

-- Syllabus: topics per class and subject; teachers tick them off as they are taught.
CREATE TABLE syllabus_topics (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id   UUID NOT NULL REFERENCES schools(id),
  class_id    UUID NOT NULL REFERENCES classes(id) ON DELETE CASCADE,
  subject     TEXT NOT NULL,
  title       TEXT NOT NULL,
  term        TEXT,                -- e.g. "Mid-term", "Final"
  position    INT NOT NULL DEFAULT 0,
  done_on     DATE,
  created_by  UUID REFERENCES users(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX syllabus_class_idx ON syllabus_topics(class_id, subject, position);
