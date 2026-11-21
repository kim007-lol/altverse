ALTER TABLE usr_users ADD COLUMN IF NOT EXISTS token_valid_after TIMESTAMPTZ;
ALTER TABLE usr_users ADD COLUMN IF NOT EXISTS tos_accepted_at TIMESTAMPTZ;
ALTER TABLE usr_users ADD COLUMN IF NOT EXISTS age_confirmed BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE usr_users ADD COLUMN IF NOT EXISTS password_auth BOOLEAN;
ALTER TABLE usr_users ADD COLUMN IF NOT EXISTS account_erased_at TIMESTAMPTZ;
ALTER TYPE soc_report_target ADD VALUE IF NOT EXISTS 'panel_comment';

-- Report creation serializes by reporter. Keep existing duplicate history.
CREATE INDEX IF NOT EXISTS idx_soc_reports_pending_reporter_target
    ON soc_reports (reporter_id, target_type, target_id)
    WHERE status = 'pending';
