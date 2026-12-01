-- Additive integration tables and outbox triggers. Apply only after approval on isolated TEST.
-- Existing student and fee records remain authoritative; no historical payment backfill.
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

-- Called by the existing staff payment-confirmation code inside the SAME transaction
-- after it updates fees.fee_paid. This function never updates fee_paid itself.
CREATE OR REPLACE FUNCTION integration_record_confirmed_payment(
  p_payment_id VARCHAR(120),
  p_roll_no VARCHAR(30),
  p_amount NUMERIC(12,2),
  p_installment_number INTEGER,
  p_paid_at TIMESTAMPTZ,
  p_payment_method VARCHAR(40),
  p_reference VARCHAR(120)
)
RETURNS VOID AS $$
DECLARE
  student_row RECORD;
  parent_enquiry_id BIGINT;
  parent_name_value TEXT;
  parent_mobile_value TEXT;
  subjects_value JSONB;
  payment_count INTEGER;
  event_id_value UUID;
  event_data JSONB;
BEGIN
  IF COALESCE(TRIM(p_payment_id),'') = '' OR p_amount IS NULL OR p_amount <= 0
     OR p_installment_number IS NULL OR p_installment_number < 1 THEN
    RAISE EXCEPTION 'Invalid confirmed payment details';
  END IF;

  SELECT s.roll_no,s.name,s.phone,s.class,s.board,s.must_reset_password,
         f.total_fee,f.fee_paid,f.next_due
  INTO student_row
  FROM students s
  JOIN fees f ON f.roll_no=s.roll_no
  WHERE s.roll_no=p_roll_no
  FOR UPDATE OF f;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Student or fee record not found for payment';
  END IF;

  -- Unique payment_id is the stable source transaction ID. A duplicate raises
  -- a unique violation, causing the caller's whole transaction to roll back.
  INSERT INTO integration_payments(payment_id,roll_no,amount,installment_number,paid_at,payment_method,reference)
  VALUES(p_payment_id,student_row.roll_no,p_amount,p_installment_number,
         COALESCE(p_paid_at,CURRENT_TIMESTAMP),p_payment_method,p_reference);

  SELECT COALESCE(jsonb_agg(sub.subject_name ORDER BY sub.subject_id),'[]'::jsonb)
  INTO subjects_value
  FROM student_subjects ss
  JOIN subjects sub ON sub.subject_id=ss.subject_id
  WHERE ss.roll_no=student_row.roll_no;

  SELECT e.id,e.parent_name,e.secondary_contact
  INTO parent_enquiry_id,parent_name_value,parent_mobile_value
  FROM enquiries e
  WHERE RIGHT(REGEXP_REPLACE(COALESCE(e.mobile_number,''),'[^0-9]','','g'),10)
        = RIGHT(REGEXP_REPLACE(COALESCE(student_row.phone,''),'[^0-9]','','g'),10)
  ORDER BY e.created_at DESC
  LIMIT 1;

  SELECT COUNT(*)::INTEGER INTO payment_count
  FROM integration_payments
  WHERE roll_no=student_row.roll_no;

  event_data := jsonb_build_object(
    'enquiry_id',parent_enquiry_id,
    'student_id',student_row.roll_no,
    'ia_number',student_row.roll_no,
    'student_name',student_row.name,
    'student_mobile',student_row.phone,
    'parent_name',parent_name_value,
    'parent_mobile',parent_mobile_value,
    'class',student_row.class,
    'board',student_row.board,
    'subjects',subjects_value,
    'admission_status',NULL,
    'total_agreed_fee',student_row.total_fee,
    'current_payment_amount',p_amount,
    'cumulative_paid_amount',student_row.fee_paid,
    'remaining_balance',GREATEST(COALESCE(student_row.total_fee,0)-COALESCE(student_row.fee_paid,0),0),
    'installment_number',p_installment_number,
    'total_installments',NULL,
    'payment_transaction_id',p_payment_id,
    'payment_method',p_payment_method,
    'payment_date',COALESCE(p_paid_at,CURRENT_TIMESTAMP),
    'next_payment_due_date',student_row.next_due,
    'account_activation_status',CASE WHEN student_row.must_reset_password IS TRUE THEN 'requires_password_reset' ELSE 'active' END,
    'whatsapp_messaging_consent',NULL,
    'recorded_installment_count',payment_count
  );

  event_id_value := gen_random_uuid();
  INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
  VALUES(event_id_value,'payment.installment_received',
    jsonb_build_object('event_id',event_id_value,'event_type','payment.installment_received',
      'occurred_at',CURRENT_TIMESTAMP,'data',event_data));

  IF GREATEST(COALESCE(student_row.total_fee,0)-COALESCE(student_row.fee_paid,0),0)=0 THEN
    event_id_value := gen_random_uuid();
    INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
    VALUES(event_id_value,'payment.full_payment_completed',
      jsonb_build_object('event_id',event_id_value,'event_type','payment.full_payment_completed',
        'occurred_at',CURRENT_TIMESTAMP,'data',event_data));
  END IF;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE FUNCTION integration_enqueue_enquiry_event()
RETURNS TRIGGER AS $$
DECLARE
  event_type_value TEXT;
  event_id_value UUID := gen_random_uuid();
  status_value TEXT;
  enquiry_data JSONB;
BEGIN
  IF TG_OP = 'INSERT' THEN
    event_type_value := 'enquiry.created';
  ELSIF NEW.status IS DISTINCT FROM OLD.status THEN
    event_type_value := 'enquiry.status_updated';
    status_value := LOWER(TRIM(COALESCE(NEW.status, '')));
  ELSE
    event_type_value := 'enquiry.updated';
  END IF;

  enquiry_data := jsonb_build_object(
    'id', NEW.id,
    'enq_id', NEW.enq_id,
    'student_name', NEW.student_name,
    'mobile_number', NEW.mobile_number,
    'parent_name', NEW.parent_name,
    'secondary_contact', NEW.secondary_contact,
    'class_board', NEW.class_board,
    'subjects', NEW.subjects,
    'status', NEW.status,
    'created_at', NEW.created_at
  );

  INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
  VALUES (event_id_value,event_type_value,
    jsonb_build_object(
      'event_id',event_id_value,
      'event_type',event_type_value,
      'occurred_at',CURRENT_TIMESTAMP,
      'data',jsonb_build_object('enquiry',enquiry_data)
    ));

  IF TG_OP = 'UPDATE' AND NEW.status IS DISTINCT FROM OLD.status
     AND status_value IN ('admitted','admission confirmed') THEN
    event_id_value := gen_random_uuid();
    INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
    VALUES (event_id_value,'admission.confirmed',
      jsonb_build_object(
        'event_id',event_id_value,
        'event_type','admission.confirmed',
        'occurred_at',CURRENT_TIMESTAMP,
        'data',jsonb_build_object(
          'enquiry_id',NEW.id,
          'student_name',NEW.student_name,
          'student_mobile',NEW.mobile_number,
          'parent_name',NEW.parent_name,
          'parent_mobile',NEW.secondary_contact,
          'class_board',NEW.class_board,
          'admission_status',NEW.status
        )
      ));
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
      jsonb_build_object(
        'event_id',event_id_value,
        'event_type','student.account_created',
        'occurred_at',CURRENT_TIMESTAMP,
        'data',jsonb_build_object(
          'student_id',NEW.roll_no,
          'student_name',NEW.name,
          'class',NEW.class,
          'board',NEW.board
        )
      ));
    IF NEW.roll_no ~ '^IA[0-9]+$' THEN
      event_id_value := gen_random_uuid();
      INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
      VALUES (event_id_value,'student.ia_number_assigned',
        jsonb_build_object(
          'event_id',event_id_value,
          'event_type','student.ia_number_assigned',
          'occurred_at',CURRENT_TIMESTAMP,
          'data',jsonb_build_object('student_id',NEW.roll_no,'student_name',NEW.name)
        ));
    END IF;
  ELSE
    IF NEW.roll_no IS DISTINCT FROM OLD.roll_no THEN
      event_id_value := gen_random_uuid();
      IF NEW.roll_no ~ '^IA[0-9]+$' AND OLD.roll_no !~ '^IA[0-9]+$' THEN
        event_type_value := 'student.ia_number_assigned';
      ELSE
        event_type_value := 'student.ia_number_updated';
      END IF;
      INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
      VALUES (event_id_value,event_type_value,
        jsonb_build_object(
          'event_id',event_id_value,
          'event_type',event_type_value,
          'occurred_at',CURRENT_TIMESTAMP,
          'data',jsonb_build_object(
            'previous_student_id',OLD.roll_no,
            'student_id',NEW.roll_no,
            'student_name',NEW.name
          )
        ));
    END IF;
    IF OLD.must_reset_password IS TRUE AND NEW.must_reset_password IS FALSE THEN
      event_id_value := gen_random_uuid();
      INSERT INTO integration_webhook_outbox(event_id,event_type,payload)
      VALUES (event_id_value,'student.account_activated',
        jsonb_build_object(
          'event_id',event_id_value,
          'event_type','student.account_activated',
          'occurred_at',CURRENT_TIMESTAMP,
          'data',jsonb_build_object(
            'student_id',NEW.roll_no,
            'student_name',NEW.name,
            'account_status','active'
          )
        ));
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_integration_student_events ON students;
CREATE TRIGGER trg_integration_student_events
AFTER INSERT OR UPDATE ON students
FOR EACH ROW EXECUTE FUNCTION integration_enqueue_student_events();
