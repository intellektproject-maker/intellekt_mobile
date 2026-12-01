-- n8n / Intellekt Academy integration tables. Additive; existing student and fee tables remain authoritative.
CREATE TABLE IF NOT EXISTS integration_payments (
  id BIGSERIAL PRIMARY KEY,
  payment_id VARCHAR(120) NOT NULL UNIQUE,
  roll_no VARCHAR(30) NOT NULL,
  amount NUMERIC(12,2) NOT NULL CHECK (amount > 0),
  installment_number INTEGER NOT NULL CHECK (installment_number > 0),
  paid_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  payment_method VARCHAR(40),
  reference VARCHAR(120),
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_integration_payments_roll_paid
  ON integration_payments(roll_no, paid_at DESC);

CREATE TABLE IF NOT EXISTS integration_webhook_outbox (
  id BIGSERIAL PRIMARY KEY,
  event_id UUID NOT NULL UNIQUE,
  event_type VARCHAR(100) NOT NULL,
  payload JSONB NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0,
  next_attempt_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  delivered_at TIMESTAMPTZ,
  last_error TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_integration_outbox_pending
  ON integration_webhook_outbox(next_attempt_at, created_at)
  WHERE delivered_at IS NULL;

CREATE TABLE IF NOT EXISTS integration_activation_tokens (
  id BIGSERIAL PRIMARY KEY,
  roll_no VARCHAR(30) NOT NULL,
  token_hash CHAR(64) NOT NULL UNIQUE,
  expires_at TIMESTAMPTZ NOT NULL,
  used_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_integration_activation_roll
  ON integration_activation_tokens(roll_no, expires_at);

CREATE OR REPLACE FUNCTION integration_enqueue_enquiry_event()
RETURNS TRIGGER AS $$
DECLARE
  event_type_value TEXT;
  event_id_value UUID := gen_random_uuid();
BEGIN
  IF TG_OP = 'INSERT' THEN
    event_type_value := 'enquiry.created';
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    event_type_value := 'enquiry.status_updated';
  ELSE
    RETURN NEW;
  END IF;

  INSERT INTO integration_webhook_outbox(event_id, event_type, payload)
  VALUES (
    event_id_value,
    event_type_value,
    jsonb_build_object(
      'event_id', event_id_value,
      'event_type', event_type_value,
      'occurred_at', CURRENT_TIMESTAMP,
      'data', jsonb_build_object('enquiry', to_jsonb(NEW))
    )
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_integration_enquiry_events ON enquiries;
CREATE TRIGGER trg_integration_enquiry_events
AFTER INSERT OR UPDATE OF status ON enquiries
FOR EACH ROW EXECUTE FUNCTION integration_enqueue_enquiry_event();
