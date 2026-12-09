-- Student profiles: personal details (kept by the office), health (kept by parents and the office)
-- and the family's emergency contacts, including who may collect the children from school.

ALTER TABLE students
  ADD COLUMN gender              TEXT CHECK (gender IN ('male', 'female')),
  ADD COLUMN blood_group         TEXT CHECK (blood_group IN ('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-')),
  ADD COLUMN b_form_no           TEXT,          -- NADRA child registration (B-Form)
  ADD COLUMN home_address        TEXT,
  ADD COLUMN previous_school     TEXT,
  ADD COLUMN medical_conditions  TEXT,          -- e.g. asthma, uses an inhaler
  ADD COLUMN medications         TEXT,
  ADD COLUMN doctor_name         TEXT,
  ADD COLUMN doctor_phone        TEXT,
  ADD COLUMN profile_updated_at  TIMESTAMPTZ,
  ADD COLUMN profile_updated_by  UUID REFERENCES users(id);

-- One list per family: it applies to all the brothers and sisters.
CREATE TABLE emergency_contacts (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  family_id   UUID NOT NULL REFERENCES families(id) ON DELETE CASCADE,
  name        TEXT NOT NULL,
  relation    TEXT NOT NULL,
  phone       TEXT NOT NULL,
  can_collect BOOLEAN NOT NULL DEFAULT false,   -- allowed to take the children home
  position    INT NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX emergency_contacts_family_idx ON emergency_contacts(family_id, position);
