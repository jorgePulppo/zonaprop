-- Fix task status constraint to allow PENDING status
-- This resolves the "new row for relation tasks violates check constraint" error

-- Drop existing constraint if it exists
ALTER TABLE zp_sync.tasks DROP CONSTRAINT IF EXISTS tasks_status_check;

-- Add the correct constraint that allows PENDING status
ALTER TABLE zp_sync.tasks 
ADD CONSTRAINT tasks_status_check 
CHECK (status IN ('PENDING', 'IN_PROGRESS', 'DONE', 'SUPERSEDED', 'ON_HOLD'));

-- Log this fix
INSERT INTO zp_sync.sync_logs (
  status,
  sync_duration_ms,
  sync_timestamp,
  notes,
  total_properties_fetched,
  new_properties,
  updated_properties,
  properties_with_changes
) VALUES (
  'constraint_fix',
  0,
  NOW(),
  'Fixed task status constraint to allow PENDING status - enables task generation and email notifications',
  0,
  0,
  0,
  0
);