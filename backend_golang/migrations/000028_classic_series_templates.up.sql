-- Series-scoped reusable templates; large documents stay in object storage.
ALTER TABLE cnt_series ADD COLUMN IF NOT EXISTS classic_templates JSONB;
