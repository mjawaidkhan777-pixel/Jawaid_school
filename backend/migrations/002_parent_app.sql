-- Parent app support: "pay all vouchers at once", and phone registrations for push notifications.

-- One payment covering several vouchers of a family. The gateway sees a single reference (BAT-...).
CREATE TABLE payment_batches (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id          UUID NOT NULL REFERENCES schools(id),
  family_id          UUID NOT NULL REFERENCES families(id),
  reference          TEXT NOT NULL UNIQUE,
  amount_minor       BIGINT NOT NULL CHECK (amount_minor > 0),
  invoice_ids        UUID[] NOT NULL,
  status             TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'completed', 'cancelled')),
  -- If a voucher was paid some other way before the batch was paid, the surplus lands here
  -- and is flagged for the accounts office to refund or carry forward.
  unallocated_minor  BIGINT NOT NULL DEFAULT 0,
  created_by         UUID REFERENCES users(id),
  created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
  completed_at       TIMESTAMPTZ
);
CREATE INDEX payment_batches_family_idx ON payment_batches(family_id, created_at DESC);

ALTER TABLE payments ADD COLUMN batch_id UUID REFERENCES payment_batches(id);

-- Records how much of a batch payment went to each voucher.
CREATE TABLE payment_allocations (
  payment_id    UUID NOT NULL REFERENCES payments(id) ON DELETE CASCADE,
  invoice_id    UUID NOT NULL REFERENCES invoices(id),
  amount_minor  BIGINT NOT NULL CHECK (amount_minor > 0),
  PRIMARY KEY (payment_id, invoice_id)
);

CREATE TABLE device_tokens (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  school_id     UUID NOT NULL REFERENCES schools(id),
  user_id       UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token         TEXT NOT NULL UNIQUE,                 -- FCM / APNs token
  platform      TEXT NOT NULL CHECK (platform IN ('android', 'ios', 'web')),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_seen_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX device_tokens_user_idx ON device_tokens(user_id);
