-- EMERGENCY DISK CLEANUP - Run these queries ONE AT A TIME
-- Check current space usage BEFORE cleanup

-- 1. IMMEDIATE SPACE RECOVERY - staging_properties (likely biggest offender)
-- Keep only the last 6 hours of staging data
DELETE FROM zp_sync.staging_properties 
WHERE created_at < NOW() - INTERVAL '6 hours';

-- Check space recovered
SELECT 
    tablename,
    pg_size_pretty(pg_total_relation_size('zp_sync.'||tablename)) as size_after
FROM pg_tables 
WHERE schemaname = 'zp_sync' AND tablename = 'staging_properties';

-- 2. SYNC LOGS CLEANUP - Keep only last 3 days
DELETE FROM zp_sync.sync_logs 
WHERE sync_timestamp < NOW() - INTERVAL '3 days';

-- 3. COMPLETED TASKS CLEANUP - Remove old completed tasks
DELETE FROM zp_sync.tasks 
WHERE status = 'DONE' 
  AND updated_at < NOW() - INTERVAL '7 days';

-- 4. VACUUM to reclaim physical space (THIS IS CRITICAL)
VACUUM zp_sync.staging_properties;
VACUUM zp_sync.sync_logs;
VACUUM zp_sync.properties;

-- 5. Final space check
SELECT 
    schemaname,
    tablename,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) as size
FROM pg_tables 
WHERE schemaname = 'zp_sync'
ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC;