-- Each school may set its own grading scale; NULL means the board scale (A1 from 80%, pass from 33%).
ALTER TABLE schools ADD COLUMN grading_scale JSONB;
ALTER TABLE schools ADD COLUMN pass_percent NUMERIC(5,2) NOT NULL DEFAULT 33 CHECK (pass_percent >= 0 AND pass_percent <= 100);
