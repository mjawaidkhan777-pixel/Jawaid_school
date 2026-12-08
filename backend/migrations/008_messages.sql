-- Parent–teacher messages. One conversation per child and teacher; every guardian of the
-- child's family sees it. Messages are never deleted, and the school office can read them.

CREATE TABLE conversations (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id        UUID NOT NULL REFERENCES schools(id),
  student_id       UUID NOT NULL REFERENCES students(id) ON DELETE CASCADE,
  teacher_id       UUID NOT NULL REFERENCES users(id),
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_message_at  TIMESTAMPTZ,
  UNIQUE (student_id, teacher_id)
);
CREATE INDEX conversations_teacher_idx ON conversations(teacher_id, last_message_at DESC);
CREATE INDEX conversations_school_idx ON conversations(school_id, last_message_at DESC);

CREATE TABLE messages (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  conversation_id  UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  sender_id        UUID NOT NULL REFERENCES users(id),
  body             TEXT NOT NULL CHECK (char_length(body) BETWEEN 1 AND 2000),
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX messages_conversation_idx ON messages(conversation_id, created_at);

-- How far each person has read. Unread = messages from someone else after last_read_at.
CREATE TABLE conversation_reads (
  conversation_id  UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
  user_id          UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  last_read_at     TIMESTAMPTZ NOT NULL,
  PRIMARY KEY (conversation_id, user_id)
);
