-- Workaround: Check what status values are currently allowed and fix task generation
-- First, let's see what the current constraint allows
SELECT 
  conname as constraint_name,
  pg_get_constraintdef(oid) as constraint_definition
FROM pg_constraint 
WHERE conname LIKE '%status%' 
  AND conrelid = (SELECT oid FROM pg_class WHERE relname = 'tasks' AND relnamespace = (SELECT oid FROM pg_namespace WHERE nspname = 'zp_sync'));

-- Check what status values exist in current tasks
SELECT DISTINCT status, COUNT(*) 
FROM zp_sync.tasks 
GROUP BY status 
ORDER BY status;

-- Let's try to insert a test task with different status values to see which ones work
-- Test with DONE status (this should work based on previous queries)
DO $$
DECLARE
  test_property_id text := 'test-' || extract(epoch from now())::text;
BEGIN
  BEGIN
    INSERT INTO zp_sync.tasks (
      property_id, 
      type, 
      status, 
      priority_score, 
      sla_deadline, 
      metadata_json, 
      created_at
    ) VALUES (
      test_property_id,
      'UPDATE',
      'DONE', -- Try with DONE status
      50,
      NOW() + INTERVAL '2 hours',
      '{"test_status": "DONE"}',
      NOW()
    );
    RAISE NOTICE 'DONE status works - inserted test task with property_id: %', test_property_id;
    
    -- Clean up
    DELETE FROM zp_sync.tasks WHERE property_id = test_property_id;
    
  EXCEPTION
    WHEN OTHERS THEN
      RAISE NOTICE 'DONE status failed: %', SQLERRM;
  END;
  
  -- Test IN_PROGRESS
  BEGIN
    INSERT INTO zp_sync.tasks (
      property_id, 
      type, 
      status, 
      priority_score, 
      sla_deadline, 
      metadata_json, 
      created_at
    ) VALUES (
      test_property_id,
      'UPDATE',
      'IN_PROGRESS',
      50,
      NOW() + INTERVAL '2 hours',
      '{"test_status": "IN_PROGRESS"}',
      NOW()
    );
    RAISE NOTICE 'IN_PROGRESS status works - inserted test task with property_id: %', test_property_id;
    
    -- Clean up
    DELETE FROM zp_sync.tasks WHERE property_id = test_property_id;
    
  EXCEPTION
    WHEN OTHERS THEN
      RAISE NOTICE 'IN_PROGRESS status failed: %', SQLERRM;
  END;
END $$;