-- School platform: initial schema.
-- Multi-tenant: every business table carries school_id.
-- Money is stored in minor units (paisa for PKR) as BIGINT.

CREATE TABLE schools (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name        TEXT NOT NULL,
  currency    TEXT NOT NULL DEFAULT 'PKR',
  timezone    TEXT NOT NULL DEFAULT 'Asia/Karachi',
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TYPE user_role AS ENUM ('admin', 'accountant', 'teacher', 'parent', 'canteen', 'gate');

CREATE TABLE users (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id      UUID NOT NULL REFERENCES schools(id),
  email          TEXT NOT NULL,
  full_name      TEXT NOT NULL,
  phone          TEXT,
  role           user_role NOT NULL,
  password_hash  TEXT NOT NULL,
  is_active      BOOLEAN NOT NULL DEFAULT true,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (school_id, email)
);

-- A family groups siblings. Siblings are linked by guardian CNIC / national ID.
CREATE TABLE families (
  id                       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id                UUID NOT NULL REFERENCES schools(id),
  family_code              TEXT NOT NULL,
  guardian_name            TEXT NOT NULL,
  guardian_national_id     TEXT NOT NULL,           -- CNIC in Pakistan
  guardian_phone           TEXT,
  -- Per-family override of the sibling discount (e.g. staff children, hardship).
  sibling_discount_override NUMERIC(10,2),
  sibling_discount_override_reason TEXT,
  created_at               TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (school_id, family_code),
  UNIQUE (school_id, guardian_national_id)
);

CREATE TABLE family_guardians (
  family_id  UUID NOT NULL REFERENCES families(id) ON DELETE CASCADE,
  user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  relation   TEXT NOT NULL DEFAULT 'guardian',
  PRIMARY KEY (family_id, user_id)
);

CREATE TABLE classes (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id  UUID NOT NULL REFERENCES schools(id),
  name       TEXT NOT NULL,
  level      INT NOT NULL,
  UNIQUE (school_id, name)
);

CREATE TYPE student_status AS ENUM ('active', 'left', 'graduated');

CREATE TABLE students (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id     UUID NOT NULL REFERENCES schools(id),
  family_id     UUID NOT NULL REFERENCES families(id),
  class_id      UUID REFERENCES classes(id),
  admission_no  TEXT NOT NULL,
  first_name    TEXT NOT NULL,
  last_name     TEXT NOT NULL,
  date_of_birth DATE NOT NULL,
  status        student_status NOT NULL DEFAULT 'active',
  admitted_on   DATE NOT NULL DEFAULT CURRENT_DATE,
  photo_url     TEXT,
  allergies     TEXT[] NOT NULL DEFAULT '{}',
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (school_id, admission_no)
);
CREATE INDEX students_family_idx ON students(family_id);

-- ---------------------------------------------------------------- fees

CREATE TABLE fee_types (
  id                         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id                  UUID NOT NULL REFERENCES schools(id),
  code                       TEXT NOT NULL,
  name                       TEXT NOT NULL,
  sibling_discount_applies   BOOLEAN NOT NULL DEFAULT false,
  UNIQUE (school_id, code)
);

CREATE TYPE fee_frequency AS ENUM ('monthly', 'one_time');

CREATE TABLE fee_structures (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id     UUID NOT NULL REFERENCES schools(id),
  class_id      UUID NOT NULL REFERENCES classes(id),
  fee_type_id   UUID NOT NULL REFERENCES fee_types(id),
  amount_minor  BIGINT NOT NULL CHECK (amount_minor >= 0),
  frequency     fee_frequency NOT NULL DEFAULT 'monthly',
  UNIQUE (class_id, fee_type_id)
);

-- Sibling discount policy is versioned: a new row takes effect from effective_from
-- and never changes invoices that were already generated.
CREATE TABLE sibling_discount_policies (
  id                     UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id              UUID NOT NULL REFERENCES schools(id),
  effective_from         DATE NOT NULL,
  enabled                BOOLEAN NOT NULL DEFAULT true,
  value_type             TEXT NOT NULL DEFAULT 'percent' CHECK (value_type IN ('percent', 'fixed')),
  -- percent (e.g. 15.00) or fixed amount in minor units, applied to every younger sibling
  default_value          NUMERIC(14,2) NOT NULL DEFAULT 15,
  -- optional per-position values: [2nd, 3rd, 4th-and-later...]; last entry repeats
  position_values        NUMERIC(14,2)[] NOT NULL DEFAULT '{}',
  full_fee_rule          TEXT NOT NULL DEFAULT 'eldest_by_age'
                           CHECK (full_fee_rule IN ('eldest_by_age', 'highest_fee')),
  stacking_rule          TEXT NOT NULL DEFAULT 'cap'
                           CHECK (stacking_rule IN ('cap', 'greater')),
  max_combined_percent   NUMERIC(5,2) NOT NULL DEFAULT 50,
  rounding_unit_minor    INT NOT NULL DEFAULT 100,   -- round discounts to whole rupees
  created_by             UUID REFERENCES users(id),
  created_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (school_id, effective_from)
);

CREATE TABLE scholarships (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id    UUID NOT NULL REFERENCES schools(id),
  student_id   UUID NOT NULL REFERENCES students(id),
  fee_type_id  UUID REFERENCES fee_types(id),        -- NULL = all fee types
  percent      NUMERIC(5,2) NOT NULL CHECK (percent > 0 AND percent <= 100),
  reason       TEXT NOT NULL,
  valid_from   DATE NOT NULL,
  valid_to     DATE
);

-- Numeric voucher numbers (bank / 1Bill consumer-number friendly): YYYYMM + 7 digits.
CREATE SEQUENCE voucher_seq;

CREATE TYPE invoice_status AS ENUM ('unpaid', 'partial', 'paid', 'void');

CREATE TABLE invoices (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id     UUID NOT NULL REFERENCES schools(id),
  family_id     UUID NOT NULL REFERENCES families(id),
  student_id    UUID NOT NULL REFERENCES students(id),
  period        DATE NOT NULL,                       -- first day of the billing month
  voucher_no    TEXT NOT NULL UNIQUE,
  status        invoice_status NOT NULL DEFAULT 'unpaid',
  due_date      DATE NOT NULL,
  total_minor   BIGINT NOT NULL,
  paid_minor    BIGINT NOT NULL DEFAULT 0,
  sibling_position INT NOT NULL,
  policy_id     UUID REFERENCES sibling_discount_policies(id),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (student_id, period)
);
CREATE INDEX invoices_family_idx ON invoices(family_id, period);

CREATE TABLE invoice_lines (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  invoice_id    UUID NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
  kind          TEXT NOT NULL CHECK (kind IN ('charge', 'sibling_discount', 'scholarship')),
  fee_type_id   UUID REFERENCES fee_types(id),
  description   TEXT NOT NULL,
  amount_minor  BIGINT NOT NULL                       -- negative for discounts
);

CREATE TABLE payments (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id     UUID NOT NULL REFERENCES schools(id),
  invoice_id    UUID REFERENCES invoices(id),
  topup_id      UUID,
  amount_minor  BIGINT NOT NULL CHECK (amount_minor > 0),
  method        TEXT NOT NULL,                        -- raast, 1bill, jazzcash, easypaisa, card, cash
  external_ref  TEXT NOT NULL,
  paid_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  recorded_by   UUID REFERENCES users(id),
  UNIQUE (method, external_ref)                       -- idempotent gateway callbacks
);

-- ---------------------------------------------------------------- QR cards & wallet

CREATE TABLE id_cards (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id   UUID NOT NULL REFERENCES schools(id),
  student_id  UUID NOT NULL REFERENCES students(id),
  status      TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'revoked')),
  issued_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  revoked_at  TIMESTAMPTZ,
  revoke_reason TEXT
);
CREATE UNIQUE INDEX id_cards_one_active ON id_cards(student_id) WHERE status = 'active';

CREATE TABLE wallets (
  student_id           UUID PRIMARY KEY REFERENCES students(id),
  school_id            UUID NOT NULL REFERENCES schools(id),
  balance_minor        BIGINT NOT NULL DEFAULT 0,
  daily_limit_minor    BIGINT,                         -- NULL = no limit
  pin_hash             TEXT,
  pin_threshold_minor  BIGINT,                         -- PIN needed above this amount
  blocked_categories   TEXT[] NOT NULL DEFAULT '{}',
  blocked_item_ids     UUID[] NOT NULL DEFAULT '{}',
  updated_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE pos_items (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id    UUID NOT NULL REFERENCES schools(id),
  name         TEXT NOT NULL,
  category     TEXT NOT NULL,
  price_minor  BIGINT NOT NULL CHECK (price_minor >= 0),
  allergens    TEXT[] NOT NULL DEFAULT '{}',
  is_active    BOOLEAN NOT NULL DEFAULT true
);

CREATE TABLE wallet_topups (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id     UUID NOT NULL REFERENCES schools(id),
  student_id    UUID NOT NULL REFERENCES students(id),
  reference     TEXT NOT NULL UNIQUE,
  amount_minor  BIGINT NOT NULL CHECK (amount_minor > 0),
  status        TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'completed', 'failed')),
  requested_by  UUID REFERENCES users(id),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  completed_at  TIMESTAMPTZ
);

ALTER TABLE payments ADD CONSTRAINT payments_topup_fk FOREIGN KEY (topup_id) REFERENCES wallet_topups(id);

CREATE TABLE wallet_transactions (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id      UUID NOT NULL REFERENCES schools(id),
  student_id     UUID NOT NULL REFERENCES students(id),
  type           TEXT NOT NULL CHECK (type IN ('topup', 'purchase', 'refund', 'adjustment')),
  amount_minor   BIGINT NOT NULL,                      -- signed: purchases negative
  balance_after  BIGINT NOT NULL,
  items          JSONB,
  card_id        UUID REFERENCES id_cards(id),
  device_id      TEXT,
  client_txn_id  TEXT,                                 -- idempotency for POS / offline sync
  offline        BOOLEAN NOT NULL DEFAULT false,
  flagged        TEXT,                                 -- e.g. 'overdraft' for offline purchases
  occurred_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (school_id, client_txn_id)
);
CREATE INDEX wallet_tx_student_idx ON wallet_transactions(student_id, occurred_at);

-- ---------------------------------------------------------------- attendance & notifications

CREATE TABLE scan_events (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id   UUID NOT NULL REFERENCES schools(id),
  student_id  UUID NOT NULL REFERENCES students(id),
  card_id     UUID NOT NULL REFERENCES id_cards(id),
  kind        TEXT NOT NULL CHECK (kind IN ('gate_in', 'gate_out', 'bus_board', 'bus_alight', 'library', 'exam_entry')),
  location    TEXT,
  device_id   TEXT,
  scanned_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX scan_events_student_idx ON scan_events(student_id, scanned_at);

CREATE TABLE notifications (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id   UUID NOT NULL REFERENCES schools(id),
  user_id     UUID NOT NULL REFERENCES users(id),
  category    TEXT NOT NULL,
  title       TEXT NOT NULL,
  body        TEXT NOT NULL,
  data        JSONB,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  read_at     TIMESTAMPTZ,
  pushed_at   TIMESTAMPTZ                               -- set by the push worker (outbox)
);
CREATE INDEX notifications_user_idx ON notifications(user_id, created_at DESC);

CREATE TABLE audit_log (
  id          BIGSERIAL PRIMARY KEY,
  school_id   UUID NOT NULL REFERENCES schools(id),
  actor_id    UUID REFERENCES users(id),
  action      TEXT NOT NULL,
  entity      TEXT NOT NULL,
  entity_id   TEXT,
  before      JSONB,
  after       JSONB,
  reason      TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
