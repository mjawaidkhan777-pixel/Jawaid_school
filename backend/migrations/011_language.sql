-- Each user's app language. Alerts are written in English and, where there is one, Urdu;
-- people who chose Urdu are shown (and later pushed) the Urdu text.
ALTER TABLE users ADD COLUMN language TEXT NOT NULL DEFAULT 'en' CHECK (language IN ('en', 'ur'));

ALTER TABLE notifications
  ADD COLUMN title_ur TEXT,
  ADD COLUMN body_ur  TEXT;
