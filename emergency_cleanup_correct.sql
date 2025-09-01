-- EMERGENCY DISK CLEANUP - Run ONE AT A TIME
-- Total space to recover: ~6.6 GB from stage tables

-- 1. BIGGEST PROBLEM - stage_media (4.8 GB)
-- Keep only the last 6 hours of staging media data
DELETE FROM zp_sync.stage_media 
WHERE created_at < NOW() - INTERVAL '6 hours';

-- Check space recovered from stage_media
SELECT 
    'stage_media' as table_name,
    COUNT(*) as remaining_records,
    pg_size_pretty(pg_total_relation_size('zp_sync.stage_media')) as size_after_cleanup
FROM zp_sync.stage_media;

-- 2. SECOND BIGGEST - stage_properties (1.8 GB) 
-- Keep only the last 6 hours of staging property data
DELETE FROM zp_sync.stage_properties 
WHERE created_at < NOW() - INTERVAL '6 hours';

-- Check space recovered from stage_properties
SELECT 
    'stage_properties' as table_name,
    COUNT(*) as remaining_records,
    pg_size_pretty(pg_total_relation_size('zp_sync.stage_properties')) as size_after_cleanup
FROM zp_sync.stage_properties;

-- 3. CRITICAL - VACUUM to physically reclaim disk space
-- This actually frees the disk space back to the OS
VACUUM zp_sync.stage_media;
VACUUM zp_sync.stage_properties;

-- 4. Final verification - should show MUCH smaller sizes
SELECT 
    schemaname,
    tablename,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) as size_after_cleanup
FROM pg_tables 
WHERE schemaname = 'zp_sync' 
  AND tablename IN ('stage_media', 'stage_properties')
ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC;