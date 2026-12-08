-- Staff scanner app: gate scans made without internet are uploaded later.
ALTER TABLE scan_events ADD COLUMN client_scan_id TEXT;
ALTER TABLE scan_events ADD COLUMN offline BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE scan_events ADD COLUMN recorded_at TIMESTAMPTZ NOT NULL DEFAULT now();
CREATE UNIQUE INDEX scan_events_client_id ON scan_events(school_id, client_scan_id) WHERE client_scan_id IS NOT NULL;
