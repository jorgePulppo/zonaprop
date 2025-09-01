-- Fix task status constraint issue
-- First check what the current constraint allows
SELECT 
  conname as constraint_name,
  pg_get_constraintdef(oid) as constraint_definition
FROM pg_constraint 
WHERE conname LIKE '%status%' 
  AND conrelid = (SELECT oid FROM pg_class WHERE relname = 'tasks' AND relnamespace = (SELECT oid FROM pg_namespace WHERE nspname = 'zp_sync'));

-- Update the constraint to allow PENDING status if needed
DO $$
BEGIN
  -- Try to drop the existing constraint
  BEGIN
    ALTER TABLE zp_sync.tasks DROP CONSTRAINT IF EXISTS tasks_status_check;
    RAISE NOTICE 'Existing constraint dropped';
  EXCEPTION
    WHEN OTHERS THEN
      RAISE NOTICE 'No existing constraint to drop: %', SQLERRM;
  END;

  -- Add the correct constraint
  ALTER TABLE zp_sync.tasks 
  ADD CONSTRAINT tasks_status_check 
  CHECK (status IN ('PENDING', 'IN_PROGRESS', 'DONE', 'SUPERSEDED', 'ON_HOLD'));
  
  RAISE NOTICE 'New constraint added with PENDING status allowed';
END $$;

-- Test inserting a task with PENDING status
INSERT INTO zp_sync.tasks (
  property_id, 
  type, 
  status, 
  priority_score, 
  sla_deadline, 
  metadata_json, 
  created_at
) VALUES (
  'test-property-id',
  'UPDATE',
  'PENDING',
  50,
  NOW() + INTERVAL '2 hours',
  '{"test": true}',
  NOW()
) ON CONFLICT DO NOTHING;

-- Clean up test data
DELETE FROM zp_sync.tasks WHERE property_id = 'test-property-id';

-- Verify the constraint
SELECT 
  conname as constraint_name,
  pg_get_constraintdef(oid) as constraint_definition
FROM pg_constraint 
WHERE conname = 'tasks_status_check';