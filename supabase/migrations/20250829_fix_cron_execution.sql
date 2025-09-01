-- Fix cron job execution for every minute sync

-- First, remove any existing automated sync jobs
SELECT cron.unschedule('automated-sync-full-1min') WHERE EXISTS (
  SELECT 1 FROM cron.job WHERE jobname = 'automated-sync-full-1min'
);

SELECT cron.unschedule('automated-sync-lite-1min') WHERE EXISTS (
  SELECT 1 FROM cron.job WHERE jobname = 'automated-sync-lite-1min'
);

SELECT cron.unschedule('automated-sync-full-1h') WHERE EXISTS (
  SELECT 1 FROM cron.job WHERE jobname = 'automated-sync-full-1h'
);

-- Create a more reliable cron job with better error handling
SELECT cron.schedule(
  'sync-every-minute-v2',
  '* * * * *', -- Every minute
  $$
  DO $$
  BEGIN
    PERFORM net.http_post(
      url := 'https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler',
      headers := '{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3Fsenl4d3B3amlwY3R6bGpuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTQ5NDM2MDIsImV4cCI6MjA3MDUxOTYwMn0.8vf9iyqWP7dNIBKbFR0fg4fR0nCOCWDBs_fzcRLQxx4"}'::jsonb,
      body := '{"scheduled": true, "cron_version": "v2"}'::jsonb
    );
  EXCEPTION WHEN OTHERS THEN
    -- Log any cron execution errors
    INSERT INTO zp_sync.sync_logs (status, sync_timestamp, error_message, notes)
    VALUES ('cron_error', now(), SQLERRM, 'Cron job execution failed: ' || SQLSTATE);
  END $$;
  $$
);

-- Alternative: Create a database-based trigger approach as backup
CREATE OR REPLACE FUNCTION zp_sync.trigger_sync_if_needed()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  last_sync_time timestamp;
  should_sync boolean := false;
BEGIN
  -- Check if we need to sync (no sync in last 2 minutes)
  SELECT MAX(sync_timestamp) INTO last_sync_time
  FROM zp_sync.sync_logs
  WHERE status IN ('success', 'error')
    AND sync_timestamp > now() - interval '10 minutes';
  
  IF last_sync_time IS NULL OR last_sync_time < now() - interval '2 minutes' THEN
    should_sync := true;
  END IF;
  
  IF should_sync THEN
    RAISE NOTICE 'Triggering sync via database function';
    
    -- Call sync directly via HTTP
    PERFORM net.http_post(
      url := 'https://pmoqlzyxwpwjipctzljn.supabase.co/functions/v1/sync-scheduler',
      headers := '{"Content-Type": "application/json", "Authorization": "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InBtb3Fsenl4d3B3amlwY3R6bGpuIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTQ5NDM2MDIsImV4cCI6MjA3MDUxOTYwMn0.8vf9iyqWP7dNIBKbFR0fg4fR0nCOCWDBs_fzcRLQxx4"}'::jsonb,
      body := '{"scheduled": true, "trigger": "database_fallback"}'::jsonb
    );
  END IF;
END;
$$;

-- Create a more frequent cron job that checks if sync is needed
SELECT cron.schedule(
  'sync-checker-every-30s',
  '*/30 * * * * *', -- Every 30 seconds (more frequent check)
  'SELECT zp_sync.trigger_sync_if_needed();'
);

-- Update status functions
CREATE OR REPLACE FUNCTION public.get_sync_schedule_status()
RETURNS TABLE(
  jobid bigint,
  schedule text,
  command text,
  nodename text,
  nodeport integer,
  database text,
  username text,
  active boolean,
  jobname text,
  sync_type text
)
LANGUAGE sql
SECURITY DEFINER
AS $$
  SELECT 
    j.jobid,
    j.schedule,
    j.command,
    j.nodename,
    j.nodeport,
    j.database,
    j.username,
    j.active,
    j.jobname,
    CASE 
      WHEN j.jobname LIKE '%checker%' THEN 'Sync checker (every 30s)'
      WHEN j.jobname LIKE '%v2%' THEN 'Direct sync (every minute)'
      ELSE 'Legacy sync job'
    END as sync_type
  FROM cron.job j 
  WHERE j.jobname LIKE '%sync%'
  ORDER BY j.active DESC, j.jobid DESC;
$$;

-- Log the change
INSERT INTO zp_sync.sync_logs (
  status,
  sync_duration_ms,
  sync_timestamp,
  notes
) VALUES (
  'config_change',
  0,
  now(),
  'Updated cron jobs: v2 direct sync + 30s checker with database fallback'
);

-- Show current jobs
SELECT 
  jobname,
  schedule,
  active,
  CASE 
    WHEN jobname LIKE '%checker%' THEN 'Checks every 30s if sync needed'
    WHEN jobname LIKE '%v2%' THEN 'Direct sync call every minute'  
    ELSE 'Other job'
  END as description
FROM cron.job 
WHERE jobname LIKE '%sync%'
ORDER BY active DESC, jobname;