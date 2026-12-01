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

CREATE OR REPLACE FUNCTION integration_enqueue_enquiry_event()
RETURNS TRIGGER AS $$
DECLARE
  event_type_value TEXT;
  event_id_value UUID := gen_random_uuid();
  status_value TEXT;
BEGIN
  IF TG_OP = 'INSERT' THEN
    event_type_value := 'enquiry.created';
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    event_type_value := 'enquiry.status_updated';
    status_value := LOWER(TRIM(COALESCE(NEW.status, '')));
  ELSE
    event_type_value := 'enquiry.updated';
  END IF;

  INSERT INTO integration_webhook_outbox(event_id, event_type, payload)
  VALUES (
    event_id_value,
    event_type_value,
    jsonb_build_object(
      'event_id', event_id_value,
      'event_type', event_type_value,
      'occurred_at', CURRENT_TIMESTAMP,
      'data', jsonb_build_object(
        'enquiry', jsonb_build_object(
          'id', NEW.id,
          'enq_id', NEW.enq_id,
          'student_name', NEW.student_name,
          'mobile_number', NEW.mobile_number,
          'parent_name', NEW.parent_name,
          'secondary_contact', NEW.secondary_contact,
          'class_board', NEW.class_board,
          'school_name', NEW.school_name,
          'subjects', NEW.subjects,
          'status', NEW.status,
          'created_at', NEW.created_at
        )
      )
    )
  );

  IF TG_OP = 'UPDATE' AND NEW.status IS DISTINCT FROM OLD.status
     AND status_value IN ('admitted', 'admission confirmed') THEN
    event_id_value := gen_random_uuid();
    event_type_value := 'admission.confirmed';
    INSERT INTO integration_webhook_outbox(event_id, event_type, payload)
    VALUES (
      event_id_value,
      event_type_value,
      jsonb_build_object(
        'event_id', event_id_value,
        'event_type', event_type_value,
        'occurred_at', CURRENT_TIMESTAMP,
        'data', jsonb_build_object(
          'enquiry_id', NEW.id,
          'student_name', NEW.student_name,
          'student_mobile', NEW.mobile_number,
          'parent_name', NEW.parent_name,
          'parent_mobile', NEW.secondary_contact,
          'class_board', NEW.class_board,
          'admission_status', NEW.status
        )
      )
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_integration_enquiry_events ON enquiries;
CREATE TRIGGER trg_integration_enquiry_events
AFTER INSERT OR UPDATE ON enquiries
FOR EACH ROW EXECUTE FUNCTION integration_enqueue_enquiry_event();

CREATE OR REPLACE FUNCTION integration_enqueue_student_events()
RETURNS TRIGGER AS $$
DECLARE
  event_id_value UUID;
  event_type_value TEXT;
BEGIN
  IF TG_OP = 'INSERT' THEN
    event_id_value := gen_random_uuid();
    INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
    VALUES (event_id_value,'student.account_created',
      jsonb_build_object('event_id',event_id_value,'event_type','student.account_created',
        'occurred_at',CURRENT_TIMESTAMP,'data',jsonb_build_object(
          'student_id',NEW.roll_no,'student_name',NEW.name,'class',NEW.class,'board',NEW.board)));
    IF NEW.roll_no ~ '^IA[0-9]+
    IF NEW.roll_no IS DISTINCT FROM OLD.roll_no THEN
      event_id_value := gen_random_uuid();
      INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
      VALUES (event_id_value,'student.ia_number_updated',
        jsonb_build_object('event_id',event_id_value,'event_type','student.ia_number_updated',
          'occurred_at',CURRENT_TIMESTAMP,'data',jsonb_build_object(
            'previous_student_id',OLD.roll_no,'student_id',NEW.roll_no,'student_name',NEW.name)));
    END IF;
    IF OLD.must_reset_password IS TRUE AND NEW.must_reset_password IS FALSE THEN
      event_id_value := gen_random_uuid();
      INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
      VALUES (event_id_value,'student.account_activated',
        jsonb_build_object('event_id',event_id_value,'event_type','student.account_activated',
          'occurred_at',CURRENT_TIMESTAMP,'data',jsonb_build_object(
            'student_id',NEW.roll_no,'student_name',NEW.name,'account_status','active')));
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_integration_student_events ON students;
CREATE TRIGGER trg_integration_student_events
AFTER INSERT OR UPDATE OF roll_no, must_reset_password ON students
FOR EACH ROW EXECUTE FUNCTION integration_enqueue_student_events();
 THEN
      event_id_value := gen_random_uuid();
      INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
      VALUES (event_id_value,'student.ia_number_assigned',
        jsonb_build_object('event_id',event_id_value,'event_type','student.ia_number_assigned',
          'occurred_at',CURRENT_TIMESTAMP,'data',jsonb_build_object(
            'student_id',NEW.roll_no,'student_name',NEW.name)));
    END IF;
  ELSE
    IF NEW.roll_no IS DISTINCT FROM OLD.roll_no THEN
      event_id_value := gen_random_uuid();
      INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
      VALUES (event_id_value,'student.ia_number_updated',
        jsonb_build_object('event_id',event_id_value,'event_type','student.ia_number_updated',
          'occurred_at',CURRENT_TIMESTAMP,'data',jsonb_build_object(
            'previous_student_id',OLD.roll_no,'student_id',NEW.roll_no,'student_name',NEW.name)));
    END IF;
    IF OLD.must_reset_password IS TRUE AND NEW.must_reset_password IS FALSE THEN
      event_id_value := gen_random_uuid();
      INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
      VALUES (event_id_value,'student.account_activated',
        jsonb_build_object('event_id',event_id_value,'event_type','student.account_activated',
          'occurred_at',CURRENT_TIMESTAMP,'data',jsonb_build_object(
            'student_id',NEW.roll_no,'student_name',NEW.name,'account_status','active')));
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_integration_student_events ON students;
CREATE TRIGGER trg_integration_student_events
AFTER INSERT OR UPDATE OF roll_no, must_reset_password ON students
FOR EACH ROW EXECUTE FUNCTION integration_enqueue_student_events();
