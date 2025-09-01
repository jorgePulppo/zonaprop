-- Check what status values are allowed in tasks table
SELECT 
  conname as constraint_name,
  consrc as constraint_definition
FROM pg_constraint 
WHERE conname LIKE '%status%' 
  AND conrelid = (SELECT oid FROM pg_class WHERE relname = 'tasks' AND relnamespace = (SELECT oid FROM pg_namespace WHERE nspname = 'zp_sync'));

-- Also check the table definition
SELECT 
  column_name,
  data_type,
  column_default,
  is_nullable
FROM information_schema.columns 
WHERE table_schema = 'zp_sync' 
  AND table_name = 'tasks'
  AND column_name = 'status';

-- Try to see what the actual constraint allows
\d zp_sync.tasks