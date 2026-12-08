-- Regular Student date-change request tracking.
-- Additive migration: does not alter Regular Student core tables or Test Batch tables.

CREATE TABLE IF NOT EXISTS student_date_change_request_counts (
  roll_no VARCHAR(20) PRIMARY KEY
    REFERENCES students(roll_no) ON UPDATE CASCADE ON DELETE CASCADE,
  request_count INTEGER NOT NULL DEFAULT 0
    CHECK (request_count >= 0),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS student_date_change_request_count_history (
  id BIGSERIAL PRIMARY KEY,
  roll_no VARCHAR(20) NOT NULL
    REFERENCES students(roll_no) ON UPDATE CASCADE ON DELETE CASCADE,
  count_after INTEGER NOT NULL CHECK (count_after > 0),
  incremented_by VARCHAR(50) NOT NULL,
  incremented_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_date_change_count_history_roll_time
  ON student_date_change_request_count_history(roll_no, incremented_at DESC);
