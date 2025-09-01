-- Disk Space Monitoring System
-- Prevents the database from reaching 95% capacity and entering read-only mode

-- Create monitoring table to track disk usage over time
CREATE TABLE IF NOT EXISTS zp_sync.disk_usage_history (
  id SERIAL PRIMARY KEY,
  checked_at TIMESTAMP DEFAULT now(),
  total_db_size_bytes BIGINT,
  total_db_size_text TEXT,
  staging_size_bytes BIGINT,
  staging_size_text TEXT,
  media_size_bytes BIGINT,
  media_size_text TEXT,
  properties_size_bytes BIGINT,
  properties_size_text TEXT,
  usage_percentage NUMERIC(5,2),
  alert_level TEXT, -- 'OK', 'WARNING', 'CRITICAL', 'EMERGENCY'
  auto_cleanup_triggered BOOLEAN DEFAULT false,
  cleanup_space_freed_bytes BIGINT
);

-- Function to check current disk usage
CREATE OR REPLACE FUNCTION zp_sync.check_disk_usage()
RETURNS TABLE(
  total_database_size TEXT,
  staging_tables_size TEXT,
  media_tables_size TEXT,
  properties_tables_size TEXT,
  top_5_tables JSONB,
  usage_estimate_percent NUMERIC,
  alert_status TEXT,
  recommendation TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
  total_size BIGINT;
  staging_size BIGINT;
  media_size BIGINT;
  properties_size BIGINT;
  top_tables JSONB;
  usage_percent NUMERIC;
  alert TEXT;
  recommendation_text TEXT;
BEGIN
  -- Get total database size
  SELECT pg_database_size(current_database()) INTO total_size;
  
  -- Get staging tables size
  SELECT COALESCE(
    pg_total_relation_size('zp_sync.stage_properties') + 
    pg_total_relation_size('zp_sync.stage_media'), 0
  ) INTO staging_size;
  
  -- Get media tables size
  SELECT COALESCE(
    pg_total_relation_size('zp_sync.media') + 
    pg_total_relation_size('zp_sync.stage_media'), 0
  ) INTO media_size;
  
  -- Get properties table size
  SELECT COALESCE(pg_total_relation_size('zp_sync.properties'), 0) 
  INTO properties_size;
  
  -- Get top 5 largest tables
  SELECT jsonb_agg(
    jsonb_build_object(
      'schema', schemaname,
      'table', tablename,
      'size', pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename))
    ) ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC
  ) INTO top_tables
  FROM (
    SELECT schemaname, tablename
    FROM pg_tables 
    WHERE schemaname = 'zp_sync'
    ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC
    LIMIT 5
  ) t;
  
  -- Estimate usage percentage (assuming 10GB limit for free tier)
  usage_percent := (total_size::NUMERIC / (10 * 1024 * 1024 * 1024)) * 100;
  
  -- Determine alert level
  CASE 
    WHEN usage_percent < 60 THEN 
      alert := 'OK';
      recommendation_text := 'Database size is healthy. No action needed.';
    WHEN usage_percent < 80 THEN 
      alert := 'WARNING';
      recommendation_text := 'Database usage is elevated. Consider running cleanup soon.';
    WHEN usage_percent < 90 THEN 
      alert := 'CRITICAL';
      recommendation_text := 'Database near capacity! Run cleanup immediately.';
    ELSE 
      alert := 'EMERGENCY';
      recommendation_text := 'DATABASE AT RISK OF READ-ONLY MODE! Emergency cleanup required!';
  END CASE;
  
  -- Log to history
  INSERT INTO zp_sync.disk_usage_history (
    total_db_size_bytes, total_db_size_text,
    staging_size_bytes, staging_size_text,
    media_size_bytes, media_size_text,
    properties_size_bytes, properties_size_text,
    usage_percentage, alert_level
  ) VALUES (
    total_size, pg_size_pretty(total_size),
    staging_size, pg_size_pretty(staging_size),
    media_size, pg_size_pretty(media_size),
    properties_size, pg_size_pretty(properties_size),
    usage_percent, alert
  );
  
  RETURN QUERY SELECT 
    pg_size_pretty(total_size),
    pg_size_pretty(staging_size),
    pg_size_pretty(media_size),
    pg_size_pretty(properties_size),
    top_tables,
    usage_percent,
    alert,
    recommendation_text;
END;
$$;

-- Function for automatic emergency cleanup
CREATE OR REPLACE FUNCTION zp_sync.emergency_auto_cleanup()
RETURNS TABLE(
  cleanup_performed BOOLEAN,
  staging_deleted INTEGER,
  media_deleted INTEGER,
  old_tasks_deleted INTEGER,
  space_freed TEXT,
  message TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
  size_before BIGINT;
  size_after BIGINT;
  staging_count INTEGER;
  media_count INTEGER;
  tasks_count INTEGER;
BEGIN
  -- Get size before cleanup
  SELECT pg_database_size(current_database()) INTO size_before;
  
  -- 1. Delete old staging data (anything older than 1 hour)
  DELETE FROM zp_sync.stage_properties 
  WHERE created_at < NOW() - INTERVAL '1 hour';
  GET DIAGNOSTICS staging_count = ROW_COUNT;
  
  DELETE FROM zp_sync.stage_media 
  WHERE created_at < NOW() - INTERVAL '1 hour';
  GET DIAGNOSTICS media_count = ROW_COUNT;
  
  -- 2. Delete old completed tasks (older than 3 days)
  DELETE FROM zp_sync.tasks 
  WHERE status = 'DONE' 
    AND updated_at < NOW() - INTERVAL '3 days';
  GET DIAGNOSTICS tasks_count = ROW_COUNT;
  
  -- 3. Vacuum tables (not FULL to avoid locks)
  VACUUM ANALYZE zp_sync.stage_properties;
  VACUUM ANALYZE zp_sync.stage_media;
  VACUUM ANALYZE zp_sync.tasks;
  
  -- Get size after cleanup
  SELECT pg_database_size(current_database()) INTO size_after;
  
  -- Update history
  UPDATE zp_sync.disk_usage_history
  SET auto_cleanup_triggered = true,
      cleanup_space_freed_bytes = (size_before - size_after)
  WHERE id = (SELECT MAX(id) FROM zp_sync.disk_usage_history);
  
  RETURN QUERY SELECT 
    true,
    staging_count,
    media_count,
    tasks_count,
    pg_size_pretty((size_before - size_after)::bigint),
    format('Cleanup complete: %s staging, %s media, %s tasks deleted. Space freed: %s',
      staging_count, media_count, tasks_count, 
      pg_size_pretty((size_before - size_after)::bigint));
END;
$$;

-- Function to be called by cron or edge function for monitoring
CREATE OR REPLACE FUNCTION zp_sync.monitor_and_cleanup_if_needed()
RETURNS JSONB
LANGUAGE plpgsql
AS $$
DECLARE
  usage_result RECORD;
  cleanup_result RECORD;
  result JSONB;
BEGIN
  -- Check current usage
  SELECT * INTO usage_result FROM zp_sync.check_disk_usage();
  
  -- If critical or emergency, run cleanup
  IF usage_result.alert_status IN ('CRITICAL', 'EMERGENCY') THEN
    SELECT * INTO cleanup_result FROM zp_sync.emergency_auto_cleanup();
    
    result := jsonb_build_object(
      'status', 'cleanup_performed',
      'usage_before', usage_result,
      'cleanup_result', row_to_json(cleanup_result),
      'timestamp', now()
    );
  ELSE
    result := jsonb_build_object(
      'status', 'monitoring_only',
      'current_usage', row_to_json(usage_result),
      'timestamp', now()
    );
  END IF;
  
  RETURN result;
END;
$$;

-- Create a view for easy monitoring
CREATE OR REPLACE VIEW zp_sync.disk_usage_summary AS
SELECT 
  schemaname,
  tablename,
  pg_size_pretty(pg_total_relation_size(schemaname||'.'||tablename)) as table_size,
  pg_total_relation_size(schemaname||'.'||tablename) as size_bytes,
  ROUND(
    (pg_total_relation_size(schemaname||'.'||tablename)::numeric / 
     pg_database_size(current_database())) * 100, 2
  ) as percent_of_total
FROM pg_tables 
WHERE schemaname = 'zp_sync'
ORDER BY pg_total_relation_size(schemaname||'.'||tablename) DESC;

-- Create an alert function that can send notifications
CREATE OR REPLACE FUNCTION zp_sync.check_disk_alert()
RETURNS TEXT
LANGUAGE plpgsql
AS $$
DECLARE
  usage_percent NUMERIC;
  alert_message TEXT;
BEGIN
  -- Get current usage percentage
  SELECT (pg_database_size(current_database())::NUMERIC / 
         (10 * 1024 * 1024 * 1024)) * 100 
  INTO usage_percent;
  
  IF usage_percent >= 90 THEN
    alert_message := format('🚨 EMERGENCY: Database at %.1f%% capacity! Immediate action required!', usage_percent);
  ELSIF usage_percent >= 80 THEN
    alert_message := format('⚠️ CRITICAL: Database at %.1f%% capacity. Cleanup needed soon.', usage_percent);
  ELSIF usage_percent >= 70 THEN
    alert_message := format('⚡ WARNING: Database at %.1f%% capacity. Monitor closely.', usage_percent);
  ELSE
    alert_message := format('✅ OK: Database at %.1f%% capacity.', usage_percent);
  END IF;
  
  RETURN alert_message;
END;
$$;

-- Add indexes for performance
CREATE INDEX IF NOT EXISTS idx_disk_usage_history_checked_at 
ON zp_sync.disk_usage_history(checked_at DESC);

CREATE INDEX IF NOT EXISTS idx_disk_usage_history_alert_level 
ON zp_sync.disk_usage_history(alert_level) 
WHERE alert_level IN ('CRITICAL', 'EMERGENCY');

-- Add comments
COMMENT ON FUNCTION zp_sync.check_disk_usage IS 
'Monitors database disk usage and provides alerts. 
Thresholds: OK (<60%), WARNING (60-80%), CRITICAL (80-90%), EMERGENCY (>90%).
Logs results to disk_usage_history table for tracking.';

COMMENT ON FUNCTION zp_sync.emergency_auto_cleanup IS 
'Performs automatic cleanup when disk usage is critical.
Deletes: staging data >1hr old, completed tasks >3 days old.
Runs VACUUM to reclaim space. Safe to run anytime.';

COMMENT ON FUNCTION zp_sync.monitor_and_cleanup_if_needed IS 
'Combined monitoring and cleanup function.
Checks disk usage and automatically runs cleanup if CRITICAL or EMERGENCY.
Ideal for scheduled execution via cron or edge function.';